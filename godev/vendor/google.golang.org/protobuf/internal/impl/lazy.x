// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module impl

import fmt
import math.bits
import os
import reflect
import sort
import sync.atomic
import "google.golang.org/protobuf/encoding/protowire"
import "google.golang.org/protobuf/internal/errors"
import "google.golang.org/protobuf/internal/protolazy"
import "google.golang.org/protobuf/reflect/protoreflect"
import "google.golang.org/protobuf/reflect/protoregistry" as preg
import "google.golang.org/protobuf/runtime/protoiface" as piface

let mutable enable_lazy: int32 = function() -> int32 {
    if os::getenv("GOPROTODEBUG") == "nolazy" {
        return 0
    }
    return 1
}()

// EnableLazyUnmarshal enables lazy unmarshaling.
export function enable_lazy_unmarshal(enable: boolean) {
    if enable {
        atomic::store_int32(&enable_lazy, 1)
        return
    }
    atomic::store_int32(&enable_lazy, 0)
}

// LazyEnabled reports whether lazy unmarshalling is currently enabled.
export function lazy_enabled() -> boolean {
    return atomic::load_int32(&enable_lazy) != 0
}

// UnmarshalField unmarshals a field in a message.
export function unmarshal_field(m: any, num: protowire::Number) {
    when m is {
        &MessageState_1 as m_1 => {
            m_1.message_info().lazy_unmarshal(m_1.pointer(), num)
        }
        &MessageReflectWrapper as m_1 => {
            m_1.message_info().lazy_unmarshal(m_1.pointer(), num)
        }
        _ => {
            let m_1 = m
            panic(fmt::sprintf("unsupported wrapper type %T", m_1))
        }
    }
}

function (mi: &MessageInfo).lazy_unmarshal(p: Pointer_1, num: protoreflect::FieldNumber) {
    let mutable f: &CoderFieldInfo = nil
    if (num as integer) < mi.dense_coder_fields.length() {
        f = mi.dense_coder_fields[num]
    } else {
        f = mi.coder_fields[num]
    }
    if f == nil {
        panic(fmt::sprintf("lazyUnmarshal: field info for %v.%v", mi.desc.full_name(), num))
    }
    let lazy = *p.apply(mi.lazy_offset).lazy_info_ptr()
    let (start, end, found, _, multiple_entries) = lazy.find_field_in_proto((num as uint32))
    if not found and (multiple_entries == nil) {
        panic(fmt::sprintf("lazyUnmarshal: can't find field data for %v.%v", mi.desc.full_name(), num))
    }
    let fp = pointer_of_value(reflect::new(f.ft))
    if multiple_entries != nil {
        for entry in multiple_entries {
            mi.unmarshal_field_1(lazy.buffer()[entry.start..<entry.end], fp, f, lazy, lazy.unmarshal_flags())
        }
    } else {
        mi.unmarshal_field_1(lazy.buffer()[start..<end], fp, f, lazy, lazy.unmarshal_flags())
    }
    p.apply(f.offset).atomic_set_pointer_if_nil(fp.elem())
}

function (mi: &MessageInfo).unmarshal_field_1(mutable b: [byte], p: Pointer_1, f: &CoderFieldInfo, lazy_info: &protolazy::XXX_lazyUnmarshalInfo, flags: piface::UnmarshalInputFlags) -> Error {
    let mutable opts = lazy_unmarshal_options
    opts.flags |= flags
    while b.length() > 0 {
        let mutable tag: uint64 = 0
        if b[0] < 0x80 {
            tag = (b[0] as uint64)
            b = b[1..]
        } else if (b.length() >= 2) and (b[1] < 128) {
            tag = ((b[0] & 0x7f) as uint64) + ((b[1] as uint64) << 7)
            b = b[2..]
        } else {
            let mutable n: integer = 0
            (tag, n) = protowire::consume_varint(b)
            if n < 0 {
                return errors::new("invalid wire data")
            }
            b = b[n..]
        }
        let mutable num: protowire::Number = 0
        {
            let mutable n_1 = tag >> 3
            if (n_1 < (protowire::MIN_VALID_NUMBER as uint64)) or (n_1 > (protowire::MAX_VALID_NUMBER as uint64)) {
                return errors::new("invalid wire data")
            } else {
                num = (n_1 as protowire::Number)
            }
        }
        let wtyp = ((tag & 7) as protowire::Type)
        if num == f.num {
            let (o, err) = f.funcs.unmarshal(b, p, wtyp, f, opts)
            if err == nil {
                b = b[o.n..]
                continue
            }
            if err != err_unknown {
                return err
            }
        }
        let mutable n_2 = protowire::consume_field_value(num, wtyp, b)
        if n_2 < 0 {
            return errors::new("invalid wire data")
        }
        b = b[n_2..]
    }
    return nil
}

function (mi: &MessageInfo).skip_field(b: [byte], f: &CoderFieldInfo, wtyp: protowire::Type, opts: UnmarshalOptions) -> (UnmarshalOutput, ValidationStatus) {
    let mutable out: UnmarshalOutput = UnmarshalOutput {}
    _ = out
    let mutable fmi = f.validation.mi
    if fmi == nil {
        let fd = mi.desc.fields().by_number(f.num)
        if fd == nil {
            return (out, VALIDATION_UNKNOWN)
        }
        let message_name = fd.message().full_name()
        let (message_type, err) = preg::global_types.find_message_by_name(message_name)
        if err != nil {
            return (out, VALIDATION_UNKNOWN)
        }
        let mutable ok: boolean = false
        (fmi, ok) = assert_as<&MessageInfo>(message_type)
        if not ok {
            return (out, VALIDATION_UNKNOWN)
        }
    }
    fmi.init_1()
    when f.validation.typ is {
        VALIDATION_TYPE_MESSAGE => {
            if wtyp != protowire::BYTES_TYPE {
                return (out, VALIDATION_WRONG_WIRE_TYPE)
            }
            let (v, n) = protowire::consume_bytes(b)
            if n < 0 {
                return (out, VALIDATION_INVALID)
            }
            let (mutable out_1, st) = fmi.validate(v, 0, opts)
            out_1.n = n
            return (out_1, st)
        }
        VALIDATION_TYPE_GROUP => {
            if wtyp != protowire::START_GROUP_TYPE {
                return (out, VALIDATION_WRONG_WIRE_TYPE)
            }
            let (mutable out_2, st_1) = fmi.validate(b, f.num, opts)
            return (out_2, st_1)
        }
        _ => {
            return (out, VALIDATION_UNKNOWN)
        }
    }
}

// unmarshalPointerLazy is similar to unmarshalPointerEager, but it
// specifically handles lazy unmarshalling.  it expects lazyOffset and
// presenceOffset to both be valid.
function (mi: &MessageInfo).unmarshal_pointer_lazy(mutable b: [byte], p: Pointer_1, mutable group_tag: protowire::Number, mutable opts: UnmarshalOptions) -> (UnmarshalOutput, Error) {
    let mutable out: UnmarshalOutput = UnmarshalOutput {}
    _ = out
    let mutable initialized = true
    let mutable required_mask: uint64 = 0
    let mutable lazy: &&protolazy::XXX_lazyUnmarshalInfo = nil
    let mutable presence: Presence = Presence {}
    let mutable lazy_index: [protolazy::IndexEntry] = nil
    let mutable last_num: protowire::Number = 0
    let mutable out_of_order = false
    let mutable lazy_decode = false
    presence = p.apply(mi.presence_offset).presence_info()
    lazy = p.apply(mi.lazy_offset).lazy_info_ptr()
    if not presence.any_present(mi.presence_size) {
        if opts.can_be_lazy() {
            lazy_decode = true
            if *lazy == nil {
                *lazy = &protolazy::XXX_lazyUnmarshalInfo {}
            }
            (*lazy).set_unmarshal_flags(opts.flags)
            if not opts.alias_buffer() {
                b = ([byte])::with_length(0).extend(b)
                opts.flags |= piface::UNMARSHAL_ALIAS_BUFFER
            }
            (*lazy).set_buffer(b)
        }
    }
    type LazyAction = uint8
    const LAZY_VALIDATE_ONLY: LazyAction = 0
    const LAZY_UNMARSHAL_NOW: LazyAction = 1
    const LAZY_UNMARSHAL_LATER: LazyAction = 2
    let mutable lazy_fields_1: {&CoderFieldInfo: LazyAction} = nil
    let mutable exts: &{int32: ExtensionField} = nil
    let start = b.length()
    let mutable pos = 0
    while b.length() > 0 {
        let mutable tag: uint64 = 0
        if b[0] < 0x80 {
            tag = (b[0] as uint64)
            b = b[1..]
        } else if (b.length() >= 2) and (b[1] < 128) {
            tag = ((b[0] & 0x7f) as uint64) + ((b[1] as uint64) << 7)
            b = b[2..]
        } else {
            let mutable n: integer = 0
            (tag, n) = protowire::consume_varint(b)
            if n < 0 {
                return (out, err_decode)
            }
            b = b[n..]
        }
        let mutable num: protowire::Number = 0
        {
            let mutable n_1 = tag >> 3
            if (n_1 < (protowire::MIN_VALID_NUMBER as uint64)) or (n_1 > (protowire::MAX_VALID_NUMBER as uint64)) {
                return (out, errors::new("invalid field number"))
            } else {
                num = (n_1 as protowire::Number)
            }
        }
        let wtyp = ((tag & 7) as protowire::Type)
        if wtyp == protowire::END_GROUP_TYPE {
            if num != group_tag {
                return (out, errors::new("mismatching end group marker"))
            }
            group_tag = 0
            break
        }
        let mutable f: &CoderFieldInfo = nil
        if (num as integer) < mi.dense_coder_fields.length() {
            f = mi.dense_coder_fields[num]
        } else {
            f = mi.coder_fields[num]
        }
        let mutable n_2: integer = 0
        let mutable err_1 = err_unknown
        let mutable discard_unknown = false
        label 'field:
        when {
            (f != nil) => {
                if f.funcs.unmarshal == nil {
                    break
                }
                if f.is_lazy and lazy_decode {
                    when {
                        ((lazy_fields_1 == nil) or (lazy_fields_1[f] == LAZY_VALIDATE_ONLY)) => {
                            let (mutable o, valid) = mi.skip_field(b, f, wtyp, opts)
                            when valid is {
                                VALIDATION_VALID => {
                                    err_1 = nil
                                    presence.set_present_unatomic(f.presence_index, mi.presence_size)
                                    required_mask |= f.validation.required_bit
                                    if not o.initialized {
                                        initialized = false
                                    }
                                    n_2 = o.n
                                    break 'field
                                }
                                VALIDATION_INVALID => {
                                    return (out, errors::new("invalid proto wire format"))
                                }
                                VALIDATION_WRONG_WIRE_TYPE => {
                                    break 'field
                                }
                                VALIDATION_UNKNOWN => {
                                    if lazy_fields_1 == nil {
                                        lazy_fields_1 = ({&CoderFieldInfo: LazyAction})::new()
                                    }
                                    if presence.present(f.presence_index) {
                                        presence.clear_present(f.presence_index)
                                        lazy_fields_1[f] = LAZY_UNMARSHAL_LATER
                                        discard_unknown = true
                                        break 'field
                                    } else {
                                        lazy_fields_1[f] = LAZY_UNMARSHAL_NOW
                                    }
                                }
                            }
                        }
                        (lazy_fields_1[f] == LAZY_UNMARSHAL_LATER) => {
                            discard_unknown = true
                            break 'field
                        }
                        _ => {
                        }
                    }
                }
                if f.is_lazy and not lazy_decode and presence.present(f.presence_index) {
                    if p.apply(f.offset).atomic_get_pointer().is_nil() {
                        mi.lazy_unmarshal(p, f.num)
                    }
                }
                let mutable o_1: UnmarshalOutput = UnmarshalOutput {}
                (o_1, err_1) = f.funcs.unmarshal(b, p.apply(f.offset), wtyp, f, opts)
                n_2 = o_1.n
                if err_1 != nil {
                    break
                }
                required_mask |= f.validation.required_bit
                if (f.funcs.is_init != nil) and not o_1.initialized {
                    initialized = false
                }
                if f.presence_index != NO_PRESENCE {
                    presence.set_present_unatomic(f.presence_index, mi.presence_size)
                }
            }
            _ => {
                if (exts == nil) and mi.extension_offset.is_valid() {
                    exts = p.apply(mi.extension_offset).extensions()
                    if *exts == nil {
                        *exts = ({int32: ExtensionField})::new()
                    }
                }
                if exts == nil {
                    break
                }
                let mutable o_2: UnmarshalOutput = UnmarshalOutput {}
                (o_2, err_1) = mi.unmarshal_extension(b, num, wtyp, *exts, opts)
                if err_1 != nil {
                    break
                }
                n_2 = o_2.n
                if not o_2.initialized {
                    initialized = false
                }
            }
        }
        if err_1 != nil {
            if err_1 != err_unknown {
                return (out, err_1)
            }
            n_2 = protowire::consume_field_value(num, wtyp, b)
            if n_2 < 0 {
                return (out, err_decode)
            }
            if not discard_unknown and not opts.discard_unknown() and mi.unknown_offset.is_valid() {
                let u = mi.mutable_unknown_bytes(p)
                *u = protowire::append_tag(*u, num, wtyp)
                *u = (*u).extend(b[..<n_2])
            }
        }
        b = b[n_2..]
        let end = start - b.length()
        if lazy_decode and (f != nil) and f.is_lazy {
            if num != last_num {
                lazy_index = lazy_index.appending(protolazy::IndexEntry { field_num: (num as uint32), start: (pos as uint32), end: (end as uint32) })
            } else {
                let i = lazy_index.length() - 1
                lazy_index[i].end = (end as uint32)
                lazy_index[i].multiple_contiguous = true
            }
        }
        if num < last_num {
            out_of_order = true
        }
        pos = end
        last_num = num
    }
    if group_tag != 0 {
        return (out, errors::new("missing end group marker"))
    }
    if lazy_fields_1 != nil {
        for (f_1, action) in lazy_fields_1 {
            if action != LAZY_UNMARSHAL_LATER {
                continue
            }
            initialized = false
            if *lazy == nil {
                *lazy = &protolazy::XXX_lazyUnmarshalInfo {}
            }
            {
                let mutable err_2 = mi.unmarshal_field_1((*lazy).buffer(), p.apply(f_1.offset), f_1, *lazy, opts.flags)
                if err_2 != nil {
                    return (out, err_2)
                }
            }
            presence.set_present_unatomic(f_1.presence_index, mi.presence_size)
        }
    }
    if lazy_decode {
        if out_of_order {
            sort::slice(lazy_index, function(i_1: integer, j: integer) -> boolean {
                return (lazy_index[i_1].field_num < lazy_index[j].field_num) or ((lazy_index[i_1].field_num == lazy_index[j].field_num) and (lazy_index[i_1].start < lazy_index[j].start))
            })
        }
        if *lazy == nil {
            *lazy = &protolazy::XXX_lazyUnmarshalInfo {}
        }
        (*lazy).set_index(lazy_index)
    }
    if (mi.num_required_fields > 0) and (bits::ones_count64(required_mask) != (mi.num_required_fields as integer)) {
        initialized = false
    }
    if initialized {
        out.initialized = true
    }
    out.n = start - b.length()
    return (out, nil)
}
