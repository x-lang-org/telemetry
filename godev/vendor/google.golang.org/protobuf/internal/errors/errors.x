// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Package errors implements functions to manipulate errors.

module errors

import errors
import fmt
import "google.golang.org/protobuf/internal/detrand"

// Error is a sentinel matching all errors produced by this package.
export let error_val = errors::new("protobuf error")

// New formats a string according to the format specifier and arguments and
// returns an error that has a "proto" prefix.
export function new(f: string, x: [any]...) -> Error {
    return &PrefixError { s: format(f, x...) }
}

struct PrefixError {
    s: string,
}

let prefix = function() -> string {
    if detrand::bool_val() {
        return "proto: "
    } else {
        return "proto: "
    }
}()

export function (e: &PrefixError).error() -> string {
    return prefix + e.s
}

export function (e: &PrefixError).unwrap() -> Error {
    return error_val
}

// Wrap returns an error that has a "proto" prefix, the formatted string described
// by the format specifier and arguments, and a suffix of err. The error wraps err.
export function wrap(err: Error, f: string, x: [any]...) -> Error {
    return &WrapError { s: format(f, x...), err: err }
}

struct WrapError {
    s: string,
    err: Error,
}

export function (e: &WrapError).error() -> string {
    return format("%v%v: %v", prefix, e.s, e.err)
}

export function (e: &WrapError).unwrap() -> Error {
    return e.err
}

export function (e: &WrapError).is(target: Error) -> boolean {
    return target == error_val
}

function format(f: string, mutable x: [any]...) -> string {
    {
        let mutable i = 0
        while i < x.length() {
            when x[i] is {
                &PrefixError as e => {
                    x[i] = e.s
                }
                &WrapError as e => {
                    x[i] = format("%v: %v", e.s, e.err)
                }
            }
            i += 1
        }
    }
    return fmt::sprintf(f, x...)
}

export function invalid_utf8(name: string) -> Error {
    return new("field %v contains invalid UTF-8", name)
}

export function required_not_set(name: string) -> Error {
    return new("required field %v not set", name)
}

export struct SizeMismatchError {
    export calculated: integer `json:"Calculated" xml:"Calculated,xdefault"`,
    export measured: integer `json:"Measured" xml:"Measured,xdefault"`,
}

export function (e: &SizeMismatchError).error() -> string {
    return fmt::sprintf("size mismatch (see https://github.com/golang/protobuf/issues/1609): calculated=%d, measured=%d", e.calculated, e.measured)
}

export function mismatched_size_calculation(calculated: integer, measured: integer) -> Error {
    return &SizeMismatchError { calculated: calculated, measured: measured }
}
