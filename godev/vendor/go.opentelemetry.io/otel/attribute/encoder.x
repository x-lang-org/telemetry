// Copyright The OpenTelemetry Authors
// SPDX-License-Identifier: Apache-2.0

module attribute

import bytes
import sync
import sync.atomic

export interface Encoder {
    function encode(iterator: Iterator) -> string
    function id() -> EncoderID
}
// EncoderID is used to identify distinct Encoder
// implementations, for caching encoded results.
export struct EncoderID {
    value: uint64,
}
// defaultAttrEncoder uses a sync.Pool of buffers to reduce the number of
// allocations used in encoding attributes. This implementation encodes a
// comma-separated list of key=value, with '/'-escaping of '=', ',', and
// '\'.
struct DefaultAttrEncoder {
    pool: sync::Pool,
}

// escapeChar is used to ensure uniqueness of the attribute encoding where
// keys or values contain either '=' or ','.  Since there is no parser needed
// for this encoding and its only requirement is to be unique, this choice is
// arbitrary.  Users will see these in some exporters (e.g., stdout), so the
// backslash ('\') is used as a conventional choice.
const ESCAPE_CHAR = '\\'

let _: Encoder = &DefaultAttrEncoder {}
// encoderIDCounter is for generating IDs for other attribute encoders.
let mutable encoder_id_counter: atomic::Uint64
let mutable default_encoder_once: sync::Once
let default_encoder_id = new_encoder_id()
let mutable default_encoder_instance: &DefaultAttrEncoder

// NewEncoderID returns a unique attribute encoder ID. It should be called
// once per each type of attribute encoder. Preferably in init() or in var
// definition.
export function new_encoder_id() -> EncoderID {
    return EncoderID { value: encoder_id_counter.add(1) }
}

// DefaultEncoder returns an attribute encoder that encodes attributes in such
// a way that each escaped attribute's key is followed by an equal sign and
// then by an escaped attribute's value. All key-value pairs are separated by
// a comma.
//
// Escaping is done by prepending a backslash before either a backslash, equal
// sign or a comma.
export function default_encoder() -> Encoder {
    default_encoder_once.do(function() {
        default_encoder_instance = &DefaultAttrEncoder { pool: sync::Pool { new: function() -> any {
            return &bytes::Buffer {}
        } } }
    })
    return default_encoder_instance
}

// Encode is a part of an implementation of the AttributeEncoder interface.
export function (d: &DefaultAttrEncoder).encode(iter: Iterator) -> string {
    let buf = assert_as<&bytes::Buffer>(d.pool.get())
    defer d.pool.put(buf)
    buf.reset()
    while iter.next() {
        let (i, key_value) = iter.indexed_attribute()
        if i > 0 {
            _ = buf.write_byte(',')
        }
        copy_and_escape(buf, (key_value.key as string))
        _ = buf.write_byte('=')
        if key_value.value.type() == STRING {
            copy_and_escape(buf, key_value.value.as_string())
        } else {
            (_, _) = buf.write_string(key_value.value.emit())
        }
    }
    return buf.string()
}

// ID is a part of an implementation of the AttributeEncoder interface.
export function (self_recv: &DefaultAttrEncoder).id() -> EncoderID {
    return default_encoder_id
}

// copyAndEscape escapes `=`, `,` and its own escape character (`\`),
// making the default encoding unique.
function copy_and_escape(buf: &bytes::Buffer, val: string) {
    for ch in val {
        when ch is {
            '=' | ',' | ESCAPE_CHAR => {
                _ = buf.write_byte(ESCAPE_CHAR)
            }
        }
        (_, _) = buf.write_rune(ch)
    }
}

// Valid reports whether this encoder ID was allocated by
// [NewEncoderID]. Invalid encoder IDs will not be cached.
export function (id: EncoderID).valid() -> boolean {
    return id.value != 0
}
