// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module proto

import errors
import fmt
import "google.golang.org/protobuf/encoding/prototext"
import "google.golang.org/protobuf/encoding/protowire"
import "google.golang.org/protobuf/runtime/protoimpl"

export const WIRE_VARINT = 0
export const WIRE_FIXED32 = 5
export const WIRE_FIXED64 = 1
export const WIRE_BYTES = 2
export const WIRE_START_GROUP = 3
export const WIRE_END_GROUP = 4

// EncodeVarint returns the varint encoded bytes of v.
export function encode_varint(v: uint64) -> [byte] {
    return protowire::append_varint(nil, v)
}

// SizeVarint returns the length of the varint encoded bytes of v.
// This is equal to len(EncodeVarint(v)).
export function size_varint(v: uint64) -> integer {
    return protowire::size_varint(v)
}

// DecodeVarint parses a varint encoded integer from b,
// returning the integer value and the length of the varint.
// It returns (0, 0) if there is a parse error.
export function decode_varint(b: [byte]) -> (uint64, integer) {
    let (v, n) = protowire::consume_varint(b)
    if n < 0 {
        return (0, 0)
    }
    return (v, n)
}

// Buffer is a buffer for encoding and decoding the protobuf wire format.
// It may be reused between invocations to reduce memory usage.
export struct Buffer {
    buf: [byte],
    idx: integer,
    deterministic: boolean,
}

// NewBuffer allocates a new Buffer initialized with buf,
// where the contents of buf are considered the unread portion of the buffer.
export function new_buffer(buf: [byte]) -> &Buffer {
    return &Buffer { buf: buf }
}

// SetDeterministic specifies whether to use deterministic serialization.
//
// Deterministic serialization guarantees that for a given binary, equal
// messages will always be serialized to the same bytes. This implies:
//
//   - Repeated serialization of a message will return the same bytes.
//   - Different processes of the same binary (which may be executing on
//     different machines) will serialize equal messages to the same bytes.
//
// Note that the deterministic serialization is NOT canonical across
// languages. It is not guaranteed to remain stable over time. It is unstable
// across different builds with schema changes due to unknown fields.
// Users who need canonical serialization (e.g., persistent storage in a
// canonical form, fingerprinting, etc.) should define their own
// canonicalization specification and implement their own serializer rather
// than relying on this API.
//
// If deterministic serialization is requested, map entries will be sorted
// by keys in lexographical order. This is an implementation detail and
// subject to change.
export function (mutable b: &Buffer).set_deterministic(deterministic: boolean) {
    b.deterministic = deterministic
}

// SetBuf sets buf as the internal buffer,
// where the contents of buf are considered the unread portion of the buffer.
export function (mutable b: &Buffer).set_buf(buf: [byte]) {
    b.buf = buf
    b.idx = 0
}

// Reset clears the internal buffer of all written and unread data.
export function (mutable b: &Buffer).reset() {
    b.buf = b.buf[..<0]
    b.idx = 0
}

// Bytes returns the internal buffer.
export function (b: &Buffer).bytes() -> [byte] {
    return b.buf
}

// Unread returns the unread portion of the buffer.
export function (b: &Buffer).unread() -> [byte] {
    return b.buf[b.idx..]
}

// Marshal appends the wire-format encoding of m to the buffer.
export function (mutable b: &Buffer).marshal(m: Message) -> Error {
    let mutable err: Error = nil
    (b.buf, err) = marshal_append(b.buf, m, b.deterministic)
    return err
}

// Unmarshal parses the wire-format message in the buffer and
// places the decoded results in m.
// It does not reset m before unmarshaling.
export function (mutable b: &Buffer).unmarshal(m: Message) -> Error {
    let err = unmarshal_merge(b.unread(), m)
    b.idx = b.buf.length()
    return err
}

struct UnknownFields {
    export xxx_unrecognized: protoimpl::UnknownFields `json:"XXX_unrecognized" xml:"XXX_unrecognized,xdefault"`,
}

export function (m: &UnknownFields).string() -> string {
    panic("not implemented")
}

export function (m: &UnknownFields).reset() {
    panic("not implemented")
}

export function (m: &UnknownFields).proto_message() {
    panic("not implemented")
}

// DebugPrint dumps the encoded bytes of b with a header and footer including s
// to stdout. This is only intended for debugging.
export function (self_recv: &Buffer).debug_print(s: string, mutable b: [byte]) {
    let m = message_reflect(&UnknownFields {})
    m.set_unknown(b)
    (b, _) = prototext::MarshalOptions { allow_partial: true, indent: "\t" }.marshal(m.interface())
    fmt::printf("==== %s ====\n%s==== %s ====\n", s, b, s)
}

// EncodeVarint appends an unsigned varint encoding to the buffer.
export function (mutable b: &Buffer).encode_varint(v: uint64) -> Error {
    b.buf = protowire::append_varint(b.buf, v)
    return nil
}

// EncodeZigzag32 appends a 32-bit zig-zag varint encoding to the buffer.
export function (b: &Buffer).encode_zigzag32(v: uint64) -> Error {
    return b.encode_varint(((((v as uint32) << 1) ^ (((v as int32) >> 31) as uint32)) as uint64))
}

// EncodeZigzag64 appends a 64-bit zig-zag varint encoding to the buffer.
export function (b: &Buffer).encode_zigzag64(v: uint64) -> Error {
    return b.encode_varint(((((v as uint64) << 1) ^ (((v as int64) >> 63) as uint64)) as uint64))
}

// EncodeFixed32 appends a 32-bit little-endian integer to the buffer.
export function (mutable b: &Buffer).encode_fixed32(v: uint64) -> Error {
    b.buf = protowire::append_fixed32(b.buf, (v as uint32))
    return nil
}

// EncodeFixed64 appends a 64-bit little-endian integer to the buffer.
export function (mutable b: &Buffer).encode_fixed64(v: uint64) -> Error {
    b.buf = protowire::append_fixed64(b.buf, (v as uint64))
    return nil
}

// EncodeRawBytes appends a length-prefixed raw bytes to the buffer.
export function (mutable b: &Buffer).encode_raw_bytes(v: [byte]) -> Error {
    b.buf = protowire::append_bytes(b.buf, v)
    return nil
}

// EncodeStringBytes appends a length-prefixed raw bytes to the buffer.
// It does not validate whether v contains valid UTF-8.
export function (mutable b: &Buffer).encode_string_bytes(v: string) -> Error {
    b.buf = protowire::append_string(b.buf, v)
    return nil
}

// EncodeMessage appends a length-prefixed encoded message to the buffer.
export function (mutable b: &Buffer).encode_message(m: Message) -> Error {
    let mutable err: Error = nil
    b.buf = protowire::append_varint(b.buf, (size(m) as uint64))
    (b.buf, err) = marshal_append(b.buf, m, b.deterministic)
    return err
}

// DecodeVarint consumes an encoded unsigned varint from the buffer.
export function (mutable b: &Buffer).decode_varint() -> (uint64, Error) {
    let (v, n) = protowire::consume_varint(b.buf[b.idx..])
    if n < 0 {
        return (0, protowire::parse_error(n))
    }
    b.idx += n
    return ((v as uint64), nil)
}

// DecodeZigzag32 consumes an encoded 32-bit zig-zag varint from the buffer.
export function (b: &Buffer).decode_zigzag32() -> (uint64, Error) {
    let (v, err) = b.decode_varint()
    if err != nil {
        return (0, err)
    }
    return (((((v as uint32) >> 1) ^ (((((v & 1) as int32) << 31) >> 31) as uint32)) as uint64), nil)
}

// DecodeZigzag64 consumes an encoded 64-bit zig-zag varint from the buffer.
export function (b: &Buffer).decode_zigzag64() -> (uint64, Error) {
    let (v, err) = b.decode_varint()
    if err != nil {
        return (0, err)
    }
    return (((((v as uint64) >> 1) ^ (((((v & 1) as int64) << 63) >> 63) as uint64)) as uint64), nil)
}

// DecodeFixed32 consumes a 32-bit little-endian integer from the buffer.
export function (mutable b: &Buffer).decode_fixed32() -> (uint64, Error) {
    let (v, n) = protowire::consume_fixed32(b.buf[b.idx..])
    if n < 0 {
        return (0, protowire::parse_error(n))
    }
    b.idx += n
    return ((v as uint64), nil)
}

// DecodeFixed64 consumes a 64-bit little-endian integer from the buffer.
export function (mutable b: &Buffer).decode_fixed64() -> (uint64, Error) {
    let (v, n) = protowire::consume_fixed64(b.buf[b.idx..])
    if n < 0 {
        return (0, protowire::parse_error(n))
    }
    b.idx += n
    return ((v as uint64), nil)
}

// DecodeRawBytes consumes a length-prefixed raw bytes from the buffer.
// If alloc is specified, it returns a copy the raw bytes
// rather than a sub-slice of the buffer.
export function (mutable b: &Buffer).decode_raw_bytes(alloc: boolean) -> ([byte], Error) {
    let (mutable v, n) = protowire::consume_bytes(b.buf[b.idx..])
    if n < 0 {
        return (nil, protowire::parse_error(n))
    }
    b.idx += n
    if alloc {
        v = (nil as [byte]).extend(v)
    }
    return (v, nil)
}

// DecodeStringBytes consumes a length-prefixed raw bytes from the buffer.
// It does not validate whether the raw bytes contain valid UTF-8.
export function (mutable b: &Buffer).decode_string_bytes() -> (string, Error) {
    let (v, n) = protowire::consume_string(b.buf[b.idx..])
    if n < 0 {
        return ("", protowire::parse_error(n))
    }
    b.idx += n
    return (v, nil)
}

// DecodeMessage consumes a length-prefixed message from the buffer.
// It does not reset m before unmarshaling.
export function (b: &Buffer).decode_message(m: Message) -> Error {
    let (v, err) = b.decode_raw_bytes(false)
    if err != nil {
        return err
    }
    return unmarshal_merge(v, m)
}

// DecodeGroup consumes a message group from the buffer.
// It assumes that the start group marker has already been consumed and
// consumes all bytes until (and including the end group marker).
// It does not reset m before unmarshaling.
export function (mutable b: &Buffer).decode_group(m: Message) -> Error {
    let (v, n, err) = consume_group(b.buf[b.idx..])
    if err != nil {
        return err
    }
    b.idx += n
    return unmarshal_merge(v, m)
}

// consumeGroup parses b until it finds an end group marker, returning
// the raw bytes of the message (excluding the end group marker) and the
// the total length of the message (including the end group marker).
function consume_group(mutable b: [byte]) -> ([byte], integer, Error) {
    let b0 = b
    let mutable depth = 1
    loop {
        let (_, wtyp, tag_len) = protowire::consume_tag(b)
        if tag_len < 0 {
            return (nil, 0, protowire::parse_error(tag_len))
        }
        b = b[tag_len..]
        let mutable val_len: integer = 0
        when wtyp is {
            protowire::VARINT_TYPE => {
                (_, val_len) = protowire::consume_varint(b)
            }
            protowire::FIXED32_TYPE => {
                (_, val_len) = protowire::consume_fixed32(b)
            }
            protowire::FIXED64_TYPE => {
                (_, val_len) = protowire::consume_fixed64(b)
            }
            protowire::BYTES_TYPE => {
                (_, val_len) = protowire::consume_bytes(b)
            }
            protowire::START_GROUP_TYPE => {
                depth += 1
            }
            protowire::END_GROUP_TYPE => {
                depth -= 1
            }
            _ => {
                return (nil, 0, errors::new("proto: cannot parse reserved wire type"))
            }
        }
        if val_len < 0 {
            return (nil, 0, protowire::parse_error(val_len))
        }
        b = b[val_len..]
        if depth == 0 {
            return (b0[..<b0.length() - b.length() - tag_len], b0.length() - b.length(), nil)
        }
    }
}
