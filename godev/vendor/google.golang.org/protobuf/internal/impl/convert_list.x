// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module impl

import fmt
import reflect
import "google.golang.org/protobuf/reflect/protoreflect"

function new_list_converter(t: reflect::Type, fd: protoreflect::FieldDescriptor) -> Converter {
    when {
        ((t.kind() == reflect::PTR) and (t.elem().kind() == reflect::SLICE)) => {
            return &ListPtrConverter { go_type: t, c: new_singular_converter(t.elem().elem(), fd) }
        }
        (t.kind() == reflect::SLICE) => {
            return &ListConverter { go_type: t, c: new_singular_converter(t.elem(), fd) }
        }
    }
    panic(fmt::sprintf("invalid Go type %v for field %v", t, fd.full_name()))
}

struct ListConverter {
    go_type: reflect::Type,
    c: Converter,
}

export function (c: &ListConverter).pb_value_of(v: reflect::Value) -> protoreflect::Value {
    if v.type() != c.go_type {
        panic(fmt::sprintf("invalid type: got %v, want %v", v.type(), c.go_type))
    }
    let pv = reflect::new(c.go_type)
    pv.elem().set(v)
    return protoreflect::value_of_list(&ListReflect { v: pv, conv: c.c })
}

export function (c: &ListConverter).go_value_of(v: protoreflect::Value) -> reflect::Value {
    let rv = assert_as<&ListReflect>(v.list()).v
    if rv.is_nil() {
        return reflect::zero(c.go_type)
    }
    return rv.elem()
}

export function (c: &ListConverter).is_valid_pb(v: protoreflect::Value) -> boolean {
    let (list, ok) = try_as<&ListReflect>(v.interface())
    if not ok {
        return false
    }
    return list.v.type().elem() == c.go_type
}

export function (c: &ListConverter).is_valid_go(v: reflect::Value) -> boolean {
    return v.is_valid() and (v.type() == c.go_type)
}

export function (c: &ListConverter).new() -> protoreflect::Value {
    return protoreflect::value_of_list(&ListReflect { v: reflect::new(c.go_type), conv: c.c })
}

export function (c: &ListConverter).zero() -> protoreflect::Value {
    return protoreflect::value_of_list(&ListReflect { v: reflect::zero(reflect::ptr_to(c.go_type)), conv: c.c })
}

struct ListPtrConverter {
    go_type: reflect::Type,
    c: Converter,
}

export function (c: &ListPtrConverter).pb_value_of(v: reflect::Value) -> protoreflect::Value {
    if v.type() != c.go_type {
        panic(fmt::sprintf("invalid type: got %v, want %v", v.type(), c.go_type))
    }
    return protoreflect::value_of_list(&ListReflect { v: v, conv: c.c })
}

export function (c: &ListPtrConverter).go_value_of(v: protoreflect::Value) -> reflect::Value {
    return assert_as<&ListReflect>(v.list()).v
}

export function (c: &ListPtrConverter).is_valid_pb(v: protoreflect::Value) -> boolean {
    let (list, ok) = try_as<&ListReflect>(v.interface())
    if not ok {
        return false
    }
    return list.v.type() == c.go_type
}

export function (c: &ListPtrConverter).is_valid_go(v: reflect::Value) -> boolean {
    return v.is_valid() and (v.type() == c.go_type)
}

export function (c: &ListPtrConverter).new() -> protoreflect::Value {
    return c.pb_value_of(reflect::new(c.go_type.elem()))
}

export function (c: &ListPtrConverter).zero() -> protoreflect::Value {
    return c.pb_value_of(reflect::zero(c.go_type))
}

struct ListReflect {
    v: reflect::Value,
    conv: Converter,
}

export function (ls: &ListReflect).len() -> integer {
    if ls.v.is_nil() {
        return 0
    }
    return ls.v.elem().len()
}

export function (ls: &ListReflect).get(i: integer) -> protoreflect::Value {
    return ls.conv.pb_value_of(ls.v.elem().index(i))
}

export function (ls: &ListReflect).set(i: integer, v: protoreflect::Value) {
    ls.v.elem().index(i).set(ls.conv.go_value_of(v))
}

export function (ls: &ListReflect).append(v: protoreflect::Value) {
    ls.v.elem().set(reflect::append(ls.v.elem(), ls.conv.go_value_of(v)))
}

export function (ls: &ListReflect).append_mutable() -> protoreflect::Value {
    {
        let (_, ok) = try_as<&MessageConverter>(ls.conv)
        if not ok {
            panic("invalid AppendMutable on list with non-message type")
        }
    }
    let v = ls.new_element()
    ls.append(v)
    return v
}

export function (ls: &ListReflect).truncate(i: integer) {
    ls.v.elem().set(ls.v.elem().slice(0, i))
}

export function (ls: &ListReflect).new_element() -> protoreflect::Value {
    return ls.conv.new()
}

export function (ls: &ListReflect).is_valid() -> boolean {
    return not ls.v.is_nil()
}

function (ls: &ListReflect).proto_unwrap() -> any {
    return ls.v.interface()
}
