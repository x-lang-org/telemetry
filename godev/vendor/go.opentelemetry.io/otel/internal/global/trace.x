// Copyright The OpenTelemetry Authors
// SPDX-License-Identifier: Apache-2.0

module global

import context
import sync
import sync.atomic
import "go.opentelemetry.io/auto/sdk"
import "go.opentelemetry.io/otel/attribute"
import "go.opentelemetry.io/otel/codes"
import "go.opentelemetry.io/otel/trace"
import "go.opentelemetry.io/otel/trace/embedded"

// tracerProvider is a placeholder for a configured SDK TracerProvider.
//
// All TracerProvider functionality is forwarded to a delegate once
// configured.
struct TracerProvider {
    export embedded::TracerProvider,
    mtx: sync::Mutex,
    tracers: {Il: &Tracer},
    delegate: trace::TracerProvider,
}

// Compile-time guarantee that tracerProvider implements the TracerProvider
// interface.
let _: trace::TracerProvider = &TracerProvider {}

// setDelegate configures p to delegate all TracerProvider functionality to
// provider.
//
// All Tracers provided prior to this function call are switched out to be
// Tracers provided by provider.
//
// It is guaranteed by the caller that this happens only once.
function (mutable p: &TracerProvider).set_delegate_1(provider: trace::TracerProvider) {
    p.mtx.lock()
    defer p.mtx.unlock()
    p.delegate = provider
    if p.tracers.length() == 0 {
        return
    }
    for (_, t) in p.tracers {
        t.set_delegate_1(provider)
    }
    p.tracers = nil
}

// Tracer implements TracerProvider.
export function (mutable p: &TracerProvider).tracer(name: string, opts: [trace::TracerOption]...) -> trace::Tracer {
    p.mtx.lock()
    defer p.mtx.unlock()
    if p.delegate != nil {
        return p.delegate.tracer(name, opts...)
    }
    let c = trace::new_tracer_config(opts...)
    let key = Il { name: name, version: c.instrumentation_version(), schema: c.schema_url(), attrs: c.instrumentation_attributes() }
    if p.tracers == nil {
        p.tracers = ({Il: &Tracer})::new()
    }
    {
        let (val, ok) = p.tracers[key]
        if ok {
            return val
        }
    }
    let t = &Tracer { name: name, opts: opts, provider: p }
    p.tracers[key] = t
    return t
}

struct Il {
    name: string,
    version: string,
    schema: string,
    attrs: attribute::Set,
}

// tracer is a placeholder for a trace.Tracer.
//
// All Tracer functionality is forwarded to a delegate once configured.
// Otherwise, all functionality is forwarded to a NoopTracer.
struct Tracer {
    export embedded::Tracer,
    name: string,
    opts: [trace::TracerOption],
    provider: &TracerProvider,
    delegate: atomic::Value,
}

// Compile-time guarantee that tracer implements the trace.Tracer interface.
let _: trace::Tracer = &Tracer {}

// setDelegate configures t to delegate all Tracer functionality to Tracers
// created by provider.
//
// All subsequent calls to the Tracer methods will be passed to the delegate.
//
// It is guaranteed by the caller that this happens only once.
function (t: &Tracer).set_delegate_1(provider: trace::TracerProvider) {
    t.delegate.store(provider.tracer(t.name, t.opts...))
}

// Start implements trace.Tracer by forwarding the call to t.delegate if
// set, otherwise it forwards the call to a NoopTracer.
export function (t: &Tracer).start(ctx: context::Context, name: string, opts: [trace::SpanStartOption]...) -> (context::Context, trace::Span) {
    let delegate = t.delegate.load()
    if delegate != nil {
        return assert_as<trace::Tracer>(delegate).start(ctx, name, opts...)
    }
    return t.new_span(ctx, auto_inst_enabled, name, opts)
}

// autoInstEnabled determines if the auto-instrumentation SDK span is returned
// from the tracer when not backed by a delegate and auto-instrumentation has
// attached to this process.
//
// The auto-instrumentation is expected to overwrite this value to true when it
// attaches. By default, this will point to false and mean a tracer will return
// a nonRecordingSpan by default.
let auto_inst_enabled = new(boolean)

// newSpan is called by tracer.Start so auto-instrumentation can attach an eBPF
// uprobe to this code.
//
// "noinline" pragma prevents the method from ever being inlined.
//
//x:noinline
function (t: &Tracer).new_span(mutable ctx: context::Context, auto_span: &boolean, name: string, opts: [trace::SpanStartOption]) -> (context::Context, trace::Span) {
    if *auto_span {
        let tracer = sdk::tracer_provider().tracer(t.name, t.opts...)
        return tracer.start(ctx, name, opts...)
    }
    let s = NonRecordingSpan { sc: trace::span_context_from_context(ctx), tracer: t }
    ctx = trace::context_with_span(ctx, s)
    return (ctx, s)
}

// nonRecordingSpan is a minimal implementation of a Span that wraps a
// SpanContext. It performs no operations other than to return the wrapped
// SpanContext.
struct NonRecordingSpan {
    export embedded::Span,
    sc: trace::SpanContext,
    tracer: &Tracer,
}

let _: trace::Span = NonRecordingSpan {}

// SpanContext returns the wrapped SpanContext.
export function (s: NonRecordingSpan).span_context() -> trace::SpanContext {
    return s.sc
}

// IsRecording always returns false.
export function (self_recv: NonRecordingSpan).is_recording() -> boolean {
    return false
}

// SetStatus does nothing.
export function (self_recv: NonRecordingSpan).set_status(_: codes::Code, _: string) {
}

// SetError does nothing.
export function (self_recv: NonRecordingSpan).set_error(_: boolean) {
}

// SetAttributes does nothing.
export function (self_recv: NonRecordingSpan).set_attributes(_: [attribute::KeyValue]...) {
}

// End does nothing.
export function (self_recv: NonRecordingSpan).end(_: [trace::SpanEndOption]...) {
}

// RecordError does nothing.
export function (self_recv: NonRecordingSpan).record_error(_: Error, _: [trace::EventOption]...) {
}

// AddEvent does nothing.
export function (self_recv: NonRecordingSpan).add_event(_: string, _: [trace::EventOption]...) {
}

// AddLink does nothing.
export function (self_recv: NonRecordingSpan).add_link(_: trace::Link) {
}

// SetName does nothing.
export function (self_recv: NonRecordingSpan).set_name(_: string) {
}

export function (s: NonRecordingSpan).tracer_provider() -> trace::TracerProvider {
    return s.tracer.provider
}
