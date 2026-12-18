/*
 *
 * Copyright 2021 Google LLC
 *
 * Licensed under the Apache License, Version 2.0 (the "License");
 * you may not use this file except in compliance with the License.
 * You may obtain a copy of the License at
 *
 *     https://www.apache.org/licenses/LICENSE-2.0
 *
 * Unless required by applicable law or agreed to in writing, software
 * distributed under the License is distributed on an "AS IS" BASIS,
 * WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
 * See the License for the specific language governing permissions and
 * limitations under the License.
 *
 */

// Package record implements the TLS 1.3 record protocol used by the S2A
// transport credentials.

module record

import encoding.binary
import errors
import fmt
import math
import net
import sync
import "github.com/google/s2a-go/internal/proto/common_go_proto" as commonpb
import "github.com/google/s2a-go/internal/record/internal/halfconn"
import "github.com/google/s2a-go/internal/tokenmanager"
import "google.golang.org/grpc/grpclog"
import time

// recordType is the `ContentType` as described in
// https://tools.ietf.org/html/rfc8446#section-5.1.
type RecordType = byte

const ALERT: RecordType = 21
const HANDSHAKE: RecordType = 22
const APPLICATION_DATA: RecordType = 23

// keyUpdateRequest is the `KeyUpdateRequest` as described in
// https://tools.ietf.org/html/rfc8446#section-4.6.3.
type KeyUpdateRequest = byte

const UPDATE_NOT_REQUESTED: KeyUpdateRequest = 0
const UPDATE_REQUESTED: KeyUpdateRequest = 1

// alertDescription is the `AlertDescription` as described in
// https://tools.ietf.org/html/rfc8446#section-6.
type AlertDescription = byte

const CLOSE_NOTIFY: AlertDescription = 0

// sessionTicketState is used to determine whether session tickets have not yet
// been received, are in the process of being received, or have finished
// receiving.
type SessionTicketState = byte

const TICKETS_NOT_YET_RECEIVED: SessionTicketState = 0
const RECEIVING_TICKETS: SessionTicketState = 1
const NOT_RECEIVING_TICKETS: SessionTicketState = 2

// tlsRecordMaxPlaintextSize is the maximum size in bytes of the plaintext
// in a single TLS 1.3 record.
const TLS_RECORD_MAX_PLAINTEXT_SIZE = 16384
// tlsRecordTypeSize is the size in bytes of the TLS 1.3 record type.
const TLS_RECORD_TYPE_SIZE = 1
// tlsTagSize is the size in bytes of the tag of the following three
// ciphersuites: AES-128-GCM-SHA256, AES-256-GCM-SHA384,
// CHACHA20-POLY1305-SHA256.
const TLS_TAG_SIZE = 16
// tlsRecordMaxPayloadSize is the maximum size in bytes of the payload in a
// single TLS 1.3 record. This is the maximum size of the plaintext plus the
// record type byte and 16 bytes of the tag.
const TLS_RECORD_MAX_PAYLOAD_SIZE = TLS_RECORD_MAX_PLAINTEXT_SIZE + TLS_RECORD_TYPE_SIZE + TLS_TAG_SIZE
// tlsRecordHeaderTypeSize is the size in bytes of the TLS 1.3 record
// header type.
const TLS_RECORD_HEADER_TYPE_SIZE = 1
// tlsRecordHeaderLegacyRecordVersionSize is the size in bytes of the TLS
// 1.3 record header legacy record version.
const TLS_RECORD_HEADER_LEGACY_RECORD_VERSION_SIZE = 2
// tlsRecordHeaderPayloadLengthSize is the size in bytes of the TLS 1.3
// record header payload length.
const TLS_RECORD_HEADER_PAYLOAD_LENGTH_SIZE = 2
// tlsRecordHeaderSize is the size in bytes of the TLS 1.3 record header.
const TLS_RECORD_HEADER_SIZE = TLS_RECORD_HEADER_TYPE_SIZE + TLS_RECORD_HEADER_LEGACY_RECORD_VERSION_SIZE + TLS_RECORD_HEADER_PAYLOAD_LENGTH_SIZE
// tlsRecordMaxSize
const TLS_RECORD_MAX_SIZE = TLS_RECORD_MAX_PAYLOAD_SIZE + TLS_RECORD_HEADER_SIZE
// tlsApplicationData is the application data type of the TLS 1.3 record
// header.
const TLS_APPLICATION_DATA = 23
// tlsLegacyRecordVersion is the legacy record version of the TLS record.
const TLS_LEGACY_RECORD_VERSION = 3
// tlsAlertSize is the size in bytes of an alert of TLS 1.3.
const TLS_ALERT_SIZE = 2

// tlsHandshakeNewSessionTicketType is the prefix of a handshake new session
// ticket message of TLS 1.3.
const TLS_HANDSHAKE_NEW_SESSION_TICKET_TYPE = 4
// tlsHandshakeKeyUpdateType is the prefix of a handshake key update message
// of TLS 1.3.
const TLS_HANDSHAKE_KEY_UPDATE_TYPE = 24
// tlsHandshakeMsgTypeSize is the size in bytes of the TLS 1.3 handshake
// message type field.
const TLS_HANDSHAKE_MSG_TYPE_SIZE = 1
// tlsHandshakeLengthSize is the size in bytes of the TLS 1.3 handshake
// message length field.
const TLS_HANDSHAKE_LENGTH_SIZE = 3
// tlsHandshakeKeyUpdateMsgSize is the size in bytes of the TLS 1.3
// handshake key update message.
const TLS_HANDSHAKE_KEY_UPDATE_MSG_SIZE = 1
// tlsHandshakePrefixSize is the size in bytes of the prefix of the TLS 1.3
// handshake message.
const TLS_HANDSHAKE_PREFIX_SIZE = 4
// tlsMaxSessionTicketSize is the maximum size of a NewSessionTicket message
// in TLS 1.3. This is the sum of the max sizes of all the fields in the
// NewSessionTicket struct specified in
// https://tools.ietf.org/html/rfc8446#section-4.6.1.
const TLS_MAX_SESSION_TICKET_SIZE = 131338

// outBufMaxRecords is the maximum number of records that can fit in the
// ourRecordsBuf buffer.
const OUT_BUF_MAX_RECORDS = 16
// outBufMaxSize is the maximum size (in bytes) of the outRecordsBuf buffer.
const OUT_BUF_MAX_SIZE = OUT_BUF_MAX_RECORDS * TLS_RECORD_MAX_SIZE
// maxAllowedTickets is the maximum number of session tickets that are
// allowed. The number of tickets are limited to ensure that the size of the
// ticket queue does not grow indefinitely. S2A also keeps a limit on the
// number of tickets that it caches.
const MAX_ALLOWED_TICKETS = 5

// preConstructedKeyUpdateMsg holds the key update message. This is needed as an
// optimization so that the same message does not need to be constructed every
// time a key update message is sent.
let pre_constructed_key_update_msg = build_key_update_request()

// conn represents a secured TLS connection. It implements the net.Conn
// interface.
struct Conn {
    export Conn: net::Conn,
    in_conn: &halfconn::S2AHalfConnection,
    out_conn: &halfconn::S2AHalfConnection,
    pending_application_data: [byte],
    unused_buf: [byte],
    out_records_buf: [byte],
    next_record: [byte],
    overhead_size: integer,
    read_mutex: sync::Mutex,
    write_mutex: sync::Mutex,
    handshake_buf: [byte],
    ticket_state: SessionTicketState,
    session_tickets: [[byte]],
    ticket_sender: S2aTicketSender,
    call_complete: Channel<boolean>,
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

// ConnParameters holds the parameters used for creating a new conn object.
export struct ConnParameters {
    export net_conn: net::Conn `json:"NetConn" xml:"NetConn,xdefault"`,
    export ciphersuite: commonpb::Ciphersuite `json:"Ciphersuite" xml:"Ciphersuite,xdefault"`,
    export tls_version: commonpb::TLSVersion `json:"TLSVersion" xml:"TLSVersion,xdefault"`,
    export in_traffic_secret: [byte] `json:"InTrafficSecret" xml:"InTrafficSecret,xdefault"`,
    export out_traffic_secret: [byte] `json:"OutTrafficSecret" xml:"OutTrafficSecret,xdefault"`,
    export unused_buf: [byte] `json:"UnusedBuf" xml:"UnusedBuf,xdefault"`,
    export in_sequence: uint64 `json:"InSequence" xml:"InSequence,xdefault"`,
    export out_sequence: uint64 `json:"OutSequence" xml:"OutSequence,xdefault"`,
    export hs_addr: string `json:"HSAddr" xml:"HSAddr,xdefault"`,
    export connection_id: uint64 `json:"ConnectionID" xml:"ConnectionID,xdefault"`,
    export local_identity: &commonpb::Identity `json:"LocalIdentity" xml:"LocalIdentity,xdefault"`,
    export ensure_process_session_tickets: &sync::WaitGroup `json:"EnsureProcessSessionTickets" xml:"EnsureProcessSessionTickets,xdefault"`,
}

// NewConn creates a TLS record protocol that wraps the TCP connection.
export function new_conn(o: &ConnParameters) -> (net::Conn, Error) {
    if o == nil {
        return (nil, errors::new("conn options must not be nil"))
    }
    if o.tls_version != commonpb::TLS_VERSION_TLS1_3 {
        return (nil, errors::new("TLS version must be TLS 1.3"))
    }
    let (in_conn, mutable err) = halfconn::new(o.ciphersuite, o.in_traffic_secret, o.in_sequence)
    if err != nil {
        return (nil, fmt::errorf("failed to create inbound half connection: %v", err))
    }
    let (out_conn, _tmp) = halfconn::new(o.ciphersuite, o.out_traffic_secret, o.out_sequence)
    err = _tmp
    if err != nil {
        return (nil, fmt::errorf("failed to create outbound half connection: %v", err))
    }
    let overhead_size = TLS_RECORD_HEADER_SIZE + TLS_RECORD_TYPE_SIZE + in_conn.tag_size()
    let mutable unused_buf: [byte] = nil
    if o.unused_buf == nil {
        unused_buf = ([byte])::with_capacity((2 * TLS_RECORD_MAX_SIZE) - 1)
    } else {
        unused_buf = ([byte])::with_length(o.unused_buf.length())
        unused_buf.copy_from(o.unused_buf)
    }
    let (token_manager, _tmp_1) = tokenmanager::new_single_token_access_token_manager()
    err = _tmp_1
    if err != nil {
        grpclog::infof("failed to create single token access token manager: %v", err)
    }
    let s2a_conn = &Conn { Conn: o.net_conn, in_conn: in_conn, out_conn: out_conn, unused_buf: unused_buf, out_records_buf: ([byte])::with_length(TLS_RECORD_MAX_SIZE), next_record: unused_buf, overhead_size: overhead_size, ticket_state: TICKETS_NOT_YET_RECEIVED, handshake_buf: ([byte])::with_capacity((TLS_HANDSHAKE_PREFIX_SIZE + TLS_MAX_SESSION_TICKET_SIZE + TLS_RECORD_MAX_PLAINTEXT_SIZE) - 1), ticket_sender: &TicketSender { hs_addr: o.hs_addr, connection_id: o.connection_id, local_identity: o.local_identity, token_manager: token_manager, ensure_process_session_tickets: o.ensure_process_session_tickets }, call_complete: Channel<boolean>::new() }
    return (s2a_conn, nil)
}

// Read reads and decrypts a TLS 1.3 record from the underlying connection, and
// copies any application data received from the peer into b. If the size of the
// payload is greater than len(b), Read retains the remaining bytes in an
// internal buffer, and subsequent calls to Read will read from this buffer
// until it is exhausted. At most 1 TLS record worth of application data is
// written to b for each call to Read.
//
// Note that for the user to efficiently call this method, the user should
// ensure that the buffer b is allocated such that the buffer does not have any
// unused segments. This can be done by calling Read via io.ReadFull, which
// continually calls Read until the specified buffer has been filled. Also note
// that the user should close the connection via Close() if an error is thrown
// by a call to Read.
export function (mutable p: &Conn).read(b: [byte]) -> (integer, Error) {
    let mutable n: integer = 0
    let mutable err: Error = nil
    function() {
        p.read_mutex.lock()
        defer p.read_mutex.unlock()
        if p.pending_application_data.length() == 0 {
            let (record, mutable err_1) = p.read_full_record()
            if err_1 != nil {
                (n, err) = (0, err_1)
                return
            }
            let (header, payload, _tmp) = split_and_validate_header(record)
            err_1 = _tmp
            if err_1 != nil {
                (n, err) = (0, err_1)
                return
            }
            (p.pending_application_data, err_1) = p.in_conn.decrypt(payload[..<0], payload, header)
            if err_1 != nil {
                (n, err) = (0, err_1)
                return
            }
            let (msg_type, _tmp_1) = p.strip_padding_and_type()
            err_1 = _tmp_1
            if err_1 != nil {
                (n, err) = (0, err_1)
                return
            }
            if p.pending_application_data.length() > TLS_RECORD_MAX_PLAINTEXT_SIZE {
                (n, err) = (0, errors::new("plaintext size larger than maximum"))
                return
            }
            when msg_type is {
                APPLICATION_DATA => {
                    if p.handshake_buf.length() > 0 {
                        (n, err) = (0, errors::new("application data received while processing fragmented handshake messages"))
                        return
                    }
                    if p.ticket_state == RECEIVING_TICKETS {
                        p.ticket_state = NOT_RECEIVING_TICKETS
                        grpclog::infof("Sending session tickets to S2A.")
                        p.ticket_sender.send_tickets_to_s2_a(p.session_tickets, p.call_complete)
                    }
                }
                ALERT => {
                    (n, err) = (0, p.handle_alert_message())
                    return
                }
                HANDSHAKE => {
                    {
                        err_1 = p.handle_handshake_message()
                        if err_1 != nil {
                            (n, err) = (0, err_1)
                            return
                        }
                    }
                    (n, err) = (0, nil)
                    return
                }
                _ => {
                    (n, err) = (0, errors::new("unknown record type"))
                    return
                }
            }
        }
        n = b.copy_from(p.pending_application_data)
        p.pending_application_data = p.pending_application_data[n..]
        (n, err) = (n, nil)
        return
    }()
    return (n, err)
}

// Write divides b into segments of size tlsRecordMaxPlaintextSize, builds a
// TLS 1.3 record (of type "application data") from each segment, and sends
// the record to the peer. It returns the number of plaintext bytes that were
// successfully sent to the peer.
export function (p: &Conn).write(b: [byte]) -> (integer, Error) {
    p.write_mutex.lock()
    defer p.write_mutex.unlock()
    return p.write_tls_record(b, TLS_APPLICATION_DATA)
}

// writeTLSRecord divides b into segments of size maxPlaintextBytesPerRecord,
// builds a TLS 1.3 record (of type recordType) from each segment, and sends
// the record to the peer. It returns the number of plaintext bytes that were
// successfully sent to the peer.
function (mutable p: &Conn).write_tls_record(b: [byte], record_type: byte) -> (integer, Error) {
    let mutable err: Error = nil
    _ = err
    if b.length() == 0 {
        let (mutable record_end_index, _, mutable err_1) = p.build_record(b, record_type, 0)
        if err_1 != nil {
            return (0, err_1)
        }
        (_, err_1) = p.Conn.write(p.out_records_buf[..<record_end_index])
        return (0, err_1)
    }
    let num_records = (math::ceil((b.length() as float) / (TLS_RECORD_MAX_PLAINTEXT_SIZE as float)) as integer)
    let mutable total_records_size = b.length() + (num_records * p.overhead_size)
    let mutable partial_b_size = b.length()
    if total_records_size > OUT_BUF_MAX_SIZE {
        total_records_size = OUT_BUF_MAX_SIZE
        partial_b_size = OUT_BUF_MAX_RECORDS * TLS_RECORD_MAX_PLAINTEXT_SIZE
    }
    if p.out_records_buf.length() < total_records_size {
        p.out_records_buf = ([byte])::with_length(total_records_size)
    }
    {
        let mutable b_start = 0
        while b_start < b.length() {
            let mutable b_end = b_start + partial_b_size
            if b_end > b.length() {
                b_end = b.length()
            }
            let mutable partial_b = b[b_start..<b_end]
            let mutable record_end_index_1 = 0
            while partial_b.length() > 0 {
                (record_end_index_1, partial_b, err) = p.build_record(partial_b, record_type, record_end_index_1)
                if err != nil {
                    return (b_start, err)
                }
            }
            let (nn, mutable err_2) = p.Conn.write(p.out_records_buf[..<record_end_index_1])
            if err_2 != nil {
                let number_of_completed_records = (math::floor((nn as float) / (TLS_RECORD_MAX_SIZE as float)) as integer)
                return (b_start + (number_of_completed_records * TLS_RECORD_MAX_PLAINTEXT_SIZE), err_2)
            }
            b_start += partial_b_size
        }
    }
    return (b.length(), nil)
}

// buildRecord builds a TLS 1.3 record of type recordType from plaintext,
// and writes the record to outRecordsBuf at recordStartIndex. The record will
// have at most tlsRecordMaxPlaintextSize bytes of payload. It returns the
// index of outRecordsBuf where the current record ends, as well as any
// remaining plaintext bytes.
function (p: &Conn).build_record(plaintext: [byte], record_type: byte, mutable record_start_index: integer) -> (integer, [byte], Error) {
    let mutable remaining_plaintext: [byte] = nil
    _ = remaining_plaintext
    let mutable err: Error = nil
    _ = err
    let mutable data_len = plaintext.length()
    if data_len > TLS_RECORD_MAX_PLAINTEXT_SIZE {
        data_len = TLS_RECORD_MAX_PLAINTEXT_SIZE
    }
    remaining_plaintext = plaintext[data_len..]
    let mutable new_record_buf = p.out_records_buf[record_start_index..]
    new_record_buf[TLS_RECORD_HEADER_SIZE..].copy_from(plaintext[..<data_len])
    new_record_buf[TLS_RECORD_HEADER_SIZE + data_len] = record_type
    let payload = new_record_buf[TLS_RECORD_HEADER_SIZE..<TLS_RECORD_HEADER_SIZE + data_len + 1]
    new_record_buf[0] = TLS_APPLICATION_DATA
    new_record_buf[1] = TLS_LEGACY_RECORD_VERSION
    new_record_buf[2] = TLS_LEGACY_RECORD_VERSION
    binary::big_endian.put_uint16(new_record_buf[3..], ((payload.length() + TLS_TAG_SIZE) as uint16))
    let header = new_record_buf[..<TLS_RECORD_HEADER_SIZE]
    let (encrypted_payload, _tmp) = p.out_conn.encrypt(new_record_buf[TLS_RECORD_HEADER_SIZE..][..<0], payload, header)
    err = _tmp
    if err != nil {
        return (0, plaintext, err)
    }
    record_start_index += header.length() + encrypted_payload.length()
    return (record_start_index, remaining_plaintext, nil)
}

export function (p: &Conn).close() -> Error {
    p.read_mutex.lock()
    defer p.read_mutex.unlock()
    p.write_mutex.lock()
    defer p.write_mutex.unlock()
    if p.ticket_state == NOT_RECEIVING_TICKETS {
        p.call_complete.receive()
        grpclog::infof("Safe to close the connection because sending tickets to S2A is (already) complete.")
    }
    return p.Conn.close()
}

// stripPaddingAndType strips the padding by zeros and record type from
// p.pendingApplicationData and returns the record type. Note that
// p.pendingApplicationData should be of the form:
// [application data] + [record type byte] + [trailing zeros]
function (mutable p: &Conn).strip_padding_and_type() -> (RecordType, Error) {
    if p.pending_application_data.length() == 0 {
        return (0, errors::new("application data had length 0"))
    }
    let mutable i = p.pending_application_data.length() - 1
    while i > 0 {
        if p.pending_application_data[i] != 0 {
            break
        }
        i -= 1
    }
    let rt = (p.pending_application_data[i] as RecordType)
    p.pending_application_data = p.pending_application_data[..<i]
    return (rt, nil)
}

// readFullRecord reads from the wire until a record is completed and returns
// the full record.
function (mutable p: &Conn).read_full_record() -> ([byte], Error) {
    let mutable full_record: [byte] = nil
    _ = full_record
    let mutable err: Error = nil
    _ = err
    (full_record, p.next_record, err) = parse_read_buffer(p.next_record, TLS_RECORD_MAX_PAYLOAD_SIZE)
    if err != nil {
        return (nil, err)
    }
    if full_record.length() == 0 {
        p.unused_buf.copy_from(p.next_record)
        p.unused_buf = p.unused_buf[..<p.next_record.length()]
        p.next_record = p.unused_buf
    }
    while full_record.length() == 0 {
        if p.unused_buf.length() == p.unused_buf.capacity() {
            let tmp = ([byte])::with_length_and_capacity(p.unused_buf.length(), p.unused_buf.capacity() + TLS_RECORD_MAX_SIZE)
            tmp.copy_from(p.unused_buf)
            p.unused_buf = tmp
        }
        let (n, mutable err_1) = p.Conn.read(p.unused_buf[p.unused_buf.length()..<min(p.unused_buf.capacity(), p.unused_buf.length() + TLS_RECORD_MAX_SIZE)])
        if err_1 != nil {
            return (nil, err_1)
        }
        p.unused_buf = p.unused_buf[..<p.unused_buf.length() + n]
        (full_record, p.next_record, err_1) = parse_read_buffer(p.unused_buf, TLS_RECORD_MAX_PAYLOAD_SIZE)
        if err_1 != nil {
            return (nil, err_1)
        }
    }
    return (full_record, nil)
}

// parseReadBuffer parses the provided buffer and returns a full record and any
// remaining bytes in that buffer. If the record is incomplete, nil is returned
// for the first return value and the given byte buffer is returned for the
// second return value. The length of the payload specified by the header should
// not be greater than maxLen, otherwise an error is returned. Note that this
// function does not allocate or copy any buffers.
function parse_read_buffer(b: [byte], max_len: uint16) -> ([byte], [byte], Error) {
    if b.length() < TLS_RECORD_HEADER_SIZE {
        return (nil, b, nil)
    }
    let msg_len_field = b[TLS_RECORD_HEADER_TYPE_SIZE + TLS_RECORD_HEADER_LEGACY_RECORD_VERSION_SIZE..<TLS_RECORD_HEADER_SIZE]
    let length = binary::big_endian.uint16(msg_len_field)
    if length > max_len {
        return (nil, nil, fmt::errorf("record length larger than the limit %d", max_len))
    }
    if b.length() < ((length as integer) + TLS_RECORD_HEADER_SIZE) {
        return (nil, b, nil)
    }
    return (b[..<TLS_RECORD_HEADER_SIZE + length], b[TLS_RECORD_HEADER_SIZE + length..], nil)
}

// splitAndValidateHeader splits the header from the payload in the TLS 1.3
// record and returns them. Note that the header is checked for validity, and an
// error is returned when an invalid header is parsed. Also note that this
// function does not allocate or copy any buffers.
function split_and_validate_header(record: [byte]) -> ([byte], [byte], Error) {
    let mutable header: [byte] = nil
    _ = header
    let mutable payload: [byte] = nil
    _ = payload
    if record.length() < TLS_RECORD_HEADER_SIZE {
        return (nil, nil, fmt::errorf("record was smaller than the header size"))
    }
    header = record[..<TLS_RECORD_HEADER_SIZE]
    payload = record[TLS_RECORD_HEADER_SIZE..]
    if header[0] != TLS_APPLICATION_DATA {
        return (nil, nil, fmt::errorf("incorrect type in the header"))
    }
    if (header[1] != 0x03) or (header[2] != 0x03) {
        return (nil, nil, fmt::errorf("incorrect legacy record version in the header"))
    }
    return (header, payload, nil)
}

// handleAlertMessage handles an alert message.
function (mutable p: &Conn).handle_alert_message() -> Error {
    if p.pending_application_data.length() != TLS_ALERT_SIZE {
        return errors::new("invalid alert message size")
    }
    let alert_type = p.pending_application_data[1]
    p.pending_application_data = p.pending_application_data[..<0]
    if alert_type == (CLOSE_NOTIFY as byte) {
        return errors::new("received a close notify alert")
    }
    return fmt::errorf("received an unrecognized alert type: %v", alert_type)
}

// parseHandshakeHeader parses a handshake message from the handshake buffer.
// It returns the message type, the message length, the message, the raw message
// that includes the type and length bytes and a flag indicating whether the
// handshake message has been fully parsed. i.e. whether the entire handshake
// message was in the handshake buffer.
function (mutable p: &Conn).parse_handshake_msg() -> (byte, uint32, [byte], [byte], boolean) {
    let mutable msg_type: byte = 0
    _ = msg_type
    let mutable msg_len: uint32 = 0
    _ = msg_len
    let mutable msg: [byte] = nil
    _ = msg
    let mutable raw_msg: [byte] = nil
    _ = raw_msg
    if p.handshake_buf.length() < TLS_HANDSHAKE_PREFIX_SIZE {
        return (0, 0, nil, nil, false)
    }
    msg_type = p.handshake_buf[0]
    msg_len = big_endian_int24(p.handshake_buf[TLS_HANDSHAKE_MSG_TYPE_SIZE..<TLS_HANDSHAKE_MSG_TYPE_SIZE + TLS_HANDSHAKE_LENGTH_SIZE])
    if msg_len > ((p.handshake_buf.length() - TLS_HANDSHAKE_PREFIX_SIZE) as uint32) {
        return (0, 0, nil, nil, false)
    }
    msg = p.handshake_buf[TLS_HANDSHAKE_PREFIX_SIZE..<TLS_HANDSHAKE_PREFIX_SIZE + msg_len]
    raw_msg = p.handshake_buf[..<TLS_HANDSHAKE_MSG_TYPE_SIZE + TLS_HANDSHAKE_LENGTH_SIZE + msg_len]
    p.handshake_buf = p.handshake_buf[TLS_HANDSHAKE_PREFIX_SIZE + msg_len..]
    return (msg_type, msg_len, msg, raw_msg, true)
}

// handleHandshakeMessage handles a handshake message. Note that the first
// complete handshake message from the handshake buffer is removed, if it
// exists.
function (mutable p: &Conn).handle_handshake_message() -> Error {
    p.handshake_buf = p.handshake_buf.extend(p.pending_application_data)
    p.pending_application_data = p.pending_application_data[..<0]
    while p.handshake_buf.length() > 0 {
        let (handshake_msg_type, msg_len, msg, raw_msg, ok) = p.parse_handshake_msg()
        if not ok {
            break
        }
        when handshake_msg_type is {
            TLS_HANDSHAKE_KEY_UPDATE_TYPE => {
                if msg_len != TLS_HANDSHAKE_KEY_UPDATE_MSG_SIZE {
                    return errors::new("invalid handshake key update message length")
                }
                if p.handshake_buf.length() != 0 {
                    return errors::new("key update message must be the last message of a handshake record")
                }
                {
                    let err = p.handle_key_update_msg(msg)
                    if err != nil {
                        return err
                    }
                }
            }
            TLS_HANDSHAKE_NEW_SESSION_TICKET_TYPE => {
                if p.ticket_state == NOT_RECEIVING_TICKETS {
                    continue
                }
                if p.ticket_state == TICKETS_NOT_YET_RECEIVED {
                    p.ticket_state = RECEIVING_TICKETS
                }
                p.session_tickets = p.session_tickets.appending(raw_msg)
                if p.session_tickets.length() == MAX_ALLOWED_TICKETS {
                    p.ticket_state = NOT_RECEIVING_TICKETS
                    grpclog::infof("Sending session tickets to S2A.")
                    p.ticket_sender.send_tickets_to_s2_a(p.session_tickets, p.call_complete)
                }
            }
            _ => {
                return errors::new("unknown handshake message type")
            }
        }
    }
    return nil
}

function build_key_update_request() -> [byte] {
    let mutable b = ([byte])::with_length(TLS_HANDSHAKE_PREFIX_SIZE + TLS_HANDSHAKE_KEY_UPDATE_MSG_SIZE)
    b[0] = TLS_HANDSHAKE_KEY_UPDATE_TYPE
    b[1] = 0
    b[2] = 0
    b[3] = TLS_HANDSHAKE_KEY_UPDATE_MSG_SIZE
    b[4] = (UPDATE_NOT_REQUESTED as byte)
    return b
}

// handleKeyUpdateMsg handles a key update message.
function (p: &Conn).handle_key_update_msg(msg: [byte]) -> Error {
    let key_update_request = msg[0]
    if (key_update_request != (UPDATE_NOT_REQUESTED as byte)) and (key_update_request != (UPDATE_REQUESTED as byte)) {
        return errors::new("invalid handshake key update message")
    }
    {
        let mutable err = p.in_conn.update_key()
        if err != nil {
            return err
        }
    }
    if key_update_request == (UPDATE_REQUESTED as byte) {
        p.write_mutex.lock()
        defer p.write_mutex.unlock()
        let (n, mutable err_1) = p.write_tls_record(pre_constructed_key_update_msg, (HANDSHAKE as byte))
        if err_1 != nil {
            return err_1
        }
        if n != (TLS_HANDSHAKE_PREFIX_SIZE + TLS_HANDSHAKE_KEY_UPDATE_MSG_SIZE) {
            return errors::new("key update request message wrote less bytes than expected")
        }
        {
            err_1 = p.out_conn.update_key()
            if err_1 != nil {
                return err_1
            }
        }
    }
    return nil
}

// bidEndianInt24 converts the given byte buffer of at least size 3 and
// outputs the resulting 24 bit integer as a uint32. This is needed because
// TLS 1.3 requires 3 byte integers, and the binary.BigEndian package does
// not provide a way to transform a byte buffer into a 3 byte integer.
function big_endian_int24(b: [byte]) -> uint32 {
    _ = b[2]
    return (b[2] as uint32) | ((b[1] as uint32) << 8) | ((b[0] as uint32) << 16)
}

function min(a: integer, b: integer) -> integer {
    if a < b {
        return a
    }
    return b
}
