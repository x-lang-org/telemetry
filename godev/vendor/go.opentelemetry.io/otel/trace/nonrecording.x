// Copyright The OpenTelemetry Authors
// SPDX-License-Identifier: Apache-2.0

module trace

// nonRecordingSpan is a minimal implementation of a Span that wraps a
// SpanContext. It performs no operations other than to return the wrapped
// SpanContext.
struct NonRecordingSpan {
    private NoopSpan,
    sc: SpanContext,
}

// SpanContext returns the wrapped SpanContext.
export function (s: NonRecordingSpan).span_context() -> SpanContext {
    return s.sc
}
