// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Package strs provides string manipulation functionality specific to protobuf.

module strs

import x.token
import strings
import unicode
import unicode.utf8
import "google.golang.org/protobuf/internal/flags"
import "google.golang.org/protobuf/reflect/protoreflect"

// EnforceUTF8 reports whether to enforce strict UTF-8 validation.
export function enforce_utf8(fd: protoreflect::FieldDescriptor) -> boolean {
    if flags::PROTO_LEGACY or (fd.syntax() == protoreflect::EDITIONS) {
        {
            let (fd_1, ok) = try_as<interface { function enforce_utf8() -> boolean }>(fd)
            if ok {
                return fd_1.enforce_utf8()
            }
        }
    }
    return fd.syntax() == protoreflect::PROTO3
}

// GoCamelCase camel-cases a protobuf name for use as a Go identifier.
//
// If there is an interior underscore followed by a lower case letter,
// drop the underscore and convert the letter to upper case.
export function go_camel_case(s: string) -> string {
    let mutable b: [byte] = nil
    {
        let mutable i = 0
        while i < s.length() {
            let mutable c = s[i]
            when {
                ((c == '.') and ((i + 1) < s.length()) and is_ascii_lower(s[i + 1])) => {
                }
                (c == '.') => {
                    b = b.appending('_')
                }
                ((c == '_') and ((i == 0) or (s[i - 1] == '.'))) => {
                    b = b.appending('X')
                }
                ((c == '_') and ((i + 1) < s.length()) and is_ascii_lower(s[i + 1])) => {
                }
                is_ascii_digit(c) => {
                    b = b.appending(c)
                }
                _ => {
                    if is_ascii_lower(c) {
                        c -= 'a' - 'A'
                    }
                    b = b.appending(c)
                    while ((i + 1) < s.length()) and is_ascii_lower(s[i + 1]) {
                        b = b.appending(s[i + 1])
                        i += 1
                    }
                }
            }
            i += 1
        }
    }
    return (b as string)
}

// GoSanitized converts a string to a valid Go identifier.
export function go_sanitized(mutable s: string) -> string {
    s = strings::map(function(r: character) -> character {
        if unicode::is_letter(r) or unicode::is_digit(r) {
            return r
        }
        return '_'
    }, s)
    let (r_1, _) = utf8::decode_rune_in_string(s)
    if token::lookup(s).is_keyword() or not unicode::is_letter(r_1) {
        return "_" + s
    }
    return s
}

// JSONCamelCase converts a snake_case identifier to a camelCase identifier,
// according to the protobuf JSON specification.
export function json_camel_case(s: string) -> string {
    let mutable b: [byte] = nil
    let mutable was_underscore: boolean = false
    {
        let mutable i = 0
        while i < s.length() {
            let mutable c = s[i]
            if c != '_' {
                if was_underscore and is_ascii_lower(c) {
                    c -= 'a' - 'A'
                }
                b = b.appending(c)
            }
            was_underscore = c == '_'
            i += 1
        }
    }
    return (b as string)
}

// JSONSnakeCase converts a camelCase identifier to a snake_case identifier,
// according to the protobuf JSON specification.
export function json_snake_case(s: string) -> string {
    let mutable b: [byte] = nil
    {
        let mutable i = 0
        while i < s.length() {
            let mutable c = s[i]
            if is_ascii_upper(c) {
                b = b.appending('_')
                c += 'a' - 'A'
            }
            b = b.appending(c)
            i += 1
        }
    }
    return (b as string)
}

// MapEntryName derives the name of the map entry message given the field name.
// See protoc v3.8.0: src/google/protobuf/descriptor.cc:254-276,6057
export function map_entry_name(s: string) -> string {
    let mutable b: [byte] = nil
    let mutable upper_next = true
    for c in s {
        when {
            (c == '_') => {
                upper_next = true
            }
            upper_next => {
                b = b.appending((unicode::to_upper(c) as byte))
                upper_next = false
            }
            _ => {
                b = b.appending((c as byte))
            }
        }
    }
    b = b.extend("Entry")
    return (b as string)
}

// EnumValueName derives the camel-cased enum value name.
// See protoc v3.8.0: src/google/protobuf/descriptor.cc:297-313
export function enum_value_name(s: string) -> string {
    let mutable b: [byte] = nil
    let mutable upper_next = true
    for c in s {
        when {
            (c == '_') => {
                upper_next = true
            }
            upper_next => {
                b = b.appending((unicode::to_upper(c) as byte))
                upper_next = false
            }
            _ => {
                b = b.appending((unicode::to_lower(c) as byte))
                upper_next = false
            }
        }
    }
    return (b as string)
}

// TrimEnumPrefix trims the enum name prefix from an enum value name,
// where the prefix is all lowercase without underscores.
// See protoc v3.8.0: src/google/protobuf/descriptor.cc:330-375
export function trim_enum_prefix(mutable s: string, mutable prefix: string) -> string {
    let s0 = s
    while (s.length() > 0) and (prefix.length() > 0) {
        if s[0] == '_' {
            s = s[1..]
            continue
        }
        if unicode::to_lower((s[0] as character)) != (prefix[0] as character) {
            return s0
        }
        (s, prefix) = (s[1..], prefix[1..])
    }
    if prefix.length() > 0 {
        return s0
    }
    s = strings::trim_left(s, "_")
    if s.length() == 0 {
        return s0
    }
    return s
}

function is_ascii_lower(c: byte) -> boolean {
    return ('a' <= c) and (c <= 'z')
}

function is_ascii_upper(c: byte) -> boolean {
    return ('A' <= c) and (c <= 'Z')
}

function is_ascii_digit(c: byte) -> boolean {
    return ('0' <= c) and (c <= '9')
}
