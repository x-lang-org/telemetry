// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module proto

import bytes
import encoding
import fmt
import io
import math
import sort
import strings
import "google.golang.org/protobuf/encoding/prototext"
import "google.golang.org/protobuf/encoding/protowire"
import "google.golang.org/protobuf/proto"
import "google.golang.org/protobuf/reflect/protoreflect"
import "google.golang.org/protobuf/reflect/protoregistry"

const WRAP_TEXT_MARSHAL_V2 = false

// TextMarshaler is a configurable text format marshaler.
export struct TextMarshaler {
    export compact: boolean `json:"Compact" xml:"Compact,xdefault"`,
    export expand_any: boolean `json:"ExpandAny" xml:"ExpandAny,xdefault"`,
}

// Marshal writes the proto text format of m to w.
export function (tm: &TextMarshaler).marshal(w: io::Writer, m: Message) -> Error {
    let (b, err) = tm.marshal_1(m)
    if b.length() > 0 {
        {
            let (_, err_1) = w.write(b)
            if err_1 != nil {
                return err_1
            }
        }
    }
    return err
}

// Text returns a proto text formatted string of m.
export function (tm: &TextMarshaler).text(m: Message) -> string {
    let (b, _) = tm.marshal_1(m)
    return (b as string)
}

function (tm: &TextMarshaler).marshal_1(m: Message) -> ([byte], Error) {
    let mr = message_reflect(m)
    if (mr == nil) or not mr.is_valid() {
        return (("<nil>" as [byte]), nil)
    }
    if WRAP_TEXT_MARSHAL_V2 {
        {
            let (m_1, ok) = try_as<encoding::TextMarshaler>(m)
            if ok {
                return m_1.marshal_text()
            }
        }
        let mutable opts = prototext::MarshalOptions { allow_partial: true, emit_unknown: true }
        if not tm.compact {
            opts.indent = "  "
        }
        if not tm.expand_any {
            opts.resolver = (nil as (&protoregistry::Types))
        }
        return opts.marshal(mr.interface())
    } else {
        let w = &TextWriter { compact: tm.compact, expand_any: tm.expand_any, complete: true }
        {
            let (m_2, ok_1) = try_as<encoding::TextMarshaler>(m)
            if ok_1 {
                let (b, err) = m_2.marshal_text()
                if err != nil {
                    return (nil, err)
                }
                w.write(b)
                return (w.buf, nil)
            }
        }
        let err_1 = w.write_message(mr)
        return (w.buf, err_1)
    }
}

let default_text_marshaler = TextMarshaler {}
let compact_text_marshaler = TextMarshaler { compact: true }

// MarshalText writes the proto text format of m to w.
export function marshal_text(w: io::Writer, m: Message) -> Error {
    return default_text_marshaler.marshal(w, m)
}

// MarshalTextString returns a proto text formatted string of m.
export function marshal_text_string(m: Message) -> string {
    return default_text_marshaler.text(m)
}

// CompactText writes the compact proto text format of m to w.
export function compact_text(w: io::Writer, m: Message) -> Error {
    return compact_text_marshaler.marshal(w, m)
}

// CompactTextString returns a compact proto text formatted string of m.
export function compact_text_string(m: Message) -> string {
    return compact_text_marshaler.text(m)
}

let newline = ("\n" as [byte])
let end_brace_newline = ("}\n" as [byte])
let pos_inf = ("inf" as [byte])
let neg_inf = ("-inf" as [byte])
let nan = ("nan" as [byte])

// textWriter is an io.Writer that tracks its indentation level.
struct TextWriter {
    compact: boolean,
    expand_any: boolean,
    complete: boolean,
    indent: integer,
    buf: [byte],
}

export function (mutable w: &TextWriter).write(p: [byte]) -> (integer, Error) {
    let mutable n: integer = 0
    _ = n
    let newlines = bytes::count(p, newline)
    if newlines == 0 {
        if not w.compact and w.complete {
            w.write_indent()
        }
        w.buf = w.buf.extend(p)
        w.complete = false
        return (p.length(), nil)
    }
    let frags = bytes::split_n(p, newline, newlines + 1)
    if w.compact {
        for (i, frag) in frags {
            if i > 0 {
                w.buf = w.buf.appending(' ')
                n += 1
            }
            w.buf = w.buf.extend(frag)
            n += frag.length()
        }
        return (n, nil)
    }
    for (i_1, frag_1) in frags {
        if w.complete {
            w.write_indent()
        }
        w.buf = w.buf.extend(frag_1)
        n += frag_1.length()
        if (i_1 + 1) < frags.length() {
            w.buf = w.buf.appending('\n')
            n += 1
        }
    }
    w.complete = frags[frags.length() - 1].length() == 0
    return (n, nil)
}

export function (mutable w: &TextWriter).write_byte(mutable c: byte) -> Error {
    if w.compact and (c == '\n') {
        c = ' '
    }
    if not w.compact and w.complete {
        w.write_indent()
    }
    w.buf = w.buf.appending(c)
    w.complete = c == '\n'
    return nil
}

function (mutable w: &TextWriter).write_name(fd: protoreflect::FieldDescriptor) {
    if not w.compact and w.complete {
        w.write_indent()
    }
    w.complete = false
    if fd.kind() != protoreflect::GROUP_KIND {
        w.buf = w.buf.extend(fd.name())
        w.write_byte(':')
    } else {
        w.buf = w.buf.extend(fd.message().name())
    }
    if not w.compact {
        w.write_byte(' ')
    }
}

function requires_quotes(u: string) -> boolean {
    for ch in u {
        when {
            ((ch == '.') or (ch == '/') or (ch == '_')) => {
                continue
            }
            (('0' <= ch) and (ch <= '9')) => {
                continue
            }
            (('A' <= ch) and (ch <= 'Z')) => {
                continue
            }
            (('a' <= ch) and (ch <= 'z')) => {
                continue
            }
            _ => {
                return true
            }
        }
    }
    return false
}

// writeProto3Any writes an expanded google.protobuf.Any message.
//
// It returns (false, nil) if sv value can't be unmarshaled (e.g. because
// required messages are not linked in).
//
// It returns (true, error) when sv was written in expanded format or an error
// was encountered.
function (mutable w: &TextWriter).write_proto3_any(m: protoreflect::Message) -> (boolean, Error) {
    let md = m.descriptor()
    let fd_url = md.fields().by_name("type_url")
    let fd_val = md.fields().by_name("value")
    let url = m.get(fd_url).string()
    let (mt, err) = protoregistry::global_types.find_message_by_url(url)
    if err != nil {
        return (false, nil)
    }
    let b = m.get(fd_val).bytes()
    let m2 = mt.new()
    {
        let err_1 = proto::unmarshal(b, m2.interface())
        if err_1 != nil {
            return (false, nil)
        }
    }
    w.write(("[" as [byte]))
    if requires_quotes(url) {
        w.write_quoted_string(url)
    } else {
        w.write((url as [byte]))
    }
    if w.compact {
        w.write(("]:<" as [byte]))
    } else {
        w.write(("]: <\n" as [byte]))
        w.indent += 1
    }
    {
        let err_2 = w.write_message(m2)
        if err_2 != nil {
            return (true, err_2)
        }
    }
    if w.compact {
        w.write(("> " as [byte]))
    } else {
        w.indent -= 1
        w.write((">\n" as [byte]))
    }
    return (true, nil)
}

function (mutable w: &TextWriter).write_message(m: protoreflect::Message) -> Error {
    let md = m.descriptor()
    if w.expand_any and (md.full_name() == "google.protobuf.Any") {
        {
            let (can_expand, err) = w.write_proto3_any(m)
            if can_expand {
                return err
            }
        }
    }
    let fds = md.fields()
    {
        let mutable i = 0
        while i < fds.len() {
            let mutable fd = fds.get(i)
            {
                let od = fd.containing_oneof()
                if od != nil {
                    fd = m.which_oneof(od)
                    i += od.fields().len()
                } else {
                    i += 1
                }
            }
            if (fd == nil) or not m.has(fd) {
                continue
            }
            when {
                fd.is_list() => {
                    let lv = m.get(fd).list()
                    {
                        let mutable j = 0
                        while j < lv.len() {
                            w.write_name(fd)
                            let v = lv.get(j)
                            {
                                let err_1 = w.write_singular_value(v, fd)
                                if err_1 != nil {
                                    return err_1
                                }
                            }
                            w.write_byte('\n')
                            j += 1
                        }
                    }
                }
                fd.is_map() => {
                    let kfd = fd.map_key()
                    let vfd = fd.map_value()
                    let mv = m.get(fd).map()
                    struct Entry {
                        key: protoreflect::Value,
                        val: protoreflect::Value,
                    }
                    let mutable entries: [Entry] = nil
                    mv.range(function(k: protoreflect::MapKey, v_1: protoreflect::Value) -> boolean {
                        entries = entries.appending(Entry { key: k.value(), val: v_1 })
                        return true
                    })
                    sort::slice(entries, function(i_1: integer, j_1: integer) -> boolean {
                        when kfd.kind() is {
                            protoreflect::BOOL_KIND => {
                                return not entries[i_1].key.bool() and entries[j_1].key.bool()
                            }
                            protoreflect::INT32_KIND | protoreflect::SINT32_KIND | protoreflect::SFIXED32_KIND | protoreflect::INT64_KIND | protoreflect::SINT64_KIND | protoreflect::SFIXED64_KIND => {
                                return entries[i_1].key.int() < entries[j_1].key.int()
                            }
                            protoreflect::UINT32_KIND | protoreflect::FIXED32_KIND | protoreflect::UINT64_KIND | protoreflect::FIXED64_KIND => {
                                return entries[i_1].key.uint() < entries[j_1].key.uint()
                            }
                            protoreflect::STRING_KIND => {
                                return entries[i_1].key.string() < entries[j_1].key.string()
                            }
                            _ => {
                                panic("invalid kind")
                            }
                        }
                    })
                    for entry in entries {
                        w.write_name(fd)
                        w.write_byte('<')
                        if not w.compact {
                            w.write_byte('\n')
                        }
                        w.indent += 1
                        w.write_name(kfd)
                        {
                            let err_2 = w.write_singular_value(entry.key, kfd)
                            if err_2 != nil {
                                return err_2
                            }
                        }
                        w.write_byte('\n')
                        w.write_name(vfd)
                        {
                            let err_3 = w.write_singular_value(entry.val, vfd)
                            if err_3 != nil {
                                return err_3
                            }
                        }
                        w.write_byte('\n')
                        w.indent -= 1
                        w.write_byte('>')
                        w.write_byte('\n')
                    }
                }
                _ => {
                    w.write_name(fd)
                    {
                        let err_4 = w.write_singular_value(m.get(fd), fd)
                        if err_4 != nil {
                            return err_4
                        }
                    }
                    w.write_byte('\n')
                }
            }
        }
    }
    {
        let b = m.get_unknown()
        if b.length() > 0 {
            w.write_unknown_fields(b)
        }
    }
    return w.write_extensions(m)
}

function (mutable w: &TextWriter).write_singular_value(v: protoreflect::Value, fd: protoreflect::FieldDescriptor) -> Error {
    when fd.kind() is {
        protoreflect::FLOAT_KIND | protoreflect::DOUBLE_KIND => {
            {
                let vf = v.float()
                when {
                    math::is_inf(vf, +1) => {
                        w.write(pos_inf)
                    }
                    math::is_inf(vf, -1) => {
                        w.write(neg_inf)
                    }
                    math::is_nan(vf) => {
                        w.write(nan)
                    }
                    _ => {
                        fmt::fprint(w, v.interface())
                    }
                }
            }
        }
        protoreflect::STRING_KIND => {
            w.write_quoted_string((v.string() as string))
        }
        protoreflect::BYTES_KIND => {
            w.write_quoted_string((v.bytes() as string))
        }
        protoreflect::MESSAGE_KIND | protoreflect::GROUP_KIND => {
            let mutable bra: byte = '<'
            let mutable ket: byte = '>'
            if fd.kind() == protoreflect::GROUP_KIND {
                (bra, ket) = ('{', '}')
            }
            w.write_byte(bra)
            if not w.compact {
                w.write_byte('\n')
            }
            w.indent += 1
            let m = v.message()
            {
                let (m2, ok) = try_as<encoding::TextMarshaler>(m.interface())
                if ok {
                    let (b, err) = m2.marshal_text()
                    if err != nil {
                        return err
                    }
                    w.write(b)
                } else {
                    w.write_message(m)
                }
            }
            w.indent -= 1
            w.write_byte(ket)
        }
        protoreflect::ENUM_KIND => {
            {
                let ev = fd.enum().values().by_number(v.enum())
                if ev != nil {
                    fmt::fprint(w, ev.name())
                } else {
                    fmt::fprint(w, v.enum())
                }
            }
        }
        _ => {
            fmt::fprint(w, v.interface())
        }
    }
    return nil
}

// writeQuotedString writes a quoted string in the protocol buffer text format.
function (mutable w: &TextWriter).write_quoted_string(s: string) {
    w.write_byte('"')
    {
        let mutable i = 0
        while i < s.length() {
            {
                let c = s[i]
                when c is {
                    '\n' => {
                        w.buf = w.buf.extend("\\n")
                    }
                    '\r' => {
                        w.buf = w.buf.extend("\\r")
                    }
                    '\t' => {
                        w.buf = w.buf.extend("\\t")
                    }
                    '"' => {
                        w.buf = w.buf.extend("\\\"")
                    }
                    '\\' => {
                        w.buf = w.buf.extend("\\\\")
                    }
                    _ => {
                        {
                            let is_print = (c >= 0x20) and (c < 0x7f)
                            if is_print {
                                w.buf = w.buf.appending(c)
                            } else {
                                w.buf = w.buf.extend(fmt::sprintf("\\%03o", c))
                            }
                        }
                    }
                }
            }
            i += 1
        }
    }
    w.write_byte('"')
}

function (mutable w: &TextWriter).write_unknown_fields(mutable b: [byte]) {
    if not w.compact {
        fmt::fprintf(w, "/* %d unknown bytes */\n", b.length())
    }
    while b.length() > 0 {
        let (num, wtyp, n) = protowire::consume_tag(b)
        if n < 0 {
            return
        }
        b = b[n..]
        if wtyp == protowire::END_GROUP_TYPE {
            w.indent -= 1
            w.write(end_brace_newline)
            continue
        }
        fmt::fprint(w, num)
        if wtyp != protowire::START_GROUP_TYPE {
            w.write_byte(':')
        }
        if not w.compact or (wtyp == protowire::START_GROUP_TYPE) {
            w.write_byte(' ')
        }
        when wtyp is {
            protowire::VARINT_TYPE => {
                let (v, n_1) = protowire::consume_varint(b)
                if n_1 < 0 {
                    return
                }
                b = b[n_1..]
                fmt::fprint(w, v)
            }
            protowire::FIXED32_TYPE => {
                let (v_1, n_2) = protowire::consume_fixed32(b)
                if n_2 < 0 {
                    return
                }
                b = b[n_2..]
                fmt::fprint(w, v_1)
            }
            protowire::FIXED64_TYPE => {
                let (v_2, n_3) = protowire::consume_fixed64(b)
                if n_3 < 0 {
                    return
                }
                b = b[n_3..]
                fmt::fprint(w, v_2)
            }
            protowire::BYTES_TYPE => {
                let (v_3, n_4) = protowire::consume_bytes(b)
                if n_4 < 0 {
                    return
                }
                b = b[n_4..]
                fmt::fprintf(w, "%q", v_3)
            }
            protowire::START_GROUP_TYPE => {
                w.write_byte('{')
                w.indent += 1
            }
            _ => {
                fmt::fprintf(w, "/* unknown wire type %d */", wtyp)
            }
        }
        w.write_byte('\n')
    }
}

// writeExtensions writes all the extensions in m.
function (w: &TextWriter).write_extensions(m: protoreflect::Message) -> Error {
    let md = m.descriptor()
    if md.extension_ranges().len() == 0 {
        return nil
    }
    struct Ext {
        desc: protoreflect::FieldDescriptor,
        val: protoreflect::Value,
    }
    let mutable exts: [Ext] = nil
    m.range(function(fd: protoreflect::FieldDescriptor, v: protoreflect::Value) -> boolean {
        if fd.is_extension() {
            exts = exts.appending(Ext { desc: fd, val: v })
        }
        return true
    })
    sort::slice(exts, function(i: integer, j: integer) -> boolean {
        return exts[i].desc.number() < exts[j].desc.number()
    })
    for ext in exts {
        let mutable name = (ext.desc.full_name() as string)
        if is_message_set(ext.desc.containing_message()) {
            name = strings::trim_suffix(name, ".message_set_extension")
        }
        if not ext.desc.is_list() {
            {
                let err = w.write_singular_extension(name, ext.val, ext.desc)
                if err != nil {
                    return err
                }
            }
        } else {
            let lv = ext.val.list()
            {
                let mutable i_1 = 0
                while i_1 < lv.len() {
                    {
                        let err_1 = w.write_singular_extension(name, lv.get(i_1), ext.desc)
                        if err_1 != nil {
                            return err_1
                        }
                    }
                    i_1 += 1
                }
            }
        }
    }
    return nil
}

function (w: &TextWriter).write_singular_extension(name: string, v: protoreflect::Value, fd: protoreflect::FieldDescriptor) -> Error {
    fmt::fprintf(w, "[%s]:", name)
    if not w.compact {
        w.write_byte(' ')
    }
    {
        let err = w.write_singular_value(v, fd)
        if err != nil {
            return err
        }
    }
    w.write_byte('\n')
    return nil
}

function (mutable w: &TextWriter).write_indent() {
    if not w.complete {
        return
    }
    {
        let mutable i = 0
        while i < (w.indent * 2) {
            w.buf = w.buf.appending(' ')
            i += 1
        }
    }
    w.complete = false
}
