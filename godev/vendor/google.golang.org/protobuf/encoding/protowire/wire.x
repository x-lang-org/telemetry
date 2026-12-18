// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Package protowire parses and formats the raw wire encoding.
// See https://protobuf.dev/programming-guides/encoding.
//
// For marshaling and unmarshaling entire protobuf messages,
// use the [google.golang.org/protobuf/proto] package instead.

module protowire

import io
import math
import math.bits
import "google.golang.org/protobuf/internal/errors"

// Number represents the field number.
export type Number = int32

export const MIN_VALID_NUMBER: Number = 1
export const FIRST_RESERVED_NUMBER: Number = 19000
export const LAST_RESERVED_NUMBER: Number = 19999
export const MAX_VALID_NUMBER: Number = (1 << 29) - 1
export const DEFAULT_RECURSION_LIMIT = 10000

// IsValid reports whether the field number is semantically valid.
export function (n: Number).is_valid() -> boolean {
    return (MIN_VALID_NUMBER <= n) and (n <= MAX_VALID_NUMBER)
}

// Type represents the wire type.
export type Type = int8

export const VARINT_TYPE: Type = 0
export const FIXED32_TYPE: Type = 5
export const FIXED64_TYPE: Type = 1
export const BYTES_TYPE: Type = 2
export const START_GROUP_TYPE: Type = 3
export const END_GROUP_TYPE: Type = 4

const _ = -0
const ERR_CODE_TRUNCATED = -1
const ERR_CODE_FIELD_NUMBER = -2
const ERR_CODE_OVERFLOW = -3
const ERR_CODE_RESERVED = -4
const ERR_CODE_END_GROUP = -5
const ERR_CODE_RECURSION_DEPTH = -6

let err_field_number = errors::new("invalid field number")
let err_overflow = errors::new("variable length integer overflow")
let err_reserved = errors::new("cannot parse reserved wire type")
let err_end_group = errors::new("mismatching end group marker")
let err_parse = errors::new("parse error")

// ParseError converts an error code into an error value.
// This returns nil if n is a non-negative number.
export function parse_error(n: integer) -> Error {
    if n >= 0 {
        return nil
    }
    when n is {
        ERR_CODE_TRUNCATED => {
            return io::err_unexpected_eof
        }
        ERR_CODE_FIELD_NUMBER => {
            return err_field_number
        }
        ERR_CODE_OVERFLOW => {
            return err_overflow
        }
        ERR_CODE_RESERVED => {
            return err_reserved
        }
        ERR_CODE_END_GROUP => {
            return err_end_group
        }
        _ => {
            return err_parse
        }
    }
}

// ConsumeField parses an entire field record (both tag and value) and returns
// the field number, the wire type, and the total length.
// This returns a negative length upon an error (see [ParseError]).
//
// The total length includes the tag header and the end group marker (if the
// field is a group).
export function consume_field(b: [byte]) -> (Number, Type, integer) {
    let (num, typ, n) = consume_tag(b)
    if n < 0 {
        return (0, 0, n)
    }
    let m = consume_field_value(num, typ, b[n..])
    if m < 0 {
        return (0, 0, m)
    }
    return (num, typ, n + m)
}

// ConsumeFieldValue parses a field value and returns its length.
// This assumes that the field [Number] and wire [Type] have already been parsed.
// This returns a negative length upon an error (see [ParseError]).
//
// When parsing a group, the length includes the end group marker and
// the end group is verified to match the starting field number.
export function consume_field_value(num: Number, typ: Type, b: [byte]) -> integer {
    return consume_field_value_d(num, typ, b, DEFAULT_RECURSION_LIMIT)
}

function consume_field_value_d(num: Number, typ: Type, mutable b: [byte], depth: integer) -> integer {
    let mutable n: integer = 0
    _ = n
    when typ is {
        VARINT_TYPE => {
            (_, n) = consume_varint(b)
            return n
        }
        FIXED32_TYPE => {
            (_, n) = consume_fixed32(b)
            return n
        }
        FIXED64_TYPE => {
            (_, n) = consume_fixed64(b)
            return n
        }
        BYTES_TYPE => {
            (_, n) = consume_bytes(b)
            return n
        }
        START_GROUP_TYPE => {
            if depth < 0 {
                return ERR_CODE_RECURSION_DEPTH
            }
            let n0 = b.length()
            loop {
                let (num2, typ2, mutable n_1) = consume_tag(b)
                if n_1 < 0 {
                    return n_1
                }
                b = b[n_1..]
                if typ2 == END_GROUP_TYPE {
                    if num != num2 {
                        return ERR_CODE_END_GROUP
                    }
                    return n0 - b.length()
                }
                n_1 = consume_field_value_d(num2, typ2, b, depth - 1)
                if n_1 < 0 {
                    return n_1
                }
                b = b[n_1..]
            }
        }
        END_GROUP_TYPE => {
            return ERR_CODE_END_GROUP
        }
        _ => {
            return ERR_CODE_RESERVED
        }
    }
}

// AppendTag encodes num and typ as a varint-encoded tag and appends it to b.
export function append_tag(b: [byte], num: Number, typ: Type) -> [byte] {
    return append_varint(b, encode_tag(num, typ))
}

// ConsumeTag parses b as a varint-encoded tag, reporting its length.
// This returns a negative length upon an error (see [ParseError]).
export function consume_tag(b: [byte]) -> (Number, Type, integer) {
    let (v, n) = consume_varint(b)
    if n < 0 {
        return (0, 0, n)
    }
    let (num, typ) = decode_tag(v)
    if num < MIN_VALID_NUMBER {
        return (0, 0, ERR_CODE_FIELD_NUMBER)
    }
    return (num, typ, n)
}

export function size_tag(num: Number) -> integer {
    return size_varint(encode_tag(num, 0))
}

// AppendVarint appends v to b as a varint-encoded uint64.
export function append_varint(mutable b: [byte], v: uint64) -> [byte] {
    when {
        (v < (1 << 7)) => {
            b = b.appending((v as byte))
        }
        (v < (1 << 14)) => {
            b = b.appending_all([((((v >> 0) & 0x7f) | 0x80) as byte), ((v >> 7) as byte)])
        }
        (v < (1 << 21)) => {
            b = b.appending_all([((((v >> 0) & 0x7f) | 0x80) as byte), ((((v >> 7) & 0x7f) | 0x80) as byte), ((v >> 14) as byte)])
        }
        (v < (1 << 28)) => {
            b = b.appending_all([((((v >> 0) & 0x7f) | 0x80) as byte), ((((v >> 7) & 0x7f) | 0x80) as byte), ((((v >> 14) & 0x7f) | 0x80) as byte), ((v >> 21) as byte)])
        }
        (v < (1 << 35)) => {
            b = b.appending_all([((((v >> 0) & 0x7f) | 0x80) as byte), ((((v >> 7) & 0x7f) | 0x80) as byte), ((((v >> 14) & 0x7f) | 0x80) as byte), ((((v >> 21) & 0x7f) | 0x80) as byte), ((v >> 28) as byte)])
        }
        (v < (1 << 42)) => {
            b = b.appending_all([((((v >> 0) & 0x7f) | 0x80) as byte), ((((v >> 7) & 0x7f) | 0x80) as byte), ((((v >> 14) & 0x7f) | 0x80) as byte), ((((v >> 21) & 0x7f) | 0x80) as byte), ((((v >> 28) & 0x7f) | 0x80) as byte), ((v >> 35) as byte)])
        }
        (v < (1 << 49)) => {
            b = b.appending_all([((((v >> 0) & 0x7f) | 0x80) as byte), ((((v >> 7) & 0x7f) | 0x80) as byte), ((((v >> 14) & 0x7f) | 0x80) as byte), ((((v >> 21) & 0x7f) | 0x80) as byte), ((((v >> 28) & 0x7f) | 0x80) as byte), ((((v >> 35) & 0x7f) | 0x80) as byte), ((v >> 42) as byte)])
        }
        (v < (1 << 56)) => {
            b = b.appending_all([((((v >> 0) & 0x7f) | 0x80) as byte), ((((v >> 7) & 0x7f) | 0x80) as byte), ((((v >> 14) & 0x7f) | 0x80) as byte), ((((v >> 21) & 0x7f) | 0x80) as byte), ((((v >> 28) & 0x7f) | 0x80) as byte), ((((v >> 35) & 0x7f) | 0x80) as byte), ((((v >> 42) & 0x7f) | 0x80) as byte), ((v >> 49) as byte)])
        }
        (v < (1 << 63)) => {
            b = b.appending_all([((((v >> 0) & 0x7f) | 0x80) as byte), ((((v >> 7) & 0x7f) | 0x80) as byte), ((((v >> 14) & 0x7f) | 0x80) as byte), ((((v >> 21) & 0x7f) | 0x80) as byte), ((((v >> 28) & 0x7f) | 0x80) as byte), ((((v >> 35) & 0x7f) | 0x80) as byte), ((((v >> 42) & 0x7f) | 0x80) as byte), ((((v >> 49) & 0x7f) | 0x80) as byte), ((v >> 56) as byte)])
        }
        _ => {
            b = b.appending_all([((((v >> 0) & 0x7f) | 0x80) as byte), ((((v >> 7) & 0x7f) | 0x80) as byte), ((((v >> 14) & 0x7f) | 0x80) as byte), ((((v >> 21) & 0x7f) | 0x80) as byte), ((((v >> 28) & 0x7f) | 0x80) as byte), ((((v >> 35) & 0x7f) | 0x80) as byte), ((((v >> 42) & 0x7f) | 0x80) as byte), ((((v >> 49) & 0x7f) | 0x80) as byte), ((((v >> 56) & 0x7f) | 0x80) as byte), 1])
        }
    }
    return b
}

// ConsumeVarint parses b as a varint-encoded uint64, reporting its length.
// This returns a negative length upon an error (see [ParseError]).
export function consume_varint(b: [byte]) -> (uint64, integer) {
    let mutable v: uint64 = 0
    _ = v
    let mutable y: uint64 = 0
    if b.length() <= 0 {
        return (0, ERR_CODE_TRUNCATED)
    }
    v = (b[0] as uint64)
    if v < 0x80 {
        return (v, 1)
    }
    v -= 0x80
    if b.length() <= 1 {
        return (0, ERR_CODE_TRUNCATED)
    }
    y = (b[1] as uint64)
    v += y << 7
    if y < 0x80 {
        return (v, 2)
    }
    v -= 0x80 << 7
    if b.length() <= 2 {
        return (0, ERR_CODE_TRUNCATED)
    }
    y = (b[2] as uint64)
    v += y << 14
    if y < 0x80 {
        return (v, 3)
    }
    v -= 0x80 << 14
    if b.length() <= 3 {
        return (0, ERR_CODE_TRUNCATED)
    }
    y = (b[3] as uint64)
    v += y << 21
    if y < 0x80 {
        return (v, 4)
    }
    v -= 0x80 << 21
    if b.length() <= 4 {
        return (0, ERR_CODE_TRUNCATED)
    }
    y = (b[4] as uint64)
    v += y << 28
    if y < 0x80 {
        return (v, 5)
    }
    v -= 0x80 << 28
    if b.length() <= 5 {
        return (0, ERR_CODE_TRUNCATED)
    }
    y = (b[5] as uint64)
    v += y << 35
    if y < 0x80 {
        return (v, 6)
    }
    v -= 0x80 << 35
    if b.length() <= 6 {
        return (0, ERR_CODE_TRUNCATED)
    }
    y = (b[6] as uint64)
    v += y << 42
    if y < 0x80 {
        return (v, 7)
    }
    v -= 0x80 << 42
    if b.length() <= 7 {
        return (0, ERR_CODE_TRUNCATED)
    }
    y = (b[7] as uint64)
    v += y << 49
    if y < 0x80 {
        return (v, 8)
    }
    v -= 0x80 << 49
    if b.length() <= 8 {
        return (0, ERR_CODE_TRUNCATED)
    }
    y = (b[8] as uint64)
    v += y << 56
    if y < 0x80 {
        return (v, 9)
    }
    v -= 0x80 << 56
    if b.length() <= 9 {
        return (0, ERR_CODE_TRUNCATED)
    }
    y = (b[9] as uint64)
    v += y << 63
    if y < 2 {
        return (v, 10)
    }
    return (0, ERR_CODE_OVERFLOW)
}

// SizeVarint returns the encoded size of a varint.
// The size is guaranteed to be within 1 and 10, inclusive.
export function size_varint(mutable v: uint64) -> integer {
    v |= 1
    let log2value = (bits::leading_zeros64(v) as uint32) ^ 63
    return ((((log2value * 9) + (64 + 9)) / 64) as integer)
}

// AppendFixed32 appends v to b as a little-endian uint32.
export function append_fixed32(b: [byte], v: uint32) -> [byte] {
    return b.appending_all([((v >> 0) as byte), ((v >> 8) as byte), ((v >> 16) as byte), ((v >> 24) as byte)])
}

// ConsumeFixed32 parses b as a little-endian uint32, reporting its length.
// This returns a negative length upon an error (see [ParseError]).
export function consume_fixed32(b: [byte]) -> (uint32, integer) {
    let mutable v: uint32 = 0
    _ = v
    if b.length() < 4 {
        return (0, ERR_CODE_TRUNCATED)
    }
    v = ((b[0] as uint32) << 0) | ((b[1] as uint32) << 8) | ((b[2] as uint32) << 16) | ((b[3] as uint32) << 24)
    return (v, 4)
}

// SizeFixed32 returns the encoded size of a fixed32; which is always 4.
export function size_fixed32() -> integer {
    return 4
}

// AppendFixed64 appends v to b as a little-endian uint64.
export function append_fixed64(b: [byte], v: uint64) -> [byte] {
    return b.appending_all([((v >> 0) as byte), ((v >> 8) as byte), ((v >> 16) as byte), ((v >> 24) as byte), ((v >> 32) as byte), ((v >> 40) as byte), ((v >> 48) as byte), ((v >> 56) as byte)])
}

// ConsumeFixed64 parses b as a little-endian uint64, reporting its length.
// This returns a negative length upon an error (see [ParseError]).
export function consume_fixed64(b: [byte]) -> (uint64, integer) {
    let mutable v: uint64 = 0
    _ = v
    if b.length() < 8 {
        return (0, ERR_CODE_TRUNCATED)
    }
    v = ((b[0] as uint64) << 0) | ((b[1] as uint64) << 8) | ((b[2] as uint64) << 16) | ((b[3] as uint64) << 24) | ((b[4] as uint64) << 32) | ((b[5] as uint64) << 40) | ((b[6] as uint64) << 48) | ((b[7] as uint64) << 56)
    return (v, 8)
}

// SizeFixed64 returns the encoded size of a fixed64; which is always 8.
export function size_fixed64() -> integer {
    return 8
}

// AppendBytes appends v to b as a length-prefixed bytes value.
export function append_bytes(b: [byte], v: [byte]) -> [byte] {
    return append_varint(b, (v.length() as uint64)).extend(v)
}

// ConsumeBytes parses b as a length-prefixed bytes value, reporting its length.
// This returns a negative length upon an error (see [ParseError]).
export function consume_bytes(b: [byte]) -> ([byte], integer) {
    let mutable n: integer = 0
    _ = n
    let (m, _tmp) = consume_varint(b)
    n = _tmp
    if n < 0 {
        return (nil, n)
    }
    if m > (b[n..].length() as uint64) {
        return (nil, ERR_CODE_TRUNCATED)
    }
    return (b[n..][..<m], n + (m as integer))
}

// SizeBytes returns the encoded size of a length-prefixed bytes value,
// given only the length.
export function size_bytes(n: integer) -> integer {
    return size_varint((n as uint64)) + n
}

// AppendString appends v to b as a length-prefixed bytes value.
export function append_string(b: [byte], v: string) -> [byte] {
    return append_varint(b, (v.length() as uint64)).extend(v)
}

// ConsumeString parses b as a length-prefixed bytes value, reporting its length.
// This returns a negative length upon an error (see [ParseError]).
export function consume_string(b: [byte]) -> (string, integer) {
    let mutable n: integer = 0
    _ = n
    let (bb, _tmp) = consume_bytes(b)
    n = _tmp
    return ((bb as string), n)
}

// AppendGroup appends v to b as group value, with a trailing end group marker.
// The value v must not contain the end marker.
export function append_group(b: [byte], num: Number, v: [byte]) -> [byte] {
    return append_varint(b.extend(v), encode_tag(num, END_GROUP_TYPE))
}

// ConsumeGroup parses b as a group value until the trailing end group marker,
// and verifies that the end marker matches the provided num. The value v
// does not contain the end marker, while the length does contain the end marker.
// This returns a negative length upon an error (see [ParseError]).
export function consume_group(num: Number, mutable b: [byte]) -> ([byte], integer) {
    let mutable n: integer = 0
    _ = n
    n = consume_field_value(num, START_GROUP_TYPE, b)
    if n < 0 {
        return (nil, n)
    }
    b = b[..<n]
    while (b.length() > 0) and ((b[b.length() - 1] & 0x7f) == 0) {
        b = b[..<b.length() - 1]
    }
    b = b[..<b.length() - size_tag(num)]
    return (b, n)
}

// SizeGroup returns the encoded size of a group, given only the length.
export function size_group(num: Number, n: integer) -> integer {
    return n + size_tag(num)
}

// DecodeTag decodes the field [Number] and wire [Type] from its unified form.
// The [Number] is -1 if the decoded field number overflows int32.
// Other than overflow, this does not check for field number validity.
export function decode_tag(x: uint64) -> (Number, Type) {
    if (x >> 3) > (math::MAX_INT32 as uint64) {
        return (-1, 0)
    }
    return (((x >> 3) as Number), ((x & 7) as Type))
}

// EncodeTag encodes the field [Number] and wire [Type] into its unified form.
export function encode_tag(num: Number, typ: Type) -> uint64 {
    return ((num as uint64) << 3) | ((typ & 7) as uint64)
}

// DecodeZigZag decodes a zig-zag-encoded uint64 as an int64.
//
//	Input:  {…,  5,  3,  1,  0,  2,  4,  6, …}
//	Output: {…, -3, -2, -1,  0, +1, +2, +3, …}
export function decode_zig_zag(x: uint64) -> int64 {
    return ((x >> 1) as int64) ^ (((x as int64) << 63) >> 63)
}

// EncodeZigZag encodes an int64 as a zig-zag-encoded uint64.
//
//	Input:  {…, -3, -2, -1,  0, +1, +2, +3, …}
//	Output: {…,  5,  3,  1,  0,  2,  4,  6, …}
export function encode_zig_zag(x: int64) -> uint64 {
    return ((x << 1) as uint64) ^ ((x >> 63) as uint64)
}

// DecodeBool decodes a uint64 as a bool.
//
//	Input:  {    0,    1,    2, …}
//	Output: {false, true, true, …}
export function decode_bool(x: uint64) -> boolean {
    return x != 0
}

// EncodeBool encodes a bool as a uint64.
//
//	Input:  {false, true}
//	Output: {    0,    1}
export function encode_bool(x: boolean) -> uint64 {
    if x {
        return 1
    }
    return 0
}
