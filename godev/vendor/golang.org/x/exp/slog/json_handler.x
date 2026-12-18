// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module slog

import bytes
import context
import encoding.json
import errors
import fmt
import io
import strconv
import time as time_pkg
import unicode.utf8
import "golang.org/x/exp/slog/internal/buffer"

// JSONHandler is a Handler that writes Records to an io.Writer as
// line-delimited JSON objects.
export struct JSONHandler {
    private &CommonHandler,
}

// NewJSONHandler creates a JSONHandler that writes to w,
// using the given options.
// If opts is nil, the default options are used.
export function new_json_handler(w: io::Writer, mutable opts: &HandlerOptions) -> &JSONHandler {
    if opts == nil {
        opts = &HandlerOptions {}
    }
    return &JSONHandler { CommonHandler: &CommonHandler { json: true, w: w, opts: *opts } }
}

// Enabled reports whether the handler handles records at the given level.
// The handler ignores records whose level is lower.
export function (h: &JSONHandler).enabled(_: context::Context, level: Level) -> boolean {
    return h.CommonHandler.enabled_1(level)
}

// WithAttrs returns a new JSONHandler whose attributes consists
// of h's attributes followed by attrs.
export function (h: &JSONHandler).with_attrs(attrs: [Attr]) -> Handler {
    return &JSONHandler { CommonHandler: h.CommonHandler.with_attrs_1(attrs) }
}

export function (h: &JSONHandler).with_group(name: string) -> Handler {
    return &JSONHandler { CommonHandler: h.CommonHandler.with_group_1(name) }
}

// Handle formats its argument Record as a JSON object on a single line.
//
// If the Record's time is zero, the time is omitted.
// Otherwise, the key is "time"
// and the value is output as with json.Marshal.
//
// If the Record's level is zero, the level is omitted.
// Otherwise, the key is "level"
// and the value of [Level.String] is output.
//
// If the AddSource option is set and source information is available,
// the key is "source"
// and the value is output as "FILE:LINE".
//
// The message's key is "msg".
//
// To modify these or other attributes, or remove them from the output, use
// [HandlerOptions.ReplaceAttr].
//
// Values are formatted as with an [encoding/json.Encoder] with SetEscapeHTML(false),
// with two exceptions.
//
// First, an Attr whose Value is of type error is formatted as a string, by
// calling its Error method. Only errors in Attrs receive this special treatment,
// not errors embedded in structs, slices, maps or other data structures that
// are processed by the encoding/json package.
//
// Second, an encoding failure does not cause Handle to return an error.
// Instead, the error message is formatted as a string.
//
// Each call to Handle results in a single serialized call to io.Writer.Write.
export function (h: &JSONHandler).handle(_: context::Context, r: Record) -> Error {
    return h.CommonHandler.handle_1(r)
}

// Adapted from time.Time.MarshalJSON to avoid allocation.
function append_json_time(s: &HandleState, t: time_pkg::Time) {
    {
        let y = t.year()
        if (y < 0) or (y >= 10000) {
            s.append_error(errors::new("time.Time year outside of range [0,9999]"))
        }
    }
    s.buf.write_byte('"')
    *s.buf = t.append_format(*s.buf, time_pkg::RFC3339_NANO)
    s.buf.write_byte('"')
}

function append_json_value(s: &HandleState, v: Value) -> Error {
    when v.kind() is {
        KIND_STRING => {
            s.append_string(v.str())
        }
        KIND_INT64 => {
            *s.buf = strconv::append_int(*s.buf, v.int64(), 10)
        }
        KIND_UINT64 => {
            *s.buf = strconv::append_uint(*s.buf, v.uint64(), 10)
        }
        KIND_FLOAT64 => {
            {
                let err = append_json_marshal(s.buf, v.float64())
                if err != nil {
                    return err
                }
            }
        }
        KIND_BOOL => {
            *s.buf = strconv::append_bool(*s.buf, v.bool())
        }
        KIND_DURATION => {
            *s.buf = strconv::append_int(*s.buf, (v.duration() as int64), 10)
        }
        KIND_TIME => {
            s.append_time(v.time())
        }
        KIND_ANY => {
            let a = v.any()
            let (_, jm) = try_as<json::Marshaler>(a)
            {
                let (err_1, ok) = try_as<Error>(a)
                if ok and not jm {
                    s.append_string(err_1.error())
                } else {
                    return append_json_marshal(s.buf, a)
                }
            }
        }
        _ => {
            panic(fmt::sprintf("bad kind: %s", v.kind()))
        }
    }
    return nil
}

function append_json_marshal(buf: &buffer::Buffer, v: any) -> Error {
    let bb: bytes::Buffer = bytes::Buffer {}
    let enc = json::new_encoder(&bb)
    enc.set_escape_html(false)
    {
        let err = enc.encode(v)
        if err != nil {
            return err
        }
    }
    let bs = bb.bytes()
    buf.write(bs[..<bs.length() - 1])
    return nil
}

// appendEscapedJSONString escapes s for JSON and appends it to buf.
// It does not surround the string in quotation marks.
//
// Modified from encoding/json/encode.go:encodeState.string,
// with escapeHTML set to false.
function append_escaped_json_string(mutable buf: [byte], s: string) -> [byte] {
    let char = function(b: byte) {
        buf = buf.appending(b)
    }
    let str = function(s_1: string) {
        buf = buf.extend(s_1)
    }
    let mutable start = 0
    {
        let mutable i = 0
        while i < s.length() {
            {
                let b_1 = s[i]
                if b_1 < utf8::RUNE_SELF {
                    if safe_set[b_1] {
                        i += 1
                        continue
                    }
                    if start < i {
                        str(s[start..<i])
                    }
                    char('\\')
                    when b_1 is {
                        '\\' | '"' => {
                            char(b_1)
                        }
                        '\n' => {
                            char('n')
                        }
                        '\r' => {
                            char('r')
                        }
                        '\t' => {
                            char('t')
                        }
                        _ => {
                            str("u00")
                            char(hex[b_1 >> 4])
                            char(hex[b_1 & 0xF])
                        }
                    }
                    i += 1
                    start = i
                    continue
                }
            }
            let (c, size) = utf8::decode_rune_in_string(s[i..])
            if (c == utf8::RUNE_ERROR) and (size == 1) {
                if start < i {
                    str(s[start..<i])
                }
                str("\\ufffd")
                i += size
                start = i
                continue
            }
            if (c == '\u2028') or (c == '\u2029') {
                if start < i {
                    str(s[start..<i])
                }
                str("\\u202")
                char(hex[c & 0xF])
                i += size
                start = i
                continue
            }
            i += size
        }
    }
    if start < s.length() {
        str(s[start..])
    }
    return buf
}

let hex = "0123456789abcdef"

// Copied from encoding/json/tables.go.
//
// safeSet holds the value true if the ASCII character with the given array
// position can be represented inside a JSON string without any further
// escaping.
//
// All values are true except for the ASCII control characters (0-31), the
// double quote ("), and the backslash character ("\").
let safe_set = ([boolean; utf8::RUNE_SELF]) { ' ': true, '!': true, '"': false, '#': true, '$': true, '%': true, '&': true, '\'': true, '(': true, ')': true, '*': true, '+': true, ',': true, '-': true, '.': true, '/': true, '0': true, '1': true, '2': true, '3': true, '4': true, '5': true, '6': true, '7': true, '8': true, '9': true, ':': true, ';': true, '<': true, '=': true, '>': true, '?': true, '@': true, 'A': true, 'B': true, 'C': true, 'D': true, 'E': true, 'F': true, 'G': true, 'H': true, 'I': true, 'J': true, 'K': true, 'L': true, 'M': true, 'N': true, 'O': true, 'P': true, 'Q': true, 'R': true, 'S': true, 'T': true, 'U': true, 'V': true, 'W': true, 'X': true, 'Y': true, 'Z': true, '[': true, '\\': false, ']': true, '^': true, '_': true, '`': true, 'a': true, 'b': true, 'c': true, 'd': true, 'e': true, 'f': true, 'g': true, 'h': true, 'i': true, 'j': true, 'k': true, 'l': true, 'm': true, 'n': true, 'o': true, 'p': true, 'q': true, 'r': true, 's': true, 't': true, 'u': true, 'v': true, 'w': true, 'x': true, 'y': true, 'z': true, '{': true, '|': true, '}': true, '~': true, '\u007f': true }
