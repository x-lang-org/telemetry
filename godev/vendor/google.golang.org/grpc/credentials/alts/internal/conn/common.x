/*
 *
 * Copyright 2018 gRPC authors.
 *
 * Licensed under the Apache License, Version 2.0 (the "License");
 * you may not use this file except in compliance with the License.
 * You may obtain a copy of the License at
 *
 *     http://www.apache.org/licenses/LICENSE-2.0
 *
 * Unless required by applicable law or agreed to in writing, software
 * distributed under the License is distributed on an "AS IS" BASIS,
 * WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
 * See the License for the specific language governing permissions and
 * limitations under the License.
 *
 */

module conn

import encoding.binary
import errors
import fmt

// GcmTagSize is the GCM tag size is the difference in length between
// plaintext and ciphertext. From crypto/cipher/gcm.go in Go crypto
// library.
export const GCM_TAG_SIZE = 16

// ErrAuth occurs on authentication failure.
export let err_auth = errors::new("message authentication failed")

// SliceForAppend takes a slice and a requested number of bytes. It returns a
// slice with the contents of the given slice followed by that many bytes and a
// second slice that aliases into it and contains only the extra bytes. If the
// original slice has sufficient capacity then no allocation is performed.
export function slice_for_append(in: [byte], n: integer) -> ([byte], [byte]) {
    let mutable head: [byte] = nil
    _ = head
    let mutable tail: [byte] = nil
    _ = tail
    {
        let total = in.length() + n
        if in.capacity() >= total {
            head = in[..<total]
        } else {
            head = ([byte])::with_length(total)
            head.copy_from(in)
        }
    }
    tail = head[in.length()..]
    return (head, tail)
}

// ParseFramedMsg parse the provided buffer and returns a frame of the format
// msgLength+msg and any remaining bytes in that buffer.
export function parse_framed_msg(b: [byte], max_len: uint32) -> ([byte], [byte], Error) {
    let (length, sufficient_bytes) = parse_message_length(b)
    if not sufficient_bytes {
        return (nil, b, nil)
    }
    if length > max_len {
        return (nil, nil, fmt::errorf("received the frame length %d larger than the limit %d", length, max_len))
    }
    if b.length() < ((length as integer) + 4) {
        return (nil, b, nil)
    }
    return (b[..<MSG_LEN_FIELD_SIZE + length], b[MSG_LEN_FIELD_SIZE + length..], nil)
}

// parseMessageLength returns the message length based on frame header. It also
// returns a boolean indicating if the buffer contains sufficient bytes to parse
// the length header. If there are insufficient bytes, (0, false) is returned.
function parse_message_length(b: [byte]) -> (uint32, boolean) {
    if b.length() < MSG_LEN_FIELD_SIZE {
        return (0, false)
    }
    let msg_len_field = b[..<MSG_LEN_FIELD_SIZE]
    return (binary::little_endian.uint32(msg_len_field), true)
}
