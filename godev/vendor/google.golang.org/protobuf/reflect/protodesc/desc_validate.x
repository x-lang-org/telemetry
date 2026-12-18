// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module protodesc

import strings
import unicode
import "google.golang.org/protobuf/encoding/protowire"
import "google.golang.org/protobuf/internal/errors"
import "google.golang.org/protobuf/internal/filedesc"
import "google.golang.org/protobuf/internal/flags"
import "google.golang.org/protobuf/internal/genid"
import "google.golang.org/protobuf/internal/strs"
import "google.golang.org/protobuf/reflect/protoreflect"
import "google.golang.org/protobuf/types/descriptorpb"

function validate_enum_declarations(es: [filedesc::Enum], eds: [&descriptorpb::EnumDescriptorProto]) -> Error {
    for (i, ed) in eds {
        let e = &es[i]
        {
            let err = e.l2.reserved_names.check_valid()
            if err != nil {
                return errors::new("enum %q reserved names has %v", e.full_name(), err)
            }
        }
        {
            let err_1 = e.l2.reserved_ranges.check_valid()
            if err_1 != nil {
                return errors::new("enum %q reserved ranges has %v", e.full_name(), err_1)
            }
        }
        if ed.get_value().length() == 0 {
            return errors::new("enum %q must contain at least one value declaration", e.full_name())
        }
        let allow_alias = ed.get_options().get_allow_alias()
        let mutable found_alias = false
        {
            let mutable i_1 = 0
            while i_1 < e.values().len() {
                let v1 = e.values().get(i_1)
                {
                    let v2 = e.values().by_number(v1.number())
                    if v1 != v2 {
                        found_alias = true
                        if not allow_alias {
                            return errors::new("enum %q has conflicting non-aliased values on number %d: %q with %q", e.full_name(), v1.number(), v1.name(), v2.name())
                        }
                    }
                }
                i_1 += 1
            }
        }
        if allow_alias and not found_alias {
            return errors::new("enum %q allows aliases, but none were found", e.full_name())
        }
        if not e.is_closed() {
            {
                let v = e.values().get(0)
                if v.number() != 0 {
                    return errors::new("enum %q using open semantics must have zero number for the first value", v.full_name())
                }
            }
            let mutable names = ({string: protoreflect::EnumValueDescriptor})::new()
            let prefix = strings::replace(strings::to_lower((e.name() as string)), "_", "", -1)
            {
                let mutable i_2 = 0
                while i_2 < e.values().len() {
                    let v1_1 = e.values().get(i_2)
                    let s = strs::enum_value_name(strs::trim_enum_prefix((v1_1.name() as string), prefix))
                    {
                        let (v2_1, ok) = names[s]
                        if ok and (v1_1.number() != v2_1.number()) {
                            return errors::new("enum %q using open semantics has conflict: %q with %q", e.full_name(), v1_1.name(), v2_1.name())
                        }
                    }
                    names[s] = v1_1
                    i_2 += 1
                }
            }
        }
        for (j, vd) in ed.get_value() {
            let v_1 = &e.l2.values.list[j]
            if vd.number == nil {
                return errors::new("enum value %q must have a specified number", v_1.full_name())
            }
            if e.l2.reserved_names.has(v_1.name()) {
                return errors::new("enum value %q must not use reserved name", v_1.full_name())
            }
            if e.l2.reserved_ranges.has(v_1.number()) {
                return errors::new("enum value %q must not use reserved number %d", v_1.full_name(), v_1.number())
            }
        }
    }
    return nil
}

function validate_message_declarations(file: &filedesc::File, ms: [filedesc::Message], mds: [&descriptorpb::DescriptorProto]) -> Error {
    let is_proto3 = file.l1.edition == from_edition_proto(descriptorpb::EDITION_EDITION_PROTO3)
    for (i, md) in mds {
        let m = &ms[i]
        let is_message_set = md.get_options().get_message_set_wire_format()
        {
            let err = m.l2.reserved_names.check_valid()
            if err != nil {
                return errors::new("message %q reserved names has %v", m.full_name(), err)
            }
        }
        {
            let err_1 = m.l2.reserved_ranges.check_valid(is_message_set)
            if err_1 != nil {
                return errors::new("message %q reserved ranges has %v", m.full_name(), err_1)
            }
        }
        {
            let err_2 = m.l2.extension_ranges.check_valid(is_message_set)
            if err_2 != nil {
                return errors::new("message %q extension ranges has %v", m.full_name(), err_2)
            }
        }
        {
            let err_3 = (*filedesc::FieldRanges).check_overlap(&m.l2.reserved_ranges, &m.l2.extension_ranges)
            if err_3 != nil {
                return errors::new("message %q reserved and extension ranges has %v", m.full_name(), err_3)
            }
        }
        {
            let mutable i_1 = 0
            while i_1 < m.fields().len() {
                let f1 = m.fields().get(i_1)
                {
                    let f2 = m.fields().by_number(f1.number())
                    if f1 != f2 {
                        return errors::new("message %q has conflicting fields: %q with %q", m.full_name(), f1.name(), f2.name())
                    }
                }
                i_1 += 1
            }
        }
        if is_message_set and not flags::PROTO_LEGACY {
            return errors::new("message %q is a MessageSet, which is a legacy proto1 feature that is no longer supported", m.full_name())
        }
        if is_message_set and (is_proto3 or (m.fields().len() > 0) or (m.extension_ranges().len() == 0)) {
            return errors::new("message %q is an invalid proto1 MessageSet", m.full_name())
        }
        if is_proto3 {
            if m.extension_ranges().len() > 0 {
                return errors::new("message %q using proto3 semantics cannot have extension ranges", m.full_name())
            }
        }
        for (j, fd) in md.get_field() {
            let f = &m.l2.fields.list[j]
            if m.l2.reserved_names.has(f.name()) {
                return errors::new("message field %q must not use reserved name", f.full_name())
            }
            if not f.number().is_valid() {
                return errors::new("message field %q has an invalid number: %d", f.full_name(), f.number())
            }
            if not f.cardinality().is_valid() {
                return errors::new("message field %q has an invalid cardinality: %d", f.full_name(), f.cardinality())
            }
            if m.l2.reserved_ranges.has(f.number()) {
                return errors::new("message field %q must not use reserved number %d", f.full_name(), f.number())
            }
            if m.l2.extension_ranges.has(f.number()) {
                return errors::new("message field %q with number %d in extension range", f.full_name(), f.number())
            }
            if fd.extendee != nil {
                return errors::new("message field %q may not have extendee: %q", f.full_name(), fd.get_extendee())
            }
            if f.l1.is_proto3_optional {
                if not is_proto3 {
                    return errors::new("message field %q under proto3 optional semantics must be specified in the proto3 syntax", f.full_name())
                }
                if f.cardinality() != protoreflect::OPTIONAL {
                    return errors::new("message field %q under proto3 optional semantics must have optional cardinality", f.full_name())
                }
                if (f.containing_oneof() != nil) and (f.containing_oneof().fields().len() != 1) {
                    return errors::new("message field %q under proto3 optional semantics must be within a single element oneof", f.full_name())
                }
            }
            if f.is_packed() and not is_packable(f) {
                return errors::new("message field %q is not packable", f.full_name())
            }
            {
                let err_4 = check_valid_group(file, f)
                if err_4 != nil {
                    return errors::new("message field %q is an invalid group: %v", f.full_name(), err_4)
                }
            }
            {
                let err_5 = check_valid_map(f)
                if err_5 != nil {
                    return errors::new("message field %q is an invalid map: %v", f.full_name(), err_5)
                }
            }
            if is_proto3 {
                if f.cardinality() == protoreflect::REQUIRED {
                    return errors::new("message field %q using proto3 semantics cannot be required", f.full_name())
                }
                if (f.enum() != nil) and not f.enum().is_placeholder() and f.enum().is_closed() {
                    return errors::new("message field %q using proto3 semantics may only depend on open enums", f.full_name())
                }
            }
            if (f.cardinality() == protoreflect::OPTIONAL) and not f.has_presence() and (f.enum() != nil) and not f.enum().is_placeholder() and f.enum().is_closed() {
                return errors::new("message field %q with implicit presence may only use open enums", f.full_name())
            }
        }
        let mutable seen_synthetic = false
        for j_1 in 0..<md.get_oneof_decl().length() {
            let o = &m.l2.oneofs.list[j_1]
            if o.fields().len() == 0 {
                return errors::new("message oneof %q must contain at least one field declaration", o.full_name())
            }
            {
                let n = o.fields().len()
                if (n - 1) != (o.fields().get(n - 1).index() - o.fields().get(0).index()) {
                    return errors::new("message oneof %q must have consecutively declared fields", o.full_name())
                }
            }
            if o.is_synthetic() {
                seen_synthetic = true
                continue
            }
            if not o.is_synthetic() and seen_synthetic {
                return errors::new("message oneof %q must be declared before synthetic oneofs", o.full_name())
            }
            {
                let mutable i_2 = 0
                while i_2 < o.fields().len() {
                    let f_1 = o.fields().get(i_2)
                    if f_1.cardinality() != protoreflect::OPTIONAL {
                        return errors::new("message field %q belongs in a oneof and must be optional", f_1.full_name())
                    }
                    i_2 += 1
                }
            }
        }
        {
            let err_6 = validate_enum_declarations(m.l1.enums.list, md.get_enum_type())
            if err_6 != nil {
                return err_6
            }
        }
        {
            let err_7 = validate_message_declarations(file, m.l1.messages.list, md.get_nested_type())
            if err_7 != nil {
                return err_7
            }
        }
        {
            let err_8 = validate_extension_declarations(file, m.l1.extensions.list, md.get_extension())
            if err_8 != nil {
                return err_8
            }
        }
    }
    return nil
}

function validate_extension_declarations(f: &filedesc::File, xs: [filedesc::Extension], xds: [&descriptorpb::FieldDescriptorProto]) -> Error {
    for (i, xd) in xds {
        let x = &xs[i]
        {
            let n = x.number()
            if (n < 0) or ((protowire::FIRST_RESERVED_NUMBER <= n) and (n <= protowire::LAST_RESERVED_NUMBER)) {
                return errors::new("extension field %q has an invalid number: %d", x.full_name(), x.number())
            }
        }
        if not x.cardinality().is_valid() or (x.cardinality() == protoreflect::REQUIRED) {
            return errors::new("extension field %q has an invalid cardinality: %d", x.full_name(), x.cardinality())
        }
        if xd.json_name != nil {
            if xd.get_json_name() != strs::json_camel_case((x.name() as string)) {
                return errors::new("extension field %q may not have an explicitly set JSON name: %q", x.full_name(), xd.get_json_name())
            }
        }
        if xd.oneof_index != nil {
            return errors::new("extension field %q may not be part of a oneof", x.full_name())
        }
        {
            let md = x.containing_message()
            if not md.is_placeholder() {
                if not md.extension_ranges().has(x.number()) {
                    return errors::new("extension field %q extends %q with non-extension field number: %d", x.full_name(), md.full_name(), x.number())
                }
                let is_message_set = assert_as<&descriptorpb::MessageOptions>(md.options()).get_message_set_wire_format()
                if is_message_set and not is_optional_message(x) {
                    return errors::new("extension field %q extends MessageSet and must be an optional message", x.full_name())
                }
                if not is_message_set and not x.number().is_valid() {
                    return errors::new("extension field %q has an invalid number: %d", x.full_name(), x.number())
                }
            }
        }
        if x.is_packed() and not is_packable(x) {
            return errors::new("extension field %q is not packable", x.full_name())
        }
        {
            let err = check_valid_group(f, x)
            if err != nil {
                return errors::new("extension field %q is an invalid group: %v", x.full_name(), err)
            }
        }
        {
            let md_1 = x.message()
            if (md_1 != nil) and md_1.is_map_entry() {
                return errors::new("extension field %q cannot be a map entry", x.full_name())
            }
        }
        if f.l1.edition == from_edition_proto(descriptorpb::EDITION_EDITION_PROTO3) {
            when x.containing_message().full_name() is {
                (nil as (&descriptorpb::FileOptions)).proto_reflect().descriptor().full_name() => {
                }
                (nil as (&descriptorpb::EnumOptions)).proto_reflect().descriptor().full_name() => {
                }
                (nil as (&descriptorpb::EnumValueOptions)).proto_reflect().descriptor().full_name() => {
                }
                (nil as (&descriptorpb::MessageOptions)).proto_reflect().descriptor().full_name() => {
                }
                (nil as (&descriptorpb::FieldOptions)).proto_reflect().descriptor().full_name() => {
                }
                (nil as (&descriptorpb::OneofOptions)).proto_reflect().descriptor().full_name() => {
                }
                (nil as (&descriptorpb::ExtensionRangeOptions)).proto_reflect().descriptor().full_name() => {
                }
                (nil as (&descriptorpb::ServiceOptions)).proto_reflect().descriptor().full_name() => {
                }
                (nil as (&descriptorpb::MethodOptions)).proto_reflect().descriptor().full_name() => {
                }
                _ => {
                    return errors::new("extension field %q cannot be declared in proto3 unless extended descriptor options", x.full_name())
                }
            }
        }
    }
    return nil
}

// isOptionalMessage reports whether this is an optional message.
// If the kind is unknown, it is assumed to be a message.
function is_optional_message(fd: protoreflect::FieldDescriptor) -> boolean {
    return ((fd.kind() == 0) or (fd.kind() == protoreflect::MESSAGE_KIND)) and (fd.cardinality() == protoreflect::OPTIONAL)
}

// isPackable checks whether the pack option can be specified.
function is_packable(fd: protoreflect::FieldDescriptor) -> boolean {
    when fd.kind() is {
        protoreflect::STRING_KIND | protoreflect::BYTES_KIND | protoreflect::MESSAGE_KIND | protoreflect::GROUP_KIND => {
            return false
        }
    }
    return fd.is_list()
}

// checkValidGroup reports whether fd is a valid group according to the same
// rules that protoc imposes.
function check_valid_group(f: &filedesc::File, fd: protoreflect::FieldDescriptor) -> Error {
    let md = fd.message()
    when {
        (fd.kind() != protoreflect::GROUP_KIND) => {
            return nil
        }
        (f.l1.edition == from_edition_proto(descriptorpb::EDITION_EDITION_PROTO3)) => {
            return errors::new("invalid under proto3 semantics")
        }
        ((md == nil) or md.is_placeholder()) => {
            return errors::new("message must be resolvable")
        }
    }
    if f.l1.edition < from_edition_proto(descriptorpb::EDITION_EDITION2023) {
        when {
            (fd.full_name().parent() != md.full_name().parent()) => {
                return errors::new("message and field must be declared in the same scope")
            }
            not unicode::is_upper((md.name()[0] as character)) => {
                return errors::new("message name must start with an uppercase")
            }
            (fd.name() != (strings::to_lower((md.name() as string)) as protoreflect::Name)) => {
                return errors::new("field name must be lowercased form of the message name")
            }
        }
    }
    return nil
}

// checkValidMap checks whether the field is a valid map according to the same
// rules that protoc imposes.
// See protoc v3.8.0: src/google/protobuf/descriptor.cc:6045-6115
function check_valid_map(fd: protoreflect::FieldDescriptor) -> Error {
    let md = fd.message()
    when {
        ((md == nil) or not md.is_map_entry()) => {
            return nil
        }
        (fd.full_name().parent() != md.full_name().parent()) => {
            return errors::new("message and field must be declared in the same scope")
        }
        (md.name() != (strs::map_entry_name((fd.name() as string)) as protoreflect::Name)) => {
            return errors::new("incorrect implicit map entry name")
        }
        (fd.cardinality() != protoreflect::REPEATED) => {
            return errors::new("field must be repeated")
        }
        (md.fields().len() != 2) => {
            return errors::new("message must have exactly two fields")
        }
        (md.extension_ranges().len() > 0) => {
            return errors::new("message must not have any extension ranges")
        }
        ((md.enums().len() + md.messages().len() + md.extensions().len()) > 0) => {
            return errors::new("message must not have any nested declarations")
        }
    }
    let kf = md.fields().get(0)
    let vf = md.fields().get(1)
    when {
        ((kf.name() != genid::MAP_ENTRY_KEY_FIELD_NAME) or (kf.number() != genid::MAP_ENTRY_KEY_FIELD_NUMBER) or (kf.cardinality() != protoreflect::OPTIONAL) or (kf.containing_oneof() != nil) or kf.has_default()) => {
            return errors::new("invalid key field")
        }
        ((vf.name() != genid::MAP_ENTRY_VALUE_FIELD_NAME) or (vf.number() != genid::MAP_ENTRY_VALUE_FIELD_NUMBER) or (vf.cardinality() != protoreflect::OPTIONAL) or (vf.containing_oneof() != nil) or vf.has_default()) => {
            return errors::new("invalid value field")
        }
    }
    when kf.kind() is {
        protoreflect::BOOL_KIND => {
        }
        protoreflect::INT32_KIND | protoreflect::SINT32_KIND | protoreflect::SFIXED32_KIND => {
        }
        protoreflect::INT64_KIND | protoreflect::SINT64_KIND | protoreflect::SFIXED64_KIND => {
        }
        protoreflect::UINT32_KIND | protoreflect::FIXED32_KIND => {
        }
        protoreflect::UINT64_KIND | protoreflect::FIXED64_KIND => {
        }
        protoreflect::STRING_KIND => {
        }
        _ => {
            return errors::new("invalid key kind: %v", kf.kind())
        }
    }
    {
        let e = vf.enum()
        if (e != nil) and (e.values().len() > 0) and (e.values().get(0).number() != 0) {
            return errors::new("map enum value must have zero number for the first value")
        }
    }
    return nil
}
