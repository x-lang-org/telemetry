/*
 *
 * Copyright 2014 gRPC authors.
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

module transport

import bufio
import encoding.base64
import errors
import fmt
import io
import math
import net.http
import net.url
import strconv
import strings
import sync
import time
import unicode.utf8
import "golang.org/x/net/http2"
import "golang.org/x/net/http2/hpack"
import "google.golang.org/grpc/codes"
import "google.golang.org/grpc/internal/envconfig"
import "google.golang.org/grpc/internal/mem" as imem
import "google.golang.org/grpc/internal/transport/readyreader"
import "google.golang.org/grpc/mem"

// http2MaxFrameLen specifies the max length of a HTTP2 frame.
const HTTP2_MAX_FRAME_LEN = 16384
// https://httpwg.org/specs/rfc7540.html#SettingValues
const HTTP2_INIT_HEADER_TABLE_SIZE = 4096

let client_preface = (http2::CLIENT_PREFACE as [byte])
let http2_err_conv_tab = ({http2::ErrCode: codes::Code}) { http2::ERR_CODE_NO: codes::INTERNAL, http2::ERR_CODE_PROTOCOL: codes::INTERNAL, http2::ERR_CODE_INTERNAL: codes::INTERNAL, http2::ERR_CODE_FLOW_CONTROL: codes::RESOURCE_EXHAUSTED, http2::ERR_CODE_SETTINGS_TIMEOUT: codes::INTERNAL, http2::ERR_CODE_STREAM_CLOSED: codes::INTERNAL, http2::ERR_CODE_FRAME_SIZE: codes::INTERNAL, http2::ERR_CODE_REFUSED_STREAM: codes::UNAVAILABLE, http2::ERR_CODE_CANCEL: codes::CANCELED, http2::ERR_CODE_COMPRESSION: codes::INTERNAL, http2::ERR_CODE_CONNECT: codes::INTERNAL, http2::ERR_CODE_ENHANCE_YOUR_CALM: codes::RESOURCE_EXHAUSTED, http2::ERR_CODE_INADEQUATE_SECURITY: codes::PERMISSION_DENIED, http2::ERR_CODE_HTTP11_REQUIRED: codes::INTERNAL }
// HTTPStatusConvTab is the HTTP status code to gRPC error code conversion table.
export let http_status_conv_tab = ({integer: codes::Code}) { http::STATUS_BAD_REQUEST: codes::INTERNAL, http::STATUS_UNAUTHORIZED: codes::UNAUTHENTICATED, http::STATUS_FORBIDDEN: codes::PERMISSION_DENIED, http::STATUS_NOT_FOUND: codes::UNIMPLEMENTED, http::STATUS_TOO_MANY_REQUESTS: codes::UNAVAILABLE, http::STATUS_BAD_GATEWAY: codes::UNAVAILABLE, http::STATUS_SERVICE_UNAVAILABLE: codes::UNAVAILABLE, http::STATUS_GATEWAY_TIMEOUT: codes::UNAVAILABLE }

let grpc_status_details_bin_header = "grpc-status-details-bin"

// isReservedHeader checks whether hdr belongs to HTTP2 headers
// reserved by gRPC protocol. Any other headers are classified as the
// user-specified metadata.
function is_reserved_header(hdr: string) -> boolean {
    if (hdr != "") and (hdr[0] == ':') {
        return true
    }
    when hdr is {
        "content-type" | "user-agent" | "grpc-message-type" | "grpc-encoding" | "grpc-message" | "grpc-status" | "grpc-timeout" | "te" => {
            return true
        }
        _ => {
            return false
        }
    }
}

// isWhitelistedHeader checks whether hdr should be propagated into metadata
// visible to users, even though it is classified as "reserved", above.
function is_whitelisted_header(hdr: string) -> boolean {
    when hdr is {
        ":authority" | "user-agent" => {
            return true
        }
        _ => {
            return false
        }
    }
}

const BIN_HDR_SUFFIX = "-bin"

function encode_bin_header(v: [byte]) -> string {
    return base64::raw_std_encoding.encode_to_string(v)
}

function decode_bin_header(v: string) -> ([byte], Error) {
    if (v.length() % 4) == 0 {
        return base64::std_encoding.decode_string(v)
    }
    return base64::raw_std_encoding.decode_string(v)
}

function encode_metadata_header(k: string, v: string) -> string {
    if strings::has_suffix(k, BIN_HDR_SUFFIX) {
        return encode_bin_header((v as ([byte])))
    }
    return v
}

function decode_metadata_header(k: string, v: string) -> (string, Error) {
    if strings::has_suffix(k, BIN_HDR_SUFFIX) {
        let (b, err) = decode_bin_header(v)
        return ((b as string), err)
    }
    return (v, nil)
}

type TimeoutUnit = uint8

const HOUR: TimeoutUnit = 'H'
const MINUTE: TimeoutUnit = 'M'
const SECOND: TimeoutUnit = 'S'
const MILLISECOND: TimeoutUnit = 'm'
const MICROSECOND: TimeoutUnit = 'u'
const NANOSECOND: TimeoutUnit = 'n'

function timeout_unit_to_duration(u: TimeoutUnit) -> (time::Duration, boolean) {
    when u is {
        HOUR => {
            return (time::HOUR, true)
        }
        MINUTE => {
            return (time::MINUTE, true)
        }
        SECOND => {
            return (time::SECOND, true)
        }
        MILLISECOND => {
            return (time::MILLISECOND, true)
        }
        MICROSECOND => {
            return (time::MICROSECOND, true)
        }
        NANOSECOND => {
            return (time::NANOSECOND, true)
        }
        _ => {
        }
    }
    return (0, false)
}

function decode_timeout(s: string) -> (time::Duration, Error) {
    let size = s.length()
    if size < 2 {
        return (0, fmt::errorf("transport: timeout string is too short: %q", s))
    }
    if size > 9 {
        return (0, fmt::errorf("transport: timeout string is too long: %q", s))
    }
    let unit = (s[size - 1] as TimeoutUnit)
    let (d, ok) = timeout_unit_to_duration(unit)
    if not ok {
        return (0, fmt::errorf("transport: timeout unit is not recognized: %q", s))
    }
    let (t, err) = strconv::parse_uint(s[..<size - 1], 10, 64)
    if err != nil {
        return (0, err)
    }
    const MAX_HOURS = math::MAX_INT64 / (time::HOUR as uint64)
    if (d == time::HOUR) and (t > MAX_HOURS) {
        return ((math::MAX_INT64 as time::Duration), nil)
    }
    return (d * (t as time::Duration), nil)
}

const SPACE_BYTE = ' '
const TILDE_BYTE = '~'
const PERCENT_BYTE = '%'

// encodeGrpcMessage is used to encode status code in header field
// "grpc-message". It does percent encoding and also replaces invalid utf-8
// characters with Unicode replacement character.
//
// It checks to see if each individual byte in msg is an allowable byte, and
// then either percent encoding or passing it through. When percent encoding,
// the byte is converted into hexadecimal notation with a '%' prepended.
function encode_grpc_message(msg: string) -> string {
    if msg == "" {
        return ""
    }
    let len_msg = msg.length()
    {
        let mutable i = 0
        while i < len_msg {
            let c = msg[i]
            if not ((c >= SPACE_BYTE) and (c <= TILDE_BYTE) and (c != PERCENT_BYTE)) {
                return encode_grpc_message_unchecked(msg)
            }
            i += 1
        }
    }
    return msg
}

function encode_grpc_message_unchecked(mutable msg: string) -> string {
    let sb: strings::Builder = strings::Builder {}
    while msg.length() > 0 {
        let (r, size) = utf8::decode_rune_in_string(msg)
        for b in ((r as string) as [byte]) {
            if size > 1 {
                fmt::fprintf(&sb, "%%%02X", b)
                continue
            }
            if (b >= SPACE_BYTE) and (b <= TILDE_BYTE) and (b != PERCENT_BYTE) {
                sb.write_byte(b)
            } else {
                fmt::fprintf(&sb, "%%%02X", b)
            }
        }
        msg = msg[size..]
    }
    return sb.string()
}

// decodeGrpcMessage decodes the msg encoded by encodeGrpcMessage.
function decode_grpc_message(msg: string) -> string {
    if msg == "" {
        return ""
    }
    let len_msg = msg.length()
    {
        let mutable i = 0
        while i < len_msg {
            if (msg[i] == PERCENT_BYTE) and ((i + 2) < len_msg) {
                return decode_grpc_message_unchecked(msg)
            }
            i += 1
        }
    }
    return msg
}

function decode_grpc_message_unchecked(msg: string) -> string {
    let sb: strings::Builder = strings::Builder {}
    let len_msg = msg.length()
    {
        let mutable i = 0
        while i < len_msg {
            let c = msg[i]
            if (c == PERCENT_BYTE) and ((i + 2) < len_msg) {
                let (parsed, err) = strconv::parse_uint(msg[i + 1..<i + 3], 16, 8)
                if err != nil {
                    sb.write_byte(c)
                } else {
                    sb.write_byte((parsed as byte))
                    i += 2
                }
            } else {
                sb.write_byte(c)
            }
            i += 1
        }
    }
    return sb.string()
}

struct BufWriter {
    pool: &imem::SimpleBufferPool,
    buf_handle: &[byte],
    offset: integer,
    batch_size: integer,
    conn: io::Writer,
    err: Error,
}

// unsharedBufWriter keeps the unshared slice header in the writer allocation.
struct UnsharedBufWriter {
    private BufWriter,
    buf: [byte],
}

function new_buf_writer(conn: io::Writer, batch_size: integer, pool: &imem::SimpleBufferPool) -> &BufWriter {
    if (pool == nil) and (batch_size > 0) {
        let mutable w = &UnsharedBufWriter { BufWriter: BufWriter { batch_size: batch_size, conn: conn }, buf: ([byte])::with_length(batch_size) }
        w.buf_handle = &w.buf
        return &w.BufWriter
    }
    return &BufWriter { batch_size: batch_size, conn: conn, pool: pool }
}

export function (mutable w: &BufWriter).write(mutable b: [byte]) -> (integer, Error) {
    if w.err != nil {
        return (0, w.err)
    }
    if w.batch_size == 0 {
        let (n, err) = w.conn.write(b)
        return (n, to_io_error(err))
    }
    if w.buf_handle == nil {
        w.buf_handle = w.pool.get(w.batch_size)
    }
    let buf = *w.buf_handle
    let mutable written = 0
    while b.length() > 0 {
        let copied = buf[w.offset..].copy_from(b)
        b = b[copied..]
        written += copied
        w.offset += copied
        if w.offset < w.batch_size {
            continue
        }
        {
            let err_1 = w.flush_keep_buffer()
            if err_1 != nil {
                return (written, err_1)
            }
        }
    }
    return (written, nil)
}

export function (w: &BufWriter).flush() -> Error {
    let err = w.flush_keep_buffer()
    w.release_buffer()
    return err
}

function (mutable w: &BufWriter).release_buffer() {
    if (w.pool != nil) and (w.buf_handle != nil) {
        w.pool.put(w.buf_handle)
        w.buf_handle = nil
    }
}

function (mutable w: &BufWriter).flush_keep_buffer() -> Error {
    if w.err != nil {
        return w.err
    }
    if w.offset == 0 {
        return nil
    }
    let buf = *w.buf_handle
    (_, w.err) = w.conn.write(buf[..<w.offset])
    w.err = to_io_error(w.err)
    w.offset = 0
    if w.err != nil {
        w.release_buffer()
    }
    return w.err
}

struct IoError {
    private Error,
}

export function (i: IoError).unwrap() -> Error {
    return i.Error
}

function is_io_error(err: Error) -> boolean {
    return errors::as(err, &IoError {})
}

function to_io_error(err: Error) -> Error {
    if err == nil {
        return nil
    }
    return IoError { Error: err }
}

struct ParsedDataFrame {
    export http2::FrameHeader,
    data: mem::Buffer,
}

export function (df: &ParsedDataFrame).stream_ended() -> boolean {
    return df.FrameHeader.flags.has(http2::FLAG_DATA_END_STREAM)
}

struct Framer {
    writer: &BufWriter,
    fr: &http2::Framer,
    header_buf: [byte],
    reader: io::Reader,
    data_frame: ParsedDataFrame,
    pool: mem::BufferPool,
    err_detail: Error,
}

let mutable io_buffer_pool_map = ({integer: &imem::SimpleBufferPool})::new()

let mutable io_buffer_mutex: sync::Mutex

function buffered_reader(r: io::Reader, buf_size: integer) -> io::Reader {
    if buf_size <= 0 {
        return r
    }
    if envconfig::enable_http_framer_read_buffer_pooling {
        {
            let rr = readyreader::new_non_blocking(r)
            if rr != nil {
                let read_pool = io_buffer_pool(buf_size)
                return readyreader::new_buffered(rr, buf_size, read_pool)
            }
        }
    }
    return bufio::new_reader_size(r, buf_size)
}

function new_framer(conn: io::ReadWriter, mutable write_buffer_size: integer, read_buffer_size: integer, shared_write_buffer: boolean, max_header_list_size: uint32, mem_pool: mem::BufferPool) -> &Framer {
    if write_buffer_size < 0 {
        write_buffer_size = 0
    }
    let r = buffered_reader(conn, read_buffer_size)
    let mutable write_pool: &imem::SimpleBufferPool = nil
    if shared_write_buffer {
        write_pool = io_buffer_pool(write_buffer_size)
    }
    let w = new_buf_writer(conn, write_buffer_size, write_pool)
    let mutable f = &Framer { writer: w, fr: http2::new_framer(w, r), reader: r, pool: mem_pool }
    f.fr.set_max_read_frame_size(HTTP2_MAX_FRAME_LEN)
    f.fr.set_reuse_frames()
    f.fr.max_header_list_size = max_header_list_size
    f.fr.read_meta_headers = hpack::new_decoder(HTTP2_INIT_HEADER_TABLE_SIZE, nil)
    return f
}

// writeData writes a DATA frame.
//
// It is the caller's responsibility not to violate the maximum frame size.
function (mutable f: &Framer).write_data(stream_id: uint32, end_stream: boolean, data: [[byte]]) -> Error {
    let mutable flags: http2::Flags = 0
    if end_stream {
        flags = http2::FLAG_DATA_END_STREAM
    }
    let mutable length = (0 as uint32)
    for d in data {
        length += (d.length() as uint32)
    }
    f.header_buf = f.header_buf[..<0].appending_all([((length >> 16) as byte), ((length >> 8) as byte), (length as byte), (http2::FRAME_DATA as byte), (flags as byte), ((stream_id >> 24) as byte), ((stream_id >> 16) as byte), ((stream_id >> 8) as byte), (stream_id as byte)])
    {
        let (_, err) = f.writer.write(f.header_buf)
        if err != nil {
            return err
        }
    }
    for d_1 in data {
        {
            let (_, err_1) = f.writer.write(d_1)
            if err_1 != nil {
                return err_1
            }
        }
    }
    return nil
}

// readFrame reads a single frame. The returned Frame is only valid
// until the next call to readFrame.
function (mutable f: &Framer).read_frame() -> (any, Error) {
    f.err_detail = nil
    let (fh, mutable err) = f.fr.read_frame_header()
    if err != nil {
        f.err_detail = f.fr.error_detail()
        return (nil, err)
    }
    if fh.type == http2::FRAME_DATA {
        err = f.read_data_frame(fh)
        return (&f.data_frame, err)
    }
    let (fr, _tmp) = f.fr.read_frame_for_header(fh)
    err = _tmp
    if err != nil {
        f.err_detail = f.fr.error_detail()
        return (nil, err)
    }
    return (fr, err)
}

// errorDetail returns a more detailed error of the last error
// returned by framer.readFrame. For instance, if readFrame
// returns a StreamError with code PROTOCOL_ERROR, errorDetail
// will say exactly what was invalid. errorDetail is not guaranteed
// to return a non-nil value.
// errorDetail is reset after the next call to readFrame.
function (f: &Framer).error_detail() -> Error {
    return f.err_detail
}

function (mutable f: &Framer).read_data_frame(fh: http2::FrameHeader) -> Error {
    let mutable err: Error = nil
    function() {
        if fh.stream_id == 0 {
            f.err_detail = errors::new("DATA frame with stream ID 0")
            err = (http2::ERR_CODE_PROTOCOL as http2::ConnectionError)
            return
        }
        let mutable buf: [byte] = nil
        let mutable pool_handle: &[byte] = nil
        let use_buffer_pool = not mem::is_below_buffer_pooling_threshold((fh.length as integer))
        if use_buffer_pool {
            pool_handle = f.pool.get((fh.length as integer))
            buf = *pool_handle
            defer function() {
                if err != nil {
                    f.pool.put(pool_handle)
                }
            }()
        } else {
            buf = ([byte])::with_length((fh.length as integer))
        }
        if fh.flags.has(http2::FLAG_DATA_PADDED) {
            if fh.length == 0 {
                err = io::err_unexpected_eof
                return
            }
            {
                let (_, err_1) = io::read_full(f.reader, buf[..<1])
                if err_1 != nil {
                    err = err_1
                    return
                }
            }
            let pad_size = buf[0]
            buf = buf[..<buf.length() - 1]
            if (pad_size as integer) > buf.length() {
                f.err_detail = errors::new("pad size larger than data payload")
                err = (http2::ERR_CODE_PROTOCOL as http2::ConnectionError)
                return
            }
            {
                let (_, err_2) = io::read_full(f.reader, buf)
                if err_2 != nil {
                    err = err_2
                    return
                }
            }
            buf = buf[..<buf.length() - (pad_size as integer)]
        } else {
            {
                let (_, err_3) = io::read_full(f.reader, buf)
                if err_3 != nil {
                    err = err_3
                    return
                }
            }
        }
        f.data_frame.FrameHeader = fh
        if use_buffer_pool {
            *pool_handle = buf
            f.data_frame.data = mem::new_buffer(pool_handle, f.pool)
        } else {
            f.data_frame.data = (buf as mem::SliceBuffer)
        }
        err = nil
        return
    }()
    return err
}

export function (df: &ParsedDataFrame).header() -> http2::FrameHeader {
    return df.FrameHeader
}

function io_buffer_pool(size: integer) -> &imem::SimpleBufferPool {
    io_buffer_mutex.lock()
    defer io_buffer_mutex.unlock()
    let (mutable pool, ok) = io_buffer_pool_map[size]
    if ok {
        return pool
    }
    pool = imem::new_dirty_simple_pool()
    io_buffer_pool_map[size] = pool
    return pool
}

// ParseDialTarget returns the network and address to pass to dialer.
export function parse_dial_target(target: string) -> (string, string) {
    let net = "tcp"
    let m1 = strings::index(target, ":")
    let m2 = strings::index(target, ":/")
    if (m1 >= 0) and (m2 < 0) {
        {
            let n = target[0..<m1]
            if n == "unix" {
                return (n, target[m1 + 1..])
            }
        }
    }
    if m2 >= 0 {
        let (t, err) = url::parse(target)
        if err != nil {
            return (net, target)
        }
        let scheme = t.scheme
        let mutable addr = t.path
        if scheme == "unix" {
            if addr == "" {
                addr = t.host
            }
            return (scheme, addr)
        }
    }
    return (net, target)
}
