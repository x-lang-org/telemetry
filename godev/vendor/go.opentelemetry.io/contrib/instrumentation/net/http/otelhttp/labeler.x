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

module otelhttp

import context
import sync
import "go.opentelemetry.io/otel/attribute"

// Labeler is used to allow instrumented HTTP handlers to add custom attributes to
// the metrics recorded by the net/http instrumentation.
export struct Labeler {
    mu: sync::Mutex,
    attributes: [attribute::KeyValue],
}

// Add attributes to a Labeler.
export function (mutable l: &Labeler).add(ls: [attribute::KeyValue]...) {
    l.mu.lock()
    defer l.mu.unlock()
    l.attributes = l.attributes.extend(ls)
}

// Get returns a copy of the attributes added to the Labeler.
export function (l: &Labeler).get() -> [attribute::KeyValue] {
    l.mu.lock()
    defer l.mu.unlock()
    let ret = ([attribute::KeyValue])::with_length(l.attributes.length())
    ret.copy_from(l.attributes)
    return ret
}

type LabelerContextKeyType = integer

const LABLELER_CONTEXT_KEY: LabelerContextKeyType = 0

function inject_labeler(ctx: context::Context, l: &Labeler) -> context::Context {
    return context::with_value(ctx, LABLELER_CONTEXT_KEY, l)
}

// LabelerFromContext retrieves a Labeler instance from the provided context if
// one is available.  If no Labeler was found in the provided context a new, empty
// Labeler is returned and the second return value is false.  In this case it is
// safe to use the Labeler but any attributes added to it will not be used.
export function labeler_from_context(ctx: context::Context) -> (&Labeler, boolean) {
    let (mutable l, ok) = try_as<&Labeler>(ctx.value(LABLELER_CONTEXT_KEY))
    if not ok {
        l = &Labeler {}
    }
    return (l, ok)
}
