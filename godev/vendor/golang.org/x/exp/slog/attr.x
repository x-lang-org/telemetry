// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module slog

import fmt
import time as time_pkg

// An Attr is a key-value pair.
export struct Attr {
    export key: string `json:"Key" xml:"Key,xdefault"`,
    export value: Value `json:"Value" xml:"Value,xdefault"`,
}

// String returns an Attr for a string value.
export function string_val(key: string, value: string) -> Attr {
    return Attr { key: key, value: string_value(value) }
}

// Int64 returns an Attr for an int64.
export function int64_val(key: string, value: int64) -> Attr {
    return Attr { key: key, value: int64_value(value) }
}

// Int converts an int to an int64 and returns
// an Attr with that value.
export function int_val(key: string, value: integer) -> Attr {
    return int64_val(key, (value as int64))
}

// Uint64 returns an Attr for a uint64.
export function uint64_val(key: string, v: uint64) -> Attr {
    return Attr { key: key, value: uint64_value(v) }
}

// Float64 returns an Attr for a floating-point number.
export function float64_val(key: string, v: float) -> Attr {
    return Attr { key: key, value: float64_value(v) }
}

// Bool returns an Attr for a bool.
export function bool_val(key: string, v: boolean) -> Attr {
    return Attr { key: key, value: bool_value(v) }
}

// Time returns an Attr for a time.Time.
// It discards the monotonic portion.
export function time(key: string, v: time_pkg::Time) -> Attr {
    return Attr { key: key, value: time_value(v) }
}

// Duration returns an Attr for a time.Duration.
export function duration(key: string, v: time_pkg::Duration) -> Attr {
    return Attr { key: key, value: duration_value(v) }
}

// Group returns an Attr for a Group Value.
// The first argument is the key; the remaining arguments
// are converted to Attrs as in [Logger.Log].
//
// Use Group to collect several key-value pairs under a single
// key on a log line, or as the result of LogValue
// in order to log a single value as multiple Attrs.
export function group(key: string, args: [any]...) -> Attr {
    return Attr { key: key, value: group_value(args_to_attr_slice(args)...) }
}

function args_to_attr_slice(mutable args: [any]) -> [Attr] {
    let mutable attr: Attr = Attr {}
    let mutable attrs: [Attr] = nil
    while args.length() > 0 {
        (attr, args) = args_to_attr(args)
        attrs = attrs.appending(attr)
    }
    return attrs
}

// Any returns an Attr for the supplied value.
// See [Value.AnyValue] for how values are treated.
export function any_val(key: string, value: any) -> Attr {
    return Attr { key: key, value: any_value(value) }
}

// Equal reports whether a and b have equal keys and values.
export function (a: Attr).equal(b: Attr) -> boolean {
    return (a.key == b.key) and a.value.equal(b.value)
}

export function (a: Attr).string() -> string {
    return fmt::sprintf("%s=%s", a.key, a.value)
}

// isEmpty reports whether a has an empty key and a nil value.
// That can be written as Attr{} or Any("", nil).
function (a: Attr).is_empty() -> boolean {
    return (a.key == "") and (a.value.num == 0) and (a.value.any_field == nil)
}
