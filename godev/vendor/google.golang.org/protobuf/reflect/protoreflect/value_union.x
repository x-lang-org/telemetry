// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module protoreflect

import fmt
import math

// Value is a union where only one Go type may be set at a time.
// The Value is used to represent all possible values a field may take.
// The following shows which Go type is used to represent each proto [Kind]:
//
//	╔════════════╤═════════════════════════════════════╗
//	║ Go type    │ Protobuf kind                       ║
//	╠════════════╪═════════════════════════════════════╣
//	║ bool       │ BoolKind                            ║
//	║ int32      │ Int32Kind, Sint32Kind, Sfixed32Kind ║
//	║ int64      │ Int64Kind, Sint64Kind, Sfixed64Kind ║
//	║ uint32     │ Uint32Kind, Fixed32Kind             ║
//	║ uint64     │ Uint64Kind, Fixed64Kind             ║
//	║ float32    │ FloatKind                           ║
//	║ float64    │ DoubleKind                          ║
//	║ string     │ StringKind                          ║
//	║ []byte     │ BytesKind                           ║
//	║ EnumNumber │ EnumKind                            ║
//	║ Message    │ MessageKind, GroupKind              ║
//	╚════════════╧═════════════════════════════════════╝
//
// Multiple protobuf Kinds may be represented by a single Go type if the type
// can losslessly represent the information for the proto kind. For example,
// [Int64Kind], [Sint64Kind], and [Sfixed64Kind] are all represented by int64,
// but use different integer encoding methods.
//
// The [List] or [Map] types are used if the field cardinality is repeated.
// A field is a [List] if [FieldDescriptor.IsList] reports true.
// A field is a [Map] if [FieldDescriptor.IsMap] reports true.
//
// Converting to/from a Value and a concrete Go value panics on type mismatch.
// For example, [ValueOf]("hello").Int() panics because this attempts to
// retrieve an int64 from a string.
//
// [List], [Map], and [Message] Values are called "composite" values.
//
// A composite Value may alias (reference) memory at some location,
// such that changes to the Value updates the that location.
// A composite value acquired with a Mutable method, such as [Message.Mutable],
// always references the source object.
//
// For example:
//
//	// Append a 0 to a "repeated int32" field.
//	// Since the Value returned by Mutable is guaranteed to alias
//	// the source message, modifying the Value modifies the message.
//	message.Mutable(fieldDesc).List().Append(protoreflect.ValueOfInt32(0))
//
//	// Assign [0] to a "repeated int32" field by creating a new Value,
//	// modifying it, and assigning it.
//	list := message.NewField(fieldDesc).List()
//	list.Append(protoreflect.ValueOfInt32(0))
//	message.Set(fieldDesc, list)
//	// ERROR: Since it is not defined whether Set aliases the source,
//	// appending to the List here may or may not modify the message.
//	list.Append(protoreflect.ValueOfInt32(0))
//
// Some operations, such as [Message.Get], may return an "empty, read-only"
// composite Value. Modifying an empty, read-only value panics.
export type Value = Value_1

// ValueOf returns a Value initialized with the concrete value stored in v.
// This panics if the type does not match one of the allowed types in the
// Value union.
export function value_of(v: any) -> Value {
    when v is {
        nil => {
            return Value {}
        }
        boolean as v_1 => {
            return value_of_bool(v_1)
        }
        int32 as v_1 => {
            return value_of_int32(v_1)
        }
        int64 as v_1 => {
            return value_of_int64(v_1)
        }
        uint32 as v_1 => {
            return value_of_uint32(v_1)
        }
        uint64 as v_1 => {
            return value_of_uint64(v_1)
        }
        float32 as v_1 => {
            return value_of_float32(v_1)
        }
        float as v_1 => {
            return value_of_float64(v_1)
        }
        string as v_1 => {
            return value_of_string(v_1)
        }
        [byte] as v_1 => {
            return value_of_bytes(v_1)
        }
        EnumNumber as v_1 => {
            return value_of_enum(v_1)
        }
        Message | List | Map as v_1 => {
            return value_of_iface(v_1)
        }
        ProtoMessage as v_1 => {
            panic(fmt::sprintf("invalid proto.Message(%T) type, expected a protoreflect.Message type", v_1))
        }
        _ => {
            let v_1 = v
            panic(fmt::sprintf("invalid type: %T", v_1))
        }
    }
}

// ValueOfBool returns a new boolean value.
export function value_of_bool(v: boolean) -> Value {
    if v {
        return Value { typ: bool_type, num: 1 }
    } else {
        return Value { typ: bool_type, num: 0 }
    }
}

// ValueOfInt32 returns a new int32 value.
export function value_of_int32(v: int32) -> Value {
    return Value { typ: int32_type, num: (v as uint64) }
}

// ValueOfInt64 returns a new int64 value.
export function value_of_int64(v: int64) -> Value {
    return Value { typ: int64_type, num: (v as uint64) }
}

// ValueOfUint32 returns a new uint32 value.
export function value_of_uint32(v: uint32) -> Value {
    return Value { typ: uint32_type, num: (v as uint64) }
}

// ValueOfUint64 returns a new uint64 value.
export function value_of_uint64(v: uint64) -> Value {
    return Value { typ: uint64_type, num: v }
}

// ValueOfFloat32 returns a new float32 value.
export function value_of_float32(v: float32) -> Value {
    return Value { typ: float32_type, num: (math::float64bits((v as float)) as uint64) }
}

// ValueOfFloat64 returns a new float64 value.
export function value_of_float64(v: float) -> Value {
    return Value { typ: float64_type, num: (math::float64bits((v as float)) as uint64) }
}

// ValueOfString returns a new string value.
export function value_of_string(v: string) -> Value {
    return value_of_string_1(v)
}

// ValueOfBytes returns a new bytes value.
export function value_of_bytes(v: [byte]) -> Value {
    return value_of_bytes_1(v[..<v.length()].with_max_capacity(v.length()))
}

// ValueOfEnum returns a new enum value.
export function value_of_enum(v: EnumNumber) -> Value {
    return Value { typ: enum_type, num: (v as uint64) }
}

// ValueOfMessage returns a new Message value.
export function value_of_message(v: Message) -> Value {
    return value_of_iface(v)
}

// ValueOfList returns a new List value.
export function value_of_list(v: List) -> Value {
    return value_of_iface(v)
}

// ValueOfMap returns a new Map value.
export function value_of_map(v: Map) -> Value {
    return value_of_iface(v)
}

// IsValid reports whether v is populated with a value.
export function (v: Value).is_valid() -> boolean {
    return v.typ != nil_type
}

// Interface returns v as an any.
//
// Invariant: v == ValueOf(v).Interface()
export function (v: Value).interface() -> any {
    when v.typ is {
        nil_type => {
            return nil
        }
        bool_type => {
            return v.bool()
        }
        int32_type => {
            return (v.int() as int32)
        }
        int64_type => {
            return (v.int() as int64)
        }
        uint32_type => {
            return (v.uint() as uint32)
        }
        uint64_type => {
            return (v.uint() as uint64)
        }
        float32_type => {
            return (v.float() as float32)
        }
        float64_type => {
            return (v.float() as float)
        }
        string_type => {
            return v.string()
        }
        bytes_type => {
            return v.bytes()
        }
        enum_type => {
            return v.enum()
        }
        _ => {
            return v.get_iface()
        }
    }
}

function (v: Value).type_name() -> string {
    when v.typ is {
        nil_type => {
            return "nil"
        }
        bool_type => {
            return "bool"
        }
        int32_type => {
            return "int32"
        }
        int64_type => {
            return "int64"
        }
        uint32_type => {
            return "uint32"
        }
        uint64_type => {
            return "uint64"
        }
        float32_type => {
            return "float32"
        }
        float64_type => {
            return "float64"
        }
        string_type => {
            return "string"
        }
        bytes_type => {
            return "bytes"
        }
        enum_type => {
            return "enum"
        }
        _ => {
            when v.get_iface() is {
                Message => {
                    return "message"
                }
                List => {
                    return "list"
                }
                Map => {
                    return "map"
                }
                _ => {
                    let v_1 = v.get_iface()
                    return fmt::sprintf("<unknown: %T>", v_1)
                }
            }
        }
    }
}

function (v: Value).panic_message(what: string) -> string {
    return fmt::sprintf("type mismatch: cannot convert %v to %s", v.type_name(), what)
}

// Bool returns v as a bool and panics if the type is not a bool.
export function (v: Value).bool() -> boolean {
    when v.typ is {
        bool_type => {
            return v.num > 0
        }
        _ => {
            panic(v.panic_message("bool"))
        }
    }
}

// Int returns v as a int64 and panics if the type is not a int32 or int64.
export function (v: Value).int() -> int64 {
    when v.typ is {
        int32_type | int64_type => {
            return (v.num as int64)
        }
        _ => {
            panic(v.panic_message("int"))
        }
    }
}

// Uint returns v as a uint64 and panics if the type is not a uint32 or uint64.
export function (v: Value).uint() -> uint64 {
    when v.typ is {
        uint32_type | uint64_type => {
            return (v.num as uint64)
        }
        _ => {
            panic(v.panic_message("uint"))
        }
    }
}

// Float returns v as a float64 and panics if the type is not a float32 or float64.
export function (v: Value).float() -> float {
    when v.typ is {
        float32_type | float64_type => {
            return math::float64frombits((v.num as uint64))
        }
        _ => {
            panic(v.panic_message("float"))
        }
    }
}

// String returns v as a string. Since this method implements [fmt.Stringer],
// this returns the formatted string value for any non-string type.
export function (v: Value).string() -> string {
    when v.typ is {
        string_type => {
            return v.get_string()
        }
        _ => {
            return fmt::sprint(v.interface())
        }
    }
}

// Bytes returns v as a []byte and panics if the type is not a []byte.
export function (v: Value).bytes() -> [byte] {
    when v.typ is {
        bytes_type => {
            return v.get_bytes()
        }
        _ => {
            panic(v.panic_message("bytes"))
        }
    }
}

// Enum returns v as a [EnumNumber] and panics if the type is not a [EnumNumber].
export function (v: Value).enum() -> EnumNumber {
    when v.typ is {
        enum_type => {
            return (v.num as EnumNumber)
        }
        _ => {
            panic(v.panic_message("enum"))
        }
    }
}

// Message returns v as a [Message] and panics if the type is not a [Message].
export function (v: Value).message() -> Message {
    when v.get_iface() is {
        Message as vi => {
            return vi
        }
        _ => {
            panic(v.panic_message("message"))
        }
    }
}

// List returns v as a [List] and panics if the type is not a [List].
export function (v: Value).list() -> List {
    when v.get_iface() is {
        List as vi => {
            return vi
        }
        _ => {
            panic(v.panic_message("list"))
        }
    }
}

// Map returns v as a [Map] and panics if the type is not a [Map].
export function (v: Value).map() -> Map {
    when v.get_iface() is {
        Map as vi => {
            return vi
        }
        _ => {
            panic(v.panic_message("map"))
        }
    }
}

// MapKey returns v as a [MapKey] and panics for invalid [MapKey] types.
export function (v: Value).map_key() -> MapKey {
    when v.typ is {
        bool_type | int32_type | int64_type | uint32_type | uint64_type | string_type => {
            return (v as MapKey)
        }
        _ => {
            panic(v.panic_message("map key"))
        }
    }
}

// MapKey is used to index maps, where the Go type of the MapKey must match
// the specified key [Kind] (see [MessageDescriptor.IsMapEntry]).
// The following shows what Go type is used to represent each proto [Kind]:
//
//	╔═════════╤═════════════════════════════════════╗
//	║ Go type │ Protobuf kind                       ║
//	╠═════════╪═════════════════════════════════════╣
//	║ bool    │ BoolKind                            ║
//	║ int32   │ Int32Kind, Sint32Kind, Sfixed32Kind ║
//	║ int64   │ Int64Kind, Sint64Kind, Sfixed64Kind ║
//	║ uint32  │ Uint32Kind, Fixed32Kind             ║
//	║ uint64  │ Uint64Kind, Fixed64Kind             ║
//	║ string  │ StringKind                          ║
//	╚═════════╧═════════════════════════════════════╝
//
// A MapKey is constructed and accessed through a [Value]:
//
//	k := ValueOf("hash").MapKey() // convert string to MapKey
//	s := k.String()               // convert MapKey to string
//
// The MapKey is a strict subset of valid types used in [Value];
// converting a [Value] to a MapKey with an invalid type panics.
export type MapKey = Value_1

// IsValid reports whether k is populated with a value.
export function (k: MapKey).is_valid() -> boolean {
    return (k as Value).is_valid()
}

// Interface returns k as an any.
export function (k: MapKey).interface() -> any {
    return (k as Value).interface()
}

// Bool returns k as a bool and panics if the type is not a bool.
export function (k: MapKey).bool() -> boolean {
    return (k as Value).bool()
}

// Int returns k as a int64 and panics if the type is not a int32 or int64.
export function (k: MapKey).int() -> int64 {
    return (k as Value).int()
}

// Uint returns k as a uint64 and panics if the type is not a uint32 or uint64.
export function (k: MapKey).uint() -> uint64 {
    return (k as Value).uint()
}

// String returns k as a string. Since this method implements [fmt.Stringer],
// this returns the formatted string value for any non-string type.
export function (k: MapKey).string() -> string {
    return (k as Value).string()
}

// Value returns k as a [Value].
export function (k: MapKey).value() -> Value {
    return (k as Value)
}
