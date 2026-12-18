// Copyright The OpenTelemetry Authors
// SPDX-License-Identifier: Apache-2.0

module trace

import context
import encoding.json
import fmt
import math
import os
import reflect
import runtime
import strconv
import strings
import sync
import sync.atomic
import time
import unicode.utf8
import "go.opentelemetry.io/otel/attribute"
import "go.opentelemetry.io/otel/codes"
import "go.opentelemetry.io/otel/semconv/v1.43.0" as semconv
import "go.opentelemetry.io/otel/trace/embedded"
import "go.opentelemetry.io/otel/trace/internal/telemetry"

// newAutoTracerProvider returns an auto-instrumentable [trace.TracerProvider].
// If an [go.opentelemetry.io/auto.Instrumentation] is configured to instrument
// the process using the returned TracerProvider, all of the telemetry it
// produces will be processed and handled by that Instrumentation. By default,
// if no Instrumentation instruments the TracerProvider it will not generate
// any trace telemetry.
function new_auto_tracer_provider() -> TracerProvider {
    return tracer_provider_instance
}

let tracer_provider_instance = &AutoTracerProvider {}

struct AutoTracerProvider {
    export embedded::TracerProvider,
}

let _: TracerProvider = AutoTracerProvider {}

export function (self_recv: AutoTracerProvider).tracer(name: string, opts: [TracerOption]...) -> Tracer {
    let cfg = new_tracer_config(opts...)
    return AutoTracer { name: name, version: cfg.instrumentation_version(), schema_url: cfg.schema_url() }
}

struct AutoTracer {
    export embedded::Tracer,
    name: string,
    schema_url: string,
    version: string,
}

let _: Tracer = AutoTracer {}

export function (t: AutoTracer).start(mutable ctx: context::Context, name: string, opts: [SpanStartOption]...) -> (context::Context, Span) {
    let psc: SpanContext = SpanContext {}
    let sc: SpanContext = SpanContext {}
    let sampled = true
    let mutable span = &AutoSpan {}
    t.start_1(ctx, span, &psc, &sampled, &sc)
    span.sampled.store(sampled)
    span.span_context_field = sc
    ctx = context_with_span(ctx, span)
    if sampled {
        let cfg = new_span_start_config(opts...)
        (span.traces, span.span) = t.traces(name, cfg, span.span_context_field, psc)
    }
    return (ctx, span)
}

// Expected to be implemented in eBPF.
//
//x:noinline
function (self_recv: &AutoTracer).start_1(ctx: context::Context, span_ptr: &AutoSpan, psc: &SpanContext, sampled: &boolean, sc: &SpanContext) {
    start(ctx, span_ptr, psc, sampled, sc)
}

// start is used for testing.
let start = function(_: context::Context, _: &AutoSpan, _: &SpanContext, _: &boolean, _: &SpanContext) {
}

function (t: AutoTracer).traces(name: string, cfg: SpanConfig, sc: SpanContext, psc: SpanContext) -> (&telemetry::Traces, &telemetry::Span) {
    let mutable span = &telemetry::Span { trace_id: (sc.trace_id() as telemetry::TraceID), span_id: (sc.span_id() as telemetry::SpanID), flags: (sc.trace_flags() as uint32), trace_state: sc.trace_state().string(), parent_span_id: (psc.span_id() as telemetry::SpanID), name: name, kind: span_kind(cfg.span_kind()) }
    (span.attrs, span.dropped_attrs) = conv_capped_attrs(max_span.attrs, cfg.attributes())
    let mutable links = cfg.links()
    {
        let limit = max_span.links
        if limit == 0 {
            let n = (links.length() as int64)
            if n > 0 {
                span.dropped_links = (min(n, math::MAX_UINT32) as uint32)
            }
        } else {
            if limit > 0 {
                let n_1 = (max(links.length() - limit, 0) as int64)
                span.dropped_links = (min(n_1, math::MAX_UINT32) as uint32)
                links = links[n_1..]
            }
            span.links = conv_links(links)
        }
    }
    {
        let t_1 = cfg.timestamp()
        if not t_1.is_zero() {
            span.start_time = cfg.timestamp()
        } else {
            span.start_time = time::now()
        }
    }
    return (&telemetry::Traces { resource_spans: ([&telemetry::ResourceSpans]) { &telemetry::ResourceSpans { scope_spans: ([&telemetry::ScopeSpans]) { &telemetry::ScopeSpans { scope: &telemetry::Scope { name: t.name, version: t.version }, spans: ([&telemetry::Span]) { span }, schema_url: t.schema_url } } } } }, span)
}

function span_kind(kind: SpanKind) -> telemetry::SpanKind {
    when kind is {
        SPAN_KIND_INTERNAL => {
            return telemetry::SPAN_KIND_INTERNAL
        }
        SPAN_KIND_SERVER => {
            return telemetry::SPAN_KIND_SERVER
        }
        SPAN_KIND_CLIENT => {
            return telemetry::SPAN_KIND_CLIENT
        }
        SPAN_KIND_PRODUCER => {
            return telemetry::SPAN_KIND_PRODUCER
        }
        SPAN_KIND_CONSUMER => {
            return telemetry::SPAN_KIND_CONSUMER
        }
    }
    return (0 as telemetry::SpanKind)
}

struct AutoSpan {
    export embedded::Span,
    span_context_field: SpanContext,
    sampled: atomic::Bool,
    mu: sync::Mutex,
    traces: &telemetry::Traces,
    span: &telemetry::Span,
}

export function (s: &AutoSpan).span_context() -> SpanContext {
    if s == nil {
        return SpanContext {}
    }
    return s.span_context_field
}

export function (s: &AutoSpan).is_recording() -> boolean {
    if s == nil {
        return false
    }
    return s.sampled.load()
}

export function (mutable s: &AutoSpan).set_status(c: codes::Code, msg: string) {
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

export function (mutable s: &AutoSpan).set_attributes(attrs: [attribute::KeyValue]...) {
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
        attribute::BYTESLICE => {
            let s = value.as_string()
            if (max_span.attr_value_len >= 0) and (s.length() > max_span.attr_value_len) {
                return telemetry::bytes_value((s[..<max_span.attr_value_len] as [byte]))
            }
            return telemetry::bytes_value((s as [byte]))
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
        attribute::SLICE => {
            let slice_4 = value.as_slice()
            let mutable out_4 = ([telemetry::Value])::with_capacity(slice_4.length())
            for v_5 in slice_4 {
                out_4 = out_4.appending(conv_attr_value(v_5))
            }
            return telemetry::slice_value(out_4...)
        }
        attribute::MAP => {
            let kvs = value.as_map()
            let mutable out_5 = ([telemetry::Attr])::with_capacity(kvs.length())
            for kv in kvs {
                out_5 = out_5.appending(telemetry::Attr { key: (kv.key as string), value: conv_attr_value(kv.value) })
            }
            return telemetry::map_value(out_5...)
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

export function (s: &AutoSpan).end(opts: [SpanEndOption]...) {
    if (s == nil) or not s.sampled.swap(false) {
        return
    }
    s.ended(s.end_1(opts))
}

function (mutable s: &AutoSpan).end_1(opts: [SpanEndOption]) -> [byte] {
    s.mu.lock()
    defer s.mu.unlock()
    let cfg = new_span_end_config(opts...)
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
function (self_recv: &AutoSpan).ended(buf: [byte]) {
    ended(buf)
}

// ended is used for testing.
let ended = function(_: [byte]) {
}

export function (s: &AutoSpan).record_error(err: Error, opts: [EventOption]...) {
    if (s == nil) or (err == nil) or not s.sampled.load() {
        return
    }
    let cfg = new_event_config(opts...)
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

export function (s: &AutoSpan).add_event(name: string, opts: [EventOption]...) {
    if (s == nil) or not s.sampled.load() {
        return
    }
    let cfg = new_event_config(opts...)
    s.mu.lock()
    defer s.mu.unlock()
    s.add_event_1(name, cfg.timestamp(), cfg.attributes())
}

// addEvent adds an event with name and attrs at tStamp to the span. The span
// lock (s.mu) needs to be held by the caller.
function (mutable s: &AutoSpan).add_event_1(name: string, t_stamp: time::Time, attrs: [attribute::KeyValue]) {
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

export function (mutable s: &AutoSpan).add_link(link: Link) {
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

function conv_links(links: [Link]) -> [&telemetry::SpanLink] {
    let mutable out = ([&telemetry::SpanLink])::with_capacity(links.length())
    for link in links {
        out = out.appending(conv_link(link))
    }
    return out
}

function conv_link(link: Link) -> &telemetry::SpanLink {
    let mutable l = &telemetry::SpanLink { trace_id: (link.span_context.trace_id() as telemetry::TraceID), span_id: (link.span_context.span_id() as telemetry::SpanID), trace_state: link.span_context.trace_state().string(), flags: (link.span_context.trace_flags() as uint32) }
    (l.attrs, l.dropped_attrs) = conv_capped_attrs(max_span.link_attrs, link.attributes)
    return l
}

export function (mutable s: &AutoSpan).set_name(name: string) {
    if (s == nil) or not s.sampled.load() {
        return
    }
    s.mu.lock()
    defer s.mu.unlock()
    s.span.name = name
}

export function (self_recv: &AutoSpan).tracer_provider() -> TracerProvider {
    return new_auto_tracer_provider()
}

// maxSpan are the span limits resolved during startup.
let max_span = new_span_limits()

struct SpanLimits {
    export attrs: integer `json:"Attrs" xml:"Attrs,xdefault"`,
    export attr_value_len: integer `json:"AttrValueLen" xml:"AttrValueLen,xdefault"`,
    export events: integer `json:"Events" xml:"Events,xdefault"`,
    export event_attrs: integer `json:"EventAttrs" xml:"EventAttrs,xdefault"`,
    export links: integer `json:"Links" xml:"Links,xdefault"`,
    export link_attrs: integer `json:"LinkAttrs" xml:"LinkAttrs,xdefault"`,
}

function new_span_limits() -> SpanLimits {
    return SpanLimits { attrs: first_env(128, "OTEL_SPAN_ATTRIBUTE_COUNT_LIMIT", "OTEL_ATTRIBUTE_COUNT_LIMIT"), attr_value_len: first_env(-1, "OTEL_SPAN_ATTRIBUTE_VALUE_LENGTH_LIMIT", "OTEL_ATTRIBUTE_VALUE_LENGTH_LIMIT"), events: first_env(128, "OTEL_SPAN_EVENT_COUNT_LIMIT"), event_attrs: first_env(128, "OTEL_EVENT_ATTRIBUTE_COUNT_LIMIT"), links: first_env(128, "OTEL_SPAN_LINK_COUNT_LIMIT"), link_attrs: first_env(128, "OTEL_LINK_ATTRIBUTE_COUNT_LIMIT") }
}

// firstEnv returns the parsed integer value of the first matching environment
// variable from keys. The defaultVal is returned if the value is not an
// integer or no match is found.
function first_env(default_val: integer, keys: [string]...) -> integer {
    for key in keys {
        let str_v = os::getenv(key)
        if str_v == "" {
            continue
        }
        let (v, err) = strconv::atoi(str_v)
        if err == nil {
            return v
        }
    }
    return default_val
}
