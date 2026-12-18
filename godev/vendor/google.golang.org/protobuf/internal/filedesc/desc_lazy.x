// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module filedesc

import reflect
import sync
import "google.golang.org/protobuf/encoding/protowire"
import "google.golang.org/protobuf/internal/descopts"
import "google.golang.org/protobuf/internal/genid"
import "google.golang.org/protobuf/internal/strs"
import "google.golang.org/protobuf/proto"
import "google.golang.org/protobuf/reflect/protoreflect"

function (fd: &File).lazy_raw_init() {
    fd.unmarshal_full(fd.builder.raw_descriptor)
    fd.resolve_messages()
    fd.resolve_extensions()
    fd.resolve_services()
}

function (file: &File).resolve_messages() {
    let mutable dep_idx: int32 = 0
    for i in 0..<file.all_messages.length() {
        let md = &file.all_messages[i]
        for j in 0..<md.l2.fields.list.length() {
            let mutable fd = &md.l2.fields.list[j]
            when fd.l1.kind is {
                protoreflect::ENUM_KIND => {
                    fd.l1.enum = file.resolve_enum_dependency(fd.l1.enum, LIST_FIELD_DEPS, dep_idx)
                    dep_idx += 1
                }
                protoreflect::MESSAGE_KIND | protoreflect::GROUP_KIND => {
                    fd.l1.message = file.resolve_message_dependency(fd.l1.message, LIST_FIELD_DEPS, dep_idx)
                    dep_idx += 1
                    if (fd.l1.kind == protoreflect::GROUP_KIND) and (fd.is_map() or fd.is_map_entry()) {
                        fd.l1.kind = protoreflect::MESSAGE_KIND
                    }
                }
            }
            {
                let v = fd.l1.default.val
                if v.is_valid() {
                    fd.l1.default = unmarshal_default(v.bytes(), fd.l1.kind, file, fd.l1.enum)
                }
            }
        }
    }
}

function (file: &File).resolve_extensions() {
    let mutable dep_idx: int32 = 0
    for i in 0..<file.all_extensions.length() {
        let mutable xd = &file.all_extensions[i]
        when xd.l1.kind is {
            protoreflect::ENUM_KIND => {
                xd.l2.enum = file.resolve_enum_dependency(xd.l2.enum, LIST_EXT_DEPS, dep_idx)
                dep_idx += 1
            }
            protoreflect::MESSAGE_KIND | protoreflect::GROUP_KIND => {
                xd.l2.message = file.resolve_message_dependency(xd.l2.message, LIST_EXT_DEPS, dep_idx)
                dep_idx += 1
            }
        }
        {
            let v = xd.l2.default.val
            if v.is_valid() {
                xd.l2.default = unmarshal_default(v.bytes(), xd.l1.kind, file, xd.l2.enum)
            }
        }
    }
}

function (file: &File).resolve_services() {
    let mutable dep_idx: int32 = 0
    for i in 0..<file.all_services.length() {
        let sd = &file.all_services[i]
        for j in 0..<sd.l2.methods.list.length() {
            let mutable md = &sd.l2.methods.list[j]
            md.l1.input = file.resolve_message_dependency(md.l1.input, LIST_METH_IN_DEPS, dep_idx)
            md.l1.output = file.resolve_message_dependency(md.l1.output, LIST_METH_OUT_DEPS, dep_idx)
            dep_idx += 1
        }
    }
}

function (file: &File).resolve_enum_dependency(ed: protoreflect::EnumDescriptor, i: int32, j: int32) -> protoreflect::EnumDescriptor {
    let r = file.builder.file_registry
    {
        let (r_1, ok) = try_as<ResolverByIndex>(r)
        if ok {
            {
                let ed2 = r_1.find_enum_by_index(i, j, file.all_enums, file.all_messages)
                if ed2 != nil {
                    return ed2
                }
            }
        }
    }
    for i_1 in 0..<file.all_enums.length() {
        {
            let ed2_1 = &file.all_enums[i_1]
            if ed2_1.l0.full_name == ed.full_name() {
                return ed2_1
            }
        }
    }
    {
        let (d, _) = r.find_descriptor_by_name(ed.full_name())
        if d != nil {
            return assert_as<protoreflect::EnumDescriptor>(d)
        }
    }
    return ed
}

function (file: &File).resolve_message_dependency(md: protoreflect::MessageDescriptor, i: int32, j: int32) -> protoreflect::MessageDescriptor {
    let r = file.builder.file_registry
    {
        let (r_1, ok) = try_as<ResolverByIndex>(r)
        if ok {
            {
                let md2 = r_1.find_message_by_index(i, j, file.all_enums, file.all_messages)
                if md2 != nil {
                    return md2
                }
            }
        }
    }
    for i_1 in 0..<file.all_messages.length() {
        {
            let md2_1 = &file.all_messages[i_1]
            if md2_1.l0.full_name == md.full_name() {
                return md2_1
            }
        }
    }
    {
        let (d, _) = r.find_descriptor_by_name(md.full_name())
        if d != nil {
            return assert_as<protoreflect::MessageDescriptor>(d)
        }
    }
    return md
}

function (mutable fd: &File).unmarshal_full(mutable b: [byte]) {
    let sb = get_builder()
    defer put_builder(sb)
    let mutable enum_idx: integer = 0
    let mutable message_idx: integer = 0
    let mutable extension_idx: integer = 0
    let mutable service_idx: integer = 0
    let mutable raw_options: [byte] = nil
    let mutable option_imports: [string] = nil
    fd.l2 = &FileL2 {}
    while b.length() > 0 {
        let (num, typ, n) = protowire::consume_tag(b)
        b = b[n..]
        when typ is {
            protowire::VARINT_TYPE => {
                let (v, m) = protowire::consume_varint(b)
                b = b[m..]
                when num is {
                    genid::FILE_DESCRIPTOR_PROTO_PUBLIC_DEPENDENCY_FIELD_NUMBER => {
                        fd.l2.imports[v].is_public = true
                    }
                }
            }
            protowire::BYTES_TYPE => {
                let (v_1, m_1) = protowire::consume_bytes(b)
                b = b[m_1..]
                when num is {
                    genid::FILE_DESCRIPTOR_PROTO_DEPENDENCY_FIELD_NUMBER => {
                        let path = sb.make_string(v_1)
                        let (mutable imp, _) = fd.builder.file_registry.find_file_by_path(path)
                        if imp == nil {
                            imp = (path as PlaceholderFile)
                        }
                        fd.l2.imports = fd.l2.imports.appending(protoreflect::FileImport { FileDescriptor: imp })
                    }
                    genid::FILE_DESCRIPTOR_PROTO_OPTION_DEPENDENCY_FIELD_NUMBER => {
                        option_imports = option_imports.appending(sb.make_string(v_1))
                    }
                    genid::FILE_DESCRIPTOR_PROTO_ENUM_TYPE_FIELD_NUMBER => {
                        fd.l1.enums.list[enum_idx].unmarshal_full(v_1, sb)
                        enum_idx += 1
                    }
                    genid::FILE_DESCRIPTOR_PROTO_MESSAGE_TYPE_FIELD_NUMBER => {
                        fd.l1.messages.list[message_idx].unmarshal_full(v_1, sb)
                        message_idx += 1
                    }
                    genid::FILE_DESCRIPTOR_PROTO_EXTENSION_FIELD_NUMBER => {
                        fd.l1.extensions.list[extension_idx].unmarshal_full(v_1, sb)
                        extension_idx += 1
                    }
                    genid::FILE_DESCRIPTOR_PROTO_SERVICE_FIELD_NUMBER => {
                        fd.l1.services.list[service_idx].unmarshal_full(v_1, sb)
                        service_idx += 1
                    }
                    genid::FILE_DESCRIPTOR_PROTO_OPTIONS_FIELD_NUMBER => {
                        raw_options = append_options(raw_options, v_1)
                    }
                }
            }
            _ => {
                let m_2 = protowire::consume_field_value(num, typ, b)
                b = b[m_2..]
            }
        }
    }
    fd.l2.options = fd.builder.options_unmarshaler(&descopts::file, raw_options)
    if option_imports.length() > 0 {
        let mutable imps: FileImports = nil
        let once: sync::Once = sync::Once {}
        fd.l2.option_imports = function() -> protoreflect::FileImports {
            once.do(function() {
                imps = make(FileImports, option_imports.length())
                for (i, path_1) in option_imports {
                    let (mutable imp_1, _) = fd.builder.file_registry.find_file_by_path(path_1)
                    if imp_1 == nil {
                        imp_1 = (path_1 as PlaceholderFile)
                    }
                    imps[i] = protoreflect::FileImport { FileDescriptor: imp_1 }
                }
            })
            return &imps
        }
    }
}

function (mutable ed: &Enum).unmarshal_full(mutable b: [byte], sb: &strs::Builder) {
    let mutable raw_values: [[byte]] = nil
    let mutable raw_options: [byte] = nil
    if not ed.l1.eager_values {
        ed.l2 = &EnumL2 {}
    }
    while b.length() > 0 {
        let (num, typ, n) = protowire::consume_tag(b)
        b = b[n..]
        when typ is {
            protowire::BYTES_TYPE => {
                let (v, m) = protowire::consume_bytes(b)
                b = b[m..]
                when num is {
                    genid::ENUM_DESCRIPTOR_PROTO_VALUE_FIELD_NUMBER => {
                        raw_values = raw_values.appending(v)
                    }
                    genid::ENUM_DESCRIPTOR_PROTO_RESERVED_NAME_FIELD_NUMBER => {
                        ed.l2.reserved_names.list = ed.l2.reserved_names.list.appending((sb.make_string(v) as protoreflect::Name))
                    }
                    genid::ENUM_DESCRIPTOR_PROTO_RESERVED_RANGE_FIELD_NUMBER => {
                        ed.l2.reserved_ranges.list = ed.l2.reserved_ranges.list.appending(unmarshal_enum_reserved_range(v))
                    }
                    genid::ENUM_DESCRIPTOR_PROTO_OPTIONS_FIELD_NUMBER => {
                        raw_options = append_options(raw_options, v)
                    }
                }
            }
            _ => {
                let m_1 = protowire::consume_field_value(num, typ, b)
                b = b[m_1..]
            }
        }
    }
    if not ed.l1.eager_values and (raw_values.length() > 0) {
        ed.l2.values.list = ([EnumValue])::with_length(raw_values.length())
        for (i, b_1) in raw_values {
            ed.l2.values.list[i].unmarshal_full(b_1, sb, ed.l0.parent_file, ed, i)
        }
    }
    ed.l2.options = ed.l0.parent_file.builder.options_unmarshaler(&descopts::enum, raw_options)
}

function unmarshal_enum_reserved_range(mutable b: [byte]) -> [protoreflect::EnumNumber; 2] {
    let mutable r: [protoreflect::EnumNumber; 2] = ([protoreflect::EnumNumber; 2])::zero()
    _ = r
    while b.length() > 0 {
        let (num, typ, n) = protowire::consume_tag(b)
        b = b[n..]
        when typ is {
            protowire::VARINT_TYPE => {
                let (v, m) = protowire::consume_varint(b)
                b = b[m..]
                when num is {
                    genid::ENUM_DESCRIPTOR_PROTO_ENUM_RESERVED_RANGE_START_FIELD_NUMBER => {
                        r[0] = (v as protoreflect::EnumNumber)
                    }
                    genid::ENUM_DESCRIPTOR_PROTO_ENUM_RESERVED_RANGE_END_FIELD_NUMBER => {
                        r[1] = (v as protoreflect::EnumNumber)
                    }
                }
            }
            _ => {
                let m_1 = protowire::consume_field_value(num, typ, b)
                b = b[m_1..]
            }
        }
    }
    return r
}

function (mutable vd: &EnumValue).unmarshal_full(mutable b: [byte], sb: &strs::Builder, pf: &File, pd: protoreflect::Descriptor, i: integer) {
    vd.l0.parent_file = pf
    vd.l0.parent = pd
    vd.l0.index = i
    let mutable raw_options: [byte] = nil
    while b.length() > 0 {
        let (num, typ, n) = protowire::consume_tag(b)
        b = b[n..]
        when typ is {
            protowire::VARINT_TYPE => {
                let (v, m) = protowire::consume_varint(b)
                b = b[m..]
                when num is {
                    genid::ENUM_VALUE_DESCRIPTOR_PROTO_NUMBER_FIELD_NUMBER => {
                        vd.l1.number = (v as protoreflect::EnumNumber)
                    }
                }
            }
            protowire::BYTES_TYPE => {
                let (v_1, m_1) = protowire::consume_bytes(b)
                b = b[m_1..]
                when num is {
                    genid::ENUM_VALUE_DESCRIPTOR_PROTO_NAME_FIELD_NUMBER => {
                        vd.l0.full_name = append_full_name(sb, pd.parent().full_name(), v_1)
                    }
                    genid::ENUM_VALUE_DESCRIPTOR_PROTO_OPTIONS_FIELD_NUMBER => {
                        raw_options = append_options(raw_options, v_1)
                    }
                }
            }
            _ => {
                let m_2 = protowire::consume_field_value(num, typ, b)
                b = b[m_2..]
            }
        }
    }
    vd.l1.options = pf.builder.options_unmarshaler(&descopts::enum_value, raw_options)
}

function (mutable md: &Message).unmarshal_full(mutable b: [byte], sb: &strs::Builder) {
    let mutable raw_fields: [[byte]] = nil
    let mutable raw_oneofs: [[byte]] = nil
    let mutable enum_idx: integer = 0
    let mutable message_idx: integer = 0
    let mutable extension_idx: integer = 0
    let mutable raw_options: [byte] = nil
    md.l2 = &MessageL2 {}
    while b.length() > 0 {
        let (num, typ, n) = protowire::consume_tag(b)
        b = b[n..]
        when typ is {
            protowire::BYTES_TYPE => {
                let (v, m) = protowire::consume_bytes(b)
                b = b[m..]
                when num is {
                    genid::DESCRIPTOR_PROTO_FIELD_FIELD_NUMBER => {
                        raw_fields = raw_fields.appending(v)
                    }
                    genid::DESCRIPTOR_PROTO_ONEOF_DECL_FIELD_NUMBER => {
                        raw_oneofs = raw_oneofs.appending(v)
                    }
                    genid::DESCRIPTOR_PROTO_RESERVED_NAME_FIELD_NUMBER => {
                        md.l2.reserved_names.list = md.l2.reserved_names.list.appending((sb.make_string(v) as protoreflect::Name))
                    }
                    genid::DESCRIPTOR_PROTO_RESERVED_RANGE_FIELD_NUMBER => {
                        md.l2.reserved_ranges.list = md.l2.reserved_ranges.list.appending(unmarshal_message_reserved_range(v))
                    }
                    genid::DESCRIPTOR_PROTO_EXTENSION_RANGE_FIELD_NUMBER => {
                        let (r, mutable raw_options_1) = unmarshal_message_extension_range(v)
                        let opts = md.l0.parent_file.builder.options_unmarshaler(&descopts::extension_range, raw_options_1)
                        md.l2.extension_ranges.list = md.l2.extension_ranges.list.appending(r)
                        md.l2.extension_range_options = md.l2.extension_range_options.appending(opts)
                    }
                    genid::DESCRIPTOR_PROTO_ENUM_TYPE_FIELD_NUMBER => {
                        md.l1.enums.list[enum_idx].unmarshal_full(v, sb)
                        enum_idx += 1
                    }
                    genid::DESCRIPTOR_PROTO_NESTED_TYPE_FIELD_NUMBER => {
                        md.l1.messages.list[message_idx].unmarshal_full(v, sb)
                        message_idx += 1
                    }
                    genid::DESCRIPTOR_PROTO_EXTENSION_FIELD_NUMBER => {
                        md.l1.extensions.list[extension_idx].unmarshal_full(v, sb)
                        extension_idx += 1
                    }
                    genid::DESCRIPTOR_PROTO_OPTIONS_FIELD_NUMBER => {
                        raw_options = append_options(raw_options, v)
                    }
                }
            }
            _ => {
                let m_1 = protowire::consume_field_value(num, typ, b)
                b = b[m_1..]
            }
        }
    }
    if (raw_fields.length() > 0) or (raw_oneofs.length() > 0) {
        md.l2.fields.list = ([Field])::with_length(raw_fields.length())
        md.l2.oneofs.list = ([Oneof])::with_length(raw_oneofs.length())
        for (i, b_1) in raw_fields {
            let fd = &md.l2.fields.list[i]
            fd.unmarshal_full(b_1, sb, md.l0.parent_file, md, i)
            if fd.l1.cardinality == protoreflect::REQUIRED {
                md.l2.required_numbers.list = md.l2.required_numbers.list.appending(fd.l1.number)
            }
        }
        for (i_1, b_2) in raw_oneofs {
            let od = &md.l2.oneofs.list[i_1]
            od.unmarshal_full(b_2, sb, md.l0.parent_file, md, i_1)
        }
    }
    md.l2.options = md.l0.parent_file.builder.options_unmarshaler(&descopts::message, raw_options)
}

function unmarshal_message_reserved_range(mutable b: [byte]) -> [protoreflect::FieldNumber; 2] {
    let mutable r: [protoreflect::FieldNumber; 2] = ([protoreflect::FieldNumber; 2])::zero()
    _ = r
    while b.length() > 0 {
        let (num, typ, n) = protowire::consume_tag(b)
        b = b[n..]
        when typ is {
            protowire::VARINT_TYPE => {
                let (v, m) = protowire::consume_varint(b)
                b = b[m..]
                when num is {
                    genid::DESCRIPTOR_PROTO_RESERVED_RANGE_START_FIELD_NUMBER => {
                        r[0] = (v as protoreflect::FieldNumber)
                    }
                    genid::DESCRIPTOR_PROTO_RESERVED_RANGE_END_FIELD_NUMBER => {
                        r[1] = (v as protoreflect::FieldNumber)
                    }
                }
            }
            _ => {
                let m_1 = protowire::consume_field_value(num, typ, b)
                b = b[m_1..]
            }
        }
    }
    return r
}

function unmarshal_message_extension_range(mutable b: [byte]) -> ([protoreflect::FieldNumber; 2], [byte]) {
    let mutable r: [protoreflect::FieldNumber; 2] = ([protoreflect::FieldNumber; 2])::zero()
    _ = r
    let mutable raw_options: [byte] = nil
    _ = raw_options
    while b.length() > 0 {
        let (num, typ, n) = protowire::consume_tag(b)
        b = b[n..]
        when typ is {
            protowire::VARINT_TYPE => {
                let (v, m) = protowire::consume_varint(b)
                b = b[m..]
                when num is {
                    genid::DESCRIPTOR_PROTO_EXTENSION_RANGE_START_FIELD_NUMBER => {
                        r[0] = (v as protoreflect::FieldNumber)
                    }
                    genid::DESCRIPTOR_PROTO_EXTENSION_RANGE_END_FIELD_NUMBER => {
                        r[1] = (v as protoreflect::FieldNumber)
                    }
                }
            }
            protowire::BYTES_TYPE => {
                let (v_1, m_1) = protowire::consume_bytes(b)
                b = b[m_1..]
                when num is {
                    genid::DESCRIPTOR_PROTO_EXTENSION_RANGE_OPTIONS_FIELD_NUMBER => {
                        raw_options = append_options(raw_options, v_1)
                    }
                }
            }
            _ => {
                let m_2 = protowire::consume_field_value(num, typ, b)
                b = b[m_2..]
            }
        }
    }
    return (r, raw_options)
}

function (mutable fd: &Field).unmarshal_full(mutable b: [byte], sb: &strs::Builder, pf: &File, pd: protoreflect::Descriptor, i: integer) {
    fd.l0.parent_file = pf
    fd.l0.parent = pd
    fd.l0.index = i
    fd.l1.edition_features = features_from_parent_desc(fd.parent())
    let mutable raw_type_name: [byte] = nil
    let mutable raw_options: [byte] = nil
    while b.length() > 0 {
        let (num, typ, n) = protowire::consume_tag(b)
        b = b[n..]
        when typ is {
            protowire::VARINT_TYPE => {
                let (v, m) = protowire::consume_varint(b)
                b = b[m..]
                when num is {
                    genid::FIELD_DESCRIPTOR_PROTO_NUMBER_FIELD_NUMBER => {
                        fd.l1.number = (v as protoreflect::FieldNumber)
                    }
                    genid::FIELD_DESCRIPTOR_PROTO_LABEL_FIELD_NUMBER => {
                        fd.l1.cardinality = (v as protoreflect::Cardinality)
                    }
                    genid::FIELD_DESCRIPTOR_PROTO_TYPE_FIELD_NUMBER => {
                        fd.l1.kind = (v as protoreflect::Kind)
                    }
                    genid::FIELD_DESCRIPTOR_PROTO_ONEOF_INDEX_FIELD_NUMBER => {
                        let mutable od = &assert_as<&Message>(pd).l2.oneofs.list[v]
                        od.l1.fields.list = od.l1.fields.list.appending(fd)
                        if fd.l1.containing_oneof != nil {
                            panic("oneof type already set")
                        }
                        fd.l1.containing_oneof = od
                    }
                    genid::FIELD_DESCRIPTOR_PROTO_PROTO3_OPTIONAL_FIELD_NUMBER => {
                        fd.l1.is_proto3_optional = protowire::decode_bool(v)
                    }
                }
            }
            protowire::BYTES_TYPE => {
                let (v_1, m_1) = protowire::consume_bytes(b)
                b = b[m_1..]
                when num is {
                    genid::FIELD_DESCRIPTOR_PROTO_NAME_FIELD_NUMBER => {
                        fd.l0.full_name = append_full_name(sb, pd.full_name(), v_1)
                    }
                    genid::FIELD_DESCRIPTOR_PROTO_JSON_NAME_FIELD_NUMBER => {
                        fd.l1.string_name.init_json(sb.make_string(v_1))
                    }
                    genid::FIELD_DESCRIPTOR_PROTO_DEFAULT_VALUE_FIELD_NUMBER => {
                        fd.l1.default.val = protoreflect::value_of_bytes(v_1)
                    }
                    genid::FIELD_DESCRIPTOR_PROTO_TYPE_NAME_FIELD_NUMBER => {
                        raw_type_name = v_1
                    }
                    genid::FIELD_DESCRIPTOR_PROTO_OPTIONS_FIELD_NUMBER => {
                        fd.unmarshal_options(v_1)
                        raw_options = append_options(raw_options, v_1)
                    }
                }
            }
            _ => {
                let m_2 = protowire::consume_field_value(num, typ, b)
                b = b[m_2..]
            }
        }
    }
    if (fd.l1.kind == protoreflect::MESSAGE_KIND) and fd.l1.edition_features.is_delimited_encoded {
        fd.l1.kind = protoreflect::GROUP_KIND
    }
    if fd.l1.edition_features.is_legacy_required {
        fd.l1.cardinality = protoreflect::REQUIRED
    }
    if raw_type_name != nil {
        let name = make_full_name(sb, raw_type_name)
        when fd.l1.kind is {
            protoreflect::ENUM_KIND => {
                fd.l1.enum = (name as PlaceholderEnum)
            }
            protoreflect::MESSAGE_KIND | protoreflect::GROUP_KIND => {
                fd.l1.message = (name as PlaceholderMessage)
            }
        }
    }
    fd.l1.options = pf.builder.options_unmarshaler(&descopts::field, raw_options)
}

function (mutable fd: &Field).unmarshal_options(mutable b: [byte]) {
    const FIELD_OPTIONS_ENFORCE_UTF8 = 13
    while b.length() > 0 {
        let (num, typ, n) = protowire::consume_tag(b)
        b = b[n..]
        when typ is {
            protowire::VARINT_TYPE => {
                let (v, m) = protowire::consume_varint(b)
                b = b[m..]
                when num is {
                    genid::FIELD_OPTIONS_PACKED_FIELD_NUMBER => {
                        fd.l1.edition_features.is_packed = protowire::decode_bool(v)
                    }
                    genid::FIELD_OPTIONS_LAZY_FIELD_NUMBER => {
                        fd.l1.is_lazy = protowire::decode_bool(v)
                    }
                    FIELD_OPTIONS_ENFORCE_UTF8 => {
                        fd.l1.edition_features.is_utf8_validated = protowire::decode_bool(v)
                    }
                }
            }
            protowire::BYTES_TYPE => {
                let (v_1, m_1) = protowire::consume_bytes(b)
                b = b[m_1..]
                when num is {
                    genid::FIELD_OPTIONS_FEATURES_FIELD_NUMBER => {
                        fd.l1.edition_features = unmarshal_feature_set(v_1, fd.l1.edition_features)
                    }
                }
            }
            _ => {
                let m_2 = protowire::consume_field_value(num, typ, b)
                b = b[m_2..]
            }
        }
    }
}

function (mutable od: &Oneof).unmarshal_full(mutable b: [byte], sb: &strs::Builder, pf: &File, pd: protoreflect::Descriptor, i: integer) {
    od.l0.parent_file = pf
    od.l0.parent = pd
    od.l0.index = i
    let mutable raw_options: [byte] = nil
    while b.length() > 0 {
        let (num, typ, n) = protowire::consume_tag(b)
        b = b[n..]
        when typ is {
            protowire::BYTES_TYPE => {
                let (v, m) = protowire::consume_bytes(b)
                b = b[m..]
                when num is {
                    genid::ONEOF_DESCRIPTOR_PROTO_NAME_FIELD_NUMBER => {
                        od.l0.full_name = append_full_name(sb, pd.full_name(), v)
                    }
                    genid::ONEOF_DESCRIPTOR_PROTO_OPTIONS_FIELD_NUMBER => {
                        raw_options = append_options(raw_options, v)
                    }
                }
            }
            _ => {
                let m_1 = protowire::consume_field_value(num, typ, b)
                b = b[m_1..]
            }
        }
    }
    od.l1.options = pf.builder.options_unmarshaler(&descopts::oneof, raw_options)
}

function (mutable xd: &Extension).unmarshal_full(mutable b: [byte], sb: &strs::Builder) {
    let mutable raw_type_name: [byte] = nil
    let mutable raw_options: [byte] = nil
    xd.l2 = &ExtensionL2 {}
    while b.length() > 0 {
        let (num, typ, n) = protowire::consume_tag(b)
        b = b[n..]
        when typ is {
            protowire::VARINT_TYPE => {
                let (v, m) = protowire::consume_varint(b)
                b = b[m..]
                when num is {
                    genid::FIELD_DESCRIPTOR_PROTO_PROTO3_OPTIONAL_FIELD_NUMBER => {
                        xd.l2.is_proto3_optional = protowire::decode_bool(v)
                    }
                }
            }
            protowire::BYTES_TYPE => {
                let (v_1, m_1) = protowire::consume_bytes(b)
                b = b[m_1..]
                when num is {
                    genid::FIELD_DESCRIPTOR_PROTO_JSON_NAME_FIELD_NUMBER => {
                        xd.l2.string_name.init_json(sb.make_string(v_1))
                    }
                    genid::FIELD_DESCRIPTOR_PROTO_DEFAULT_VALUE_FIELD_NUMBER => {
                        xd.l2.default.val = protoreflect::value_of_bytes(v_1)
                    }
                    genid::FIELD_DESCRIPTOR_PROTO_TYPE_NAME_FIELD_NUMBER => {
                        raw_type_name = v_1
                    }
                    genid::FIELD_DESCRIPTOR_PROTO_OPTIONS_FIELD_NUMBER => {
                        raw_options = append_options(raw_options, v_1)
                    }
                }
            }
            _ => {
                let m_2 = protowire::consume_field_value(num, typ, b)
                b = b[m_2..]
            }
        }
    }
    if raw_type_name != nil {
        let name = make_full_name(sb, raw_type_name)
        when xd.l1.kind is {
            protoreflect::ENUM_KIND => {
                xd.l2.enum = (name as PlaceholderEnum)
            }
            protoreflect::MESSAGE_KIND | protoreflect::GROUP_KIND => {
                xd.l2.message = (name as PlaceholderMessage)
            }
        }
    }
    xd.l2.options = xd.l0.parent_file.builder.options_unmarshaler(&descopts::field, raw_options)
}

function (mutable sd: &Service).unmarshal_full(mutable b: [byte], sb: &strs::Builder) {
    let mutable raw_methods: [[byte]] = nil
    let mutable raw_options: [byte] = nil
    sd.l2 = &ServiceL2 {}
    while b.length() > 0 {
        let (num, typ, n) = protowire::consume_tag(b)
        b = b[n..]
        when typ is {
            protowire::BYTES_TYPE => {
                let (v, m) = protowire::consume_bytes(b)
                b = b[m..]
                when num is {
                    genid::SERVICE_DESCRIPTOR_PROTO_METHOD_FIELD_NUMBER => {
                        raw_methods = raw_methods.appending(v)
                    }
                    genid::SERVICE_DESCRIPTOR_PROTO_OPTIONS_FIELD_NUMBER => {
                        raw_options = append_options(raw_options, v)
                    }
                }
            }
            _ => {
                let m_1 = protowire::consume_field_value(num, typ, b)
                b = b[m_1..]
            }
        }
    }
    if raw_methods.length() > 0 {
        sd.l2.methods.list = ([Method])::with_length(raw_methods.length())
        for (i, b_1) in raw_methods {
            sd.l2.methods.list[i].unmarshal_full(b_1, sb, sd.l0.parent_file, sd, i)
        }
    }
    sd.l2.options = sd.l0.parent_file.builder.options_unmarshaler(&descopts::service, raw_options)
}

function (mutable md: &Method).unmarshal_full(mutable b: [byte], sb: &strs::Builder, pf: &File, pd: protoreflect::Descriptor, i: integer) {
    md.l0.parent_file = pf
    md.l0.parent = pd
    md.l0.index = i
    let mutable raw_options: [byte] = nil
    while b.length() > 0 {
        let (num, typ, n) = protowire::consume_tag(b)
        b = b[n..]
        when typ is {
            protowire::VARINT_TYPE => {
                let (v, m) = protowire::consume_varint(b)
                b = b[m..]
                when num is {
                    genid::METHOD_DESCRIPTOR_PROTO_CLIENT_STREAMING_FIELD_NUMBER => {
                        md.l1.is_streaming_client = protowire::decode_bool(v)
                    }
                    genid::METHOD_DESCRIPTOR_PROTO_SERVER_STREAMING_FIELD_NUMBER => {
                        md.l1.is_streaming_server = protowire::decode_bool(v)
                    }
                }
            }
            protowire::BYTES_TYPE => {
                let (v_1, m_1) = protowire::consume_bytes(b)
                b = b[m_1..]
                when num is {
                    genid::METHOD_DESCRIPTOR_PROTO_NAME_FIELD_NUMBER => {
                        md.l0.full_name = append_full_name(sb, pd.full_name(), v_1)
                    }
                    genid::METHOD_DESCRIPTOR_PROTO_INPUT_TYPE_FIELD_NUMBER => {
                        md.l1.input = (make_full_name(sb, v_1) as PlaceholderMessage)
                    }
                    genid::METHOD_DESCRIPTOR_PROTO_OUTPUT_TYPE_FIELD_NUMBER => {
                        md.l1.output = (make_full_name(sb, v_1) as PlaceholderMessage)
                    }
                    genid::METHOD_DESCRIPTOR_PROTO_OPTIONS_FIELD_NUMBER => {
                        raw_options = append_options(raw_options, v_1)
                    }
                }
            }
            _ => {
                let m_2 = protowire::consume_field_value(num, typ, b)
                b = b[m_2..]
            }
        }
    }
    md.l1.options = pf.builder.options_unmarshaler(&descopts::method, raw_options)
}

// appendOptions appends src to dst, where the returned slice is never nil.
// This is necessary to distinguish between empty and unpopulated options.
function append_options(mutable dst: [byte], src: [byte]) -> [byte] {
    if dst == nil {
        dst = ([byte])::with_length(0)
    }
    return dst.extend(src)
}

// optionsUnmarshaler constructs a lazy unmarshal function for an options message.
//
// The type of message to unmarshal to is passed as a pointer since the
// vars in descopts may not yet be populated at the time this function is called.
function (db: &Builder).options_unmarshaler(p: &protoreflect::ProtoMessage, b: [byte]) -> () -> protoreflect::ProtoMessage {
    if b == nil {
        return nil
    }
    let mutable opts: protoreflect::ProtoMessage = nil
    let once: sync::Once = sync::Once {}
    return function() -> protoreflect::ProtoMessage {
        once.do(function() {
            if *p == nil {
                panic("Descriptor.Options called without importing the descriptor package")
            }
            opts = assert_as<protoreflect::ProtoMessage>(reflect::new(reflect::type_of(*p).elem()).interface())
            {
                let err = (proto::UnmarshalOptions { allow_partial: true, resolver: db.type_resolver }).unmarshal(b, opts)
                if err != nil {
                    panic(err)
                }
            }
        })
        return opts
    }
}
