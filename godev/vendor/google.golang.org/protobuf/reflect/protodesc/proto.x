// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module protodesc

import fmt
import strings
import "google.golang.org/protobuf/internal/encoding/defval"
import "google.golang.org/protobuf/internal/strs"
import "google.golang.org/protobuf/proto"
import "google.golang.org/protobuf/reflect/protoreflect"
import "google.golang.org/protobuf/types/descriptorpb"

// ToFileDescriptorProto copies a [protoreflect.FileDescriptor] into a
// google.protobuf.FileDescriptorProto message.
export function to_file_descriptor_proto(file: protoreflect::FileDescriptor) -> &descriptorpb::FileDescriptorProto {
    let mutable p = &descriptorpb::FileDescriptorProto { name: proto::string_val(file.path()), options: assert_as<&descriptorpb::FileOptions>(proto::clone(file.options())) }
    if file.package() != "" {
        p.package = proto::string_val((file.package() as string))
    }
    {
        let (mutable i, imports) = (0, file.imports())
        while i < imports.len() {
            let imp = imports.get(i)
            p.dependency = p.dependency.appending(imp.path())
            if imp.is_public {
                p.public_dependency = p.public_dependency.appending((i as int32))
            }
            i += 1
        }
    }
    {
        let (mutable i_1, locs) = (0, file.source_locations())
        while i_1 < locs.len() {
            let loc = locs.get(i_1)
            let mutable l = &descriptorpb::SourceCodeInfo_Location {}
            l.path = l.path.extend(loc.path)
            if loc.start_line == loc.end_line {
                l.span = ([int32]) { (loc.start_line as int32), (loc.start_column as int32), (loc.end_column as int32) }
            } else {
                l.span = ([int32]) { (loc.start_line as int32), (loc.start_column as int32), (loc.end_line as int32), (loc.end_column as int32) }
            }
            l.leading_detached_comments = (nil as [string]).extend(loc.leading_detached_comments)
            if loc.leading_comments != "" {
                l.leading_comments = proto::string_val(loc.leading_comments)
            }
            if loc.trailing_comments != "" {
                l.trailing_comments = proto::string_val(loc.trailing_comments)
            }
            if p.source_code_info == nil {
                p.source_code_info = &descriptorpb::SourceCodeInfo {}
            }
            p.source_code_info.location = p.source_code_info.location.appending(l)
            i_1 += 1
        }
    }
    {
        let (mutable i_2, messages) = (0, file.messages())
        while i_2 < messages.len() {
            p.message_type = p.message_type.appending(to_descriptor_proto(messages.get(i_2)))
            i_2 += 1
        }
    }
    {
        let (mutable i_3, enums) = (0, file.enums())
        while i_3 < enums.len() {
            p.enum_type = p.enum_type.appending(to_enum_descriptor_proto(enums.get(i_3)))
            i_3 += 1
        }
    }
    {
        let (mutable i_4, services) = (0, file.services())
        while i_4 < services.len() {
            p.service = p.service.appending(to_service_descriptor_proto(services.get(i_4)))
            i_4 += 1
        }
    }
    {
        let (mutable i_5, exts) = (0, file.extensions())
        while i_5 < exts.len() {
            p.extension = p.extension.appending(to_field_descriptor_proto(exts.get(i_5)))
            i_5 += 1
        }
    }
    {
        let syntax = file.syntax()
        if (syntax != protoreflect::PROTO2) and syntax.is_valid() {
            p.syntax = proto::string_val(file.syntax().string())
        }
    }
    let mutable desc = file
    {
        let (file_import_desc, ok) = try_as<protoreflect::FileImport>(file)
        if ok {
            desc = file_import_desc.FileDescriptor
        }
    }
    if file.syntax() == protoreflect::EDITIONS {
        {
            let (editions_interface, ok_1) = try_as<interface { function edition() -> int32 }>(desc)
            if ok_1 {
                p.edition = (editions_interface.edition() as descriptorpb::Edition).enum()
            }
        }
    }
    interface HasOptionImports {
        function option_imports() -> protoreflect::FileImports
    }
    {
        let (opts, ok_2) = try_as<HasOptionImports>(desc)
        if ok_2 {
            {
                let option_imports = opts.option_imports()
                if option_imports.len() > 0 {
                    let mutable option_deps = ([string])::with_length(option_imports.len())
                    for i_6 in 0..<option_imports.len() {
                        option_deps[i_6] = option_imports.get(i_6).path()
                    }
                    p.option_dependency = option_deps
                }
            }
        }
    }
    return p
}

// ToDescriptorProto copies a [protoreflect.MessageDescriptor] into a
// google.protobuf.DescriptorProto message.
export function to_descriptor_proto(message: protoreflect::MessageDescriptor) -> &descriptorpb::DescriptorProto {
    let mutable p = &descriptorpb::DescriptorProto { name: proto::string_val((message.name() as string)), options: assert_as<&descriptorpb::MessageOptions>(proto::clone(message.options())) }
    {
        let (mutable i, fields) = (0, message.fields())
        while i < fields.len() {
            p.field = p.field.appending(to_field_descriptor_proto(fields.get(i)))
            i += 1
        }
    }
    {
        let (mutable i_1, exts) = (0, message.extensions())
        while i_1 < exts.len() {
            p.extension = p.extension.appending(to_field_descriptor_proto(exts.get(i_1)))
            i_1 += 1
        }
    }
    {
        let (mutable i_2, messages) = (0, message.messages())
        while i_2 < messages.len() {
            p.nested_type = p.nested_type.appending(to_descriptor_proto(messages.get(i_2)))
            i_2 += 1
        }
    }
    {
        let (mutable i_3, enums) = (0, message.enums())
        while i_3 < enums.len() {
            p.enum_type = p.enum_type.appending(to_enum_descriptor_proto(enums.get(i_3)))
            i_3 += 1
        }
    }
    {
        let (mutable i_4, xranges) = (0, message.extension_ranges())
        while i_4 < xranges.len() {
            let xrange = xranges.get(i_4)
            p.extension_range = p.extension_range.appending(&descriptorpb::DescriptorProto_ExtensionRange { start: proto::int32_val((xrange[0] as int32)), end: proto::int32_val((xrange[1] as int32)), options: assert_as<&descriptorpb::ExtensionRangeOptions>(proto::clone(message.extension_range_options(i_4))) })
            i_4 += 1
        }
    }
    {
        let (mutable i_5, oneofs) = (0, message.oneofs())
        while i_5 < oneofs.len() {
            p.oneof_decl = p.oneof_decl.appending(to_oneof_descriptor_proto(oneofs.get(i_5)))
            i_5 += 1
        }
    }
    {
        let (mutable i_6, ranges) = (0, message.reserved_ranges())
        while i_6 < ranges.len() {
            let rrange = ranges.get(i_6)
            p.reserved_range = p.reserved_range.appending(&descriptorpb::DescriptorProto_ReservedRange { start: proto::int32_val((rrange[0] as int32)), end: proto::int32_val((rrange[1] as int32)) })
            i_6 += 1
        }
    }
    {
        let (mutable i_7, names) = (0, message.reserved_names())
        while i_7 < names.len() {
            p.reserved_name = p.reserved_name.appending((names.get(i_7) as string))
            i_7 += 1
        }
    }
    interface HasVisibility {
        function visibility() -> int32
    }
    {
        let (vis, ok) = try_as<HasVisibility>(message)
        if ok {
            {
                let visibility = vis.visibility()
                if visibility > 0 {
                    p.visibility = (visibility as descriptorpb::SymbolVisibility).enum()
                }
            }
        }
    }
    return p
}

// ToFieldDescriptorProto copies a [protoreflect.FieldDescriptor] into a
// google.protobuf.FieldDescriptorProto message.
export function to_field_descriptor_proto(field: protoreflect::FieldDescriptor) -> &descriptorpb::FieldDescriptorProto {
    let mutable p = &descriptorpb::FieldDescriptorProto { name: proto::string_val((field.name() as string)), number: proto::int32_val((field.number() as int32)), label: (field.cardinality() as descriptorpb::FieldDescriptorProto_Label).enum(), options: assert_as<&descriptorpb::FieldOptions>(proto::clone(field.options())) }
    if field.is_extension() {
        p.extendee = full_name_of(field.containing_message())
    }
    if field.kind().is_valid() {
        p.type = (field.kind() as descriptorpb::FieldDescriptorProto_Type).enum()
    }
    if field.enum() != nil {
        p.type_name = full_name_of(field.enum())
    }
    if field.message() != nil {
        p.type_name = full_name_of(field.message())
    }
    if field.has_json_name() {
        if field.is_extension() {
            p.json_name = proto::string_val(strs::json_camel_case((field.name() as string)))
        } else {
            p.json_name = proto::string_val(field.json_name())
        }
    }
    if (field.syntax() == protoreflect::PROTO3) and field.has_optional_keyword() {
        p.proto3_optional = proto::bool_val(true)
    }
    if field.syntax() == protoreflect::EDITIONS {
        if p.get_type() == descriptorpb::FIELD_DESCRIPTOR_PROTO_TYPE_GROUP {
            p.type = descriptorpb::FIELD_DESCRIPTOR_PROTO_TYPE_MESSAGE.enum()
        }
        if p.get_label() == descriptorpb::FIELD_DESCRIPTOR_PROTO_LABEL_REQUIRED {
            p.label = descriptorpb::FIELD_DESCRIPTOR_PROTO_LABEL_OPTIONAL.enum()
        }
    }
    if field.has_default() {
        let (mutable def, err) = defval::marshal(field.default(), field.default_enum_value(), field.kind(), defval::DESCRIPTOR)
        if (err != nil) and (field.default_enum_value() != nil) {
            def = (field.default_enum_value().name() as string)
        } else if err != nil {
            panic(fmt::sprintf("%v: %v", field.full_name(), err))
        }
        p.default_value = proto::string_val(def)
    }
    {
        let oneof = field.containing_oneof()
        if oneof != nil {
            p.oneof_index = proto::int32_val((oneof.index() as int32))
        }
    }
    return p
}

// ToOneofDescriptorProto copies a [protoreflect.OneofDescriptor] into a
// google.protobuf.OneofDescriptorProto message.
export function to_oneof_descriptor_proto(oneof: protoreflect::OneofDescriptor) -> &descriptorpb::OneofDescriptorProto {
    return &descriptorpb::OneofDescriptorProto { name: proto::string_val((oneof.name() as string)), options: assert_as<&descriptorpb::OneofOptions>(proto::clone(oneof.options())) }
}

// ToEnumDescriptorProto copies a [protoreflect.EnumDescriptor] into a
// google.protobuf.EnumDescriptorProto message.
export function to_enum_descriptor_proto(enum: protoreflect::EnumDescriptor) -> &descriptorpb::EnumDescriptorProto {
    let mutable p = &descriptorpb::EnumDescriptorProto { name: proto::string_val((enum.name() as string)), options: assert_as<&descriptorpb::EnumOptions>(proto::clone(enum.options())) }
    {
        let (mutable i, values) = (0, enum.values())
        while i < values.len() {
            p.value = p.value.appending(to_enum_value_descriptor_proto(values.get(i)))
            i += 1
        }
    }
    {
        let (mutable i_1, ranges) = (0, enum.reserved_ranges())
        while i_1 < ranges.len() {
            let rrange = ranges.get(i_1)
            p.reserved_range = p.reserved_range.appending(&descriptorpb::EnumDescriptorProto_EnumReservedRange { start: proto::int32_val((rrange[0] as int32)), end: proto::int32_val((rrange[1] as int32)) })
            i_1 += 1
        }
    }
    {
        let (mutable i_2, names) = (0, enum.reserved_names())
        while i_2 < names.len() {
            p.reserved_name = p.reserved_name.appending((names.get(i_2) as string))
            i_2 += 1
        }
    }
    interface HasVisibility {
        function visibility() -> int32
    }
    {
        let (vis, ok) = try_as<HasVisibility>(enum)
        if ok {
            {
                let visibility = vis.visibility()
                if visibility > 0 {
                    p.visibility = (visibility as descriptorpb::SymbolVisibility).enum()
                }
            }
        }
    }
    return p
}

// ToEnumValueDescriptorProto copies a [protoreflect.EnumValueDescriptor] into a
// google.protobuf.EnumValueDescriptorProto message.
export function to_enum_value_descriptor_proto(value: protoreflect::EnumValueDescriptor) -> &descriptorpb::EnumValueDescriptorProto {
    return &descriptorpb::EnumValueDescriptorProto { name: proto::string_val((value.name() as string)), number: proto::int32_val((value.number() as int32)), options: assert_as<&descriptorpb::EnumValueOptions>(proto::clone(value.options())) }
}

// ToServiceDescriptorProto copies a [protoreflect.ServiceDescriptor] into a
// google.protobuf.ServiceDescriptorProto message.
export function to_service_descriptor_proto(service: protoreflect::ServiceDescriptor) -> &descriptorpb::ServiceDescriptorProto {
    let mutable p = &descriptorpb::ServiceDescriptorProto { name: proto::string_val((service.name() as string)), options: assert_as<&descriptorpb::ServiceOptions>(proto::clone(service.options())) }
    {
        let (mutable i, methods) = (0, service.methods())
        while i < methods.len() {
            p.method = p.method.appending(to_method_descriptor_proto(methods.get(i)))
            i += 1
        }
    }
    return p
}

// ToMethodDescriptorProto copies a [protoreflect.MethodDescriptor] into a
// google.protobuf.MethodDescriptorProto message.
export function to_method_descriptor_proto(method: protoreflect::MethodDescriptor) -> &descriptorpb::MethodDescriptorProto {
    let mutable p = &descriptorpb::MethodDescriptorProto { name: proto::string_val((method.name() as string)), input_type: full_name_of(method.input()), output_type: full_name_of(method.output()), options: assert_as<&descriptorpb::MethodOptions>(proto::clone(method.options())) }
    if method.is_streaming_client() {
        p.client_streaming = proto::bool_val(true)
    }
    if method.is_streaming_server() {
        p.server_streaming = proto::bool_val(true)
    }
    return p
}

function full_name_of(d: protoreflect::Descriptor) -> &string {
    if d == nil {
        return nil
    }
    if strings::has_prefix((d.full_name() as string), UNKNOWN_PREFIX) {
        return proto::string_val((d.full_name()[UNKNOWN_PREFIX.length()..] as string))
    }
    return proto::string_val("." + (d.full_name() as string))
}
