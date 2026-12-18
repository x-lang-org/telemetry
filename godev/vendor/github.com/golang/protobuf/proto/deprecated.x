// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module proto

import encoding.json
import errors
import fmt
import strconv
import "google.golang.org/protobuf/proto" as proto_v2

// Deprecated: No longer returned.
export let err_nil = errors::new("proto: Marshal called with nil")
// Deprecated: No longer returned.
export let err_too_large = errors::new("proto: message encodes to over 2 GB")
// Deprecated: No longer returned.
export let err_internal_bad_wire_type = errors::new("proto: internal error: bad wiretype for oneof")

// Deprecated: Do not use.
export struct Stats {
    export emalloc: uint64 `json:"Emalloc" xml:"Emalloc,xdefault"`,
    export dmalloc: uint64 `json:"Dmalloc" xml:"Dmalloc,xdefault"`,
    export encode: uint64 `json:"Encode" xml:"Encode,xdefault"`,
    export decode: uint64 `json:"Decode" xml:"Decode,xdefault"`,
    export chit: uint64 `json:"Chit" xml:"Chit,xdefault"`,
    export cmiss: uint64 `json:"Cmiss" xml:"Cmiss,xdefault"`,
    export size: uint64 `json:"Size" xml:"Size,xdefault"`,
}

// Deprecated: Do not use.
export function get_stats() -> Stats {
    return Stats {}
}

// Deprecated: Do not use.
export function marshal_message_set(_: any) -> ([byte], Error) {
    return (nil, errors::new("proto: not implemented"))
}

// Deprecated: Do not use.
export function unmarshal_message_set(_: [byte], _: any) -> Error {
    return errors::new("proto: not implemented")
}

// Deprecated: Do not use.
export function marshal_message_set_json(_: any) -> ([byte], Error) {
    return (nil, errors::new("proto: not implemented"))
}

// Deprecated: Do not use.
export function unmarshal_message_set_json(_: [byte], _: any) -> Error {
    return errors::new("proto: not implemented")
}

// Deprecated: Do not use.
export function register_message_set_type(_: Message, _: int32, _: string) {
}

// Deprecated: Do not use.
export function enum_name(m: {int32: string}, v: int32) -> string {
    let (s, ok) = m[v]
    if ok {
        return s
    }
    return strconv::itoa((v as integer))
}

// Deprecated: Do not use.
export function unmarshal_json_enum(m: {string: int32}, data: [byte], enum_name_1: string) -> (int32, Error) {
    if data[0] == '"' {
        let repr: string = ""
        {
            let err = json::unmarshal(data, &repr)
            if err != nil {
                return (-1, err)
            }
        }
        let (val, ok) = m[repr]
        if not ok {
            return (0, fmt::errorf("unrecognized enum %s value %q", enum_name_1, repr))
        }
        return (val, nil)
    }
    let val_1: int32 = 0
    {
        let err_1 = json::unmarshal(data, &val_1)
        if err_1 != nil {
            return (0, fmt::errorf("cannot unmarshal %#q into enum %s", data, enum_name_1))
        }
    }
    return (val_1, nil)
}

// Deprecated: Do not use; this type existed for intenal-use only.
export struct InternalMessageInfo {
}

// Deprecated: Do not use; this method existed for intenal-use only.
export function (self_recv: &InternalMessageInfo).discard_unknown(m: Message) {
    discard_unknown(m)
}

// Deprecated: Do not use; this method existed for intenal-use only.
export function (self_recv: &InternalMessageInfo).marshal(b: [byte], m: Message, deterministic: boolean) -> ([byte], Error) {
    return proto_v2::MarshalOptions { deterministic: deterministic }.marshal_append(b, message_v2(m))
}

// Deprecated: Do not use; this method existed for intenal-use only.
export function (self_recv: &InternalMessageInfo).merge(dst: Message, src: Message) {
    proto_v2::merge(message_v2(dst), message_v2(src))
}

// Deprecated: Do not use; this method existed for intenal-use only.
export function (self_recv: &InternalMessageInfo).size(m: Message) -> integer {
    return proto_v2::size(message_v2(m))
}

// Deprecated: Do not use; this method existed for intenal-use only.
export function (self_recv: &InternalMessageInfo).unmarshal(m: Message, b: [byte]) -> Error {
    return proto_v2::UnmarshalOptions { merge: true }.unmarshal(b, message_v2(m))
}
