// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module text

import bytes
import fmt
import math
import strconv
import strings
import "google.golang.org/protobuf/internal/flags"

// Kind represents a token kind expressible in the textproto format.
export type Kind = uint8

// Kind values.
export const INVALID: Kind = 0
export const EOF: Kind = 1
export const NAME: Kind = 2
export const SCALAR: Kind = 3
export const MESSAGE_OPEN: Kind = 4
export const MESSAGE_CLOSE: Kind = 5
export const LIST_OPEN: Kind = 6
export const LIST_CLOSE: Kind = 7
// comma and semi-colon are only for parsing in between values and should not be exposed.
const COMMA: Kind = 8
const SEMICOLON: Kind = 9
// bof indicates beginning of file, which is the default token
// kind at the beginning of parsing.
const BOF = INVALID

export function (t: Kind).string() -> string {
    when t is {
        INVALID => {
            return "<invalid>"
        }
        EOF => {
            return "eof"
        }
        SCALAR => {
            return "scalar"
        }
        NAME => {
            return "name"
        }
        MESSAGE_OPEN => {
            return "{"
        }
        MESSAGE_CLOSE => {
            return "}"
        }
        LIST_OPEN => {
            return "["
        }
        LIST_CLOSE => {
            return "]"
        }
        COMMA => {
            return ","
        }
        SEMICOLON => {
            return ";"
        }
        _ => {
            return fmt::sprintf("<invalid:%v>", (t as uint8))
        }
    }
}

// NameKind represents different types of field names.
export type NameKind = uint8

// NameKind values.
export const IDENT_NAME: NameKind = 0 + 1
export const TYPE_NAME: NameKind = 1 + 1
export const FIELD_NUMBER: NameKind = 2 + 1

export function (t: NameKind).string() -> string {
    when t is {
        IDENT_NAME => {
            return "IdentName"
        }
        TYPE_NAME => {
            return "TypeName"
        }
        FIELD_NUMBER => {
            return "FieldNumber"
        }
        _ => {
            return fmt::sprintf("<invalid:%v>", (t as uint8))
        }
    }
}

// Bit mask in Token.attrs to indicate if a Name token is followed by the
// separator char ':'. The field name separator char is optional for message
// field or repeated message field, but required for all other types. Decoder
// simply indicates whether a Name token is followed by separator or not.  It is
// up to the prototext package to validate.
const HAS_SEPARATOR = 1 << 7

// Scalar value types.
const NUMBER_VALUE = 0 + 1
const STRING_VALUE = 1 + 1
const LITERAL_VALUE = 2 + 1

// Bit mask in Token.numAttrs to indicate that the number is a negative.
const IS_NEGATIVE = 1 << 7

// Token provides a parsed token kind and value. Values are provided by the
// different accessor methods.
export struct Token {
    kind_field: Kind,
    attrs: uint8,
    num_attrs: uint8,
    pos_field: integer,
    raw: [byte],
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

// NameKind returns IdentName, TypeName or FieldNumber.
// It panics if type is not Name.
export function (t: Token).name_kind() -> NameKind {
    if t.kind_field == NAME {
        return ((t.attrs & ~(HAS_SEPARATOR as uint8)) as NameKind)
    }
    panic(fmt::sprintf("Token is not a Name type: %s", t.kind_field))
}

// HasSeparator returns true if the field name is followed by the separator char
// ':', else false. It panics if type is not Name.
export function (t: Token).has_separator() -> boolean {
    if t.kind_field == NAME {
        return (t.attrs & HAS_SEPARATOR) != 0
    }
    panic(fmt::sprintf("Token is not a Name type: %s", t.kind_field))
}

// IdentName returns the value for IdentName type.
export function (t: Token).ident_name() -> string {
    if (t.kind_field == NAME) and ((t.attrs & (IDENT_NAME as uint8)) != 0) {
        return (t.raw as string)
    }
    panic(fmt::sprintf("Token is not an IdentName: %s:%s", t.kind_field, ((t.attrs & ~(HAS_SEPARATOR as uint8)) as NameKind)))
}

// TypeName returns the value for TypeName type.
export function (t: Token).type_name() -> string {
    if (t.kind_field == NAME) and ((t.attrs & (TYPE_NAME as uint8)) != 0) {
        return t.str
    }
    panic(fmt::sprintf("Token is not a TypeName: %s:%s", t.kind_field, ((t.attrs & ~(HAS_SEPARATOR as uint8)) as NameKind)))
}

// FieldNumber returns the value for FieldNumber type. It returns a
// non-negative int32 value. Caller will still need to validate for the correct
// field number range.
export function (t: Token).field_number() -> int32 {
    if (t.kind_field != NAME) or ((t.attrs & (FIELD_NUMBER as uint8)) == 0) {
        panic(fmt::sprintf("Token is not a FieldNumber: %s:%s", t.kind_field, ((t.attrs & ~(HAS_SEPARATOR as uint8)) as NameKind)))
    }
    let (num, _) = strconv::parse_int((t.raw as string), 10, 32)
    return (num as int32)
}

// String returns the string value for a Scalar type.
export function (t: Token).string() -> (string, boolean) {
    if (t.kind_field != SCALAR) or (t.attrs != STRING_VALUE) {
        return ("", false)
    }
    return (t.str, true)
}

// Enum returns the literal value for a Scalar type for use as enum literals.
export function (t: Token).enum() -> (string, boolean) {
    if (t.kind_field != SCALAR) or (t.attrs != LITERAL_VALUE) or ((t.raw.length() > 0) and (t.raw[0] == '-')) {
        return ("", false)
    }
    return ((t.raw as string), true)
}

// Bool returns the bool value for a Scalar type.
export function (t: Token).bool() -> (boolean, boolean) {
    if t.kind_field != SCALAR {
        return (false, false)
    }
    when t.attrs is {
        LITERAL_VALUE => {
            {
                let (b, ok) = bool_lits[(t.raw as string)]
                if ok {
                    return (b, true)
                }
            }
        }
        NUMBER_VALUE => {
            let (n, err) = strconv::parse_uint(t.str, 0, 64)
            if err == nil {
                when n is {
                    0 => {
                        return (false, true)
                    }
                    1 => {
                        return (true, true)
                    }
                }
            }
        }
    }
    return (false, false)
}

// These exact boolean literals are the ones supported in C++.
let bool_lits = ({string: boolean}) { "t": true, "true": true, "True": true, "f": false, "false": false, "False": false }

// Uint64 returns the uint64 value for a Scalar type.
export function (t: Token).uint64() -> (uint64, boolean) {
    if (t.kind_field != SCALAR) or (t.attrs != NUMBER_VALUE) or ((t.num_attrs & IS_NEGATIVE) > 0) or ((t.num_attrs & NUM_FLOAT) > 0) {
        return (0, false)
    }
    let (n, err) = strconv::parse_uint(t.str, 0, 64)
    if err != nil {
        return (0, false)
    }
    return (n, true)
}

// Uint32 returns the uint32 value for a Scalar type.
export function (t: Token).uint32() -> (uint32, boolean) {
    if (t.kind_field != SCALAR) or (t.attrs != NUMBER_VALUE) or ((t.num_attrs & IS_NEGATIVE) > 0) or ((t.num_attrs & NUM_FLOAT) > 0) {
        return (0, false)
    }
    let (n, err) = strconv::parse_uint(t.str, 0, 32)
    if err != nil {
        return (0, false)
    }
    return ((n as uint32), true)
}

// Int64 returns the int64 value for a Scalar type.
export function (t: Token).int64() -> (int64, boolean) {
    if (t.kind_field != SCALAR) or (t.attrs != NUMBER_VALUE) or ((t.num_attrs & NUM_FLOAT) > 0) {
        return (0, false)
    }
    {
        let (n, err) = strconv::parse_int(t.str, 0, 64)
        if err == nil {
            return (n, true)
        }
    }
    if flags::PROTO_LEGACY and (t.num_attrs == NUM_HEX) {
        {
            let (n_1, err_1) = strconv::parse_uint(t.str, 0, 64)
            if err_1 == nil {
                return ((n_1 as int64), true)
            }
        }
    }
    return (0, false)
}

// Int32 returns the int32 value for a Scalar type.
export function (t: Token).int32() -> (int32, boolean) {
    if (t.kind_field != SCALAR) or (t.attrs != NUMBER_VALUE) or ((t.num_attrs & NUM_FLOAT) > 0) {
        return (0, false)
    }
    {
        let (n, err) = strconv::parse_int(t.str, 0, 32)
        if err == nil {
            return ((n as int32), true)
        }
    }
    if flags::PROTO_LEGACY and (t.num_attrs == NUM_HEX) {
        {
            let (n_1, err_1) = strconv::parse_uint(t.str, 0, 32)
            if err_1 == nil {
                return ((n_1 as int32), true)
            }
        }
    }
    return (0, false)
}

// Float64 returns the float64 value for a Scalar type.
export function (t: Token).float64() -> (float, boolean) {
    if t.kind_field != SCALAR {
        return (0, false)
    }
    when t.attrs is {
        LITERAL_VALUE => {
            {
                let (f, ok) = float_lits[strings::to_lower((t.raw as string))]
                if ok {
                    return (f, true)
                }
            }
        }
        NUMBER_VALUE => {
            let (n, err) = strconv::parse_float(t.str, 64)
            if err == nil {
                return (n, true)
            }
            let nerr = assert_as<&strconv::NumError>(err)
            if nerr.err == strconv::err_range {
                return (n, true)
            }
        }
    }
    return (0, false)
}

// Float32 returns the float32 value for a Scalar type.
export function (t: Token).float32() -> (float32, boolean) {
    if t.kind_field != SCALAR {
        return (0, false)
    }
    when t.attrs is {
        LITERAL_VALUE => {
            {
                let (f, ok) = float_lits[strings::to_lower((t.raw as string))]
                if ok {
                    return ((f as float32), true)
                }
            }
        }
        NUMBER_VALUE => {
            let (n, err) = strconv::parse_float(t.str, 64)
            if err == nil {
                return ((n as float32), true)
            }
            let nerr = assert_as<&strconv::NumError>(err)
            if nerr.err == strconv::err_range {
                return ((n as float32), true)
            }
        }
    }
    return (0, false)
}

// These are the supported float literals which C++ permits case-insensitive
// variants of these.
let float_lits = ({string: float}) { "nan": math::nan(), "inf": math::inf(1), "infinity": math::inf(1), "-inf": math::inf(-1), "-infinity": math::inf(-1) }

// TokenEquals returns true if given Tokens are equal, else false.
export function token_equals(x: Token, y: Token) -> boolean {
    return (x.kind_field == y.kind_field) and (x.attrs == y.attrs) and (x.num_attrs == y.num_attrs) and (x.pos_field == y.pos_field) and bytes::equal(x.raw, y.raw) and (x.str == y.str)
}
