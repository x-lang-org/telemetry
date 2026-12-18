// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module impl

import fmt
import math
import math.bits
import reflect
import unicode.utf8
import "google.golang.org/protobuf/encoding/protowire"
import "google.golang.org/protobuf/internal/encoding/messageset"
import "google.golang.org/protobuf/internal/flags"
import "google.golang.org/protobuf/internal/genid"
import "google.golang.org/protobuf/internal/strs"
import "google.golang.org/protobuf/reflect/protoreflect"
import "google.golang.org/protobuf/reflect/protoregistry"
import "google.golang.org/protobuf/runtime/protoiface"

// ValidationStatus is the result of validating the wire-format encoding of a message.
export type ValidationStatus = integer

// ValidationUnknown indicates that unmarshaling the message might succeed or fail.
// The validator was unable to render a judgement.
//
// The only causes of this status are an aberrant message type appearing somewhere
// in the message or a failure in the extension resolver.
export const VALIDATION_UNKNOWN: ValidationStatus = 0 + 1
// ValidationInvalid indicates that unmarshaling the message will fail.
export const VALIDATION_INVALID: ValidationStatus = 1 + 1
// ValidationValid indicates that unmarshaling the message will succeed.
export const VALIDATION_VALID: ValidationStatus = 2 + 1
// ValidationWrongWireType indicates that a validated field does not have
// the expected wire type.
export const VALIDATION_WRONG_WIRE_TYPE: ValidationStatus = 3 + 1

export function (v: ValidationStatus).string() -> string {
    when v is {
        VALIDATION_UNKNOWN => {
            return "ValidationUnknown"
        }
        VALIDATION_INVALID => {
            return "ValidationInvalid"
        }
        VALIDATION_VALID => {
            return "ValidationValid"
        }
        _ => {
            return fmt::sprintf("ValidationStatus(%d)", (v as integer))
        }
    }
}

// Validate determines whether the contents of the buffer are a valid wire encoding
// of the message type.
//
// This function is exposed for testing.
export function validate(mt: protoreflect::MessageType, mutable in: protoiface::UnmarshalInput) -> (protoiface::UnmarshalOutput, ValidationStatus) {
    let mutable out: protoiface::UnmarshalOutput = protoiface::UnmarshalOutput {}
    _ = out
    let (mi, ok) = try_as<&MessageInfo>(mt)
    if not ok {
        return (out, VALIDATION_UNKNOWN)
    }
    if in.resolver == nil {
        in.resolver = protoregistry::global_types
    }
    if in.depth == 0 {
        in.depth = protowire::DEFAULT_RECURSION_LIMIT
    }
    let (o, st) = mi.validate(in.buf, 0, UnmarshalOptions { flags: in.flags, resolver: in.resolver, depth: in.depth })
    if o.initialized {
        out.flags |= protoiface::UNMARSHAL_INITIALIZED
    }
    return (out, st)
}

struct ValidationInfo {
    mi: &MessageInfo,
    typ: ValidationType,
    key_type: ValidationType,
    val_type: ValidationType,
    required_bit: uint64,
}

type ValidationType = uint8

const VALIDATION_TYPE_OTHER: ValidationType = 0
const VALIDATION_TYPE_MESSAGE: ValidationType = 1
const VALIDATION_TYPE_GROUP: ValidationType = 2
const VALIDATION_TYPE_MAP: ValidationType = 3
const VALIDATION_TYPE_REPEATED_VARINT: ValidationType = 4
const VALIDATION_TYPE_REPEATED_FIXED32: ValidationType = 5
const VALIDATION_TYPE_REPEATED_FIXED64: ValidationType = 6
const VALIDATION_TYPE_VARINT: ValidationType = 7
const VALIDATION_TYPE_FIXED32: ValidationType = 8
const VALIDATION_TYPE_FIXED64: ValidationType = 9
const VALIDATION_TYPE_BYTES: ValidationType = 10
const VALIDATION_TYPE_UTF8_STRING: ValidationType = 11
const VALIDATION_TYPE_MESSAGE_SET_ITEM: ValidationType = 12

function new_field_validation_info(mutable mi: &MessageInfo, si: StructInfo, fd: protoreflect::FieldDescriptor, ft: reflect::Type) -> ValidationInfo {
    let mutable vi: ValidationInfo = ValidationInfo {}
    when {
        ((fd.containing_oneof() != nil) and not fd.containing_oneof().is_synthetic()) => {
            when fd.kind() is {
                protoreflect::MESSAGE_KIND => {
                    vi.typ = VALIDATION_TYPE_MESSAGE
                    {
                        let (ot, ok) = si.oneof_wrappers_by_number[fd.number()]
                        if ok {
                            vi.mi = get_message_info(ot.field(0).type)
                        }
                    }
                }
                protoreflect::GROUP_KIND => {
                    vi.typ = VALIDATION_TYPE_GROUP
                    {
                        let (ot_1, ok_1) = si.oneof_wrappers_by_number[fd.number()]
                        if ok_1 {
                            vi.mi = get_message_info(ot_1.field(0).type)
                        }
                    }
                }
                protoreflect::STRING_KIND => {
                    if strs::enforce_utf8(fd) {
                        vi.typ = VALIDATION_TYPE_UTF8_STRING
                    }
                }
            }
        }
        _ => {
            vi = new_validation_info(fd, ft)
        }
    }
    if fd.cardinality() == protoreflect::REQUIRED {
        if mi.num_required_fields < math::MAX_UINT8 {
            mi.num_required_fields += 1
            vi.required_bit = 1 << (mi.num_required_fields - 1)
        }
    }
    return vi
}

function new_validation_info(fd: protoreflect::FieldDescriptor, mutable ft: reflect::Type) -> ValidationInfo {
    let mutable vi: ValidationInfo = ValidationInfo {}
    when {
        fd.is_list() => {
            when fd.kind() is {
                protoreflect::MESSAGE_KIND => {
                    vi.typ = VALIDATION_TYPE_MESSAGE
                    if ft.kind() == reflect::PTR {
                        ft = ft.elem()
                    }
                    if ft.kind() == reflect::SLICE {
                        vi.mi = get_message_info(ft.elem())
                    }
                }
                protoreflect::GROUP_KIND => {
                    vi.typ = VALIDATION_TYPE_GROUP
                    if ft.kind() == reflect::PTR {
                        ft = ft.elem()
                    }
                    if ft.kind() == reflect::SLICE {
                        vi.mi = get_message_info(ft.elem())
                    }
                }
                protoreflect::STRING_KIND => {
                    vi.typ = VALIDATION_TYPE_BYTES
                    if strs::enforce_utf8(fd) {
                        vi.typ = VALIDATION_TYPE_UTF8_STRING
                    }
                }
                _ => {
                    when wire_types[fd.kind()] is {
                        protowire::VARINT_TYPE => {
                            vi.typ = VALIDATION_TYPE_REPEATED_VARINT
                        }
                        protowire::FIXED32_TYPE => {
                            vi.typ = VALIDATION_TYPE_REPEATED_FIXED32
                        }
                        protowire::FIXED64_TYPE => {
                            vi.typ = VALIDATION_TYPE_REPEATED_FIXED64
                        }
                    }
                }
            }
        }
        fd.is_map() => {
            vi.typ = VALIDATION_TYPE_MAP
            when fd.map_key().kind() is {
                protoreflect::STRING_KIND => {
                    if strs::enforce_utf8(fd) {
                        vi.key_type = VALIDATION_TYPE_UTF8_STRING
                    }
                }
            }
            when fd.map_value().kind() is {
                protoreflect::MESSAGE_KIND => {
                    vi.val_type = VALIDATION_TYPE_MESSAGE
                    if ft.kind() == reflect::MAP {
                        vi.mi = get_message_info(ft.elem())
                    }
                }
                protoreflect::STRING_KIND => {
                    if strs::enforce_utf8(fd) {
                        vi.val_type = VALIDATION_TYPE_UTF8_STRING
                    }
                }
            }
        }
        _ => {
            when fd.kind() is {
                protoreflect::MESSAGE_KIND => {
                    vi.typ = VALIDATION_TYPE_MESSAGE
                    vi.mi = get_message_info(ft)
                }
                protoreflect::GROUP_KIND => {
                    vi.typ = VALIDATION_TYPE_GROUP
                    vi.mi = get_message_info(ft)
                }
                protoreflect::STRING_KIND => {
                    vi.typ = VALIDATION_TYPE_BYTES
                    if strs::enforce_utf8(fd) {
                        vi.typ = VALIDATION_TYPE_UTF8_STRING
                    }
                }
                _ => {
                    when wire_types[fd.kind()] is {
                        protowire::VARINT_TYPE => {
                            vi.typ = VALIDATION_TYPE_VARINT
                        }
                        protowire::FIXED32_TYPE => {
                            vi.typ = VALIDATION_TYPE_FIXED32
                        }
                        protowire::FIXED64_TYPE => {
                            vi.typ = VALIDATION_TYPE_FIXED64
                        }
                        protowire::BYTES_TYPE => {
                            vi.typ = VALIDATION_TYPE_BYTES
                        }
                    }
                }
            }
        }
    }
    return vi
}

function (mi: &MessageInfo).validate(mutable b: [byte], group_tag: protowire::Number, mutable opts: UnmarshalOptions) -> (UnmarshalOutput, ValidationStatus) {
    let mutable out: UnmarshalOutput = UnmarshalOutput {}
    _ = out
    mi.init_1()
    struct ValidationState {
        typ: ValidationType,
        key_type: ValidationType,
        val_type: ValidationType,
        end_group: protowire::Number,
        mi: &MessageInfo,
        tail: [byte],
        required_mask: uint64,
    }
    let mutable states = ([ValidationState])::with_capacity(16)
    states = states.appending(ValidationState { typ: VALIDATION_TYPE_MESSAGE, mi: mi })
    if group_tag > 0 {
        states[0].typ = VALIDATION_TYPE_GROUP
        states[0].end_group = group_tag
    }
    {
        opts.depth -= 1
        if opts.depth < 0 {
            return (out, VALIDATION_INVALID)
        }
    }
    let mutable initialized = true
    let start = b.length()
    label 'state:
    while states.length() > 0 {
        let mutable st = &states[states.length() - 1]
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
                    return (out, VALIDATION_INVALID)
                }
                b = b[n..]
            }
            let mutable num: protowire::Number = 0
            {
                let mutable n_1 = tag >> 3
                if (n_1 < (protowire::MIN_VALID_NUMBER as uint64)) or (n_1 > (protowire::MAX_VALID_NUMBER as uint64)) {
                    return (out, VALIDATION_INVALID)
                } else {
                    num = (n_1 as protowire::Number)
                }
            }
            let wtyp = ((tag & 7) as protowire::Type)
            if wtyp == protowire::END_GROUP_TYPE {
                if st.end_group == num {
                    jump 'pop_state
                }
                return (out, VALIDATION_INVALID)
            }
            let mutable vi: ValidationInfo = ValidationInfo {}
            when {
                (st.typ == VALIDATION_TYPE_MAP) => {
                    when num is {
                        genid::MAP_ENTRY_KEY_FIELD_NUMBER => {
                            vi.typ = st.key_type
                        }
                        genid::MAP_ENTRY_VALUE_FIELD_NUMBER => {
                            vi.typ = st.val_type
                            vi.mi = st.mi
                            vi.required_bit = 1
                        }
                    }
                }
                (flags::PROTO_LEGACY and st.mi.is_message_set) => {
                    when num is {
                        messageset::FIELD_ITEM => {
                            vi.typ = VALIDATION_TYPE_MESSAGE_SET_ITEM
                        }
                    }
                }
                _ => {
                    let mutable f: &CoderFieldInfo = nil
                    if (num as integer) < st.mi.dense_coder_fields.length() {
                        f = st.mi.dense_coder_fields[num]
                    } else {
                        f = st.mi.coder_fields[num]
                    }
                    if f != nil {
                        vi = f.validation
                        break
                    }
                    let (xt, mutable err) = opts.resolver.find_extension_by_number(st.mi.desc.full_name(), num)
                    if (err != nil) and (err != protoregistry::not_found) {
                        return (out, VALIDATION_UNKNOWN)
                    }
                    if err == nil {
                        vi = get_extension_field_info(xt).validation
                    }
                }
            }
            if vi.required_bit != 0 {
                let mutable ok = false
                when vi.typ is {
                    VALIDATION_TYPE_VARINT => {
                        ok = wtyp == protowire::VARINT_TYPE
                    }
                    VALIDATION_TYPE_FIXED32 => {
                        ok = wtyp == protowire::FIXED32_TYPE
                    }
                    VALIDATION_TYPE_FIXED64 => {
                        ok = wtyp == protowire::FIXED64_TYPE
                    }
                    VALIDATION_TYPE_BYTES | VALIDATION_TYPE_UTF8_STRING | VALIDATION_TYPE_MESSAGE => {
                        ok = wtyp == protowire::BYTES_TYPE
                    }
                    VALIDATION_TYPE_GROUP => {
                        ok = wtyp == protowire::START_GROUP_TYPE
                    }
                }
                if ok {
                    st.required_mask |= vi.required_bit
                }
            }
            when wtyp is {
                protowire::VARINT_TYPE => {
                    if b.length() >= 10 {
                        when {
                            (b[0] < 0x80) => {
                                b = b[1..]
                            }
                            (b[1] < 0x80) => {
                                b = b[2..]
                            }
                            (b[2] < 0x80) => {
                                b = b[3..]
                            }
                            (b[3] < 0x80) => {
                                b = b[4..]
                            }
                            (b[4] < 0x80) => {
                                b = b[5..]
                            }
                            (b[5] < 0x80) => {
                                b = b[6..]
                            }
                            (b[6] < 0x80) => {
                                b = b[7..]
                            }
                            (b[7] < 0x80) => {
                                b = b[8..]
                            }
                            (b[8] < 0x80) => {
                                b = b[9..]
                            }
                            ((b[9] < 0x80) and (b[9] < 2)) => {
                                b = b[10..]
                            }
                            _ => {
                                return (out, VALIDATION_INVALID)
                            }
                        }
                    } else {
                        when {
                            ((b.length() > 0) and (b[0] < 0x80)) => {
                                b = b[1..]
                            }
                            ((b.length() > 1) and (b[1] < 0x80)) => {
                                b = b[2..]
                            }
                            ((b.length() > 2) and (b[2] < 0x80)) => {
                                b = b[3..]
                            }
                            ((b.length() > 3) and (b[3] < 0x80)) => {
                                b = b[4..]
                            }
                            ((b.length() > 4) and (b[4] < 0x80)) => {
                                b = b[5..]
                            }
                            ((b.length() > 5) and (b[5] < 0x80)) => {
                                b = b[6..]
                            }
                            ((b.length() > 6) and (b[6] < 0x80)) => {
                                b = b[7..]
                            }
                            ((b.length() > 7) and (b[7] < 0x80)) => {
                                b = b[8..]
                            }
                            ((b.length() > 8) and (b[8] < 0x80)) => {
                                b = b[9..]
                            }
                            ((b.length() > 9) and (b[9] < 2)) => {
                                b = b[10..]
                            }
                            _ => {
                                return (out, VALIDATION_INVALID)
                            }
                        }
                    }
                    continue 'state
                }
                protowire::BYTES_TYPE => {
                    let mutable size: uint64 = 0
                    if (b.length() >= 1) and (b[0] < 0x80) {
                        size = (b[0] as uint64)
                        b = b[1..]
                    } else if (b.length() >= 2) and (b[1] < 128) {
                        size = ((b[0] & 0x7f) as uint64) + ((b[1] as uint64) << 7)
                        b = b[2..]
                    } else {
                        let mutable n_2: integer = 0
                        (size, n_2) = protowire::consume_varint(b)
                        if n_2 < 0 {
                            return (out, VALIDATION_INVALID)
                        }
                        b = b[n_2..]
                    }
                    if size > (b.length() as uint64) {
                        return (out, VALIDATION_INVALID)
                    }
                    let mutable v = b[..<size]
                    b = b[size..]
                    when vi.typ is {
                        VALIDATION_TYPE_MESSAGE => {
                            if vi.mi == nil {
                                return (out, VALIDATION_UNKNOWN)
                            }
                            vi.mi.init_1()
                            {
                                if vi.mi != nil {
                                    vi.mi.init_1()
                                }
                                states = states.appending(ValidationState { typ: vi.typ, key_type: vi.key_type, val_type: vi.val_type, mi: vi.mi, tail: b })
                                if (vi.typ == VALIDATION_TYPE_MESSAGE) or (vi.typ == VALIDATION_TYPE_GROUP) or (vi.typ == VALIDATION_TYPE_MAP) {
                                    {
                                        opts.depth -= 1
                                        if opts.depth < 0 {
                                            return (out, VALIDATION_INVALID)
                                        }
                                    }
                                }
                                b = v
                                continue 'state
                            }
                        }
                        VALIDATION_TYPE_MAP => {
                            if vi.mi != nil {
                                vi.mi.init_1()
                            }
                            states = states.appending(ValidationState { typ: vi.typ, key_type: vi.key_type, val_type: vi.val_type, mi: vi.mi, tail: b })
                            if (vi.typ == VALIDATION_TYPE_MESSAGE) or (vi.typ == VALIDATION_TYPE_GROUP) or (vi.typ == VALIDATION_TYPE_MAP) {
                                {
                                    opts.depth -= 1
                                    if opts.depth < 0 {
                                        return (out, VALIDATION_INVALID)
                                    }
                                }
                            }
                            b = v
                            continue 'state
                        }
                        VALIDATION_TYPE_REPEATED_VARINT => {
                            while v.length() > 0 {
                                let (_, mutable n_3) = protowire::consume_varint(v)
                                if n_3 < 0 {
                                    return (out, VALIDATION_INVALID)
                                }
                                v = v[n_3..]
                            }
                        }
                        VALIDATION_TYPE_REPEATED_FIXED32 => {
                            if (v.length() % 4) != 0 {
                                return (out, VALIDATION_INVALID)
                            }
                        }
                        VALIDATION_TYPE_REPEATED_FIXED64 => {
                            if (v.length() % 8) != 0 {
                                return (out, VALIDATION_INVALID)
                            }
                        }
                        VALIDATION_TYPE_UTF8_STRING => {
                            if not utf8::valid(v) {
                                return (out, VALIDATION_INVALID)
                            }
                        }
                    }
                }
                protowire::FIXED32_TYPE => {
                    if b.length() < 4 {
                        return (out, VALIDATION_INVALID)
                    }
                    b = b[4..]
                }
                protowire::FIXED64_TYPE => {
                    if b.length() < 8 {
                        return (out, VALIDATION_INVALID)
                    }
                    b = b[8..]
                }
                protowire::START_GROUP_TYPE => {
                    when {
                        (vi.typ == VALIDATION_TYPE_GROUP) => {
                            if vi.mi == nil {
                                return (out, VALIDATION_UNKNOWN)
                            }
                            vi.mi.init_1()
                            states = states.appending(ValidationState { typ: VALIDATION_TYPE_GROUP, mi: vi.mi, end_group: num })
                            {
                                opts.depth -= 1
                                if opts.depth < 0 {
                                    return (out, VALIDATION_INVALID)
                                }
                            }
                            continue 'state
                        }
                        (flags::PROTO_LEGACY and (vi.typ == VALIDATION_TYPE_MESSAGE_SET_ITEM)) => {
                            let (typeid, mutable v_1, mutable n_4, mutable err_1) = messageset::consume_field_value(b, false)
                            if err_1 != nil {
                                return (out, VALIDATION_INVALID)
                            }
                            let (xt_1, _tmp) = opts.resolver.find_extension_by_number(st.mi.desc.full_name(), typeid)
                            err_1 = _tmp
                            when {
                                (err_1 == protoregistry::not_found) => {
                                    b = b[n_4..]
                                }
                                (err_1 != nil) => {
                                    return (out, VALIDATION_UNKNOWN)
                                }
                                _ => {
                                    let xvi = get_extension_field_info(xt_1).validation
                                    if xvi.mi != nil {
                                        xvi.mi.init_1()
                                    }
                                    states = states.appending(ValidationState { typ: xvi.typ, mi: xvi.mi, tail: b[n_4..] })
                                    if (xvi.typ == VALIDATION_TYPE_MESSAGE) or (xvi.typ == VALIDATION_TYPE_GROUP) or (xvi.typ == VALIDATION_TYPE_MAP) {
                                        {
                                            opts.depth -= 1
                                            if opts.depth < 0 {
                                                return (out, VALIDATION_INVALID)
                                            }
                                        }
                                    }
                                    b = v_1
                                    continue 'state
                                }
                            }
                        }
                        _ => {
                            let mutable n_5 = protowire::consume_field_value(num, wtyp, b)
                            if n_5 < 0 {
                                return (out, VALIDATION_INVALID)
                            }
                            b = b[n_5..]
                        }
                    }
                }
                _ => {
                    return (out, VALIDATION_INVALID)
                }
            }
        }
        if st.end_group != 0 {
            return (out, VALIDATION_INVALID)
        }
        if b.length() != 0 {
            return (out, VALIDATION_INVALID)
        }
        b = st.tail
        label 'pop_state:
        let mutable num_required_fields = 0
        when st.typ is {
            VALIDATION_TYPE_MESSAGE | VALIDATION_TYPE_GROUP => {
                num_required_fields = (st.mi.num_required_fields as integer)
                opts.depth += 1
            }
            VALIDATION_TYPE_MAP => {
                if (st.mi != nil) and (st.mi.num_required_fields > 0) {
                    num_required_fields = 1
                }
                opts.depth += 1
            }
        }
        if (num_required_fields > 0) and (bits::ones_count64(st.required_mask) != num_required_fields) {
            initialized = false
        }
        states = states[..<states.length() - 1]
    }
    out.n = start - b.length()
    if initialized {
        out.initialized = true
    }
    return (out, VALIDATION_VALID)
}
