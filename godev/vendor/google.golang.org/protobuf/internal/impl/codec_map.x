// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module impl

import reflect
import sort
import "google.golang.org/protobuf/encoding/protowire"
import "google.golang.org/protobuf/internal/errors"
import "google.golang.org/protobuf/internal/genid"
import "google.golang.org/protobuf/reflect/protoreflect"

struct MapInfo {
    go_type: reflect::Type,
    key_wiretag: uint64,
    val_wiretag: uint64,
    key_funcs: ValueCoderFuncs,
    val_funcs: ValueCoderFuncs,
    key_zero: protoreflect::Value,
    key_kind: protoreflect::Kind,
    conv: &MapConverter,
}

function encoder_funcs_for_map(fd: protoreflect::FieldDescriptor, ft: reflect::Type) -> (&MessageInfo, PointerCoderFuncs) {
    let mutable value_message: &MessageInfo = nil
    _ = value_message
    let mutable funcs: PointerCoderFuncs = PointerCoderFuncs {}
    _ = funcs
    let key_field = fd.map_key()
    let val_field = fd.map_value()
    let key_wiretag = protowire::encode_tag(1, wire_types[key_field.kind()])
    let val_wiretag = protowire::encode_tag(2, wire_types[val_field.kind()])
    let key_funcs = encoder_funcs_for_value(key_field)
    let val_funcs = encoder_funcs_for_value(val_field)
    let conv = new_map_converter(ft, fd)
    let mapi = &MapInfo { go_type: ft, key_wiretag: key_wiretag, val_wiretag: val_wiretag, key_funcs: key_funcs, val_funcs: val_funcs, key_zero: key_field.default(), key_kind: key_field.kind(), conv: conv }
    if val_field.kind() == protoreflect::MESSAGE_KIND {
        value_message = get_message_info(ft.elem())
    }
    funcs = PointerCoderFuncs { size: function(p: Pointer_1, f: &CoderFieldInfo, opts: MarshalOptions) -> integer {
        return size_map(p.as_value_of(ft).elem(), mapi, f, opts)
    }, marshal: function(b: [byte], p_1: Pointer_1, f_1: &CoderFieldInfo, opts_1: MarshalOptions) -> ([byte], Error) {
        return append_map(b, p_1.as_value_of(ft).elem(), mapi, f_1, opts_1)
    }, unmarshal: function(b_1: [byte], p_2: Pointer_1, wtyp: protowire::Type, f_2: &CoderFieldInfo, opts_2: UnmarshalOptions) -> (UnmarshalOutput, Error) {
        let mp = p_2.as_value_of(ft)
        if mp.elem().is_nil() {
            mp.elem().set(reflect::make_map(mapi.go_type))
        }
        if f_2.mi == nil {
            return consume_map(b_1, mp.elem(), wtyp, mapi, f_2, opts_2)
        } else {
            return consume_map_of_message(b_1, mp.elem(), wtyp, mapi, f_2, opts_2)
        }
    } }
    when val_field.kind() is {
        protoreflect::MESSAGE_KIND => {
            funcs.merge = merge_map_of_message
        }
        protoreflect::BYTES_KIND => {
            funcs.merge = merge_map_of_bytes
        }
        _ => {
            funcs.merge = merge_map
        }
    }
    if val_funcs.is_init != nil {
        funcs.is_init = function(p_3: Pointer_1, f_3: &CoderFieldInfo) -> Error {
            return is_init_map(p_3.as_value_of(ft).elem(), mapi, f_3)
        }
    }
    return (value_message, funcs)
}

const MAP_KEY_TAG_SIZE = 1
const MAP_VAL_TAG_SIZE = 1

function size_map(mapv: reflect::Value, mapi: &MapInfo, f: &CoderFieldInfo, opts: MarshalOptions) -> integer {
    if mapv.len() == 0 {
        return 0
    }
    let mutable n = 0
    let iter = mapv.map_range()
    while iter.next() {
        let key = mapi.conv.key_conv.pb_value_of(iter.key()).map_key()
        let key_size = mapi.key_funcs.size(key.value(), MAP_KEY_TAG_SIZE, opts)
        let mutable val_size: integer = 0
        let value = mapi.conv.val_conv.pb_value_of(iter.value())
        if f.mi == nil {
            val_size = mapi.val_funcs.size(value, MAP_VAL_TAG_SIZE, opts)
        } else {
            let p = pointer_of_value(iter.value())
            val_size += MAP_VAL_TAG_SIZE
            val_size += protowire::size_bytes(f.mi.size_pointer(p, opts))
        }
        n += f.tagsize + protowire::size_bytes(key_size + val_size)
    }
    return n
}

function consume_map(mutable b: [byte], mapv: reflect::Value, wtyp: protowire::Type, mapi: &MapInfo, f: &CoderFieldInfo, mutable opts: UnmarshalOptions) -> (UnmarshalOutput, Error) {
    let mutable out: UnmarshalOutput = UnmarshalOutput {}
    _ = out
    {
        opts.depth -= 1
        if opts.depth < 0 {
            return (out, err_recursion_depth)
        }
    }
    if wtyp != protowire::BYTES_TYPE {
        return (out, err_unknown)
    }
    let (_tmp, mutable n) = protowire::consume_bytes(b)
    b = _tmp
    if n < 0 {
        return (out, err_decode)
    }
    let mutable key = mapi.key_zero
    let mutable val = mapi.conv.val_conv.new()
    while b.length() > 0 {
        let (num, wtyp_1, mutable n_1) = protowire::consume_tag(b)
        if n_1 < 0 {
            return (out, err_decode)
        }
        if num > protowire::MAX_VALID_NUMBER {
            return (out, err_decode)
        }
        b = b[n_1..]
        let mutable err_1 = err_unknown
        when num is {
            genid::MAP_ENTRY_KEY_FIELD_NUMBER => {
                let mutable v: protoreflect::Value = protoreflect::Value {}
                let mutable o: UnmarshalOutput = UnmarshalOutput {}
                (v, o, err_1) = mapi.key_funcs.unmarshal(b, key, num, wtyp_1, opts)
                if err_1 != nil {
                    break
                }
                key = v
                n_1 = o.n
            }
            genid::MAP_ENTRY_VALUE_FIELD_NUMBER => {
                let mutable v_1: protoreflect::Value = protoreflect::Value {}
                let mutable o_1: UnmarshalOutput = UnmarshalOutput {}
                (v_1, o_1, err_1) = mapi.val_funcs.unmarshal(b, val, num, wtyp_1, opts)
                if err_1 != nil {
                    break
                }
                val = v_1
                n_1 = o_1.n
            }
        }
        if err_1 == err_unknown {
            n_1 = protowire::consume_field_value(num, wtyp_1, b)
            if n_1 < 0 {
                return (out, err_decode)
            }
        } else if err_1 != nil {
            return (out, err_1)
        }
        b = b[n_1..]
    }
    mapv.set_map_index(mapi.conv.key_conv.go_value_of(key), mapi.conv.val_conv.go_value_of(val))
    out.n = n
    return (out, nil)
}

function consume_map_of_message(mutable b: [byte], mapv: reflect::Value, wtyp: protowire::Type, mapi: &MapInfo, f: &CoderFieldInfo, mutable opts: UnmarshalOptions) -> (UnmarshalOutput, Error) {
    let mutable out: UnmarshalOutput = UnmarshalOutput {}
    _ = out
    {
        opts.depth -= 1
        if opts.depth < 0 {
            return (out, err_recursion_depth)
        }
    }
    if wtyp != protowire::BYTES_TYPE {
        return (out, err_unknown)
    }
    let (_tmp, mutable n) = protowire::consume_bytes(b)
    b = _tmp
    if n < 0 {
        return (out, err_decode)
    }
    let mutable key = mapi.key_zero
    let val = reflect::new(f.mi.go_reflect_type.elem())
    while b.length() > 0 {
        let (num, wtyp_1, mutable n_1) = protowire::consume_tag(b)
        if n_1 < 0 {
            return (out, err_decode)
        }
        if num > protowire::MAX_VALID_NUMBER {
            return (out, err_decode)
        }
        b = b[n_1..]
        let mutable err_1 = err_unknown
        when num is {
            1 => {
                let mutable v: protoreflect::Value = protoreflect::Value {}
                let mutable o: UnmarshalOutput = UnmarshalOutput {}
                (v, o, err_1) = mapi.key_funcs.unmarshal(b, key, num, wtyp_1, opts)
                if err_1 != nil {
                    break
                }
                key = v
                n_1 = o.n
            }
            2 => {
                if wtyp_1 != protowire::BYTES_TYPE {
                    break
                }
                let mutable v_1: [byte] = nil
                (v_1, n_1) = protowire::consume_bytes(b)
                if n_1 < 0 {
                    return (out, err_decode)
                }
                let mutable o_1: UnmarshalOutput = UnmarshalOutput {}
                (o_1, err_1) = f.mi.unmarshal_pointer(v_1, pointer_of_value(val), 0, opts)
                if o_1.initialized {
                    out.initialized = true
                }
            }
        }
        if err_1 == err_unknown {
            n_1 = protowire::consume_field_value(num, wtyp_1, b)
            if n_1 < 0 {
                return (out, err_decode)
            }
        } else if err_1 != nil {
            return (out, err_1)
        }
        b = b[n_1..]
    }
    mapv.set_map_index(mapi.conv.key_conv.go_value_of(key), val)
    out.n = n
    return (out, nil)
}

function append_map_item(mutable b: [byte], keyrv: reflect::Value, valrv: reflect::Value, mapi: &MapInfo, f: &CoderFieldInfo, opts: MarshalOptions) -> ([byte], Error) {
    if f.mi == nil {
        let key = mapi.conv.key_conv.pb_value_of(keyrv).map_key()
        let val = mapi.conv.val_conv.pb_value_of(valrv)
        let mutable size = 0
        size += mapi.key_funcs.size(key.value(), MAP_KEY_TAG_SIZE, opts)
        size += mapi.val_funcs.size(val, MAP_VAL_TAG_SIZE, opts)
        b = protowire::append_varint(b, (size as uint64))
        let before = b.length()
        let (mutable b_1, mutable err) = mapi.key_funcs.marshal(b, key.value(), mapi.key_wiretag, opts)
        if err != nil {
            return (nil, err)
        }
        (b_1, err) = mapi.val_funcs.marshal(b_1, val, mapi.val_wiretag, opts)
        {
            let measured_size = b_1.length() - before
            if (size != measured_size) and (err == nil) {
                return (nil, errors::mismatched_size_calculation(size, measured_size))
            }
        }
        return (b_1, err)
    } else {
        let key_1 = mapi.conv.key_conv.pb_value_of(keyrv).map_key()
        let val_1 = pointer_of_value(valrv)
        let val_size = f.mi.size_pointer(val_1, opts)
        let mutable size_1 = 0
        size_1 += mapi.key_funcs.size(key_1.value(), MAP_KEY_TAG_SIZE, opts)
        size_1 += MAP_VAL_TAG_SIZE + protowire::size_bytes(val_size)
        b = protowire::append_varint(b, (size_1 as uint64))
        let (mutable b_2, mutable err_1) = mapi.key_funcs.marshal(b, key_1.value(), mapi.key_wiretag, opts)
        if err_1 != nil {
            return (nil, err_1)
        }
        b_2 = protowire::append_varint(b_2, mapi.val_wiretag)
        b_2 = protowire::append_varint(b_2, (val_size as uint64))
        let before_1 = b_2.length()
        (b_2, err_1) = f.mi.marshal_append_pointer(b_2, val_1, opts)
        {
            let measured_size_1 = b_2.length() - before_1
            if (val_size != measured_size_1) and (err_1 == nil) {
                return (nil, errors::mismatched_size_calculation(val_size, measured_size_1))
            }
        }
        return (b_2, err_1)
    }
}

function append_map(mutable b: [byte], mapv: reflect::Value, mapi: &MapInfo, f: &CoderFieldInfo, opts: MarshalOptions) -> ([byte], Error) {
    if mapv.len() == 0 {
        return (b, nil)
    }
    if opts.deterministic() {
        return append_map_deterministic(b, mapv, mapi, f, opts)
    }
    let iter = mapv.map_range()
    while iter.next() {
        let mutable err: Error = nil
        b = protowire::append_varint(b, f.wiretag)
        (b, err) = append_map_item(b, iter.key(), iter.value(), mapi, f, opts)
        if err != nil {
            return (b, err)
        }
    }
    return (b, nil)
}

function append_map_deterministic(mutable b: [byte], mapv: reflect::Value, mapi: &MapInfo, f: &CoderFieldInfo, opts: MarshalOptions) -> ([byte], Error) {
    let keys = mapv.map_keys()
    sort::slice(keys, function(i: integer, j: integer) -> boolean {
        when keys[i].kind() is {
            reflect::BOOL => {
                return not keys[i].bool() and keys[j].bool()
            }
            reflect::INT | reflect::INT8 | reflect::INT16 | reflect::INT32 | reflect::INT64 => {
                return keys[i].int() < keys[j].int()
            }
            reflect::UINT | reflect::UINT8 | reflect::UINT16 | reflect::UINT32 | reflect::UINT64 | reflect::UINTPTR => {
                return keys[i].uint() < keys[j].uint()
            }
            reflect::FLOAT32 | reflect::FLOAT64 => {
                return keys[i].float() < keys[j].float()
            }
            reflect::STRING => {
                return keys[i].string() < keys[j].string()
            }
            _ => {
                panic("invalid kind: " + keys[i].kind().string())
            }
        }
    })
    for key in keys {
        let mutable err: Error = nil
        b = protowire::append_varint(b, f.wiretag)
        (b, err) = append_map_item(b, key, mapv.map_index(key), mapi, f, opts)
        if err != nil {
            return (b, err)
        }
    }
    return (b, nil)
}

function is_init_map(mapv: reflect::Value, mapi: &MapInfo, f: &CoderFieldInfo) -> Error {
    {
        let mi = f.mi
        if mi != nil {
            mi.init_1()
            if not mi.needs_init_check {
                return nil
            }
            let iter = mapv.map_range()
            while iter.next() {
                let val = pointer_of_value(iter.value())
                {
                    let err = mi.check_initialized_pointer(val)
                    if err != nil {
                        return err
                    }
                }
            }
        } else {
            let iter_1 = mapv.map_range()
            while iter_1.next() {
                let val_1 = mapi.conv.val_conv.pb_value_of(iter_1.value())
                {
                    let err_1 = mapi.val_funcs.is_init(val_1)
                    if err_1 != nil {
                        return err_1
                    }
                }
            }
        }
    }
    return nil
}

function merge_map(dst: Pointer_1, src: Pointer_1, f: &CoderFieldInfo, opts: MergeOptions) {
    let dstm = dst.as_value_of(f.ft).elem()
    let srcm = src.as_value_of(f.ft).elem()
    if srcm.len() == 0 {
        return
    }
    if dstm.is_nil() {
        dstm.set(reflect::make_map(f.ft))
    }
    let iter = srcm.map_range()
    while iter.next() {
        dstm.set_map_index(iter.key(), iter.value())
    }
}

function merge_map_of_bytes(dst: Pointer_1, src: Pointer_1, f: &CoderFieldInfo, opts: MergeOptions) {
    let dstm = dst.as_value_of(f.ft).elem()
    let srcm = src.as_value_of(f.ft).elem()
    if srcm.len() == 0 {
        return
    }
    if dstm.is_nil() {
        dstm.set(reflect::make_map(f.ft))
    }
    let iter = srcm.map_range()
    while iter.next() {
        dstm.set_map_index(iter.key(), reflect::value_of(empty_buf[..].extend(iter.value().bytes())))
    }
}

function merge_map_of_message(dst: Pointer_1, src: Pointer_1, f: &CoderFieldInfo, opts: MergeOptions) {
    let dstm = dst.as_value_of(f.ft).elem()
    let srcm = src.as_value_of(f.ft).elem()
    if srcm.len() == 0 {
        return
    }
    if dstm.is_nil() {
        dstm.set(reflect::make_map(f.ft))
    }
    let iter = srcm.map_range()
    while iter.next() {
        let val = reflect::new(f.ft.elem().elem())
        if f.mi != nil {
            f.mi.merge_pointer(pointer_of_value(val), pointer_of_value(iter.value()), opts)
        } else {
            opts.merge(as_message(val), as_message(iter.value()))
        }
        dstm.set_map_index(iter.key(), val)
    }
}
