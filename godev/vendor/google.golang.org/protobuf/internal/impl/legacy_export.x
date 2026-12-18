// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module impl

import encoding.binary
import encoding.json
import hash.crc32
import math
import reflect
import "google.golang.org/protobuf/internal/errors"
import "google.golang.org/protobuf/reflect/protoreflect"
import "google.golang.org/protobuf/runtime/protoiface"

// LegacyEnumName returns the name of enums used in legacy code.
export function (self_recv: Export).legacy_enum_name(ed: protoreflect::EnumDescriptor) -> string {
    return legacy_enum_name(ed)
}

// LegacyMessageTypeOf returns the protoreflect.MessageType for m,
// with name used as the message name if necessary.
export function (self_recv: Export).legacy_message_type_of(m: protoiface::MessageV1, name: protoreflect::FullName) -> protoreflect::MessageType {
    {
        let mv = (Export {}).proto_message_v2_of_1(m)
        if mv != nil {
            return mv.proto_reflect().type()
        }
    }
    return legacy_load_message_type(reflect::type_of(m), name)
}

// UnmarshalJSONEnum unmarshals an enum from a JSON-encoded input.
// The input can either be a string representing the enum value by name,
// or a number representing the enum number itself.
export function (self_recv: Export).unmarshal_json_enum(ed: protoreflect::EnumDescriptor, b: [byte]) -> (protoreflect::EnumNumber, Error) {
    if b[0] == '"' {
        let name: protoreflect::Name = ""
        {
            let err = json::unmarshal(b, &name)
            if err != nil {
                return (0, errors::new("invalid input for enum %v: %s", ed.full_name(), b))
            }
        }
        let ev = ed.values().by_name(name)
        if ev == nil {
            return (0, errors::new("invalid value for enum %v: %s", ed.full_name(), name))
        }
        return (ev.number(), nil)
    } else {
        let num: protoreflect::EnumNumber = 0
        {
            let err_1 = json::unmarshal(b, &num)
            if err_1 != nil {
                return (0, errors::new("invalid input for enum %v: %s", ed.full_name(), b))
            }
        }
        return (num, nil)
    }
}

// CompressGZIP compresses the input as a GZIP-encoded file.
// The current implementation does no compression.
export function (self_recv: Export).compress_gzip(mutable in: [byte]) -> [byte] {
    let mutable out: [byte] = nil
    _ = out
    let gzip_header = ([byte; 10]) { 0x1f, 0x8b, 0x08, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0xff }
    let mutable block_header: [byte; 5] = ([byte; 5])::zero()
    const MAX_BLOCK_SIZE = math::MAX_UINT16
    let num_blocks = 1 + (in.length() / MAX_BLOCK_SIZE)
    let gzip_footer: [byte; 8] = ([byte; 8])::zero()
    binary::little_endian.put_uint32(gzip_footer[0..<4], crc32::checksum_ieee(in))
    binary::little_endian.put_uint32(gzip_footer[4..<8], (in.length() as uint32))
    out = ([byte])::with_capacity(gzip_header.length() + (block_header.length() * num_blocks) + in.length() + gzip_footer.length())
    out = out.extend(gzip_header[..])
    while block_header[0] == 0 {
        let mutable block_size = MAX_BLOCK_SIZE
        if block_size > in.length() {
            block_header[0] = 0x01
            block_size = in.length()
        }
        binary::little_endian.put_uint16(block_header[1..<3], (block_size as uint16))
        binary::little_endian.put_uint16(block_header[3..<5], ~(block_size as uint16))
        out = out.extend(block_header[..])
        out = out.extend(in[..<block_size])
        in = in[block_size..]
    }
    out = out.extend(gzip_footer[..])
    return out
}
