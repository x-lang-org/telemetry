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

// Package conn contains an implementation of a secure channel created by gRPC
// handshakers.

module conn

import encoding.binary
import fmt
import math
import net
import "google.golang.org/grpc/credentials/alts/internal" as core
import "google.golang.org/grpc/internal/mem" as imem
import "google.golang.org/grpc/internal/transport/readyreader"
import "google.golang.org/grpc/mem"
import time

// ALTSRecordCrypto is the interface for gRPC ALTS record protocol.
export interface ALTSRecordCrypto {
    function encrypt(dst: [byte], plaintext: [byte]) -> ([byte], Error)
    function encryption_overhead() -> integer
    function decrypt(dst: [byte], ciphertext: [byte]) -> ([byte], Error)
}

// ALTSRecordFunc is a function type for factory functions that create
// ALTSRecordCrypto instances.
export type ALTSRecordFunc = (s: core::Side, key_data: [byte]) -> (ALTSRecordCrypto, Error)

// MsgLenFieldSize is the byte size of the frame length field of a
// framed message.
export const MSG_LEN_FIELD_SIZE = 4
// The byte size of the message type field of a framed message.
const MSG_TYPE_FIELD_SIZE = 4
// The bytes size limit for a ALTS record message.
const ALTS_RECORD_LENGTH_LIMIT = 1024 * 1024
// The default bytes size of a ALTS record message.
const ALTS_RECORD_DEFAULT_LENGTH = 4 * 1024
// Message type value included in ALTS record framing.
const ALTS_RECORD_MSG_TYPE = (0x06 as uint32)
// The maximum write buffer size, which can hold multiple ALTS frames.
const ALTS_WRITE_BUFFER_MAX_SIZE = 512 * 1024
// The initial buffer used to read from the network.
// It includes an additional 512 Bytes to hold two 16KiB records plus
// small framing overheads.
const ALTS_READ_BUFFER_INITIAL_SIZE = (32 * 1024) + 512

let mutable protocols = ({string: ALTSRecordFunc})::new()
let mutable write_buf_pool: &imem::BinaryTieredBufferPool
// readBufPool pools buffers of at least `altsReadBufferInitialSize` size.
// Since the read buffer size is slightly larger than 32KB, using a regular
// BinaryTieredBufferPool results in allocating buffers of almost double the
// required length.
let read_buf_pool = imem::new_dirty_simple_pool()
// Compile-time check to ensure conn implements ReadyReader.
let _: readyreader::Reader = &Conn {}

function init() {
    let (pool, err) = imem::new_dirty_binary_tiered_buffer_pool(8, 12, 14, 15, 16, 17, 19)
    if err != nil {
        panic(fmt::sprintf("Failed to create write buffer pool: %v", err))
    }
    write_buf_pool = pool
}

// RegisterProtocol register a ALTS record encryption protocol.
export function register_protocol(protocol: string, f: ALTSRecordFunc) -> Error {
    {
        let (_, ok) = protocols[protocol]
        if ok {
            return fmt::errorf("protocol %v is already registered", protocol)
        }
    }
    protocols[protocol] = f
    return nil
}

// conn represents a secured connection. It implements the net.Conn interface.
struct Conn {
    export Conn: net::Conn,
    reader: readyreader::Reader,
    crypto: ALTSRecordCrypto,
    buf: [byte],
    payload_length_limit: integer,
    protected_handle: &[byte],
    next_frame: [byte],
    overhead: integer,
    const_pool: ConstBufferPool,
}

export function (recv_target: Conn).close() -> Error {
    return recv_target.Conn.close()
}

export function (recv_target: Conn).local_addr() -> net::Addr {
    return recv_target.Conn.local_addr()
}

export function (recv_target: Conn).remote_addr() -> net::Addr {
    return recv_target.Conn.remote_addr()
}

export function (recv_target: Conn).set_deadline(t: time::Time) -> Error {
    return recv_target.Conn.set_deadline(t)
}

export function (recv_target: Conn).set_read_deadline(t: time::Time) -> Error {
    return recv_target.Conn.set_read_deadline(t)
}

export function (recv_target: Conn).set_write_deadline(t: time::Time) -> Error {
    return recv_target.Conn.set_write_deadline(t)
}

// NewConn creates a new secure channel instance given the other party role and
// handshaking result.
export function new_conn(c: net::Conn, side: core::Side, record_protocol: string, key: [byte], protected: [byte]) -> (net::Conn, Error) {
    return new_conn_with_max_frame_size(c, side, record_protocol, key, protected, 0)
}

// NewConnWithMaxFrameSize creates a new secure channel instance given the
// other party role, handshaking result, and negotiated maximum frame size.
export function new_conn_with_max_frame_size(c: net::Conn, side: core::Side, record_protocol: string, key: [byte], protected: [byte], negotiated_max_frame_size: integer) -> (net::Conn, Error) {
    let new_crypto = protocols[record_protocol]
    if new_crypto == nil {
        return (nil, fmt::errorf("negotiated unknown next_protocol %q", record_protocol))
    }
    let (crypto, err) = new_crypto(side, key)
    if err != nil {
        return (nil, fmt::errorf("protocol %q: %v", record_protocol, err))
    }
    let overhead = MSG_LEN_FIELD_SIZE + MSG_TYPE_FIELD_SIZE + crypto.encryption_overhead()
    let max_record_len = max(ALTS_RECORD_DEFAULT_LENGTH, negotiated_max_frame_size)
    let payload_length_limit = max_record_len - overhead
    let protected_handle = read_buf_pool.get(max(ALTS_READ_BUFFER_INITIAL_SIZE, protected.length()))
    let mutable protected_buf = *protected_handle
    protected_buf.copy_from(protected)
    protected_buf = protected_buf[..<protected.length()]
    let alts_conn = &Conn { Conn: c, reader: readyreader::new(c), crypto: crypto, payload_length_limit: payload_length_limit, protected_handle: protected_handle, next_frame: protected_buf, overhead: overhead }
    return (alts_conn, nil)
}

struct ConstBufferPool {
    buffer: [byte],
}

export function (p: &ConstBufferPool).get(_: integer) -> &[byte] {
    return &p.buffer
}

export function (p: &ConstBufferPool).put(_: &[byte]) {
}

// Read reads and decrypts a frame from the underlying connection, and copies the
// decrypted payload into b. If the size of the payload is greater than len(b),
// Read retains the remaining bytes in an internal buffer, and subsequent calls
// to Read will read from this buffer until it is exhausted.
export function (mutable p: &Conn).read(b: [byte]) -> (integer, Error) {
    let mutable n: integer = 0
    _ = n
    let mutable err: Error = nil
    _ = err
    p.const_pool.buffer = b
    (_, n, err) = p.read_on_ready(b.length(), &p.const_pool)
    return (n, err)
}

export function (mutable p: &Conn).read_on_ready(buf_size: integer, pool: mem::BufferPool) -> (&[byte], integer, Error) {
    if p.buf.length() == 0 {
        let mutable framed_msg: [byte] = nil
        let mutable protected: [byte] = nil
        if p.protected_handle != nil {
            protected = *p.protected_handle
            protected = protected[..<protected.capacity()]
        }
        let mutable err: Error = nil
        (framed_msg, p.next_frame, err) = parse_framed_msg(p.next_frame, ALTS_RECORD_LENGTH_LIMIT)
        if err != nil {
            return (nil, 0, err)
        }
        if framed_msg.length() == 0 {
            protected.copy_from(p.next_frame)
            protected = protected[..<p.next_frame.length()]
            p.next_frame = protected
        }
        while framed_msg.length() == 0 {
            if (p.protected_handle != nil) and (protected.length() == protected.capacity()) {
                let (length, did_parse) = parse_message_length(protected)
                if not did_parse {
                    panic(fmt::sprintf("protected buffer length shorter than expected: %d vs %d", protected.length(), MSG_LEN_FIELD_SIZE))
                }
                let old_protected_buf = protected
                let old_buf_handle = p.protected_handle
                let required_capacity = (length as integer) + MSG_LEN_FIELD_SIZE
                p.protected_handle = read_buf_pool.get(required_capacity)
                protected = *p.protected_handle
                protected.copy_from(old_protected_buf)
                protected = protected[..<old_protected_buf.length()]
                read_buf_pool.put(old_buf_handle)
            }
            if p.protected_handle == nil {
                let (new_buf, n_read, mutable err_1) = p.reader.read_on_ready(ALTS_READ_BUFFER_INITIAL_SIZE, read_buf_pool)
                if err_1 != nil {
                    return (nil, 0, err_1)
                }
                p.protected_handle = new_buf
                protected = (*new_buf)[..<n_read]
            } else {
                let (n_read_1, mutable err_2) = p.Conn.read(protected[protected.length()..<protected.capacity()])
                if err_2 != nil {
                    return (nil, 0, err_2)
                }
                protected = protected[..<protected.length() + n_read_1]
            }
            (framed_msg, p.next_frame, err) = parse_framed_msg(protected, ALTS_RECORD_LENGTH_LIMIT)
            if err != nil {
                return (nil, 0, err)
            }
        }
        let msg = framed_msg[MSG_LEN_FIELD_SIZE..]
        if msg.length() < MSG_TYPE_FIELD_SIZE {
            return (nil, 0, fmt::errorf("received frame with size %v which is shorter than message type field size %v", msg.length(), MSG_TYPE_FIELD_SIZE))
        }
        let msg_type = binary::little_endian.uint32(msg[..<MSG_TYPE_FIELD_SIZE])
        if (msg_type & 0xff) != ALTS_RECORD_MSG_TYPE {
            return (nil, 0, fmt::errorf("received frame with incorrect message type %v, expected lower byte %v", msg_type, ALTS_RECORD_MSG_TYPE))
        }
        let ciphertext = msg[MSG_TYPE_FIELD_SIZE..]
        if buf_size >= ciphertext.length() {
            let allocated_buf = pool.get(buf_size)
            let (dec, mutable err_3) = p.crypto.decrypt((*allocated_buf)[..<0], ciphertext)
            if err_3 != nil {
                pool.put(allocated_buf)
                return (nil, 0, err_3)
            }
            p.drop_protected_if_emtpy()
            return (allocated_buf, dec.length(), nil)
        }
        (p.buf, err) = p.crypto.decrypt(ciphertext[..<0], ciphertext)
        if err != nil {
            return (nil, 0, err)
        }
    }
    let allocated_buf_1 = pool.get(buf_size)
    let n = (*allocated_buf_1).copy_from(p.buf)
    p.buf = p.buf[n..]
    p.drop_protected_if_emtpy()
    return (allocated_buf_1, n, nil)
}

function (mutable p: &Conn).drop_protected_if_emtpy() {
    if (p.buf.length() > 0) or (p.next_frame.length() > 0) {
        return
    }
    p.next_frame = nil
    p.buf = nil
    if p.protected_handle != nil {
        read_buf_pool.put(p.protected_handle)
        p.protected_handle = nil
    }
}

// Write encrypts, frames, and writes bytes from b to the underlying connection.
export function (p: &Conn).write(b: [byte]) -> (integer, Error) {
    let mutable n: integer = 0
    let mutable err: Error = nil
    function() {
        n = b.length()
        let num_of_frames = (math::ceil((b.length() as float) / (p.payload_length_limit as float)) as integer)
        let mutable size = b.length() + (num_of_frames * p.overhead)
        let mutable partial_b_size = b.length()
        if size > ALTS_WRITE_BUFFER_MAX_SIZE {
            size = ALTS_WRITE_BUFFER_MAX_SIZE
            let frame_len = p.payload_length_limit + p.overhead
            let num_of_frames_in_max_write_buf = ALTS_WRITE_BUFFER_MAX_SIZE / frame_len
            partial_b_size = num_of_frames_in_max_write_buf * p.payload_length_limit
        }
        let buf_handle = write_buf_pool.get(size)
        defer write_buf_pool.put(buf_handle)
        let write_buf = *buf_handle
        {
            let mutable partial_b_start = 0
            while partial_b_start < b.length() {
                let partial_b_end = min(partial_b_start + partial_b_size, b.length())
                let mutable partial_b = b[partial_b_start..<partial_b_end]
                let mutable write_buf_index = 0
                while partial_b.length() > 0 {
                    let payload_len = min(partial_b.length(), p.payload_length_limit)
                    let buf = partial_b[..<payload_len]
                    partial_b = partial_b[payload_len..]
                    let mutable msg = write_buf[write_buf_index + MSG_LEN_FIELD_SIZE..]
                    binary::little_endian.put_uint32(msg, ALTS_RECORD_MSG_TYPE)
                    (msg, err) = p.crypto.encrypt(msg[..<MSG_TYPE_FIELD_SIZE], buf)
                    if err != nil {
                        (n, err) = (n, err)
                        return
                    }
                    binary::little_endian.put_uint32(write_buf[write_buf_index..], (msg.length() as uint32))
                    write_buf_index += buf.length() + p.overhead
                }
                let (nn, mutable err_1) = p.Conn.write(write_buf[..<write_buf_index])
                if err_1 != nil {
                    let num_of_written_frames = (math::floor((nn as float) / ((p.payload_length_limit + p.overhead) as float)) as integer)
                    (n, err) = (partial_b_start + (num_of_written_frames * p.payload_length_limit), err_1)
                    return
                }
                partial_b_start += partial_b_size
            }
        }
        (n, err) = (n, nil)
        return
    }()
    return (n, err)
}
