// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module json

import bytes
import fmt
import strconv

// Kind represents a token kind expressible in the JSON format.
export type Kind = uint16

export const INVALID: Kind = (1 << 0) / 2
export const EOF: Kind = (1 << 1) / 2
export const NULL: Kind = (1 << 2) / 2
export const BOOL: Kind = (1 << 3) / 2
export const NUMBER: Kind = (1 << 4) / 2
export const STRING: Kind = (1 << 5) / 2
export const NAME: Kind = (1 << 6) / 2
export const OBJECT_OPEN: Kind = (1 << 7) / 2
export const OBJECT_CLOSE: Kind = (1 << 8) / 2
export const ARRAY_OPEN: Kind = (1 << 9) / 2
export const ARRAY_CLOSE: Kind = (1 << 10) / 2
// comma is only for parsing in between tokens and
// does not need to be exported.
const COMMA: Kind = (1 << 11) / 2

export function (k: Kind).string() -> string {
    when k is {
        EOF => {
            return "eof"
        }
        NULL => {
            return "null"
        }
        BOOL => {
            return "bool"
        }
        NUMBER => {
            return "number"
        }
        STRING => {
            return "string"
        }
        OBJECT_OPEN => {
            return "{"
        }
        OBJECT_CLOSE => {
            return "}"
        }
        NAME => {
            return "name"
        }
        ARRAY_OPEN => {
            return "["
        }
        ARRAY_CLOSE => {
            return "]"
        }
        COMMA => {
            return ","
        }
    }
    return "<invalid>"
}

// Token provides a parsed token kind and value.
//
// Values are provided by the difference accessor methods. The accessor methods
// Name, Bool, and ParsedString will panic if called on the wrong kind. There
// are different accessor methods for the Number kind for converting to the
// appropriate Go numeric type and those methods have the ok return value.
export struct Token {
    kind_field: Kind,
    pos_field: integer,
    raw: [byte],
    boo: boolean,
    str: string,
}

// Kind returns the token kind.
export function (t: Token).kind() -> Kind {
    return t.kind_field
}

// RawString returns the read value in string.
export function (t: Token).raw_string() -> string {
    return (t.raw as string)
}

// Pos returns the token position from the input.
export function (t: Token).pos() -> integer {
    return t.pos_field
}

// Name returns the object name if token is Name, else it panics.
export function (t: Token).name() -> string {
    if t.kind_field == NAME {
        return t.str
    }
    panic(fmt::sprintf("Token is not a Name: %v", t.raw_string()))
}

// Bool returns the bool value if token kind is Bool, else it panics.
export function (t: Token).bool() -> boolean {
    if t.kind_field == BOOL {
        return t.boo
    }
    panic(fmt::sprintf("Token is not a Bool: %v", t.raw_string()))
}

// ParsedString returns the string value for a JSON string token or the read
// value in string if token is not a string.
export function (t: Token).parsed_string() -> string {
    if t.kind_field == STRING {
        return t.str
    }
    panic(fmt::sprintf("Token is not a String: %v", t.raw_string()))
}

// Float returns the floating-point number if token kind is Number.
//
// The floating-point precision is specified by the bitSize parameter: 32 for
// float32 or 64 for float64. If bitSize=32, the result still has type float64,
// but it will be convertible to float32 without changing its value. It will
// return false if the number exceeds the floating point limits for given
// bitSize.
export function (t: Token).float(bit_size: integer) -> (float, boolean) {
    if t.kind_field != NUMBER {
        return (0, false)
    }
    let (f, err) = strconv::parse_float(t.raw_string(), bit_size)
    if err != nil {
        return (0, false)
    }
    return (f, true)
}

// Int returns the signed integer number if token is Number.
//
// The given bitSize specifies the integer type that the result must fit into.
// It returns false if the number is not an integer value or if the result
// exceeds the limits for given bitSize.
export function (t: Token).int(bit_size: integer) -> (int64, boolean) {
    let (s, ok) = t.get_int_str()
    if not ok {
        return (0, false)
    }
    let (n, err) = strconv::parse_int(s, 10, bit_size)
    if err != nil {
        return (0, false)
    }
    return (n, true)
}

// Uint returns the signed integer number if token is Number.
//
// The given bitSize specifies the unsigned integer type that the result must
// fit into. It returns false if the number is not an unsigned integer value
// or if the result exceeds the limits for given bitSize.
export function (t: Token).uint(bit_size: integer) -> (uint64, boolean) {
    let (s, ok) = t.get_int_str()
    if not ok {
        return (0, false)
    }
    let (n, err) = strconv::parse_uint(s, 10, bit_size)
    if err != nil {
        return (0, false)
    }
    return (n, true)
}

function (t: Token).get_int_str() -> (string, boolean) {
    if t.kind_field != NUMBER {
        return ("", false)
    }
    let (parts, ok) = parse_number_parts(t.raw)
    if not ok {
        return ("", false)
    }
    return normalize_to_int_string(parts)
}

// TokenEquals returns true if given Tokens are equal, else false.
export function token_equals(x: Token, y: Token) -> boolean {
    return (x.kind_field == y.kind_field) and (x.pos_field == y.pos_field) and bytes::equal(x.raw, y.raw) and (x.boo == y.boo) and (x.str == y.str)
}
