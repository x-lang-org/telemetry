// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module impl

import fmt
import math
import reflect
import "google.golang.org/protobuf/reflect/protoreflect"

struct FieldInfo {
    field_desc: protoreflect::FieldDescriptor,
    has: (Pointer_1) -> boolean,
    clear: (Pointer_1) -> unit,
    get: (Pointer_1) -> protoreflect::Value,
    set: (Pointer_1, protoreflect::Value) -> unit,
    mutable: (Pointer_1) -> protoreflect::Value,
    new_message: () -> protoreflect::Message,
    new_field: () -> protoreflect::Value,
}

function field_info_for_missing(fd: protoreflect::FieldDescriptor) -> FieldInfo {
    return FieldInfo { field_desc: fd, has: function(p: Pointer_1) -> boolean {
        return false
    }, clear: function(p_1: Pointer_1) {
        panic("missing Go struct field for " + (fd.full_name() as string))
    }, get: function(p_2: Pointer_1) -> protoreflect::Value {
        return fd.default()
    }, set: function(p_3: Pointer_1, v: protoreflect::Value) {
        panic("missing Go struct field for " + (fd.full_name() as string))
    }, mutable: function(p_4: Pointer_1) -> protoreflect::Value {
        panic("missing Go struct field for " + (fd.full_name() as string))
    }, new_message: function() -> protoreflect::Message {
        panic("missing Go struct field for " + (fd.full_name() as string))
    }, new_field: function() -> protoreflect::Value {
        {
            let v_1 = fd.default()
            if v_1.is_valid() {
                return v_1
            }
        }
        panic("missing Go struct field for " + (fd.full_name() as string))
    } }
}

function field_info_for_oneof(fd: protoreflect::FieldDescriptor, fs: reflect::StructField, x: Exporter, ot: reflect::Type) -> FieldInfo {
    let ft = fs.type
    if ft.kind() != reflect::INTERFACE {
        panic(fmt::sprintf("field %v has invalid type: got %v, want interface kind", fd.full_name(), ft))
    }
    if ot.kind() != reflect::STRUCT {
        panic(fmt::sprintf("field %v has invalid type: got %v, want struct kind", fd.full_name(), ot))
    }
    if not reflect::ptr_to(ot).implements(ft) {
        panic(fmt::sprintf("field %v has invalid type: %v does not implement %v", fd.full_name(), ot, ft))
    }
    let conv = new_converter(ot.field(0).type, fd)
    let is_message = fd.message() != nil
    let field_offset = offset_of(fs)
    return FieldInfo { field_desc: fd, has: function(p: Pointer_1) -> boolean {
        if p.is_nil() {
            return false
        }
        let rv = p.apply(field_offset).as_value_of(fs.type).elem()
        if rv.is_nil() or (rv.elem().type().elem() != ot) or rv.elem().is_nil() {
            return false
        }
        return true
    }, clear: function(p_1: Pointer_1) {
        let rv_1 = p_1.apply(field_offset).as_value_of(fs.type).elem()
        if rv_1.is_nil() or (rv_1.elem().type().elem() != ot) {
            return
        }
        rv_1.set(reflect::zero(rv_1.type()))
    }, get: function(p_2: Pointer_1) -> protoreflect::Value {
        if p_2.is_nil() {
            return conv.zero()
        }
        let mutable rv_2 = p_2.apply(field_offset).as_value_of(fs.type).elem()
        if rv_2.is_nil() or (rv_2.elem().type().elem() != ot) or rv_2.elem().is_nil() {
            return conv.zero()
        }
        rv_2 = rv_2.elem().elem().field(0)
        return conv.pb_value_of(rv_2)
    }, set: function(p_3: Pointer_1, v: protoreflect::Value) {
        let mutable rv_3 = p_3.apply(field_offset).as_value_of(fs.type).elem()
        if rv_3.is_nil() or (rv_3.elem().type().elem() != ot) or rv_3.elem().is_nil() {
            rv_3.set(reflect::new(ot))
        }
        rv_3 = rv_3.elem().elem().field(0)
        rv_3.set(conv.go_value_of(v))
    }, mutable: function(p_4: Pointer_1) -> protoreflect::Value {
        if not is_message {
            panic(fmt::sprintf("field %v with invalid Mutable call on field with non-composite type", fd.full_name()))
        }
        let mutable rv_4 = p_4.apply(field_offset).as_value_of(fs.type).elem()
        if rv_4.is_nil() or (rv_4.elem().type().elem() != ot) or rv_4.elem().is_nil() {
            rv_4.set(reflect::new(ot))
        }
        rv_4 = rv_4.elem().elem().field(0)
        if (rv_4.kind() == reflect::PTR) and rv_4.is_nil() {
            rv_4.set(conv.go_value_of(protoreflect::value_of_message(conv.new().message())))
        }
        return conv.pb_value_of(rv_4)
    }, new_message: function() -> protoreflect::Message {
        return conv.new().message()
    }, new_field: function() -> protoreflect::Value {
        return conv.new()
    } }
}

function field_info_for_map(fd: protoreflect::FieldDescriptor, fs: reflect::StructField, x: Exporter) -> FieldInfo {
    let ft = fs.type
    if ft.kind() != reflect::MAP {
        panic(fmt::sprintf("field %v has invalid type: got %v, want map kind", fd.full_name(), ft))
    }
    let conv = new_converter(ft, fd)
    let field_offset = offset_of(fs)
    return FieldInfo { field_desc: fd, has: function(p: Pointer_1) -> boolean {
        if p.is_nil() {
            return false
        }
        let rv = p.apply(field_offset).as_value_of(fs.type).elem()
        return rv.len() > 0
    }, clear: function(p_1: Pointer_1) {
        let rv_1 = p_1.apply(field_offset).as_value_of(fs.type).elem()
        rv_1.set(reflect::zero(rv_1.type()))
    }, get: function(p_2: Pointer_1) -> protoreflect::Value {
        if p_2.is_nil() {
            return conv.zero()
        }
        let rv_2 = p_2.apply(field_offset).as_value_of(fs.type).elem()
        if rv_2.len() == 0 {
            return conv.zero()
        }
        return conv.pb_value_of(rv_2)
    }, set: function(p_3: Pointer_1, v: protoreflect::Value) {
        let rv_3 = p_3.apply(field_offset).as_value_of(fs.type).elem()
        let pv = conv.go_value_of(v)
        if pv.is_nil() {
            panic(fmt::sprintf("map field %v cannot be set with read-only value", fd.full_name()))
        }
        rv_3.set(pv)
    }, mutable: function(p_4: Pointer_1) -> protoreflect::Value {
        let v_1 = p_4.apply(field_offset).as_value_of(fs.type).elem()
        if v_1.is_nil() {
            v_1.set(reflect::make_map(fs.type))
        }
        return conv.pb_value_of(v_1)
    }, new_field: function() -> protoreflect::Value {
        return conv.new()
    } }
}

function field_info_for_list(fd: protoreflect::FieldDescriptor, fs: reflect::StructField, x: Exporter) -> FieldInfo {
    let ft = fs.type
    if ft.kind() != reflect::SLICE {
        panic(fmt::sprintf("field %v has invalid type: got %v, want slice kind", fd.full_name(), ft))
    }
    let conv = new_converter(reflect::ptr_to(ft), fd)
    let field_offset = offset_of(fs)
    return FieldInfo { field_desc: fd, has: function(p: Pointer_1) -> boolean {
        if p.is_nil() {
            return false
        }
        let rv = p.apply(field_offset).as_value_of(fs.type).elem()
        return rv.len() > 0
    }, clear: function(p_1: Pointer_1) {
        let rv_1 = p_1.apply(field_offset).as_value_of(fs.type).elem()
        rv_1.set(reflect::zero(rv_1.type()))
    }, get: function(p_2: Pointer_1) -> protoreflect::Value {
        if p_2.is_nil() {
            return conv.zero()
        }
        let rv_2 = p_2.apply(field_offset).as_value_of(fs.type)
        if rv_2.elem().len() == 0 {
            return conv.zero()
        }
        return conv.pb_value_of(rv_2)
    }, set: function(p_3: Pointer_1, v: protoreflect::Value) {
        let rv_3 = p_3.apply(field_offset).as_value_of(fs.type).elem()
        let pv = conv.go_value_of(v)
        if pv.is_nil() {
            panic(fmt::sprintf("list field %v cannot be set with read-only value", fd.full_name()))
        }
        rv_3.set(pv.elem())
    }, mutable: function(p_4: Pointer_1) -> protoreflect::Value {
        let v_1 = p_4.apply(field_offset).as_value_of(fs.type)
        return conv.pb_value_of(v_1)
    }, new_field: function() -> protoreflect::Value {
        return conv.new()
    } }
}

let nil_bytes = reflect::value_of((nil as [byte]))
let empty_bytes = reflect::value_of(([byte])::with_length(0))

function field_info_for_scalar(fd: protoreflect::FieldDescriptor, fs: reflect::StructField, x: Exporter) -> FieldInfo {
    let mutable ft = fs.type
    let mutable nullable = fd.has_presence()
    let is_bytes = (ft.kind() == reflect::SLICE) and (ft.elem().kind() == reflect::UINT8)
    let mutable getter: (p: Pointer_1) -> protoreflect::Value = nil
    if nullable {
        if (ft.kind() != reflect::PTR) and (ft.kind() != reflect::SLICE) {
            nullable = false
        }
        if ft.kind() == reflect::PTR {
            ft = ft.elem()
        }
    }
    let conv = new_converter(ft, fd)
    let field_offset = offset_of(fs)
    if nullable {
        getter = getter_for_nullable_scalar(fd, fs, conv, field_offset)
    } else {
        getter = getter_for_direct_scalar(fd, fs, conv, field_offset)
    }
    return FieldInfo { field_desc: fd, has: function(p: Pointer_1) -> boolean {
        if p.is_nil() {
            return false
        }
        if nullable {
            return not p.apply(field_offset).elem().is_nil()
        }
        let rv = p.apply(field_offset).as_value_of(fs.type).elem()
        when rv.kind() is {
            reflect::BOOL => {
                return rv.bool()
            }
            reflect::INT32 | reflect::INT64 => {
                return rv.int() != 0
            }
            reflect::UINT32 | reflect::UINT64 => {
                return rv.uint() != 0
            }
            reflect::FLOAT32 | reflect::FLOAT64 => {
                return (rv.float() != 0) or math::signbit(rv.float())
            }
            reflect::STRING | reflect::SLICE => {
                return rv.len() > 0
            }
            _ => {
                panic(fmt::sprintf("field %v has invalid type: %v", fd.full_name(), rv.type()))
            }
        }
    }, clear: function(p_1: Pointer_1) {
        let rv_1 = p_1.apply(field_offset).as_value_of(fs.type).elem()
        rv_1.set(reflect::zero(rv_1.type()))
    }, get: getter, set: function(p_2: Pointer_1, v: protoreflect::Value) {
        let mutable rv_2 = p_2.apply(field_offset).as_value_of(fs.type).elem()
        if nullable and (rv_2.kind() == reflect::PTR) {
            if rv_2.is_nil() {
                rv_2.set(reflect::new(ft))
            }
            rv_2 = rv_2.elem()
        }
        rv_2.set(conv.go_value_of(v))
        if is_bytes and (rv_2.len() == 0) {
            if nullable {
                rv_2.set(empty_bytes)
            } else {
                rv_2.set(nil_bytes)
            }
        }
    }, new_field: function() -> protoreflect::Value {
        return conv.new()
    } }
}

function field_info_for_message(fd: protoreflect::FieldDescriptor, fs: reflect::StructField, x: Exporter) -> FieldInfo {
    let ft = fs.type
    let conv = new_converter(ft, fd)
    let field_offset = offset_of(fs)
    return FieldInfo { field_desc: fd, has: function(p: Pointer_1) -> boolean {
        if p.is_nil() {
            return false
        }
        let rv = p.apply(field_offset).as_value_of(fs.type).elem()
        if fs.type.kind() != reflect::PTR {
            return not rv.is_zero()
        }
        return not rv.is_nil()
    }, clear: function(p_1: Pointer_1) {
        let rv_1 = p_1.apply(field_offset).as_value_of(fs.type).elem()
        rv_1.set(reflect::zero(rv_1.type()))
    }, get: function(p_2: Pointer_1) -> protoreflect::Value {
        if p_2.is_nil() {
            return conv.zero()
        }
        let rv_2 = p_2.apply(field_offset).as_value_of(fs.type).elem()
        return conv.pb_value_of(rv_2)
    }, set: function(p_3: Pointer_1, v: protoreflect::Value) {
        let rv_3 = p_3.apply(field_offset).as_value_of(fs.type).elem()
        rv_3.set(conv.go_value_of(v))
        if (fs.type.kind() == reflect::PTR) and rv_3.is_nil() {
            panic(fmt::sprintf("field %v has invalid nil pointer", fd.full_name()))
        }
    }, mutable: function(p_4: Pointer_1) -> protoreflect::Value {
        let rv_4 = p_4.apply(field_offset).as_value_of(fs.type).elem()
        if (fs.type.kind() == reflect::PTR) and rv_4.is_nil() {
            rv_4.set(conv.go_value_of(conv.new()))
        }
        return conv.pb_value_of(rv_4)
    }, new_message: function() -> protoreflect::Message {
        return conv.new().message()
    }, new_field: function() -> protoreflect::Value {
        return conv.new()
    } }
}

struct OneofInfo {
    oneof_desc: protoreflect::OneofDescriptor,
    which: (Pointer_1) -> protoreflect::FieldNumber,
}

function make_oneof_info(od: protoreflect::OneofDescriptor, si: StructInfo, x: Exporter) -> &OneofInfo {
    let mutable oi = &OneofInfo { oneof_desc: od }
    if od.is_synthetic() {
        let fs = si.fields_by_number[od.fields().get(0).number()]
        let field_offset = offset_of(fs)
        oi.which = function(p: Pointer_1) -> protoreflect::FieldNumber {
            if p.is_nil() {
                return 0
            }
            let rv = p.apply(field_offset).as_value_of(fs.type).elem()
            if rv.is_nil() {
                return 0
            }
            return od.fields().get(0).number()
        }
    } else {
        let fs_1 = si.oneofs_by_name[od.name()]
        let field_offset_1 = offset_of(fs_1)
        oi.which = function(p_1: Pointer_1) -> protoreflect::FieldNumber {
            if p_1.is_nil() {
                return 0
            }
            let mutable rv_1 = p_1.apply(field_offset_1).as_value_of(fs_1.type).elem()
            if rv_1.is_nil() {
                return 0
            }
            rv_1 = rv_1.elem()
            if rv_1.is_nil() {
                return 0
            }
            return si.oneof_wrappers_by_type[rv_1.type().elem()]
        }
    }
    return oi
}
