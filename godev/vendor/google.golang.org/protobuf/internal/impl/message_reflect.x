// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module impl

import fmt
import reflect
import "google.golang.org/protobuf/internal/detrand"
import "google.golang.org/protobuf/internal/pragma"
import "google.golang.org/protobuf/reflect/protoreflect"

struct ReflectMessageInfo {
    fields: {protoreflect::FieldNumber: &FieldInfo},
    oneofs: {protoreflect::Name: &OneofInfo},
    field_types: {protoreflect::FieldNumber: any},
    dense_fields: [&FieldInfo],
    range_infos: [any],
    get_unknown: (Pointer_1) -> protoreflect::RawFields,
    set_unknown: (Pointer_1, protoreflect::RawFields) -> unit,
    extension_map: (Pointer_1) -> &ExtensionMap,
    nil_message: AtomicNilMessage,
}

// makeReflectFuncs generates the set of functions to support reflection.
function (mi: &MessageInfo).make_reflect_funcs(t: reflect::Type, si: StructInfo) {
    mi.make_known_fields_func(si)
    mi.make_unknown_fields_func(t, si)
    mi.make_extension_fields_func(t, si)
    mi.make_field_types(si)
}

// makeKnownFieldsFunc generates functions for operations that can be performed
// on each protobuf message field. It takes in a reflect.Type representing the
// Go struct and matches message fields with struct fields.
//
// This code assumes that the struct is well-formed and panics if there are
// any discrepancies.
function (mutable mi: &MessageInfo).make_known_fields_func(si: StructInfo) {
    mi.fields = ({protoreflect::FieldNumber: &FieldInfo})::new()
    let md = mi.desc
    let fds = md.fields()
    {
        let mutable i = 0
        while i < fds.len() {
            let fd = fds.get(i)
            let mutable fs = si.fields_by_number[fd.number()]
            let is_oneof = (fd.containing_oneof() != nil) and not fd.containing_oneof().is_synthetic()
            if is_oneof {
                fs = si.oneofs_by_name[fd.containing_oneof().name()]
            }
            let mutable fi: FieldInfo = FieldInfo {}
            when {
                (fs.type == nil) => {
                    fi = field_info_for_missing(fd)
                }
                is_oneof => {
                    fi = field_info_for_oneof(fd, fs, mi.exporter, si.oneof_wrappers_by_number[fd.number()])
                }
                fd.is_map() => {
                    fi = field_info_for_map(fd, fs, mi.exporter)
                }
                fd.is_list() => {
                    fi = field_info_for_list(fd, fs, mi.exporter)
                }
                (fd.message() != nil) => {
                    fi = field_info_for_message(fd, fs, mi.exporter)
                }
                _ => {
                    fi = field_info_for_scalar(fd, fs, mi.exporter)
                }
            }
            mi.fields[fd.number()] = &fi
            i += 1
        }
    }
    mi.oneofs = ({protoreflect::Name: &OneofInfo})::new()
    {
        let mutable i_1 = 0
        while i_1 < md.oneofs().len() {
            let od = md.oneofs().get(i_1)
            mi.oneofs[od.name()] = make_oneof_info(od, si, mi.exporter)
            i_1 += 1
        }
    }
    mi.dense_fields = ([&FieldInfo])::with_length(fds.len() * 2)
    {
        let mutable i_2 = 0
        while i_2 < fds.len() {
            {
                let fd_1 = fds.get(i_2)
                if (fd_1.number() as integer) < mi.dense_fields.length() {
                    mi.dense_fields[fd_1.number()] = mi.fields[fd_1.number()]
                }
            }
            i_2 += 1
        }
    }
    {
        let mutable i_3 = 0
        while i_3 < fds.len() {
            let fd_2 = fds.get(i_3)
            {
                let od_1 = fd_2.containing_oneof()
                if (od_1 != nil) and not od_1.is_synthetic() {
                    mi.range_infos = mi.range_infos.appending(mi.oneofs[od_1.name()])
                    i_3 += od_1.fields().len()
                } else {
                    mi.range_infos = mi.range_infos.appending(mi.fields[fd_2.number()])
                    i_3 += 1
                }
            }
        }
    }
    if (mi.range_infos.length() > 1) and detrand::bool_val() {
        let mutable i_4 = detrand::intn(mi.range_infos.length() - 1)
        (mi.range_infos[i_4], mi.range_infos[i_4 + 1]) = (mi.range_infos[i_4 + 1], mi.range_infos[i_4])
    }
}

function (mutable mi: &MessageInfo).make_unknown_fields_func(t: reflect::Type, si: StructInfo) {
    when {
        (si.unknown_offset.is_valid() and (si.unknown_type == unknown_fields_a_type)) => {
            mi.get_unknown = function(p: Pointer_1) -> protoreflect::RawFields {
                if p.is_nil() {
                    return nil
                }
                return *p.apply(mi.unknown_offset).bytes()
            }
            mi.set_unknown = function(p_1: Pointer_1, b: protoreflect::RawFields) {
                if p_1.is_nil() {
                    panic("invalid SetUnknown on nil Message")
                }
                *p_1.apply(mi.unknown_offset).bytes() = b
            }
        }
        (si.unknown_offset.is_valid() and (si.unknown_type == unknown_fields_b_type)) => {
            mi.get_unknown = function(p_2: Pointer_1) -> protoreflect::RawFields {
                if p_2.is_nil() {
                    return nil
                }
                let bp = p_2.apply(mi.unknown_offset).bytes_ptr()
                if *bp == nil {
                    return nil
                }
                return **bp
            }
            mi.set_unknown = function(p_3: Pointer_1, b_1: protoreflect::RawFields) {
                if p_3.is_nil() {
                    panic("invalid SetUnknown on nil Message")
                }
                let bp_1 = p_3.apply(mi.unknown_offset).bytes_ptr()
                if *bp_1 == nil {
                    *bp_1 = (function() -> &[byte] { let mutable v: [byte] = nil; return &v })()
                }
                **bp_1 = b_1
            }
        }
        _ => {
            mi.get_unknown = function(_: Pointer_1) -> protoreflect::RawFields {
                return nil
            }
            mi.set_unknown = function(p_4: Pointer_1, _: protoreflect::RawFields) {
                if p_4.is_nil() {
                    panic("invalid SetUnknown on nil Message")
                }
            }
        }
    }
}

function (mutable mi: &MessageInfo).make_extension_fields_func(t: reflect::Type, si: StructInfo) {
    if si.extension_offset.is_valid() {
        mi.extension_map = function(p: Pointer_1) -> &ExtensionMap {
            if p.is_nil() {
                return (nil as (&ExtensionMap))
            }
            let v = p.apply(si.extension_offset).as_value_of(extension_fields_type)
            return (assert_as<&{int32: ExtensionField}>(v.interface()) as (&ExtensionMap))
        }
    } else {
        mi.extension_map = function(_: Pointer_1) -> &ExtensionMap {
            return (nil as (&ExtensionMap))
        }
    }
}

function (mutable mi: &MessageInfo).make_field_types(si: StructInfo) {
    let md = mi.desc
    let fds = md.fields()
    {
        let mutable i = 0
        while i < fds.len() {
            let mutable ft: reflect::Type = nil
            let fd = fds.get(i)
            let mutable fs = si.fields_by_number[fd.number()]
            let is_oneof = (fd.containing_oneof() != nil) and not fd.containing_oneof().is_synthetic()
            if is_oneof {
                fs = si.oneofs_by_name[fd.containing_oneof().name()]
            }
            let mutable is_message: boolean = false
            when {
                (fs.type == nil) => {
                    i += 1
                    continue
                }
                is_oneof => {
                    if (fd.enum() != nil) or (fd.message() != nil) {
                        ft = si.oneof_wrappers_by_number[fd.number()].field(0).type
                    }
                }
                fd.is_map() => {
                    if (fd.map_value().enum() != nil) or (fd.map_value().message() != nil) {
                        ft = fs.type.elem()
                    }
                    is_message = fd.map_value().message() != nil
                }
                fd.is_list() => {
                    if (fd.enum() != nil) or (fd.message() != nil) {
                        ft = fs.type.elem()
                        if ft.kind() == reflect::SLICE {
                            ft = ft.elem()
                        }
                    }
                    is_message = fd.message() != nil
                }
                (fd.enum() != nil) => {
                    ft = fs.type
                    if fd.has_presence() and (ft.kind() == reflect::PTR) {
                        ft = ft.elem()
                    }
                }
                (fd.message() != nil) => {
                    ft = fs.type
                    is_message = true
                }
            }
            if is_message and (ft != nil) and (ft.kind() != reflect::PTR) {
                ft = reflect::ptr_to(ft)
            }
            if ft != nil {
                if mi.field_types == nil {
                    mi.field_types = ({protoreflect::FieldNumber: any})::new()
                }
                mi.field_types[fd.number()] = reflect::zero(ft).interface()
            }
            i += 1
        }
    }
}

type ExtensionMap = {int32: ExtensionField}

export function (m: &ExtensionMap).range(f: (protoreflect::FieldDescriptor, protoreflect::Value) -> boolean) {
    if m != nil {
        for (_, x) in (*m) {
            let xd = x.type().type_descriptor()
            let v = x.value()
            if xd.is_list() and (v.list().len() == 0) {
                continue
            }
            if not f(xd, v) {
                return
            }
        }
    }
}

export function (m: &ExtensionMap).has(xd: protoreflect::ExtensionTypeDescriptor) -> boolean {
    let mutable ok: boolean = false
    _ = ok
    if m == nil {
        return false
    }
    let (x, _tmp) = (*m)[(xd.number() as int32)]
    ok = _tmp
    if not ok {
        return false
    }
    if x.is_unexpanded_lazy() {
        return true
    }
    when {
        xd.is_list() => {
            return x.value().list().len() > 0
        }
        xd.is_map() => {
            return x.value().map().len() > 0
        }
    }
    return true
}

export function (m: &ExtensionMap).clear(xd: protoreflect::ExtensionTypeDescriptor) {
    (*m).remove((xd.number() as int32))
}

export function (m: &ExtensionMap).get(xd: protoreflect::ExtensionTypeDescriptor) -> protoreflect::Value {
    if m != nil {
        {
            let (x, ok) = (*m)[(xd.number() as int32)]
            if ok {
                return x.value()
            }
        }
    }
    return xd.type().zero()
}

export function (m: &ExtensionMap).set(xd: protoreflect::ExtensionTypeDescriptor, v: protoreflect::Value) {
    let xt = xd.type()
    let mutable is_valid = true
    when {
        not xt.is_valid_value(v) => {
            is_valid = false
        }
        xd.is_list() => {
            is_valid = v.list().is_valid()
        }
        xd.is_map() => {
            is_valid = v.map().is_valid()
        }
        (xd.message() != nil) => {
            is_valid = v.message().is_valid()
        }
    }
    if not is_valid {
        panic(fmt::sprintf("%v: assigning invalid value", xd.full_name()))
    }
    if *m == nil {
        *m = ({int32: ExtensionField})::new()
    }
    let x: ExtensionField = ExtensionField {}
    x.set(xt, v)
    (*m)[(xd.number() as int32)] = x
}

export function (m: &ExtensionMap).mutable(xd: protoreflect::ExtensionTypeDescriptor) -> protoreflect::Value {
    if (xd.kind() != protoreflect::MESSAGE_KIND) and (xd.kind() != protoreflect::GROUP_KIND) and not xd.is_list() and not xd.is_map() {
        panic("invalid Mutable on field with non-composite type")
    }
    {
        let (x, ok) = (*m)[(xd.number() as int32)]
        if ok {
            return x.value()
        }
    }
    let v = xd.type().new()
    m.set(xd, v)
    return v
}

// MessageState is a data structure that is nested as the first field in a
// concrete message. It provides a way to implement the ProtoReflect method
// in an allocation-free way without needing to have a shadow Go type generated
// for every message type. This technique only works using unsafe.
//
// Example generated code:
//
//	type M struct {
//		state protoimpl.MessageState
//
//		Field1 int32
//		Field2 string
//		Field3 *BarMessage
//		...
//	}
//
//	func (m *M) ProtoReflect() protoreflect.Message {
//		mi := &file_fizz_buzz_proto_msgInfos[5]
//		if protoimpl.UnsafeEnabled && m != nil {
//			ms := protoimpl.X.MessageStateOf(Pointer(m))
//			if ms.LoadMessageInfo() == nil {
//				ms.StoreMessageInfo(mi)
//			}
//			return ms
//		}
//		return mi.MessageOf(m)
//	}
//
// The MessageState type holds a *MessageInfo, which must be atomically set to
// the message info associated with a given message instance.
// By unsafely converting a *M into a *MessageState, the MessageState object
// has access to all the information needed to implement protobuf reflection.
// It has access to the message info as its first field, and a pointer to the
// MessageState is identical to a pointer to the concrete message value.
//
// Requirements:
//   - The type M must implement protoreflect.ProtoMessage.
//   - The address of m must not be nil.
//   - The address of m and the address of m.state must be equal,
//     even though they are different Go types.
export struct MessageState {
    export pragma::NoUnkeyedLiterals,
    export pragma::DoNotCompare,
    export pragma::DoNotCopy,
    atomic_message_info: &MessageInfo,
}

type MessageState_1 = MessageState

let _: protoreflect::Message = (nil as (&MessageState_1))
let _: Unwrapper = (nil as (&MessageState_1))

// messageDataType is a tuple of a pointer to the message data and
// a pointer to the message type. It is a generalized way of providing a
// reflective view over a message instance. The disadvantage of this approach
// is the need to allocate this tuple of 16B.
struct MessageDataType {
    p: Pointer_1,
    mi: &MessageInfo,
}

type MessageReflectWrapper = MessageDataType
type MessageIfaceWrapper = MessageDataType

let _: protoreflect::Message = (nil as (&MessageReflectWrapper))
let _: Unwrapper = (nil as (&MessageReflectWrapper))
let _: protoreflect::ProtoMessage = (nil as (&MessageIfaceWrapper))
let _: Unwrapper = (nil as (&MessageIfaceWrapper))

// MessageOf returns a reflective view over a message. The input must be a
// pointer to a named Go struct. If the provided type has a ProtoReflect method,
// it must be implemented by calling this method.
export function (mi: &MessageInfo).message_of(m: any) -> protoreflect::Message {
    if reflect::type_of(m) != mi.go_reflect_type {
        panic(fmt::sprintf("type mismatch: got %T, want %v", m, mi.go_reflect_type))
    }
    let p = pointer_of_iface(m)
    if p.is_nil() {
        return mi.nil_message.init(mi)
    }
    return &MessageReflectWrapper { p: p, mi: mi }
}

function (m: &MessageReflectWrapper).pointer() -> Pointer_1 {
    return m.p
}

function (m: &MessageReflectWrapper).message_info() -> &MessageInfo {
    return m.mi
}

// Reset implements the v1 proto.Message.Reset method.
export function (m: &MessageIfaceWrapper).reset() {
    {
        let (mr, ok) = try_as<interface { function reset() }>(m.proto_unwrap())
        if ok {
            mr.reset()
            return
        }
    }
    let rv = reflect::value_of(m.proto_unwrap())
    if (rv.kind() == reflect::PTR) and not rv.is_nil() {
        rv.elem().set(reflect::zero(rv.type().elem()))
    }
}

export function (m: &MessageIfaceWrapper).proto_reflect() -> protoreflect::Message {
    return (m as (&MessageReflectWrapper))
}

function (m: &MessageIfaceWrapper).proto_unwrap() -> any {
    return m.p.as_iface_of(m.mi.go_reflect_type.elem())
}

// checkField verifies that the provided field descriptor is valid.
// Exactly one of the returned values is populated.
function (mi: &MessageInfo).check_field(fd: protoreflect::FieldDescriptor) -> (&FieldInfo, protoreflect::ExtensionTypeDescriptor) {
    let mutable fi: &FieldInfo = nil
    {
        let n = fd.number()
        if (0 < n) and ((n as integer) < mi.dense_fields.length()) {
            fi = mi.dense_fields[n]
        } else {
            fi = mi.fields[n]
        }
    }
    if fi != nil {
        if fi.field_desc != fd {
            {
                let (got, want) = (fd.full_name(), fi.field_desc.full_name())
                if got != want {
                    panic(fmt::sprintf("mismatching field: got %v, want %v", got, want))
                }
            }
            panic(fmt::sprintf("mismatching field: %v", fd.full_name()))
        }
        return (fi, nil)
    }
    if fd.is_extension() {
        {
            let (got_1, want_1) = (fd.containing_message().full_name(), mi.desc.full_name())
            if got_1 != want_1 {
                panic(fmt::sprintf("extension %v has mismatching containing message: got %v, want %v", fd.full_name(), got_1, want_1))
            }
        }
        if not mi.desc.extension_ranges().has(fd.number()) {
            panic(fmt::sprintf("extension %v extends %v outside the extension range", fd.full_name(), mi.desc.full_name()))
        }
        let (xtd, ok) = try_as<protoreflect::ExtensionTypeDescriptor>(fd)
        if not ok {
            panic(fmt::sprintf("extension %v does not implement protoreflect.ExtensionTypeDescriptor", fd.full_name()))
        }
        return (nil, xtd)
    }
    panic(fmt::sprintf("field %v is invalid", fd.full_name()))
}
