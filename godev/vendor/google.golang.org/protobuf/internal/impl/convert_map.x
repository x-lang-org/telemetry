// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module impl

import fmt
import reflect
import "google.golang.org/protobuf/reflect/protoreflect"

struct MapConverter {
    go_type: reflect::Type,
    key_conv: Converter,
    val_conv: Converter,
}

function new_map_converter(t: reflect::Type, fd: protoreflect::FieldDescriptor) -> &MapConverter {
    if t.kind() != reflect::MAP {
        panic(fmt::sprintf("invalid Go type %v for field %v", t, fd.full_name()))
    }
    return &MapConverter { go_type: t, key_conv: new_singular_converter(t.key(), fd.map_key()), val_conv: new_singular_converter(t.elem(), fd.map_value()) }
}

export function (c: &MapConverter).pb_value_of(v: reflect::Value) -> protoreflect::Value {
    if v.type() != c.go_type {
        panic(fmt::sprintf("invalid type: got %v, want %v", v.type(), c.go_type))
    }
    return protoreflect::value_of_map(&MapReflect { v: v, key_conv: c.key_conv, val_conv: c.val_conv })
}

export function (c: &MapConverter).go_value_of(v: protoreflect::Value) -> reflect::Value {
    return assert_as<&MapReflect>(v.map()).v
}

export function (c: &MapConverter).is_valid_pb(v: protoreflect::Value) -> boolean {
    let (mapv, ok) = try_as<&MapReflect>(v.interface())
    if not ok {
        return false
    }
    return mapv.v.type() == c.go_type
}

export function (c: &MapConverter).is_valid_go(v: reflect::Value) -> boolean {
    return v.is_valid() and (v.type() == c.go_type)
}

export function (c: &MapConverter).new() -> protoreflect::Value {
    return c.pb_value_of(reflect::make_map(c.go_type))
}

export function (c: &MapConverter).zero() -> protoreflect::Value {
    return c.pb_value_of(reflect::zero(c.go_type))
}

struct MapReflect {
    v: reflect::Value,
    key_conv: Converter,
    val_conv: Converter,
}

export function (ms: &MapReflect).len() -> integer {
    return ms.v.len()
}

export function (ms: &MapReflect).has(k: protoreflect::MapKey) -> boolean {
    let rk = ms.key_conv.go_value_of(k.value())
    let rv = ms.v.map_index(rk)
    return rv.is_valid()
}

export function (ms: &MapReflect).get(k: protoreflect::MapKey) -> protoreflect::Value {
    let rk = ms.key_conv.go_value_of(k.value())
    let rv = ms.v.map_index(rk)
    if not rv.is_valid() {
        return protoreflect::Value {}
    }
    return ms.val_conv.pb_value_of(rv)
}

export function (ms: &MapReflect).set(k: protoreflect::MapKey, v: protoreflect::Value) {
    let rk = ms.key_conv.go_value_of(k.value())
    let rv = ms.val_conv.go_value_of(v)
    ms.v.set_map_index(rk, rv)
}

export function (ms: &MapReflect).clear(k: protoreflect::MapKey) {
    let rk = ms.key_conv.go_value_of(k.value())
    ms.v.set_map_index(rk, reflect::Value {})
}

export function (ms: &MapReflect).mutable(k: protoreflect::MapKey) -> protoreflect::Value {
    {
        let (_, ok) = try_as<&MessageConverter>(ms.val_conv)
        if not ok {
            panic("invalid Mutable on map with non-message value type")
        }
    }
    let mutable v = ms.get(k)
    if not v.is_valid() {
        v = ms.new_value()
        ms.set(k, v)
    }
    return v
}

export function (ms: &MapReflect).range(f: (protoreflect::MapKey, protoreflect::Value) -> boolean) {
    let iter = ms.v.map_range()
    while iter.next() {
        let k = ms.key_conv.pb_value_of(iter.key()).map_key()
        let v = ms.val_conv.pb_value_of(iter.value())
        if not f(k, v) {
            return
        }
    }
}

export function (ms: &MapReflect).new_value() -> protoreflect::Value {
    return ms.val_conv.new()
}

export function (ms: &MapReflect).is_valid() -> boolean {
    return not ms.v.is_nil()
}

function (ms: &MapReflect).proto_unwrap() -> any {
    return ms.v.interface()
}
