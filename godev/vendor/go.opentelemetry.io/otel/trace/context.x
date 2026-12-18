// Copyright The OpenTelemetry Authors
// SPDX-License-Identifier: Apache-2.0

module trace

import context

type TraceContextKeyType = integer

const CURRENT_SPAN_KEY: TraceContextKeyType = 0

// ContextWithSpan returns a copy of parent with span set as the current Span.
export function context_with_span(parent: context::Context, span: Span) -> context::Context {
    return context::with_value(parent, CURRENT_SPAN_KEY, span)
}

// ContextWithSpanContext returns a copy of parent with sc as the current
// Span. The Span implementation that wraps sc is non-recording and performs
// no operations other than to return sc as the SpanContext from the
// SpanContext method.
export function context_with_span_context(parent: context::Context, sc: SpanContext) -> context::Context {
    return context_with_span(parent, NonRecordingSpan { sc: sc })
}

// ContextWithRemoteSpanContext returns a copy of parent with rsc set explicitly
// as a remote SpanContext and as the current Span. The Span implementation
// that wraps rsc is non-recording and performs no operations other than to
// return rsc as the SpanContext from the SpanContext method.
export function context_with_remote_span_context(parent: context::Context, rsc: SpanContext) -> context::Context {
    return context_with_span_context(parent, rsc.with_remote(true))
}

// SpanFromContext returns the current Span from ctx.
//
// If no Span is currently set in ctx an implementation of a Span that
// performs no operations is returned.
export function span_from_context(ctx: context::Context) -> Span {
    if ctx == nil {
        return noop_span_instance
    }
    {
        let (span, ok) = try_as<Span>(ctx.value(CURRENT_SPAN_KEY))
        if ok {
            return span
        }
    }
    return noop_span_instance
}

// SpanContextFromContext returns the current Span's SpanContext.
export function span_context_from_context(ctx: context::Context) -> SpanContext {
    return span_from_context(ctx).span_context()
}
