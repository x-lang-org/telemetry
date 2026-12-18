// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module json

import math
import math.bits
import strconv
import strings
import unicode.utf8
import "google.golang.org/protobuf/internal/detrand"
import "google.golang.org/protobuf/internal/errors"

// kind represents an encoding type.
type Kind_1 = uint8

const _: Kind_1 = (1 << 0) / 2
const NAME_1: Kind_1 = (1 << 1) / 2
const SCALAR: Kind_1 = (1 << 2) / 2
const OBJECT_OPEN_1: Kind_1 = (1 << 3) / 2
const OBJECT_CLOSE_1: Kind_1 = (1 << 4) / 2
const ARRAY_OPEN_1: Kind_1 = (1 << 5) / 2
const ARRAY_CLOSE_1: Kind_1 = (1 << 6) / 2

// Encoder provides methods to write out JSON constructs and values. The user is
// responsible for producing valid sequences of JSON constructs and values.
export struct Encoder {
    indent: string,
    last_kind: Kind_1,
    indents: [byte],
    out: [byte],
}

// NewEncoder returns an Encoder.
//
// If indent is a non-empty string, it causes every entry for an Array or Object
// to be preceded by the indent and trailed by a newline.
export function new_encoder(buf: [byte], indent: string) -> (&Encoder, Error) {
    let mutable e = &Encoder { out: buf }
    if indent.length() > 0 {
        if strings::trim(indent, " \t") != "" {
            return (nil, errors::new("indent may only be composed of space or tab characters"))
        }
        e.indent = indent
    }
    return (e, nil)
}

// Bytes returns the content of the written bytes.
export function (e: &Encoder).bytes() -> [byte] {
    return e.out
}

// WriteNull writes out the null value.
export function (mutable e: &Encoder).write_null() {
    e.prepare_next(SCALAR)
    e.out = e.out.extend("null")
}

// WriteBool writes out the given boolean value.
export function (mutable e: &Encoder).write_bool(b: boolean) {
    e.prepare_next(SCALAR)
    if b {
        e.out = e.out.extend("true")
    } else {
        e.out = e.out.extend("false")
    }
}

// WriteString writes out the given string in JSON string value. Returns error
// if input string contains invalid UTF-8.
export function (mutable e: &Encoder).write_string(s: string) -> Error {
    e.prepare_next(SCALAR)
    let mutable err: Error = nil
    {
        (e.out, err) = append_string(e.out, s)
        if err != nil {
            return err
        }
    }
    return nil
}

// Sentinel error used for indicating invalid UTF-8.
let err_invalid_utf8 = errors::new("invalid UTF-8")

function append_string(mutable out: [byte], mutable in: string) -> ([byte], Error) {
    out = out.appending('"')
    let i = index_need_escape_in_string(in)
    (in, out) = (in[i..], out.extend(in[..<i]))
    while in.length() > 0 {
        {
            let (r, n) = utf8::decode_rune_in_string(in)
            when {
                ((r == utf8::RUNE_ERROR) and (n == 1)) => {
                    return (out, err_invalid_utf8)
                }
                ((r < ' ') or (r == '"') or (r == '\\')) => {
                    out = out.appending('\\')
                    when r is {
                        '"' | '\\' => {
                            out = out.appending((r as byte))
                        }
                        '\b' => {
                            out = out.appending('b')
                        }
                        '\f' => {
                            out = out.appending('f')
                        }
                        '\n' => {
                            out = out.appending('n')
                        }
                        '\r' => {
                            out = out.appending('r')
                        }
                        '\t' => {
                            out = out.appending('t')
                        }
                        _ => {
                            out = out.appending('u')
                            out = out.extend("0000"[1 + ((bits::len32((r as uint32)) - 1) / 4)..])
                            out = strconv::append_uint(out, (r as uint64), 16)
                        }
                    }
                    in = in[n..]
                }
                _ => {
                    let i_1 = index_need_escape_in_string(in[n..])
                    (in, out) = (in[n + i_1..], out.extend(in[..<n + i_1]))
                }
            }
        }
    }
    out = out.appending('"')
    return (out, nil)
}

// indexNeedEscapeInString returns the index of the character that needs
// escaping. If no characters need escaping, this returns the input length.
function index_need_escape_in_string(s: string) -> integer {
    for (i, r) in s {
        if (r < ' ') or (r == '\\') or (r == '"') or (r == utf8::RUNE_ERROR) {
            return i
        }
    }
    return s.length()
}

// WriteFloat writes out the given float and bitSize in JSON number value.
export function (mutable e: &Encoder).write_float(n: float, bit_size: integer) {
    e.prepare_next(SCALAR)
    e.out = append_float(e.out, n, bit_size)
}

// appendFloat formats given float in bitSize, and appends to the given []byte.
function append_float(mutable out: [byte], n: float, bit_size: integer) -> [byte] {
    when {
        math::is_nan(n) => {
            return out.extend("\"NaN\"")
        }
        math::is_inf(n, +1) => {
            return out.extend("\"Infinity\"")
        }
        math::is_inf(n, -1) => {
            return out.extend("\"-Infinity\"")
        }
    }
    let mutable fmt = ('f' as byte)
    {
        let abs = math::abs(n)
        if abs != 0 {
            if ((bit_size == 64) and ((abs < 1e-6) or (abs >= 1e21))) or ((bit_size == 32) and (((abs as float32) < 1e-6) or ((abs as float32) >= 1e21))) {
                fmt = 'e'
            }
        }
    }
    out = strconv::append_float(out, n, fmt, -1, bit_size)
    if fmt == 'e' {
        let n_1 = out.length()
        if (n_1 >= 4) and (out[n_1 - 4] == 'e') and (out[n_1 - 3] == '-') and (out[n_1 - 2] == '0') {
            out[n_1 - 2] = out[n_1 - 1]
            out = out[..<n_1 - 1]
        }
    }
    return out
}

// WriteInt writes out the given signed integer in JSON number value.
export function (mutable e: &Encoder).write_int(n: int64) {
    e.prepare_next(SCALAR)
    e.out = strconv::append_int(e.out, n, 10)
}

// WriteUint writes out the given unsigned integer in JSON number value.
export function (mutable e: &Encoder).write_uint(n: uint64) {
    e.prepare_next(SCALAR)
    e.out = strconv::append_uint(e.out, n, 10)
}

// StartObject writes out the '{' symbol.
export function (mutable e: &Encoder).start_object() {
    e.prepare_next(OBJECT_OPEN_1)
    e.out = e.out.appending('{')
}

// EndObject writes out the '}' symbol.
export function (mutable e: &Encoder).end_object() {
    e.prepare_next(OBJECT_CLOSE_1)
    e.out = e.out.appending('}')
}

// WriteName writes out the given string in JSON string value and the name
// separator ':'. Returns error if input string contains invalid UTF-8, which
// should not be likely as protobuf field names should be valid.
export function (mutable e: &Encoder).write_name(s: string) -> Error {
    e.prepare_next(NAME_1)
    let mutable err: Error = nil
    (e.out, err) = append_string(e.out, s)
    e.out = e.out.appending(':')
    return err
}

// StartArray writes out the '[' symbol.
export function (mutable e: &Encoder).start_array() {
    e.prepare_next(ARRAY_OPEN_1)
    e.out = e.out.appending('[')
}

// EndArray writes out the ']' symbol.
export function (mutable e: &Encoder).end_array() {
    e.prepare_next(ARRAY_CLOSE_1)
    e.out = e.out.appending(']')
}

// prepareNext adds possible comma and indentation for the next value based
// on last type and indent option. It also updates lastKind to next.
function (mutable e: &Encoder).prepare_next(next: Kind_1) {
    defer function() {
        e.last_kind = next
    }()
    if e.indent.length() == 0 {
        if ((e.last_kind & (SCALAR | OBJECT_CLOSE_1 | ARRAY_CLOSE_1)) != 0) and ((next & (NAME_1 | SCALAR | OBJECT_OPEN_1 | ARRAY_OPEN_1)) != 0) {
            e.out = e.out.appending(',')
            if detrand::bool_val() {
                e.out = e.out.appending(' ')
            }
        }
        return
    }
    when {
        ((e.last_kind & (OBJECT_OPEN_1 | ARRAY_OPEN_1)) != 0) => {
            if (next & (OBJECT_CLOSE_1 | ARRAY_CLOSE_1)) == 0 {
                e.indents = e.indents.extend(e.indent)
                e.out = e.out.appending('\n')
                e.out = e.out.extend(e.indents)
            }
        }
        ((e.last_kind & (SCALAR | OBJECT_CLOSE_1 | ARRAY_CLOSE_1)) != 0) => {
            when {
                ((next & (NAME_1 | SCALAR | OBJECT_OPEN_1 | ARRAY_OPEN_1)) != 0) => {
                    e.out = e.out.appending_all([',', '\n'])
                }
                ((next & (OBJECT_CLOSE_1 | ARRAY_CLOSE_1)) != 0) => {
                    e.indents = e.indents[..<e.indents.length() - e.indent.length()]
                    e.out = e.out.appending('\n')
                }
            }
            e.out = e.out.extend(e.indents)
        }
        ((e.last_kind & NAME_1) != 0) => {
            e.out = e.out.appending(' ')
            if detrand::bool_val() {
                e.out = e.out.appending(' ')
            }
        }
    }
}
