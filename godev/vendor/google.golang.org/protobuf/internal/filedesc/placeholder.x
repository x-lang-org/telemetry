// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module filedesc

import "google.golang.org/protobuf/internal/descopts"
import "google.golang.org/protobuf/internal/pragma"
import "google.golang.org/protobuf/reflect/protoreflect"

let empty_names = &Names {}
let empty_enum_ranges = &EnumRanges {}
let empty_field_ranges = &FieldRanges {}
let empty_field_numbers = &FieldNumbers {}
let empty_source_locations = &SourceLocations {}
let empty_files = new(FileImports)
let empty_messages = &Messages {}
let empty_fields = &Fields {}
let empty_oneofs = &Oneofs {}
let empty_enums = &Enums {}
let empty_enum_values = &EnumValues {}
let empty_extensions = &Extensions {}
let empty_services = &Services {}

// PlaceholderFile is a placeholder, representing only the file path.
export type PlaceholderFile = string

export function (f: PlaceholderFile).parent_file() -> protoreflect::FileDescriptor {
    return f
}

export function (f: PlaceholderFile).parent() -> protoreflect::Descriptor {
    return nil
}

export function (f: PlaceholderFile).index() -> integer {
    return 0
}

export function (f: PlaceholderFile).syntax() -> protoreflect::Syntax {
    return 0
}

export function (f: PlaceholderFile).name() -> protoreflect::Name {
    return ""
}

export function (f: PlaceholderFile).full_name() -> protoreflect::FullName {
    return ""
}

export function (f: PlaceholderFile).is_placeholder() -> boolean {
    return true
}

export function (f: PlaceholderFile).options() -> protoreflect::ProtoMessage {
    return descopts::file
}

export function (f: PlaceholderFile).path() -> string {
    return (f as string)
}

export function (f: PlaceholderFile).package() -> protoreflect::FullName {
    return ""
}

export function (f: PlaceholderFile).imports() -> protoreflect::FileImports {
    return empty_files
}

export function (f: PlaceholderFile).messages() -> protoreflect::MessageDescriptors {
    return empty_messages
}

export function (f: PlaceholderFile).enums() -> protoreflect::EnumDescriptors {
    return empty_enums
}

export function (f: PlaceholderFile).extensions() -> protoreflect::ExtensionDescriptors {
    return empty_extensions
}

export function (f: PlaceholderFile).services() -> protoreflect::ServiceDescriptors {
    return empty_services
}

export function (f: PlaceholderFile).source_locations() -> protoreflect::SourceLocations {
    return empty_source_locations
}

export function (f: PlaceholderFile).proto_type(_: protoreflect::FileDescriptor) {
    return
}

export function (f: PlaceholderFile).proto_internal(_: pragma::DoNotImplement) {
    return
}

// PlaceholderEnum is a placeholder, representing only the full name.
export type PlaceholderEnum = protoreflect::FullName

export function (e: PlaceholderEnum).parent_file() -> protoreflect::FileDescriptor {
    return nil
}

export function (e: PlaceholderEnum).parent() -> protoreflect::Descriptor {
    return nil
}

export function (e: PlaceholderEnum).index() -> integer {
    return 0
}

export function (e: PlaceholderEnum).syntax() -> protoreflect::Syntax {
    return 0
}

export function (e: PlaceholderEnum).name() -> protoreflect::Name {
    return (e as protoreflect::FullName).name()
}

export function (e: PlaceholderEnum).full_name() -> protoreflect::FullName {
    return (e as protoreflect::FullName)
}

export function (e: PlaceholderEnum).is_placeholder() -> boolean {
    return true
}

export function (e: PlaceholderEnum).options() -> protoreflect::ProtoMessage {
    return descopts::enum
}

export function (e: PlaceholderEnum).values() -> protoreflect::EnumValueDescriptors {
    return empty_enum_values
}

export function (e: PlaceholderEnum).reserved_names() -> protoreflect::Names {
    return empty_names
}

export function (e: PlaceholderEnum).reserved_ranges() -> protoreflect::EnumRanges {
    return empty_enum_ranges
}

export function (e: PlaceholderEnum).is_closed() -> boolean {
    return false
}

export function (e: PlaceholderEnum).proto_type(_: protoreflect::EnumDescriptor) {
    return
}

export function (e: PlaceholderEnum).proto_internal(_: pragma::DoNotImplement) {
    return
}

// PlaceholderEnumValue is a placeholder, representing only the full name.
export type PlaceholderEnumValue = protoreflect::FullName

export function (e: PlaceholderEnumValue).parent_file() -> protoreflect::FileDescriptor {
    return nil
}

export function (e: PlaceholderEnumValue).parent() -> protoreflect::Descriptor {
    return nil
}

export function (e: PlaceholderEnumValue).index() -> integer {
    return 0
}

export function (e: PlaceholderEnumValue).syntax() -> protoreflect::Syntax {
    return 0
}

export function (e: PlaceholderEnumValue).name() -> protoreflect::Name {
    return (e as protoreflect::FullName).name()
}

export function (e: PlaceholderEnumValue).full_name() -> protoreflect::FullName {
    return (e as protoreflect::FullName)
}

export function (e: PlaceholderEnumValue).is_placeholder() -> boolean {
    return true
}

export function (e: PlaceholderEnumValue).options() -> protoreflect::ProtoMessage {
    return descopts::enum_value
}

export function (e: PlaceholderEnumValue).number() -> protoreflect::EnumNumber {
    return 0
}

export function (e: PlaceholderEnumValue).proto_type(_: protoreflect::EnumValueDescriptor) {
    return
}

export function (e: PlaceholderEnumValue).proto_internal(_: pragma::DoNotImplement) {
    return
}

// PlaceholderMessage is a placeholder, representing only the full name.
export type PlaceholderMessage = protoreflect::FullName

export function (m: PlaceholderMessage).parent_file() -> protoreflect::FileDescriptor {
    return nil
}

export function (m: PlaceholderMessage).parent() -> protoreflect::Descriptor {
    return nil
}

export function (m: PlaceholderMessage).index() -> integer {
    return 0
}

export function (m: PlaceholderMessage).syntax() -> protoreflect::Syntax {
    return 0
}

export function (m: PlaceholderMessage).name() -> protoreflect::Name {
    return (m as protoreflect::FullName).name()
}

export function (m: PlaceholderMessage).full_name() -> protoreflect::FullName {
    return (m as protoreflect::FullName)
}

export function (m: PlaceholderMessage).is_placeholder() -> boolean {
    return true
}

export function (m: PlaceholderMessage).options() -> protoreflect::ProtoMessage {
    return descopts::message
}

export function (m: PlaceholderMessage).is_map_entry() -> boolean {
    return false
}

export function (m: PlaceholderMessage).fields() -> protoreflect::FieldDescriptors {
    return empty_fields
}

export function (m: PlaceholderMessage).oneofs() -> protoreflect::OneofDescriptors {
    return empty_oneofs
}

export function (m: PlaceholderMessage).reserved_names() -> protoreflect::Names {
    return empty_names
}

export function (m: PlaceholderMessage).reserved_ranges() -> protoreflect::FieldRanges {
    return empty_field_ranges
}

export function (m: PlaceholderMessage).required_numbers() -> protoreflect::FieldNumbers {
    return empty_field_numbers
}

export function (m: PlaceholderMessage).extension_ranges() -> protoreflect::FieldRanges {
    return empty_field_ranges
}

export function (m: PlaceholderMessage).extension_range_options(_: integer) -> protoreflect::ProtoMessage {
    panic("index out of range")
}

export function (m: PlaceholderMessage).messages() -> protoreflect::MessageDescriptors {
    return empty_messages
}

export function (m: PlaceholderMessage).enums() -> protoreflect::EnumDescriptors {
    return empty_enums
}

export function (m: PlaceholderMessage).extensions() -> protoreflect::ExtensionDescriptors {
    return empty_extensions
}

export function (m: PlaceholderMessage).proto_type(_: protoreflect::MessageDescriptor) {
    return
}

export function (m: PlaceholderMessage).proto_internal(_: pragma::DoNotImplement) {
    return
}
