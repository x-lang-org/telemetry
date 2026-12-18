// Copyright The OpenTelemetry Authors
// SPDX-License-Identifier: Apache-2.0

module attribute

import cmp
import encoding.base64
import encoding.json
import fmt
import math
import reflect
import slices
import strconv
import strings
import unicode.utf8
import "go.opentelemetry.io/otel/attribute/internal" as attribute

// Type describes the kind of data a [Value] holds.
export type Type = integer

// Value represents the value in key-value pairs.
//
// Note that the zero value is a valid empty value.
export struct Value {
    vtype: Type,
    numeric: uint64,
    stringly: string,
    slice: any,
}

// EMPTY identifies a Value with no data.
export const EMPTY: Type = 0
// BOOL identifies a Value containing a bool.
export const BOOL: Type = 1
// INT64 identifies a Value containing an int64.
export const INT64: Type = 2
// FLOAT64 identifies a Value containing a float64.
export const FLOAT64: Type = 3
// STRING identifies a Value containing a string.
export const STRING: Type = 4
// BOOLSLICE identifies a Value containing a []bool.
export const BOOLSLICE: Type = 5
// INT64SLICE identifies a Value containing a []int64.
export const INT64_SLICE: Type = 6
// FLOAT64SLICE identifies a Value containing a []float64.
export const FLOAT64_SLICE: Type = 7
// STRINGSLICE identifies a Value containing a []string.
export const STRINGSLICE: Type = 8
// BYTESLICE identifies a Value containing a []byte.
export const BYTESLICE: Type = 9
// SLICE identifies a Value containing a []Value.
export const SLICE: Type = 10
// MAP identifies a Value containing a []KeyValue representation of a map.
//
// Note that MAP values may contain duplicate keys if duplicate keys are
// provided when creating the value.
export const MAP: Type = 11
// INVALID is used for a Value with no value set.
//
// Deprecated: Use EMPTY instead as an empty value is a valid value.
export const INVALID = EMPTY

// BoolValue returns a [Value] for a bool value.
export function bool_value(v: boolean) -> Value {
    return Value { vtype: BOOL, numeric: bool_to_raw(v) }
}

// BoolSliceValue returns a [Value] for a []bool value.
//
// Note that many observability backends are not optimized to query, index, or
// aggregate complex attribute values. Complex values may also carry
// additional performance overhead. Prefer primitive values when
// possible.
export function bool_slice_value(v: [boolean]) -> Value {
    return Value { vtype: BOOLSLICE, slice: attribute::slice_value(v) }
}

// IntValue returns a [Value] for an int value.
//
// It is provided as a convenience for [Int64Value].
export function int_value(v: integer) -> Value {
    return int64_value((v as int64))
}

// IntSliceValue returns a [Value] for a []int value.
//
// It is provided as a convenience for [Int64SliceValue].
//
// Note that many observability backends are not optimized to query, index, or
// aggregate complex attribute values. Complex values may also carry
// additional performance overhead. Prefer primitive values when
// possible.
export function int_slice_value(v: [integer]) -> Value {
    let mutable val = Value { vtype: INT64_SLICE }
    when v.length() is {
        0 => {
            val.slice = ([int64; 0])::zero()
        }
        1 => {
            val.slice = ([int64; 1]) { (v[0] as int64) }
        }
        2 => {
            val.slice = ([int64; 2]) { (v[0] as int64), (v[1] as int64) }
        }
        3 => {
            val.slice = ([int64; 3]) { (v[0] as int64), (v[1] as int64), (v[2] as int64) }
        }
        _ => {
            let mutable cp = ([int64])::with_length(v.length())
            for (i, val_1) in v {
                cp[i] = (val_1 as int64)
            }
            val.slice = attribute::slice_value(cp)
        }
    }
    return val
}

// Int64Value returns a [Value] for an int64 value.
export function int64_value(v: int64) -> Value {
    return Value { vtype: INT64, numeric: int64_to_raw(v) }
}

// Int64SliceValue returns a [Value] for a []int64 value.
//
// Note that many observability backends are not optimized to query, index, or
// aggregate complex attribute values. Complex values may also carry
// additional performance overhead. Prefer primitive values when
// possible.
export function int64_slice_value(v: [int64]) -> Value {
    return Value { vtype: INT64_SLICE, slice: attribute::slice_value(v) }
}

// Float64Value returns a [Value] for a float64 value.
export function float64_value(v: float) -> Value {
    return Value { vtype: FLOAT64, numeric: float64_to_raw(v) }
}

// Float64SliceValue returns a [Value] for a []float64 value.
//
// Note that many observability backends are not optimized to query, index, or
// aggregate complex attribute values. Complex values may also carry
// additional performance overhead. Prefer primitive values when
// possible.
export function float64_slice_value(v: [float]) -> Value {
    return Value { vtype: FLOAT64_SLICE, slice: attribute::slice_value(v) }
}

// StringValue returns a [Value] for a string value.
export function string_value(v: string) -> Value {
    return Value { vtype: STRING, stringly: v }
}

// StringSliceValue returns a [Value] for a []string value.
//
// Note that many observability backends are not optimized to query, index, or
// aggregate complex attribute values. Complex values may also carry
// additional performance overhead. Prefer primitive values when
// possible.
export function string_slice_value(v: [string]) -> Value {
    return Value { vtype: STRINGSLICE, slice: attribute::slice_value(v) }
}

// ByteSliceValue returns a [Value] for a []byte value.
//
// Note that many observability backends are not optimized to query, index, or
// aggregate complex attribute values. Complex values may also carry
// additional performance overhead. Prefer primitive values when
// possible.
export function byte_slice_value(v: [byte]) -> Value {
    return Value { vtype: BYTESLICE, stringly: (v as string) }
}

// SliceValue returns a [Value] for a []Value value.
//
// Note that many observability backends are not optimized to query, index, or
// aggregate complex attribute values. Complex values may also carry
// additional performance overhead. Prefer primitive values when
// possible.
export function slice_value(v: [Value]...) -> Value {
    return Value { vtype: SLICE, slice: slice_value_1(v) }
}

// MapValue returns a [Value] for a []KeyValue value.
//
// Note that many observability backends are not optimized to query, index, or
// aggregate complex attribute values. Complex values may also carry
// additional performance overhead. Prefer primitive values when
// possible.
//
// Users should avoid providing duplicate keys; many receivers handle maps
// containing duplicate keys unpredictably.
//
// The order of v is not preserved.
export function map_value(v: [KeyValue]...) -> Value {
    return Value { vtype: MAP, slice: map_value_1(v) }
}

// Type returns v's type.
export function (v: Value).type() -> Type {
    return v.vtype
}

// AsBool returns the bool value. Make sure that the Value's type is
// BOOL.
export function (v: Value).as_bool() -> boolean {
    return raw_to_bool(v.numeric)
}

// AsBoolSlice returns the []bool value. Make sure that the Value's type is
// BOOLSLICE.
export function (v: Value).as_bool_slice() -> [boolean] {
    if v.vtype != BOOLSLICE {
        return nil
    }
    return v.as_bool_slice_1()
}

function (v: Value).as_bool_slice_1() -> [boolean] {
    return attribute::as_slice<boolean>(v.slice)
}

// AsInt64 returns the int64 value. Make sure that the Value's type is
// INT64.
export function (v: Value).as_int64() -> int64 {
    return raw_to_int64(v.numeric)
}

// AsInt64Slice returns the []int64 value. Make sure that the Value's type is
// INT64SLICE.
export function (v: Value).as_int64_slice() -> [int64] {
    if v.vtype != INT64_SLICE {
        return nil
    }
    return v.as_int64_slice_1()
}

function (v: Value).as_int64_slice_1() -> [int64] {
    return attribute::as_slice<int64>(v.slice)
}

// AsFloat64 returns the float64 value. Make sure that the Value's
// type is FLOAT64.
export function (v: Value).as_float64() -> float {
    return raw_to_float64(v.numeric)
}

// AsFloat64Slice returns the []float64 value. Make sure that the Value's type is
// FLOAT64SLICE.
export function (v: Value).as_float64_slice() -> [float] {
    if v.vtype != FLOAT64_SLICE {
        return nil
    }
    return v.as_float64_slice_1()
}

function (v: Value).as_float64_slice_1() -> [float] {
    return attribute::as_slice<float>(v.slice)
}

// AsString returns the string value. Make sure that the Value's type
// is STRING.
export function (v: Value).as_string() -> string {
    return v.stringly
}

// AsStringSlice returns the []string value. Make sure that the Value's type is
// STRINGSLICE.
export function (v: Value).as_string_slice() -> [string] {
    if v.vtype != STRINGSLICE {
        return nil
    }
    return v.as_string_slice_1()
}

function (v: Value).as_string_slice_1() -> [string] {
    return attribute::as_slice<string>(v.slice)
}

// AsSlice returns the []Value value. Make sure that the Value's type is
// SLICE.
export function (v: Value).as_slice() -> [Value] {
    if v.vtype != SLICE {
        return nil
    }
    return v.as_slice_1()
}

function (v: Value).as_slice_1() -> [Value] {
    when v.slice is {
        [Value; 0] => {
            return ([Value])::with_length(0)
        }
        [Value; 1] as vals => {
            return ([Value]) { vals[0] }
        }
        [Value; 2] as vals => {
            return ([Value]) { vals[0], vals[1] }
        }
        [Value; 3] as vals => {
            return ([Value]) { vals[0], vals[1], vals[2] }
        }
        [Value; 4] as vals => {
            return ([Value]) { vals[0], vals[1], vals[2], vals[3] }
        }
        [Value; 5] as vals => {
            return ([Value]) { vals[0], vals[1], vals[2], vals[3], vals[4] }
        }
        _ => {
            return as_value_slice_reflect(v.slice)
        }
    }
}

function as_value_slice_reflect(v: any) -> [Value] {
    let rv = reflect::value_of(v)
    if not rv.is_valid() or (rv.kind() != reflect::ARRAY) or (rv.type().elem() != reflect::type_for<Value>()) {
        return nil
    }
    let cpy = ([Value])::with_length(rv.len())
    if cpy.length() > 0 {
        _ = reflect::copy(reflect::value_of(cpy), rv)
    }
    return cpy
}

// AsMap returns the []KeyValue value. Make sure that the Value's type is
// MAP.
//
// The returned slice is sorted by key and may differ from the order
// provided when creating the map value.
//
// The returned slice may contain duplicate keys if duplicate keys were
// provided when creating the map value. Callers should not assume the returned
// keys are unique.
export function (v: Value).as_map() -> [KeyValue] {
    if v.vtype != MAP {
        return nil
    }
    return v.as_map_1()
}

function (v: Value).as_map_1() -> [KeyValue] {
    when v.slice is {
        [KeyValue; 0] => {
            return ([KeyValue])::with_length(0)
        }
        [KeyValue; 1] as vals => {
            return ([KeyValue]) { vals[0] }
        }
        [KeyValue; 2] as vals => {
            return ([KeyValue]) { vals[0], vals[1] }
        }
        [KeyValue; 3] as vals => {
            return ([KeyValue]) { vals[0], vals[1], vals[2] }
        }
        [KeyValue; 4] as vals => {
            return ([KeyValue]) { vals[0], vals[1], vals[2], vals[3] }
        }
        [KeyValue; 5] as vals => {
            return ([KeyValue]) { vals[0], vals[1], vals[2], vals[3], vals[4] }
        }
        _ => {
            return as_key_value_slice_reflect(v.slice)
        }
    }
}

function as_key_value_slice_reflect(v: any) -> [KeyValue] {
    let rv = reflect::value_of(v)
    if not rv.is_valid() or (rv.kind() != reflect::ARRAY) or (rv.type().elem() != reflect::type_for<KeyValue>()) {
        return nil
    }
    let cpy = ([KeyValue])::with_length(rv.len())
    if cpy.length() > 0 {
        _ = reflect::copy(reflect::value_of(cpy), rv)
    }
    return cpy
}

// AsByteSlice returns the bytes value. Make sure that the Value's type
// is BYTESLICE.
export function (v: Value).as_byte_slice() -> [byte] {
    if v.vtype != BYTESLICE {
        return nil
    }
    return v.as_byte_slice_1()
}

function (v: Value).as_byte_slice_1() -> [byte] {
    return (v.stringly as [byte])
}

struct UnknownValueType {
}

// AsInterface returns Value's data as any.
export function (v: Value).as_interface() -> any {
    when v.type() is {
        BOOL => {
            return v.as_bool()
        }
        BOOLSLICE => {
            return v.as_bool_slice_1()
        }
        INT64 => {
            return v.as_int64()
        }
        INT64_SLICE => {
            return v.as_int64_slice_1()
        }
        FLOAT64 => {
            return v.as_float64()
        }
        FLOAT64_SLICE => {
            return v.as_float64_slice_1()
        }
        STRING => {
            return v.stringly
        }
        STRINGSLICE => {
            return v.as_string_slice_1()
        }
        BYTESLICE => {
            return v.as_byte_slice_1()
        }
        SLICE => {
            return v.as_slice_1()
        }
        MAP => {
            return v.as_map_1()
        }
        EMPTY => {
            return nil
        }
    }
    return UnknownValueType {}
}

// String returns a string representation of Value using the
// [OpenTelemetry AnyValue representation for non-OTLP protocols] rules.
//
// Strings are returned as-is without JSON quoting, booleans and integers use
// JSON literals, floating-point values use JSON numbers except that NaN and
// ±Inf are rendered as NaN, Infinity, and -Infinity, byte slices are
// base64-encoded, empty values are the empty string, slices are encoded as JSON
// arrays, and maps are encoded as JSON objects. String, byte, and special
// floating-point values inside arrays and maps are encoded as JSON strings, and
// empty values inside arrays and maps are encoded as null.
//
// [OpenTelemetry AnyValue representation for non-OTLP protocols]: https://opentelemetry.io/docs/specs/otel/common/#anyvalue-representation-for-non-otlp-protocols
export function (v: Value).string() -> string {
    when v.type() is {
        BOOL => {
            return strconv::format_bool(v.as_bool())
        }
        BOOLSLICE => {
            return format_bool_slice_value(v.slice)
        }
        INT64 => {
            return strconv::format_int(v.as_int64(), 10)
        }
        INT64_SLICE => {
            return format_int64_slice_value(v.slice)
        }
        FLOAT64 => {
            return format_float64(v.as_float64())
        }
        FLOAT64_SLICE => {
            return format_float64_slice_value(v.slice)
        }
        STRING => {
            return v.stringly
        }
        STRINGSLICE => {
            return format_string_slice_value(v.slice)
        }
        BYTESLICE => {
            return format_byte_slice(v.stringly)
        }
        SLICE => {
            return format_value_slice_value(v.slice)
        }
        MAP => {
            return format_map_value(v.slice)
        }
        EMPTY => {
            return ""
        }
        _ => {
            return "unknown"
        }
    }
}

// Emit returns a string representation of Value's data.
//
// Deprecated: Use [Value.String] instead.
export function (v: Value).emit() -> string {
    when v.type() is {
        BOOLSLICE => {
            return fmt::sprint(v.as_bool_slice_1())
        }
        BOOL => {
            return strconv::format_bool(v.as_bool())
        }
        INT64_SLICE => {
            let (j, err) = json::marshal(v.as_int64_slice_1())
            if err != nil {
                return fmt::sprintf("invalid: %v", v.as_int64_slice_1())
            }
            return (j as string)
        }
        INT64 => {
            return strconv::format_int(v.as_int64(), 10)
        }
        FLOAT64_SLICE => {
            let (j_1, err_1) = json::marshal(v.as_float64_slice_1())
            if err_1 != nil {
                return fmt::sprintf("invalid: %v", v.as_float64_slice_1())
            }
            return (j_1 as string)
        }
        FLOAT64 => {
            return fmt::sprint(v.as_float64())
        }
        STRINGSLICE => {
            let (j_2, err_2) = json::marshal(v.as_string_slice_1())
            if err_2 != nil {
                return fmt::sprintf("invalid: %v", v.as_string_slice_1())
            }
            return (j_2 as string)
        }
        STRING => {
            return v.stringly
        }
        BYTESLICE => {
            return format_byte_slice(v.stringly)
        }
        SLICE => {
            return format_value_slice_value(v.slice)
        }
        MAP => {
            return format_map_value(v.slice)
        }
        EMPTY => {
            return ""
        }
        _ => {
            return "unknown"
        }
    }
}

const JSON_ARRAY_BRACKETS_LEN = "[]".length()
const BOOL_ARRAY_ELEM_MAX_LEN = "false".length()
const INT64_ARRAY_ELEM_MAX_LEN = "-9223372036854775808".length()
const FLOAT64_ARRAY_ELEM_MAX_LEN = "-1.7976931348623157e+308".length()
const COMMA_LEN = ",".length()

function slice_value_1(v: [Value]) -> any {
    when v.length() is {
        0 => {
            return ([Value; 0])::zero()
        }
        1 => {
            return ([Value; 1]) { v[0] }
        }
        2 => {
            return ([Value; 2]) { v[0], v[1] }
        }
        3 => {
            return ([Value; 3]) { v[0], v[1], v[2] }
        }
        4 => {
            return ([Value; 4]) { v[0], v[1], v[2], v[3] }
        }
        5 => {
            return ([Value; 5]) { v[0], v[1], v[2], v[3], v[4] }
        }
        _ => {
            return slice_value_reflect(v)
        }
    }
}

function slice_value_reflect(v: [Value]) -> any {
    let cp = reflect::new(reflect::array_of(v.length(), reflect::type_for<Value>())).elem()
    reflect::copy(cp, reflect::value_of(v))
    return cp.interface()
}

function map_value_1(v: [KeyValue]) -> any {
    when v.length() is {
        0 => {
            return ([KeyValue; 0])::zero()
        }
        1 => {
            return ([KeyValue; 1]) { v[0] }
        }
        2 => {
            let vals = ([KeyValue; 2]) { v[0], v[1] }
            sort_key_values(vals[..])
            return vals
        }
        3 => {
            let vals_1 = ([KeyValue; 3]) { v[0], v[1], v[2] }
            sort_key_values(vals_1[..])
            return vals_1
        }
        4 => {
            let vals_2 = ([KeyValue; 4]) { v[0], v[1], v[2], v[3] }
            sort_key_values(vals_2[..])
            return vals_2
        }
        5 => {
            let vals_3 = ([KeyValue; 5]) { v[0], v[1], v[2], v[3], v[4] }
            sort_key_values(vals_3[..])
            return vals_3
        }
        _ => {
            return map_value_reflect(v)
        }
    }
}

function map_value_reflect(v: [KeyValue]) -> any {
    let cp = reflect::new(reflect::array_of(v.length(), reflect::type_for<KeyValue>())).elem()
    reflect::copy(cp, reflect::value_of(v))
    let vals = assert_as<[KeyValue]>(cp.slice(0, v.length()).interface())
    sort_key_values(vals)
    return cp.interface()
}

function sort_key_values(vals: [KeyValue]) {
    slices::sort_stable_func(vals, function(a: KeyValue, b: KeyValue) -> integer {
        return cmp::compare(a.key, b.key)
    })
}

function format_bool_slice_value(v: any) -> string {
    when v is {
        [boolean; 0] => {
            return "[]"
        }
        [boolean; 1] as vals => {
            return format_bool_slice(vals[..])
        }
        [boolean; 2] as vals => {
            return format_bool_slice(vals[..])
        }
        [boolean; 3] as vals => {
            return format_bool_slice(vals[..])
        }
        _ => {
            return format_bool_slice_reflect(v)
        }
    }
}

function format_bool_slice(vals: [boolean]) -> string {
    let b: strings::Builder = strings::Builder {}
    append_bool_slice(&b, vals)
    return b.string()
}

function format_bool_slice_reflect(v: any) -> string {
    let b: strings::Builder = strings::Builder {}
    append_bool_slice_reflect(&b, reflect::value_of(v))
    return b.string()
}

function append_bool_slice_value(dst: &strings::Builder, v: any) {
    when v is {
        [boolean; 0] => {
            (_, _) = dst.write_string("[]")
        }
        [boolean; 1] as vals => {
            append_bool_slice(dst, vals[..])
        }
        [boolean; 2] as vals => {
            append_bool_slice(dst, vals[..])
        }
        [boolean; 3] as vals => {
            append_bool_slice(dst, vals[..])
        }
        _ => {
            append_bool_slice_reflect(dst, reflect::value_of(v))
        }
    }
}

function append_bool_slice(dst: &strings::Builder, vals: [boolean]) {
    dst.grow(JSON_ARRAY_BRACKETS_LEN + (vals.length() * (BOOL_ARRAY_ELEM_MAX_LEN + COMMA_LEN)))
    _ = dst.write_byte('[')
    for (i, val) in vals {
        if i > 0 {
            _ = dst.write_byte(',')
        }
        if val {
            (_, _) = dst.write_string("true")
        } else {
            (_, _) = dst.write_string("false")
        }
    }
    _ = dst.write_byte(']')
}

function append_bool_slice_reflect(dst: &strings::Builder, rv: reflect::Value) {
    dst.grow(JSON_ARRAY_BRACKETS_LEN + (rv.len() * (BOOL_ARRAY_ELEM_MAX_LEN + COMMA_LEN)))
    _ = dst.write_byte('[')
    {
        let mutable i = 0
        while i < rv.len() {
            if i > 0 {
                _ = dst.write_byte(',')
            }
            if rv.index(i).bool() {
                (_, _) = dst.write_string("true")
            } else {
                (_, _) = dst.write_string("false")
            }
            i += 1
        }
    }
    _ = dst.write_byte(']')
}

function format_int64_slice_value(v: any) -> string {
    when v is {
        [int64; 0] => {
            return "[]"
        }
        [int64; 1] as vals => {
            return format_int64_slice(vals[..])
        }
        [int64; 2] as vals => {
            return format_int64_slice(vals[..])
        }
        [int64; 3] as vals => {
            return format_int64_slice(vals[..])
        }
        _ => {
            return format_int64_slice_reflect(v)
        }
    }
}

function format_int64_slice(vals: [int64]) -> string {
    let b: strings::Builder = strings::Builder {}
    append_int64_slice(&b, vals)
    return b.string()
}

function format_int64_slice_reflect(v: any) -> string {
    let b: strings::Builder = strings::Builder {}
    append_int64_slice_reflect(&b, reflect::value_of(v))
    return b.string()
}

function append_int64_slice_value(dst: &strings::Builder, v: any) {
    when v is {
        [int64; 0] => {
            (_, _) = dst.write_string("[]")
        }
        [int64; 1] as vals => {
            append_int64_slice(dst, vals[..])
        }
        [int64; 2] as vals => {
            append_int64_slice(dst, vals[..])
        }
        [int64; 3] as vals => {
            append_int64_slice(dst, vals[..])
        }
        _ => {
            append_int64_slice_reflect(dst, reflect::value_of(v))
        }
    }
}

function append_int64_slice(dst: &strings::Builder, vals: [int64]) {
    dst.grow(JSON_ARRAY_BRACKETS_LEN + (vals.length() * (INT64_ARRAY_ELEM_MAX_LEN + COMMA_LEN)))
    _ = dst.write_byte('[')
    let buf: [byte; INT64_ARRAY_ELEM_MAX_LEN] = ([byte; INT64_ARRAY_ELEM_MAX_LEN])::zero()
    for (i, val) in vals {
        if i > 0 {
            _ = dst.write_byte(',')
        }
        let out = strconv::append_int(buf[..<0], val, 10)
        (_, _) = dst.write(out)
    }
    _ = dst.write_byte(']')
}

function append_int64_slice_reflect(dst: &strings::Builder, rv: reflect::Value) {
    dst.grow(JSON_ARRAY_BRACKETS_LEN + (rv.len() * (INT64_ARRAY_ELEM_MAX_LEN + COMMA_LEN)))
    _ = dst.write_byte('[')
    let scratch: [byte; INT64_ARRAY_ELEM_MAX_LEN] = ([byte; INT64_ARRAY_ELEM_MAX_LEN])::zero()
    {
        let mutable i = 0
        while i < rv.len() {
            if i > 0 {
                _ = dst.write_byte(',')
            }
            let out = strconv::append_int(scratch[..<0], rv.index(i).int(), 10)
            (_, _) = dst.write(out)
            i += 1
        }
    }
    _ = dst.write_byte(']')
}

function format_float64(v: float) -> string {
    when {
        math::is_nan(v) => {
            return "NaN"
        }
        math::is_inf(v, 1) => {
            return "Infinity"
        }
        math::is_inf(v, -1) => {
            return "-Infinity"
        }
        _ => {
            return strconv::format_float(v, 'g', -1, 64)
        }
    }
}

function format_float64_slice_value(v: any) -> string {
    when v is {
        [float; 0] => {
            return "[]"
        }
        [float; 1] as vals => {
            return format_float64_slice(vals[..])
        }
        [float; 2] as vals => {
            return format_float64_slice(vals[..])
        }
        [float; 3] as vals => {
            return format_float64_slice(vals[..])
        }
        _ => {
            return format_float64_slice_reflect(v)
        }
    }
}

function format_float64_slice(vals: [float]) -> string {
    let b: strings::Builder = strings::Builder {}
    append_float64_slice(&b, vals)
    return b.string()
}

function format_float64_slice_reflect(v: any) -> string {
    let b: strings::Builder = strings::Builder {}
    append_float64_slice_reflect(&b, reflect::value_of(v))
    return b.string()
}

function append_float64_slice_value(dst: &strings::Builder, v: any) {
    when v is {
        [float; 0] => {
            (_, _) = dst.write_string("[]")
        }
        [float; 1] as vals => {
            append_float64_slice(dst, vals[..])
        }
        [float; 2] as vals => {
            append_float64_slice(dst, vals[..])
        }
        [float; 3] as vals => {
            append_float64_slice(dst, vals[..])
        }
        _ => {
            append_float64_slice_reflect(dst, reflect::value_of(v))
        }
    }
}

function append_float64_slice(dst: &strings::Builder, vals: [float]) {
    dst.grow(JSON_ARRAY_BRACKETS_LEN + (vals.length() * (FLOAT64_ARRAY_ELEM_MAX_LEN + COMMA_LEN)))
    _ = dst.write_byte('[')
    let buf: [byte; FLOAT64_ARRAY_ELEM_MAX_LEN] = ([byte; FLOAT64_ARRAY_ELEM_MAX_LEN])::zero()
    for (i, val) in vals {
        if i > 0 {
            _ = dst.write_byte(',')
        }
        when {
            math::is_nan(val) => {
                (_, _) = dst.write_string("\"NaN\"")
            }
            math::is_inf(val, 1) => {
                (_, _) = dst.write_string("\"Infinity\"")
            }
            math::is_inf(val, -1) => {
                (_, _) = dst.write_string("\"-Infinity\"")
            }
            _ => {
                let out = strconv::append_float(buf[..<0], val, 'g', -1, 64)
                (_, _) = dst.write(out)
            }
        }
    }
    _ = dst.write_byte(']')
}

function append_float64_slice_reflect(dst: &strings::Builder, rv: reflect::Value) {
    dst.grow(JSON_ARRAY_BRACKETS_LEN + (rv.len() * (FLOAT64_ARRAY_ELEM_MAX_LEN + COMMA_LEN)))
    _ = dst.write_byte('[')
    let scratch: [byte; FLOAT64_ARRAY_ELEM_MAX_LEN] = ([byte; FLOAT64_ARRAY_ELEM_MAX_LEN])::zero()
    {
        let mutable i = 0
        while i < rv.len() {
            if i > 0 {
                _ = dst.write_byte(',')
            }
            let val = rv.index(i).float()
            when {
                math::is_nan(val) => {
                    (_, _) = dst.write_string("\"NaN\"")
                }
                math::is_inf(val, 1) => {
                    (_, _) = dst.write_string("\"Infinity\"")
                }
                math::is_inf(val, -1) => {
                    (_, _) = dst.write_string("\"-Infinity\"")
                }
                _ => {
                    let out = strconv::append_float(scratch[..<0], val, 'g', -1, 64)
                    (_, _) = dst.write(out)
                }
            }
            i += 1
        }
    }
    _ = dst.write_byte(']')
}

function format_string_slice_value(v: any) -> string {
    when v is {
        [string; 0] => {
            return "[]"
        }
        [string; 1] as vals => {
            return format_string_slice(vals[..])
        }
        [string; 2] as vals => {
            return format_string_slice(vals[..])
        }
        [string; 3] as vals => {
            return format_string_slice(vals[..])
        }
        _ => {
            return format_string_slice_reflect(v)
        }
    }
}

function format_string_slice(vals: [string]) -> string {
    let b: strings::Builder = strings::Builder {}
    append_string_slice(&b, vals)
    return b.string()
}

function format_string_slice_reflect(v: any) -> string {
    let b: strings::Builder = strings::Builder {}
    append_string_slice_reflect(&b, reflect::value_of(v))
    return b.string()
}

function append_string_slice_value(dst: &strings::Builder, v: any) {
    when v is {
        [string; 0] => {
            (_, _) = dst.write_string("[]")
        }
        [string; 1] as vals => {
            append_string_slice(dst, vals[..])
        }
        [string; 2] as vals => {
            append_string_slice(dst, vals[..])
        }
        [string; 3] as vals => {
            append_string_slice(dst, vals[..])
        }
        _ => {
            append_string_slice_reflect(dst, reflect::value_of(v))
        }
    }
}

function append_string_slice(dst: &strings::Builder, vals: [string]) {
    let mutable size = JSON_ARRAY_BRACKETS_LEN
    for val in vals {
        size += val.length() + COMMA_LEN + 2
    }
    dst.grow(size)
    _ = dst.write_byte('[')
    for (i, val_1) in vals {
        if i > 0 {
            _ = dst.write_byte(',')
        }
        append_json_string(dst, val_1)
    }
    _ = dst.write_byte(']')
}

function append_string_slice_reflect(dst: &strings::Builder, rv: reflect::Value) {
    let mutable size = JSON_ARRAY_BRACKETS_LEN
    {
        let mutable i = 0
        while i < rv.len() {
            size += rv.index(i).string().length() + COMMA_LEN + 2
            i += 1
        }
    }
    dst.grow(size)
    _ = dst.write_byte('[')
    {
        let mutable i_1 = 0
        while i_1 < rv.len() {
            if i_1 > 0 {
                _ = dst.write_byte(',')
            }
            append_json_string(dst, rv.index(i_1).string())
            i_1 += 1
        }
    }
    _ = dst.write_byte(']')
}

function format_byte_slice(v: string) -> string {
    let b: strings::Builder = strings::Builder {}
    append_base64(&b, v)
    return b.string()
}

function format_value_slice_value(v: any) -> string {
    when v is {
        [Value; 0] => {
            return "[]"
        }
        [Value; 1] as vals => {
            return format_value_slice(vals[..])
        }
        [Value; 2] as vals => {
            return format_value_slice(vals[..])
        }
        [Value; 3] as vals => {
            return format_value_slice(vals[..])
        }
        [Value; 4] as vals => {
            return format_value_slice(vals[..])
        }
        [Value; 5] as vals => {
            return format_value_slice(vals[..])
        }
        _ => {
            return format_value_slice_reflect(v)
        }
    }
}

function format_value_slice(vals: [Value]) -> string {
    let b: strings::Builder = strings::Builder {}
    append_value_slice(&b, vals)
    return b.string()
}

function format_value_slice_reflect(v: any) -> string {
    let b: strings::Builder = strings::Builder {}
    append_value_slice_reflect(&b, reflect::value_of(v))
    return b.string()
}

function format_map_value(v: any) -> string {
    when v is {
        [KeyValue; 0] => {
            return "{}"
        }
        [KeyValue; 1] as vals => {
            return format_map(vals[..])
        }
        [KeyValue; 2] as vals => {
            return format_map(vals[..])
        }
        [KeyValue; 3] as vals => {
            return format_map(vals[..])
        }
        [KeyValue; 4] as vals => {
            return format_map(vals[..])
        }
        [KeyValue; 5] as vals => {
            return format_map(vals[..])
        }
        _ => {
            return format_map_reflect(v)
        }
    }
}

function format_map(vals: [KeyValue]) -> string {
    let b: strings::Builder = strings::Builder {}
    append_map(&b, vals)
    return b.string()
}

function format_map_reflect(v: any) -> string {
    let b: strings::Builder = strings::Builder {}
    append_map_reflect(&b, reflect::value_of(v))
    return b.string()
}

function append_value_slice_value(dst: &strings::Builder, v: any) {
    when v is {
        [Value; 0] => {
            (_, _) = dst.write_string("[]")
        }
        [Value; 1] as vals => {
            append_value_slice(dst, vals[..])
        }
        [Value; 2] as vals => {
            append_value_slice(dst, vals[..])
        }
        [Value; 3] as vals => {
            append_value_slice(dst, vals[..])
        }
        [Value; 4] as vals => {
            append_value_slice(dst, vals[..])
        }
        [Value; 5] as vals => {
            append_value_slice(dst, vals[..])
        }
        _ => {
            append_value_slice_reflect(dst, reflect::value_of(v))
        }
    }
}

function append_value_slice(dst: &strings::Builder, vals: [Value]) {
    dst.grow(JSON_ARRAY_BRACKETS_LEN + (vals.length() * COMMA_LEN) + (vals.length() * 10))
    _ = dst.write_byte('[')
    for (i, val) in vals {
        if i > 0 {
            _ = dst.write_byte(',')
        }
        append_json_value(dst, val)
    }
    _ = dst.write_byte(']')
}

function append_value_slice_reflect(dst: &strings::Builder, rv: reflect::Value) {
    dst.grow(JSON_ARRAY_BRACKETS_LEN + (rv.len() * COMMA_LEN) + (rv.len() * 10))
    _ = dst.write_byte('[')
    {
        let mutable i = 0
        while i < rv.len() {
            if i > 0 {
                _ = dst.write_byte(',')
            }
            append_json_value(dst, assert_as<Value>(rv.index(i).interface()))
            i += 1
        }
    }
    _ = dst.write_byte(']')
}

function append_map_value(dst: &strings::Builder, v: any) {
    when v is {
        [KeyValue; 0] => {
            (_, _) = dst.write_string("{}")
        }
        [KeyValue; 1] as vals => {
            append_map(dst, vals[..])
        }
        [KeyValue; 2] as vals => {
            append_map(dst, vals[..])
        }
        [KeyValue; 3] as vals => {
            append_map(dst, vals[..])
        }
        [KeyValue; 4] as vals => {
            append_map(dst, vals[..])
        }
        [KeyValue; 5] as vals => {
            append_map(dst, vals[..])
        }
        _ => {
            append_map_reflect(dst, reflect::value_of(v))
        }
    }
}

function append_map(dst: &strings::Builder, vals: [KeyValue]) {
    let mutable size = "{}".length() + (vals.length() * COMMA_LEN) + (vals.length() * 32)
    for val in vals {
        size += val.key.length() + "\"\":".length()
    }
    dst.grow(size)
    _ = dst.write_byte('{')
    for (i, val_1) in vals {
        if i > 0 {
            _ = dst.write_byte(',')
        }
        append_json_string(dst, (val_1.key as string))
        _ = dst.write_byte(':')
        append_json_value(dst, val_1.value)
    }
    _ = dst.write_byte('}')
}

function append_map_reflect(dst: &strings::Builder, rv: reflect::Value) {
    let mutable size = "{}".length() + (rv.len() * COMMA_LEN) + (rv.len() * 32)
    {
        let mutable i = 0
        while i < rv.len() {
            size += rv.index(i).field(0).string().length() + "\"\":".length()
            i += 1
        }
    }
    dst.grow(size)
    _ = dst.write_byte('{')
    {
        let mutable i_1 = 0
        while i_1 < rv.len() {
            if i_1 > 0 {
                _ = dst.write_byte(',')
            }
            let val = assert_as<KeyValue>(rv.index(i_1).interface())
            append_json_string(dst, (val.key as string))
            _ = dst.write_byte(':')
            append_json_value(dst, val.value)
            i_1 += 1
        }
    }
    _ = dst.write_byte('}')
}

function append_json_value(dst: &strings::Builder, v: Value) {
    when v.type() is {
        BOOL => {
            if v.as_bool() {
                (_, _) = dst.write_string("true")
            } else {
                (_, _) = dst.write_string("false")
            }
        }
        BOOLSLICE => {
            append_bool_slice_value(dst, v.slice)
        }
        INT64 => {
            let buf: [byte; INT64_ARRAY_ELEM_MAX_LEN] = ([byte; INT64_ARRAY_ELEM_MAX_LEN])::zero()
            let out = strconv::append_int(buf[..<0], v.as_int64(), 10)
            (_, _) = dst.write(out)
        }
        INT64_SLICE => {
            append_int64_slice_value(dst, v.slice)
        }
        FLOAT64 => {
            let val = v.as_float64()
            when {
                math::is_nan(val) => {
                    append_json_string(dst, "NaN")
                }
                math::is_inf(val, 1) => {
                    append_json_string(dst, "Infinity")
                }
                math::is_inf(val, -1) => {
                    append_json_string(dst, "-Infinity")
                }
                _ => {
                    let buf_1: [byte; FLOAT64_ARRAY_ELEM_MAX_LEN] = ([byte; FLOAT64_ARRAY_ELEM_MAX_LEN])::zero()
                    let out_1 = strconv::append_float(buf_1[..<0], val, 'g', -1, 64)
                    (_, _) = dst.write(out_1)
                }
            }
        }
        FLOAT64_SLICE => {
            append_float64_slice_value(dst, v.slice)
        }
        STRING => {
            append_json_string(dst, v.stringly)
        }
        STRINGSLICE => {
            append_string_slice_value(dst, v.slice)
        }
        BYTESLICE => {
            _ = dst.write_byte('"')
            append_base64(dst, v.stringly)
            _ = dst.write_byte('"')
        }
        SLICE => {
            append_value_slice_value(dst, v.slice)
        }
        MAP => {
            append_map_value(dst, v.slice)
        }
        EMPTY => {
            (_, _) = dst.write_string("null")
        }
        _ => {
            append_json_string(dst, "unknown")
        }
    }
}

// appendJSONString appends s to dst as a JSON string literal.
//
// This is adapted from the Go standard library's encoding/json
// [appendString implementation]. It keeps the same escaping behavior we need
// here, but writes directly into a strings.Builder and intentionally does not
// apply HTML escaping because the OpenTelemetry non-OTLP AnyValue representation
// only requires JSON array string encoding. We inline this instead of using
// encoding/json so slice formatting avoids allocations and reflection.
//
// [appendString implementation]: https://github.com/golang/go/blob/3b5954c6349d31465dca409b45ab6597e0942d9f/src/encoding/json/encode.go#L998-L1064
function append_json_string(dst: &strings::Builder, s: string) {
    const HEX = "0123456789abcdef"
    _ = dst.write_byte('"')
    let mutable start = 0
    {
        let mutable i = 0
        while i < s.length() {
            {
                let c = s[i]
                if c < utf8::RUNE_SELF {
                    if (c >= 0x20) and (c != '\\') and (c != '"') {
                        i += 1
                        continue
                    }
                    if start < i {
                        (_, _) = dst.write_string(s[start..<i])
                    }
                    when c is {
                        '\\' | '"' => {
                            _ = dst.write_byte('\\')
                            _ = dst.write_byte(c)
                        }
                        '\b' => {
                            (_, _) = dst.write_string("\\b")
                        }
                        '\f' => {
                            (_, _) = dst.write_string("\\f")
                        }
                        '\n' => {
                            (_, _) = dst.write_string("\\n")
                        }
                        '\r' => {
                            (_, _) = dst.write_string("\\r")
                        }
                        '\t' => {
                            (_, _) = dst.write_string("\\t")
                        }
                        _ => {
                            (_, _) = dst.write_string("\\u00")
                            _ = dst.write_byte(HEX[c >> 4])
                            _ = dst.write_byte(HEX[c & 0x0f])
                        }
                    }
                    i += 1
                    start = i
                    continue
                }
            }
            let (r, size) = utf8::decode_rune_in_string(s[i..])
            if (r == utf8::RUNE_ERROR) and (size == 1) {
                if start < i {
                    (_, _) = dst.write_string(s[start..<i])
                }
                (_, _) = dst.write_string("\\ufffd")
                i += 1
                start = i
                continue
            }
            if (r == '\u2028') or (r == '\u2029') {
                if start < i {
                    (_, _) = dst.write_string(s[start..<i])
                }
                (_, _) = dst.write_string("\\u202")
                _ = dst.write_byte(HEX[r & 0x0f])
                i += size
                start = i
                continue
            }
            i += size
        }
    }
    if start < s.length() {
        (_, _) = dst.write_string(s[start..])
    }
    _ = dst.write_byte('"')
}

// This is adapted from the Go standard library's encoding/base64
// [Encoding.Encode implementation]. It keeps the same encoding behavior we need
// here, but writes directly into a strings.Builder. We inline this instead of using
// encoding/base64 to avoid allocations.
//
// [Encoding.Encode implementation]: https://github.com/golang/go/blob/3b5954c6349d31465dca409b45ab6597e0942d9f/src/encoding/base64/base64.go#L139-L189
function append_base64(dst: &strings::Builder, s: string) {
    const ENCODE = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
    dst.grow(base64::std_encoding.encoded_len(s.length()))
    let mutable i = 0
    while (i + 2) < s.length() {
        let n = ((s[i] as uint32) << 16) | ((s[i + 1] as uint32) << 8) | (s[i + 2] as uint32)
        _ = dst.write_byte(ENCODE[(n >> 18) & 0x3f])
        _ = dst.write_byte(ENCODE[(n >> 12) & 0x3f])
        _ = dst.write_byte(ENCODE[(n >> 6) & 0x3f])
        _ = dst.write_byte(ENCODE[n & 0x3f])
        i += 3
    }
    when s.length() - i is {
        1 => {
            let n_1 = (s[i] as uint32) << 16
            _ = dst.write_byte(ENCODE[(n_1 >> 18) & 0x3f])
            _ = dst.write_byte(ENCODE[(n_1 >> 12) & 0x3f])
            _ = dst.write_byte('=')
            _ = dst.write_byte('=')
        }
        2 => {
            let n_2 = ((s[i] as uint32) << 16) | ((s[i + 1] as uint32) << 8)
            _ = dst.write_byte(ENCODE[(n_2 >> 18) & 0x3f])
            _ = dst.write_byte(ENCODE[(n_2 >> 12) & 0x3f])
            _ = dst.write_byte(ENCODE[(n_2 >> 6) & 0x3f])
            _ = dst.write_byte('=')
        }
    }
}

// MarshalJSON returns the JSON encoding of the Value.
export function (v: Value).marshal_json() -> ([byte], Error) {
    let mutable json_val: struct { export type: string `json:"Type" xml:"Type,xdefault"`, export value: any `json:"Value" xml:"Value,xdefault"` } = struct { export type: string `json:"Type" xml:"Type,xdefault"`, export value: any `json:"Value" xml:"Value,xdefault"` } {}
    json_val.type = v.type().string()
    json_val.value = v.as_interface()
    return json::marshal(json_val)
}
