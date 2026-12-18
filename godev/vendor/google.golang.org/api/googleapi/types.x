// Copyright 2013 Google LLC. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module googleapi

import encoding.json
import errors
import strconv

// Int64s is a slice of int64s that marshal as quoted strings in JSON.
export type Int64s = [int64]

export function (q: &Int64s).unmarshal_json(raw: [byte]) -> Error {
    *q = (*q)[..<0]
    let ss: [string] = nil
    {
        let err = json::unmarshal(raw, &ss)
        if err != nil {
            return err
        }
    }
    for s in ss {
        let (v, err_1) = strconv::parse_int(s, 10, 64)
        if err_1 != nil {
            return err_1
        }
        *q = (*q).appending((v as int64))
    }
    return nil
}

// Int32s is a slice of int32s that marshal as quoted strings in JSON.
export type Int32s = [int32]

export function (q: &Int32s).unmarshal_json(raw: [byte]) -> Error {
    *q = (*q)[..<0]
    let ss: [string] = nil
    {
        let err = json::unmarshal(raw, &ss)
        if err != nil {
            return err
        }
    }
    for s in ss {
        let (v, err_1) = strconv::parse_int(s, 10, 32)
        if err_1 != nil {
            return err_1
        }
        *q = (*q).appending((v as int32))
    }
    return nil
}

// Uint64s is a slice of uint64s that marshal as quoted strings in JSON.
export type Uint64s = [uint64]

export function (q: &Uint64s).unmarshal_json(raw: [byte]) -> Error {
    *q = (*q)[..<0]
    let ss: [string] = nil
    {
        let err = json::unmarshal(raw, &ss)
        if err != nil {
            return err
        }
    }
    for s in ss {
        let (v, err_1) = strconv::parse_uint(s, 10, 64)
        if err_1 != nil {
            return err_1
        }
        *q = (*q).appending((v as uint64))
    }
    return nil
}

// Uint32s is a slice of uint32s that marshal as quoted strings in JSON.
export type Uint32s = [uint32]

export function (q: &Uint32s).unmarshal_json(raw: [byte]) -> Error {
    *q = (*q)[..<0]
    let ss: [string] = nil
    {
        let err = json::unmarshal(raw, &ss)
        if err != nil {
            return err
        }
    }
    for s in ss {
        let (v, err_1) = strconv::parse_uint(s, 10, 32)
        if err_1 != nil {
            return err_1
        }
        *q = (*q).appending((v as uint32))
    }
    return nil
}

// Float64s is a slice of float64s that marshal as quoted strings in JSON.
export type Float64s = [float]

export function (q: &Float64s).unmarshal_json(raw: [byte]) -> Error {
    *q = (*q)[..<0]
    let ss: [string] = nil
    {
        let err = json::unmarshal(raw, &ss)
        if err != nil {
            return err
        }
    }
    for s in ss {
        let (v, err_1) = strconv::parse_float(s, 64)
        if err_1 != nil {
            return err_1
        }
        *q = (*q).appending((v as float))
    }
    return nil
}

function quoted_list(n: integer, fn: (dst: [byte], i: integer) -> [byte]) -> ([byte], Error) {
    let mutable dst = ([byte])::with_capacity(2 + (n * 10))
    dst = dst.appending('[')
    {
        let mutable i = 0
        while i < n {
            if i > 0 {
                dst = dst.appending(',')
            }
            dst = dst.appending('"')
            dst = fn(dst, i)
            dst = dst.appending('"')
            i += 1
        }
    }
    dst = dst.appending(']')
    return (dst, nil)
}

export function (q: Int64s).marshal_json() -> ([byte], Error) {
    return quoted_list(q.length(), function(dst: [byte], i: integer) -> [byte] {
        return strconv::append_int(dst, q[i], 10)
    })
}

export function (q: Int32s).marshal_json() -> ([byte], Error) {
    return quoted_list(q.length(), function(dst: [byte], i: integer) -> [byte] {
        return strconv::append_int(dst, (q[i] as int64), 10)
    })
}

export function (q: Uint64s).marshal_json() -> ([byte], Error) {
    return quoted_list(q.length(), function(dst: [byte], i: integer) -> [byte] {
        return strconv::append_uint(dst, q[i], 10)
    })
}

export function (q: Uint32s).marshal_json() -> ([byte], Error) {
    return quoted_list(q.length(), function(dst: [byte], i: integer) -> [byte] {
        return strconv::append_uint(dst, (q[i] as uint64), 10)
    })
}

export function (q: Float64s).marshal_json() -> ([byte], Error) {
    return quoted_list(q.length(), function(dst: [byte], i: integer) -> [byte] {
        return strconv::append_float(dst, q[i], 'g', -1, 64)
    })
}

// RawMessage is a raw encoded JSON value.
// It is identical to json.RawMessage, except it does not suffer from
// https://golang.org/issue/14493.
export type RawMessage = [byte]

// MarshalJSON returns m.
export function (m: RawMessage).marshal_json() -> ([byte], Error) {
    return (m, nil)
}

// UnmarshalJSON sets *m to a copy of data.
export function (m: &RawMessage).unmarshal_json(data: [byte]) -> Error {
    if m == nil {
        return errors::new("googleapi.RawMessage: UnmarshalJSON on nil pointer")
    }
    *m = (*m)[..<0].extend(data)
    return nil
}

// Bool is a helper routine that allocates a new bool value
// to store v and returns a pointer to it.
export function bool_val(v: boolean) -> &boolean {
    return &v
}

// Int32 is a helper routine that allocates a new int32 value
// to store v and returns a pointer to it.
export function int32_val(v: int32) -> &int32 {
    return &v
}

// Int64 is a helper routine that allocates a new int64 value
// to store v and returns a pointer to it.
export function int64_val(v: int64) -> &int64 {
    return &v
}

// Float64 is a helper routine that allocates a new float64 value
// to store v and returns a pointer to it.
export function float64_val(v: float) -> &float {
    return &v
}

// Uint32 is a helper routine that allocates a new uint32 value
// to store v and returns a pointer to it.
export function uint32_val(v: uint32) -> &uint32 {
    return &v
}

// Uint64 is a helper routine that allocates a new uint64 value
// to store v and returns a pointer to it.
export function uint64_val(v: uint64) -> &uint64 {
    return &v
}

// String is a helper routine that allocates a new string value
// to store v and returns a pointer to it.
export function string_val(v: string) -> &string {
    return &v
}
