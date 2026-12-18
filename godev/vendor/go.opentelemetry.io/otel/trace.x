// Copyright The OpenTelemetry Authors
// SPDX-License-Identifier: Apache-2.0

module otel

import "go.opentelemetry.io/otel/internal/global"
import "go.opentelemetry.io/otel/trace"

// Tracer creates a named tracer that implements Tracer interface.
// If the name is an empty string then provider uses default name.
//
// This is short for GetTracerProvider().Tracer(name, opts...)
export function tracer(name: string, opts: [trace::TracerOption]...) -> trace::Tracer {
    return get_tracer_provider().tracer(name, opts...)
}

// GetTracerProvider returns the registered global trace provider.
// If none is registered then an instance of NoopTracerProvider is returned.
//
// Use the trace provider to create a named tracer. E.g.
//
//	tracer := otel.GetTracerProvider().Tracer("example.com/foo")
//
// or
//
//	tracer := otel.Tracer("example.com/foo")
export function get_tracer_provider() -> trace::TracerProvider {
    return global::tracer_provider()
}

// SetTracerProvider registers `tp` as the global trace provider.
export function set_tracer_provider(tp: trace::TracerProvider) {
    global::set_tracer_provider(tp)
}
