// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module slog

import context
import encoding
import fmt
import io
import reflect
import strconv
import unicode
import unicode.utf8

// TextHandler is a Handler that writes Records to an io.Writer as a
// sequence of key=value pairs separated by spaces and followed by a newline.
export struct TextHandler {
    private &CommonHandler,
}

// NewTextHandler creates a TextHandler that writes to w,
// using the given options.
// If opts is nil, the default options are used.
export function new_text_handler(w: io::Writer, mutable opts: &HandlerOptions) -> &TextHandler {
    if opts == nil {
        opts = &HandlerOptions {}
    }
    return &TextHandler { CommonHandler: &CommonHandler { json: false, w: w, opts: *opts } }
}

// Enabled reports whether the handler handles records at the given level.
// The handler ignores records whose level is lower.
export function (h: &TextHandler).enabled(_: context::Context, level: Level) -> boolean {
    return h.CommonHandler.enabled_1(level)
}

// WithAttrs returns a new TextHandler whose attributes consists
// of h's attributes followed by attrs.
export function (h: &TextHandler).with_attrs(attrs: [Attr]) -> Handler {
    return &TextHandler { CommonHandler: h.CommonHandler.with_attrs_1(attrs) }
}

export function (h: &TextHandler).with_group(name: string) -> Handler {
    return &TextHandler { CommonHandler: h.CommonHandler.with_group_1(name) }
}

// Handle formats its argument Record as a single line of space-separated
// key=value items.
//
// If the Record's time is zero, the time is omitted.
// Otherwise, the key is "time"
// and the value is output in RFC3339 format with millisecond precision.
//
// If the Record's level is zero, the level is omitted.
// Otherwise, the key is "level"
// and the value of [Level.String] is output.
//
// If the AddSource option is set and source information is available,
// the key is "source" and the value is output as FILE:LINE.
//
// The message's key is "msg".
//
// To modify these or other attributes, or remove them from the output, use
// [HandlerOptions.ReplaceAttr].
//
// If a value implements [encoding.TextMarshaler], the result of MarshalText is
// written. Otherwise, the result of fmt.Sprint is written.
//
// Keys and values are quoted with [strconv.Quote] if they contain Unicode space
// characters, non-printing characters, '"' or '='.
//
// Keys inside groups consist of components (keys or group names) separated by
// dots. No further escaping is performed.
// Thus there is no way to determine from the key "a.b.c" whether there
// are two groups "a" and "b" and a key "c", or a single group "a.b" and a key "c",
// or single group "a" and a key "b.c".
// If it is necessary to reconstruct the group structure of a key
// even in the presence of dots inside components, use
// [HandlerOptions.ReplaceAttr] to encode that information in the key.
//
// Each call to Handle results in a single serialized call to
// io.Writer.Write.
export function (h: &TextHandler).handle(_: context::Context, r: Record) -> Error {
    return h.CommonHandler.handle_1(r)
}

function append_text_value(s: &HandleState, v: Value) -> Error {
    when v.kind() is {
        KIND_STRING => {
            s.append_string(v.str())
        }
        KIND_TIME => {
            s.append_time(v.time_1())
        }
        KIND_ANY => {
            {
                let (tm, ok) = try_as<encoding::TextMarshaler>(v.any_field)
                if ok {
                    let (data, err) = tm.marshal_text()
                    if err != nil {
                        return err
                    }
                    s.append_string((data as string))
                    return nil
                }
            }
            {
                let (bs, ok_1) = byte_slice(v.any_field)
                if ok_1 {
                    s.buf.write_string(strconv::quote((bs as string)))
                    return nil
                }
            }
            s.append_string(fmt::sprintf("%+v", v.any()))
        }
        _ => {
            *s.buf = v.append(*s.buf)
        }
    }
    return nil
}

// byteSlice returns its argument as a []byte if the argument's
// underlying type is []byte, along with a second return value of true.
// Otherwise it returns nil, false.
function byte_slice(a: any) -> ([byte], boolean) {
    {
        let (bs, ok) = try_as<[byte]>(a)
        if ok {
            return (bs, true)
        }
    }
    let t = reflect::type_of(a)
    if (t != nil) and (t.kind() == reflect::SLICE) and (t.elem().kind() == reflect::UINT8) {
        return (reflect::value_of(a).bytes(), true)
    }
    return (nil, false)
}

function needs_quoting(s: string) -> boolean {
    if s.length() == 0 {
        return true
    }
    {
        let mutable i = 0
        while i < s.length() {
            let b = s[i]
            if b < utf8::RUNE_SELF {
                if (b != '\\') and ((b == ' ') or (b == '=') or not safe_set[b]) {
                    return true
                }
                i += 1
                continue
            }
            let (r, size) = utf8::decode_rune_in_string(s[i..])
            if (r == utf8::RUNE_ERROR) or unicode::is_space(r) or not unicode::is_print(r) {
                return true
            }
            i += size
        }
    }
    return false
}
