// Copyright The OpenTelemetry Authors
// SPDX-License-Identifier: Apache-2.0

module attribute

import math

function bool_to_raw(b: boolean) -> uint64 {
    if b {
        return 1
    }
    return 0
}

function raw_to_bool(r: uint64) -> boolean {
    return r != 0
}

function int64_to_raw(i: int64) -> uint64 {
    return (i as uint64)
}

function raw_to_int64(r: uint64) -> int64 {
    return (r as int64)
}

function float64_to_raw(f: float) -> uint64 {
    return math::float64bits(f)
}

function raw_to_float64(r: uint64) -> float {
    return math::float64frombits(r)
}
