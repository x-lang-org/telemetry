// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module protoreflect

// Descriptor provides a set of accessors that are common to every descriptor.
// Each descriptor type wraps the equivalent google.protobuf.XXXDescriptorProto,
// but provides efficient lookup and immutability.
//
// Each descriptor is comparable. Equality implies that the two types are
// exactly identical. However, it is possible for the same semantically
// identical proto type to be represented by multiple type descriptors.
//
// For example, suppose we have t1 and t2 which are both an [MessageDescriptor].
// If t1 == t2, then the types are definitely equal and all accessors return
// the same information. However, if t1 != t2, then it is still possible that
// they still represent the same proto type (e.g., t1.FullName == t2.FullName).
// This can occur if a descriptor type is created dynamically, or multiple
// versions of the same proto type are accidentally linked into the Go binary.
export interface Descriptor extends DoNotImplement {
    function parent_file() -> FileDescriptor
    function parent() -> Descriptor
    function index() -> integer
    function syntax() -> Syntax
    function name() -> Name
    function full_name() -> FullName
    function is_placeholder() -> boolean
    function options() -> ProtoMessage
}

// FileDescriptor describes the types in a complete proto file and
// corresponds with the google.protobuf.FileDescriptorProto message.
//
// Top-level declarations:
// [EnumDescriptor], [MessageDescriptor], [FieldDescriptor], and/or [ServiceDescriptor].
export interface FileDescriptor extends Descriptor, IsFileDescriptor {
    function path() -> string
    function package() -> FullName
    function imports() -> FileImports
    function enums() -> EnumDescriptors
    function messages() -> MessageDescriptors
    function extensions() -> ExtensionDescriptors
    function services() -> ServiceDescriptors
    function source_locations() -> SourceLocations
}

interface IsFileDescriptor {
    function proto_type(FileDescriptor)
}

// FileImports is a list of file imports.
export interface FileImports extends DoNotImplement {
    function len() -> integer
    function get(i: integer) -> FileImport
}

// FileImport is the declaration for a proto file import.
export struct FileImport {
    export FileDescriptor,
    export is_public: boolean `json:"IsPublic" xml:"IsPublic,xdefault"`,
    export is_weak: boolean `json:"IsWeak" xml:"IsWeak,xdefault"`,
}

// MessageDescriptor describes a message and
// corresponds with the google.protobuf.DescriptorProto message.
//
// Nested declarations:
// [FieldDescriptor], [OneofDescriptor], [FieldDescriptor], [EnumDescriptor],
// and/or [MessageDescriptor].
export interface MessageDescriptor extends Descriptor, IsMessageDescriptor {
    function is_map_entry() -> boolean
    function fields() -> FieldDescriptors
    function oneofs() -> OneofDescriptors
    function reserved_names() -> Names
    function reserved_ranges() -> FieldRanges
    function required_numbers() -> FieldNumbers
    function extension_ranges() -> FieldRanges
    function extension_range_options(i: integer) -> ProtoMessage
    function enums() -> EnumDescriptors
    function messages() -> MessageDescriptors
    function extensions() -> ExtensionDescriptors
}

interface IsMessageDescriptor {
    function proto_type(MessageDescriptor)
}

// MessageType encapsulates a [MessageDescriptor] with a concrete Go implementation.
// It is recommended that implementations of this interface also implement the
// [MessageFieldTypes] interface.
export interface MessageType {
    function new() -> Message
    function zero() -> Message
    function descriptor() -> MessageDescriptor
}

// MessageFieldTypes extends a [MessageType] by providing type information
// regarding enums and messages referenced by the message fields.
export interface MessageFieldTypes extends MessageType {
    function enum(i: integer) -> EnumType
    function message(i: integer) -> MessageType
}

// MessageDescriptors is a list of message declarations.
export interface MessageDescriptors extends DoNotImplement {
    function len() -> integer
    function get(i: integer) -> MessageDescriptor
    function by_name(s: Name) -> MessageDescriptor
}

// FieldDescriptor describes a field within a message and
// corresponds with the google.protobuf.FieldDescriptorProto message.
//
// It is used for both normal fields defined within the parent message
// (e.g., [MessageDescriptor.Fields]) and fields that extend some remote message
// (e.g., [FileDescriptor.Extensions] or [MessageDescriptor.Extensions]).
export interface FieldDescriptor extends Descriptor, IsFieldDescriptor {
    function number() -> FieldNumber
    function cardinality() -> Cardinality
    function kind() -> Kind
    function has_json_name() -> boolean
    function json_name() -> string
    function text_name() -> string
    function has_presence() -> boolean
    function is_extension() -> boolean
    function has_optional_keyword() -> boolean
    function is_weak() -> boolean
    function is_packed() -> boolean
    function is_list() -> boolean
    function is_map() -> boolean
    function map_key() -> FieldDescriptor
    function map_value() -> FieldDescriptor
    function has_default() -> boolean
    function default() -> Value
    function default_enum_value() -> EnumValueDescriptor
    function containing_oneof() -> OneofDescriptor
    function containing_message() -> MessageDescriptor
    function enum() -> EnumDescriptor
    function message() -> MessageDescriptor
}

interface IsFieldDescriptor {
    function proto_type(FieldDescriptor)
}

// FieldDescriptors is a list of field declarations.
export interface FieldDescriptors extends DoNotImplement {
    function len() -> integer
    function get(i: integer) -> FieldDescriptor
    function by_name(s: Name) -> FieldDescriptor
    function by_json_name(s: string) -> FieldDescriptor
    function by_text_name(s: string) -> FieldDescriptor
    function by_number(n: FieldNumber) -> FieldDescriptor
}

// OneofDescriptor describes a oneof field set within a given message and
// corresponds with the google.protobuf.OneofDescriptorProto message.
export interface OneofDescriptor extends Descriptor, IsOneofDescriptor {
    function is_synthetic() -> boolean
    function fields() -> FieldDescriptors
}

interface IsOneofDescriptor {
    function proto_type(OneofDescriptor)
}

// OneofDescriptors is a list of oneof declarations.
export interface OneofDescriptors extends DoNotImplement {
    function len() -> integer
    function get(i: integer) -> OneofDescriptor
    function by_name(s: Name) -> OneofDescriptor
}

// ExtensionDescriptor is an alias of [FieldDescriptor] for documentation.
export alias ExtensionDescriptor = FieldDescriptor

// ExtensionTypeDescriptor is an [ExtensionDescriptor] with an associated [ExtensionType].
export interface ExtensionTypeDescriptor extends ExtensionDescriptor {
    function type() -> ExtensionType
    function descriptor() -> ExtensionDescriptor
}

// ExtensionDescriptors is a list of field declarations.
export interface ExtensionDescriptors extends DoNotImplement {
    function len() -> integer
    function get(i: integer) -> ExtensionDescriptor
    function by_name(s: Name) -> ExtensionDescriptor
}

// ExtensionType encapsulates an [ExtensionDescriptor] with a concrete
// Go implementation. The nested field descriptor must be for a extension field.
//
// While a normal field is a member of the parent message that it is declared
// within (see [Descriptor.Parent]), an extension field is a member of some other
// target message (see [FieldDescriptor.ContainingMessage]) and may have no
// relationship with the parent. However, the full name of an extension field is
// relative to the parent that it is declared within.
//
// For example:
//
//	syntax = "proto2";
//	package example;
//	message FooMessage {
//		extensions 100 to max;
//	}
//	message BarMessage {
//		extends FooMessage { optional BarMessage bar_field = 100; }
//	}
//
// Field "bar_field" is an extension of FooMessage, but its full name is
// "example.BarMessage.bar_field" instead of "example.FooMessage.bar_field".
export interface ExtensionType {
    function new() -> Value
    function zero() -> Value
    function type_descriptor() -> ExtensionTypeDescriptor
    function value_of(any) -> Value
    function interface_of(Value) -> any
    function is_valid_value(Value) -> boolean
    function is_valid_interface(any) -> boolean
}

// EnumDescriptor describes an enum and
// corresponds with the google.protobuf.EnumDescriptorProto message.
//
// Nested declarations:
// [EnumValueDescriptor].
export interface EnumDescriptor extends Descriptor, IsEnumDescriptor {
    function values() -> EnumValueDescriptors
    function reserved_names() -> Names
    function reserved_ranges() -> EnumRanges
    function is_closed() -> boolean
}

interface IsEnumDescriptor {
    function proto_type(EnumDescriptor)
}

// EnumType encapsulates an [EnumDescriptor] with a concrete Go implementation.
export interface EnumType {
    function new(n: EnumNumber) -> Enum
    function descriptor() -> EnumDescriptor
}

// EnumDescriptors is a list of enum declarations.
export interface EnumDescriptors extends DoNotImplement {
    function len() -> integer
    function get(i: integer) -> EnumDescriptor
    function by_name(s: Name) -> EnumDescriptor
}

// EnumValueDescriptor describes an enum value and
// corresponds with the google.protobuf.EnumValueDescriptorProto message.
//
// All other proto declarations are in the namespace of the parent.
// However, enum values do not follow this rule and are within the namespace
// of the parent's parent (i.e., they are a sibling of the containing enum).
// Thus, a value named "FOO_VALUE" declared within an enum uniquely identified
// as "proto.package.MyEnum" has a full name of "proto.package.FOO_VALUE".
export interface EnumValueDescriptor extends Descriptor, IsEnumValueDescriptor {
    function number() -> EnumNumber
}

interface IsEnumValueDescriptor {
    function proto_type(EnumValueDescriptor)
}

// EnumValueDescriptors is a list of enum value declarations.
export interface EnumValueDescriptors extends DoNotImplement {
    function len() -> integer
    function get(i: integer) -> EnumValueDescriptor
    function by_name(s: Name) -> EnumValueDescriptor
    function by_number(n: EnumNumber) -> EnumValueDescriptor
}

// ServiceDescriptor describes a service and
// corresponds with the google.protobuf.ServiceDescriptorProto message.
//
// Nested declarations: [MethodDescriptor].
export interface ServiceDescriptor extends Descriptor, IsServiceDescriptor {
    function methods() -> MethodDescriptors
}

interface IsServiceDescriptor {
    function proto_type(ServiceDescriptor)
}

// ServiceDescriptors is a list of service declarations.
export interface ServiceDescriptors extends DoNotImplement {
    function len() -> integer
    function get(i: integer) -> ServiceDescriptor
    function by_name(s: Name) -> ServiceDescriptor
}

// MethodDescriptor describes a method and
// corresponds with the google.protobuf.MethodDescriptorProto message.
export interface MethodDescriptor extends Descriptor, IsMethodDescriptor {
    function input() -> MessageDescriptor
    function output() -> MessageDescriptor
    function is_streaming_client() -> boolean
    function is_streaming_server() -> boolean
}

interface IsMethodDescriptor {
    function proto_type(MethodDescriptor)
}

// MethodDescriptors is a list of method declarations.
export interface MethodDescriptors extends DoNotImplement {
    function len() -> integer
    function get(i: integer) -> MethodDescriptor
    function by_name(s: Name) -> MethodDescriptor
}
