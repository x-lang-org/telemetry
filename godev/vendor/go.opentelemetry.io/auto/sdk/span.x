// Copyright The OpenTelemetry Authors
// SPDX-License-Identifier: Apache-2.0

module sdk

import encoding.json
import fmt
import math
import reflect
import runtime
import strings
import sync
import sync.atomic
import time
import unicode.utf8
import "go.opentelemetry.io/otel/attribute"
import "go.opentelemetry.io/otel/codes"
import "go.opentelemetry.io/otel/semconv/v1.37.0" as semconv
import "go.opentelemetry.io/otel/trace"
import "go.opentelemetry.io/otel/trace/noop"
import "go.opentelemetry.io/auto/sdk/internal/telemetry"

struct Span {
    export noop::Span,
    span_context_field: trace::SpanContext,
    sampled: atomic::Bool,
    mu: sync::Mutex,
    traces: &telemetry::Traces,
    span: &telemetry::Span,
}

export function (s: &Span).span_context() -> trace::SpanContext {
    if s == nil {
        return trace::SpanContext {}
    }
    return s.span_context_field
}

export function (s: &Span).is_recording() -> boolean {
    if s == nil {
        return false
    }
    return s.sampled.load()
}

export function (mutable s: &Span).set_status(c: codes::Code, msg: string) {
    if (s == nil) or not s.sampled.load() {
        return
    }
    s.mu.lock()
    defer s.mu.unlock()
    if s.span.status == nil {
        s.span.status = &telemetry::Status {}
    }
    s.span.status.message = msg
    when c is {
        codes::UNSET => {
            s.span.status.code = telemetry::STATUS_CODE_UNSET
        }
        codes::ERROR => {
            s.span.status.code = telemetry::STATUS_CODE_ERROR
        }
        codes::OK => {
            s.span.status.code = telemetry::STATUS_CODE_OK
        }
    }
}

export function (mutable s: &Span).set_attributes(attrs: [attribute::KeyValue]...) {
    if (s == nil) or not s.sampled.load() {
        return
    }
    s.mu.lock()
    defer s.mu.unlock()
    let limit = max_span.attrs
    if limit == 0 {
        let n = (attrs.length() as int64)
        if n > 0 {
            s.span.dropped_attrs += (min(n, math::MAX_UINT32) as uint32)
        }
        return
    }
    let mutable m = ({string: integer})::new()
    for (i, a) in s.span.attrs {
        m[a.key] = i
    }
    for a_1 in attrs {
        let val = conv_attr_value(a_1.value)
        if val.empty() {
            s.span.dropped_attrs += 1
            continue
        }
        {
            let (idx, ok) = m[(a_1.key as string)]
            if ok {
                s.span.attrs[idx] = telemetry::Attr { key: (a_1.key as string), value: val }
            } else if (limit < 0) or (s.span.attrs.length() < limit) {
                s.span.attrs = s.span.attrs.appending(telemetry::Attr { key: (a_1.key as string), value: val })
                m[(a_1.key as string)] = s.span.attrs.length() - 1
            } else {
                s.span.dropped_attrs += 1
            }
        }
    }
}

// convCappedAttrs converts up to limit attrs into a []telemetry.Attr. The
// number of dropped attributes is also returned.
function conv_capped_attrs(mutable limit: integer, attrs: [attribute::KeyValue]) -> ([telemetry::Attr], uint32) {
    let mutable n = attrs.length()
    if limit == 0 {
        let mutable out: uint32 = 0
        if n > 0 {
            out = (min((n as int64), math::MAX_UINT32) as uint32)
        }
        return (nil, out)
    }
    if limit < 0 {
        return (conv_attrs(attrs), 0)
    }
    if n < 0 {
        n = 0
    }
    limit = min(n, limit)
    return (conv_attrs(attrs[..<limit]), ((n - limit) as uint32))
}

function conv_attrs(attrs: [attribute::KeyValue]) -> [telemetry::Attr] {
    if attrs.length() == 0 {
        return nil
    }
    let mutable out = ([telemetry::Attr])::with_capacity(attrs.length())
    for attr in attrs {
        let key = (attr.key as string)
        let val = conv_attr_value(attr.value)
        if val.empty() {
            continue
        }
        out = out.appending(telemetry::Attr { key: key, value: val })
    }
    return out
}

function conv_attr_value(value: attribute::Value) -> telemetry::Value {
    when value.type() is {
        attribute::BOOL => {
            return telemetry::bool_value(value.as_bool())
        }
        attribute::INT64 => {
            return telemetry::int64_value(value.as_int64())
        }
        attribute::FLOAT64 => {
            return telemetry::float64_value(value.as_float64())
        }
        attribute::STRING => {
            let mutable v = truncate(max_span.attr_value_len, value.as_string())
            return telemetry::string_value(v)
        }
        attribute::BOOLSLICE => {
            let slice = value.as_bool_slice()
            let mutable out = ([telemetry::Value])::with_capacity(slice.length())
            for v_1 in slice {
                out = out.appending(telemetry::bool_value(v_1))
            }
            return telemetry::slice_value(out...)
        }
        attribute::INT64_SLICE => {
            let slice_1 = value.as_int64_slice()
            let mutable out_1 = ([telemetry::Value])::with_capacity(slice_1.length())
            for v_2 in slice_1 {
                out_1 = out_1.appending(telemetry::int64_value(v_2))
            }
            return telemetry::slice_value(out_1...)
        }
        attribute::FLOAT64_SLICE => {
            let slice_2 = value.as_float64_slice()
            let mutable out_2 = ([telemetry::Value])::with_capacity(slice_2.length())
            for v_3 in slice_2 {
                out_2 = out_2.appending(telemetry::float64_value(v_3))
            }
            return telemetry::slice_value(out_2...)
        }
        attribute::STRINGSLICE => {
            let slice_3 = value.as_string_slice()
            let mutable out_3 = ([telemetry::Value])::with_capacity(slice_3.length())
            for v_4 in slice_3 {
                v_4 = truncate(max_span.attr_value_len, v_4)
                out_3 = out_3.appending(telemetry::string_value(v_4))
            }
            return telemetry::slice_value(out_3...)
        }
    }
    return telemetry::Value {}
}

// truncate returns a truncated version of s such that it contains less than
// the limit number of characters. Truncation is applied by returning the limit
// number of valid characters contained in s.
//
// If limit is negative, it returns the original string.
//
// UTF-8 is supported. When truncating, all invalid characters are dropped
// before applying truncation.
//
// If s already contains less than the limit number of bytes, it is returned
// unchanged. No invalid characters are removed.
function truncate(limit: integer, mutable s: string) -> string {
    if (limit < 0) or (s.length() <= limit) {
        return s
    }
    let b: strings::Builder = strings::Builder {}
    let mutable count = 0
    for (i, c) in s {
        if c != utf8::RUNE_ERROR {
            count += 1
            if count > limit {
                return s[..<i]
            }
            continue
        }
        let (_, size) = utf8::decode_rune_in_string(s[i..])
        if size == 1 {
            b.grow(s.length() - 1)
            (_, _) = b.write_string(s[..<i])
            s = s[i..]
            break
        }
    }
    if b.cap() == 0 {
        return s
    }
    {
        let mutable i_1 = 0
        while (i_1 < s.length()) and (count < limit) {
            let c_1 = s[i_1]
            if c_1 < utf8::RUNE_SELF {
                _ = b.write_byte(c_1)
                i_1 += 1
                count += 1
                continue
            }
            let (_, size_1) = utf8::decode_rune_in_string(s[i_1..])
            if size_1 == 1 {
                i_1 += 1
                continue
            }
            (_, _) = b.write_string(s[i_1..<i_1 + size_1])
            i_1 += size_1
            count += 1
        }
    }
    return b.string()
}

export function (s: &Span).end(opts: [trace::SpanEndOption]...) {
    if (s == nil) or not s.sampled.swap(false) {
        return
    }
    s.ended(s.end_1(opts))
}

function (mutable s: &Span).end_1(opts: [trace::SpanEndOption]) -> [byte] {
    s.mu.lock()
    defer s.mu.unlock()
    let cfg = trace::new_span_end_config(opts...)
    {
        let t = cfg.timestamp()
        if not t.is_zero() {
            s.span.end_time = cfg.timestamp()
        } else {
            s.span.end_time = time::now()
        }
    }
    let (b, _) = json::marshal(s.traces)
    return b
}

// Expected to be implemented in eBPF.
//
//x:noinline
function (self_recv: &Span).ended(buf: [byte]) {
    ended(buf)
}

// ended is used for testing.
let ended = function(_: [byte]) {
}

export function (s: &Span).record_error(err: Error, opts: [trace::EventOption]...) {
    if (s == nil) or (err == nil) or not s.sampled.load() {
        return
    }
    let cfg = trace::new_event_config(opts...)
    let mutable attrs = cfg.attributes()
    attrs = attrs.appending_all([semconv::exception_type(type_str(err)), semconv::exception_message(err.error())])
    if cfg.stack_trace() {
        let buf = ([byte])::with_length(2048)
        let n = runtime::stack(buf, false)
        attrs = attrs.appending(semconv::exception_stacktrace((buf[0..<n] as string)))
    }
    s.mu.lock()
    defer s.mu.unlock()
    s.add_event_1(semconv::EXCEPTION_EVENT_NAME, cfg.timestamp(), attrs)
}

function type_str(i: any) -> string {
    let t = reflect::type_of(i)
    if (t.pkg_path() == "") and (t.name() == "") {
        return t.string()
    }
    return fmt::sprintf("%s.%s", t.pkg_path(), t.name())
}

export function (s: &Span).add_event(name: string, opts: [trace::EventOption]...) {
    if (s == nil) or not s.sampled.load() {
        return
    }
    let cfg = trace::new_event_config(opts...)
    s.mu.lock()
    defer s.mu.unlock()
    s.add_event_1(name, cfg.timestamp(), cfg.attributes())
}

// addEvent adds an event with name and attrs at tStamp to the span. The span
// lock (s.mu) needs to be held by the caller.
function (mutable s: &Span).add_event_1(name: string, t_stamp: time::Time, attrs: [attribute::KeyValue]) {
    let limit = max_span.events
    if limit == 0 {
        s.span.dropped_events += 1
        return
    }
    if (limit > 0) and (s.span.events.length() == limit) {
        s.span.events[..<limit - 1].copy_from(s.span.events[1..])
        s.span.events = s.span.events[..<limit - 1]
        s.span.dropped_events += 1
    }
    let mutable e = &telemetry::SpanEvent { time: t_stamp, name: name }
    (e.attrs, e.dropped_attrs) = conv_capped_attrs(max_span.event_attrs, attrs)
    s.span.events = s.span.events.appending(e)
}

export function (mutable s: &Span).add_link(link: trace::Link) {
    if (s == nil) or not s.sampled.load() {
        return
    }
    let l = max_span.links
    s.mu.lock()
    defer s.mu.unlock()
    if l == 0 {
        s.span.dropped_links += 1
        return
    }
    if (l > 0) and (s.span.links.length() == l) {
        s.span.links[..<l - 1].copy_from(s.span.links[1..])
        s.span.links = s.span.links[..<l - 1]
        s.span.dropped_links += 1
    }
    s.span.links = s.span.links.appending(conv_link(link))
}

function conv_links(links: [trace::Link]) -> [&telemetry::SpanLink] {
    let mutable out = ([&telemetry::SpanLink])::with_capacity(links.length())
    for link in links {
        out = out.appending(conv_link(link))
    }
    return out
}

function conv_link(link: trace::Link) -> &telemetry::SpanLink {
    let mutable l = &telemetry::SpanLink { trace_id: (link.span_context.trace_id() as telemetry::TraceID), span_id: (link.span_context.span_id() as telemetry::SpanID), trace_state: link.span_context.trace_state().string(), flags: (link.span_context.trace_flags() as uint32) }
    (l.attrs, l.dropped_attrs) = conv_capped_attrs(max_span.link_attrs, link.attributes)
    return l
}

export function (mutable s: &Span).set_name(name: string) {
    if (s == nil) or not s.sampled.load() {
        return
    }
    s.mu.lock()
    defer s.mu.unlock()
    s.span.name = name
}

export function (self_recv: &Span).tracer_provider() -> trace::TracerProvider {
    return tracer_provider()
}
