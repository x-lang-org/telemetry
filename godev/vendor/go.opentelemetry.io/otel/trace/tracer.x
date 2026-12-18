// Copyright The OpenTelemetry Authors
// SPDX-License-Identifier: Apache-2.0

module trace

import context
import "go.opentelemetry.io/otel/trace/embedded"

// Tracer is the creator of Spans.
//
// Warning: Methods may be added to this interface in minor releases. See
// package documentation on API implementation for information on how to set
// default behavior for unimplemented methods.
export interface Tracer extends embedded::Tracer {
    function start(ctx: context::Context, span_name: string, opts: [SpanStartOption]...) -> (context::Context, Span)
}
