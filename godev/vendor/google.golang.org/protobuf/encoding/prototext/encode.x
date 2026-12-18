// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module prototext

import fmt
import strconv
import unicode.utf8
import "google.golang.org/protobuf/encoding/protowire"
import "google.golang.org/protobuf/internal/encoding/messageset"
import "google.golang.org/protobuf/internal/encoding/text"
import "google.golang.org/protobuf/internal/errors"
import "google.golang.org/protobuf/internal/flags"
import "google.golang.org/protobuf/internal/genid"
import "google.golang.org/protobuf/internal/order"
import "google.golang.org/protobuf/internal/pragma"
import "google.golang.org/protobuf/internal/strs"
import "google.golang.org/protobuf/proto"
import "google.golang.org/protobuf/reflect/protoreflect"
import "google.golang.org/protobuf/reflect/protoregistry"

const DEFAULT_INDENT = "  "

// Format formats the message as a multiline string.
// This function is only intended for human consumption and ignores errors.
// Do not depend on the output being stable. Its output will change across
// different builds of your program, even when using the same version of the
// protobuf module.
export function format(m: proto::Message) -> string {
    return MarshalOptions { multiline: true }.format(m)
}

// Marshal writes the given [proto.Message] in textproto format using default
// options. Do not depend on the output being stable. Its output will change
// across different builds of your program, even when using the same version of
// the protobuf module.
export function marshal(m: proto::Message) -> ([byte], Error) {
    return MarshalOptions {}.marshal(m)
}

// MarshalOptions is a configurable text format marshaler.
export struct MarshalOptions {
    export pragma::NoUnkeyedLiterals,
    export multiline: boolean `json:"Multiline" xml:"Multiline,xdefault"`,
    export indent: string `json:"Indent" xml:"Indent,xdefault"`,
    export emit_ascii: boolean `json:"EmitASCII" xml:"EmitASCII,xdefault"`,
    allow_invalid_utf8: boolean,
    export allow_partial: boolean `json:"AllowPartial" xml:"AllowPartial,xdefault"`,
    export emit_unknown: boolean `json:"EmitUnknown" xml:"EmitUnknown,xdefault"`,
    export resolver: interface { protoregistry::ExtensionTypeResolver; protoregistry::MessageTypeResolver } `json:"Resolver" xml:"Resolver,xdefault"`,
}

// Format formats the message as a string.
// This method is only intended for human consumption and ignores errors.
// Do not depend on the output being stable. Its output will change across
// different builds of your program, even when using the same version of the
// protobuf module.
export function (mutable o: MarshalOptions).format(m: proto::Message) -> string {
    if (m == nil) or not m.proto_reflect().is_valid() {
        return "<nil>"
    }
    o.allow_invalid_utf8 = true
    o.allow_partial = true
    o.emit_unknown = true
    let (b, _) = o.marshal(m)
    return (b as string)
}

// Marshal writes the given [proto.Message] in textproto format using options in
// MarshalOptions object. Do not depend on the output being stable. Its output
// will change across different builds of your program, even when using the
// same version of the protobuf module.
export function (o: MarshalOptions).marshal(m: proto::Message) -> ([byte], Error) {
    return o.marshal_1(nil, m)
}

// MarshalAppend appends the textproto format encoding of m to b,
// returning the result.
export function (o: MarshalOptions).marshal_append(b: [byte], m: proto::Message) -> ([byte], Error) {
    return o.marshal_1(b, m)
}

// marshal is a centralized function that all marshal operations go through.
// For profiling purposes, avoid changing the name of this function or
// introducing other code paths for marshal that do not go through this.
function (mutable o: MarshalOptions).marshal_1(b: [byte], m: proto::Message) -> ([byte], Error) {
    let delims = ([byte; 2]) { '{', '}' }
    if o.multiline and (o.indent == "") {
        o.indent = DEFAULT_INDENT
    }
    if o.resolver == nil {
        o.resolver = protoregistry::global_types
    }
    let (internal_enc, mutable err) = text::new_encoder(b, o.indent, delims, o.emit_ascii)
    if err != nil {
        return (nil, err)
    }
    if m == nil {
        return (b, nil)
    }
    let enc = Encoder { Encoder: internal_enc, opts: o }
    err = enc.marshal_message(m.proto_reflect(), false)
    if err != nil {
        return (nil, err)
    }
    let mutable out = enc.bytes()
    if (o.indent.length() > 0) and (out.length() > 0) {
        out = out.appending('\n')
    }
    if o.allow_partial {
        return (out, nil)
    }
    return (out, proto::check_initialized(m))
}

struct Encoder {
    export &text::Encoder,
    opts: MarshalOptions,
}

// marshalMessage marshals the given protoreflect.Message.
function (e: Encoder).marshal_message(m: protoreflect::Message, incl_delims: boolean) -> Error {
    let message_desc = m.descriptor()
    if not flags::PROTO_LEGACY and messageset::is_message_set(message_desc) {
        return errors::new("no support for proto1 MessageSets")
    }
    if incl_delims {
        e.start_message()
        defer e.end_message()
    }
    if message_desc.full_name() == genid::ANY_MESSAGE_FULLNAME {
        if e.marshal_any(m) {
            return nil
        }
    }
    let mutable err: Error = nil
    order::range_fields(m, order::index_name_field_order, function(fd: protoreflect::FieldDescriptor, v: protoreflect::Value) -> boolean {
        {
            err = e.marshal_field(fd.text_name(), v, fd)
            if err != nil {
                return false
            }
        }
        return true
    })
    if err != nil {
        return err
    }
    if e.opts.emit_unknown {
        e.marshal_unknown(m.get_unknown())
    }
    return nil
}

// marshalField marshals the given field with protoreflect.Value.
function (e: Encoder).marshal_field(name: string, val: protoreflect::Value, fd: protoreflect::FieldDescriptor) -> Error {
    when {
        fd.is_list() => {
            return e.marshal_list(name, val.list(), fd)
        }
        fd.is_map() => {
            return e.marshal_map(name, val.map(), fd)
        }
        _ => {
            e.write_name(name)
            return e.marshal_singular(val, fd)
        }
    }
}

// marshalSingular marshals the given non-repeated field value. This includes
// all scalar types, enums, messages, and groups.
function (e: Encoder).marshal_singular(val: protoreflect::Value, fd: protoreflect::FieldDescriptor) -> Error {
    let kind = fd.kind()
    when kind is {
        protoreflect::BOOL_KIND => {
            e.write_bool(val.bool())
        }
        protoreflect::STRING_KIND => {
            let s = val.string()
            if not e.opts.allow_invalid_utf8 and strs::enforce_utf8(fd) and not utf8::valid_string(s) {
                return errors::invalid_utf8((fd.full_name() as string))
            }
            e.write_string(s)
        }
        protoreflect::INT32_KIND | protoreflect::INT64_KIND | protoreflect::SINT32_KIND | protoreflect::SINT64_KIND | protoreflect::SFIXED32_KIND | protoreflect::SFIXED64_KIND => {
            e.write_int(val.int())
        }
        protoreflect::UINT32_KIND | protoreflect::UINT64_KIND | protoreflect::FIXED32_KIND | protoreflect::FIXED64_KIND => {
            e.write_uint(val.uint())
        }
        protoreflect::FLOAT_KIND => {
            e.write_float(val.float(), 32)
        }
        protoreflect::DOUBLE_KIND => {
            e.write_float(val.float(), 64)
        }
        protoreflect::BYTES_KIND => {
            e.write_string((val.bytes() as string))
        }
        protoreflect::ENUM_KIND => {
            let num = val.enum()
            {
                let desc = fd.enum().values().by_number(num)
                if desc != nil {
                    e.write_literal((desc.name() as string))
                } else {
                    e.write_int((num as int64))
                }
            }
        }
        protoreflect::MESSAGE_KIND | protoreflect::GROUP_KIND => {
            return e.marshal_message(val.message(), true)
        }
        _ => {
            panic(fmt::sprintf("%v has unknown kind: %v", fd.full_name(), kind))
        }
    }
    return nil
}

// marshalList marshals the given protoreflect.List as multiple name-value fields.
function (e: Encoder).marshal_list(name: string, list: protoreflect::List, fd: protoreflect::FieldDescriptor) -> Error {
    let size = list.len()
    {
        let mutable i = 0
        while i < size {
            e.write_name(name)
            {
                let err = e.marshal_singular(list.get(i), fd)
                if err != nil {
                    return err
                }
            }
            i += 1
        }
    }
    return nil
}

// marshalMap marshals the given protoreflect.Map as multiple name-value fields.
function (e: Encoder).marshal_map(name: string, mmap: protoreflect::Map, fd: protoreflect::FieldDescriptor) -> Error {
    let mutable err: Error = nil
    order::range_entries(mmap, order::generic_key_order, function(key: protoreflect::MapKey, val: protoreflect::Value) -> boolean {
        e.write_name(name)
        e.start_message()
        defer e.end_message()
        e.write_name((genid::MAP_ENTRY_KEY_FIELD_NAME as string))
        err = e.marshal_singular(key.value(), fd.map_key())
        if err != nil {
            return false
        }
        e.write_name((genid::MAP_ENTRY_VALUE_FIELD_NAME as string))
        err = e.marshal_singular(val, fd.map_value())
        if err != nil {
            return false
        }
        return true
    })
    return err
}

// marshalUnknown parses the given []byte and marshals fields out.
// This function assumes proper encoding in the given []byte.
function (e: Encoder).marshal_unknown(mutable b: [byte]) {
    const DEC = 10
    const HEX = 16
    while b.length() > 0 {
        let (num, wtype, mutable n) = protowire::consume_tag(b)
        b = b[n..]
        e.write_name(strconv::format_int((num as int64), DEC))
        when wtype is {
            protowire::VARINT_TYPE => {
                let mutable v: uint64 = 0
                (v, n) = protowire::consume_varint(b)
                e.write_uint(v)
            }
            protowire::FIXED32_TYPE => {
                let mutable v_1: uint32 = 0
                (v_1, n) = protowire::consume_fixed32(b)
                e.write_literal("0x" + strconv::format_uint((v_1 as uint64), HEX))
            }
            protowire::FIXED64_TYPE => {
                let mutable v_2: uint64 = 0
                (v_2, n) = protowire::consume_fixed64(b)
                e.write_literal("0x" + strconv::format_uint(v_2, HEX))
            }
            protowire::BYTES_TYPE => {
                let mutable v_3: [byte] = nil
                (v_3, n) = protowire::consume_bytes(b)
                e.write_string((v_3 as string))
            }
            protowire::START_GROUP_TYPE => {
                e.start_message()
                let mutable v_4: [byte] = nil
                (v_4, n) = protowire::consume_group(num, b)
                e.marshal_unknown(v_4)
                e.end_message()
            }
            _ => {
                panic(fmt::sprintf("prototext: error parsing unknown field wire type: %v", wtype))
            }
        }
        b = b[n..]
    }
}

// marshalAny marshals the given google.protobuf.Any message in expanded form.
// It returns true if it was able to marshal, else false.
function (e: Encoder).marshal_any(any_1: protoreflect::Message) -> boolean {
    let fds = any_1.descriptor().fields()
    let fd_type = fds.by_number(genid::ANY_TYPE_URL_FIELD_NUMBER)
    let type_url = any_1.get(fd_type).string()
    let (mt, mutable err) = e.opts.resolver.find_message_by_url(type_url)
    if err != nil {
        return false
    }
    let m = mt.new().interface()
    let fd_value = fds.by_number(genid::ANY_VALUE_FIELD_NUMBER)
    let value = any_1.get(fd_value)
    err = proto::UnmarshalOptions { allow_partial: true, resolver: e.opts.resolver }.unmarshal(value.bytes(), m)
    if err != nil {
        return false
    }
    let pos = e.snapshot()
    e.write_name("[" + type_url + "]")
    err = e.marshal_message(m.proto_reflect(), true)
    if err != nil {
        e.reset(pos)
        return false
    }
    return true
}
