// Copyright The OpenTelemetry Authors
// SPDX-License-Identifier: Apache-2.0

module sdk

import context
import math
import time
import "go.opentelemetry.io/otel/trace"
import "go.opentelemetry.io/otel/trace/noop"
import "go.opentelemetry.io/auto/sdk/internal/telemetry"

struct Tracer {
    export noop::Tracer,
    name: string,
    schema_url: string,
    version: string,
}

let _: trace::Tracer = Tracer {}

export function (t: Tracer).start(mutable ctx: context::Context, name: string, opts: [trace::SpanStartOption]...) -> (context::Context, trace::Span) {
    let psc: trace::SpanContext = trace::SpanContext {}
    let sc: trace::SpanContext = trace::SpanContext {}
    let sampled = true
    let mutable span = &Span {}
    t.start_1(ctx, span, &psc, &sampled, &sc)
    span.sampled.store(sampled)
    span.span_context_field = sc
    ctx = trace::context_with_span(ctx, span)
    if sampled {
        let cfg = trace::new_span_start_config(opts...)
        (span.traces, span.span) = t.traces(name, cfg, span.span_context_field, psc)
    }
    return (ctx, span)
}

// Expected to be implemented in eBPF.
//
//x:noinline
function (t: &Tracer).start_1(ctx: context::Context, span_ptr: &Span, psc: &trace::SpanContext, sampled: &boolean, sc: &trace::SpanContext) {
    start(ctx, span_ptr, psc, sampled, sc)
}

// start is used for testing.
let start = function(_: context::Context, _: &Span, _: &trace::SpanContext, _: &boolean, _: &trace::SpanContext) {
}

let int_to_uint32_bound = min(math::MAX_INT, math::MAX_UINT32)

function (t: Tracer).traces(name: string, cfg: trace::SpanConfig, sc: trace::SpanContext, psc: trace::SpanContext) -> (&telemetry::Traces, &telemetry::Span) {
    let mutable span = &telemetry::Span { trace_id: (sc.trace_id() as telemetry::TraceID), span_id: (sc.span_id() as telemetry::SpanID), flags: (sc.trace_flags() as uint32), trace_state: sc.trace_state().string(), parent_span_id: (psc.span_id() as telemetry::SpanID), name: name, kind: span_kind(cfg.span_kind()) }
    (span.attrs, span.dropped_attrs) = conv_capped_attrs(max_span.attrs, cfg.attributes())
    let mutable links = cfg.links()
    {
        let limit = max_span.links
        if limit == 0 {
            let n = links.length()
            if n > 0 {
                let bounded = max(min(n, int_to_uint32_bound), 0)
                span.dropped_links = (bounded as uint32)
            }
        } else {
            if limit > 0 {
                let n_1 = max(links.length() - limit, 0)
                let bounded_1 = min(n_1, int_to_uint32_bound)
                span.dropped_links = (bounded_1 as uint32)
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

function span_kind(kind: trace::SpanKind) -> telemetry::SpanKind {
    when kind is {
        trace::SPAN_KIND_INTERNAL => {
            return telemetry::SPAN_KIND_INTERNAL
        }
        trace::SPAN_KIND_SERVER => {
            return telemetry::SPAN_KIND_SERVER
        }
        trace::SPAN_KIND_CLIENT => {
            return telemetry::SPAN_KIND_CLIENT
        }
        trace::SPAN_KIND_PRODUCER => {
            return telemetry::SPAN_KIND_PRODUCER
        }
        trace::SPAN_KIND_CONSUMER => {
            return telemetry::SPAN_KIND_CONSUMER
        }
    }
    return (0 as telemetry::SpanKind)
}
