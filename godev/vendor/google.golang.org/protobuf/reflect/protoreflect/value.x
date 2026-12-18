// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module protoreflect

import "google.golang.org/protobuf/encoding/protowire"

// Enum is a reflection interface for a concrete enum value,
// which provides type information and a getter for the enum number.
// Enum does not provide a mutable API since enums are commonly backed by
// Go constants, which are not addressable.
export interface Enum {
    function descriptor() -> EnumDescriptor
    function type() -> EnumType
    function number() -> EnumNumber
}

// Message is a reflective interface for a concrete message value,
// encapsulating both type and value information for the message.
//
// Accessor/mutators for individual fields are keyed by [FieldDescriptor].
// For non-extension fields, the descriptor must exactly match the
// field known by the parent message.
// For extension fields, the descriptor must implement [ExtensionTypeDescriptor],
// extend the parent message (i.e., have the same message [FullName]), and
// be within the parent's extension range.
//
// Each field [Value] can be a scalar or a composite type ([Message], [List], or [Map]).
// See [Value] for the Go types associated with a [FieldDescriptor].
// Providing a [Value] that is invalid or of an incorrect type panics.
export interface Message {
    function descriptor() -> MessageDescriptor
    function type() -> MessageType
    function new() -> Message
    function interface() -> ProtoMessage
    function range(f: (FieldDescriptor, Value) -> boolean)
    function has(FieldDescriptor) -> boolean
    function clear(FieldDescriptor)
    function get(FieldDescriptor) -> Value
    function set(FieldDescriptor, Value)
    function mutable(FieldDescriptor) -> Value
    function new_field(FieldDescriptor) -> Value
    function which_oneof(OneofDescriptor) -> FieldDescriptor
    function get_unknown() -> RawFields
    function set_unknown(RawFields)
    function is_valid() -> boolean
    function proto_methods() -> &Methods
}

// RawFields is the raw bytes for an ordered sequence of fields.
// Each field contains both the tag (representing field number and wire type),
// and also the wire data itself.
export type RawFields = [byte]

// IsValid reports whether b is syntactically correct wire format.
export function (mutable b: RawFields).is_valid() -> boolean {
    while b.length() > 0 {
        let (_, _, n) = protowire::consume_field(b)
        if n < 0 {
            return false
        }
        b = b[n..]
    }
    return true
}

// List is a zero-indexed, ordered list.
// The element [Value] type is determined by [FieldDescriptor.Kind].
// Providing a [Value] that is invalid or of an incorrect type panics.
export interface List {
    function len() -> integer
    function get(integer) -> Value
    function set(integer, Value)
    function append(Value)
    function append_mutable() -> Value
    function truncate(integer)
    function new_element() -> Value
    function is_valid() -> boolean
}

// Map is an unordered, associative map.
// The entry [MapKey] type is determined by [FieldDescriptor.MapKey].Kind.
// The entry [Value] type is determined by [FieldDescriptor.MapValue].Kind.
// Providing a [MapKey] or [Value] that is invalid or of an incorrect type panics.
export interface Map {
    function len() -> integer
    function range(f: (MapKey, Value) -> boolean)
    function has(MapKey) -> boolean
    function clear(MapKey)
    function get(MapKey) -> Value
    function set(MapKey, Value)
    function mutable(MapKey) -> Value
    function new_value() -> Value
    function is_valid() -> boolean
}
