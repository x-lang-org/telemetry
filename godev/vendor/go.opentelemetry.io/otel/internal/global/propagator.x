// Copyright The OpenTelemetry Authors
// SPDX-License-Identifier: Apache-2.0

module global

import context
import sync
import "go.opentelemetry.io/otel/propagation"

// textMapPropagator is a default TextMapPropagator that delegates calls to a
// registered delegate if one is set, otherwise it defaults to delegating the
// calls to a the default no-op propagation.TextMapPropagator.
struct TextMapPropagator {
    mtx: sync::Mutex,
    once: sync::Once,
    delegate: propagation::TextMapPropagator,
    noop: propagation::TextMapPropagator,
}

// Compile-time guarantee that textMapPropagator implements the
// propagation.TextMapPropagator interface.
let _: propagation::TextMapPropagator = (nil as (&TextMapPropagator))

function new_text_map_propagator() -> &TextMapPropagator {
    return &TextMapPropagator { noop: propagation::new_composite_text_map_propagator() }
}

// SetDelegate sets a delegate propagation.TextMapPropagator that all calls are
// forwarded to. Delegation can only be performed once, all subsequent calls
// perform no delegation.
export function (mutable p: &TextMapPropagator).set_delegate(delegate: propagation::TextMapPropagator) {
    if delegate == nil {
        return
    }
    p.mtx.lock()
    p.once.do(function() {
        p.delegate = delegate
    })
    p.mtx.unlock()
}

// effectiveDelegate returns the current delegate of p if one is set,
// otherwise the default noop TextMapPropagator is returned. This method
// can be called concurrently.
function (p: &TextMapPropagator).effective_delegate() -> propagation::TextMapPropagator {
    p.mtx.lock()
    defer p.mtx.unlock()
    if p.delegate != nil {
        return p.delegate
    }
    return p.noop
}

// Inject set cross-cutting concerns from the Context into the carrier.
export function (p: &TextMapPropagator).inject(ctx: context::Context, carrier: propagation::TextMapCarrier) {
    p.effective_delegate().inject(ctx, carrier)
}

// Extract reads cross-cutting concerns from the carrier into a Context.
export function (p: &TextMapPropagator).extract(ctx: context::Context, carrier: propagation::TextMapCarrier) -> context::Context {
    return p.effective_delegate().extract(ctx, carrier)
}

// Fields returns the keys whose values are set with Inject.
export function (p: &TextMapPropagator).fields() -> [string] {
    return p.effective_delegate().fields()
}
