// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module proto

import "google.golang.org/protobuf/encoding/protowire"
import "google.golang.org/protobuf/internal/encoding/messageset"
import "google.golang.org/protobuf/internal/errors"
import "google.golang.org/protobuf/internal/genid"
import "google.golang.org/protobuf/internal/pragma"
import "google.golang.org/protobuf/reflect/protoreflect"
import "google.golang.org/protobuf/reflect/protoregistry"
import "google.golang.org/protobuf/runtime/protoiface"

// UnmarshalOptions configures the unmarshaler.
//
// Example usage:
//
//	err := UnmarshalOptions{DiscardUnknown: true}.Unmarshal(b, m)
export struct UnmarshalOptions {
    export pragma::NoUnkeyedLiterals,
    export merge: boolean `json:"Merge" xml:"Merge,xdefault"`,
    export allow_partial: boolean `json:"AllowPartial" xml:"AllowPartial,xdefault"`,
    export discard_unknown: boolean `json:"DiscardUnknown" xml:"DiscardUnknown,xdefault"`,
    export resolver: interface { function find_extension_by_name(field: protoreflect::FullName) -> (protoreflect::ExtensionType, Error); function find_extension_by_number(message: protoreflect::FullName, field: protoreflect::FieldNumber) -> (protoreflect::ExtensionType, Error) } `json:"Resolver" xml:"Resolver,xdefault"`,
    export recursion_limit: integer `json:"RecursionLimit" xml:"RecursionLimit,xdefault"`,
    export no_lazy_decoding: boolean `json:"NoLazyDecoding" xml:"NoLazyDecoding,xdefault"`,
}

// Unmarshal parses the wire-format message in b and places the result in m.
// The provided message must be mutable (e.g., a non-nil pointer to a message).
//
// See the [UnmarshalOptions] type if you need more control.
export function unmarshal(b: [byte], m: Message) -> Error {
    let (_, err) = UnmarshalOptions { recursion_limit: protowire::DEFAULT_RECURSION_LIMIT }.unmarshal_1(b, m.proto_reflect())
    return err
}

// Unmarshal parses the wire-format message in b and places the result in m.
// The provided message must be mutable (e.g., a non-nil pointer to a message).
export function (mutable o: UnmarshalOptions).unmarshal(b: [byte], m: Message) -> Error {
    if o.recursion_limit == 0 {
        o.recursion_limit = protowire::DEFAULT_RECURSION_LIMIT
    }
    let (_, err) = o.unmarshal_1(b, m.proto_reflect())
    return err
}

// UnmarshalState parses a wire-format message and places the result in m.
//
// This method permits fine-grained control over the unmarshaler.
// Most users should use [Unmarshal] instead.
export function (mutable o: UnmarshalOptions).unmarshal_state(in: protoiface::UnmarshalInput) -> (protoiface::UnmarshalOutput, Error) {
    if o.recursion_limit == 0 {
        o.recursion_limit = protowire::DEFAULT_RECURSION_LIMIT
    }
    return o.unmarshal_1(in.buf, in.message)
}

// unmarshal is a centralized function that all unmarshal operations go through.
// For profiling purposes, avoid changing the name of this function or
// introducing other code paths for unmarshal that do not go through this.
function (mutable o: UnmarshalOptions).unmarshal_1(b: [byte], m: protoreflect::Message) -> (protoiface::UnmarshalOutput, Error) {
    let mutable out: protoiface::UnmarshalOutput = protoiface::UnmarshalOutput {}
    _ = out
    let mutable err: Error = nil
    _ = err
    if o.resolver == nil {
        o.resolver = protoregistry::global_types
    }
    if not o.merge {
        reset(m.interface())
    }
    let allow_partial = o.allow_partial
    o.merge = true
    o.allow_partial = true
    let methods = proto_methods(m)
    if (methods != nil) and (methods.unmarshal != nil) and not (o.discard_unknown and ((methods.flags & protoiface::SUPPORT_UNMARSHAL_DISCARD_UNKNOWN) == 0)) {
        let mutable in = protoiface::UnmarshalInput { message: m, buf: b, resolver: o.resolver, depth: o.recursion_limit }
        if o.discard_unknown {
            in.flags |= protoiface::UNMARSHAL_DISCARD_UNKNOWN
        }
        if not allow_partial {
            in.flags |= protoiface::UNMARSHAL_CHECK_REQUIRED
        }
        if o.no_lazy_decoding {
            in.flags |= protoiface::UNMARSHAL_NO_LAZY_DECODING
        }
        (out, err) = methods.unmarshal(in)
    } else {
        {
            o.recursion_limit -= 1
            if o.recursion_limit < 0 {
                return (out, err_recursion_depth)
            }
        }
        err = o.unmarshal_message_slow(b, m)
    }
    if err != nil {
        return (out, err)
    }
    if allow_partial or ((out.flags & protoiface::UNMARSHAL_INITIALIZED) != 0) {
        return (out, nil)
    }
    return (out, check_initialized_1(m))
}

function (o: UnmarshalOptions).unmarshal_message(b: [byte], m: protoreflect::Message) -> Error {
    let (_, err) = o.unmarshal_1(b, m)
    return err
}

function (o: UnmarshalOptions).unmarshal_message_slow(mutable b: [byte], m: protoreflect::Message) -> Error {
    let md = m.descriptor()
    if messageset::is_message_set(md) {
        return o.unmarshal_message_set(b, m)
    }
    let fields = md.fields()
    while b.length() > 0 {
        let (num, wtyp, tag_len) = protowire::consume_tag(b)
        if tag_len < 0 {
            return err_decode
        }
        if num > protowire::MAX_VALID_NUMBER {
            return err_decode
        }
        let mutable fd = fields.by_number(num)
        if (fd == nil) and md.extension_ranges().has(num) {
            let (ext_type, mutable err) = o.resolver.find_extension_by_number(md.full_name(), num)
            if (err != nil) and (err != protoregistry::not_found) {
                return errors::new("%v: unable to resolve extension %v: %v", md.full_name(), num, err)
            }
            if ext_type != nil {
                fd = ext_type.type_descriptor()
            }
        }
        let mutable err_1: Error = nil
        if fd == nil {
            err_1 = err_unknown
        }
        let mutable val_len: integer = 0
        when {
            (err_1 != nil) => {
            }
            fd.is_list() => {
                (val_len, err_1) = o.unmarshal_list(b[tag_len..], wtyp, m.mutable(fd).list(), fd)
            }
            fd.is_map() => {
                (val_len, err_1) = o.unmarshal_map(b[tag_len..], wtyp, m.mutable(fd).map(), fd)
            }
            _ => {
                (val_len, err_1) = o.unmarshal_singular(b[tag_len..], wtyp, m, fd)
            }
        }
        if err_1 != nil {
            if err_1 != err_unknown {
                return err_1
            }
            val_len = protowire::consume_field_value(num, wtyp, b[tag_len..])
            if val_len < 0 {
                return err_decode
            }
            if not o.discard_unknown {
                m.set_unknown(m.get_unknown().extend(b[..<tag_len + val_len]))
            }
        }
        b = b[tag_len + val_len..]
    }
    return nil
}

function (o: UnmarshalOptions).unmarshal_singular(b: [byte], wtyp: protowire::Type, m: protoreflect::Message, fd: protoreflect::FieldDescriptor) -> (integer, Error) {
    let mutable n: integer = 0
    _ = n
    let mutable err: Error = nil
    _ = err
    let (v, _tmp, _tmp_1) = o.unmarshal_scalar(b, wtyp, fd)
    n = _tmp
    err = _tmp_1
    if err != nil {
        return (0, err)
    }
    when fd.kind() is {
        protoreflect::GROUP_KIND | protoreflect::MESSAGE_KIND => {
            let m2 = m.mutable(fd).message()
            {
                let mutable err_1 = o.unmarshal_message(v.bytes(), m2)
                if err_1 != nil {
                    return (n, err_1)
                }
            }
        }
        _ => {
            m.set(fd, v)
        }
    }
    return (n, nil)
}

function (mutable o: UnmarshalOptions).unmarshal_map(mutable b: [byte], wtyp: protowire::Type, mapv: protoreflect::Map, fd: protoreflect::FieldDescriptor) -> (integer, Error) {
    let mutable n: integer = 0
    _ = n
    let mutable err: Error = nil
    _ = err
    {
        o.recursion_limit -= 1
        if o.recursion_limit < 0 {
            return (0, err_recursion_depth)
        }
    }
    if wtyp != protowire::BYTES_TYPE {
        return (0, err_unknown)
    }
    (b, n) = protowire::consume_bytes(b)
    if n < 0 {
        return (0, err_decode)
    }
    let key_field = fd.map_key()
    let val_field = fd.map_value()
    let mutable key: protoreflect::Value = protoreflect::Value {}
    let mutable val: protoreflect::Value = protoreflect::Value {}
    let mutable have_key: boolean = false
    let mutable have_val: boolean = false
    when val_field.kind() is {
        protoreflect::GROUP_KIND | protoreflect::MESSAGE_KIND => {
            val = mapv.new_value()
        }
    }
    while b.length() > 0 {
        let (num, wtyp_1, mutable n_1) = protowire::consume_tag(b)
        if n_1 < 0 {
            return (0, err_decode)
        }
        if num > protowire::MAX_VALID_NUMBER {
            return (0, err_decode)
        }
        b = b[n_1..]
        err = err_unknown
        when num is {
            genid::MAP_ENTRY_KEY_FIELD_NUMBER => {
                (key, n_1, err) = o.unmarshal_scalar(b, wtyp_1, key_field)
                if err != nil {
                    break
                }
                have_key = true
            }
            genid::MAP_ENTRY_VALUE_FIELD_NUMBER => {
                let mutable v: protoreflect::Value = protoreflect::Value {}
                (v, n_1, err) = o.unmarshal_scalar(b, wtyp_1, val_field)
                if err != nil {
                    break
                }
                when val_field.kind() is {
                    protoreflect::GROUP_KIND | protoreflect::MESSAGE_KIND => {
                        {
                            let mutable err_1 = o.unmarshal_message(v.bytes(), val.message())
                            if err_1 != nil {
                                return (0, err_1)
                            }
                        }
                    }
                    _ => {
                        val = v
                    }
                }
                have_val = true
            }
        }
        if err == err_unknown {
            n_1 = protowire::consume_field_value(num, wtyp_1, b)
            if n_1 < 0 {
                return (0, err_decode)
            }
        } else if err != nil {
            return (0, err)
        }
        b = b[n_1..]
    }
    if not have_key {
        key = key_field.default()
    }
    if not have_val {
        when val_field.kind() is {
            protoreflect::GROUP_KIND | protoreflect::MESSAGE_KIND => {
            }
            _ => {
                val = val_field.default()
            }
        }
    }
    mapv.set(key.map_key(), val)
    return (n, nil)
}

// errUnknown is used internally to indicate fields which should be added
// to the unknown field set of a message. It is never returned from an exported
// function.
let err_unknown = errors::new("BUG: internal error (unknown)")

let err_decode = errors::new("cannot parse invalid wire-format data")

let err_recursion_depth = errors::new("exceeded maximum recursion depth")
