// Copyright The OpenTelemetry Authors
// SPDX-License-Identifier: Apache-2.0

module sdk

import "go.opentelemetry.io/otel/trace"
import "go.opentelemetry.io/otel/trace/noop"

// TracerProvider returns an auto-instrumentable [trace.TracerProvider].
//
// If an [go.opentelemetry.io/auto.Instrumentation] is configured to instrument
// the process using the returned TracerProvider, all of the telemetry it
// produces will be processed and handled by that Instrumentation. By default,
// if no Instrumentation instruments the TracerProvider it will not generate
// any trace telemetry.
export function tracer_provider() -> trace::TracerProvider {
    return tracer_provider_instance
}

let tracer_provider_instance = &TracerProvider {}

struct TracerProvider {
    export noop::TracerProvider,
}

let _: trace::TracerProvider = TracerProvider {}

export function (p: TracerProvider).tracer(name: string, opts: [trace::TracerOption]...) -> trace::Tracer {
    let cfg = trace::new_tracer_config(opts...)
    return Tracer { name: name, version: cfg.instrumentation_version(), schema_url: cfg.schema_url() }
}
