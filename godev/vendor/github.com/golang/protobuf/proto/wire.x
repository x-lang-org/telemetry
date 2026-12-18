// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module proto

import "google.golang.org/protobuf/proto" as proto_v2
import "google.golang.org/protobuf/runtime/protoiface"

// Size returns the size in bytes of the wire-format encoding of m.
export function size(m: Message) -> integer {
    if m == nil {
        return 0
    }
    let mi = message_v2(m)
    return proto_v2::size(mi)
}

// Marshal returns the wire-format encoding of m.
export function marshal(m: Message) -> ([byte], Error) {
    let (mutable b, err) = marshal_append(nil, m, false)
    if b == nil {
        b = zero_bytes
    }
    return (b, err)
}

let zero_bytes = ([byte])::with_capacity(0)

function marshal_append(buf: [byte], m: Message, deterministic: boolean) -> ([byte], Error) {
    if m == nil {
        return (nil, err_nil)
    }
    let mi = message_v2(m)
    let (nbuf, err) = proto_v2::MarshalOptions { deterministic: deterministic, allow_partial: true }.marshal_append(buf, mi)
    if err != nil {
        return (buf, err)
    }
    if buf.length() == nbuf.length() {
        if not mi.proto_reflect().is_valid() {
            return (buf, err_nil)
        }
    }
    return (nbuf, check_required_not_set(mi))
}

// Unmarshal parses a wire-format message in b and places the decoded results in m.
//
// Unmarshal resets m before starting to unmarshal, so any existing data in m is always
// removed. Use UnmarshalMerge to preserve and append to existing data.
export function unmarshal(b: [byte], m: Message) -> Error {
    m.reset()
    return unmarshal_merge(b, m)
}

// UnmarshalMerge parses a wire-format message in b and places the decoded results in m.
export function unmarshal_merge(b: [byte], m: Message) -> Error {
    let mi = message_v2(m)
    let (out, err) = proto_v2::UnmarshalOptions { allow_partial: true, merge: true }.unmarshal_state(protoiface::UnmarshalInput { buf: b, message: mi.proto_reflect() })
    if err != nil {
        return err
    }
    if (out.flags & protoiface::UNMARSHAL_INITIALIZED) > 0 {
        return nil
    }
    return check_required_not_set(mi)
}
