// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module proto

import errors
import fmt
import "google.golang.org/protobuf/encoding/protowire"
import "google.golang.org/protobuf/internal/encoding/messageset"
import "google.golang.org/protobuf/internal/order"
import "google.golang.org/protobuf/internal/pragma"
import "google.golang.org/protobuf/reflect/protoreflect"
import "google.golang.org/protobuf/runtime/protoiface"
import "google.golang.org/protobuf/internal/errors" as protoerrors

// MarshalOptions configures the marshaler.
//
// Example usage:
//
//	b, err := MarshalOptions{Deterministic: true}.Marshal(m)
export struct MarshalOptions {
    export pragma::NoUnkeyedLiterals,
    export allow_partial: boolean `json:"AllowPartial" xml:"AllowPartial,xdefault"`,
    export deterministic: boolean `json:"Deterministic" xml:"Deterministic,xdefault"`,
    export use_cached_size: boolean `json:"UseCachedSize" xml:"UseCachedSize,xdefault"`,
}

// flags turns the specified MarshalOptions (user-facing) into
// protoiface.MarshalInputFlags (used internally by the marshaler).
//
// See impl.marshalOptions.Options for the inverse operation.
function (o: MarshalOptions).flags() -> protoiface::MarshalInputFlags {
    let mutable flags: protoiface::MarshalInputFlags = 0
    if o.deterministic {
        flags |= protoiface::MARSHAL_DETERMINISTIC
    }
    if o.use_cached_size {
        flags |= protoiface::MARSHAL_USE_CACHED_SIZE
    }
    return flags
}

// Marshal returns the wire-format encoding of m.
//
// This is the most common entry point for encoding a Protobuf message.
//
// See the [MarshalOptions] type if you need more control.
export function marshal(m: Message) -> ([byte], Error) {
    if m == nil {
        return (nil, nil)
    }
    let (mutable out, err) = MarshalOptions {}.marshal_1(nil, m.proto_reflect())
    if (out.buf.length() == 0) and (err == nil) {
        out.buf = empty_bytes_for_message(m)
    }
    return (out.buf, err)
}

// Marshal returns the wire-format encoding of m.
export function (o: MarshalOptions).marshal(m: Message) -> ([byte], Error) {
    if m == nil {
        return (nil, nil)
    }
    let (mutable out, err) = o.marshal_1(nil, m.proto_reflect())
    if (out.buf.length() == 0) and (err == nil) {
        out.buf = empty_bytes_for_message(m)
    }
    return (out.buf, err)
}

// emptyBytesForMessage returns a nil buffer if and only if m is invalid,
// otherwise it returns a non-nil empty buffer.
//
// This is to assist the edge-case where user-code does the following:
//
//	m1.OptionalBytes, _ = proto.Marshal(m2)
//
// where they expect the proto2 "optional_bytes" field to be populated
// if any only if m2 is a valid message.
function empty_bytes_for_message(m: Message) -> [byte] {
    if (m == nil) or not m.proto_reflect().is_valid() {
        return nil
    }
    return empty_buf[..]
}

// MarshalAppend appends the wire-format encoding of m to b,
// returning the result.
//
// This is a less common entry point than [Marshal], which is only needed if you
// need to supply your own buffers for performance reasons.
export function (o: MarshalOptions).marshal_append(b: [byte], m: Message) -> ([byte], Error) {
    if m == nil {
        return (b, nil)
    }
    let (out, err) = o.marshal_1(b, m.proto_reflect())
    return (out.buf, err)
}

// MarshalState returns the wire-format encoding of a message.
//
// This method permits fine-grained control over the marshaler.
// Most users should use [Marshal] instead.
export function (o: MarshalOptions).marshal_state(in: protoiface::MarshalInput) -> (protoiface::MarshalOutput, Error) {
    return o.marshal_1(in.buf, in.message)
}

// marshal is a centralized function that all marshal operations go through.
// For profiling purposes, avoid changing the name of this function or
// introducing other code paths for marshal that do not go through this.
function (mutable o: MarshalOptions).marshal_1(b: [byte], m: protoreflect::Message) -> (protoiface::MarshalOutput, Error) {
    let mutable out: protoiface::MarshalOutput = protoiface::MarshalOutput {}
    _ = out
    let mutable err: Error = nil
    _ = err
    let allow_partial = o.allow_partial
    o.allow_partial = true
    {
        let methods = proto_methods(m)
        if (methods != nil) and (methods.marshal != nil) and not (o.deterministic and ((methods.flags & protoiface::SUPPORT_MARSHAL_DETERMINISTIC) == 0)) {
            let mutable in = protoiface::MarshalInput { message: m, buf: b, flags: o.flags() }
            if methods.size != nil {
                let sout = methods.size(protoiface::SizeInput { message: m, flags: in.flags })
                if b.capacity() < (b.length() + sout.size) {
                    in.buf = ([byte])::with_length_and_capacity(b.length(), growcap(b.capacity(), b.length() + sout.size))
                    in.buf.copy_from(b)
                }
                in.flags |= protoiface::MARSHAL_USE_CACHED_SIZE
            }
            (out, err) = methods.marshal(in)
        } else {
            (out.buf, err) = o.marshal_message_slow(b, m)
        }
    }
    if err != nil {
        let mismatch: &protoerrors::SizeMismatchError = nil
        if errors::as(err, &mismatch) {
            return (out, fmt::errorf("marshaling %s: %v", (m.descriptor().full_name() as string), err))
        }
        return (out, err)
    }
    if allow_partial {
        return (out, nil)
    }
    return (out, check_initialized_1(m))
}

function (o: MarshalOptions).marshal_message(b: [byte], m: protoreflect::Message) -> ([byte], Error) {
    let (out, err) = o.marshal_1(b, m)
    return (out.buf, err)
}

// growcap scales up the capacity of a slice.
//
// Given a slice with a current capacity of oldcap and a desired
// capacity of wantcap, growcap returns a new capacity >= wantcap.
//
// The algorithm is mostly identical to the one used by append as of Go 1.14.
function growcap(oldcap: integer, wantcap: integer) -> integer {
    let mutable newcap: integer = 0
    _ = newcap
    if wantcap > (oldcap * 2) {
        newcap = wantcap
    } else if oldcap < 1024 {
        newcap = oldcap * 2
    } else {
        newcap = oldcap
        while (0 < newcap) and (newcap < wantcap) {
            newcap += newcap / 4
        }
        if newcap <= 0 {
            newcap = wantcap
        }
    }
    return newcap
}

function (o: MarshalOptions).marshal_message_slow(mutable b: [byte], m: protoreflect::Message) -> ([byte], Error) {
    if messageset::is_message_set(m.descriptor()) {
        return o.marshal_message_set(b, m)
    }
    let mutable field_order = order::any_field_order
    if o.deterministic {
        field_order = order::legacy_field_order
    }
    let mutable err: Error = nil
    order::range_fields(m, field_order, function(fd: protoreflect::FieldDescriptor, v: protoreflect::Value) -> boolean {
        (b, err) = o.marshal_field(b, fd, v)
        return err == nil
    })
    if err != nil {
        return (b, err)
    }
    b = b.extend(m.get_unknown())
    return (b, nil)
}

function (o: MarshalOptions).marshal_field(mutable b: [byte], fd: protoreflect::FieldDescriptor, value: protoreflect::Value) -> ([byte], Error) {
    when {
        fd.is_list() => {
            return o.marshal_list(b, fd, value.list())
        }
        fd.is_map() => {
            return o.marshal_map(b, fd, value.map())
        }
        _ => {
            b = protowire::append_tag(b, fd.number(), wire_types[fd.kind()])
            return o.marshal_singular(b, fd, value)
        }
    }
}

function (o: MarshalOptions).marshal_list(mutable b: [byte], fd: protoreflect::FieldDescriptor, list: protoreflect::List) -> ([byte], Error) {
    if fd.is_packed() and (list.len() > 0) {
        b = protowire::append_tag(b, fd.number(), protowire::BYTES_TYPE)
        let (mutable b_1, pos) = append_speculative_length(b)
        {
            let (mutable i, llen) = (0, list.len())
            while i < llen {
                let mutable err: Error = nil
                (b_1, err) = o.marshal_singular(b_1, fd, list.get(i))
                if err != nil {
                    return (b_1, err)
                }
                i += 1
            }
        }
        b_1 = finish_speculative_length(b_1, pos)
        return (b_1, nil)
    }
    let kind = fd.kind()
    {
        let (mutable i_1, llen_1) = (0, list.len())
        while i_1 < llen_1 {
            let mutable err_1: Error = nil
            b = protowire::append_tag(b, fd.number(), wire_types[kind])
            (b, err_1) = o.marshal_singular(b, fd, list.get(i_1))
            if err_1 != nil {
                return (b, err_1)
            }
            i_1 += 1
        }
    }
    return (b, nil)
}

function (o: MarshalOptions).marshal_map(mutable b: [byte], fd: protoreflect::FieldDescriptor, mapv: protoreflect::Map) -> ([byte], Error) {
    let keyf = fd.map_key()
    let valf = fd.map_value()
    let mutable key_order = order::any_key_order
    if o.deterministic {
        key_order = order::generic_key_order
    }
    let mutable err: Error = nil
    order::range_entries(mapv, key_order, function(key: protoreflect::MapKey, value: protoreflect::Value) -> boolean {
        b = protowire::append_tag(b, fd.number(), protowire::BYTES_TYPE)
        let mutable pos: integer = 0
        (b, pos) = append_speculative_length(b)
        (b, err) = o.marshal_field(b, keyf, key.value())
        if err != nil {
            return false
        }
        (b, err) = o.marshal_field(b, valf, value)
        if err != nil {
            return false
        }
        b = finish_speculative_length(b, pos)
        return true
    })
    return (b, err)
}

// When encoding length-prefixed fields, we speculatively set aside some number of bytes
// for the length, encode the data, and then encode the length (shifting the data if necessary
// to make room).
const SPECULATIVE_LENGTH = 1

function append_speculative_length(mutable b: [byte]) -> ([byte], integer) {
    let pos = b.length()
    b = b.extend("\x00\x00\x00\x00"[..<SPECULATIVE_LENGTH])
    return (b, pos)
}

function finish_speculative_length(mutable b: [byte], pos: integer) -> [byte] {
    let mlen = b.length() - pos - SPECULATIVE_LENGTH
    let msiz = protowire::size_varint((mlen as uint64))
    if msiz != SPECULATIVE_LENGTH {
        {
            let mutable i = 0
            while i < (msiz - SPECULATIVE_LENGTH) {
                b = b.appending(0)
                i += 1
            }
        }
        b[pos + msiz..].copy_from(b[pos + SPECULATIVE_LENGTH..])
        b = b[..<pos + msiz + mlen]
    }
    protowire::append_varint(b[..<pos], (mlen as uint64))
    return b
}
