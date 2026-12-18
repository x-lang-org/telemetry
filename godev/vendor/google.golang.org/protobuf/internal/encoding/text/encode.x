// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module text

import math
import math.bits
import strconv
import strings
import unicode.utf8
import "google.golang.org/protobuf/internal/detrand"
import "google.golang.org/protobuf/internal/errors"

// encType represents an encoding type.
type EncType = uint8

const _: EncType = (1 << 0) / 2
const NAME_1: EncType = (1 << 1) / 2
const SCALAR_1: EncType = (1 << 2) / 2
const MESSAGE_OPEN_1: EncType = (1 << 3) / 2
const MESSAGE_CLOSE_1: EncType = (1 << 4) / 2

// Encoder provides methods to write out textproto constructs and values. The user is
// responsible for producing valid sequences of constructs and values.
export struct Encoder {
    private EncoderState,
    indent: string,
    delims: [byte; 2],
    output_ascii: boolean,
}

struct EncoderState {
    last_type: EncType,
    indents: [byte],
    out: [byte],
}

// NewEncoder returns an Encoder.
//
// If indent is a non-empty string, it causes every entry in a List or Message
// to be preceded by the indent and trailed by a newline.
//
// If delims is not the zero value, it controls the delimiter characters used
// for messages (e.g., "{}" vs "<>").
//
// If outputASCII is true, strings will be serialized in such a way that
// multi-byte UTF-8 sequences are escaped. This property ensures that the
// overall output is ASCII (as opposed to UTF-8).
export function new_encoder(buf: [byte], indent: string, delims: [byte; 2], output_ascii: boolean) -> (&Encoder, Error) {
    let mutable e = &Encoder { EncoderState: EncoderState { out: buf } }
    if indent.length() > 0 {
        if strings::trim(indent, " \t") != "" {
            return (nil, errors::new("indent may only be composed of space and tab characters"))
        }
        e.indent = indent
    }
    when delims is {
        ([byte; 2]) { 0, 0 } => {
            e.delims = ([byte; 2]) { '{', '}' }
        }
        ([byte; 2]) { '{', '}' } | ([byte; 2]) { '<', '>' } => {
            e.delims = delims
        }
        _ => {
            return (nil, errors::new("delimiters may only be \"{}\" or \"<>\""))
        }
    }
    e.output_ascii = output_ascii
    return (e, nil)
}

// Bytes returns the content of the written bytes.
export function (e: &Encoder).bytes() -> [byte] {
    return e.out
}

// StartMessage writes out the '{' or '<' symbol.
export function (mutable e: &Encoder).start_message() {
    e.prepare_next(MESSAGE_OPEN_1)
    e.out = e.out.appending(e.delims[0])
}

// EndMessage writes out the '}' or '>' symbol.
export function (mutable e: &Encoder).end_message() {
    e.prepare_next(MESSAGE_CLOSE_1)
    e.out = e.out.appending(e.delims[1])
}

// WriteName writes out the field name and the separator ':'.
export function (mutable e: &Encoder).write_name(s: string) {
    e.prepare_next(NAME_1)
    e.out = e.out.extend(s)
    e.out = e.out.appending(':')
}

// WriteBool writes out the given boolean value.
export function (e: &Encoder).write_bool(b: boolean) {
    if b {
        e.write_literal("true")
    } else {
        e.write_literal("false")
    }
}

// WriteString writes out the given string value.
export function (mutable e: &Encoder).write_string(s: string) {
    e.prepare_next(SCALAR_1)
    e.out = append_string_1(e.out, s, e.output_ascii)
}

function append_string_1(mutable out: [byte], mutable in: string, output_ascii: boolean) -> [byte] {
    out = out.appending('"')
    let i = index_need_escape_in_string(in)
    (in, out) = (in[i..], out.extend(in[..<i]))
    while in.length() > 0 {
        {
            let (mutable r, n) = utf8::decode_rune_in_string(in)
            when {
                ((r == utf8::RUNE_ERROR) and (n == 1)) => {
                    r = (in[0] as character)
                    {
                        out = out.appending('\\')
                        when r is {
                            '"' | '\\' => {
                                out = out.appending((r as byte))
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
                                out = out.appending('x')
                                out = out.extend("00"[1 + ((bits::len32((r as uint32)) - 1) / 4)..])
                                out = strconv::append_uint(out, (r as uint64), 16)
                            }
                        }
                        in = in[n..]
                    }
                }
                ((r < ' ') or (r == '"') or (r == '\\') or (r == 0x7f)) => {
                    out = out.appending('\\')
                    when r is {
                        '"' | '\\' => {
                            out = out.appending((r as byte))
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
                            out = out.appending('x')
                            out = out.extend("00"[1 + ((bits::len32((r as uint32)) - 1) / 4)..])
                            out = strconv::append_uint(out, (r as uint64), 16)
                        }
                    }
                    in = in[n..]
                }
                ((r >= utf8::RUNE_SELF) and (output_ascii or (r <= 0x009f))) => {
                    out = out.appending('\\')
                    if r <= math::MAX_UINT16 {
                        out = out.appending('u')
                        out = out.extend("0000"[1 + ((bits::len32((r as uint32)) - 1) / 4)..])
                        out = strconv::append_uint(out, (r as uint64), 16)
                    } else {
                        out = out.appending('U')
                        out = out.extend("00000000"[1 + ((bits::len32((r as uint32)) - 1) / 4)..])
                        out = strconv::append_uint(out, (r as uint64), 16)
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
    return out
}

// indexNeedEscapeInString returns the index of the character that needs
// escaping. If no characters need escaping, this returns the input length.
function index_need_escape_in_string(s: string) -> integer {
    {
        let mutable i = 0
        while i < s.length() {
            {
                let c = s[i]
                if (c < ' ') or (c == '"') or (c == '\'') or (c == '\\') or (c >= 0x7f) {
                    return i
                }
            }
            i += 1
        }
    }
    return s.length()
}

// WriteFloat writes out the given float value for given bitSize.
export function (mutable e: &Encoder).write_float(n: float, bit_size: integer) {
    e.prepare_next(SCALAR_1)
    e.out = append_float(e.out, n, bit_size)
}

function append_float(out: [byte], n: float, bit_size: integer) -> [byte] {
    when {
        math::is_nan(n) => {
            return out.extend("nan")
        }
        math::is_inf(n, +1) => {
            return out.extend("inf")
        }
        math::is_inf(n, -1) => {
            return out.extend("-inf")
        }
        _ => {
            return strconv::append_float(out, n, 'g', -1, bit_size)
        }
    }
}

// WriteInt writes out the given signed integer value.
export function (mutable e: &Encoder).write_int(n: int64) {
    e.prepare_next(SCALAR_1)
    e.out = strconv::append_int(e.out, n, 10)
}

// WriteUint writes out the given unsigned integer value.
export function (mutable e: &Encoder).write_uint(n: uint64) {
    e.prepare_next(SCALAR_1)
    e.out = strconv::append_uint(e.out, n, 10)
}

// WriteLiteral writes out the given string as a literal value without quotes.
// This is used for writing enum literal strings.
export function (mutable e: &Encoder).write_literal(s: string) {
    e.prepare_next(SCALAR_1)
    e.out = e.out.extend(s)
}

// prepareNext adds possible space and indentation for the next value based
// on last encType and indent option. It also updates e.lastType to next.
function (mutable e: &Encoder).prepare_next(next: EncType) {
    defer function() {
        e.last_type = next
    }()
    if e.indent.length() == 0 {
        if ((e.last_type & (SCALAR_1 | MESSAGE_CLOSE_1)) != 0) and (next == NAME_1) {
            e.out = e.out.appending(' ')
            if detrand::bool_val() {
                e.out = e.out.appending(' ')
            }
        }
        return
    }
    when {
        (e.last_type == NAME_1) => {
            e.out = e.out.appending(' ')
            if detrand::bool_val() {
                e.out = e.out.appending(' ')
            }
        }
        ((e.last_type == MESSAGE_OPEN_1) and (next != MESSAGE_CLOSE_1)) => {
            e.indents = e.indents.extend(e.indent)
            e.out = e.out.appending('\n')
            e.out = e.out.extend(e.indents)
        }
        ((e.last_type & (SCALAR_1 | MESSAGE_CLOSE_1)) != 0) => {
            if next == MESSAGE_CLOSE_1 {
                e.indents = e.indents[..<e.indents.length() - e.indent.length()]
            }
            e.out = e.out.appending('\n')
            e.out = e.out.extend(e.indents)
        }
    }
}

// Snapshot returns the current snapshot for use in Reset.
export function (e: &Encoder).snapshot() -> EncoderState {
    return e.EncoderState
}

// Reset resets the Encoder to the given encoderState from a Snapshot.
export function (mutable e: &Encoder).reset(es: EncoderState) {
    e.EncoderState = es
}

// AppendString appends the escaped form of the input string to b.
export function append_string(b: [byte], s: string) -> [byte] {
    return append_string_1(b, s, false)
}
