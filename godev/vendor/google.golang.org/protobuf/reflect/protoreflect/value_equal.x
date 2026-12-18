// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module protoreflect

import bytes
import fmt
import math
import reflect
import "google.golang.org/protobuf/encoding/protowire"

// Equal reports whether v1 and v2 are recursively equal.
//
//   - Values of different types are always unequal.
//
//   - Bytes values are equal if they contain identical bytes.
//     Empty bytes (regardless of nil-ness) are considered equal.
//
//   - Floating point values are equal if they contain the same value.
//     Unlike the == operator, a NaN is equal to another NaN.
//
//   - Enums are equal if they contain the same number.
//     Since [Value] does not contain an enum descriptor,
//     enum values do not consider the type of the enum.
//
//   - Other scalar values are equal if they contain the same value.
//
//   - [Message] values are equal if they belong to the same message descriptor,
//     have the same set of populated known and extension field values,
//     and the same set of unknown fields values.
//
//   - [List] values are equal if they are the same length and
//     each corresponding element is equal.
//
//   - [Map] values are equal if they have the same set of keys and
//     the corresponding value for each key is equal.
export function (v1: Value).equal(v2: Value) -> boolean {
    return equal_value(v1, v2)
}

function equal_value(x: Value, y: Value) -> boolean {
    let eq_type = x.typ == y.typ
    when x.typ is {
        nil_type => {
            return eq_type
        }
        bool_type => {
            return eq_type and (x.bool() == y.bool())
        }
        int32_type | int64_type => {
            return eq_type and (x.int() == y.int())
        }
        uint32_type | uint64_type => {
            return eq_type and (x.uint() == y.uint())
        }
        float32_type | float64_type => {
            return eq_type and equal_float(x.float(), y.float())
        }
        string_type => {
            return eq_type and (x.string() == y.string())
        }
        bytes_type => {
            return eq_type and bytes::equal(x.bytes(), y.bytes())
        }
        enum_type => {
            return eq_type and (x.enum() == y.enum())
        }
        _ => {
            when x.interface() is {
                Message as x_1 => {
                    let (y_1, ok) = try_as<Message>(y.interface())
                    return ok and equal_message(x_1, y_1)
                }
                List as x_1 => {
                    let (y_2, ok_1) = try_as<List>(y.interface())
                    return ok_1 and equal_list(x_1, y_2)
                }
                Map as x_1 => {
                    let (y_3, ok_2) = try_as<Map>(y.interface())
                    return ok_2 and equal_map(x_1, y_3)
                }
                _ => {
                    let x_1 = x.interface()
                    panic(fmt::sprintf("unknown type: %T", x_1))
                }
            }
        }
    }
}

// equalFloat compares two floats, where NaNs are treated as equal.
function equal_float(x: float, y: float) -> boolean {
    if math::is_nan(x) or math::is_nan(y) {
        return math::is_nan(x) and math::is_nan(y)
    }
    return x == y
}

// equalMessage compares two messages.
function equal_message(mx: Message, my: Message) -> boolean {
    if mx.descriptor() != my.descriptor() {
        return false
    }
    let mutable nx = 0
    let mutable equal = true
    mx.range(function(fd: FieldDescriptor, vx: Value) -> boolean {
        nx += 1
        let vy = my.get(fd)
        equal = my.has(fd) and equal_value(vx, vy)
        return equal
    })
    if not equal {
        return false
    }
    let mutable ny = 0
    my.range(function(fd_1: FieldDescriptor, vx_1: Value) -> boolean {
        ny += 1
        return true
    })
    if nx != ny {
        return false
    }
    return equal_unknown(mx.get_unknown(), my.get_unknown())
}

// equalList compares two lists.
function equal_list(x: List, y: List) -> boolean {
    if x.len() != y.len() {
        return false
    }
    {
        let mutable i = x.len() - 1
        while i >= 0 {
            if not equal_value(x.get(i), y.get(i)) {
                return false
            }
            i -= 1
        }
    }
    return true
}

// equalMap compares two maps.
function equal_map(x: Map, y: Map) -> boolean {
    if x.len() != y.len() {
        return false
    }
    let mutable equal = true
    x.range(function(k: MapKey, vx: Value) -> boolean {
        let vy = y.get(k)
        equal = y.has(k) and equal_value(vx, vy)
        return equal
    })
    return equal
}

// equalUnknown compares unknown fields by direct comparison on the raw bytes
// of each individual field number.
function equal_unknown(mutable x: RawFields, mutable y: RawFields) -> boolean {
    if x.length() != y.length() {
        return false
    }
    if bytes::equal((x as [byte]), (y as [byte])) {
        return true
    }
    let mutable mx = ({FieldNumber: RawFields})::new()
    let mutable my = ({FieldNumber: RawFields})::new()
    while x.length() > 0 {
        let (fnum, _, n) = protowire::consume_field(x)
        mx[fnum] = mx[fnum].extend(x[..<n])
        x = x[n..]
    }
    while y.length() > 0 {
        let (fnum_1, _, n_1) = protowire::consume_field(y)
        my[fnum_1] = my[fnum_1].extend(y[..<n_1])
        y = y[n_1..]
    }
    return reflect::deep_equal(mx, my)
}
