// Copyright The OpenTelemetry Authors
// SPDX-License-Identifier: Apache-2.0

module telemetry

import bytes as bytes_pkg
import cmp
import encoding.base64
import encoding.json
import errors
import fmt
import io
import math
import slices
import strconv
import unsafe

// A Value represents a structured value.
// A zero value is valid and represents an empty value.
export struct Value {
    no_cmp: [() -> unit; 0],
    num: uint64,
    any: any,
}

type Stringptr = &byte
// bytesptr represents a value in Value.any for KindBytes Values.
type Bytesptr = &byte
// sliceptr represents a value in Value.any for KindSlice Values.
type Sliceptr = &Value
// mapptr represents a value in Value.any for KindMap Values.
type Mapptr = &Attr

// ValueKind is the kind of a [Value].
export type ValueKind = integer

// ValueKind values.
export const VALUE_KIND_EMPTY: ValueKind = 0
export const VALUE_KIND_BOOL: ValueKind = 1
export const VALUE_KIND_FLOAT64: ValueKind = 2
export const VALUE_KIND_INT64: ValueKind = 3
export const VALUE_KIND_STRING: ValueKind = 4
export const VALUE_KIND_BYTES: ValueKind = 5
export const VALUE_KIND_SLICE: ValueKind = 6
export const VALUE_KIND_MAP: ValueKind = 7

let value_kind_strings = ([string]) { "Empty", "Bool", "Float64", "Int64", "String", "Bytes", "Slice", "Map" }

export function (k: ValueKind).string() -> string {
    if (k >= 0) and ((k as integer) < value_kind_strings.length()) {
        return value_kind_strings[k]
    }
    return "<unknown telemetry.ValueKind>"
}

// StringValue returns a new [Value] for a string.
export function string_value(v: string) -> Value {
    return Value { num: (v.length() as uint64), any: (unsafe::string_data(v) as Stringptr) }
}

// IntValue returns a [Value] for an int.
export function int_value(v: integer) -> Value {
    return int64_value((v as int64))
}

// Int64Value returns a [Value] for an int64.
export function int64_value(v: int64) -> Value {
    return Value { num: (v as uint64), any: VALUE_KIND_INT64 }
}

// Float64Value returns a [Value] for a float64.
export function float64_value(v: float) -> Value {
    return Value { num: math::float64bits(v), any: VALUE_KIND_FLOAT64 }
}

// BoolValue returns a [Value] for a bool.
export function bool_value(v: boolean) -> Value {
    let mutable n: uint64 = 0
    if v {
        n = 1
    }
    return Value { num: n, any: VALUE_KIND_BOOL }
}

// BytesValue returns a [Value] for a byte slice. The passed slice must not be
// changed after it is passed.
export function bytes_value(v: [byte]) -> Value {
    return Value { num: (v.length() as uint64), any: (unsafe::slice_data(v) as Bytesptr) }
}

// SliceValue returns a [Value] for a slice of [Value]. The passed slice must
// not be changed after it is passed.
export function slice_value(vs: [Value]...) -> Value {
    return Value { num: (vs.length() as uint64), any: (unsafe::slice_data(vs) as Sliceptr) }
}

// MapValue returns a new [Value] for a slice of key-value pairs. The passed
// slice must not be changed after it is passed.
export function map_value(kvs: [Attr]...) -> Value {
    return Value { num: (kvs.length() as uint64), any: (unsafe::slice_data(kvs) as Mapptr) }
}

// AsString returns the value held by v as a string.
export function (v: Value).as_string() -> string {
    {
        let (sp, ok) = try_as<Stringptr>(v.any)
        if ok {
            return unsafe::string(sp, v.num)
        }
    }
    return ""
}

// asString returns the value held by v as a string. It will panic if the Value
// is not KindString.
function (v: Value).as_string_1() -> string {
    return unsafe::string(assert_as<Stringptr>(v.any), v.num)
}

// AsInt64 returns the value held by v as an int64.
export function (v: Value).as_int64() -> int64 {
    if v.kind() != VALUE_KIND_INT64 {
        return 0
    }
    return v.as_int64_1()
}

// asInt64 returns the value held by v as an int64. If v is not of KindInt64,
// this will return garbage.
function (v: Value).as_int64_1() -> int64 {
    return (v.num as int64)
}

// AsBool returns the value held by v as a bool.
export function (v: Value).as_bool() -> boolean {
    if v.kind() != VALUE_KIND_BOOL {
        return false
    }
    return v.as_bool_1()
}

// asBool returns the value held by v as a bool. If v is not of KindBool, this
// will return garbage.
function (v: Value).as_bool_1() -> boolean {
    return v.num == 1
}

// AsFloat64 returns the value held by v as a float64.
export function (v: Value).as_float64() -> float {
    if v.kind() != VALUE_KIND_FLOAT64 {
        return 0
    }
    return v.as_float64_1()
}

// asFloat64 returns the value held by v as a float64. If v is not of
// KindFloat64, this will return garbage.
function (v: Value).as_float64_1() -> float {
    return math::float64frombits(v.num)
}

// AsBytes returns the value held by v as a []byte.
export function (v: Value).as_bytes() -> [byte] {
    {
        let (sp, ok) = try_as<Bytesptr>(v.any)
        if ok {
            return unsafe::slice((sp as (&byte)), v.num)
        }
    }
    return nil
}

// asBytes returns the value held by v as a []byte. It will panic if the Value
// is not KindBytes.
function (v: Value).as_bytes_1() -> [byte] {
    return unsafe::slice((assert_as<Bytesptr>(v.any) as (&byte)), v.num)
}

// AsSlice returns the value held by v as a []Value.
export function (v: Value).as_slice() -> [Value] {
    {
        let (sp, ok) = try_as<Sliceptr>(v.any)
        if ok {
            return unsafe::slice((sp as (&Value)), v.num)
        }
    }
    return nil
}

// asSlice returns the value held by v as a []Value. It will panic if the Value
// is not KindSlice.
function (v: Value).as_slice_1() -> [Value] {
    return unsafe::slice((assert_as<Sliceptr>(v.any) as (&Value)), v.num)
}

// AsMap returns the value held by v as a []Attr.
export function (v: Value).as_map() -> [Attr] {
    {
        let (sp, ok) = try_as<Mapptr>(v.any)
        if ok {
            return unsafe::slice((sp as (&Attr)), v.num)
        }
    }
    return nil
}

// asMap returns the value held by v as a []Attr. It will panic if the
// Value is not KindMap.
function (v: Value).as_map_1() -> [Attr] {
    return unsafe::slice((assert_as<Mapptr>(v.any) as (&Attr)), v.num)
}

// Kind returns the Kind of v.
export function (v: Value).kind() -> ValueKind {
    when v.any is {
        ValueKind as x => {
            return x
        }
        Stringptr => {
            return VALUE_KIND_STRING
        }
        Bytesptr => {
            return VALUE_KIND_BYTES
        }
        Sliceptr => {
            return VALUE_KIND_SLICE
        }
        Mapptr => {
            return VALUE_KIND_MAP
        }
        _ => {
            return VALUE_KIND_EMPTY
        }
    }
}

// Empty reports whether v does not hold any value.
export function (v: Value).empty() -> boolean {
    return v.kind() == VALUE_KIND_EMPTY
}

// Equal reports whether v is equal to w.
export function (v: Value).equal(w: Value) -> boolean {
    let k1 = v.kind()
    let k2 = w.kind()
    if k1 != k2 {
        return false
    }
    when k1 is {
        VALUE_KIND_INT64 | VALUE_KIND_BOOL => {
            return v.num == w.num
        }
        VALUE_KIND_STRING => {
            return v.as_string_1() == w.as_string_1()
        }
        VALUE_KIND_FLOAT64 => {
            return v.as_float64_1() == w.as_float64_1()
        }
        VALUE_KIND_SLICE => {
            return slices::equal_func(v.as_slice_1(), w.as_slice_1(), Value.equal)
        }
        VALUE_KIND_MAP => {
            let sv = sort_map(v.as_map_1())
            let sw = sort_map(w.as_map_1())
            return slices::equal_func(sv, sw, Attr.equal)
        }
        VALUE_KIND_BYTES => {
            return bytes_pkg::equal(v.as_bytes_1(), w.as_bytes_1())
        }
        VALUE_KIND_EMPTY => {
            return true
        }
        _ => {
            return false
        }
    }
}

function sort_map(m: [Attr]) -> [Attr] {
    let sm = ([Attr])::with_length(m.length())
    sm.copy_from(m)
    slices::sort_func(sm, function(a: Attr, b: Attr) -> integer {
        return cmp::compare(a.key, b.key)
    })
    return sm
}

// String returns Value's value as a string, formatted like [fmt.Sprint].
//
// The returned string is meant for debugging;
// the string representation is not stable.
export function (v: Value).string() -> string {
    when v.kind() is {
        VALUE_KIND_STRING => {
            return v.as_string_1()
        }
        VALUE_KIND_INT64 => {
            return strconv::format_int((v.num as int64), 10)
        }
        VALUE_KIND_FLOAT64 => {
            return strconv::format_float(v.as_float64_1(), 'g', -1, 64)
        }
        VALUE_KIND_BOOL => {
            return strconv::format_bool(v.as_bool_1())
        }
        VALUE_KIND_BYTES => {
            return (v.as_bytes_1() as string)
        }
        VALUE_KIND_MAP => {
            return fmt::sprint(v.as_map_1())
        }
        VALUE_KIND_SLICE => {
            return fmt::sprint(v.as_slice_1())
        }
        VALUE_KIND_EMPTY => {
            return "<nil>"
        }
        _ => {
            return fmt::sprintf("<unhandled telemetry.ValueKind: %s>", v.kind())
        }
    }
}

// MarshalJSON encodes v into OTLP formatted JSON.
export function (v: &Value).marshal_json() -> ([byte], Error) {
    when v.kind() is {
        VALUE_KIND_STRING => {
            return json::marshal(struct { export value: string `json:"stringValue" xml:"Value,xdefault"` } { value: v.as_string_1() })
        }
        VALUE_KIND_INT64 => {
            return json::marshal(struct { export value: string `json:"intValue" xml:"Value,xdefault"` } { value: strconv::format_int((v.num as int64), 10) })
        }
        VALUE_KIND_FLOAT64 => {
            return json::marshal(struct { export value: float `json:"doubleValue" xml:"Value,xdefault"` } { value: v.as_float64_1() })
        }
        VALUE_KIND_BOOL => {
            return json::marshal(struct { export value: boolean `json:"boolValue" xml:"Value,xdefault"` } { value: v.as_bool_1() })
        }
        VALUE_KIND_BYTES => {
            return json::marshal(struct { export value: [byte] `json:"bytesValue" xml:"Value,xdefault"` } { value: v.as_bytes_1() })
        }
        VALUE_KIND_MAP => {
            return json::marshal(struct { export value: struct { export values: [Attr] `json:"values" xml:"Values,xdefault"` } `json:"kvlistValue" xml:"Value,xdefault"` } { value: struct { export values: [Attr] `json:"values" xml:"Values,xdefault"` } { values: v.as_map_1() } })
        }
        VALUE_KIND_SLICE => {
            return json::marshal(struct { export value: struct { export values: [Value] `json:"values" xml:"Values,xdefault"` } `json:"arrayValue" xml:"Value,xdefault"` } { value: struct { export values: [Value] `json:"values" xml:"Values,xdefault"` } { values: v.as_slice_1() } })
        }
        VALUE_KIND_EMPTY => {
            return (nil, nil)
        }
        _ => {
            return (nil, fmt::errorf("unknown Value kind: %s", v.kind().string()))
        }
    }
}

// UnmarshalJSON decodes the OTLP formatted JSON contained in data into v.
export function (v: &Value).unmarshal_json(data: [byte]) -> Error {
    let decoder = json::new_decoder(bytes_pkg::new_reader(data))
    let (t, mutable err) = decoder.token()
    if err != nil {
        return err
    }
    if t != ('{' as json::Delim) {
        return errors::new("invalid Value type")
    }
    while decoder.more() {
        let (key_iface, mutable err_1) = decoder.token()
        if err_1 != nil {
            if errors::is(err_1, io::eof) {
                return nil
            }
            return err_1
        }
        let (key, ok) = try_as<string>(key_iface)
        if not ok {
            return fmt::errorf("invalid Value key: %#v", key_iface)
        }
        when key is {
            "stringValue" | "string_value" => {
                let mutable val: string = ""
                err_1 = decoder.decode(&val)
                *v = string_value(val)
            }
            "boolValue" | "bool_value" => {
                let mutable val_1: boolean = false
                err_1 = decoder.decode(&val_1)
                *v = bool_value(val_1)
            }
            "intValue" | "int_value" => {
                let mutable val_2: ProtoInt64 = 0
                err_1 = decoder.decode(&val_2)
                *v = int64_value(val_2.int64())
            }
            "doubleValue" | "double_value" => {
                let mutable val_3: float = 0.0
                err_1 = decoder.decode(&val_3)
                *v = float64_value(val_3)
            }
            "bytesValue" | "bytes_value" => {
                let val64: string = ""
                {
                    let mutable err_2 = decoder.decode(&val64)
                    if err_2 != nil {
                        return err_2
                    }
                }
                let mutable val_4: [byte] = nil
                (val_4, err_1) = base64::std_encoding.decode_string(val64)
                *v = bytes_value(val_4)
            }
            "arrayValue" | "array_value" => {
                let mutable val_5: struct { export values: [Value] `json:"Values" xml:"Values,xdefault"` } = struct { export values: [Value] `json:"Values" xml:"Values,xdefault"` } {}
                err_1 = decoder.decode(&val_5)
                *v = slice_value(val_5.values...)
            }
            "kvlistValue" | "kvlist_value" => {
                let mutable val_6: struct { export values: [Attr] `json:"Values" xml:"Values,xdefault"` } = struct { export values: [Attr] `json:"Values" xml:"Values,xdefault"` } {}
                err_1 = decoder.decode(&val_6)
                *v = map_value(val_6.values...)
            }
            _ => {
                continue
            }
        }
        return err_1
    }
    return nil
}
