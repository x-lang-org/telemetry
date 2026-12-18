// Copyright The OpenTelemetry Authors
// SPDX-License-Identifier: Apache-2.0

module baggage

import context
import "go.opentelemetry.io/otel/internal/baggage"

// ContextWithBaggage returns a copy of parent with baggage.
export function context_with_baggage(parent: context::Context, b: Baggage) -> context::Context {
    return baggage::context_with_list(parent, b.list)
}

// ContextWithoutBaggage returns a copy of parent with no baggage.
export function context_without_baggage(parent: context::Context) -> context::Context {
    return baggage::context_with_list(parent, nil)
}

// FromContext returns the baggage contained in ctx.
export function from_context(ctx: context::Context) -> Baggage {
    return Baggage { list: baggage::list_from_context(ctx) }
}
