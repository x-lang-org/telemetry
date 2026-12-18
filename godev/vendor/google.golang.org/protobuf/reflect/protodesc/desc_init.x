// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module protodesc

import "google.golang.org/protobuf/internal/errors"
import "google.golang.org/protobuf/internal/filedesc"
import "google.golang.org/protobuf/internal/strs"
import "google.golang.org/protobuf/proto"
import "google.golang.org/protobuf/reflect/protoreflect"
import "google.golang.org/protobuf/types/descriptorpb"

type DescsByName = {protoreflect::FullName: protoreflect::Descriptor}

function (r: DescsByName).init_enum_declarations(eds: [&descriptorpb::EnumDescriptorProto], parent: protoreflect::Descriptor, sb: &strs::Builder) -> ([filedesc::Enum], Error) {
    let mutable es: [filedesc::Enum] = nil
    _ = es
    let mutable err: Error = nil
    _ = err
    es = ([filedesc::Enum])::with_length(eds.length())
    for (i, ed) in eds {
        let mutable e = &es[i]
        e.l2 = &filedesc::EnumL2 {}
        {
            (e.l0, err) = r.make_base(e, parent, ed.get_name(), i, sb)
            if err != nil {
                return (nil, err)
            }
        }
        {
            let mutable opts = ed.get_options()
            if opts != nil {
                opts = assert_as<&descriptorpb::EnumOptions>(proto::clone(opts))
                e.l2.options = function() -> protoreflect::ProtoMessage {
                    return opts
                }
            }
        }
        e.l1.edition_features = merge_edition_features(parent, ed.get_options().get_features())
        e.l1.visibility = (ed.get_visibility() as int32)
        for s in ed.get_reserved_name() {
            e.l2.reserved_names.list = e.l2.reserved_names.list.appending((s as protoreflect::Name))
        }
        for rr in ed.get_reserved_range() {
            e.l2.reserved_ranges.list = e.l2.reserved_ranges.list.appending(([protoreflect::EnumNumber; 2]) { (rr.get_start() as protoreflect::EnumNumber), (rr.get_end() as protoreflect::EnumNumber) })
        }
        {
            (e.l2.values.list, err) = r.init_enum_values_from_descriptor_proto(ed.get_value(), e, sb)
            if err != nil {
                return (nil, err)
            }
        }
    }
    return (es, nil)
}

function (r: DescsByName).init_enum_values_from_descriptor_proto(vds: [&descriptorpb::EnumValueDescriptorProto], parent: protoreflect::Descriptor, sb: &strs::Builder) -> ([filedesc::EnumValue], Error) {
    let mutable vs: [filedesc::EnumValue] = nil
    _ = vs
    let mutable err: Error = nil
    _ = err
    vs = ([filedesc::EnumValue])::with_length(vds.length())
    for (i, vd) in vds {
        let mutable v = &vs[i]
        {
            (v.l0, err) = r.make_base(v, parent, vd.get_name(), i, sb)
            if err != nil {
                return (nil, err)
            }
        }
        {
            let mutable opts = vd.get_options()
            if opts != nil {
                opts = assert_as<&descriptorpb::EnumValueOptions>(proto::clone(opts))
                v.l1.options = function() -> protoreflect::ProtoMessage {
                    return opts
                }
            }
        }
        v.l1.number = (vd.get_number() as protoreflect::EnumNumber)
    }
    return (vs, nil)
}

function (r: DescsByName).init_messages_declarations(mds: [&descriptorpb::DescriptorProto], parent: protoreflect::Descriptor, sb: &strs::Builder) -> ([filedesc::Message], Error) {
    let mutable ms: [filedesc::Message] = nil
    _ = ms
    let mutable err: Error = nil
    _ = err
    ms = ([filedesc::Message])::with_length(mds.length())
    for (i, md) in mds {
        let mutable m = &ms[i]
        m.l2 = &filedesc::MessageL2 {}
        {
            (m.l0, err) = r.make_base(m, parent, md.get_name(), i, sb)
            if err != nil {
                return (nil, err)
            }
        }
        m.l1.edition_features = merge_edition_features(parent, md.get_options().get_features())
        m.l1.visibility = (md.get_visibility() as int32)
        {
            let mutable opts = md.get_options()
            if opts != nil {
                opts = assert_as<&descriptorpb::MessageOptions>(proto::clone(opts))
                m.l2.options = function() -> protoreflect::ProtoMessage {
                    return opts
                }
                m.l1.is_map_entry = opts.get_map_entry()
                m.l1.is_message_set = opts.get_message_set_wire_format()
            }
        }
        for s in md.get_reserved_name() {
            m.l2.reserved_names.list = m.l2.reserved_names.list.appending((s as protoreflect::Name))
        }
        for rr in md.get_reserved_range() {
            m.l2.reserved_ranges.list = m.l2.reserved_ranges.list.appending(([protoreflect::FieldNumber; 2]) { (rr.get_start() as protoreflect::FieldNumber), (rr.get_end() as protoreflect::FieldNumber) })
        }
        for xr in md.get_extension_range() {
            m.l2.extension_ranges.list = m.l2.extension_ranges.list.appending(([protoreflect::FieldNumber; 2]) { (xr.get_start() as protoreflect::FieldNumber), (xr.get_end() as protoreflect::FieldNumber) })
            let mutable opts_func: () -> protoreflect::ProtoMessage = nil
            {
                let mutable opts_1 = xr.get_options()
                if opts_1 != nil {
                    opts_1 = assert_as<&descriptorpb::ExtensionRangeOptions>(proto::clone(opts_1))
                    opts_func = function() -> protoreflect::ProtoMessage {
                        return opts_1
                    }
                }
            }
            m.l2.extension_range_options = m.l2.extension_range_options.appending(opts_func)
        }
        {
            (m.l2.fields.list, err) = r.init_fields_from_descriptor_proto(md.get_field(), m, sb)
            if err != nil {
                return (nil, err)
            }
        }
        {
            (m.l2.oneofs.list, err) = r.init_oneofs_from_descriptor_proto(md.get_oneof_decl(), m, sb)
            if err != nil {
                return (nil, err)
            }
        }
        {
            (m.l1.enums.list, err) = r.init_enum_declarations(md.get_enum_type(), m, sb)
            if err != nil {
                return (nil, err)
            }
        }
        {
            (m.l1.messages.list, err) = r.init_messages_declarations(md.get_nested_type(), m, sb)
            if err != nil {
                return (nil, err)
            }
        }
        {
            (m.l1.extensions.list, err) = r.init_extension_declarations(md.get_extension(), m, sb)
            if err != nil {
                return (nil, err)
            }
        }
    }
    return (ms, nil)
}

// canBePacked returns whether the field can use packed encoding:
// https://protobuf.dev/programming-guides/encoding/#packed
function can_be_packed(fd: &descriptorpb::FieldDescriptorProto) -> boolean {
    if fd.get_label() != descriptorpb::FIELD_DESCRIPTOR_PROTO_LABEL_REPEATED {
        return false
    }
    when (fd.get_type() as protoreflect::Kind) is {
        protoreflect::MESSAGE_KIND | protoreflect::GROUP_KIND => {
            return false
        }
        protoreflect::STRING_KIND | protoreflect::BYTES_KIND => {
            return false
        }
        _ => {
            return true
        }
    }
}

function (r: DescsByName).init_fields_from_descriptor_proto(fds: [&descriptorpb::FieldDescriptorProto], parent: protoreflect::Descriptor, sb: &strs::Builder) -> ([filedesc::Field], Error) {
    let mutable fs: [filedesc::Field] = nil
    _ = fs
    let mutable err: Error = nil
    _ = err
    fs = ([filedesc::Field])::with_length(fds.length())
    for (i, fd) in fds {
        let mutable f = &fs[i]
        {
            (f.l0, err) = r.make_base(f, parent, fd.get_name(), i, sb)
            if err != nil {
                return (nil, err)
            }
        }
        f.l1.edition_features = merge_edition_features(parent, fd.get_options().get_features())
        f.l1.is_proto3_optional = fd.get_proto3_optional()
        {
            let mutable opts = fd.get_options()
            if opts != nil {
                opts = assert_as<&descriptorpb::FieldOptions>(proto::clone(opts))
                f.l1.options = function() -> protoreflect::ProtoMessage {
                    return opts
                }
                f.l1.is_lazy = opts.get_lazy()
                if opts.packed != nil {
                    f.l1.edition_features.is_packed = opts.get_packed()
                }
            }
        }
        f.l1.number = (fd.get_number() as protoreflect::FieldNumber)
        f.l1.cardinality = (fd.get_label() as protoreflect::Cardinality)
        if fd.type != nil {
            f.l1.kind = (fd.get_type() as protoreflect::Kind)
        }
        if fd.json_name != nil {
            f.l1.string_name.init_json(fd.get_json_name())
        }
        if f.l1.edition_features.is_legacy_required {
            f.l1.cardinality = protoreflect::REQUIRED
        }
        if (f.l1.kind == protoreflect::MESSAGE_KIND) and f.l1.edition_features.is_delimited_encoded {
            f.l1.kind = protoreflect::GROUP_KIND
        }
    }
    return (fs, nil)
}

function (r: DescsByName).init_oneofs_from_descriptor_proto(ods: [&descriptorpb::OneofDescriptorProto], parent: protoreflect::Descriptor, sb: &strs::Builder) -> ([filedesc::Oneof], Error) {
    let mutable os: [filedesc::Oneof] = nil
    _ = os
    let mutable err: Error = nil
    _ = err
    os = ([filedesc::Oneof])::with_length(ods.length())
    for (i, od) in ods {
        let mutable o = &os[i]
        {
            (o.l0, err) = r.make_base(o, parent, od.get_name(), i, sb)
            if err != nil {
                return (nil, err)
            }
        }
        o.l1.edition_features = merge_edition_features(parent, od.get_options().get_features())
        {
            let mutable opts = od.get_options()
            if opts != nil {
                opts = assert_as<&descriptorpb::OneofOptions>(proto::clone(opts))
                o.l1.options = function() -> protoreflect::ProtoMessage {
                    return opts
                }
            }
        }
    }
    return (os, nil)
}

function (r: DescsByName).init_extension_declarations(xds: [&descriptorpb::FieldDescriptorProto], parent: protoreflect::Descriptor, sb: &strs::Builder) -> ([filedesc::Extension], Error) {
    let mutable xs: [filedesc::Extension] = nil
    _ = xs
    let mutable err: Error = nil
    _ = err
    xs = ([filedesc::Extension])::with_length(xds.length())
    for (i, xd) in xds {
        let mutable x = &xs[i]
        x.l2 = &filedesc::ExtensionL2 {}
        {
            (x.l0, err) = r.make_base(x, parent, xd.get_name(), i, sb)
            if err != nil {
                return (nil, err)
            }
        }
        x.l1.edition_features = merge_edition_features(parent, xd.get_options().get_features())
        x.l2.is_proto3_optional = xd.get_proto3_optional()
        {
            let mutable opts = xd.get_options()
            if opts != nil {
                opts = assert_as<&descriptorpb::FieldOptions>(proto::clone(opts))
                x.l2.options = function() -> protoreflect::ProtoMessage {
                    return opts
                }
                if opts.packed != nil {
                    x.l1.edition_features.is_packed = opts.get_packed()
                }
            }
        }
        x.l1.number = (xd.get_number() as protoreflect::FieldNumber)
        x.l1.cardinality = (xd.get_label() as protoreflect::Cardinality)
        if xd.type != nil {
            x.l1.kind = (xd.get_type() as protoreflect::Kind)
        }
        if xd.json_name != nil {
            x.l2.string_name.init_json(xd.get_json_name())
        }
        if (x.l1.kind == protoreflect::MESSAGE_KIND) and x.l1.edition_features.is_delimited_encoded {
            x.l1.kind = protoreflect::GROUP_KIND
        }
    }
    return (xs, nil)
}

function (r: DescsByName).init_service_declarations(sds: [&descriptorpb::ServiceDescriptorProto], parent: protoreflect::Descriptor, sb: &strs::Builder) -> ([filedesc::Service], Error) {
    let mutable ss: [filedesc::Service] = nil
    _ = ss
    let mutable err: Error = nil
    _ = err
    ss = ([filedesc::Service])::with_length(sds.length())
    for (i, sd) in sds {
        let mutable s = &ss[i]
        s.l2 = &filedesc::ServiceL2 {}
        {
            (s.l0, err) = r.make_base(s, parent, sd.get_name(), i, sb)
            if err != nil {
                return (nil, err)
            }
        }
        {
            let mutable opts = sd.get_options()
            if opts != nil {
                opts = assert_as<&descriptorpb::ServiceOptions>(proto::clone(opts))
                s.l2.options = function() -> protoreflect::ProtoMessage {
                    return opts
                }
            }
        }
        {
            (s.l2.methods.list, err) = r.init_methods_from_descriptor_proto(sd.get_method(), s, sb)
            if err != nil {
                return (nil, err)
            }
        }
    }
    return (ss, nil)
}

function (r: DescsByName).init_methods_from_descriptor_proto(mds: [&descriptorpb::MethodDescriptorProto], parent: protoreflect::Descriptor, sb: &strs::Builder) -> ([filedesc::Method], Error) {
    let mutable ms: [filedesc::Method] = nil
    _ = ms
    let mutable err: Error = nil
    _ = err
    ms = ([filedesc::Method])::with_length(mds.length())
    for (i, md) in mds {
        let mutable m = &ms[i]
        {
            (m.l0, err) = r.make_base(m, parent, md.get_name(), i, sb)
            if err != nil {
                return (nil, err)
            }
        }
        {
            let mutable opts = md.get_options()
            if opts != nil {
                opts = assert_as<&descriptorpb::MethodOptions>(proto::clone(opts))
                m.l1.options = function() -> protoreflect::ProtoMessage {
                    return opts
                }
            }
        }
        m.l1.is_streaming_client = md.get_client_streaming()
        m.l1.is_streaming_server = md.get_server_streaming()
    }
    return (ms, nil)
}

function (mutable r: DescsByName).make_base(child: protoreflect::Descriptor, parent: protoreflect::Descriptor, name: string, idx: integer, sb: &strs::Builder) -> (filedesc::BaseL0, Error) {
    if not (name as protoreflect::Name).is_valid() {
        return (filedesc::BaseL0 {}, errors::new("descriptor %q has an invalid nested name: %q", parent.full_name(), name))
    }
    let mutable full_name: protoreflect::FullName = ""
    {
        let (_, ok) = try_as<protoreflect::EnumDescriptor>(parent)
        if ok {
            full_name = sb.append_full_name(parent.full_name().parent(), (name as protoreflect::Name))
        } else {
            full_name = sb.append_full_name(parent.full_name(), (name as protoreflect::Name))
        }
    }
    {
        let (_, ok_1) = r[full_name]
        if ok_1 {
            return (filedesc::BaseL0 {}, errors::new("descriptor %q already declared", full_name))
        }
    }
    r[full_name] = child
    return (filedesc::BaseL0 { full_name: full_name, parent_file: assert_as<&filedesc::File>(parent.parent_file()), parent: parent, index: idx }, nil)
}
