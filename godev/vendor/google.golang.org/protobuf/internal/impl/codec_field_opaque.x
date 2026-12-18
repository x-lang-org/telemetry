// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module impl

import fmt
import reflect
import "google.golang.org/protobuf/encoding/protowire"
import "google.golang.org/protobuf/internal/errors"
import "google.golang.org/protobuf/reflect/protoreflect"

function make_opaque_message_field_coder(fd: protoreflect::FieldDescriptor, ft: reflect::Type) -> (&MessageInfo, PointerCoderFuncs) {
    let mi = get_message_info(ft)
    if mi == nil {
        panic(fmt::sprintf("invalid field: %v: unsupported message type %v", fd.full_name(), ft))
    }
    when fd.kind() is {
        protoreflect::MESSAGE_KIND => {
            return (mi, PointerCoderFuncs { size: size_opaque_message, marshal: append_opaque_message, unmarshal: consume_opaque_message, is_init: is_init_opaque_message, merge: merge_opaque_message })
        }
        protoreflect::GROUP_KIND => {
            return (mi, PointerCoderFuncs { size: size_opaque_group, marshal: append_opaque_group, unmarshal: consume_opaque_group, is_init: is_init_opaque_message, merge: merge_opaque_message })
        }
    }
    panic("unexpected field kind")
}

function size_opaque_message(p: Pointer_1, f: &CoderFieldInfo, opts: MarshalOptions) -> integer {
    return protowire::size_bytes(f.mi.size_pointer(p.atomic_get_pointer(), opts)) + f.tagsize
}

function append_opaque_message(mutable b: [byte], p: Pointer_1, f: &CoderFieldInfo, opts: MarshalOptions) -> ([byte], Error) {
    let mp = p.atomic_get_pointer()
    let calculated_size = f.mi.size_pointer(mp, opts)
    b = protowire::append_varint(b, f.wiretag)
    b = protowire::append_varint(b, (calculated_size as uint64))
    let before = b.length()
    let (_tmp, err) = f.mi.marshal_append_pointer(b, mp, opts)
    b = _tmp
    {
        let measured_size = b.length() - before
        if (calculated_size != measured_size) and (err == nil) {
            return (nil, errors::mismatched_size_calculation(calculated_size, measured_size))
        }
    }
    return (b, err)
}

function consume_opaque_message(b: [byte], p: Pointer_1, wtyp: protowire::Type, f: &CoderFieldInfo, opts: UnmarshalOptions) -> (UnmarshalOutput, Error) {
    let mutable out: UnmarshalOutput = UnmarshalOutput {}
    _ = out
    let mutable err: Error = nil
    _ = err
    if wtyp != protowire::BYTES_TYPE {
        return (out, err_unknown)
    }
    let (v, n) = protowire::consume_bytes(b)
    if n < 0 {
        return (out, err_decode)
    }
    let mutable mp = p.atomic_get_pointer()
    if mp.is_nil() {
        mp = p.atomic_set_pointer_if_nil(pointer_of_value(reflect::new(f.mi.go_reflect_type.elem())))
    }
    let (o, _tmp) = f.mi.unmarshal_pointer(v, mp, 0, opts)
    err = _tmp
    if err != nil {
        return (out, err)
    }
    out.n = n
    out.initialized = o.initialized
    return (out, nil)
}

function is_init_opaque_message(p: Pointer_1, f: &CoderFieldInfo) -> Error {
    let mp = p.atomic_get_pointer()
    if mp.is_nil() {
        return nil
    }
    return f.mi.check_initialized_pointer(mp)
}

function merge_opaque_message(dst: Pointer_1, src: Pointer_1, f: &CoderFieldInfo, opts: MergeOptions) {
    let mutable dstmp = dst.atomic_get_pointer()
    if dstmp.is_nil() {
        dstmp = dst.atomic_set_pointer_if_nil(pointer_of_value(reflect::new(f.mi.go_reflect_type.elem())))
    }
    f.mi.merge_pointer(dstmp, src.atomic_get_pointer(), opts)
}

function size_opaque_group(p: Pointer_1, f: &CoderFieldInfo, opts: MarshalOptions) -> integer {
    return (2 * f.tagsize) + f.mi.size_pointer(p.atomic_get_pointer(), opts)
}

function append_opaque_group(mutable b: [byte], p: Pointer_1, f: &CoderFieldInfo, opts: MarshalOptions) -> ([byte], Error) {
    b = protowire::append_varint(b, f.wiretag)
    let (_tmp, err) = f.mi.marshal_append_pointer(b, p.atomic_get_pointer(), opts)
    b = _tmp
    b = protowire::append_varint(b, f.wiretag + 1)
    return (b, err)
}

function consume_opaque_group(b: [byte], p: Pointer_1, wtyp: protowire::Type, f: &CoderFieldInfo, opts: UnmarshalOptions) -> (UnmarshalOutput, Error) {
    let mutable out: UnmarshalOutput = UnmarshalOutput {}
    _ = out
    if wtyp != protowire::START_GROUP_TYPE {
        return (out, err_unknown)
    }
    let mutable mp = p.atomic_get_pointer()
    if mp.is_nil() {
        mp = p.atomic_set_pointer_if_nil(pointer_of_value(reflect::new(f.mi.go_reflect_type.elem())))
    }
    let (o, e) = f.mi.unmarshal_pointer(b, mp, f.num, opts)
    return (o, e)
}

function make_opaque_repeated_message_field_coder(fd: protoreflect::FieldDescriptor, ft: reflect::Type) -> (&MessageInfo, PointerCoderFuncs) {
    if (ft.kind() != reflect::PTR) or (ft.elem().kind() != reflect::SLICE) {
        panic(fmt::sprintf("invalid field: %v: unsupported type for opaque repeated message: %v", fd.full_name(), ft))
    }
    let mt = ft.elem().elem()
    let mi = get_message_info(mt)
    if mi == nil {
        panic(fmt::sprintf("invalid field: %v: unsupported message type %v", fd.full_name(), mt))
    }
    when fd.kind() is {
        protoreflect::MESSAGE_KIND => {
            return (mi, PointerCoderFuncs { size: size_opaque_message_slice, marshal: append_opaque_message_slice, unmarshal: consume_opaque_message_slice, is_init: is_init_opaque_message_slice, merge: merge_opaque_message_slice })
        }
        protoreflect::GROUP_KIND => {
            return (mi, PointerCoderFuncs { size: size_opaque_group_slice, marshal: append_opaque_group_slice, unmarshal: consume_opaque_group_slice, is_init: is_init_opaque_message_slice, merge: merge_opaque_message_slice })
        }
    }
    panic("unexpected field kind")
}

function size_opaque_message_slice(p: Pointer_1, f: &CoderFieldInfo, opts: MarshalOptions) -> integer {
    let s = p.atomic_get_pointer().pointer_slice()
    let mutable n = 0
    for v in s {
        n += protowire::size_bytes(f.mi.size_pointer(v, opts)) + f.tagsize
    }
    return n
}

function append_opaque_message_slice(mutable b: [byte], p: Pointer_1, f: &CoderFieldInfo, opts: MarshalOptions) -> ([byte], Error) {
    let s = p.atomic_get_pointer().pointer_slice()
    let mutable err: Error = nil
    for v in s {
        b = protowire::append_varint(b, f.wiretag)
        let siz = f.mi.size_pointer(v, opts)
        b = protowire::append_varint(b, (siz as uint64))
        let before = b.length()
        (b, err) = f.mi.marshal_append_pointer(b, v, opts)
        if err != nil {
            return (b, err)
        }
        {
            let measured_size = b.length() - before
            if siz != measured_size {
                return (nil, errors::mismatched_size_calculation(siz, measured_size))
            }
        }
    }
    return (b, nil)
}

function consume_opaque_message_slice(b: [byte], p: Pointer_1, wtyp: protowire::Type, f: &CoderFieldInfo, opts: UnmarshalOptions) -> (UnmarshalOutput, Error) {
    let mutable out: UnmarshalOutput = UnmarshalOutput {}
    _ = out
    let mutable err: Error = nil
    _ = err
    if wtyp != protowire::BYTES_TYPE {
        return (out, err_unknown)
    }
    let (v, n) = protowire::consume_bytes(b)
    if n < 0 {
        return (out, err_decode)
    }
    let mp = pointer_of_value(reflect::new(f.mi.go_reflect_type.elem()))
    let (o, _tmp) = f.mi.unmarshal_pointer(v, mp, 0, opts)
    err = _tmp
    if err != nil {
        return (out, err)
    }
    let mutable sp = p.atomic_get_pointer()
    if sp.is_nil() {
        sp = p.atomic_set_pointer_if_nil(pointer_of_value(reflect::new(f.ft.elem())))
    }
    sp.append_pointer_slice(mp)
    out.n = n
    out.initialized = o.initialized
    return (out, nil)
}

function is_init_opaque_message_slice(p: Pointer_1, f: &CoderFieldInfo) -> Error {
    let sp = p.atomic_get_pointer()
    if sp.is_nil() {
        return nil
    }
    let s = sp.pointer_slice()
    for v in s {
        {
            let err = f.mi.check_initialized_pointer(v)
            if err != nil {
                return err
            }
        }
    }
    return nil
}

function merge_opaque_message_slice(dst: Pointer_1, src: Pointer_1, f: &CoderFieldInfo, opts: MergeOptions) {
    let mutable ds = dst.atomic_get_pointer()
    if ds.is_nil() {
        ds = dst.atomic_set_pointer_if_nil(pointer_of_value(reflect::new(f.ft.elem())))
    }
    for sp in src.atomic_get_pointer().pointer_slice() {
        let dm = pointer_of_value(reflect::new(f.mi.go_reflect_type.elem()))
        f.mi.merge_pointer(dm, sp, opts)
        ds.append_pointer_slice(dm)
    }
}

function size_opaque_group_slice(p: Pointer_1, f: &CoderFieldInfo, opts: MarshalOptions) -> integer {
    let s = p.atomic_get_pointer().pointer_slice()
    let mutable n = 0
    for v in s {
        n += (2 * f.tagsize) + f.mi.size_pointer(v, opts)
    }
    return n
}

function append_opaque_group_slice(mutable b: [byte], p: Pointer_1, f: &CoderFieldInfo, opts: MarshalOptions) -> ([byte], Error) {
    let s = p.atomic_get_pointer().pointer_slice()
    let mutable err: Error = nil
    for v in s {
        b = protowire::append_varint(b, f.wiretag)
        (b, err) = f.mi.marshal_append_pointer(b, v, opts)
        if err != nil {
            return (b, err)
        }
        b = protowire::append_varint(b, f.wiretag + 1)
    }
    return (b, nil)
}

function consume_opaque_group_slice(b: [byte], p: Pointer_1, wtyp: protowire::Type, f: &CoderFieldInfo, opts: UnmarshalOptions) -> (UnmarshalOutput, Error) {
    let mutable out: UnmarshalOutput = UnmarshalOutput {}
    _ = out
    let mutable err: Error = nil
    _ = err
    if wtyp != protowire::START_GROUP_TYPE {
        return (out, err_unknown)
    }
    let mp = pointer_of_value(reflect::new(f.mi.go_reflect_type.elem()))
    (out, err) = f.mi.unmarshal_pointer(b, mp, f.num, opts)
    if err != nil {
        return (out, err)
    }
    let mutable sp = p.atomic_get_pointer()
    if sp.is_nil() {
        sp = p.atomic_set_pointer_if_nil(pointer_of_value(reflect::new(f.ft.elem())))
    }
    sp.append_pointer_slice(mp)
    return (out, err)
}
