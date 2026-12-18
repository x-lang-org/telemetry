// Copyright The OpenTelemetry Authors
// SPDX-License-Identifier: Apache-2.0

module attribute

// Key represents the key part in key-value pairs. It's a string. The
// allowed character set in the key depends on the use of the key.
export type Key = string

// Bool returns a [KeyValue] for a bool value.
//
// If creating both a key and value at the same time, use the package-level
// [Bool] function.
export function (k: Key).bool(v: boolean) -> KeyValue {
    return KeyValue { key: k, value: bool_value(v) }
}

// BoolSlice returns a [KeyValue] for a []bool value.
//
// Note that many observability backends are not optimized to query, index, or
// aggregate complex attribute values. Complex values may also carry
// additional performance overhead. Prefer primitive values when
// possible.
//
// If creating both a key and value at the same time, use the package-level
// [BoolSlice] function.
export function (k: Key).bool_slice(v: [boolean]) -> KeyValue {
    return KeyValue { key: k, value: bool_slice_value(v) }
}

// Int returns a [KeyValue] for an int value.
//
// It is provided as a convenience for [Key.Int64].
//
// If creating both a key and value at the same time, use the package-level [Int]
// function.
export function (k: Key).int(v: integer) -> KeyValue {
    return KeyValue { key: k, value: int_value(v) }
}

// IntSlice returns a [KeyValue] for a []int value.
//
// It is provided as a convenience for [Key.Int64Slice].
//
// Note that many observability backends are not optimized to query, index, or
// aggregate complex attribute values. Complex values may also carry
// additional performance overhead. Prefer primitive values when
// possible.
//
// If creating both a key and value at the same time, use the package-level
// [IntSlice] function.
export function (k: Key).int_slice(v: [integer]) -> KeyValue {
    return KeyValue { key: k, value: int_slice_value(v) }
}

// Int64 returns a [KeyValue] for an int64 value.
//
// If creating both a key and value at the same time, use the package-level
// [Int64] function.
export function (k: Key).int64(v: int64) -> KeyValue {
    return KeyValue { key: k, value: int64_value(v) }
}

// Int64Slice returns a [KeyValue] for a []int64 value.
//
// Note that many observability backends are not optimized to query, index, or
// aggregate complex attribute values. Complex values may also carry
// additional performance overhead. Prefer primitive values when
// possible.
//
// If creating both a key and value at the same time, use the package-level
// [Int64Slice] function.
export function (k: Key).int64_slice(v: [int64]) -> KeyValue {
    return KeyValue { key: k, value: int64_slice_value(v) }
}

// Float64 returns a [KeyValue] for a float64 value.
//
// If creating both a key and value at the same time, use the package-level
// [Float64] function.
export function (k: Key).float64(v: float) -> KeyValue {
    return KeyValue { key: k, value: float64_value(v) }
}

// Float64Slice returns a [KeyValue] for a []float64 value.
//
// Note that many observability backends are not optimized to query, index, or
// aggregate complex attribute values. Complex values may also carry
// additional performance overhead. Prefer primitive values when
// possible.
//
// If creating both a key and value at the same time, use the package-level
// [Float64Slice] function.
export function (k: Key).float64_slice(v: [float]) -> KeyValue {
    return KeyValue { key: k, value: float64_slice_value(v) }
}

// String returns a [KeyValue] for a string value.
//
// If creating both a key and value at the same time, use the package-level
// [String] function.
export function (k: Key).string(v: string) -> KeyValue {
    return KeyValue { key: k, value: string_value(v) }
}

// StringSlice returns a [KeyValue] for a []string value.
//
// Note that many observability backends are not optimized to query, index, or
// aggregate complex attribute values. Complex values may also carry
// additional performance overhead. Prefer primitive values when
// possible.
//
// If creating both a key and value at the same time, use the package-level
// [StringSlice] function.
export function (k: Key).string_slice(v: [string]) -> KeyValue {
    return KeyValue { key: k, value: string_slice_value(v) }
}

// ByteSlice returns a [KeyValue] for a []byte value.
//
// Note that many observability backends are not optimized to query, index, or
// aggregate complex attribute values. Complex values may also carry
// additional performance overhead. Prefer primitive values when
// possible.
//
// If creating both a key and value at the same time, use the package-level
// [ByteSlice] function.
export function (k: Key).byte_slice(v: [byte]) -> KeyValue {
    return KeyValue { key: k, value: byte_slice_value(v) }
}

// Slice returns a [KeyValue] for a []Value value.
//
// Note that many observability backends are not optimized to query, index, or
// aggregate complex attribute values. Complex values may also carry
// additional performance overhead. Prefer primitive values when
// possible.
//
// If creating both a key and value at the same time, use the package-level
// [Slice] function.
export function (k: Key).slice(v: [Value]...) -> KeyValue {
    return KeyValue { key: k, value: slice_value(v...) }
}

// Map returns a [KeyValue] for a []KeyValue value.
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
//
// If creating both a key and value at the same time, use the package-level [Map]
// function.
export function (k: Key).map(v: [KeyValue]...) -> KeyValue {
    return KeyValue { key: k, value: map_value(v...) }
}

// Defined reports whether the key is not empty.
export function (k: Key).defined() -> boolean {
    return k.length() != 0
}
