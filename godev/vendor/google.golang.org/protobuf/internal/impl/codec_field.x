// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module impl

import reflect
import "google.golang.org/protobuf/encoding/protowire"
import "google.golang.org/protobuf/internal/errors"
import "google.golang.org/protobuf/proto"
import "google.golang.org/protobuf/reflect/protoreflect"
import "google.golang.org/protobuf/runtime/protoiface"

struct ErrInvalidUTF8 {
}

export function (self_recv: ErrInvalidUTF8).error() -> string {
    return "string field contains invalid UTF-8"
}

export function (self_recv: ErrInvalidUTF8).invalid_utf8() -> boolean {
    return true
}

export function (self_recv: ErrInvalidUTF8).unwrap() -> Error {
    return errors::error_val
}

// initOneofFieldCoders initializes the fast-path functions for the fields in a oneof.
//
// For size, marshal, and isInit operations, functions are set only on the first field
// in the oneof. The functions are called when the oneof is non-nil, and will dispatch
// to the appropriate field-specific function as necessary.
//
// The unmarshal function is set on each field individually as usual.
function (mutable mi: &MessageInfo).init_oneof_field_coders(od: protoreflect::OneofDescriptor, si: StructInfo) {
    let fs = si.oneofs_by_name[od.name()]
    let ft = fs.type
    let mutable oneof_fields = ({reflect::Type: &CoderFieldInfo})::new()
    let mutable need_is_init = false
    let fields = od.fields()
    {
        let (mutable i, lim) = (0, fields.len())
        while i < lim {
            let fd = od.fields().get(i)
            let num = fd.number()
            let mutable cf = *mi.coder_fields[num]
            let ot = si.oneof_wrappers_by_number[num]
            cf.ft = ot.field(0).type
            (cf.mi, cf.funcs) = field_coder(fd, cf.ft)
            oneof_fields[ot] = &cf
            if cf.funcs.is_init != nil {
                need_is_init = true
            }
            mi.coder_fields[num].funcs.unmarshal = function(b: [byte], p: Pointer_1, wtyp: protowire::Type, f: &CoderFieldInfo, opts: UnmarshalOptions) -> (UnmarshalOutput, Error) {
                let mutable vw: reflect::Value = reflect::Value {}
                let vi = p.as_value_of(ft).elem()
                if not vi.is_nil() and not vi.elem().is_nil() and (vi.elem().elem().type() == ot) {
                    vw = vi.elem()
                } else {
                    vw = reflect::new(ot)
                }
                let (mutable out, err) = cf.funcs.unmarshal(b, pointer_of_value(vw).apply(zero_offset), wtyp, &cf, opts)
                if err != nil {
                    return (out, err)
                }
                if cf.funcs.is_init == nil {
                    out.initialized = true
                }
                vi.set(vw)
                return (out, nil)
            }
            i += 1
        }
    }
    let get_info = function(p_1: Pointer_1) -> (Pointer_1, &CoderFieldInfo) {
        let mutable v = p_1.as_value_of(ft).elem()
        if v.is_nil() {
            return (Pointer_1 {}, nil)
        }
        v = v.elem()
        if v.is_nil() {
            return (Pointer_1 {}, nil)
        }
        return (pointer_of_value(v).apply(zero_offset), oneof_fields[v.elem().type()])
    }
    let mutable first = mi.coder_fields[od.fields().get(0).number()]
    first.funcs.size = function(mutable p_2: Pointer_1, _: &CoderFieldInfo, opts_1: MarshalOptions) -> integer {
        let (_tmp, info) = get_info(p_2)
        p_2 = _tmp
        if (info == nil) or (info.funcs.size == nil) {
            return 0
        }
        return info.funcs.size(p_2, info, opts_1)
    }
    first.funcs.marshal = function(b_1: [byte], mutable p_3: Pointer_1, _: &CoderFieldInfo, opts_2: MarshalOptions) -> ([byte], Error) {
        let (_tmp_1, info_1) = get_info(p_3)
        p_3 = _tmp_1
        if (info_1 == nil) or (info_1.funcs.marshal == nil) {
            return (b_1, nil)
        }
        return info_1.funcs.marshal(b_1, p_3, info_1, opts_2)
    }
    first.funcs.merge = function(dst: Pointer_1, src: Pointer_1, _: &CoderFieldInfo, opts_3: MergeOptions) {
        let (srcp, srcinfo) = get_info(src)
        if (srcinfo == nil) or (srcinfo.funcs.merge == nil) {
            return
        }
        let (mutable dstp, dstinfo) = get_info(dst)
        if dstinfo != srcinfo {
            dst.as_value_of(ft).elem().set(reflect::new(src.as_value_of(ft).elem().elem().elem().type()))
            dstp = pointer_of_value(dst.as_value_of(ft).elem().elem()).apply(zero_offset)
        }
        srcinfo.funcs.merge(dstp, srcp, srcinfo, opts_3)
    }
    if need_is_init {
        first.funcs.is_init = function(mutable p_4: Pointer_1, _: &CoderFieldInfo) -> Error {
            let (_tmp_2, info_2) = get_info(p_4)
            p_4 = _tmp_2
            if (info_2 == nil) or (info_2.funcs.is_init == nil) {
                return nil
            }
            return info_2.funcs.is_init(p_4, info_2)
        }
    }
}

function make_message_field_coder(fd: protoreflect::FieldDescriptor, ft: reflect::Type) -> PointerCoderFuncs {
    {
        let mi = get_message_info(ft)
        if mi != nil {
            let mutable funcs = PointerCoderFuncs { size: size_message_info, marshal: append_message_info, unmarshal: consume_message_info, merge: merge_message }
            if needs_init_check(mi.desc) {
                funcs.is_init = is_init_message_info
            }
            return funcs
        } else {
            return PointerCoderFuncs { size: function(p: Pointer_1, f: &CoderFieldInfo, opts: MarshalOptions) -> integer {
                let m = as_message(p.as_value_of(ft).elem())
                return size_message(m, f.tagsize, opts)
            }, marshal: function(b: [byte], p_1: Pointer_1, f_1: &CoderFieldInfo, opts_1: MarshalOptions) -> ([byte], Error) {
                let m_1 = as_message(p_1.as_value_of(ft).elem())
                return append_message(b, m_1, f_1.wiretag, opts_1)
            }, unmarshal: function(b_1: [byte], p_2: Pointer_1, wtyp: protowire::Type, f_2: &CoderFieldInfo, opts_2: UnmarshalOptions) -> (UnmarshalOutput, Error) {
                let mp = p_2.as_value_of(ft).elem()
                if mp.is_nil() {
                    mp.set(reflect::new(ft.elem()))
                }
                return consume_message(b_1, as_message(mp), wtyp, opts_2)
            }, is_init: function(p_3: Pointer_1, f_3: &CoderFieldInfo) -> Error {
                let m_2 = as_message(p_3.as_value_of(ft).elem())
                return proto::check_initialized(m_2)
            }, merge: merge_message }
        }
    }
}

function size_message_info(p: Pointer_1, f: &CoderFieldInfo, opts: MarshalOptions) -> integer {
    return protowire::size_bytes(f.mi.size_pointer(p.elem(), opts)) + f.tagsize
}

function append_message_info(mutable b: [byte], p: Pointer_1, f: &CoderFieldInfo, opts: MarshalOptions) -> ([byte], Error) {
    let calculated_size = f.mi.size_pointer(p.elem(), opts)
    b = protowire::append_varint(b, f.wiretag)
    b = protowire::append_varint(b, (calculated_size as uint64))
    let before = b.length()
    let (_tmp, err) = f.mi.marshal_append_pointer(b, p.elem(), opts)
    b = _tmp
    {
        let measured_size = b.length() - before
        if (calculated_size != measured_size) and (err == nil) {
            return (nil, errors::mismatched_size_calculation(calculated_size, measured_size))
        }
    }
    return (b, err)
}

function consume_message_info(b: [byte], p: Pointer_1, wtyp: protowire::Type, f: &CoderFieldInfo, opts: UnmarshalOptions) -> (UnmarshalOutput, Error) {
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
    if p.elem().is_nil() {
        p.set_pointer(pointer_of_value(reflect::new(f.mi.go_reflect_type.elem())))
    }
    let (o, _tmp) = f.mi.unmarshal_pointer(v, p.elem(), 0, opts)
    err = _tmp
    if err != nil {
        return (out, err)
    }
    out.n = n
    out.initialized = o.initialized
    return (out, nil)
}

function is_init_message_info(p: Pointer_1, f: &CoderFieldInfo) -> Error {
    return f.mi.check_initialized_pointer(p.elem())
}

function size_message(m: proto::Message, tagsize: integer, opts: MarshalOptions) -> integer {
    return protowire::size_bytes(opts.options().size(m)) + tagsize
}

function append_message(mutable b: [byte], m: proto::Message, wiretag: uint64, opts: MarshalOptions) -> ([byte], Error) {
    let mopts = opts.options()
    let calculated_size = mopts.size(m)
    b = protowire::append_varint(b, wiretag)
    b = protowire::append_varint(b, (calculated_size as uint64))
    let before = b.length()
    let (_tmp, err) = mopts.marshal_append(b, m)
    b = _tmp
    {
        let measured_size = b.length() - before
        if (calculated_size != measured_size) and (err == nil) {
            return (nil, errors::mismatched_size_calculation(calculated_size, measured_size))
        }
    }
    return (b, err)
}

function consume_message(b: [byte], m: proto::Message, wtyp: protowire::Type, opts: UnmarshalOptions) -> (UnmarshalOutput, Error) {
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
    let (o, _tmp) = opts.options().unmarshal_state(protoiface::UnmarshalInput { buf: v, message: m.proto_reflect() })
    err = _tmp
    if err != nil {
        return (out, err)
    }
    out.n = n
    out.initialized = (o.flags & protoiface::UNMARSHAL_INITIALIZED) != 0
    return (out, nil)
}

function size_message_value(v: protoreflect::Value, tagsize: integer, opts: MarshalOptions) -> integer {
    let m = v.message().interface()
    return size_message(m, tagsize, opts)
}

function append_message_value(b: [byte], v: protoreflect::Value, wiretag: uint64, opts: MarshalOptions) -> ([byte], Error) {
    let m = v.message().interface()
    return append_message(b, m, wiretag, opts)
}

function consume_message_value(b: [byte], v: protoreflect::Value, _: protowire::Number, wtyp: protowire::Type, opts: UnmarshalOptions) -> (protoreflect::Value, UnmarshalOutput, Error) {
    let m = v.message().interface()
    let (out, err) = consume_message(b, m, wtyp, opts)
    return (v, out, err)
}

function is_init_message_value(v: protoreflect::Value) -> Error {
    let m = v.message().interface()
    return proto::check_initialized(m)
}

let coder_message_value = ValueCoderFuncs { size: size_message_value, marshal: append_message_value, unmarshal: consume_message_value, is_init: is_init_message_value, merge: merge_message_value }

function size_group_value(v: protoreflect::Value, tagsize: integer, opts: MarshalOptions) -> integer {
    let m = v.message().interface()
    return size_group(m, tagsize, opts)
}

function append_group_value(b: [byte], v: protoreflect::Value, wiretag: uint64, opts: MarshalOptions) -> ([byte], Error) {
    let m = v.message().interface()
    return append_group(b, m, wiretag, opts)
}

function consume_group_value(b: [byte], v: protoreflect::Value, num: protowire::Number, wtyp: protowire::Type, opts: UnmarshalOptions) -> (protoreflect::Value, UnmarshalOutput, Error) {
    let m = v.message().interface()
    let (out, err) = consume_group(b, m, num, wtyp, opts)
    return (v, out, err)
}

let coder_group_value = ValueCoderFuncs { size: size_group_value, marshal: append_group_value, unmarshal: consume_group_value, is_init: is_init_message_value, merge: merge_message_value }

function make_group_field_coder(fd: protoreflect::FieldDescriptor, ft: reflect::Type) -> PointerCoderFuncs {
    let num = fd.number()
    {
        let mi = get_message_info(ft)
        if mi != nil {
            let mutable funcs = PointerCoderFuncs { size: size_group_type, marshal: append_group_type, unmarshal: consume_group_type, merge: merge_message }
            if needs_init_check(mi.desc) {
                funcs.is_init = is_init_message_info
            }
            return funcs
        } else {
            return PointerCoderFuncs { size: function(p: Pointer_1, f: &CoderFieldInfo, opts: MarshalOptions) -> integer {
                let m = as_message(p.as_value_of(ft).elem())
                return size_group(m, f.tagsize, opts)
            }, marshal: function(b: [byte], p_1: Pointer_1, f_1: &CoderFieldInfo, opts_1: MarshalOptions) -> ([byte], Error) {
                let m_1 = as_message(p_1.as_value_of(ft).elem())
                return append_group(b, m_1, f_1.wiretag, opts_1)
            }, unmarshal: function(b_1: [byte], p_2: Pointer_1, wtyp: protowire::Type, f_2: &CoderFieldInfo, opts_2: UnmarshalOptions) -> (UnmarshalOutput, Error) {
                let mp = p_2.as_value_of(ft).elem()
                if mp.is_nil() {
                    mp.set(reflect::new(ft.elem()))
                }
                return consume_group(b_1, as_message(mp), num, wtyp, opts_2)
            }, is_init: function(p_3: Pointer_1, f_3: &CoderFieldInfo) -> Error {
                let m_2 = as_message(p_3.as_value_of(ft).elem())
                return proto::check_initialized(m_2)
            }, merge: merge_message }
        }
    }
}

function size_group_type(p: Pointer_1, f: &CoderFieldInfo, opts: MarshalOptions) -> integer {
    return (2 * f.tagsize) + f.mi.size_pointer(p.elem(), opts)
}

function append_group_type(mutable b: [byte], p: Pointer_1, f: &CoderFieldInfo, opts: MarshalOptions) -> ([byte], Error) {
    b = protowire::append_varint(b, f.wiretag)
    let (_tmp, err) = f.mi.marshal_append_pointer(b, p.elem(), opts)
    b = _tmp
    b = protowire::append_varint(b, f.wiretag + 1)
    return (b, err)
}

function consume_group_type(b: [byte], p: Pointer_1, wtyp: protowire::Type, f: &CoderFieldInfo, opts: UnmarshalOptions) -> (UnmarshalOutput, Error) {
    let mutable out: UnmarshalOutput = UnmarshalOutput {}
    _ = out
    if wtyp != protowire::START_GROUP_TYPE {
        return (out, err_unknown)
    }
    if p.elem().is_nil() {
        p.set_pointer(pointer_of_value(reflect::new(f.mi.go_reflect_type.elem())))
    }
    return f.mi.unmarshal_pointer(b, p.elem(), f.num, opts)
}

function size_group(m: proto::Message, tagsize: integer, opts: MarshalOptions) -> integer {
    return (2 * tagsize) + opts.options().size(m)
}

function append_group(mutable b: [byte], m: proto::Message, wiretag: uint64, opts: MarshalOptions) -> ([byte], Error) {
    b = protowire::append_varint(b, wiretag)
    let (_tmp, err) = opts.options().marshal_append(b, m)
    b = _tmp
    b = protowire::append_varint(b, wiretag + 1)
    return (b, err)
}

function consume_group(mutable b: [byte], m: proto::Message, num: protowire::Number, wtyp: protowire::Type, opts: UnmarshalOptions) -> (UnmarshalOutput, Error) {
    let mutable out: UnmarshalOutput = UnmarshalOutput {}
    _ = out
    let mutable err: Error = nil
    _ = err
    if wtyp != protowire::START_GROUP_TYPE {
        return (out, err_unknown)
    }
    let (_tmp, n) = protowire::consume_group(num, b)
    b = _tmp
    if n < 0 {
        return (out, err_decode)
    }
    let (o, _tmp_1) = opts.options().unmarshal_state(protoiface::UnmarshalInput { buf: b, message: m.proto_reflect() })
    err = _tmp_1
    if err != nil {
        return (out, err)
    }
    out.n = n
    out.initialized = (o.flags & protoiface::UNMARSHAL_INITIALIZED) != 0
    return (out, nil)
}

function make_message_slice_field_coder(fd: protoreflect::FieldDescriptor, ft: reflect::Type) -> PointerCoderFuncs {
    {
        let mi = get_message_info(ft)
        if mi != nil {
            let mutable funcs = PointerCoderFuncs { size: size_message_slice_info, marshal: append_message_slice_info, unmarshal: consume_message_slice_info, merge: merge_message_slice }
            if needs_init_check(mi.desc) {
                funcs.is_init = is_init_message_slice_info
            }
            return funcs
        }
    }
    return PointerCoderFuncs { size: function(p: Pointer_1, f: &CoderFieldInfo, opts: MarshalOptions) -> integer {
        return size_message_slice(p, ft, f.tagsize, opts)
    }, marshal: function(b: [byte], p_1: Pointer_1, f_1: &CoderFieldInfo, opts_1: MarshalOptions) -> ([byte], Error) {
        return append_message_slice(b, p_1, f_1.wiretag, ft, opts_1)
    }, unmarshal: function(b_1: [byte], p_2: Pointer_1, wtyp: protowire::Type, f_2: &CoderFieldInfo, opts_2: UnmarshalOptions) -> (UnmarshalOutput, Error) {
        return consume_message_slice(b_1, p_2, ft, wtyp, opts_2)
    }, is_init: function(p_3: Pointer_1, f_3: &CoderFieldInfo) -> Error {
        return is_init_message_slice(p_3, ft)
    }, merge: merge_message_slice }
}

function size_message_slice_info(p: Pointer_1, f: &CoderFieldInfo, opts: MarshalOptions) -> integer {
    let s = p.pointer_slice()
    let mutable n = 0
    for v in s {
        n += protowire::size_bytes(f.mi.size_pointer(v, opts)) + f.tagsize
    }
    return n
}

function append_message_slice_info(mutable b: [byte], p: Pointer_1, f: &CoderFieldInfo, opts: MarshalOptions) -> ([byte], Error) {
    let s = p.pointer_slice()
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

function consume_message_slice_info(b: [byte], p: Pointer_1, wtyp: protowire::Type, f: &CoderFieldInfo, opts: UnmarshalOptions) -> (UnmarshalOutput, Error) {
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
    let m = reflect::new(f.mi.go_reflect_type.elem()).interface()
    let mp = pointer_of_iface(m)
    let (o, _tmp) = f.mi.unmarshal_pointer(v, mp, 0, opts)
    err = _tmp
    if err != nil {
        return (out, err)
    }
    p.append_pointer_slice(mp)
    out.n = n
    out.initialized = o.initialized
    return (out, nil)
}

function is_init_message_slice_info(p: Pointer_1, f: &CoderFieldInfo) -> Error {
    let s = p.pointer_slice()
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

function size_message_slice(p: Pointer_1, go_type: reflect::Type, tagsize: integer, opts: MarshalOptions) -> integer {
    let mopts = opts.options()
    let s = p.pointer_slice()
    let mutable n = 0
    for v in s {
        let m = as_message(v.as_value_of(go_type.elem()))
        n += protowire::size_bytes(mopts.size(m)) + tagsize
    }
    return n
}

function append_message_slice(mutable b: [byte], p: Pointer_1, wiretag: uint64, go_type: reflect::Type, opts: MarshalOptions) -> ([byte], Error) {
    let mopts = opts.options()
    let s = p.pointer_slice()
    let mutable err: Error = nil
    for v in s {
        let m = as_message(v.as_value_of(go_type.elem()))
        b = protowire::append_varint(b, wiretag)
        let siz = mopts.size(m)
        b = protowire::append_varint(b, (siz as uint64))
        let before = b.length()
        (b, err) = mopts.marshal_append(b, m)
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

function consume_message_slice(b: [byte], p: Pointer_1, go_type: reflect::Type, wtyp: protowire::Type, opts: UnmarshalOptions) -> (UnmarshalOutput, Error) {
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
    let mp = reflect::new(go_type.elem())
    let (o, _tmp) = opts.options().unmarshal_state(protoiface::UnmarshalInput { buf: v, message: as_message(mp).proto_reflect() })
    err = _tmp
    if err != nil {
        return (out, err)
    }
    p.append_pointer_slice(pointer_of_value(mp))
    out.n = n
    out.initialized = (o.flags & protoiface::UNMARSHAL_INITIALIZED) != 0
    return (out, nil)
}

function is_init_message_slice(p: Pointer_1, go_type: reflect::Type) -> Error {
    let s = p.pointer_slice()
    for v in s {
        let m = as_message(v.as_value_of(go_type.elem()))
        {
            let err = proto::check_initialized(m)
            if err != nil {
                return err
            }
        }
    }
    return nil
}

function size_message_slice_value(listv: protoreflect::Value, tagsize: integer, opts: MarshalOptions) -> integer {
    let mopts = opts.options()
    let list = listv.list()
    let mutable n = 0
    {
        let (mutable i, llen) = (0, list.len())
        while i < llen {
            let m = list.get(i).message().interface()
            n += protowire::size_bytes(mopts.size(m)) + tagsize
            i += 1
        }
    }
    return n
}

function append_message_slice_value(mutable b: [byte], listv: protoreflect::Value, wiretag: uint64, opts: MarshalOptions) -> ([byte], Error) {
    let list = listv.list()
    let mopts = opts.options()
    {
        let (mutable i, llen) = (0, list.len())
        while i < llen {
            let m = list.get(i).message().interface()
            b = protowire::append_varint(b, wiretag)
            let siz = mopts.size(m)
            b = protowire::append_varint(b, (siz as uint64))
            let before = b.length()
            let mutable err: Error = nil
            (b, err) = mopts.marshal_append(b, m)
            if err != nil {
                return (b, err)
            }
            {
                let measured_size = b.length() - before
                if siz != measured_size {
                    return (nil, errors::mismatched_size_calculation(siz, measured_size))
                }
            }
            i += 1
        }
    }
    return (b, nil)
}

function consume_message_slice_value(b: [byte], listv: protoreflect::Value, _: protowire::Number, wtyp: protowire::Type, opts: UnmarshalOptions) -> (protoreflect::Value, UnmarshalOutput, Error) {
    let mutable out: UnmarshalOutput = UnmarshalOutput {}
    _ = out
    let mutable err: Error = nil
    _ = err
    let list = listv.list()
    if wtyp != protowire::BYTES_TYPE {
        return (protoreflect::Value {}, out, err_unknown)
    }
    let (v, n) = protowire::consume_bytes(b)
    if n < 0 {
        return (protoreflect::Value {}, out, err_decode)
    }
    let m = list.new_element()
    let (o, _tmp) = opts.options().unmarshal_state(protoiface::UnmarshalInput { buf: v, message: m.message() })
    err = _tmp
    if err != nil {
        return (protoreflect::Value {}, out, err)
    }
    list.append(m)
    out.n = n
    out.initialized = (o.flags & protoiface::UNMARSHAL_INITIALIZED) != 0
    return (listv, out, nil)
}

function is_init_message_slice_value(listv: protoreflect::Value) -> Error {
    let list = listv.list()
    {
        let (mutable i, llen) = (0, list.len())
        while i < llen {
            let m = list.get(i).message().interface()
            {
                let err = proto::check_initialized(m)
                if err != nil {
                    return err
                }
            }
            i += 1
        }
    }
    return nil
}

let coder_message_slice_value = ValueCoderFuncs { size: size_message_slice_value, marshal: append_message_slice_value, unmarshal: consume_message_slice_value, is_init: is_init_message_slice_value, merge: merge_message_list_value }

function size_group_slice_value(listv: protoreflect::Value, tagsize: integer, opts: MarshalOptions) -> integer {
    let mopts = opts.options()
    let list = listv.list()
    let mutable n = 0
    {
        let (mutable i, llen) = (0, list.len())
        while i < llen {
            let m = list.get(i).message().interface()
            n += (2 * tagsize) + mopts.size(m)
            i += 1
        }
    }
    return n
}

function append_group_slice_value(mutable b: [byte], listv: protoreflect::Value, wiretag: uint64, opts: MarshalOptions) -> ([byte], Error) {
    let list = listv.list()
    let mopts = opts.options()
    {
        let (mutable i, llen) = (0, list.len())
        while i < llen {
            let m = list.get(i).message().interface()
            b = protowire::append_varint(b, wiretag)
            let mutable err: Error = nil
            (b, err) = mopts.marshal_append(b, m)
            if err != nil {
                return (b, err)
            }
            b = protowire::append_varint(b, wiretag + 1)
            i += 1
        }
    }
    return (b, nil)
}

function consume_group_slice_value(mutable b: [byte], listv: protoreflect::Value, num: protowire::Number, wtyp: protowire::Type, opts: UnmarshalOptions) -> (protoreflect::Value, UnmarshalOutput, Error) {
    let mutable out: UnmarshalOutput = UnmarshalOutput {}
    _ = out
    let mutable err: Error = nil
    _ = err
    let list = listv.list()
    if wtyp != protowire::START_GROUP_TYPE {
        return (protoreflect::Value {}, out, err_unknown)
    }
    let (_tmp, n) = protowire::consume_group(num, b)
    b = _tmp
    if n < 0 {
        return (protoreflect::Value {}, out, err_decode)
    }
    let m = list.new_element()
    let (o, _tmp_1) = opts.options().unmarshal_state(protoiface::UnmarshalInput { buf: b, message: m.message() })
    err = _tmp_1
    if err != nil {
        return (protoreflect::Value {}, out, err)
    }
    list.append(m)
    out.n = n
    out.initialized = (o.flags & protoiface::UNMARSHAL_INITIALIZED) != 0
    return (listv, out, nil)
}

let coder_group_slice_value = ValueCoderFuncs { size: size_group_slice_value, marshal: append_group_slice_value, unmarshal: consume_group_slice_value, is_init: is_init_message_slice_value, merge: merge_message_list_value }

function make_group_slice_field_coder(fd: protoreflect::FieldDescriptor, ft: reflect::Type) -> PointerCoderFuncs {
    let num = fd.number()
    {
        let mi = get_message_info(ft)
        if mi != nil {
            let mutable funcs = PointerCoderFuncs { size: size_group_slice_info, marshal: append_group_slice_info, unmarshal: consume_group_slice_info, merge: merge_message_slice }
            if needs_init_check(mi.desc) {
                funcs.is_init = is_init_message_slice_info
            }
            return funcs
        }
    }
    return PointerCoderFuncs { size: function(p: Pointer_1, f: &CoderFieldInfo, opts: MarshalOptions) -> integer {
        return size_group_slice(p, ft, f.tagsize, opts)
    }, marshal: function(b: [byte], p_1: Pointer_1, f_1: &CoderFieldInfo, opts_1: MarshalOptions) -> ([byte], Error) {
        return append_group_slice(b, p_1, f_1.wiretag, ft, opts_1)
    }, unmarshal: function(b_1: [byte], p_2: Pointer_1, wtyp: protowire::Type, f_2: &CoderFieldInfo, opts_2: UnmarshalOptions) -> (UnmarshalOutput, Error) {
        return consume_group_slice(b_1, p_2, num, wtyp, ft, opts_2)
    }, is_init: function(p_3: Pointer_1, f_3: &CoderFieldInfo) -> Error {
        return is_init_message_slice(p_3, ft)
    }, merge: merge_message_slice }
}

function size_group_slice(p: Pointer_1, message_type: reflect::Type, tagsize: integer, opts: MarshalOptions) -> integer {
    let mopts = opts.options()
    let s = p.pointer_slice()
    let mutable n = 0
    for v in s {
        let m = as_message(v.as_value_of(message_type.elem()))
        n += (2 * tagsize) + mopts.size(m)
    }
    return n
}

function append_group_slice(mutable b: [byte], p: Pointer_1, wiretag: uint64, message_type: reflect::Type, opts: MarshalOptions) -> ([byte], Error) {
    let s = p.pointer_slice()
    let mutable err: Error = nil
    for v in s {
        let m = as_message(v.as_value_of(message_type.elem()))
        b = protowire::append_varint(b, wiretag)
        (b, err) = opts.options().marshal_append(b, m)
        if err != nil {
            return (b, err)
        }
        b = protowire::append_varint(b, wiretag + 1)
    }
    return (b, nil)
}

function consume_group_slice(mutable b: [byte], p: Pointer_1, num: protowire::Number, wtyp: protowire::Type, go_type: reflect::Type, opts: UnmarshalOptions) -> (UnmarshalOutput, Error) {
    let mutable out: UnmarshalOutput = UnmarshalOutput {}
    _ = out
    let mutable err: Error = nil
    _ = err
    if wtyp != protowire::START_GROUP_TYPE {
        return (out, err_unknown)
    }
    let (_tmp, n) = protowire::consume_group(num, b)
    b = _tmp
    if n < 0 {
        return (out, err_decode)
    }
    let mp = reflect::new(go_type.elem())
    let (o, _tmp_1) = opts.options().unmarshal_state(protoiface::UnmarshalInput { buf: b, message: as_message(mp).proto_reflect() })
    err = _tmp_1
    if err != nil {
        return (out, err)
    }
    p.append_pointer_slice(pointer_of_value(mp))
    out.n = n
    out.initialized = (o.flags & protoiface::UNMARSHAL_INITIALIZED) != 0
    return (out, nil)
}

function size_group_slice_info(p: Pointer_1, f: &CoderFieldInfo, opts: MarshalOptions) -> integer {
    let s = p.pointer_slice()
    let mutable n = 0
    for v in s {
        n += (2 * f.tagsize) + f.mi.size_pointer(v, opts)
    }
    return n
}

function append_group_slice_info(mutable b: [byte], p: Pointer_1, f: &CoderFieldInfo, opts: MarshalOptions) -> ([byte], Error) {
    let s = p.pointer_slice()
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

function consume_group_slice_info(b: [byte], p: Pointer_1, wtyp: protowire::Type, f: &CoderFieldInfo, opts: UnmarshalOptions) -> (UnmarshalOutput, Error) {
    if wtyp != protowire::START_GROUP_TYPE {
        return (UnmarshalOutput {}, err_unknown)
    }
    let m = reflect::new(f.mi.go_reflect_type.elem()).interface()
    let mp = pointer_of_iface(m)
    let (out, err) = f.mi.unmarshal_pointer(b, mp, f.num, opts)
    if err != nil {
        return (out, err)
    }
    p.append_pointer_slice(mp)
    return (out, nil)
}

function as_message(v: reflect::Value) -> protoreflect::ProtoMessage {
    {
        let (m, ok) = try_as<protoreflect::ProtoMessage>(v.interface())
        if ok {
            return m
        }
    }
    return legacy_wrap_message(v).interface()
}
