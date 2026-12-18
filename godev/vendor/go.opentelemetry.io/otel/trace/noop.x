// Copyright The OpenTelemetry Authors
// SPDX-License-Identifier: Apache-2.0

module trace

import context
import "go.opentelemetry.io/otel/attribute"
import "go.opentelemetry.io/otel/codes"
import "go.opentelemetry.io/otel/trace/embedded"

// NewNoopTracerProvider returns an implementation of TracerProvider that
// performs no operations. The Tracer and Spans created from the returned
// TracerProvider also perform no operations.
//
// Deprecated: Use [go.opentelemetry.io/otel/trace/noop.NewTracerProvider]
// instead.
export function new_noop_tracer_provider() -> TracerProvider {
    return NoopTracerProvider {}
}

struct NoopTracerProvider {
    export embedded::TracerProvider,
}

let _: TracerProvider = NoopTracerProvider {}

// Tracer returns noop implementation of Tracer.
export function (self_recv: NoopTracerProvider).tracer(_: string, _: [TracerOption]...) -> Tracer {
    return NoopTracer {}
}

// noopTracer is an implementation of Tracer that performs no operations.
struct NoopTracer {
    export embedded::Tracer,
}

let _: Tracer = NoopTracer {}

// Start carries forward a non-recording Span, if one is present in the context, otherwise it
// creates a no-op Span.
export function (self_recv: NoopTracer).start(ctx: context::Context, _: string, _: [SpanStartOption]...) -> (context::Context, Span) {
    let mutable span = span_from_context(ctx)
    {
        let (_, ok) = try_as<NonRecordingSpan>(span)
        if not ok {
            span = noop_span_instance
        }
    }
    return (context_with_span(ctx, span), span)
}

// noopSpan is an implementation of Span that performs no operations.
struct NoopSpan {
    export embedded::Span,
}

let noop_span_instance: Span = NoopSpan {}

// SpanContext returns an empty span context.
export function (self_recv: NoopSpan).span_context() -> SpanContext {
    return SpanContext {}
}

// IsRecording always returns false.
export function (self_recv: NoopSpan).is_recording() -> boolean {
    return false
}

// SetStatus does nothing.
export function (self_recv: NoopSpan).set_status(_: codes::Code, _: string) {
}

// SetError does nothing.
export function (self_recv: NoopSpan).set_error(_: boolean) {
}

// SetAttributes does nothing.
export function (self_recv: NoopSpan).set_attributes(_: [attribute::KeyValue]...) {
}

// End does nothing.
export function (self_recv: NoopSpan).end(_: [SpanEndOption]...) {
}

// RecordError does nothing.
export function (self_recv: NoopSpan).record_error(_: Error, _: [EventOption]...) {
}

// AddEvent does nothing.
export function (self_recv: NoopSpan).add_event(_: string, _: [EventOption]...) {
}

// AddLink does nothing.
export function (self_recv: NoopSpan).add_link(_: Link) {
}

// SetName does nothing.
export function (self_recv: NoopSpan).set_name(_: string) {
}

// TracerProvider returns a no-op TracerProvider.
export function (s: NoopSpan).tracer_provider() -> TracerProvider {
    return s.tracer_provider_1(auto_inst_enabled)
}

// autoInstEnabled defines if the auto-instrumentation SDK is enabled.
//
// The auto-instrumentation is expected to overwrite this value to true when it
// attaches to the process.
let auto_inst_enabled = new(boolean)

// tracerProvider return a noopTracerProvider if autoEnabled is false,
// otherwise it will return a TracerProvider from the sdk package used in
// auto-instrumentation.
//
//x:noinline
function (self_recv: NoopSpan).tracer_provider_1(auto_enabled: &boolean) -> TracerProvider {
    if *auto_enabled {
        return new_auto_tracer_provider()
    }
    return NoopTracerProvider {}
}
