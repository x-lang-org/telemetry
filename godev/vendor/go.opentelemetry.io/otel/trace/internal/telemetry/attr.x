// Copyright The OpenTelemetry Authors
// SPDX-License-Identifier: Apache-2.0

module telemetry

// Attr is a key-value pair.
export struct Attr {
    export key: string `json:"key,omitempty" xml:"Key,xdefault"`,
    export value: Value `json:"value,omitempty" xml:"Value,xdefault"`,
}

// String returns an Attr for a string value.
export function string_val(key: string, value: string) -> Attr {
    return Attr { key: key, value: string_value(value) }
}

// Int64 returns an Attr for an int64 value.
export function int64_val(key: string, value: int64) -> Attr {
    return Attr { key: key, value: int64_value(value) }
}

// Int returns an Attr for an int value.
export function int_val(key: string, value: integer) -> Attr {
    return int64_val(key, (value as int64))
}

// Float64 returns an Attr for a float64 value.
export function float64_val(key: string, value: float) -> Attr {
    return Attr { key: key, value: float64_value(value) }
}

// Bool returns an Attr for a bool value.
export function bool_val(key: string, value: boolean) -> Attr {
    return Attr { key: key, value: bool_value(value) }
}

// Bytes returns an Attr for a []byte value.
// The passed slice must not be changed after it is passed.
export function bytes(key: string, value: [byte]) -> Attr {
    return Attr { key: key, value: bytes_value(value) }
}

// Slice returns an Attr for a []Value value.
// The passed slice must not be changed after it is passed.
export function slice(key: string, value: [Value]...) -> Attr {
    return Attr { key: key, value: slice_value(value...) }
}

// Map returns an Attr for a map value.
// The passed slice must not be changed after it is passed.
export function map(key: string, value: [Attr]...) -> Attr {
    return Attr { key: key, value: map_value(value...) }
}

// Equal reports whether a is equal to b.
export function (a: Attr).equal(b: Attr) -> boolean {
    return (a.key == b.key) and a.value.equal(b.value)
}
