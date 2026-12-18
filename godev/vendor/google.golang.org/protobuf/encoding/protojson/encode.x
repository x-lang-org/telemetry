// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module protojson

import encoding.base64
import fmt
import "google.golang.org/protobuf/internal/encoding/json"
import "google.golang.org/protobuf/internal/encoding/messageset"
import "google.golang.org/protobuf/internal/errors"
import "google.golang.org/protobuf/internal/filedesc"
import "google.golang.org/protobuf/internal/flags"
import "google.golang.org/protobuf/internal/genid"
import "google.golang.org/protobuf/internal/order"
import "google.golang.org/protobuf/internal/pragma"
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

// Marshal writes the given [proto.Message] in JSON format using default options.
// Do not depend on the output being stable. Its output will change across
// different builds of your program, even when using the same version of the
// protobuf module.
export function marshal(m: proto::Message) -> ([byte], Error) {
    return MarshalOptions {}.marshal(m)
}

// MarshalOptions is a configurable JSON format marshaler.
export struct MarshalOptions {
    export pragma::NoUnkeyedLiterals,
    export multiline: boolean `json:"Multiline" xml:"Multiline,xdefault"`,
    export indent: string `json:"Indent" xml:"Indent,xdefault"`,
    export allow_partial: boolean `json:"AllowPartial" xml:"AllowPartial,xdefault"`,
    export use_proto_names: boolean `json:"UseProtoNames" xml:"UseProtoNames,xdefault"`,
    export use_enum_numbers: boolean `json:"UseEnumNumbers" xml:"UseEnumNumbers,xdefault"`,
    export emit_unpopulated: boolean `json:"EmitUnpopulated" xml:"EmitUnpopulated,xdefault"`,
    export emit_default_values: boolean `json:"EmitDefaultValues" xml:"EmitDefaultValues,xdefault"`,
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
    o.allow_partial = true
    let (b, _) = o.marshal(m)
    return (b as string)
}

// Marshal marshals the given [proto.Message] in the JSON format using options in
// Do not depend on the output being stable. Its output will change across
// different builds of your program, even when using the same version of the
// protobuf module.
export function (o: MarshalOptions).marshal(m: proto::Message) -> ([byte], Error) {
    return o.marshal_1(nil, m)
}

// MarshalAppend appends the JSON format encoding of m to b,
// returning the result.
export function (o: MarshalOptions).marshal_append(b: [byte], m: proto::Message) -> ([byte], Error) {
    return o.marshal_1(b, m)
}

// marshal is a centralized function that all marshal operations go through.
// For profiling purposes, avoid changing the name of this function or
// introducing other code paths for marshal that do not go through this.
function (mutable o: MarshalOptions).marshal_1(b: [byte], m: proto::Message) -> ([byte], Error) {
    if o.multiline and (o.indent == "") {
        o.indent = DEFAULT_INDENT
    }
    if o.resolver == nil {
        o.resolver = protoregistry::global_types
    }
    let (internal_enc, err) = json::new_encoder(b, o.indent)
    if err != nil {
        return (nil, err)
    }
    if m == nil {
        return (b.appending_all(['{', '}']), nil)
    }
    let enc = Encoder { Encoder: internal_enc, opts: o }
    {
        let err_1 = enc.marshal_message(m.proto_reflect(), "")
        if err_1 != nil {
            return (nil, err_1)
        }
    }
    if o.allow_partial {
        return (enc.bytes(), nil)
    }
    return (enc.bytes(), proto::check_initialized(m))
}

struct Encoder {
    export &json::Encoder,
    opts: MarshalOptions,
}

// typeFieldDesc is a synthetic field descriptor used for the "@type" field.
let type_field_desc = function() -> protoreflect::FieldDescriptor {
    let mutable fd: filedesc::Field = filedesc::Field {}
    fd.l0.full_name = "@type"
    fd.l0.index = -1
    fd.l1.cardinality = protoreflect::OPTIONAL
    fd.l1.kind = protoreflect::STRING_KIND
    return &fd
}()

// typeURLFieldRanger wraps a protoreflect.Message and modifies its Range method
// to additionally iterate over a synthetic field for the type URL.
struct TypeURLFieldRanger {
    export order::FieldRanger,
    type_url: string,
}

export function (m: TypeURLFieldRanger).range(f: (protoreflect::FieldDescriptor, protoreflect::Value) -> boolean) {
    if not f(type_field_desc, protoreflect::value_of_string(m.type_url)) {
        return
    }
    m.FieldRanger.range(f)
}

// unpopulatedFieldRanger wraps a protoreflect.Message and modifies its Range
// method to additionally iterate over unpopulated fields.
struct UnpopulatedFieldRanger {
    export protoreflect::Message,
    skip_null: boolean,
}

export function (m: UnpopulatedFieldRanger).range(f: (protoreflect::FieldDescriptor, protoreflect::Value) -> boolean) {
    let fds = m.descriptor().fields()
    {
        let mutable i = 0
        while i < fds.len() {
            let fd = fds.get(i)
            if m.has(fd) or (fd.containing_oneof() != nil) {
                i += 1
                continue
            }
            let mutable v = m.get(fd)
            if fd.has_presence() {
                if m.skip_null {
                    i += 1
                    continue
                }
                v = protoreflect::Value {}
            }
            if not f(fd, v) {
                return
            }
            i += 1
        }
    }
    m.Message.range(f)
}

// marshalMessage marshals the fields in the given protoreflect.Message.
// If the typeURL is non-empty, then a synthetic "@type" field is injected
// containing the URL as the value.
function (e: Encoder).marshal_message(m: protoreflect::Message, type_url: string) -> Error {
    if not flags::PROTO_LEGACY and messageset::is_message_set(m.descriptor()) {
        return errors::new("no support for proto1 MessageSets")
    }
    {
        let marshal_1 = well_known_type_marshaler(m.descriptor().full_name())
        if marshal_1 != nil {
            return marshal_1(e, m)
        }
    }
    e.start_object()
    defer e.end_object()
    let mutable fields: order::FieldRanger = m
    when {
        e.opts.emit_unpopulated => {
            fields = UnpopulatedFieldRanger { Message: m, skip_null: false }
        }
        e.opts.emit_default_values => {
            fields = UnpopulatedFieldRanger { Message: m, skip_null: true }
        }
    }
    if type_url != "" {
        fields = TypeURLFieldRanger { FieldRanger: fields, type_url: type_url }
    }
    let mutable err: Error = nil
    order::range_fields(fields, order::index_name_field_order, function(fd: protoreflect::FieldDescriptor, v: protoreflect::Value) -> boolean {
        let mutable name = fd.json_name()
        if e.opts.use_proto_names {
            name = fd.text_name()
        }
        {
            err = e.write_name(name)
            if err != nil {
                return false
            }
        }
        {
            err = e.marshal_value(v, fd)
            if err != nil {
                return false
            }
        }
        return true
    })
    return err
}

// marshalValue marshals the given protoreflect.Value.
function (e: Encoder).marshal_value(val: protoreflect::Value, fd: protoreflect::FieldDescriptor) -> Error {
    when {
        fd.is_list() => {
            return e.marshal_list(val.list(), fd)
        }
        fd.is_map() => {
            return e.marshal_map(val.map(), fd)
        }
        _ => {
            return e.marshal_singular(val, fd)
        }
    }
}

// marshalSingular marshals the given non-repeated field value. This includes
// all scalar types, enums, messages, and groups.
function (e: Encoder).marshal_singular(val: protoreflect::Value, fd: protoreflect::FieldDescriptor) -> Error {
    if not val.is_valid() {
        e.write_null()
        return nil
    }
    {
        let kind = fd.kind()
        when kind is {
            protoreflect::BOOL_KIND => {
                e.write_bool(val.bool())
            }
            protoreflect::STRING_KIND => {
                if e.write_string(val.string()) != nil {
                    return errors::invalid_utf8((fd.full_name() as string))
                }
            }
            protoreflect::INT32_KIND | protoreflect::SINT32_KIND | protoreflect::SFIXED32_KIND => {
                e.write_int(val.int())
            }
            protoreflect::UINT32_KIND | protoreflect::FIXED32_KIND => {
                e.write_uint(val.uint())
            }
            protoreflect::INT64_KIND | protoreflect::SINT64_KIND | protoreflect::UINT64_KIND | protoreflect::SFIXED64_KIND | protoreflect::FIXED64_KIND => {
                e.write_string(val.string())
            }
            protoreflect::FLOAT_KIND => {
                e.write_float(val.float(), 32)
            }
            protoreflect::DOUBLE_KIND => {
                e.write_float(val.float(), 64)
            }
            protoreflect::BYTES_KIND => {
                e.write_string(base64::std_encoding.encode_to_string(val.bytes()))
            }
            protoreflect::ENUM_KIND => {
                if fd.enum().full_name() == genid::NULL_VALUE_ENUM_FULLNAME {
                    e.write_null()
                } else {
                    let desc = fd.enum().values().by_number(val.enum())
                    if e.opts.use_enum_numbers or (desc == nil) {
                        e.write_int((val.enum() as int64))
                    } else {
                        e.write_string((desc.name() as string))
                    }
                }
            }
            protoreflect::MESSAGE_KIND | protoreflect::GROUP_KIND => {
                {
                    let err = e.marshal_message(val.message(), "")
                    if err != nil {
                        return err
                    }
                }
            }
            _ => {
                panic(fmt::sprintf("%v has unknown kind: %v", fd.full_name(), kind))
            }
        }
    }
    return nil
}

// marshalList marshals the given protoreflect.List.
function (e: Encoder).marshal_list(list: protoreflect::List, fd: protoreflect::FieldDescriptor) -> Error {
    e.start_array()
    defer e.end_array()
    {
        let mutable i = 0
        while i < list.len() {
            let item = list.get(i)
            {
                let err = e.marshal_singular(item, fd)
                if err != nil {
                    return err
                }
            }
            i += 1
        }
    }
    return nil
}

// marshalMap marshals given protoreflect.Map.
function (e: Encoder).marshal_map(mmap: protoreflect::Map, fd: protoreflect::FieldDescriptor) -> Error {
    e.start_object()
    defer e.end_object()
    let mutable err: Error = nil
    order::range_entries(mmap, order::generic_key_order, function(k: protoreflect::MapKey, v: protoreflect::Value) -> boolean {
        {
            err = e.write_name(k.string())
            if err != nil {
                return false
            }
        }
        {
            err = e.marshal_singular(v, fd.map_value())
            if err != nil {
                return false
            }
        }
        return true
    })
    return err
}
