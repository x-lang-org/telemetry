// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Package tag marshals and unmarshals the legacy struct tags as generated
// by historical versions of protoc-gen-go.

module tag

import reflect
import strconv
import strings
import "google.golang.org/protobuf/internal/encoding/defval"
import "google.golang.org/protobuf/internal/filedesc"
import "google.golang.org/protobuf/internal/strs"
import "google.golang.org/protobuf/reflect/protoreflect"

let byte_type = reflect::type_of((0 as byte))

// Unmarshal decodes the tag into a prototype.Field.
//
// The goType is needed to determine the original protoreflect.Kind since the
// tag does not record sufficient information to determine that.
// The type is the underlying field type (e.g., a repeated field may be
// represented by []T, but the Go type passed in is just T).
// A list of enum value descriptors must be provided for enum fields.
// This does not populate the Enum or Message.
//
// This function is a best effort attempt; parsing errors are ignored.
export function unmarshal(mutable tag: string, go_type: reflect::Type, evs: protoreflect::EnumValueDescriptors) -> protoreflect::FieldDescriptor {
    let mutable f = &filedesc::Field {}
    f.l0.parent_file = filedesc::surrogate_proto2
    let mutable packed = false
    while tag.length() > 0 {
        let mutable i = strings::index_byte(tag, ',')
        if i < 0 {
            i = tag.length()
        }
        {
            let mutable s = tag[..<i]
            when {
                strings::has_prefix(s, "name=") => {
                    f.l0.full_name = (s["name=".length()..] as protoreflect::FullName)
                }
                (strings::trim(s, "0123456789") == "") => {
                    let (n, _) = strconv::parse_uint(s, 10, 32)
                    f.l1.number = (n as protoreflect::FieldNumber)
                }
                (s == "opt") => {
                    f.l1.cardinality = protoreflect::OPTIONAL
                }
                (s == "req") => {
                    f.l1.cardinality = protoreflect::REQUIRED
                }
                (s == "rep") => {
                    f.l1.cardinality = protoreflect::REPEATED
                }
                (s == "varint") => {
                    when go_type.kind() is {
                        reflect::BOOL => {
                            f.l1.kind = protoreflect::BOOL_KIND
                        }
                        reflect::INT32 => {
                            f.l1.kind = protoreflect::INT32_KIND
                        }
                        reflect::INT64 => {
                            f.l1.kind = protoreflect::INT64_KIND
                        }
                        reflect::UINT32 => {
                            f.l1.kind = protoreflect::UINT32_KIND
                        }
                        reflect::UINT64 => {
                            f.l1.kind = protoreflect::UINT64_KIND
                        }
                    }
                }
                (s == "zigzag32") => {
                    if go_type.kind() == reflect::INT32 {
                        f.l1.kind = protoreflect::SINT32_KIND
                    }
                }
                (s == "zigzag64") => {
                    if go_type.kind() == reflect::INT64 {
                        f.l1.kind = protoreflect::SINT64_KIND
                    }
                }
                (s == "fixed32") => {
                    when go_type.kind() is {
                        reflect::INT32 => {
                            f.l1.kind = protoreflect::SFIXED32_KIND
                        }
                        reflect::UINT32 => {
                            f.l1.kind = protoreflect::FIXED32_KIND
                        }
                        reflect::FLOAT32 => {
                            f.l1.kind = protoreflect::FLOAT_KIND
                        }
                    }
                }
                (s == "fixed64") => {
                    when go_type.kind() is {
                        reflect::INT64 => {
                            f.l1.kind = protoreflect::SFIXED64_KIND
                        }
                        reflect::UINT64 => {
                            f.l1.kind = protoreflect::FIXED64_KIND
                        }
                        reflect::FLOAT64 => {
                            f.l1.kind = protoreflect::DOUBLE_KIND
                        }
                    }
                }
                (s == "bytes") => {
                    when {
                        (go_type.kind() == reflect::STRING) => {
                            f.l1.kind = protoreflect::STRING_KIND
                        }
                        ((go_type.kind() == reflect::SLICE) and (go_type.elem() == byte_type)) => {
                            f.l1.kind = protoreflect::BYTES_KIND
                        }
                        _ => {
                            f.l1.kind = protoreflect::MESSAGE_KIND
                        }
                    }
                }
                (s == "group") => {
                    f.l1.kind = protoreflect::GROUP_KIND
                }
                strings::has_prefix(s, "enum=") => {
                    f.l1.kind = protoreflect::ENUM_KIND
                }
                strings::has_prefix(s, "json=") => {
                    let json_name = s["json=".length()..]
                    if json_name != strs::json_camel_case((f.l0.full_name.name() as string)) {
                        f.l1.string_name.init_json(json_name)
                    }
                }
                (s == "packed") => {
                    packed = true
                }
                strings::has_prefix(s, "def=") => {
                    (s, i) = (tag["def=".length()..], tag.length())
                    let (v, ev, _) = defval::unmarshal(s, f.l1.kind, evs, defval::GO_TAG)
                    f.l1.default = filedesc::default_value(v, ev)
                }
                (s == "proto3") => {
                    f.l0.parent_file = filedesc::surrogate_proto3
                }
            }
        }
        tag = strings::trim_prefix(tag[i..], ",")
    }
    f.l1.edition_features = f.l0.parent_file.l1.edition_features
    if packed {
        f.l1.edition_features.is_packed = true
    }
    if f.l1.kind == protoreflect::GROUP_KIND {
        f.l0.full_name = (strings::to_lower((f.l0.full_name as string)) as protoreflect::FullName)
    }
    return f
}

// Marshal encodes the protoreflect.FieldDescriptor as a tag.
//
// The enumName must be provided if the kind is an enum.
// Historically, the formulation of the enum "name" was the proto package
// dot-concatenated with the generated Go identifier for the enum type.
// Depending on the context on how Marshal is called, there are different ways
// through which that information is determined. As such it is the caller's
// responsibility to provide a function to obtain that information.
export function marshal(fd: protoreflect::FieldDescriptor, enum_name: string) -> string {
    let mutable tag: [string] = nil
    when fd.kind() is {
        protoreflect::BOOL_KIND | protoreflect::ENUM_KIND | protoreflect::INT32_KIND | protoreflect::UINT32_KIND | protoreflect::INT64_KIND | protoreflect::UINT64_KIND => {
            tag = tag.appending("varint")
        }
        protoreflect::SINT32_KIND => {
            tag = tag.appending("zigzag32")
        }
        protoreflect::SINT64_KIND => {
            tag = tag.appending("zigzag64")
        }
        protoreflect::SFIXED32_KIND | protoreflect::FIXED32_KIND | protoreflect::FLOAT_KIND => {
            tag = tag.appending("fixed32")
        }
        protoreflect::SFIXED64_KIND | protoreflect::FIXED64_KIND | protoreflect::DOUBLE_KIND => {
            tag = tag.appending("fixed64")
        }
        protoreflect::STRING_KIND | protoreflect::BYTES_KIND | protoreflect::MESSAGE_KIND => {
            tag = tag.appending("bytes")
        }
        protoreflect::GROUP_KIND => {
            tag = tag.appending("group")
        }
    }
    tag = tag.appending(strconv::itoa((fd.number() as integer)))
    when fd.cardinality() is {
        protoreflect::OPTIONAL => {
            tag = tag.appending("opt")
        }
        protoreflect::REQUIRED => {
            tag = tag.appending("req")
        }
        protoreflect::REPEATED => {
            tag = tag.appending("rep")
        }
    }
    if fd.is_packed() {
        tag = tag.appending("packed")
    }
    let mutable name = (fd.name() as string)
    if fd.kind() == protoreflect::GROUP_KIND {
        name = (fd.message().name() as string)
    }
    tag = tag.appending("name=" + name)
    {
        let json_name = fd.json_name()
        if (json_name != "") and (json_name != name) and not fd.is_extension() {
            tag = tag.appending("json=" + json_name)
        }
    }
    if (fd.syntax() == protoreflect::PROTO3) and not fd.is_extension() {
        tag = tag.appending("proto3")
    }
    if (fd.kind() == protoreflect::ENUM_KIND) and (enum_name != "") {
        tag = tag.appending("enum=" + enum_name)
    }
    if fd.containing_oneof() != nil {
        tag = tag.appending("oneof")
    }
    if fd.has_default() {
        let (def, _) = defval::marshal(fd.default(), fd.default_enum_value(), fd.kind(), defval::GO_TAG)
        tag = tag.appending("def=" + def)
    }
    return strings::join(tag, ",")
}
