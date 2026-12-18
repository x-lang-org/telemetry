// Copyright The OpenTelemetry Authors
// SPDX-License-Identifier: Apache-2.0

module otel

import "go.opentelemetry.io/otel/internal/global"
import "go.opentelemetry.io/otel/propagation"

// GetTextMapPropagator returns the global TextMapPropagator. If none has been
// set, a No-Op TextMapPropagator is returned.
export function get_text_map_propagator() -> propagation::TextMapPropagator {
    return global::text_map_propagator()
}

// SetTextMapPropagator sets propagator as the global TextMapPropagator.
export function set_text_map_propagator(propagator: propagation::TextMapPropagator) {
    global::set_text_map_propagator(propagator)
}
