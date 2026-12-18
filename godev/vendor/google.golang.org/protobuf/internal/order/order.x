// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module order

import "google.golang.org/protobuf/reflect/protoreflect"

// FieldOrder specifies the ordering to visit message fields.
// It is a function that reports whether x is ordered before y.
export type FieldOrder = (x: protoreflect::FieldDescriptor, y: protoreflect::FieldDescriptor) -> boolean

// AnyFieldOrder specifies no specific field ordering.
export let any_field_order: FieldOrder = nil
// LegacyFieldOrder sorts fields in the same ordering as emitted by
// wire serialization in the github.com/golang/protobuf implementation.
export let legacy_field_order: FieldOrder = function(x: protoreflect::FieldDescriptor, y: protoreflect::FieldDescriptor) -> boolean {
    let (ox, oy) = (x.containing_oneof(), y.containing_oneof())
    let in_oneof = function(od: protoreflect::OneofDescriptor) -> boolean {
        return (od != nil) and not od.is_synthetic()
    }
    if x.is_extension() != y.is_extension() {
        return x.is_extension() and not y.is_extension()
    }
    if in_oneof(ox) != in_oneof(oy) {
        return not in_oneof(ox) and in_oneof(oy)
    }
    if in_oneof(ox) and in_oneof(oy) and (ox != oy) {
        return ox.index() < oy.index()
    }
    return x.number() < y.number()
}
// NumberFieldOrder sorts fields by their field number.
export let number_field_order: FieldOrder = function(x: protoreflect::FieldDescriptor, y: protoreflect::FieldDescriptor) -> boolean {
    return x.number() < y.number()
}
// IndexNameFieldOrder sorts non-extension fields before extension fields.
// Non-extensions are sorted according to their declaration index.
// Extensions are sorted according to their full name.
export let index_name_field_order: FieldOrder = function(x: protoreflect::FieldDescriptor, y: protoreflect::FieldDescriptor) -> boolean {
    if x.is_extension() != y.is_extension() {
        return not x.is_extension() and y.is_extension()
    }
    if x.is_extension() and y.is_extension() {
        return x.full_name() < y.full_name()
    }
    return x.index() < y.index()
}

// KeyOrder specifies the ordering to visit map entries.
// It is a function that reports whether x is ordered before y.
export type KeyOrder = (x: protoreflect::MapKey, y: protoreflect::MapKey) -> boolean

// AnyKeyOrder specifies no specific key ordering.
export let any_key_order: KeyOrder = nil
// GenericKeyOrder sorts false before true, numeric keys in ascending order,
// and strings in lexicographical ordering according to UTF-8 codepoints.
export let generic_key_order: KeyOrder = function(x: protoreflect::MapKey, y: protoreflect::MapKey) -> boolean {
    when x.interface() is {
        boolean => {
            return not x.bool() and y.bool()
        }
        int32 | int64 => {
            return x.int() < y.int()
        }
        uint32 | uint64 => {
            return x.uint() < y.uint()
        }
        string => {
            return x.string() < y.string()
        }
        _ => {
            panic("invalid map key type")
        }
    }
}
