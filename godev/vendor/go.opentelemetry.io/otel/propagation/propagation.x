// Copyright The OpenTelemetry Authors
// SPDX-License-Identifier: Apache-2.0

module propagation

import context
import net.http

// TextMapCarrier is the storage medium used by a TextMapPropagator.
// See ValuesGetter for how a TextMapCarrier can get multiple values for a key.
export interface TextMapCarrier {
    function get(key: string) -> string
    function set(key: string, value: string)
    function keys() -> [string]
}

// ValuesGetter can return multiple values for a single key,
// with contrast to TextMapCarrier.Get which returns a single value.
export interface ValuesGetter {
    function values(key: string) -> [string]
}

// MapCarrier is a TextMapCarrier that uses a map held in memory as a storage
// medium for propagated key-value pairs.
export type MapCarrier = {string: string}

// Compile time check that MapCarrier implements the TextMapCarrier.
let _: TextMapCarrier = MapCarrier::new()

// Get returns the value associated with the passed key.
export function (c: MapCarrier).get(key: string) -> string {
    return c[key]
}

// Set stores the key-value pair.
export function (mutable c: MapCarrier).set(key: string, value: string) {
    c[key] = value
}

// Keys lists the keys stored in this carrier.
export function (c: MapCarrier).keys() -> [string] {
    let mutable keys = ([string])::with_capacity(c.length())
    for (k, _) in c {
        keys = keys.appending(k)
    }
    return keys
}

// HeaderCarrier adapts http.Header to satisfy the TextMapCarrier and ValuesGetter interfaces.
export type HeaderCarrier = http::Header

// Compile time check that HeaderCarrier implements ValuesGetter.
let _: TextMapCarrier = HeaderCarrier::new()

// Compile time check that HeaderCarrier implements TextMapCarrier.
let _: ValuesGetter = HeaderCarrier::new()

// Get returns the first value associated with the passed key.
export function (hc: HeaderCarrier).get(key: string) -> string {
    return (hc as http::Header).get(key)
}

// Values returns all values associated with the passed key.
export function (hc: HeaderCarrier).values(key: string) -> [string] {
    return (hc as http::Header).values(key)
}

// Set stores the key-value pair.
export function (hc: HeaderCarrier).set(key: string, value: string) {
    (hc as http::Header).set(key, value)
}

// Keys lists the keys stored in this carrier.
export function (hc: HeaderCarrier).keys() -> [string] {
    let mutable keys = ([string])::with_capacity(hc.length())
    for (k, _) in hc {
        keys = keys.appending(k)
    }
    return keys
}

// TextMapPropagator propagates cross-cutting concerns as key-value text
// pairs within a carrier that travels in-band across process boundaries.
export interface TextMapPropagator {
    function inject(ctx: context::Context, carrier: TextMapCarrier)
    function extract(ctx: context::Context, carrier: TextMapCarrier) -> context::Context
    function fields() -> [string]
}

type CompositeTextMapPropagator = [TextMapPropagator]

export function (p: CompositeTextMapPropagator).inject(ctx: context::Context, carrier: TextMapCarrier) {
    for i in p {
        i.inject(ctx, carrier)
    }
}

export function (p: CompositeTextMapPropagator).extract(mutable ctx: context::Context, carrier: TextMapCarrier) -> context::Context {
    for i in p {
        ctx = i.extract(ctx, carrier)
    }
    return ctx
}

export function (p: CompositeTextMapPropagator).fields() -> [string] {
    let mutable unique = ({string: struct {}})::new()
    for i in p {
        for k in i.fields() {
            unique[k] = struct {} {}
        }
    }
    let mutable fields = ([string])::with_capacity(unique.length())
    for (k_1, _) in unique {
        fields = fields.appending(k_1)
    }
    return fields
}

// NewCompositeTextMapPropagator returns a unified TextMapPropagator from the
// group of passed TextMapPropagator. This allows different cross-cutting
// concerns to be propagates in a unified manner.
//
// The returned TextMapPropagator will inject and extract cross-cutting
// concerns in the order the TextMapPropagators were provided. Additionally,
// the Fields method will return a de-duplicated slice of the keys that are
// set with the Inject method.
export function new_composite_text_map_propagator(p: [TextMapPropagator]...) -> TextMapPropagator {
    return (p as CompositeTextMapPropagator)
}
