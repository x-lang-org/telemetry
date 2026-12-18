// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module filedesc

import fmt
import sync
import "google.golang.org/protobuf/encoding/protowire"
import "google.golang.org/protobuf/internal/genid"
import "google.golang.org/protobuf/internal/strs"
import "google.golang.org/protobuf/reflect/protoreflect"

// fileRaw is a data struct used when initializing a file descriptor from
// a raw FileDescriptorProto.
struct FileRaw {
    builder: Builder,
    all_enums: [Enum],
    all_messages: [Message],
    all_extensions: [Extension],
    all_services: [Service],
}

function new_raw_file(db: Builder) -> &File {
    let fd = &File { FileRaw: FileRaw { builder: db } }
    fd.init_decls(db.num_enums, db.num_messages, db.num_extensions, db.num_services)
    fd.unmarshal_seed(db.raw_descriptor)
    for i in 0..<fd.all_extensions.length() {
        let mutable xd = &fd.all_extensions[i]
        xd.l1.extendee = fd.resolve_message_dependency(xd.l1.extendee, LIST_EXT_TARGETS, (i as int32))
    }
    fd.check_decls()
    return fd
}

// initDecls pre-allocates slices for the exact number of enums, messages
// (including map entries), extensions, and services declared in the proto file.
// This is done to avoid regrowing the slice, which would change the address
// for any previously seen declaration.
//
// The alloc methods "allocates" slices by pulling from the capacity.
function (mutable fd: &File).init_decls(num_enums: int32, num_messages: int32, num_extensions: int32, num_services: int32) {
    fd.all_enums = ([Enum])::with_capacity(num_enums)
    fd.all_messages = ([Message])::with_capacity(num_messages)
    fd.all_extensions = ([Extension])::with_capacity(num_extensions)
    fd.all_services = ([Service])::with_capacity(num_services)
}

function (mutable fd: &File).alloc_enums(n: integer) -> [Enum] {
    let total = fd.all_enums.length()
    let es = fd.all_enums[total..<total + n]
    fd.all_enums = fd.all_enums[..<total + n]
    return es
}

function (mutable fd: &File).alloc_messages(n: integer) -> [Message] {
    let total = fd.all_messages.length()
    let ms = fd.all_messages[total..<total + n]
    fd.all_messages = fd.all_messages[..<total + n]
    return ms
}

function (mutable fd: &File).alloc_extensions(n: integer) -> [Extension] {
    let total = fd.all_extensions.length()
    let xs = fd.all_extensions[total..<total + n]
    fd.all_extensions = fd.all_extensions[..<total + n]
    return xs
}

function (mutable fd: &File).alloc_services(n: integer) -> [Service] {
    let total = fd.all_services.length()
    let xs = fd.all_services[total..<total + n]
    fd.all_services = fd.all_services[..<total + n]
    return xs
}

// checkDecls performs a sanity check that the expected number of expected
// declarations matches the number that were found in the descriptor proto.
function (fd: &File).check_decls() {
    when {
        (fd.all_enums.length() != fd.all_enums.capacity()) => {
        }
        (fd.all_messages.length() != fd.all_messages.capacity()) => {
        }
        (fd.all_extensions.length() != fd.all_extensions.capacity()) => {
        }
        (fd.all_services.length() != fd.all_services.capacity()) => {
        }
        _ => {
            return
        }
    }
    panic("mismatching cardinality")
}

function (mutable fd: &File).unmarshal_seed(mutable b: [byte]) {
    let sb = get_builder()
    defer put_builder(sb)
    let mutable prev_field: protoreflect::FieldNumber = 0
    let mutable num_enums: integer = 0
    let mutable num_messages: integer = 0
    let mutable num_extensions: integer = 0
    let mutable num_services: integer = 0
    let mutable pos_enums: integer = 0
    let mutable pos_messages: integer = 0
    let mutable pos_extensions: integer = 0
    let mutable pos_services: integer = 0
    let mutable options: [byte] = nil
    let b0 = b
    while b.length() > 0 {
        let (num, typ, n) = protowire::consume_tag(b)
        b = b[n..]
        when typ is {
            protowire::BYTES_TYPE => {
                let (v, m) = protowire::consume_bytes(b)
                b = b[m..]
                when num is {
                    genid::FILE_DESCRIPTOR_PROTO_SYNTAX_FIELD_NUMBER => {
                        when (v as string) is {
                            "proto2" => {
                                fd.l1.syntax = protoreflect::PROTO2
                                fd.l1.edition = EDITION_PROTO2
                            }
                            "proto3" => {
                                fd.l1.syntax = protoreflect::PROTO3
                                fd.l1.edition = EDITION_PROTO3
                            }
                            "editions" => {
                                fd.l1.syntax = protoreflect::EDITIONS
                            }
                            _ => {
                                panic("invalid syntax")
                            }
                        }
                    }
                    genid::FILE_DESCRIPTOR_PROTO_NAME_FIELD_NUMBER => {
                        fd.l1.path = sb.make_string(v)
                    }
                    genid::FILE_DESCRIPTOR_PROTO_PACKAGE_FIELD_NUMBER => {
                        fd.l1.package = (sb.make_string(v) as protoreflect::FullName)
                    }
                    genid::FILE_DESCRIPTOR_PROTO_OPTIONS_FIELD_NUMBER => {
                        options = v
                    }
                    genid::FILE_DESCRIPTOR_PROTO_ENUM_TYPE_FIELD_NUMBER => {
                        if prev_field != genid::FILE_DESCRIPTOR_PROTO_ENUM_TYPE_FIELD_NUMBER {
                            if num_enums > 0 {
                                panic("non-contiguous repeated field")
                            }
                            pos_enums = b0.length() - b.length() - n - m
                        }
                        num_enums += 1
                    }
                    genid::FILE_DESCRIPTOR_PROTO_MESSAGE_TYPE_FIELD_NUMBER => {
                        if prev_field != genid::FILE_DESCRIPTOR_PROTO_MESSAGE_TYPE_FIELD_NUMBER {
                            if num_messages > 0 {
                                panic("non-contiguous repeated field")
                            }
                            pos_messages = b0.length() - b.length() - n - m
                        }
                        num_messages += 1
                    }
                    genid::FILE_DESCRIPTOR_PROTO_EXTENSION_FIELD_NUMBER => {
                        if prev_field != genid::FILE_DESCRIPTOR_PROTO_EXTENSION_FIELD_NUMBER {
                            if num_extensions > 0 {
                                panic("non-contiguous repeated field")
                            }
                            pos_extensions = b0.length() - b.length() - n - m
                        }
                        num_extensions += 1
                    }
                    genid::FILE_DESCRIPTOR_PROTO_SERVICE_FIELD_NUMBER => {
                        if prev_field != genid::FILE_DESCRIPTOR_PROTO_SERVICE_FIELD_NUMBER {
                            if num_services > 0 {
                                panic("non-contiguous repeated field")
                            }
                            pos_services = b0.length() - b.length() - n - m
                        }
                        num_services += 1
                    }
                }
                prev_field = num
            }
            protowire::VARINT_TYPE => {
                let (v_1, m_1) = protowire::consume_varint(b)
                b = b[m_1..]
                when num is {
                    genid::FILE_DESCRIPTOR_PROTO_EDITION_FIELD_NUMBER => {
                        fd.l1.edition = (v_1 as Edition)
                    }
                }
            }
            _ => {
                let m_2 = protowire::consume_field_value(num, typ, b)
                b = b[m_2..]
                prev_field = -1
            }
        }
    }
    if fd.l1.syntax == 0 {
        fd.l1.syntax = protoreflect::PROTO2
        fd.l1.edition = EDITION_PROTO2
    }
    fd.l1.edition_features = get_features_for(fd.l1.edition)
    if options != nil {
        fd.unmarshal_seed_options(options)
    }
    if num_enums > 0 {
        fd.l1.enums.list = fd.alloc_enums(num_enums)
    }
    if num_messages > 0 {
        fd.l1.messages.list = fd.alloc_messages(num_messages)
    }
    if num_extensions > 0 {
        fd.l1.extensions.list = fd.alloc_extensions(num_extensions)
    }
    if num_services > 0 {
        fd.l1.services.list = fd.alloc_services(num_services)
    }
    if num_enums > 0 {
        let mutable b_1 = b0[pos_enums..]
        for i in 0..<fd.l1.enums.list.length() {
            let (_, n_1) = protowire::consume_varint(b_1)
            let (v_2, m_3) = protowire::consume_bytes(b_1[n_1..])
            fd.l1.enums.list[i].unmarshal_seed(v_2, sb, fd, fd, i)
            b_1 = b_1[n_1 + m_3..]
        }
    }
    if num_messages > 0 {
        let mutable b_2 = b0[pos_messages..]
        for i_1 in 0..<fd.l1.messages.list.length() {
            let (_, n_2) = protowire::consume_varint(b_2)
            let (v_3, m_4) = protowire::consume_bytes(b_2[n_2..])
            fd.l1.messages.list[i_1].unmarshal_seed(v_3, sb, fd, fd, i_1)
            b_2 = b_2[n_2 + m_4..]
        }
    }
    if num_extensions > 0 {
        let mutable b_3 = b0[pos_extensions..]
        for i_2 in 0..<fd.l1.extensions.list.length() {
            let (_, n_3) = protowire::consume_varint(b_3)
            let (v_4, m_5) = protowire::consume_bytes(b_3[n_3..])
            fd.l1.extensions.list[i_2].unmarshal_seed(v_4, sb, fd, fd, i_2)
            b_3 = b_3[n_3 + m_5..]
        }
    }
    if num_services > 0 {
        let mutable b_4 = b0[pos_services..]
        for i_3 in 0..<fd.l1.services.list.length() {
            let (_, n_4) = protowire::consume_varint(b_4)
            let (v_5, m_6) = protowire::consume_bytes(b_4[n_4..])
            fd.l1.services.list[i_3].unmarshal_seed(v_5, sb, fd, fd, i_3)
            b_4 = b_4[n_4 + m_6..]
        }
    }
}

function (mutable fd: &File).unmarshal_seed_options(mutable b: [byte]) {
    {
        let mutable b_1 = b
        while b_1.length() > 0 {
            let (num, typ, n) = protowire::consume_tag(b_1)
            b_1 = b_1[n..]
            when typ is {
                protowire::BYTES_TYPE => {
                    let (v, m) = protowire::consume_bytes(b_1)
                    b_1 = b_1[m..]
                    when num is {
                        genid::FILE_OPTIONS_FEATURES_FIELD_NUMBER => {
                            if fd.syntax() != protoreflect::EDITIONS {
                                panic(fmt::sprintf("invalid descriptor: using edition features in a proto with syntax %s", fd.syntax()))
                            }
                            fd.l1.edition_features = unmarshal_feature_set(v, fd.l1.edition_features)
                        }
                    }
                }
                _ => {
                    let m_1 = protowire::consume_field_value(num, typ, b_1)
                    b_1 = b_1[m_1..]
                }
            }
        }
    }
}

function (mutable ed: &Enum).unmarshal_seed(mutable b: [byte], sb: &strs::Builder, pf: &File, pd: protoreflect::Descriptor, mutable i: integer) {
    ed.l0.parent_file = pf
    ed.l0.parent = pd
    ed.l0.index = i
    ed.l1.edition_features = features_from_parent_desc(ed.parent())
    let mutable num_values: integer = 0
    {
        let mutable b_1 = b
        while b_1.length() > 0 {
            let (num, typ, n) = protowire::consume_tag(b_1)
            b_1 = b_1[n..]
            when typ is {
                protowire::BYTES_TYPE => {
                    let (v, m) = protowire::consume_bytes(b_1)
                    b_1 = b_1[m..]
                    when num is {
                        genid::ENUM_DESCRIPTOR_PROTO_NAME_FIELD_NUMBER => {
                            ed.l0.full_name = append_full_name(sb, pd.full_name(), v)
                        }
                        genid::ENUM_DESCRIPTOR_PROTO_VALUE_FIELD_NUMBER => {
                            num_values += 1
                        }
                    }
                }
                protowire::VARINT_TYPE => {
                    let (v_1, m_1) = protowire::consume_varint(b_1)
                    b_1 = b_1[m_1..]
                    when num is {
                        genid::ENUM_DESCRIPTOR_PROTO_VISIBILITY_FIELD_NUMBER => {
                            ed.l1.visibility = (v_1 as int32)
                        }
                    }
                }
                _ => {
                    let m_2 = protowire::consume_field_value(num, typ, b_1)
                    b_1 = b_1[m_2..]
                }
            }
        }
    }
    if pd != pf {
        return
    }
    ed.l1.eager_values = true
    ed.l2 = &EnumL2 {}
    ed.l2.values.list = ([EnumValue])::with_length(num_values)
    {
        let mutable i_1 = 0
        while b.length() > 0 {
            let (num_1, typ_1, n_1) = protowire::consume_tag(b)
            b = b[n_1..]
            when typ_1 is {
                protowire::BYTES_TYPE => {
                    let (v_2, m_3) = protowire::consume_bytes(b)
                    b = b[m_3..]
                    when num_1 is {
                        genid::ENUM_DESCRIPTOR_PROTO_VALUE_FIELD_NUMBER => {
                            ed.l2.values.list[i_1].unmarshal_full(v_2, sb, pf, ed, i_1)
                            i_1 += 1
                        }
                    }
                }
                _ => {
                    let m_4 = protowire::consume_field_value(num_1, typ_1, b)
                    b = b[m_4..]
                }
            }
        }
    }
}

function (mutable md: &Message).unmarshal_seed(mutable b: [byte], sb: &strs::Builder, pf: &File, pd: protoreflect::Descriptor, i: integer) {
    md.l0.parent_file = pf
    md.l0.parent = pd
    md.l0.index = i
    md.l1.edition_features = features_from_parent_desc(md.parent())
    let mutable prev_field: protoreflect::FieldNumber = 0
    let mutable num_enums: integer = 0
    let mutable num_messages: integer = 0
    let mutable num_extensions: integer = 0
    let mutable pos_enums: integer = 0
    let mutable pos_messages: integer = 0
    let mutable pos_extensions: integer = 0
    let b0 = b
    while b.length() > 0 {
        let (num, typ, n) = protowire::consume_tag(b)
        b = b[n..]
        when typ is {
            protowire::BYTES_TYPE => {
                let (v, m) = protowire::consume_bytes(b)
                b = b[m..]
                when num is {
                    genid::DESCRIPTOR_PROTO_NAME_FIELD_NUMBER => {
                        md.l0.full_name = append_full_name(sb, pd.full_name(), v)
                    }
                    genid::DESCRIPTOR_PROTO_ENUM_TYPE_FIELD_NUMBER => {
                        if prev_field != genid::DESCRIPTOR_PROTO_ENUM_TYPE_FIELD_NUMBER {
                            if num_enums > 0 {
                                panic("non-contiguous repeated field")
                            }
                            pos_enums = b0.length() - b.length() - n - m
                        }
                        num_enums += 1
                    }
                    genid::DESCRIPTOR_PROTO_NESTED_TYPE_FIELD_NUMBER => {
                        if prev_field != genid::DESCRIPTOR_PROTO_NESTED_TYPE_FIELD_NUMBER {
                            if num_messages > 0 {
                                panic("non-contiguous repeated field")
                            }
                            pos_messages = b0.length() - b.length() - n - m
                        }
                        num_messages += 1
                    }
                    genid::DESCRIPTOR_PROTO_EXTENSION_FIELD_NUMBER => {
                        if prev_field != genid::DESCRIPTOR_PROTO_EXTENSION_FIELD_NUMBER {
                            if num_extensions > 0 {
                                panic("non-contiguous repeated field")
                            }
                            pos_extensions = b0.length() - b.length() - n - m
                        }
                        num_extensions += 1
                    }
                    genid::DESCRIPTOR_PROTO_OPTIONS_FIELD_NUMBER => {
                        md.unmarshal_seed_options(v)
                    }
                }
                prev_field = num
            }
            protowire::VARINT_TYPE => {
                let (v_1, m_1) = protowire::consume_varint(b)
                b = b[m_1..]
                when num is {
                    genid::DESCRIPTOR_PROTO_VISIBILITY_FIELD_NUMBER => {
                        md.l1.visibility = (v_1 as int32)
                    }
                }
            }
            _ => {
                let m_2 = protowire::consume_field_value(num, typ, b)
                b = b[m_2..]
                prev_field = -1
            }
        }
    }
    if num_enums > 0 {
        md.l1.enums.list = pf.alloc_enums(num_enums)
    }
    if num_messages > 0 {
        md.l1.messages.list = pf.alloc_messages(num_messages)
    }
    if num_extensions > 0 {
        md.l1.extensions.list = pf.alloc_extensions(num_extensions)
    }
    if num_enums > 0 {
        let mutable b_1 = b0[pos_enums..]
        for i_1 in 0..<md.l1.enums.list.length() {
            let (_, n_1) = protowire::consume_varint(b_1)
            let (v_2, m_3) = protowire::consume_bytes(b_1[n_1..])
            md.l1.enums.list[i_1].unmarshal_seed(v_2, sb, pf, md, i_1)
            b_1 = b_1[n_1 + m_3..]
        }
    }
    if num_messages > 0 {
        let mutable b_2 = b0[pos_messages..]
        for i_2 in 0..<md.l1.messages.list.length() {
            let (_, n_2) = protowire::consume_varint(b_2)
            let (v_3, m_4) = protowire::consume_bytes(b_2[n_2..])
            md.l1.messages.list[i_2].unmarshal_seed(v_3, sb, pf, md, i_2)
            b_2 = b_2[n_2 + m_4..]
        }
    }
    if num_extensions > 0 {
        let mutable b_3 = b0[pos_extensions..]
        for i_3 in 0..<md.l1.extensions.list.length() {
            let (_, n_3) = protowire::consume_varint(b_3)
            let (v_4, m_5) = protowire::consume_bytes(b_3[n_3..])
            md.l1.extensions.list[i_3].unmarshal_seed(v_4, sb, pf, md, i_3)
            b_3 = b_3[n_3 + m_5..]
        }
    }
}

function (mutable md: &Message).unmarshal_seed_options(mutable b: [byte]) {
    while b.length() > 0 {
        let (num, typ, n) = protowire::consume_tag(b)
        b = b[n..]
        when typ is {
            protowire::VARINT_TYPE => {
                let (v, m) = protowire::consume_varint(b)
                b = b[m..]
                when num is {
                    genid::MESSAGE_OPTIONS_MAP_ENTRY_FIELD_NUMBER => {
                        md.l1.is_map_entry = protowire::decode_bool(v)
                    }
                    genid::MESSAGE_OPTIONS_MESSAGE_SET_WIRE_FORMAT_FIELD_NUMBER => {
                        md.l1.is_message_set = protowire::decode_bool(v)
                    }
                }
            }
            protowire::BYTES_TYPE => {
                let (v_1, m_1) = protowire::consume_bytes(b)
                b = b[m_1..]
                when num is {
                    genid::MESSAGE_OPTIONS_FEATURES_FIELD_NUMBER => {
                        md.l1.edition_features = unmarshal_feature_set(v_1, md.l1.edition_features)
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

function (mutable xd: &Extension).unmarshal_seed(mutable b: [byte], sb: &strs::Builder, pf: &File, pd: protoreflect::Descriptor, i: integer) {
    xd.l0.parent_file = pf
    xd.l0.parent = pd
    xd.l0.index = i
    xd.l1.edition_features = features_from_parent_desc(pd)
    while b.length() > 0 {
        let (num, typ, n) = protowire::consume_tag(b)
        b = b[n..]
        when typ is {
            protowire::VARINT_TYPE => {
                let (v, m) = protowire::consume_varint(b)
                b = b[m..]
                when num is {
                    genid::FIELD_DESCRIPTOR_PROTO_NUMBER_FIELD_NUMBER => {
                        xd.l1.number = (v as protoreflect::FieldNumber)
                    }
                    genid::FIELD_DESCRIPTOR_PROTO_LABEL_FIELD_NUMBER => {
                        xd.l1.cardinality = (v as protoreflect::Cardinality)
                    }
                    genid::FIELD_DESCRIPTOR_PROTO_TYPE_FIELD_NUMBER => {
                        xd.l1.kind = (v as protoreflect::Kind)
                    }
                }
            }
            protowire::BYTES_TYPE => {
                let (v_1, m_1) = protowire::consume_bytes(b)
                b = b[m_1..]
                when num is {
                    genid::FIELD_DESCRIPTOR_PROTO_NAME_FIELD_NUMBER => {
                        xd.l0.full_name = append_full_name(sb, pd.full_name(), v_1)
                    }
                    genid::FIELD_DESCRIPTOR_PROTO_EXTENDEE_FIELD_NUMBER => {
                        xd.l1.extendee = (make_full_name(sb, v_1) as PlaceholderMessage)
                    }
                    genid::FIELD_DESCRIPTOR_PROTO_OPTIONS_FIELD_NUMBER => {
                        xd.unmarshal_options(v_1)
                    }
                }
            }
            _ => {
                let m_2 = protowire::consume_field_value(num, typ, b)
                b = b[m_2..]
            }
        }
    }
    if (xd.l1.kind == protoreflect::MESSAGE_KIND) and xd.l1.edition_features.is_delimited_encoded {
        xd.l1.kind = protoreflect::GROUP_KIND
    }
}

function (mutable xd: &Extension).unmarshal_options(mutable b: [byte]) {
    while b.length() > 0 {
        let (num, typ, n) = protowire::consume_tag(b)
        b = b[n..]
        when typ is {
            protowire::VARINT_TYPE => {
                let (v, m) = protowire::consume_varint(b)
                b = b[m..]
                when num is {
                    genid::FIELD_OPTIONS_PACKED_FIELD_NUMBER => {
                        xd.l1.edition_features.is_packed = protowire::decode_bool(v)
                    }
                    genid::FIELD_OPTIONS_LAZY_FIELD_NUMBER => {
                        xd.l1.is_lazy = protowire::decode_bool(v)
                    }
                }
            }
            protowire::BYTES_TYPE => {
                let (v_1, m_1) = protowire::consume_bytes(b)
                b = b[m_1..]
                when num is {
                    genid::FIELD_OPTIONS_FEATURES_FIELD_NUMBER => {
                        xd.l1.edition_features = unmarshal_feature_set(v_1, xd.l1.edition_features)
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

function (mutable sd: &Service).unmarshal_seed(mutable b: [byte], sb: &strs::Builder, pf: &File, pd: protoreflect::Descriptor, i: integer) {
    sd.l0.parent_file = pf
    sd.l0.parent = pd
    sd.l0.index = i
    while b.length() > 0 {
        let (num, typ, n) = protowire::consume_tag(b)
        b = b[n..]
        when typ is {
            protowire::BYTES_TYPE => {
                let (v, m) = protowire::consume_bytes(b)
                b = b[m..]
                when num is {
                    genid::SERVICE_DESCRIPTOR_PROTO_NAME_FIELD_NUMBER => {
                        sd.l0.full_name = append_full_name(sb, pd.full_name(), v)
                    }
                }
            }
            _ => {
                let m_1 = protowire::consume_field_value(num, typ, b)
                b = b[m_1..]
            }
        }
    }
}

let name_builder_pool = sync::Pool { new: function() -> any {
    return &strs::Builder {}
} }

function get_builder() -> &strs::Builder {
    return assert_as<&strs::Builder>(name_builder_pool.get())
}

function put_builder(b: &strs::Builder) {
    name_builder_pool.put(b)
}

// makeFullName converts b to a protoreflect.FullName,
// where b must start with a leading dot.
function make_full_name(sb: &strs::Builder, b: [byte]) -> protoreflect::FullName {
    if (b.length() == 0) or (b[0] != '.') {
        panic("name reference must be fully qualified")
    }
    return (sb.make_string(b[1..]) as protoreflect::FullName)
}

function append_full_name(sb: &strs::Builder, prefix: protoreflect::FullName, suffix: [byte]) -> protoreflect::FullName {
    return sb.append_full_name(prefix, (strs::unsafe_string(suffix) as protoreflect::Name))
}
