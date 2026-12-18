// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module proto

import encoding
import errors
import fmt
import reflect
import strconv
import strings
import unicode.utf8
import "google.golang.org/protobuf/encoding/prototext"
import "google.golang.org/protobuf/proto" as proto_v2
import "google.golang.org/protobuf/reflect/protoreflect"
import "google.golang.org/protobuf/reflect/protoregistry"

const WRAP_TEXT_UNMARSHAL_V2 = false

// ParseError is returned by UnmarshalText.
export struct ParseError {
    export message: string `json:"Message" xml:"Message,xdefault"`,
    export line: integer `json:"Line" xml:"Line,xdefault"`,
    export offset: integer `json:"Offset" xml:"Offset,xdefault"`,
}

export function (e: &ParseError).error() -> string {
    if WRAP_TEXT_UNMARSHAL_V2 {
        return e.message
    }
    if e.line == 1 {
        return fmt::sprintf("line 1.%d: %v", e.offset, e.message)
    }
    return fmt::sprintf("line %d: %v", e.line, e.message)
}

// UnmarshalText parses a proto text formatted string into m.
export function unmarshal_text(s: string, m: Message) -> Error {
    {
        let (u, ok) = try_as<encoding::TextUnmarshaler>(m)
        if ok {
            return u.unmarshal_text((s as [byte]))
        }
    }
    m.reset()
    let mi = message_v2(m)
    if WRAP_TEXT_UNMARSHAL_V2 {
        let err = prototext::UnmarshalOptions { allow_partial: true }.unmarshal((s as [byte]), mi)
        if err != nil {
            return &ParseError { message: err.error() }
        }
        return check_required_not_set(mi)
    } else {
        {
            let err_1 = new_text_parser(s).unmarshal_message(mi.proto_reflect(), "")
            if err_1 != nil {
                return err_1
            }
        }
        return check_required_not_set(mi)
    }
}

struct TextParser {
    s: string,
    done: boolean,
    backed: boolean,
    offset: integer,
    line: integer,
    cur: Token,
}

struct Token {
    value: string,
    err: &ParseError,
    line: integer,
    offset: integer,
    unquoted: string,
}

function new_text_parser(s: string) -> &TextParser {
    let mutable p = &TextParser {}
    p.s = s
    p.line = 1
    p.cur.line = 1
    return p
}

function (p: &TextParser).unmarshal_message(m: protoreflect::Message, terminator: string) -> Error {
    let mutable err: Error = nil
    _ = err
    let md = m.descriptor()
    let fds = md.fields()
    let mutable seen = ({protoreflect::FieldNumber: boolean})::new()
    loop {
        let tok = p.next()
        if tok.err != nil {
            return tok.err
        }
        if tok.value == terminator {
            break
        }
        if tok.value == "[" {
            {
                let mutable err_1 = p.unmarshal_extension_or_any(m, seen)
                if err_1 != nil {
                    return err_1
                }
            }
            continue
        }
        let name = (tok.value as protoreflect::Name)
        let mutable fd = fds.by_name(name)
        when {
            (fd == nil) => {
                let gd = fds.by_name((strings::to_lower((name as string)) as protoreflect::Name))
                if (gd != nil) and (gd.kind() == protoreflect::GROUP_KIND) and (gd.message().name() == name) {
                    fd = gd
                }
            }
            ((fd.kind() == protoreflect::GROUP_KIND) and (fd.message().name() != name)) => {
                fd = nil
            }
            (fd.is_weak() and fd.message().is_placeholder()) => {
                fd = nil
            }
        }
        if fd == nil {
            let mutable type_name = (md.full_name() as string)
            {
                let (m_1, ok) = try_as<Message>(m.interface())
                if ok {
                    let t = reflect::type_of(m_1)
                    if t.kind() == reflect::PTR {
                        type_name = t.elem().string()
                    }
                }
            }
            return p.errorf("unknown field name %q in %v", name, type_name)
        }
        {
            let od = fd.containing_oneof()
            if (od != nil) and (m.which_oneof(od) != nil) {
                return p.errorf("field '%s' would overwrite already parsed oneof '%s'", name, od.name())
            }
        }
        if (fd.cardinality() != protoreflect::REPEATED) and seen[fd.number()] {
            return p.errorf("non-repeated field %q was repeated", fd.name())
        }
        seen[fd.number()] = true
        {
            let mutable err_2 = p.check_for_colon(fd)
            if err_2 != nil {
                return err_2
            }
        }
        let mutable v = m.get(fd)
        if not m.has(fd) and (fd.is_list() or fd.is_map() or (fd.message() != nil)) {
            v = m.mutable(fd)
        }
        {
            (v, err) = p.unmarshal_value(v, fd)
            if err != nil {
                return err
            }
        }
        m.set(fd, v)
        {
            let mutable err_3 = p.consume_optional_separator()
            if err_3 != nil {
                return err_3
            }
        }
    }
    return nil
}

function (p: &TextParser).unmarshal_extension_or_any(m: protoreflect::Message, mutable seen: {protoreflect::FieldNumber: boolean}) -> Error {
    let (name, mutable err) = p.consume_extension_or_any_name()
    if err != nil {
        return err
    }
    {
        let slash_idx = strings::last_index(name, "/")
        if slash_idx >= 0 {
            let mutable tok = p.next()
            if tok.err != nil {
                return tok.err
            }
            if tok.value == ":" {
                tok = p.next()
                if tok.err != nil {
                    return tok.err
                }
            }
            let mutable terminator: string = ""
            when tok.value is {
                "<" => {
                    terminator = ">"
                }
                "{" => {
                    terminator = "}"
                }
                _ => {
                    return p.errorf("expected '{' or '<', found %q", tok.value)
                }
            }
            let (mt, mutable err_1) = protoregistry::global_types.find_message_by_url(name)
            if err_1 != nil {
                return p.errorf("unrecognized message %q in google.protobuf.Any", name[slash_idx + "/".length()..])
            }
            let m2 = mt.new()
            {
                let mutable err_2 = p.unmarshal_message(m2, terminator)
                if err_2 != nil {
                    return err_2
                }
            }
            let (b, _tmp) = proto_v2::marshal(m2.interface())
            err_1 = _tmp
            if err_1 != nil {
                return p.errorf("failed to marshal message of type %q: %v", name[slash_idx + "/".length()..], err_1)
            }
            let url_fd = m.descriptor().fields().by_name("type_url")
            let val_fd = m.descriptor().fields().by_name("value")
            if seen[url_fd.number()] {
                return p.errorf("Any message unpacked multiple times, or %q already set", url_fd.name())
            }
            if seen[val_fd.number()] {
                return p.errorf("Any message unpacked multiple times, or %q already set", val_fd.name())
            }
            m.set(url_fd, protoreflect::value_of_string(name))
            m.set(val_fd, protoreflect::value_of_bytes(b))
            seen[url_fd.number()] = true
            seen[val_fd.number()] = true
            return nil
        }
    }
    let xname = (name as protoreflect::FullName)
    let (mutable xt, _) = protoregistry::global_types.find_extension_by_name(xname)
    if (xt == nil) and is_message_set(m.descriptor()) {
        (xt, _) = protoregistry::global_types.find_extension_by_name(xname.append("message_set_extension"))
    }
    if xt == nil {
        return p.errorf("unrecognized extension %q", name)
    }
    let fd = xt.type_descriptor()
    if fd.containing_message().full_name() != m.descriptor().full_name() {
        return p.errorf("extension field %q does not extend message %q", name, m.descriptor().full_name())
    }
    {
        let mutable err_3 = p.check_for_colon(fd)
        if err_3 != nil {
            return err_3
        }
    }
    let mutable v = m.get(fd)
    if not m.has(fd) and (fd.is_list() or fd.is_map() or (fd.message() != nil)) {
        v = m.mutable(fd)
    }
    (v, err) = p.unmarshal_value(v, fd)
    if err != nil {
        return err
    }
    m.set(fd, v)
    return p.consume_optional_separator()
}

function (p: &TextParser).unmarshal_value(v: protoreflect::Value, fd: protoreflect::FieldDescriptor) -> (protoreflect::Value, Error) {
    let tok = p.next()
    if tok.err != nil {
        return (v, tok.err)
    }
    if tok.value == "" {
        return (v, p.errorf("unexpected EOF"))
    }
    when {
        fd.is_list() => {
            let lv = v.list()
            let mutable err: Error = nil
            if tok.value == "[" {
                loop {
                    let mutable vv = lv.new_element()
                    (vv, err) = p.unmarshal_singular_value(vv, fd)
                    if err != nil {
                        return (v, err)
                    }
                    lv.append(vv)
                    let tok_1 = p.next()
                    if tok_1.err != nil {
                        return (v, tok_1.err)
                    }
                    if tok_1.value == "]" {
                        break
                    }
                    if tok_1.value != "," {
                        return (v, p.errorf("Expected ']' or ',' found %q", tok_1.value))
                    }
                }
                return (v, nil)
            }
            p.back()
            let mutable vv_1 = lv.new_element()
            (vv_1, err) = p.unmarshal_singular_value(vv_1, fd)
            if err != nil {
                return (v, err)
            }
            lv.append(vv_1)
            return (v, nil)
        }
        fd.is_map() => {
            let mutable terminator: string = ""
            when tok.value is {
                "<" => {
                    terminator = ">"
                }
                "{" => {
                    terminator = "}"
                }
                _ => {
                    return (v, p.errorf("expected '{' or '<', found %q", tok.value))
                }
            }
            let key_fd = fd.map_key()
            let val_fd = fd.map_value()
            let mv = v.map()
            let mutable kv = key_fd.default()
            let mutable vv_2 = mv.new_value()
            loop {
                let tok_2 = p.next()
                if tok_2.err != nil {
                    return (v, tok_2.err)
                }
                if tok_2.value == terminator {
                    break
                }
                let mutable err_1: Error = nil
                when tok_2.value is {
                    "key" => {
                        {
                            let mutable err_2 = p.consume_token(":")
                            if err_2 != nil {
                                return (v, err_2)
                            }
                        }
                        {
                            (kv, err_1) = p.unmarshal_singular_value(kv, key_fd)
                            if err_1 != nil {
                                return (v, err_1)
                            }
                        }
                        {
                            let mutable err_3 = p.consume_optional_separator()
                            if err_3 != nil {
                                return (v, err_3)
                            }
                        }
                    }
                    "value" => {
                        {
                            let mutable err_4 = p.check_for_colon(val_fd)
                            if err_4 != nil {
                                return (v, err_4)
                            }
                        }
                        {
                            (vv_2, err_1) = p.unmarshal_singular_value(vv_2, val_fd)
                            if err_1 != nil {
                                return (v, err_1)
                            }
                        }
                        {
                            let mutable err_5 = p.consume_optional_separator()
                            if err_5 != nil {
                                return (v, err_5)
                            }
                        }
                    }
                    _ => {
                        p.back()
                        return (v, p.errorf("expected \"key\", \"value\", or %q, found %q", terminator, tok_2.value))
                    }
                }
            }
            mv.set(kv.map_key(), vv_2)
            return (v, nil)
        }
        _ => {
            p.back()
            return p.unmarshal_singular_value(v, fd)
        }
    }
}

function (p: &TextParser).unmarshal_singular_value(mutable v: protoreflect::Value, fd: protoreflect::FieldDescriptor) -> (protoreflect::Value, Error) {
    let tok = p.next()
    if tok.err != nil {
        return (v, tok.err)
    }
    if tok.value == "" {
        return (v, p.errorf("unexpected EOF"))
    }
    when fd.kind() is {
        protoreflect::BOOL_KIND => {
            when tok.value is {
                "true" | "1" | "t" | "True" => {
                    return (protoreflect::value_of_bool(true), nil)
                }
                "false" | "0" | "f" | "False" => {
                    return (protoreflect::value_of_bool(false), nil)
                }
            }
        }
        protoreflect::INT32_KIND | protoreflect::SINT32_KIND | protoreflect::SFIXED32_KIND => {
            {
                let (x, err) = strconv::parse_int(tok.value, 0, 32)
                if err == nil {
                    return (protoreflect::value_of_int32((x as int32)), nil)
                }
            }
            if strings::has_prefix(tok.value, "0x") {
                {
                    let (x_1, err_1) = strconv::parse_uint(tok.value, 0, 32)
                    if err_1 == nil {
                        return (protoreflect::value_of_int32(((-(((~x_1) as int64) + 1)) as int32)), nil)
                    }
                }
            }
        }
        protoreflect::INT64_KIND | protoreflect::SINT64_KIND | protoreflect::SFIXED64_KIND => {
            {
                let (x_2, err_2) = strconv::parse_int(tok.value, 0, 64)
                if err_2 == nil {
                    return (protoreflect::value_of_int64((x_2 as int64)), nil)
                }
            }
            if strings::has_prefix(tok.value, "0x") {
                {
                    let (x_3, err_3) = strconv::parse_uint(tok.value, 0, 64)
                    if err_3 == nil {
                        return (protoreflect::value_of_int64(((-(((~x_3) as int64) + 1)) as int64)), nil)
                    }
                }
            }
        }
        protoreflect::UINT32_KIND | protoreflect::FIXED32_KIND => {
            {
                let (x_4, err_4) = strconv::parse_uint(tok.value, 0, 32)
                if err_4 == nil {
                    return (protoreflect::value_of_uint32((x_4 as uint32)), nil)
                }
            }
        }
        protoreflect::UINT64_KIND | protoreflect::FIXED64_KIND => {
            {
                let (x_5, err_5) = strconv::parse_uint(tok.value, 0, 64)
                if err_5 == nil {
                    return (protoreflect::value_of_uint64((x_5 as uint64)), nil)
                }
            }
        }
        protoreflect::FLOAT_KIND => {
            let mutable v_1 = tok.value
            if strings::has_suffix(v_1, "f") and (v_1 != "-inf") and (v_1 != "inf") {
                v_1 = v_1[..<v_1.length() - "f".length()]
            }
            {
                let (x_6, err_6) = strconv::parse_float(v_1, 32)
                if err_6 == nil {
                    return (protoreflect::value_of_float32((x_6 as float32)), nil)
                }
            }
        }
        protoreflect::DOUBLE_KIND => {
            let mutable v_2 = tok.value
            if strings::has_suffix(v_2, "f") and (v_2 != "-inf") and (v_2 != "inf") {
                v_2 = v_2[..<v_2.length() - "f".length()]
            }
            {
                let (x_7, err_7) = strconv::parse_float(v_2, 64)
                if err_7 == nil {
                    return (protoreflect::value_of_float64((x_7 as float)), nil)
                }
            }
        }
        protoreflect::STRING_KIND => {
            if is_quote(tok.value[0]) {
                return (protoreflect::value_of_string(tok.unquoted), nil)
            }
        }
        protoreflect::BYTES_KIND => {
            if is_quote(tok.value[0]) {
                return (protoreflect::value_of_bytes((tok.unquoted as [byte])), nil)
            }
        }
        protoreflect::ENUM_KIND => {
            {
                let (x_8, err_8) = strconv::parse_int(tok.value, 0, 32)
                if err_8 == nil {
                    return (protoreflect::value_of_enum((x_8 as protoreflect::EnumNumber)), nil)
                }
            }
            let vd = fd.enum().values().by_name((tok.value as protoreflect::Name))
            if vd != nil {
                return (protoreflect::value_of_enum(vd.number()), nil)
            }
        }
        protoreflect::MESSAGE_KIND | protoreflect::GROUP_KIND => {
            let mutable terminator: string = ""
            when tok.value is {
                "{" => {
                    terminator = "}"
                }
                "<" => {
                    terminator = ">"
                }
                _ => {
                    return (v, p.errorf("expected '{' or '<', found %q", tok.value))
                }
            }
            let err_9 = p.unmarshal_message(v.message(), terminator)
            return (v, err_9)
        }
        _ => {
            panic(fmt::sprintf("invalid kind %v", fd.kind()))
        }
    }
    return (v, p.errorf("invalid %v: %v", fd.kind(), tok.value))
}

// Consume a ':' from the input stream (if the next token is a colon),
// returning an error if a colon is needed but not present.
function (p: &TextParser).check_for_colon(fd: protoreflect::FieldDescriptor) -> &ParseError {
    let tok = p.next()
    if tok.err != nil {
        return tok.err
    }
    if tok.value != ":" {
        if fd.message() == nil {
            return p.errorf("expected ':', found %q", tok.value)
        }
        p.back()
    }
    return nil
}

// consumeExtensionOrAnyName consumes an extension name or an Any type URL and
// the following ']'. It returns the name or URL consumed.
function (p: &TextParser).consume_extension_or_any_name() -> (string, Error) {
    let mutable tok = p.next()
    if tok.err != nil {
        return ("", tok.err)
    }
    if (tok.value.length() > 2) and is_quote(tok.value[0]) and (tok.value[tok.value.length() - 1] == tok.value[0]) {
        let (name, err) = unquote_c(tok.value[1..<tok.value.length() - 1], (tok.value[0] as character))
        if err != nil {
            return ("", err)
        }
        return (name, p.consume_token("]"))
    }
    let mutable parts: [string] = nil
    while tok.value != "]" {
        parts = parts.appending(tok.value)
        tok = p.next()
        if tok.err != nil {
            return ("", p.errorf("unrecognized type_url or extension name: %s", tok.err))
        }
        if p.done and (tok.value != "]") {
            return ("", p.errorf("unclosed type_url or extension name"))
        }
    }
    return (strings::join(parts, ""), nil)
}

// consumeOptionalSeparator consumes an optional semicolon or comma.
// It is used in unmarshalMessage to provide backward compatibility.
function (p: &TextParser).consume_optional_separator() -> Error {
    let tok = p.next()
    if tok.err != nil {
        return tok.err
    }
    if (tok.value != ";") and (tok.value != ",") {
        p.back()
    }
    return nil
}

function (mutable p: &TextParser).errorf(format: string, a: [any]...) -> &ParseError {
    let pe = &ParseError { message: fmt::sprintf(format, a...), line: p.cur.line, offset: p.cur.offset }
    p.cur.err = pe
    p.done = true
    return pe
}

function (mutable p: &TextParser).skip_whitespace() {
    let mutable i = 0
    while (i < p.s.length()) and (is_whitespace(p.s[i]) or (p.s[i] == '#')) {
        if p.s[i] == '#' {
            while (i < p.s.length()) and (p.s[i] != '\n') {
                i += 1
            }
            if i == p.s.length() {
                break
            }
        }
        if p.s[i] == '\n' {
            p.line += 1
        }
        i += 1
    }
    p.offset += i
    p.s = p.s[i..<p.s.length()]
    if p.s.length() == 0 {
        p.done = true
    }
}

function (mutable p: &TextParser).advance() {
    p.skip_whitespace()
    if p.done {
        return
    }
    p.cur.err = nil
    (p.cur.offset, p.cur.line) = (p.offset, p.line)
    p.cur.unquoted = ""
    when p.s[0] is {
        '<' | '>' | '{' | '}' | ':' | '[' | ']' | ';' | ',' | '/' => {
            (p.cur.value, p.s) = (p.s[0..<1], p.s[1..<p.s.length()])
        }
        '"' | '\'' => {
            let mutable i = 1
            while (i < p.s.length()) and (p.s[i] != p.s[0]) and (p.s[i] != '\n') {
                if (p.s[i] == '\\') and ((i + 1) < p.s.length()) {
                    i += 1
                }
                i += 1
            }
            if (i >= p.s.length()) or (p.s[i] != p.s[0]) {
                p.errorf("unmatched quote")
                return
            }
            let (unq, err) = unquote_c(p.s[1..<i], (p.s[0] as character))
            if err != nil {
                p.errorf("invalid quoted string %s: %v", p.s[0..<i + 1], err)
                return
            }
            (p.cur.value, p.s) = (p.s[0..<i + 1], p.s[i + 1..<p.s.length()])
            p.cur.unquoted = unq
        }
        _ => {
            let mutable i_1 = 0
            while (i_1 < p.s.length()) and is_ident_or_number_char(p.s[i_1]) {
                i_1 += 1
            }
            if i_1 == 0 {
                p.errorf("unexpected byte %#x", p.s[0])
                return
            }
            (p.cur.value, p.s) = (p.s[0..<i_1], p.s[i_1..<p.s.length()])
        }
    }
    p.offset += p.cur.value.length()
}

// Back off the parser by one token. Can only be done between calls to next().
// It makes the next advance() a no-op.
function (mutable p: &TextParser).back() {
    p.backed = true
}

// Advances the parser and returns the new current token.
function (mutable p: &TextParser).next() -> &Token {
    if p.backed or p.done {
        p.backed = false
        return &p.cur
    }
    p.advance()
    if p.done {
        p.cur.value = ""
    } else if (p.cur.value.length() > 0) and is_quote(p.cur.value[0]) {
        let mutable cat = p.cur
        loop {
            p.skip_whitespace()
            if p.done or not is_quote(p.s[0]) {
                break
            }
            p.advance()
            if p.cur.err != nil {
                return &p.cur
            }
            cat.value += " " + p.cur.value
            cat.unquoted += p.cur.unquoted
        }
        p.done = false
        p.cur = cat
    }
    return &p.cur
}

function (p: &TextParser).consume_token(s: string) -> Error {
    let tok = p.next()
    if tok.err != nil {
        return tok.err
    }
    if tok.value != s {
        p.back()
        return p.errorf("expected %q, found %q", s, tok.value)
    }
    return nil
}

let err_bad_utf8 = errors::new("proto: bad UTF-8")

function unquote_c(mutable s: string, quote: character) -> (string, Error) {
    let mutable simple = true
    for r in s {
        if (r == '\\') or (r == quote) {
            simple = false
            break
        }
    }
    if simple {
        return (s, nil)
    }
    let mutable buf = ([byte])::with_capacity((3 * s.length()) / 2)
    while s.length() > 0 {
        let (r_1, n) = utf8::decode_rune_in_string(s)
        if (r_1 == utf8::RUNE_ERROR) and (n == 1) {
            return ("", err_bad_utf8)
        }
        s = s[n..]
        if r_1 != '\\' {
            if r_1 < utf8::RUNE_SELF {
                buf = buf.appending((r_1 as byte))
            } else {
                buf = buf.extend((r_1 as string))
            }
            continue
        }
        let (ch, tail, err) = unescape(s)
        if err != nil {
            return ("", err)
        }
        buf = buf.extend(ch)
        s = tail
    }
    return ((buf as string), nil)
}

function unescape(mutable s: string) -> (string, string, Error) {
    let (r, mutable n) = utf8::decode_rune_in_string(s)
    if (r == utf8::RUNE_ERROR) and (n == 1) {
        return ("", "", err_bad_utf8)
    }
    s = s[n..]
    when r is {
        'a' => {
            return ("\a", s, nil)
        }
        'b' => {
            return ("\b", s, nil)
        }
        'f' => {
            return ("\f", s, nil)
        }
        'n' => {
            return ("\n", s, nil)
        }
        'r' => {
            return ("\r", s, nil)
        }
        't' => {
            return ("\t", s, nil)
        }
        'v' => {
            return ("\v", s, nil)
        }
        '?' => {
            return ("?", s, nil)
        }
        '\'' | '"' | '\\' => {
            return ((r as string), s, nil)
        }
        '0' | '1' | '2' | '3' | '4' | '5' | '6' | '7' => {
            if s.length() < 2 {
                return ("", "", fmt::errorf("\\%c requires 2 following digits", r))
            }
            let ss = (r as string) + s[..<2]
            s = s[2..]
            let (i, err_1) = strconv::parse_uint(ss, 8, 8)
            if err_1 != nil {
                return ("", "", fmt::errorf("\\%s contains non-octal digits", ss))
            }
            return ((([byte]) { (i as byte) } as string), s, nil)
        }
        'x' | 'X' | 'u' | 'U' => {
            let mutable n_1: integer = 0
            when r is {
                'x' | 'X' => {
                    n_1 = 2
                }
                'u' => {
                    n_1 = 4
                }
                'U' => {
                    n_1 = 8
                }
            }
            if s.length() < n_1 {
                return ("", "", fmt::errorf("\\%c requires %d following digits", r, n_1))
            }
            let ss_1 = s[..<n_1]
            s = s[n_1..]
            let (i_1, err_2) = strconv::parse_uint(ss_1, 16, 64)
            if err_2 != nil {
                return ("", "", fmt::errorf("\\%c%s contains non-hexadecimal digits", r, ss_1))
            }
            if (r == 'x') or (r == 'X') {
                return ((([byte]) { (i_1 as byte) } as string), s, nil)
            }
            if i_1 > utf8::MAX_RUNE {
                return ("", "", fmt::errorf("\\%c%s is not a valid Unicode code point", r, ss_1))
            }
            return (((i_1 as character) as string), s, nil)
        }
    }
    return ("", "", fmt::errorf("unknown escape \\%c", r))
}

function is_ident_or_number_char(c: byte) -> boolean {
    when {
        (('A' <= c) and (c <= 'Z')) | (('a' <= c) and (c <= 'z')) => {
            return true
        }
        (('0' <= c) and (c <= '9')) => {
            return true
        }
    }
    when c is {
        '-' | '+' | '.' | '_' => {
            return true
        }
    }
    return false
}

function is_whitespace(c: byte) -> boolean {
    when c is {
        ' ' | '\t' | '\n' | '\r' => {
            return true
        }
    }
    return false
}

function is_quote(c: byte) -> boolean {
    when c is {
        '"' | '\'' => {
            return true
        }
    }
    return false
}
