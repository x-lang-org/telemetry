// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module impl

import reflect
import "google.golang.org/protobuf/internal/descopts"
import "google.golang.org/protobuf/internal/encoding/messageset"
import "google.golang.org/protobuf/internal/encoding/tag" as ptag
import "google.golang.org/protobuf/internal/filedesc"
import "google.golang.org/protobuf/internal/pragma"
import "google.golang.org/protobuf/reflect/protoreflect"
import "google.golang.org/protobuf/reflect/protoregistry"
import "google.golang.org/protobuf/runtime/protoiface"

function (mutable xi: &ExtensionInfo).init_to_legacy() {
    let xd = xi.desc
    let mutable parent: protoiface::MessageV1 = nil
    let message_name = xd.containing_message().full_name()
    {
        let (mt, _) = protoregistry::global_types.find_message_by_name(message_name)
        if mt != nil {
            let mv = mt.new().interface()
            let mutable t = reflect::type_of(mv)
            {
                let (mv_1, ok) = try_as<Unwrapper>(mv)
                if ok {
                    t = reflect::type_of(mv_1.proto_unwrap())
                }
            }
            let mz = reflect::zero(t).interface()
            {
                let (mz_1, ok_1) = try_as<protoiface::MessageV1>(mz)
                if ok_1 {
                    parent = mz_1
                }
            }
        }
    }
    let mutable ext_type = xi.go_type
    when ext_type.kind() is {
        reflect::BOOL | reflect::INT32 | reflect::INT64 | reflect::UINT32 | reflect::UINT64 | reflect::FLOAT32 | reflect::FLOAT64 | reflect::STRING => {
            ext_type = reflect::ptr_to(ext_type)
        }
    }
    let mutable enum_name: string = ""
    if xd.kind() == protoreflect::ENUM_KIND {
        enum_name = legacy_enum_name(xd.enum())
    }
    let mutable filename: string = ""
    {
        let fd = xd.parent_file()
        if fd != nil {
            filename = fd.path()
        }
    }
    let mutable name = xd.full_name()
    if messageset::is_message_set_extension(xd) {
        name = name.parent()
    }
    xi.extended_type = parent
    xi.extension_type = reflect::zero(ext_type).interface()
    xi.field = (xd.number() as int32)
    xi.name = (name as string)
    xi.tag = ptag::marshal(xd, enum_name)
    xi.filename = filename
}

// initFromLegacy initializes an ExtensionInfo from
// the contents of the deprecated exported fields of the type.
function (mutable xi: &ExtensionInfo).init_from_legacy() {
    if (xi.extended_type == nil) or (xi.extension_type == nil) {
        let mutable xd = PlaceholderExtension { name_field: (xi.name as protoreflect::FullName), number_field: (xi.field as protoreflect::FieldNumber) }
        xi.desc = ExtensionTypeDescriptor { ExtensionDescriptor: xd, xi: xi }
        return
    }
    let mutable ed: protoreflect::EnumDescriptor = nil
    let mutable md: protoreflect::MessageDescriptor = nil
    let mutable t = reflect::type_of(xi.extension_type)
    let is_optional = (t.kind() == reflect::PTR) and (t.elem().kind() != reflect::STRUCT)
    let is_repeated = (t.kind() == reflect::SLICE) and (t.elem().kind() != reflect::UINT8)
    if is_optional or is_repeated {
        t = t.elem()
    }
    when reflect::zero(t).interface() is {
        protoreflect::Enum as v => {
            ed = v.descriptor()
        }
        EnumV1 => {
            ed = legacy_load_enum_desc(t)
        }
        protoreflect::ProtoMessage as v => {
            md = v.proto_reflect().descriptor()
        }
        MessageV1 => {
            md = legacy_load_message_desc(t)
        }
    }
    let mutable evs: protoreflect::EnumValueDescriptors = nil
    if ed != nil {
        evs = ed.values()
    }
    let fd = assert_as<&filedesc::Field>(ptag::unmarshal(xi.tag, t, evs))
    let mutable xd_1 = &filedesc::Extension { l2: &filedesc::ExtensionL2 {} }
    xd_1.l0.parent_file = filedesc::surrogate_proto2
    xd_1.l0.full_name = (xi.name as protoreflect::FullName)
    xd_1.l1.number = (xi.field as protoreflect::FieldNumber)
    xd_1.l1.cardinality = fd.l1.cardinality
    xd_1.l1.kind = fd.l1.kind
    xd_1.l1.edition_features = fd.l1.edition_features
    xd_1.l2.default = fd.l1.default
    xd_1.l1.extendee = Export {}.message_descriptor_of(xi.extended_type)
    xd_1.l2.enum = ed
    xd_1.l2.message = md
    if messageset::is_message_set(xd_1.l1.extendee) and (md.full_name() == xd_1.l0.full_name) {
        xd_1.l0.full_name = xd_1.l0.full_name.append(messageset::EXTENSION_NAME)
    }
    let mutable tt = reflect::type_of(xi.extension_type)
    if is_optional {
        tt = tt.elem()
    }
    xi.go_type = tt
    xi.desc = ExtensionTypeDescriptor { ExtensionDescriptor: xd_1, xi: xi }
}

struct PlaceholderExtension {
    name_field: protoreflect::FullName,
    number_field: protoreflect::FieldNumber,
}

export function (x: PlaceholderExtension).parent_file() -> protoreflect::FileDescriptor {
    return nil
}

export function (x: PlaceholderExtension).parent() -> protoreflect::Descriptor {
    return nil
}

export function (x: PlaceholderExtension).index() -> integer {
    return 0
}

export function (x: PlaceholderExtension).syntax() -> protoreflect::Syntax {
    return 0
}

export function (x: PlaceholderExtension).name() -> protoreflect::Name {
    return x.name_field.name()
}

export function (x: PlaceholderExtension).full_name() -> protoreflect::FullName {
    return x.name_field
}

export function (x: PlaceholderExtension).is_placeholder() -> boolean {
    return true
}

export function (x: PlaceholderExtension).options() -> protoreflect::ProtoMessage {
    return descopts::field
}

export function (x: PlaceholderExtension).number() -> protoreflect::FieldNumber {
    return x.number_field
}

export function (x: PlaceholderExtension).cardinality() -> protoreflect::Cardinality {
    return 0
}

export function (x: PlaceholderExtension).kind() -> protoreflect::Kind {
    return 0
}

export function (x: PlaceholderExtension).has_json_name() -> boolean {
    return false
}

export function (x: PlaceholderExtension).json_name() -> string {
    return "[" + (x.name_field as string) + "]"
}

export function (x: PlaceholderExtension).text_name() -> string {
    return "[" + (x.name_field as string) + "]"
}

export function (x: PlaceholderExtension).has_presence() -> boolean {
    return false
}

export function (x: PlaceholderExtension).has_optional_keyword() -> boolean {
    return false
}

export function (x: PlaceholderExtension).is_extension() -> boolean {
    return true
}

export function (x: PlaceholderExtension).is_weak() -> boolean {
    return false
}

export function (x: PlaceholderExtension).is_lazy() -> boolean {
    return false
}

export function (x: PlaceholderExtension).is_packed() -> boolean {
    return false
}

export function (x: PlaceholderExtension).is_list() -> boolean {
    return false
}

export function (x: PlaceholderExtension).is_map() -> boolean {
    return false
}

export function (x: PlaceholderExtension).map_key() -> protoreflect::FieldDescriptor {
    return nil
}

export function (x: PlaceholderExtension).map_value() -> protoreflect::FieldDescriptor {
    return nil
}

export function (x: PlaceholderExtension).has_default() -> boolean {
    return false
}

export function (x: PlaceholderExtension).default() -> protoreflect::Value {
    return protoreflect::Value {}
}

export function (x: PlaceholderExtension).default_enum_value() -> protoreflect::EnumValueDescriptor {
    return nil
}

export function (x: PlaceholderExtension).containing_oneof() -> protoreflect::OneofDescriptor {
    return nil
}

export function (x: PlaceholderExtension).containing_message() -> protoreflect::MessageDescriptor {
    return nil
}

export function (x: PlaceholderExtension).enum() -> protoreflect::EnumDescriptor {
    return nil
}

export function (x: PlaceholderExtension).message() -> protoreflect::MessageDescriptor {
    return nil
}

export function (x: PlaceholderExtension).proto_type(_: protoreflect::FieldDescriptor) {
    return
}

export function (x: PlaceholderExtension).proto_internal(_: pragma::DoNotImplement) {
    return
}
