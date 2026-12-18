// Copyright The OpenTelemetry Authors
//
// Licensed under the Apache License, Version 2.0 (the "License");
// you may not use this file except in compliance with the License.
// You may obtain a copy of the License at
//
//     http://www.apache.org/licenses/LICENSE-2.0
//
// Unless required by applicable law or agreed to in writing, software
// distributed under the License is distributed on an "AS IS" BASIS,
// WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
// See the License for the specific language governing permissions and
// limitations under the License.

module otelgrpc

import context
import "google.golang.org/grpc/metadata"
import "go.opentelemetry.io/otel/baggage"
import "go.opentelemetry.io/otel/propagation"
import "go.opentelemetry.io/otel/trace"

struct MetadataSupplier {
    metadata: &metadata::MD,
}

// assert that metadataSupplier implements the TextMapCarrier interface.
let _: propagation::TextMapCarrier = &MetadataSupplier {}

export function (s: &MetadataSupplier).get(key: string) -> string {
    let values = s.metadata.get(key)
    if values.length() == 0 {
        return ""
    }
    return values[0]
}

export function (s: &MetadataSupplier).set(key: string, value: string) {
    s.metadata.set(key, value)
}

export function (s: &MetadataSupplier).keys() -> [string] {
    let mutable out = ([string])::with_capacity((*s.metadata).length())
    for (key, _) in (*s.metadata) {
        out = out.appending(key)
    }
    return out
}

// Inject injects correlation context and span context into the gRPC
// metadata object. This function is meant to be used on outgoing
// requests.
// Deprecated: Unnecessary public func.
export function inject(ctx: context::Context, md: &metadata::MD, opts: [Option]...) {
    let c = new_config(opts, "")
    c.propagators.inject(ctx, &MetadataSupplier { metadata: md })
}

function inject_1(ctx: context::Context, propagators: propagation::TextMapPropagator) -> context::Context {
    let (mutable md, ok) = metadata::from_outgoing_context(ctx)
    if not ok {
        md = metadata::MD::new()
    }
    propagators.inject(ctx, &MetadataSupplier { metadata: &md })
    return metadata::new_outgoing_context(ctx, md)
}

// Extract returns the correlation context and span context that
// another service encoded in the gRPC metadata object with Inject.
// This function is meant to be used on incoming requests.
// Deprecated: Unnecessary public func.
export function extract(mutable ctx: context::Context, md: &metadata::MD, opts: [Option]...) -> (baggage::Baggage, trace::SpanContext) {
    let c = new_config(opts, "")
    ctx = c.propagators.extract(ctx, &MetadataSupplier { metadata: md })
    return (baggage::from_context(ctx), trace::span_context_from_context(ctx))
}

function extract_1(ctx: context::Context, propagators: propagation::TextMapPropagator) -> context::Context {
    let (mutable md, ok) = metadata::from_incoming_context(ctx)
    if not ok {
        md = metadata::MD::new()
    }
    return propagators.extract(ctx, &MetadataSupplier { metadata: &md })
}
