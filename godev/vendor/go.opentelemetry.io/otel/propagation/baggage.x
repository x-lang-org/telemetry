// Copyright The OpenTelemetry Authors
// SPDX-License-Identifier: Apache-2.0

module propagation

import context
import errors
import fmt
import sync
import "go.opentelemetry.io/otel/baggage"
import "go.opentelemetry.io/otel/internal/errorhandler"

const BAGGAGE_HEADER = "baggage"
const MAX_PARSE_ERRORS = 5
// W3C Baggage specification limits.
// https://www.w3.org/TR/baggage/#limits
const MAX_MEMBERS = 64
const MAX_BYTES_PER_BAGGAGE_STRING = 8192

// handleExtractErrOnce limits error reporting for attacker-controlled baggage headers
// to one process-wide emission, preventing repeated extraction from flooding logs.
let mutable handle_extract_err_once: sync::Once

// Baggage is a propagator that supports the W3C Baggage format.
//
// This propagates user-defined baggage associated with a trace. The complete
// specification is defined at https://www.w3.org/TR/baggage/.
export struct Baggage {
}

let _: TextMapPropagator = Baggage {}

// Inject sets baggage key-values from ctx into the carrier.
export function (self_recv: Baggage).inject(ctx: context::Context, carrier: TextMapCarrier) {
    let b_str = baggage::from_context(ctx).string()
    if b_str != "" {
        carrier.set(BAGGAGE_HEADER, b_str)
    }
}

// Extract returns a copy of parent with the baggage from the carrier added.
// If carrier implements [ValuesGetter] (e.g. [HeaderCarrier]), Values is invoked
// for multiple values extraction. Otherwise, Get is called.
export function (self_recv: Baggage).extract(parent: context::Context, carrier: TextMapCarrier) -> context::Context {
    {
        let (multi_carrier, ok) = try_as<ValuesGetter>(carrier)
        if ok {
            return extract_multi_baggage(parent, multi_carrier)
        }
    }
    return extract_single_baggage(parent, carrier)
}

// Fields returns the keys who's values are set with Inject.
export function (self_recv: Baggage).fields() -> [string] {
    return ([string]) { BAGGAGE_HEADER }
}

function extract_single_baggage(parent: context::Context, carrier: TextMapCarrier) -> context::Context {
    let b_str = carrier.get(BAGGAGE_HEADER)
    if b_str == "" {
        return parent
    }
    let (bag, err) = baggage::parse(b_str)
    if err != nil {
        handle_extract_err_once.do(function() {
            errorhandler::get_error_handler().handle(err)
        })
    }
    if bag.len() == 0 {
        return parent
    }
    return baggage::context_with_baggage(parent, bag)
}

function extract_multi_baggage(parent: context::Context, carrier: ValuesGetter) -> context::Context {
    let b_vals = carrier.values(BAGGAGE_HEADER)
    if b_vals.length() == 0 {
        return parent
    }
    let mutable members: [baggage::Member] = nil
    let mutable total_bytes: integer = 0
    let mutable parse_errors: integer = 0
    let mutable truncate_err: Error = nil
    for (i, b_str) in b_vals {
        if i > 0 {
            total_bytes += 1
        }
        total_bytes += b_str.length()
        if total_bytes > MAX_BYTES_PER_BAGGAGE_STRING {
            handle_extract_err_once.do(function() {
                errorhandler::get_error_handler().handle(fmt::errorf("baggage: aggregate header size %d exceeds %d byte limit", total_bytes, MAX_BYTES_PER_BAGGAGE_STRING))
            })
            return parent
        }
        if members.length() <= MAX_MEMBERS {
            let (curr_bag, err) = baggage::parse(b_str)
            if err != nil {
                parse_errors += 1
                if parse_errors <= MAX_PARSE_ERRORS {
                    truncate_err = errors::join(truncate_err, err)
                }
            }
            if curr_bag.len() == 0 {
                continue
            }
            members = members.extend(curr_bag.members())
        }
    }
    {
        let dropped = parse_errors - MAX_PARSE_ERRORS
        if dropped > 0 {
            truncate_err = errors::join(truncate_err, fmt::errorf("and %d more error(s)", dropped))
        }
    }
    let (b, err_1) = baggage::new(members...)
    if err_1 != nil {
        truncate_err = errors::join(truncate_err, err_1)
    }
    if truncate_err != nil {
        handle_extract_err_once.do(function() {
            errorhandler::get_error_handler().handle(truncate_err)
        })
    }
    if b.len() == 0 {
        return parent
    }
    return baggage::context_with_baggage(parent, b)
}
