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

// Package transport defines and implements message oriented communication
// channel to complete various transactions (e.g., an RPC).  It is meant for
// grpc-internal usage and is not intended to be imported directly by users.

module transport

import context
import errors
import fmt
import io
import net
import sync
import sync.atomic
import time
import unsafe
import "golang.org/x/net/http2"
import "google.golang.org/grpc/codes"
import "google.golang.org/grpc/credentials"
import "google.golang.org/grpc/internal/channelz"
import "google.golang.org/grpc/internal/envconfig"
import "google.golang.org/grpc/internal/mem" as imem
import "google.golang.org/grpc/internal/transport/internal"
import "google.golang.org/grpc/keepalive"
import "google.golang.org/grpc/mem"
import "google.golang.org/grpc/metadata"
import "google.golang.org/grpc/peer"
import "google.golang.org/grpc/stats"
import "google.golang.org/grpc/status"
import "google.golang.org/grpc/tap"

const LOG_LEVEL = 2
// recvMsgSize estimates the memory overhead of a recvMsg in the backlog.
// It accounts for the recvMsg struct itself and the slice header of the
// underlying buffer's data.
const RECV_MSG_SIZE = ((unsafe::sizeof(RecvMsg {}) + unsafe::sizeof(([byte])::with_length(0))) as integer)
// utilizationFactor controls when we consider memory utilization acceptable.
// When backlogHeapSize / payloadSize <= utilizationFactor (meaning at least
// 50% of the heap memory is actual payload data), compaction is skipped.
const UTILIZATION_FACTOR = 2

// compactionThreshold is approx 57KB (on 64-bit systems). It allows
// accumulating up to 1024 1-byte payloads before triggering compaction.
//
// Because individual payloads <= 1024 bytes are allocated on the heap
// outside mem.BufferPool, waiting for at least 1024 bytes to accumulate
// ensures that compaction coalesces those small heap allocations into a
// single large buffer from mem.BufferPool, enabling buffer reuse while
// avoiding frequent copying for small bursts of frames.
let compaction_threshold = imem::buffer_pooling_threshold * (RECV_MSG_SIZE + 1)

function init() {
    internal::time_now_func = function() -> int64 {
        return time::now().unix_nano()
    }
}

// recvMsg represents the received msg from the transport. All transport
// protocol specific info has been removed.
struct RecvMsg {
    buffer: mem::Buffer,
    err: Error,
}

// recvBuffer is an unbounded channel of recvMsg structs.
//
// Note: recvBuffer differs from buffer.Unbounded in that it provides in-place
// value initialization (via init) to avoid struct pointer allocations on
// streams, and automatically frees pooled mem.Buffer payloads when stream
// errors occur.
struct RecvBuffer {
    c: Channel<RecvMsg>,
    mu: sync::Mutex,
    backlog: [RecvMsg],
    uncompacted_suffix_len: integer,
    uncompacted_bytes: integer,
    err: Error,
    buf_pool: mem::BufferPool,
}

// init allows a recvBuffer to be initialized in-place, which is useful
// for resetting a buffer or for avoiding a heap allocation when the buffer
// is embedded in another struct.
function (mutable b: &RecvBuffer).init(pool: mem::BufferPool) {
    b.c = Channel<RecvMsg>::new(1)
    b.buf_pool = pool
}

function (mutable b: &RecvBuffer).put(r: RecvMsg) {
    b.mu.lock()
    defer b.mu.unlock()
    if b.err != nil {
        if r.buffer != nil {
            r.buffer.free()
        }
        return
    }
    b.err = r.err
    if b.backlog.length() == 0 {
        wait race {
            b.c.send(r) => {
                return
            }
            _ => {
            }
        }
    }
    b.backlog = b.backlog.appending(r)
    b.compact_backlog_locked(r)
}

function (mutable b: &RecvBuffer).compact_backlog_locked(r: RecvMsg) {
    if not envconfig::enable_receive_buffer_compaction {
        return
    }
    if r.buffer == nil {
        b.uncompacted_bytes = 0
        b.uncompacted_suffix_len = 0
        return
    }
    b.uncompacted_suffix_len += 1
    b.uncompacted_bytes += r.buffer.len()
    let backlog_heap_size = (b.uncompacted_suffix_len * RECV_MSG_SIZE) + b.uncompacted_bytes
    if backlog_heap_size <= (UTILIZATION_FACTOR * b.uncompacted_bytes) {
        b.uncompacted_bytes = 0
        b.uncompacted_suffix_len = 0
        return
    }
    if backlog_heap_size <= compaction_threshold {
        return
    }
    let mutable start = 0
    let new_buf = b.buf_pool.get(b.uncompacted_bytes)
    let start_idx = b.backlog.length() - b.uncompacted_suffix_len
    {
        let mutable i = start_idx
        while i < b.backlog.length() {
            let m = b.backlog[i]
            b.backlog[i] = RecvMsg {}
            start += (*new_buf)[start..].copy_from(m.buffer.read_only_data())
            m.buffer.free()
            i += 1
        }
    }
    b.backlog[start_idx] = RecvMsg { buffer: mem::new_buffer(new_buf, b.buf_pool) }
    b.backlog = b.backlog[..<start_idx + 1]
    b.uncompacted_bytes = 0
    b.uncompacted_suffix_len = 0
}

function (mutable b: &RecvBuffer).load() {
    b.mu.lock()
    if b.backlog.length() > 0 {
        wait race {
            b.c.send(b.backlog[0]) => {
                if envconfig::enable_receive_buffer_compaction and (b.uncompacted_suffix_len == b.backlog.length()) {
                    b.uncompacted_suffix_len -= 1
                    b.uncompacted_bytes -= b.backlog[0].buffer.len()
                }
                b.backlog[0] = RecvMsg {}
                b.backlog = b.backlog[1..]
            }
            _ => {
            }
        }
    }
    b.mu.unlock()
}

// get returns the channel that receives a recvMsg in the buffer.
//
// Upon receipt of a recvMsg, the caller should call load to send another
// recvMsg onto the channel if there is any.
function (b: &RecvBuffer).get() -> Channel<RecvMsg> {
    return b.c
}

// recvBufferReader implements io.Reader interface to read the data from
// recvBuffer.
struct RecvBufferReader {
    _: NoCopy,
    client_stream: &ClientStream,
    ctx: context::Context,
    ctx_done: Channel<struct {}>,
    recv: &RecvBuffer,
    last: mem::Buffer,
    err: Error,
}

export function (mutable r: &RecvBufferReader).read_message_header(header: [byte]) -> (integer, Error) {
    let mutable n: integer = 0
    _ = n
    if r.err != nil {
        return (0, r.err)
    }
    if r.last != nil {
        (n, r.last) = mem::read_unsafe(header, r.last)
        return (n, nil)
    }
    if r.client_stream != nil {
        (n, r.err) = r.read_message_header_client(header)
    } else {
        (n, r.err) = r.read_message_header_1(header)
    }
    return (n, r.err)
}

// Read reads the next n bytes from last. If last is drained, it tries to read
// additional data from recv. It blocks if there no additional data available in
// recv. If Read returns any non-nil error, it will continue to return that
// error.
export function (mutable r: &RecvBufferReader).read(n: integer) -> (mem::Buffer, Error) {
    let mutable buf: mem::Buffer = nil
    _ = buf
    if r.err != nil {
        return (nil, r.err)
    }
    if r.last != nil {
        buf = r.last
        if r.last.len() > n {
            (buf, r.last) = mem::split_unsafe(buf, n)
        } else {
            r.last = nil
        }
        return (buf, nil)
    }
    if r.client_stream != nil {
        (buf, r.err) = r.read_client(n)
    } else {
        (buf, r.err) = r.read_1(n)
    }
    return (buf, r.err)
}

function (r: &RecvBufferReader).read_message_header_1(header: [byte]) -> (integer, Error) {
    wait race {
        r.ctx_done.receive() => {
            return (0, context_err(r.ctx.err()))
        }
        let m = r.recv.get().receive() => {
            return r.read_message_header_additional(m, header)
        }
    }
}

function (r: &RecvBufferReader).read_1(n: integer) -> (mem::Buffer, Error) {
    wait race {
        r.ctx_done.receive() => {
            return (nil, context_err(r.ctx.err()))
        }
        let m = r.recv.get().receive() => {
            return r.read_additional(m, n)
        }
    }
}

function (r: &RecvBufferReader).read_message_header_client(header: [byte]) -> (integer, Error) {
    wait race {
        r.ctx_done.receive() => {
            r.client_stream.close(context_err(r.ctx.err()))
            let m = r.recv.get().receive()
            return r.read_message_header_additional(m, header)
        }
        let m_1 = r.recv.get().receive() => {
            return r.read_message_header_additional(m_1, header)
        }
    }
}

function (r: &RecvBufferReader).read_client(n: integer) -> (mem::Buffer, Error) {
    wait race {
        r.ctx_done.receive() => {
            r.client_stream.close(context_err(r.ctx.err()))
            let m = r.recv.get().receive()
            return r.read_additional(m, n)
        }
        let m_1 = r.recv.get().receive() => {
            return r.read_additional(m_1, n)
        }
    }
}

function (mutable r: &RecvBufferReader).read_message_header_additional(m: RecvMsg, header: [byte]) -> (integer, Error) {
    let mutable n: integer = 0
    _ = n
    r.recv.load()
    if m.err != nil {
        if m.buffer != nil {
            m.buffer.free()
        }
        return (0, m.err)
    }
    (n, r.last) = mem::read_unsafe(header, m.buffer)
    return (n, nil)
}

function (mutable r: &RecvBufferReader).read_additional(mutable m: RecvMsg, n: integer) -> (mem::Buffer, Error) {
    r.recv.load()
    if m.err != nil {
        if m.buffer != nil {
            m.buffer.free()
        }
        return (nil, m.err)
    }
    if m.buffer.len() > n {
        (m.buffer, r.last) = mem::split_unsafe(m.buffer, n)
    }
    return (m.buffer, nil)
}

type StreamState = uint32

const STREAM_ACTIVE: StreamState = 0
const STREAM_WRITE_DONE: StreamState = 1
const STREAM_READ_DONE: StreamState = 2
const STREAM_DONE: StreamState = 3

// Stream represents an RPC in the transport layer.
export struct Stream {
    ctx: context::Context,
    method_field: string,
    recv_compress: string,
    send_compress: string,
    read_requester: ReadRequester,
    content_subtype: string,
    trailer_field: metadata::MD,
    state: StreamState,
    id: uint32,
    buf: RecvBuffer,
    tr_reader: TransportReader,
    fc: InFlow,
    wq: WriteQuota,
}

// readRequester is used to state application's intentions to read data. This
// is used to adjust flow control, if needed.
interface ReadRequester {
    private function request_read(integer)
}

function (s: &Stream).swap_state(st: StreamState) -> StreamState {
    return (atomic::swap_uint32(((&s.state) as (&uint32)), (st as uint32)) as StreamState)
}

function (s: &Stream).compare_and_swap_state(old_state: StreamState, new_state: StreamState) -> boolean {
    return atomic::compare_and_swap_uint32(((&s.state) as (&uint32)), (old_state as uint32), (new_state as uint32))
}

function (s: &Stream).get_state() -> StreamState {
    return (atomic::load_uint32(((&s.state) as (&uint32))) as StreamState)
}

// Trailer returns the cached trailer metadata. Note that if it is not called
// after the entire stream is done, it could return an empty MD.
// It can be safely read only after stream has ended that is either read
// or write have returned io.EOF.
export function (s: &Stream).trailer() -> metadata::MD {
    return s.trailer_field.copy()
}

// Context returns the context of the stream.
export function (s: &Stream).context() -> context::Context {
    return s.ctx
}

// Method returns the method for the stream.
export function (s: &Stream).method() -> string {
    return s.method_field
}

function (s: &Stream).write_1(m: RecvMsg) {
    s.buf.put(m)
}

// ReadMessageHeader reads data into the provided header slice from the stream.
// It first checks if there was an error during a previous read operation and
// returns it if present. It then requests a read operation for the length of
// the header. It continues to read from the stream until the entire header
// slice is filled or an error occurs. If an `io.EOF` error is encountered with
// partially read data, it is converted to `io.ErrUnexpectedEOF` to indicate an
// unexpected end of the stream. The method returns any error encountered during
// the read process or nil if the header was successfully read.
export function (mutable s: &Stream).read_message_header(mutable header: [byte]) -> Error {
    {
        let er = s.tr_reader.er
        if er != nil {
            return er
        }
    }
    s.read_requester.request_read(header.length())
    let mutable bytes_read = 0
    while header.length() != 0 {
        let (n, mutable err_1) = s.tr_reader.read_message_header(header)
        bytes_read += n
        header = header[n..]
        if header.length() == 0 {
            err_1 = nil
        }
        if err_1 != nil {
            if (bytes_read > 0) and (err_1 == io::eof) {
                err_1 = io::err_unexpected_eof
                s.tr_reader.er = err_1
            }
            return err_1
        }
    }
    return nil
}

// ceil returns the ceil after dividing the numerator and denominator while
// avoiding integer overflows.
function ceil(numerator: integer, denominator: integer) -> integer {
    if numerator == 0 {
        return 0
    }
    return ((numerator - 1) / denominator) + 1
}

// Read reads n bytes from the wire for this stream.
function (mutable s: &Stream).read_1(mutable n: integer) -> (mem::BufferSlice, Error) {
    let mutable data: mem::BufferSlice = nil
    _ = data
    {
        let er = s.tr_reader.er
        if er != nil {
            return (nil, er)
        }
    }
    let alloc_cap = min(ceil(n, HTTP2_MAX_FRAME_LEN), 128)
    data = make(mem::BufferSlice, 0, alloc_cap)
    s.read_requester.request_read(n)
    let mutable bytes_read = 0
    while n != 0 {
        let (buf, mutable err_1) = s.tr_reader.read(n)
        let mutable buf_len: integer = 0
        if buf != nil {
            buf_len = buf.len()
        }
        bytes_read += buf_len
        n -= buf_len
        if n == 0 {
            err_1 = nil
        }
        if err_1 != nil {
            if (bytes_read > 0) and (err_1 == io::eof) {
                err_1 = io::err_unexpected_eof
                s.tr_reader.er = err_1
            }
            data.free()
            return (nil, err_1)
        }
        data = data.appending(buf)
    }
    return (data, nil)
}

// noCopy may be embedded into structs which must not be copied
// after the first use.
//
// See https://golang.org/issues/8005#issuecomment-190753527
// for details.
struct NoCopy {
}

export function (self_recv: &NoCopy).lock() {
}

export function (self_recv: &NoCopy).unlock() {
}

// transportReader reads all the data available for this Stream from the transport and
// passes them into the decoder, which converts them into a gRPC message stream.
// The error is io.EOF when the stream is done or another non-nil error if
// the stream broke.
struct TransportReader {
    _: NoCopy,
    window_handler: WindowHandler,
    er: Error,
    reader: RecvBufferReader,
}

// The handler to control the window update procedure for both this
// particular stream and the associated transport.
interface WindowHandler {
    private function update_window(integer)
}

export function (mutable t: &TransportReader).read_message_header(header: [byte]) -> (integer, Error) {
    let (n, err) = t.reader.read_message_header(header)
    if err != nil {
        t.er = err
        return (0, err)
    }
    t.window_handler.update_window(n)
    return (n, nil)
}

export function (mutable t: &TransportReader).read(n: integer) -> (mem::Buffer, Error) {
    let (buf, err) = t.reader.read(n)
    if err != nil {
        t.er = err
        return (buf, err)
    }
    t.window_handler.update_window(buf.len())
    return (buf, nil)
}

// GoString is implemented by Stream so context.String() won't
// race when printing %#v.
export function (s: &Stream).go_string() -> string {
    return fmt::sprintf("<stream: %p, %v>", s, s.method_field)
}

// state of transport
type TransportState = integer

const REACHABLE: TransportState = 0
const CLOSING: TransportState = 1
const DRAINING: TransportState = 2

// ServerConfig consists of all the configurations to establish a server transport.
export struct ServerConfig {
    export max_streams: uint32 `json:"MaxStreams" xml:"MaxStreams,xdefault"`,
    export connection_timeout: time::Duration `json:"ConnectionTimeout" xml:"ConnectionTimeout,xdefault"`,
    export credentials: credentials::TransportCredentials `json:"Credentials" xml:"Credentials,xdefault"`,
    export in_tap_handle: tap::ServerInHandle `json:"InTapHandle" xml:"InTapHandle,xdefault"`,
    export stats_handler: stats::Handler `json:"StatsHandler" xml:"StatsHandler,xdefault"`,
    export keepalive_params: keepalive::ServerParameters `json:"KeepaliveParams" xml:"KeepaliveParams,xdefault"`,
    export keepalive_policy: keepalive::EnforcementPolicy `json:"KeepalivePolicy" xml:"KeepalivePolicy,xdefault"`,
    export initial_window_size: int32 `json:"InitialWindowSize" xml:"InitialWindowSize,xdefault"`,
    export initial_conn_window_size: int32 `json:"InitialConnWindowSize" xml:"InitialConnWindowSize,xdefault"`,
    export write_buffer_size: integer `json:"WriteBufferSize" xml:"WriteBufferSize,xdefault"`,
    export read_buffer_size: integer `json:"ReadBufferSize" xml:"ReadBufferSize,xdefault"`,
    export shared_write_buffer: boolean `json:"SharedWriteBuffer" xml:"SharedWriteBuffer,xdefault"`,
    export channelz_parent: &channelz::Server `json:"ChannelzParent" xml:"ChannelzParent,xdefault"`,
    export max_header_list_size: &uint32 `json:"MaxHeaderListSize" xml:"MaxHeaderListSize,xdefault"`,
    export header_table_size: &uint32 `json:"HeaderTableSize" xml:"HeaderTableSize,xdefault"`,
    export buffer_pool: mem::BufferPool `json:"BufferPool" xml:"BufferPool,xdefault"`,
    export static_window_size: boolean `json:"StaticWindowSize" xml:"StaticWindowSize,xdefault"`,
}

// ConnectOptions covers all relevant options for communicating with the server.
export struct ConnectOptions {
    export user_agent: string `json:"UserAgent" xml:"UserAgent,xdefault"`,
    export dialer: (context::Context, string) -> (net::Conn, Error) `json:"Dialer" xml:"Dialer,xdefault"`,
    export fail_on_non_temp_dial_error: boolean `json:"FailOnNonTempDialError" xml:"FailOnNonTempDialError,xdefault"`,
    export per_rpc_credentials: [credentials::PerRPCCredentials] `json:"PerRPCCredentials" xml:"PerRPCCredentials,xdefault"`,
    export transport_credentials: credentials::TransportCredentials `json:"TransportCredentials" xml:"TransportCredentials,xdefault"`,
    export creds_bundle: credentials::Bundle `json:"CredsBundle" xml:"CredsBundle,xdefault"`,
    export keepalive_params: keepalive::ClientParameters `json:"KeepaliveParams" xml:"KeepaliveParams,xdefault"`,
    export stats_handlers: [stats::Handler] `json:"StatsHandlers" xml:"StatsHandlers,xdefault"`,
    export initial_window_size: int32 `json:"InitialWindowSize" xml:"InitialWindowSize,xdefault"`,
    export initial_conn_window_size: int32 `json:"InitialConnWindowSize" xml:"InitialConnWindowSize,xdefault"`,
    export write_buffer_size: integer `json:"WriteBufferSize" xml:"WriteBufferSize,xdefault"`,
    export read_buffer_size: integer `json:"ReadBufferSize" xml:"ReadBufferSize,xdefault"`,
    export shared_write_buffer: boolean `json:"SharedWriteBuffer" xml:"SharedWriteBuffer,xdefault"`,
    export channelz_parent: &channelz::SubChannel `json:"ChannelzParent" xml:"ChannelzParent,xdefault"`,
    export max_header_list_size: &uint32 `json:"MaxHeaderListSize" xml:"MaxHeaderListSize,xdefault"`,
    export buffer_pool: mem::BufferPool `json:"BufferPool" xml:"BufferPool,xdefault"`,
    export static_window_size: boolean `json:"StaticWindowSize" xml:"StaticWindowSize,xdefault"`,
}

// WriteOptions provides additional hints and information for message
// transmission.
export struct WriteOptions {
    export last: boolean `json:"Last" xml:"Last,xdefault"`,
}

// CallHdr carries the information of a particular RPC.
export struct CallHdr {
    export host: string `json:"Host" xml:"Host,xdefault"`,
    export method: string `json:"Method" xml:"Method,xdefault"`,
    export send_compress: string `json:"SendCompress" xml:"SendCompress,xdefault"`,
    export accepted_compressors: &string `json:"AcceptedCompressors" xml:"AcceptedCompressors,xdefault"`,
    export creds: credentials::PerRPCCredentials `json:"Creds" xml:"Creds,xdefault"`,
    export content_subtype: string `json:"ContentSubtype" xml:"ContentSubtype,xdefault"`,
    export previous_attempts: integer `json:"PreviousAttempts" xml:"PreviousAttempts,xdefault"`,
    export authority: string `json:"Authority" xml:"Authority,xdefault"`,
}

// ClientTransport is the common interface for all gRPC client-side transport
// implementations.
export interface ClientTransport {
    function close(err: Error)
    function graceful_close()
    function new_stream(ctx: context::Context, call_hdr: &CallHdr, handler: stats::Handler) -> (&ClientStream, Error)
    function error() -> Channel<struct {}>
    function go_away() -> Channel<struct {}>
    function get_go_away_reason() -> (GoAwayReason, string)
    function peer() -> &peer::Peer
}

// ServerTransport is the common interface for all gRPC server-side transport
// implementations.
//
// Methods may be called concurrently from multiple goroutines, but
// Write methods for a given Stream will be called serially.
export interface ServerTransport {
    function handle_streams(context::Context, (&ServerStream) -> unit)
    function close(err: Error)
    function peer() -> &peer::Peer
    function drain(debug_data: string)
}

interface InternalServerTransport extends ServerTransport {
    private function write_header(s: &ServerStream, md: metadata::MD) -> Error
    private function write_1(s: &ServerStream, hdr: [byte], data: mem::BufferSlice, opts: &WriteOptions) -> Error
    private function write_status_1(s: &ServerStream, st: &status::Status) -> Error
    private function incr_msg_recv()
    private function adjust_window(s: &ServerStream, n: uint32)
    private function update_window(s: &ServerStream, n: uint32)
}

// connectionErrorf creates an ConnectionError with the specified error description.
function connection_errorf(temp: boolean, e: Error, format: string, a: [any]...) -> ConnectionError {
    return ConnectionError { desc: fmt::sprintf(format, a...), temp: temp, err: e }
}

// ConnectionError is an error that results in the termination of the
// entire connection and the retry of all the active streams.
export struct ConnectionError {
    export desc: string `json:"Desc" xml:"Desc,xdefault"`,
    temp: boolean,
    err: Error,
}

export function (e: ConnectionError).error() -> string {
    return fmt::sprintf("connection error: desc = %q", e.desc)
}

// Temporary indicates if this connection error is temporary or fatal.
export function (e: ConnectionError).temporary() -> boolean {
    return e.temp
}

// Origin returns the original error of this connection error.
export function (e: ConnectionError).origin() -> Error {
    if e.err == nil {
        return e
    }
    return e.err
}

// Unwrap returns the original error of this connection error or nil when the
// origin is nil.
export function (e: ConnectionError).unwrap() -> Error {
    return e.err
}

// ErrConnClosing indicates that the transport is closing.
export let err_conn_closing = connection_errorf(true, nil, "transport is closing")
// errStreamDrain indicates that the stream is rejected because the
// connection is draining. This could be caused by goaway or balancer
// removing the address.
let err_stream_drain = status::error_val(codes::UNAVAILABLE, "the connection is draining")
// errStreamDone is returned from write at the client side to indicate application
// layer of an error.
let err_stream_done = errors::new("the stream is done")
// StatusGoAway indicates that the server sent a GOAWAY that included this
// stream's ID in unprocessed RPCs.
let status_go_away = status::new(codes::UNAVAILABLE, "the stream is rejected because server is draining the connection")

// GoAwayReason contains the reason for the GoAway frame received.
export type GoAwayReason = uint8

// GoAwayInvalid indicates that no GoAway frame is received.
export const GO_AWAY_INVALID: GoAwayReason = 0
// GoAwayNoReason is the default value when GoAway frame is received.
export const GO_AWAY_NO_REASON: GoAwayReason = 1
// GoAwayTooManyPings indicates that a GoAway frame with
// ErrCodeEnhanceYourCalm was received and that the debug data said
// "too_many_pings".
export const GO_AWAY_TOO_MANY_PINGS: GoAwayReason = 2

// GoAwayInfo contains metadata about why a connection was closed.
export struct GoAwayInfo {
    export reason: GoAwayReason `json:"Reason" xml:"Reason,xdefault"`,
    export go_away_code: http2::ErrCode `json:"GoAwayCode" xml:"GoAwayCode,xdefault"`,
    export err: Error `json:"Err" xml:"Err,xdefault"`,
}

// OnCloseFunc is a callback invoked when a ClientTransport closes.
export type OnCloseFunc = (GoAwayInfo) -> unit

// ContextErr converts the error from context package into a status error.
export function context_err(err: Error) -> Error {
    when err is {
        context::deadline_exceeded => {
            return status::error_val(codes::DEADLINE_EXCEEDED, err.error())
        }
        context::canceled => {
            return status::error_val(codes::CANCELED, err.error())
        }
    }
    return status::errorf(codes::INTERNAL, "Unexpected error from context packet: %v", err)
}
