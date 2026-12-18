// Copyright 2018, OpenCensus Authors
//
// Licensed under the Apache License, Version 2.0 (the "License");
// you may not use this file except in compliance with the License.
// You may obtain a copy of the License at
//
//     http://www.apache.org/licenses/LICENSE-2.0
//
// Unless required by applicable law or agreed to in writing, software
// distributed under the License is distributed on an "AS IS" BASIS,
// WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
// See the License for the specific language governing permissions and
// limitations under the License.

module ochttp

import context
import io
import net.http
import strconv
import sync
import time
import "go.opencensus.io/stats"
import "go.opencensus.io/tag"
import "go.opencensus.io/trace"
import "go.opencensus.io/trace/propagation"

// Handler is an http.Handler wrapper to instrument your HTTP server with
// OpenCensus. It supports both stats and tracing.
//
// # Tracing
//
// This handler is aware of the incoming request's span, reading it from request
// headers as configured using the Propagation field.
// The extracted span can be accessed from the incoming request's
// context.
//
//	span := trace.FromContext(r.Context())
//
// The server span will be automatically ended at the end of ServeHTTP.
export struct Handler {
    export propagation: propagation::HTTPFormat `json:"Propagation" xml:"Propagation,xdefault"`,
    export handler: http::Handler `json:"Handler" xml:"Handler,xdefault"`,
    export start_options: trace::StartOptions `json:"StartOptions" xml:"StartOptions,xdefault"`,
    export get_start_options: (&http::Request) -> trace::StartOptions `json:"GetStartOptions" xml:"GetStartOptions,xdefault"`,
    export is_public_endpoint: boolean `json:"IsPublicEndpoint" xml:"IsPublicEndpoint,xdefault"`,
    export format_span_name: (&http::Request) -> string `json:"FormatSpanName" xml:"FormatSpanName,xdefault"`,
    export is_health_endpoint: (&http::Request) -> boolean `json:"IsHealthEndpoint" xml:"IsHealthEndpoint,xdefault"`,
}

export function (h: &Handler).serve_http(mutable w: http::ResponseWriter, mutable r: &http::Request) {
    let tags: AddedTags = AddedTags {}
    let (_tmp, trace_end) = h.start_trace(w, r)
    r = _tmp
    defer trace_end()
    let (_tmp_1, stats_end) = h.start_stats(w, r)
    w = _tmp_1
    defer stats_end(&tags)
    let mutable handler = h.handler
    if handler == nil {
        handler = http::default_serve_mux
    }
    r = r.with_context(context::with_value(r.context(), AddedTagsKey {}, &tags))
    handler.serve_http(w, r)
}

function (h: &Handler).start_trace(w: http::ResponseWriter, r: &http::Request) -> (&http::Request, () -> unit) {
    if ((h.is_health_endpoint != nil) and h.is_health_endpoint(r)) or is_health_endpoint(r.url.path) {
        return (r, function() {
        })
    }
    let mutable name: string = ""
    if h.format_span_name == nil {
        name = span_name_from_url(r)
    } else {
        name = h.format_span_name(r)
    }
    let mutable ctx = r.context()
    let mutable start_opts = h.start_options
    if h.get_start_options != nil {
        start_opts = h.get_start_options(r)
    }
    let mutable span: &trace::Span = nil
    let (sc, ok) = h.extract_span_context(r)
    if ok and not h.is_public_endpoint {
        (ctx, span) = trace::start_span_with_remote_parent(ctx, name, sc, trace::with_sampler(start_opts.sampler), trace::with_span_kind(trace::SPAN_KIND_SERVER))
    } else {
        (ctx, span) = trace::start_span(ctx, name, trace::with_sampler(start_opts.sampler), trace::with_span_kind(trace::SPAN_KIND_SERVER))
        if ok {
            span.add_link(trace::Link { trace_id: sc.trace_id, span_id: sc.span_id, type: trace::LINK_TYPE_PARENT, attributes: nil })
        }
    }
    span.add_attributes(request_attrs(r)...)
    if r.body == nil {
    } else if r.content_length > 0 {
        span.add_message_receive_event(0, r.content_length, -1)
    }
    return (r.with_context(ctx), span.end)
}

function (h: &Handler).extract_span_context(r: &http::Request) -> (trace::SpanContext, boolean) {
    if h.propagation == nil {
        return default_format.span_context_from_request(r)
    }
    return h.propagation.span_context_from_request(r)
}

function (h: &Handler).start_stats(w: http::ResponseWriter, r: &http::Request) -> (http::ResponseWriter, (tags: &AddedTags) -> unit) {
    let (ctx, _) = tag::new(r.context(), tag::upsert(host, r.host), tag::upsert(path, r.url.path), tag::upsert(method, r.method))
    let mutable track = &TrackingResponseWriter { start: time::now(), ctx: ctx, writer: w }
    if r.body == nil {
        track.req_size = -1
    } else if r.content_length > 0 {
        track.req_size = r.content_length
    }
    stats::record(ctx, server_request_count.m(1))
    return (track.wrapped_response_writer(), track.end)
}

struct TrackingResponseWriter {
    ctx: context::Context,
    req_size: int64,
    resp_size: int64,
    start: time::Time,
    status_code: integer,
    status_line: string,
    end_once: sync::Once,
    writer: http::ResponseWriter,
}

// Compile time assertion for ResponseWriter interface
let _: http::ResponseWriter = (nil as (&TrackingResponseWriter))

function (mutable t: &TrackingResponseWriter).end(tags: &AddedTags) {
    t.end_once.do(function() {
        if t.status_code == 0 {
            t.status_code = 200
        }
        let span = trace::from_context(t.ctx)
        span.set_status(trace_status(t.status_code, t.status_line))
        span.add_attributes(trace::int64_attribute(STATUS_CODE_ATTRIBUTE, (t.status_code as int64)))
        let mutable m = ([stats::Measurement]) { server_latency.m((time::since(t.start) as float) / (time::MILLISECOND as float)), server_response_bytes.m(t.resp_size) }
        if t.req_size >= 0 {
            m = m.appending(server_request_bytes.m(t.req_size))
        }
        let mutable all_tags = ([tag::Mutator])::with_length(tags.t.length() + 1)
        all_tags[0] = tag::upsert(status_code, strconv::itoa(t.status_code))
        all_tags[1..].copy_from(tags.t)
        stats::record_with_tags(t.ctx, all_tags, m...)
    })
}

export function (t: &TrackingResponseWriter).header() -> http::Header {
    return t.writer.header()
}

export function (mutable t: &TrackingResponseWriter).write(data: [byte]) -> (integer, Error) {
    let (n, err) = t.writer.write(data)
    t.resp_size += (n as int64)
    let span = trace::from_context(t.ctx)
    span.add_message_send_event(0, (n as int64), -1)
    return (n, err)
}

export function (mutable t: &TrackingResponseWriter).write_header(status_code_1: integer) {
    t.writer.write_header(status_code_1)
    t.status_code = status_code_1
    t.status_line = http::status_text(t.status_code)
}

// wrappedResponseWriter returns a wrapped version of the original
//
//	ResponseWriter and only implements the same combination of additional
//
// interfaces as the original.
// This implementation is based on https://github.com/felixge/httpsnoop.
function (t: &TrackingResponseWriter).wrapped_response_writer() -> http::ResponseWriter {
    let (hj, i0) = assert_as<http::Hijacker>(t.writer)
    let (cn, i1) = assert_as<http::CloseNotifier>(t.writer)
    let (pu, i2) = assert_as<http::Pusher>(t.writer)
    let (fl, i3) = assert_as<http::Flusher>(t.writer)
    let (rf, i4) = assert_as<io::ReaderFrom>(t.writer)
    when {
        (not i0 and not i1 and not i2 and not i3 and not i4) => {
            return struct { export http::ResponseWriter } { ResponseWriter: t }
        }
        (not i0 and not i1 and not i2 and not i3 and i4) => {
            return struct { export http::ResponseWriter, export io::ReaderFrom } { ResponseWriter: t, ReaderFrom: rf }
        }
        (not i0 and not i1 and not i2 and i3 and not i4) => {
            return struct { export http::ResponseWriter, export http::Flusher } { ResponseWriter: t, Flusher: fl }
        }
        (not i0 and not i1 and not i2 and i3 and i4) => {
            return struct { export http::ResponseWriter, export http::Flusher, export io::ReaderFrom } { ResponseWriter: t, Flusher: fl, ReaderFrom: rf }
        }
        (not i0 and not i1 and i2 and not i3 and not i4) => {
            return struct { export http::ResponseWriter, export http::Pusher } { ResponseWriter: t, Pusher: pu }
        }
        (not i0 and not i1 and i2 and not i3 and i4) => {
            return struct { export http::ResponseWriter, export http::Pusher, export io::ReaderFrom } { ResponseWriter: t, Pusher: pu, ReaderFrom: rf }
        }
        (not i0 and not i1 and i2 and i3 and not i4) => {
            return struct { export http::ResponseWriter, export http::Pusher, export http::Flusher } { ResponseWriter: t, Pusher: pu, Flusher: fl }
        }
        (not i0 and not i1 and i2 and i3 and i4) => {
            return struct { export http::ResponseWriter, export http::Pusher, export http::Flusher, export io::ReaderFrom } { ResponseWriter: t, Pusher: pu, Flusher: fl, ReaderFrom: rf }
        }
        (not i0 and i1 and not i2 and not i3 and not i4) => {
            return struct { export http::ResponseWriter, export http::CloseNotifier } { ResponseWriter: t, CloseNotifier: cn }
        }
        (not i0 and i1 and not i2 and not i3 and i4) => {
            return struct { export http::ResponseWriter, export http::CloseNotifier, export io::ReaderFrom } { ResponseWriter: t, CloseNotifier: cn, ReaderFrom: rf }
        }
        (not i0 and i1 and not i2 and i3 and not i4) => {
            return struct { export http::ResponseWriter, export http::CloseNotifier, export http::Flusher } { ResponseWriter: t, CloseNotifier: cn, Flusher: fl }
        }
        (not i0 and i1 and not i2 and i3 and i4) => {
            return struct { export http::ResponseWriter, export http::CloseNotifier, export http::Flusher, export io::ReaderFrom } { ResponseWriter: t, CloseNotifier: cn, Flusher: fl, ReaderFrom: rf }
        }
        (not i0 and i1 and i2 and not i3 and not i4) => {
            return struct { export http::ResponseWriter, export http::CloseNotifier, export http::Pusher } { ResponseWriter: t, CloseNotifier: cn, Pusher: pu }
        }
        (not i0 and i1 and i2 and not i3 and i4) => {
            return struct { export http::ResponseWriter, export http::CloseNotifier, export http::Pusher, export io::ReaderFrom } { ResponseWriter: t, CloseNotifier: cn, Pusher: pu, ReaderFrom: rf }
        }
        (not i0 and i1 and i2 and i3 and not i4) => {
            return struct { export http::ResponseWriter, export http::CloseNotifier, export http::Pusher, export http::Flusher } { ResponseWriter: t, CloseNotifier: cn, Pusher: pu, Flusher: fl }
        }
        (not i0 and i1 and i2 and i3 and i4) => {
            return struct { export http::ResponseWriter, export http::CloseNotifier, export http::Pusher, export http::Flusher, export io::ReaderFrom } { ResponseWriter: t, CloseNotifier: cn, Pusher: pu, Flusher: fl, ReaderFrom: rf }
        }
        (i0 and not i1 and not i2 and not i3 and not i4) => {
            return struct { export http::ResponseWriter, export http::Hijacker } { ResponseWriter: t, Hijacker: hj }
        }
        (i0 and not i1 and not i2 and not i3 and i4) => {
            return struct { export http::ResponseWriter, export http::Hijacker, export io::ReaderFrom } { ResponseWriter: t, Hijacker: hj, ReaderFrom: rf }
        }
        (i0 and not i1 and not i2 and i3 and not i4) => {
            return struct { export http::ResponseWriter, export http::Hijacker, export http::Flusher } { ResponseWriter: t, Hijacker: hj, Flusher: fl }
        }
        (i0 and not i1 and not i2 and i3 and i4) => {
            return struct { export http::ResponseWriter, export http::Hijacker, export http::Flusher, export io::ReaderFrom } { ResponseWriter: t, Hijacker: hj, Flusher: fl, ReaderFrom: rf }
        }
        (i0 and not i1 and i2 and not i3 and not i4) => {
            return struct { export http::ResponseWriter, export http::Hijacker, export http::Pusher } { ResponseWriter: t, Hijacker: hj, Pusher: pu }
        }
        (i0 and not i1 and i2 and not i3 and i4) => {
            return struct { export http::ResponseWriter, export http::Hijacker, export http::Pusher, export io::ReaderFrom } { ResponseWriter: t, Hijacker: hj, Pusher: pu, ReaderFrom: rf }
        }
        (i0 and not i1 and i2 and i3 and not i4) => {
            return struct { export http::ResponseWriter, export http::Hijacker, export http::Pusher, export http::Flusher } { ResponseWriter: t, Hijacker: hj, Pusher: pu, Flusher: fl }
        }
        (i0 and not i1 and i2 and i3 and i4) => {
            return struct { export http::ResponseWriter, export http::Hijacker, export http::Pusher, export http::Flusher, export io::ReaderFrom } { ResponseWriter: t, Hijacker: hj, Pusher: pu, Flusher: fl, ReaderFrom: rf }
        }
        (i0 and i1 and not i2 and not i3 and not i4) => {
            return struct { export http::ResponseWriter, export http::Hijacker, export http::CloseNotifier } { ResponseWriter: t, Hijacker: hj, CloseNotifier: cn }
        }
        (i0 and i1 and not i2 and not i3 and i4) => {
            return struct { export http::ResponseWriter, export http::Hijacker, export http::CloseNotifier, export io::ReaderFrom } { ResponseWriter: t, Hijacker: hj, CloseNotifier: cn, ReaderFrom: rf }
        }
        (i0 and i1 and not i2 and i3 and not i4) => {
            return struct { export http::ResponseWriter, export http::Hijacker, export http::CloseNotifier, export http::Flusher } { ResponseWriter: t, Hijacker: hj, CloseNotifier: cn, Flusher: fl }
        }
        (i0 and i1 and not i2 and i3 and i4) => {
            return struct { export http::ResponseWriter, export http::Hijacker, export http::CloseNotifier, export http::Flusher, export io::ReaderFrom } { ResponseWriter: t, Hijacker: hj, CloseNotifier: cn, Flusher: fl, ReaderFrom: rf }
        }
        (i0 and i1 and i2 and not i3 and not i4) => {
            return struct { export http::ResponseWriter, export http::Hijacker, export http::CloseNotifier, export http::Pusher } { ResponseWriter: t, Hijacker: hj, CloseNotifier: cn, Pusher: pu }
        }
        (i0 and i1 and i2 and not i3 and i4) => {
            return struct { export http::ResponseWriter, export http::Hijacker, export http::CloseNotifier, export http::Pusher, export io::ReaderFrom } { ResponseWriter: t, Hijacker: hj, CloseNotifier: cn, Pusher: pu, ReaderFrom: rf }
        }
        (i0 and i1 and i2 and i3 and not i4) => {
            return struct { export http::ResponseWriter, export http::Hijacker, export http::CloseNotifier, export http::Pusher, export http::Flusher } { ResponseWriter: t, Hijacker: hj, CloseNotifier: cn, Pusher: pu, Flusher: fl }
        }
        (i0 and i1 and i2 and i3 and i4) => {
            return struct { export http::ResponseWriter, export http::Hijacker, export http::CloseNotifier, export http::Pusher, export http::Flusher, export io::ReaderFrom } { ResponseWriter: t, Hijacker: hj, CloseNotifier: cn, Pusher: pu, Flusher: fl, ReaderFrom: rf }
        }
        _ => {
            return struct { export http::ResponseWriter } { ResponseWriter: t }
        }
    }
}
