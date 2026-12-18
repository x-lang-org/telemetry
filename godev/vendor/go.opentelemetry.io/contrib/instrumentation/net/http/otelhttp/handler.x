// Copyright The OpenTelemetry Authors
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

module otelhttp

import io
import net.http
import time
import "github.com/felixge/httpsnoop"
import "go.opentelemetry.io/contrib/instrumentation/net/http/otelhttp/internal/semconvutil"
import "go.opentelemetry.io/otel"
import "go.opentelemetry.io/otel/attribute"
import "go.opentelemetry.io/otel/metric"
import "go.opentelemetry.io/otel/propagation"
import "go.opentelemetry.io/otel/semconv/v1.17.0" as semconv
import "go.opentelemetry.io/otel/trace"

// middleware is an http middleware which wraps the next handler in a span.
struct Middleware {
    operation: string,
    server: string,
    tracer: trace::Tracer,
    meter: metric::Meter,
    propagators: propagation::TextMapPropagator,
    span_start_options: [trace::SpanStartOption],
    read_event: boolean,
    write_event: boolean,
    filters: [Filter],
    span_name_formatter: (string, &http::Request) -> string,
    counters: {string: metric::Int64Counter},
    value_recorders: {string: metric::Float64Histogram},
    public_endpoint: boolean,
    public_endpoint_fn: (&http::Request) -> boolean,
}

function default_handler_formatter(operation: string, _: &http::Request) -> string {
    return operation
}

// NewHandler wraps the passed handler in a span named after the operation and
// enriches it with metrics.
export function new_handler(handler: http::Handler, operation: string, opts: [Option]...) -> http::Handler {
    return new_middleware(operation, opts...)(handler)
}

// NewMiddleware returns a tracing and metrics instrumentation middleware.
// The handler returned by the middleware wraps a handler
// in a span named after the operation and enriches it with metrics.
export function new_middleware(operation: string, opts: [Option]...) -> (http::Handler) -> http::Handler {
    let h = Middleware { operation: operation }
    let default_opts = ([Option]) { with_span_options(trace::with_span_kind(trace::SPAN_KIND_SERVER)), with_span_name_formatter(default_handler_formatter) }
    let c = new_config(default_opts.extend(opts)...)
    h.configure(c)
    h.create_measures()
    return function(next: http::Handler) -> http::Handler {
        return (function(w: http::ResponseWriter, r: &http::Request) {
            h.serve_http(w, r, next)
        } as http::HandlerFunc)
    }
}

function (mutable h: &Middleware).configure(c: &Config) {
    h.tracer = c.tracer
    h.meter = c.meter
    h.propagators = c.propagators
    h.span_start_options = c.span_start_options
    h.read_event = c.read_event
    h.write_event = c.write_event
    h.filters = c.filters
    h.span_name_formatter = c.span_name_formatter
    h.public_endpoint = c.public_endpoint
    h.public_endpoint_fn = c.public_endpoint_fn
    h.server = c.server_name
}

function handle_err(err: Error) {
    if err != nil {
        otel::handle(err)
    }
}

function (mutable h: &Middleware).create_measures() {
    h.counters = ({string: metric::Int64Counter})::new()
    h.value_recorders = ({string: metric::Float64Histogram})::new()
    let (request_bytes_counter, mutable err) = h.meter.int64_counter(REQUEST_CONTENT_LENGTH, metric::with_unit("By"), metric::with_description("Measures the size of HTTP request content length (uncompressed)"))
    handle_err(err)
    let (response_bytes_counter, _tmp) = h.meter.int64_counter(RESPONSE_CONTENT_LENGTH, metric::with_unit("By"), metric::with_description("Measures the size of HTTP response content length (uncompressed)"))
    err = _tmp
    handle_err(err)
    let (server_latency_measure, _tmp_1) = h.meter.float64_histogram(SERVER_LATENCY, metric::with_unit("ms"), metric::with_description("Measures the duration of HTTP request handling"))
    err = _tmp_1
    handle_err(err)
    h.counters[REQUEST_CONTENT_LENGTH] = request_bytes_counter
    h.counters[RESPONSE_CONTENT_LENGTH] = response_bytes_counter
    h.value_recorders[SERVER_LATENCY] = server_latency_measure
}

// serveHTTP sets up tracing and calls the given next http.Handler with the span
// context injected into the request context.
function (h: &Middleware).serve_http(mutable w: http::ResponseWriter, mutable r: &http::Request, next: http::Handler) {
    let request_start_time = time::now()
    for f in h.filters {
        if not f(r) {
            next.serve_http(w, r)
            return
        }
    }
    let mutable ctx = h.propagators.extract(r.context(), (r.header as propagation::HeaderCarrier))
    let mutable opts = ([trace::SpanStartOption]) { trace::with_attributes(semconvutil::http_server_request(h.server, r)...) }
    if h.server != "" {
        let host_attr = semconv::net_host_name(h.server)
        opts = opts.appending(trace::with_attributes(host_attr))
    }
    opts = opts.extend(h.span_start_options)
    if h.public_endpoint or ((h.public_endpoint_fn != nil) and h.public_endpoint_fn(r.with_context(ctx))) {
        opts = opts.appending(trace::with_new_root())
        {
            let s = trace::span_context_from_context(ctx)
            if s.is_valid() and s.is_remote() {
                opts = opts.appending(trace::with_links(trace::Link { span_context: s }))
            }
        }
    }
    let mutable tracer = h.tracer
    if tracer == nil {
        {
            let span = trace::span_from_context(r.context())
            if span.span_context().is_valid() {
                tracer = new_tracer(span.tracer_provider())
            } else {
                tracer = new_tracer(otel::get_tracer_provider())
            }
        }
    }
    let (_tmp, span_1) = tracer.start(ctx, h.span_name_formatter(h.operation, r), opts...)
    ctx = _tmp
    defer span_1.end()
    let mutable read_record_func = function(_: int64) {
    }
    if h.read_event {
        read_record_func = function(n: int64) {
            span_1.add_event("read", trace::with_attributes(READ_BYTES_KEY.int64(n)))
        }
    }
    let mutable bw: BodyWrapper = BodyWrapper {}
    if (r.body != nil) and (r.body != http::no_body) {
        bw.ReadCloser = r.body
        bw.record = read_record_func
        r.body = &bw
    }
    let mutable write_record_func = function(_: int64) {
    }
    if h.write_event {
        write_record_func = function(n_1: int64) {
            span_1.add_event("write", trace::with_attributes(WROTE_BYTES_KEY.int64(n_1)))
        }
    }
    let rww = &RespWriterWrapper { ResponseWriter: w, record: write_record_func, ctx: ctx, props: h.propagators, status_code: http::STATUS_OK }
    w = httpsnoop::wrap(w, httpsnoop::Hooks { header: function(_: httpsnoop::HeaderFunc) -> httpsnoop::HeaderFunc {
        return rww.header
    }, write: function(_: httpsnoop::WriteFunc) -> httpsnoop::WriteFunc {
        return rww.write
    }, write_header: function(_: httpsnoop::WriteHeaderFunc) -> httpsnoop::WriteHeaderFunc {
        return rww.write_header
    } })
    let labeler = &Labeler {}
    ctx = inject_labeler(ctx, labeler)
    next.serve_http(w, r.with_context(ctx))
    set_after_serve_attributes(span_1, bw.read_field, rww.written, rww.status_code, bw.err, rww.err)
    let mutable attributes = labeler.get().extend(semconvutil::http_server_request_metrics(h.server, r))
    if rww.status_code > 0 {
        attributes = attributes.appending(semconv::http_status_code(rww.status_code))
    }
    let o = metric::with_attributes(attributes...)
    h.counters[REQUEST_CONTENT_LENGTH].add(ctx, bw.read_field, o)
    h.counters[RESPONSE_CONTENT_LENGTH].add(ctx, rww.written, o)
    let elapsed_time = (time::since(request_start_time) as float) / (time::MILLISECOND as float)
    h.value_recorders[SERVER_LATENCY].record(ctx, elapsed_time, o)
}

function set_after_serve_attributes(span: trace::Span, read: int64, wrote: int64, status_code: integer, rerr: Error, werr: Error) {
    let mutable attributes = ([attribute::KeyValue])::with_length(0)
    if read > 0 {
        attributes = attributes.appending(READ_BYTES_KEY.int64(read))
    }
    if (rerr != nil) and (rerr != io::eof) {
        attributes = attributes.appending(READ_ERROR_KEY.string(rerr.error()))
    }
    if wrote > 0 {
        attributes = attributes.appending(WROTE_BYTES_KEY.int64(wrote))
    }
    if status_code > 0 {
        attributes = attributes.appending(semconv::http_status_code(status_code))
    }
    span.set_status(semconvutil::http_server_status(status_code))
    if (werr != nil) and (werr != io::eof) {
        attributes = attributes.appending(WRITE_ERROR_KEY.string(werr.error()))
    }
    span.set_attributes(attributes...)
}

// WithRouteTag annotates spans and metrics with the provided route name
// with HTTP route attribute.
export function with_route_tag(route: string, h: http::Handler) -> http::Handler {
    return (function(w: http::ResponseWriter, r: &http::Request) {
        let attr = semconv::HTTP_ROUTE_KEY.string(route)
        let span = trace::span_from_context(r.context())
        span.set_attributes(attr)
        let (labeler, _) = labeler_from_context(r.context())
        labeler.add(attr)
        h.serve_http(w, r)
    } as http::HandlerFunc)
}
