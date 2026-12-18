// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module impl

import math.bits
import "google.golang.org/protobuf/encoding/protowire"
import "google.golang.org/protobuf/internal/errors"
import "google.golang.org/protobuf/internal/flags"
import "google.golang.org/protobuf/proto"
import "google.golang.org/protobuf/reflect/protoreflect"
import "google.golang.org/protobuf/reflect/protoregistry"
import "google.golang.org/protobuf/runtime/protoiface"

let err_decode = errors::new("cannot parse invalid wire-format data")

let err_recursion_depth = errors::new("exceeded maximum recursion depth")

struct UnmarshalOptions {
    flags: protoiface::UnmarshalInputFlags,
    resolver: interface { function find_extension_by_name(field: protoreflect::FullName) -> (protoreflect::ExtensionType, Error); function find_extension_by_number(message: protoreflect::FullName, field: protoreflect::FieldNumber) -> (protoreflect::ExtensionType, Error) },
    depth: integer,
}

export function (o: UnmarshalOptions).options() -> proto::UnmarshalOptions {
    return proto::UnmarshalOptions { merge: true, allow_partial: true, discard_unknown: o.discard_unknown(), resolver: o.resolver, no_lazy_decoding: o.no_lazy_decoding() }
}

export function (o: UnmarshalOptions).discard_unknown() -> boolean {
    return (o.flags & protoiface::UNMARSHAL_DISCARD_UNKNOWN) != 0
}

export function (o: UnmarshalOptions).alias_buffer() -> boolean {
    return (o.flags & protoiface::UNMARSHAL_ALIAS_BUFFER) != 0
}

export function (o: UnmarshalOptions).validated() -> boolean {
    return (o.flags & protoiface::UNMARSHAL_VALIDATED) != 0
}

export function (o: UnmarshalOptions).no_lazy_decoding() -> boolean {
    return (o.flags & protoiface::UNMARSHAL_NO_LAZY_DECODING) != 0
}

export function (o: UnmarshalOptions).can_be_lazy() -> boolean {
    if o.resolver != protoregistry::global_types {
        return false
    }
    return (o.flags & ~(protoiface::UNMARSHAL_ALIAS_BUFFER | protoiface::UNMARSHAL_VALIDATED | protoiface::UNMARSHAL_CHECK_REQUIRED)) == 0
}

let lazy_unmarshal_options = UnmarshalOptions { resolver: protoregistry::global_types, flags: protoiface::UNMARSHAL_ALIAS_BUFFER | protoiface::UNMARSHAL_VALIDATED, depth: protowire::DEFAULT_RECURSION_LIMIT }

struct UnmarshalOutput {
    n: integer,
    initialized: boolean,
}

// unmarshal is protoreflect.Methods.Unmarshal.
function (mi: &MessageInfo).unmarshal_1(in: protoiface::UnmarshalInput) -> (protoiface::UnmarshalOutput, Error) {
    let mutable p: Pointer_1 = Pointer_1 {}
    {
        let (ms, ok) = try_as<&MessageState_1>(in.message)
        if ok {
            p = ms.pointer()
        } else {
            p = assert_as<&MessageReflectWrapper>(in.message).pointer()
        }
    }
    let (out, err) = mi.unmarshal_pointer(in.buf, p, 0, UnmarshalOptions { flags: in.flags, resolver: in.resolver, depth: in.depth })
    let mutable flags_1: protoiface::UnmarshalOutputFlags = 0
    if out.initialized {
        flags_1 |= protoiface::UNMARSHAL_INITIALIZED
    }
    return (protoiface::UnmarshalOutput { flags: flags_1 }, err)
}

// errUnknown is returned during unmarshaling to indicate a parse error that
// should result in a field being placed in the unknown fields section (for example,
// when the wire type doesn't match) as opposed to the entire unmarshal operation
// failing (for example, when a field extends past the available input).
//
// This is a sentinel error which should never be visible to the user.
let err_unknown = errors::new("unknown")

function (mi: &MessageInfo).unmarshal_pointer(b: [byte], p: Pointer_1, group_tag: protowire::Number, mutable opts: UnmarshalOptions) -> (UnmarshalOutput, Error) {
    let mutable out: UnmarshalOutput = UnmarshalOutput {}
    _ = out
    mi.init_1()
    {
        opts.depth -= 1
        if opts.depth < 0 {
            return (out, err_recursion_depth)
        }
    }
    if flags::PROTO_LEGACY and mi.is_message_set {
        return unmarshal_message_set(mi, b, p, opts)
    }
    let mutable lazy_decoding = lazy_enabled()
    if opts.no_lazy_decoding() {
        lazy_decoding = false
    }
    if mi.lazy_offset.is_valid() and lazy_decoding {
        return mi.unmarshal_pointer_lazy(b, p, group_tag, opts)
    }
    return mi.unmarshal_pointer_eager(b, p, group_tag, opts)
}

// unmarshalPointerEager is the message unmarshalling function for all messages that are not lazy.
// The corresponding function for Lazy is in google_lazy.go.
function (mi: &MessageInfo).unmarshal_pointer_eager(mutable b: [byte], p: Pointer_1, mutable group_tag: protowire::Number, opts: UnmarshalOptions) -> (UnmarshalOutput, Error) {
    let mutable out: UnmarshalOutput = UnmarshalOutput {}
    _ = out
    let mutable initialized = true
    let mutable required_mask: uint64 = 0
    let mutable exts: &{int32: ExtensionField} = nil
    let mutable presence: Presence = Presence {}
    if mi.presence_offset.is_valid() {
        presence = p.apply(mi.presence_offset).presence_info()
    }
    let start = b.length()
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
                return (out, err_decode)
            } else {
                num = (n_1 as protowire::Number)
            }
        }
        let wtyp = ((tag & 7) as protowire::Type)
        if wtyp == protowire::END_GROUP_TYPE {
            if num != group_tag {
                return (out, err_decode)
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
        when {
            (f != nil) => {
                if f.funcs.unmarshal == nil {
                    break
                }
                let mutable o: UnmarshalOutput = UnmarshalOutput {}
                (o, err_1) = f.funcs.unmarshal(b, p.apply(f.offset), wtyp, f, opts)
                n_2 = o.n
                if err_1 != nil {
                    break
                }
                required_mask |= f.validation.required_bit
                if (f.funcs.is_init != nil) and not o.initialized {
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
                let mutable o_1: UnmarshalOutput = UnmarshalOutput {}
                (o_1, err_1) = mi.unmarshal_extension(b, num, wtyp, *exts, opts)
                if err_1 != nil {
                    break
                }
                n_2 = o_1.n
                if not o_1.initialized {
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
            if not opts.discard_unknown() and mi.unknown_offset.is_valid() {
                let u = mi.mutable_unknown_bytes(p)
                *u = protowire::append_tag(*u, num, wtyp)
                *u = (*u).extend(b[..<n_2])
            }
        }
        b = b[n_2..]
    }
    if group_tag != 0 {
        return (out, err_decode)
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

function (mi: &MessageInfo).unmarshal_extension(b: [byte], num: protowire::Number, wtyp: protowire::Type, mutable exts: {int32: ExtensionField}, opts: UnmarshalOptions) -> (UnmarshalOutput, Error) {
    let mutable out: UnmarshalOutput = UnmarshalOutput {}
    _ = out
    let mutable err: Error = nil
    _ = err
    let x = exts[(num as int32)]
    let mutable xt = x.type()
    if xt == nil {
        let mutable err_1: Error = nil
        (xt, err_1) = opts.resolver.find_extension_by_number(mi.desc.full_name(), num)
        if err_1 != nil {
            if err_1 == protoregistry::not_found {
                return (out, err_unknown)
            }
            return (out, errors::new("%v: unable to resolve extension %v: %v", mi.desc.full_name(), num, err_1))
        }
    }
    let xi = get_extension_field_info(xt)
    if xi.funcs.unmarshal == nil {
        return (out, err_unknown)
    }
    if flags::LAZY_UNMARSHAL_EXTENSIONS {
        if opts.can_be_lazy() and x.can_lazy(xt) {
            let (mutable out_1, valid) = skip_extension(b, xi, num, wtyp, opts)
            when valid is {
                VALIDATION_VALID => {
                    if out_1.initialized {
                        x.append_lazy_bytes(xt, xi, num, wtyp, b[..<out_1.n])
                        exts[(num as int32)] = x
                        return (out_1, nil)
                    }
                }
                VALIDATION_INVALID => {
                    return (out_1, err_decode)
                }
                VALIDATION_UNKNOWN => {
                }
            }
        }
    }
    let mutable ival = x.value()
    if not ival.is_valid() and xi.unmarshal_needs_value {
        ival = xt.new()
    }
    let (v, _tmp, _tmp_1) = xi.funcs.unmarshal(b, ival, num, wtyp, opts)
    out = _tmp
    err = _tmp_1
    if err != nil {
        return (out, err)
    }
    if xi.funcs.is_init == nil {
        out.initialized = true
    }
    x.set(xt, v)
    exts[(num as int32)] = x
    return (out, nil)
}

function skip_extension(b: [byte], xi: &ExtensionFieldInfo, num: protowire::Number, wtyp: protowire::Type, opts: UnmarshalOptions) -> (UnmarshalOutput, ValidationStatus) {
    let mutable out: UnmarshalOutput = UnmarshalOutput {}
    _ = out
    if xi.validation.mi == nil {
        return (out, VALIDATION_UNKNOWN)
    }
    xi.validation.mi.init_1()
    when xi.validation.typ is {
        VALIDATION_TYPE_MESSAGE => {
            if wtyp != protowire::BYTES_TYPE {
                return (out, VALIDATION_UNKNOWN)
            }
            let (v, n) = protowire::consume_bytes(b)
            if n < 0 {
                return (out, VALIDATION_UNKNOWN)
            }
            if opts.validated() {
                out.initialized = true
                out.n = n
                return (out, VALIDATION_VALID)
            }
            let (mutable out_1, st) = xi.validation.mi.validate(v, 0, opts)
            out_1.n = n
            return (out_1, st)
        }
        VALIDATION_TYPE_GROUP => {
            if wtyp != protowire::START_GROUP_TYPE {
                return (out, VALIDATION_UNKNOWN)
            }
            let (mutable out_2, st_1) = xi.validation.mi.validate(b, num, opts)
            return (out_2, st_1)
        }
        _ => {
            return (out, VALIDATION_UNKNOWN)
        }
    }
}
