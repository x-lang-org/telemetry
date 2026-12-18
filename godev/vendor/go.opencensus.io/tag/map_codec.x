// Copyright 2017, OpenCensus Authors
//
// Licensed under the Apache License, Version 2.0 (the "License");
// you may not use this file except in compliance with the License.
// You may obtain a copy of the License at
//
//     http://www.apache.org/licenses/LICENSE-2.0
//
// Unless required by applicable law or agreed to in writing, software
// distributed under the License is distributed on an "AS IS" BASIS,
// WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
// See the License for the specific language governing permissions and
// limitations under the License.
//

module tag

import encoding.binary
import fmt

// KeyType defines the types of keys allowed. Currently only keyTypeString is
// supported.
type KeyType = byte

const KEY_TYPE_STRING: KeyType = 0
const KEY_TYPE_INT64: KeyType = 1
const KEY_TYPE_TRUE: KeyType = 2
const KEY_TYPE_FALSE: KeyType = 3
const TAGS_VERSION_ID = (0 as byte)

struct EncoderGRPC {
    buf: [byte],
    write_idx: integer,
    read_idx: integer,
}

// writeKeyString writes the fieldID '0' followed by the key string and value
// string.
function (eg: &EncoderGRPC).write_tag_string(k: string, v: string) {
    eg.write_byte((KEY_TYPE_STRING as byte))
    eg.write_string_with_varint_len(k)
    eg.write_string_with_varint_len(v)
}

function (eg: &EncoderGRPC).write_tag_uint64(k: string, i: uint64) {
    eg.write_byte((KEY_TYPE_INT64 as byte))
    eg.write_string_with_varint_len(k)
    eg.write_uint64(i)
}

function (eg: &EncoderGRPC).write_tag_true(k: string) {
    eg.write_byte((KEY_TYPE_TRUE as byte))
    eg.write_string_with_varint_len(k)
}

function (eg: &EncoderGRPC).write_tag_false(k: string) {
    eg.write_byte((KEY_TYPE_FALSE as byte))
    eg.write_string_with_varint_len(k)
}

function (mutable eg: &EncoderGRPC).write_bytes_with_varint_len(bytes: [byte]) {
    let length = bytes.length()
    eg.grow_if_required(binary::MAX_VARINT_LEN64 + length)
    eg.write_idx += binary::put_uvarint(eg.buf[eg.write_idx..], (length as uint64))
    eg.buf[eg.write_idx..].copy_from(bytes)
    eg.write_idx += length
}

function (mutable eg: &EncoderGRPC).write_string_with_varint_len(s: string) {
    let length = s.length()
    eg.grow_if_required(binary::MAX_VARINT_LEN64 + length)
    eg.write_idx += binary::put_uvarint(eg.buf[eg.write_idx..], (length as uint64))
    eg.buf[eg.write_idx..].copy_from(s)
    eg.write_idx += length
}

function (mutable eg: &EncoderGRPC).write_byte(v: byte) {
    eg.grow_if_required(1)
    eg.buf[eg.write_idx] = v
    eg.write_idx += 1
}

function (mutable eg: &EncoderGRPC).write_uint32(i: uint32) {
    eg.grow_if_required(4)
    binary::little_endian.put_uint32(eg.buf[eg.write_idx..], i)
    eg.write_idx += 4
}

function (mutable eg: &EncoderGRPC).write_uint64(i: uint64) {
    eg.grow_if_required(8)
    binary::little_endian.put_uint64(eg.buf[eg.write_idx..], i)
    eg.write_idx += 8
}

function (mutable eg: &EncoderGRPC).read_byte() -> byte {
    let b = eg.buf[eg.read_idx]
    eg.read_idx += 1
    return b
}

function (mutable eg: &EncoderGRPC).read_uint32() -> uint32 {
    let i = binary::little_endian.uint32(eg.buf[eg.read_idx..])
    eg.read_idx += 4
    return i
}

function (mutable eg: &EncoderGRPC).read_uint64() -> uint64 {
    let i = binary::little_endian.uint64(eg.buf[eg.read_idx..])
    eg.read_idx += 8
    return i
}

function (mutable eg: &EncoderGRPC).read_bytes_with_varint_len() -> ([byte], Error) {
    if eg.read_ended() {
        return (nil, fmt::errorf("unexpected end while readBytesWithVarintLen '%x' starting at idx '%v'", eg.buf, eg.read_idx))
    }
    let (length, mutable value_start) = binary::uvarint(eg.buf[eg.read_idx..])
    if value_start <= 0 {
        return (nil, fmt::errorf("unexpected end while readBytesWithVarintLen '%x' starting at idx '%v'", eg.buf, eg.read_idx))
    }
    value_start += eg.read_idx
    let value_end = value_start + (length as integer)
    if value_end > eg.buf.length() {
        return (nil, fmt::errorf("malformed encoding: length:%v, upper:%v, maxLength:%v", length, value_end, eg.buf.length()))
    }
    eg.read_idx = value_end
    return (eg.buf[value_start..<value_end], nil)
}

function (eg: &EncoderGRPC).read_string_with_varint_len() -> (string, Error) {
    let (bytes, err) = eg.read_bytes_with_varint_len()
    if err != nil {
        return ("", err)
    }
    return ((bytes as string), nil)
}

function (mutable eg: &EncoderGRPC).grow_if_required(expected: integer) {
    if (eg.buf.length() - eg.write_idx) < expected {
        let tmp = ([byte])::with_length((2 * (eg.buf.length() + 1)) + expected)
        tmp.copy_from(eg.buf)
        eg.buf = tmp
    }
}

function (eg: &EncoderGRPC).read_ended() -> boolean {
    return eg.read_idx >= eg.buf.length()
}

function (eg: &EncoderGRPC).bytes() -> [byte] {
    return eg.buf[..<eg.write_idx]
}

// Encode encodes the tag map into a []byte. It is useful to propagate
// the tag maps on wire in binary format.
export function encode(m: &Map) -> [byte] {
    if m == nil {
        return nil
    }
    let eg = &EncoderGRPC { buf: ([byte])::with_length(m.m.length()) }
    eg.write_byte(TAGS_VERSION_ID)
    for (k, v) in m.m {
        if v.m.ttl.ttl == VALUE_TTL_UNLIMITED_PROPAGATION {
            eg.write_byte((KEY_TYPE_STRING as byte))
            eg.write_string_with_varint_len(k.name_field)
            eg.write_bytes_with_varint_len((v.value as [byte]))
        }
    }
    return eg.bytes()
}

// Decode decodes the given []byte into a tag map.
export function decode(bytes: [byte]) -> (&Map, Error) {
    let ts = new_map()
    let err = decode_each(bytes, ts.upsert)
    if err != nil {
        return (nil, err)
    }
    return (ts, nil)
}

// DecodeEach decodes the given serialized tag map, calling handler for each
// tag key and value decoded.
export function decode_each(bytes: [byte], fn: (key: Key, val: string, md: Metadatas) -> unit) -> Error {
    let eg = &EncoderGRPC { buf: bytes }
    if eg.buf.length() == 0 {
        return nil
    }
    let version = eg.read_byte()
    if version > TAGS_VERSION_ID {
        return fmt::errorf("cannot decode: unsupported version: %q; supports only up to: %q", version, TAGS_VERSION_ID)
    }
    while not eg.read_ended() {
        let typ = (eg.read_byte() as KeyType)
        if typ != KEY_TYPE_STRING {
            return fmt::errorf("cannot decode: invalid key type: %q", typ)
        }
        let (k, mutable err) = eg.read_bytes_with_varint_len()
        if err != nil {
            return err
        }
        let (v, _tmp) = eg.read_bytes_with_varint_len()
        err = _tmp
        if err != nil {
            return err
        }
        let (key, _tmp_1) = new_key((k as string))
        err = _tmp_1
        if err != nil {
            return err
        }
        let val = (v as string)
        if not check_value(val) {
            return err_invalid_value
        }
        fn(key, val, create_metadatas(with_ttl(ttl_unlimited_propagation)))
        if err != nil {
            return err
        }
    }
    return nil
}
