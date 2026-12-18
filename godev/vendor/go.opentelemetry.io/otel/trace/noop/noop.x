// Copyright The OpenTelemetry Authors
// SPDX-License-Identifier: Apache-2.0

// Package noop provides an implementation of the OpenTelemetry trace API that
// produces no telemetry and minimizes used computation resources.
//
// Using this package to implement the OpenTelemetry trace API will effectively
// disable OpenTelemetry.
//
// This implementation can be embedded in other implementations of the
// OpenTelemetry trace API. Doing so will mean the implementation defaults to
// no operation for methods it does not implement.

module noop

import context
import "go.opentelemetry.io/otel/attribute"
import "go.opentelemetry.io/otel/codes"
import "go.opentelemetry.io/otel/trace"
import "go.opentelemetry.io/otel/trace/embedded"

let _: trace::TracerProvider = TracerProvider {}
let _: trace::Tracer = Tracer {}
let _: trace::Span = Span {}

// TracerProvider is an OpenTelemetry No-Op TracerProvider.
export struct TracerProvider {
    export embedded::TracerProvider,
}

// NewTracerProvider returns a TracerProvider that does not record any telemetry.
export function new_tracer_provider() -> TracerProvider {
    return TracerProvider {}
}

// Tracer returns an OpenTelemetry Tracer that does not record any telemetry.
export function (self_recv: TracerProvider).tracer(_: string, _: [trace::TracerOption]...) -> trace::Tracer {
    return Tracer {}
}

// Tracer is an OpenTelemetry No-Op Tracer.
export struct Tracer {
    export embedded::Tracer,
}

// Start creates a span. The created span will be set in a child context of ctx
// and returned with the span.
//
// If ctx contains a span context, the returned span will also contain that
// span context. If the span context in ctx is for a non-recording span, that
// span instance will be returned directly.
export function (self_recv: Tracer).start(ctx: context::Context, _: string, _: [trace::SpanStartOption]...) -> (context::Context, trace::Span) {
    let mutable span = trace::span_from_context(ctx)
    let zero_sc: trace::SpanContext = trace::SpanContext {}
    {
        let sc = span.span_context()
        if not sc.equal(zero_sc) {
            if not span.is_recording() {
                return (ctx, span)
            }
            span = Span { sc: sc }
        } else {
            span = noop_span_instance
        }
    }
    return (trace::context_with_span(ctx, span), span)
}

let noop_span_instance: trace::Span = Span {}

// Span is an OpenTelemetry No-Op Span.
export struct Span {
    export embedded::Span,
    sc: trace::SpanContext,
}

// SpanContext returns an empty span context.
export function (s: Span).span_context() -> trace::SpanContext {
    return s.sc
}

// IsRecording always returns false.
export function (self_recv: Span).is_recording() -> boolean {
    return false
}

// SetStatus does nothing.
export function (self_recv: Span).set_status(_: codes::Code, _: string) {
}

// SetAttributes does nothing.
export function (self_recv: Span).set_attributes(_: [attribute::KeyValue]...) {
}

// End does nothing.
export function (self_recv: Span).end(_: [trace::SpanEndOption]...) {
}

// RecordError does nothing.
export function (self_recv: Span).record_error(_: Error, _: [trace::EventOption]...) {
}

// AddEvent does nothing.
export function (self_recv: Span).add_event(_: string, _: [trace::EventOption]...) {
}

// AddLink does nothing.
export function (self_recv: Span).add_link(_: trace::Link) {
}

// SetName does nothing.
export function (self_recv: Span).set_name(_: string) {
}

// TracerProvider returns a No-Op TracerProvider.
export function (self_recv: Span).tracer_provider() -> trace::TracerProvider {
    return TracerProvider {}
}
