// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module proto

// Bool stores v in a new bool value and returns a pointer to it.
export function bool_val(v: boolean) -> &boolean {
    return &v
}

// Int stores v in a new int32 value and returns a pointer to it.
//
// Deprecated: Use Int32 instead.
export function int_val(v: integer) -> &int32 {
    return int32_val((v as int32))
}

// Int32 stores v in a new int32 value and returns a pointer to it.
export function int32_val(v: int32) -> &int32 {
    return &v
}

// Int64 stores v in a new int64 value and returns a pointer to it.
export function int64_val(v: int64) -> &int64 {
    return &v
}

// Uint32 stores v in a new uint32 value and returns a pointer to it.
export function uint32_val(v: uint32) -> &uint32 {
    return &v
}

// Uint64 stores v in a new uint64 value and returns a pointer to it.
export function uint64_val(v: uint64) -> &uint64 {
    return &v
}

// Float32 stores v in a new float32 value and returns a pointer to it.
export function float32_val(v: float32) -> &float32 {
    return &v
}

// Float64 stores v in a new float64 value and returns a pointer to it.
export function float64_val(v: float) -> &float {
    return &v
}

// String stores v in a new string value and returns a pointer to it.
export function string_val(v: string) -> &string {
    return &v
}
