// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Package messageset encodes and decodes the obsolete MessageSet wire format.

module messageset

import math
import "google.golang.org/protobuf/encoding/protowire"
import "google.golang.org/protobuf/internal/errors"
import "google.golang.org/protobuf/reflect/protoreflect"

// The MessageSet wire format is equivalent to a message defined as follows,
// where each Item defines an extension field with a field number of 'type_id'
// and content of 'message'. MessageSet extensions must be non-repeated message
// fields.
//
//	message MessageSet {
//		repeated group Item = 1 {
//			required int32 type_id = 2;
//			required string message = 3;
//		}
//	}
export const FIELD_ITEM = (1 as protowire::Number)
export const FIELD_TYPE_ID = (2 as protowire::Number)
export const FIELD_MESSAGE = (3 as protowire::Number)

// ExtensionName is the field name for extensions of MessageSet.
//
// A valid MessageSet extension must be of the form:
//
//	message MyMessage {
//		extend proto2.bridge.MessageSet {
//			optional MyMessage message_set_extension = 1234;
//		}
//		...
//	}
export const EXTENSION_NAME = "message_set_extension"

// IsMessageSet returns whether the message uses the MessageSet wire format.
export function is_message_set(md: protoreflect::MessageDescriptor) -> boolean {
    let (xmd, ok) = try_as<interface { function is_message_set() -> boolean }>(md)
    return ok and xmd.is_message_set()
}

// IsMessageSetExtension reports this field properly extends a MessageSet.
export function is_message_set_extension(fd: protoreflect::FieldDescriptor) -> boolean {
    when {
        (fd.name() != EXTENSION_NAME) => {
            return false
        }
        not is_message_set(fd.containing_message()) => {
            return false
        }
        (fd.full_name().parent() != fd.message().full_name()) => {
            return false
        }
    }
    return true
}

// SizeField returns the size of a MessageSet item field containing an extension
// with the given field number, not counting the contents of the message subfield.
export function size_field(num: protowire::Number) -> integer {
    return (2 * protowire::size_tag(FIELD_ITEM)) + protowire::size_tag(FIELD_TYPE_ID) + protowire::size_varint((num as uint64))
}

// Unmarshal parses a MessageSet.
//
// It calls fn with the type ID and value of each item in the MessageSet.
// Unknown fields are discarded.
//
// If wantLen is true, the item values include the varint length prefix.
// This is ugly, but simplifies the fast-path decoder in internal/impl.
export function unmarshal(mutable b: [byte], want_len: boolean, fn: (type_id: protowire::Number, value: [byte]) -> Error) -> Error {
    while b.length() > 0 {
        let (num, wtyp, mutable n) = protowire::consume_tag(b)
        if n < 0 {
            return protowire::parse_error(n)
        }
        b = b[n..]
        if (num != FIELD_ITEM) or (wtyp != protowire::START_GROUP_TYPE) {
            let mutable n_1 = protowire::consume_field_value(num, wtyp, b)
            if n_1 < 0 {
                return protowire::parse_error(n_1)
            }
            b = b[n_1..]
            continue
        }
        let (type_id, value, _tmp, err) = consume_field_value(b, want_len)
        n = _tmp
        if err != nil {
            return err
        }
        b = b[n..]
        if type_id == 0 {
            continue
        }
        {
            let err_1 = fn(type_id, value)
            if err_1 != nil {
                return err_1
            }
        }
    }
    return nil
}

// ConsumeFieldValue parses b as a MessageSet item field value until and including
// the trailing end group marker. It assumes the start group tag has already been parsed.
// It returns the contents of the type_id and message subfields and the total
// item length.
//
// If wantLen is true, the returned message value includes the length prefix.
export function consume_field_value(mutable b: [byte], want_len: boolean) -> (protowire::Number, [byte], integer, Error) {
    let mutable typeid: protowire::Number = 0
    _ = typeid
    let mutable message: [byte] = nil
    _ = message
    let ilen = b.length()
    loop {
        let (num, wtyp, n_1) = protowire::consume_tag(b)
        if n_1 < 0 {
            return (0, nil, 0, protowire::parse_error(n_1))
        }
        b = b[n_1..]
        when {
            ((num == FIELD_ITEM) and (wtyp == protowire::END_GROUP_TYPE)) => {
                if want_len and (message.length() == 0) {
                    message = protowire::append_varint(message, 0)
                }
                return (typeid, message, ilen - b.length(), nil)
            }
            ((num == FIELD_TYPE_ID) and (wtyp == protowire::VARINT_TYPE)) => {
                let (v, n_2) = protowire::consume_varint(b)
                if n_2 < 0 {
                    return (0, nil, 0, protowire::parse_error(n_2))
                }
                b = b[n_2..]
                if (v < 1) or (v > math::MAX_INT32) {
                    return (0, nil, 0, errors::new("invalid type_id in message set"))
                }
                typeid = (v as protowire::Number)
            }
            ((num == FIELD_MESSAGE) and (wtyp == protowire::BYTES_TYPE)) => {
                let (m, n_3) = protowire::consume_bytes(b)
                if n_3 < 0 {
                    return (0, nil, 0, protowire::parse_error(n_3))
                }
                if message == nil {
                    if want_len {
                        message = b[..<n_3].with_max_capacity(n_3)
                    } else {
                        message = m[..<m.length()].with_max_capacity(m.length())
                    }
                } else {
                    if want_len {
                        let (_, nn) = protowire::consume_varint(message)
                        let m0 = message[nn..]
                        message = nil
                        message = protowire::append_varint(message, ((m0.length() + m.length()) as uint64))
                        message = message.extend(m0)
                        message = message.extend(m)
                    } else {
                        message = message.extend(m)
                    }
                }
                b = b[n_3..]
            }
            _ => {
                let n_4 = protowire::consume_field_value(num, wtyp, b)
                if n_4 < 0 {
                    return (0, nil, 0, protowire::parse_error(n_4))
                }
                b = b[n_4..]
            }
        }
    }
}

// AppendFieldStart appends the start of a MessageSet item field containing
// an extension with the given number. The caller must add the message
// subfield (including the tag).
export function append_field_start(mutable b: [byte], num: protowire::Number) -> [byte] {
    b = protowire::append_tag(b, FIELD_ITEM, protowire::START_GROUP_TYPE)
    b = protowire::append_tag(b, FIELD_TYPE_ID, protowire::VARINT_TYPE)
    b = protowire::append_varint(b, (num as uint64))
    return b
}

// AppendFieldEnd appends the trailing end group marker for a MessageSet item field.
export function append_field_end(b: [byte]) -> [byte] {
    return protowire::append_tag(b, FIELD_ITEM, protowire::END_GROUP_TYPE)
}

// SizeUnknown returns the size of an unknown fields section in MessageSet format.
//
// See AppendUnknown.
export function size_unknown(mutable unknown: [byte]) -> integer {
    let mutable size: integer = 0
    _ = size
    while unknown.length() > 0 {
        let (num, typ, mutable n) = protowire::consume_tag(unknown)
        if (n < 0) or (typ != protowire::BYTES_TYPE) {
            return 0
        }
        unknown = unknown[n..]
        (_, n) = protowire::consume_bytes(unknown)
        if n < 0 {
            return 0
        }
        unknown = unknown[n..]
        size += size_field(num) + protowire::size_tag(FIELD_MESSAGE) + n
    }
    return size
}

// AppendUnknown appends unknown fields to b in MessageSet format.
//
// For historic reasons, unresolved items in a MessageSet are stored in a
// message's unknown fields section in non-MessageSet format. That is, an
// unknown item with typeID T and value V appears in the unknown fields as
// a field with number T and value V.
//
// This function converts the unknown fields back into MessageSet form.
export function append_unknown(mutable b: [byte], mutable unknown: [byte]) -> ([byte], Error) {
    while unknown.length() > 0 {
        let (num, typ, mutable n) = protowire::consume_tag(unknown)
        if (n < 0) or (typ != protowire::BYTES_TYPE) {
            return (nil, errors::new("invalid data in message set unknown fields"))
        }
        unknown = unknown[n..]
        (_, n) = protowire::consume_bytes(unknown)
        if n < 0 {
            return (nil, errors::new("invalid data in message set unknown fields"))
        }
        b = append_field_start(b, num)
        b = protowire::append_tag(b, FIELD_MESSAGE, protowire::BYTES_TYPE)
        b = b.extend(unknown[..<n])
        b = append_field_end(b)
        unknown = unknown[n..]
    }
    return (b, nil)
}
