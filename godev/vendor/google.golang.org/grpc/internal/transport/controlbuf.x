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

import bytes
import errors
import fmt
import net
import runtime
import sync
import sync.atomic
import time
import "golang.org/x/net/http2"
import "golang.org/x/net/http2/hpack"
import "google.golang.org/grpc/internal/envconfig"
import "google.golang.org/grpc/internal/grpclog"
import "google.golang.org/grpc/mem"

let update_header_tbl_size = function(e: &hpack::Encoder, v: uint32) {
    e.set_max_dynamic_table_size_limit(v)
}

// itemNodePool is used to reduce heap allocations.
let item_node_pool = sync::Pool { new: function() -> any {
    return &ItemNode {}
} }

struct ItemNode {
    it: any,
    next: &ItemNode,
}

struct ItemList {
    head: &ItemNode,
    tail: &ItemNode,
}

function (mutable il: &ItemList).enqueue(i: any) {
    let mutable n = assert_as<&ItemNode>(item_node_pool.get())
    n.next = nil
    n.it = i
    if il.tail == nil {
        (il.head, il.tail) = (n, n)
        return
    }
    il.tail.next = n
    il.tail = n
}

// peek returns the first item in the list without removing it from the
// list.
function (il: &ItemList).peek() -> any {
    return il.head.it
}

function (mutable il: &ItemList).dequeue() -> any {
    if il.head == nil {
        return nil
    }
    let i = il.head.it
    let temp = il.head
    il.head = il.head.next
    item_node_pool.put(temp)
    if il.head == nil {
        il.tail = nil
    }
    return i
}

function (mutable il: &ItemList).dequeue_all() -> &ItemNode {
    let h = il.head
    (il.head, il.tail) = (nil, nil)
    return h
}

function (il: &ItemList).is_empty() -> boolean {
    return il.head == nil
}

// maxQueuedTransportResponseFrames is the maximum number of "transport
// response" frames that we will buffer before preventing new reads from
// occurring on the transport. See cbItem.isTransportResponseFrame for the
// items that count towards this limit.
let max_queued_transport_response_frames = (envconfig::control_buffer_throttle_limit as integer)

interface CbItem {
    private function is_transport_response_frame(s: Side) -> boolean
}

// nonTransportResponseFrame represents items in the controlBuffer that are not
// queued in response to peer control/reset frames (for example,
// locally-initiated or flow-controlled items). These items are not counted
// against the maxQueuedTransportResponseFrames limit.
struct NonTransportResponseFrame {
}

function (self_recv: NonTransportResponseFrame).is_transport_response_frame(_: Side) -> boolean {
    return false
}

// registerStream is used to register an incoming stream with loopy writer.
struct RegisterStream {
    private NonTransportResponseFrame,
    stream_id: uint32,
    wq: &WriteQuota,
}

struct ClientHeaders {
    private NonTransportResponseFrame,
    stream_id: uint32,
    hf: [hpack::HeaderField],
    init_stream: (uint32) -> Error,
    on_write: () -> unit,
    wq: &WriteQuota,
    on_orphaned: (Error) -> unit,
}

struct ServerHeaders {
    private NonTransportResponseFrame,
    stream_id: uint32,
    hf: [hpack::HeaderField],
    end_stream: boolean,
    on_write: () -> unit,
    cleanup: &CleanupStream,
}

struct CleanupStream {
    stream_id: uint32,
    rst: boolean,
    rst_code: http2::ErrCode,
    on_write: () -> unit,
}

// isTransportResponseFrame returns true on the server since cleanupStream
// either results in a RST_STREAM frame being sent on the wire or in
// non-trivial work being performed when under a Rapid Reset attack.
//
// It returns false on the client, where a cleanupStream is queued at most once
// per stream, and the number of streams is controlled by the client and not by
// the server. Counting them on the client makes the client stop reading under
// high concurrency, which deadlocks with a server that has also stopped
// reading (see https://github.com/grpc/grpc-go/issues/9330).
function (self_recv: &CleanupStream).is_transport_response_frame(s: Side) -> boolean {
    return s == SERVER_SIDE
}

struct EarlyAbortStream {
    stream_id: uint32,
    rst: boolean,
    hf: [hpack::HeaderField],
}

// isTransportResponseFrame returns true on the server since earlyAbortStream
// results in a HEADERS frame being sent on the wire, and possibly a RST_STREAM
// frame. It is never queued on the client.
function (self_recv: &EarlyAbortStream).is_transport_response_frame(s: Side) -> boolean {
    return s == SERVER_SIDE
}

struct DataFrame {
    private NonTransportResponseFrame,
    stream_id: uint32,
    end_stream: boolean,
    h: [byte],
    data: mem::BufferSlice,
    processing: boolean,
    on_each_write: () -> unit,
}

struct IncomingWindowUpdate {
    stream_id: uint32,
    increment: uint32,
}

// isTransportResponseFrame returns true to protect against a WINDOW_UPDATE
// flood attack from the peer.
function (self_recv: &IncomingWindowUpdate).is_transport_response_frame(_: Side) -> boolean {
    return true
}

struct OutgoingWindowUpdate {
    private NonTransportResponseFrame,
    stream_id: uint32,
    increment: uint32,
}

struct IncomingSettings {
    ss: [http2::Setting],
}

// isTransportResponseFrame returns true since incomingSettings results in a
// SETTINGS ACK frame being sent on the wire.
function (self_recv: &IncomingSettings).is_transport_response_frame(_: Side) -> boolean {
    return true
}

struct OutgoingSettings {
    private NonTransportResponseFrame,
    ss: [http2::Setting],
}

struct IncomingGoAway {
    private NonTransportResponseFrame,
}

struct GoAway {
    private NonTransportResponseFrame,
    code: http2::ErrCode,
    debug_data: [byte],
    heads_up: boolean,
    close_conn: Error,
}

struct Ping {
    ack: boolean,
    data: [byte; 8],
}

// isTransportResponseFrame returns true for all pings, and not only for ping
// acks sent in response to pings from the peer. This is because a BDP ping is
// queued in response to a DATA frame (of any size) from the peer, whenever
// there is no BDP ping outstanding. And since the BDP ping's payload is fixed,
// the peer can make it look like the BDP ping was acked at any time, by
// sending a ping ack with that payload. A peer alternating between empty DATA
// frames and such ping acks would otherwise be able to queue an unbounded
// number of BDP pings. Pings initiated locally (keepalive and BDP) are rare
// enough to not cause throttling of well-behaved peers.
function (self_recv: &Ping).is_transport_response_frame(_: Side) -> boolean {
    return true
}

struct OutFlowControlSizeRequest {
    private NonTransportResponseFrame,
    resp: Channel<uint32>,
}

// outStreamRequestForTesting is used by tests to retrieve a pointer to an outStream
// safely inside the loopyWriter goroutine without racing on loopyWriter.estdStreams.
// By holding the *outStream pointer while streams and transports close down, tests
// can inspect settled accounting values (such as bytesOutStanding) after loopyWriter
// has run to completion without any data races.
struct OutStreamRequestForTesting {
    private NonTransportResponseFrame,
    stream_id: uint32,
    resp: Channel<&OutStream>,
}

// closeConnection is an instruction to tell the loopy writer to flush the
// framer and exit, which will cause the transport's connection to be closed
// (by the client or server).  The transport itself will close after the reader
// encounters the EOF caused by the connection closure.
struct CloseConnection {
    private NonTransportResponseFrame,
}

type OutStreamState = integer

const ACTIVE: OutStreamState = 0
const EMPTY: OutStreamState = 1
const WAITING_ON_STREAM_QUOTA: OutStreamState = 2

struct OutStream {
    id: uint32,
    state: OutStreamState,
    itl: &ItemList,
    bytes_out_standing: integer,
    wq: &WriteQuota,
    reader: mem::Reader,
    next: &OutStream,
    prev: &OutStream,
}

function (mutable s: &OutStream).delete_self() {
    if s.prev != nil {
        s.prev.next = s.next
    }
    if s.next != nil {
        s.next.prev = s.prev
    }
    (s.next, s.prev) = (nil, nil)
}

struct OutStreamList {
    head: &OutStream,
    tail: &OutStream,
}

function new_out_stream_list() -> &OutStreamList {
    let (mutable head, mutable tail) = (&OutStream {}, &OutStream {})
    head.next = tail
    tail.prev = head
    return &OutStreamList { head: head, tail: tail }
}

function (mutable l: &OutStreamList).enqueue(mutable s: &OutStream) {
    let mutable e = l.tail.prev
    e.next = s
    s.prev = e
    s.next = l.tail
    l.tail.prev = s
}

// remove from the beginning of the list.
function (l: &OutStreamList).dequeue() -> &OutStream {
    let b = l.head.next
    if b == l.tail {
        return nil
    }
    b.delete_self()
    return b
}

// controlBuffer is a way to pass information to loopy.
//
// Information is passed as specific struct types called control frames. A
// control frame not only represents data, messages or headers to be sent out
// but can also be used to instruct loopy to update its internal state. It
// shouldn't be confused with an HTTP2 frame, although some of the control
// frames like dataFrame and headerFrame do go out on wire as HTTP2 frames.
struct ControlBuffer {
    wakeup_ch: Channel<struct {}>,
    done: Channel<struct {}>,
    side: Side,
    mu: sync::Mutex,
    consumer_waiting: boolean,
    closed: boolean,
    list: &ItemList,
    transport_response_frames: integer,
    trf_chan: atomic::Pointer<Channel<struct {}>>,
}

function new_control_buffer(done: Channel<struct {}>, s: Side) -> &ControlBuffer {
    return &ControlBuffer { wakeup_ch: Channel<struct {}>::new(1), list: &ItemList {}, done: done, side: s }
}

// throttle blocks if there are too many items in the control buffer that count
// towards the maxQueuedTransportResponseFrames limit (see
// cbItem.isTransportResponseFrame), until their number drops below the limit,
// the control buffer is finished, or the transport is done.
function (c: &ControlBuffer).throttle() {
    {
        let ch = c.trf_chan.load()
        if ch != nil {
            wait race {
                (*ch).receive() => {
                }
                c.done.receive() => {
                }
            }
        }
    }
}

// throttleWithTimeout is like throttle, but it stops waiting and returns an
// error if the control buffer is still throttled after the given duration.
function (c: &ControlBuffer).throttle_with_timeout(timeout: time::Duration) -> Error {
    let ch = c.trf_chan.load()
    if ch == nil {
        return nil
    }
    let timer = time::new_timer(timeout)
    defer timer.stop()
    wait race {
        (*ch).receive() => {
            return nil
        }
        c.done.receive() => {
            return nil
        }
        timer.c.receive() => {
            return fmt::errorf("still throttled after %v, with at least %d queued frames", timeout, max_queued_transport_response_frames)
        }
    }
}

// put adds an item to the controlbuf.
function (c: &ControlBuffer).put(it: CbItem) -> Error {
    let (_, err) = c.execute_and_put(nil, it)
    return err
}

// executeAndPut runs f, and if the return value is true, adds the given item to
// the controlbuf. The item could be nil, in which case, this method simply
// executes f and does not add the item to the controlbuf.
//
// The first return value indicates whether the item was successfully added to
// the control buffer. A non-nil error, specifically ErrConnClosing, is returned
// if the control buffer is already closed.
function (mutable c: &ControlBuffer).execute_and_put(f: () -> boolean, it: CbItem) -> (boolean, Error) {
    c.mu.lock()
    defer c.mu.unlock()
    if c.closed {
        return (false, err_conn_closing)
    }
    if f != nil {
        if not f() {
            return (false, nil)
        }
    }
    if it == nil {
        return (true, nil)
    }
    let mutable wake_up: boolean = false
    if c.consumer_waiting {
        wake_up = true
        c.consumer_waiting = false
    }
    c.list.enqueue(it)
    if it.is_transport_response_frame(c.side) {
        c.transport_response_frames += 1
        if c.transport_response_frames == max_queued_transport_response_frames {
            let ch = Channel<struct {}>::new()
            c.trf_chan.store(&ch)
        }
    }
    if wake_up {
        wait race {
            c.wakeup_ch.send(struct {} {}) => {
            }
            _ => {
            }
        }
    }
    return (true, nil)
}

// get returns the next control frame from the control buffer. If block is true
// **and** there are no control frames in the control buffer, the call blocks
// until one of the conditions is met: there is a frame to return or the
// transport is closed.
function (mutable c: &ControlBuffer).get(block: boolean) -> (any, Error) {
    loop {
        c.mu.lock()
        let (frame, err) = c.get_once_locked()
        if (frame != nil) or (err != nil) or not block {
            c.mu.unlock()
            return (frame, err)
        }
        c.consumer_waiting = true
        c.mu.unlock()
        wait race {
            c.wakeup_ch.receive() => {
            }
            c.done.receive() => {
                return (nil, errors::new("transport closed by client"))
            }
        }
    }
}

// Callers must not use this method, but should instead use get().
//
// Caller must hold c.mu.
function (mutable c: &ControlBuffer).get_once_locked() -> (any, Error) {
    if c.closed {
        return (false, err_conn_closing)
    }
    if c.list.is_empty() {
        return (nil, nil)
    }
    let h = assert_as<CbItem>(c.list.dequeue())
    if h.is_transport_response_frame(c.side) {
        if c.transport_response_frames == max_queued_transport_response_frames {
            let ch = c.trf_chan.swap(nil)
            close(*ch)
        }
        c.transport_response_frames -= 1
    }
    return (h, nil)
}

// finish closes the control buffer, cleaning up any streams that have queued
// header frames. Once this method returns, no more frames can be added to the
// control buffer, and attempts to do so will return ErrConnClosing.
function (mutable c: &ControlBuffer).finish() {
    c.mu.lock()
    defer c.mu.unlock()
    if c.closed {
        return
    }
    c.closed = true
    {
        let mutable head = c.list.dequeue_all()
        while head != nil {
            when head.it is {
                &ClientHeaders as v => {
                    v.on_orphaned(err_conn_closing)
                }
                &DataFrame as v => {
                    if not v.processing {
                        v.data.free()
                    }
                }
            }
            head = head.next
        }
    }
    let ch = c.trf_chan.swap(nil)
    if ch != nil {
        close(*ch)
    }
}

type Side = integer

const CLIENT_SIDE: Side = 0
const SERVER_SIDE: Side = 1

// maxWriteBufSize is the maximum length (number of elements) the cached
// writeBuf can grow to. The length depends on the number of buffers
// contained within the BufferSlice produced by the codec, which is
// generally small.
//
// If a writeBuf larger than this limit is required, it will be allocated
// and freed after use, rather than being cached. This avoids holding
// on to large amounts of memory.
const MAX_WRITE_BUF_SIZE = 64

// Loopy receives frames from the control buffer.
// Each frame is handled individually; most of the work done by loopy goes
// into handling data frames. Loopy maintains a queue of active streams, and each
// stream maintains a queue of data frames; as loopy receives data frames
// it gets added to the queue of the relevant stream.
// Loopy goes over this list of active streams by processing one node every iteration,
// thereby closely resembling a round-robin scheduling over all streams. While
// processing a stream, loopy writes out data bytes from this stream capped by the min
// of http2MaxFrameLen, connection-level flow control and stream-level flow control.
struct LoopyWriter {
    side: Side,
    cbuf: &ControlBuffer,
    send_quota: uint32,
    oiws: uint32,
    estd_streams: {uint32: &OutStream},
    active_streams: &OutStreamList,
    framer: &Framer,
    h_buf: &bytes::Buffer,
    h_enc: &hpack::Encoder,
    bdp_est: &BdpEstimator,
    draining: boolean,
    conn: net::Conn,
    logger: &grpclog::PrefixLogger,
    buffer_pool: mem::BufferPool,
    ss_go_away_handler: (&GoAway) -> (boolean, Error),
    write_buf: [[byte]],
}

function new_loopy_writer(s: Side, fr: &Framer, cbuf: &ControlBuffer, bdp_est: &BdpEstimator, conn: net::Conn, logger_1: &grpclog::PrefixLogger, go_away_handler: (&GoAway) -> (boolean, Error), buffer_pool: mem::BufferPool) -> &LoopyWriter {
    let buf: bytes::Buffer = bytes::Buffer {}
    let l = &LoopyWriter { side: s, cbuf: cbuf, send_quota: DEFAULT_WINDOW_SIZE, oiws: DEFAULT_WINDOW_SIZE, estd_streams: ({uint32: &OutStream})::new(), active_streams: new_out_stream_list(), framer: fr, h_buf: &buf, h_enc: hpack::new_encoder(&buf), bdp_est: bdp_est, conn: conn, logger: logger_1, ss_go_away_handler: go_away_handler, buffer_pool: buffer_pool }
    return l
}

const MIN_BATCH_SIZE = 1000

// run should be run in a separate goroutine.
// It reads control frames from controlBuf and processes them by:
// 1. Updating loopy's internal state, or/and
// 2. Writing out HTTP2 frames on the wire.
//
// Loopy keeps all active streams with data to send in a linked-list.
// All streams in the activeStreams linked-list must have both:
// 1. Data to send, and
// 2. Stream level flow control quota available.
//
// In each iteration of run loop, other than processing the incoming control
// frame, loopy calls processData, which processes one node from the
// activeStreams linked-list.  This results in writing of HTTP2 frames into an
// underlying write buffer.  When there's no more control frames to read from
// controlBuf, loopy flushes the write buffer.  As an optimization, to increase
// the batch size for each flush, loopy yields the processor, once if the batch
// size is too low to give stream goroutines a chance to fill it up.
//
// Upon exiting, if the error causing the exit is not an I/O error, run()
// flushes the underlying connection.  The connection is always left open to
// allow different closing behavior on the client and server.
function (l: &LoopyWriter).run() -> Error {
    let mutable err: Error = nil
    function() {
        defer function() {
            if l.logger.v(LOG_LEVEL) {
                l.logger.infof("loopyWriter exiting with error: %v", err)
            }
            if not is_io_error(err) {
                l.framer.writer.flush()
            }
            l.cbuf.finish()
        }()
        loop {
            let (it, mutable err_1) = l.cbuf.get(true)
            if err_1 != nil {
                err = err_1
                return
            }
            {
                err_1 = l.handle(it)
                if err_1 != nil {
                    err = err_1
                    return
                }
            }
            {
                (_, err_1) = l.process_data()
                if err_1 != nil {
                    err = err_1
                    return
                }
            }
            let mutable gosched = true
            label 'hasdata:
            loop {
                let (it_1, mutable err_2) = l.cbuf.get(false)
                if err_2 != nil {
                    err = err_2
                    return
                }
                if it_1 != nil {
                    {
                        err_2 = l.handle(it_1)
                        if err_2 != nil {
                            err = err_2
                            return
                        }
                    }
                    {
                        (_, err_2) = l.process_data()
                        if err_2 != nil {
                            err = err_2
                            return
                        }
                    }
                    continue 'hasdata
                }
                let (is_empty, _tmp) = l.process_data()
                err_2 = _tmp
                if err_2 != nil {
                    err = err_2
                    return
                }
                if not is_empty {
                    continue 'hasdata
                }
                if gosched {
                    gosched = false
                    if l.framer.writer.offset < MIN_BATCH_SIZE {
                        runtime::gosched()
                        continue 'hasdata
                    }
                }
                l.framer.writer.flush()
                break 'hasdata
            }
        }
    }()
    return err
}

function (l: &LoopyWriter).outgoing_window_update_handler(w: &OutgoingWindowUpdate) -> Error {
    return l.framer.fr.write_window_update(w.stream_id, w.increment)
}

function (mutable l: &LoopyWriter).incoming_window_update_handler(w: &IncomingWindowUpdate) {
    if w.stream_id == 0 {
        l.send_quota += w.increment
        return
    }
    {
        let (mutable str, ok) = l.estd_streams[w.stream_id]
        if ok {
            str.bytes_out_standing -= (w.increment as integer)
            {
                let str_quota = (l.oiws as integer) - str.bytes_out_standing
                if (str_quota > 0) and (str.state == WAITING_ON_STREAM_QUOTA) {
                    str.state = ACTIVE
                    l.active_streams.enqueue(str)
                    return
                }
            }
        }
    }
}

function (l: &LoopyWriter).outgoing_settings_handler(s: &OutgoingSettings) -> Error {
    return l.framer.fr.write_settings(s.ss...)
}

function (l: &LoopyWriter).incoming_settings_handler(s: &IncomingSettings) -> Error {
    l.apply_settings(s.ss)
    return l.framer.fr.write_settings_ack()
}

function (mutable l: &LoopyWriter).register_stream_handler(h: &RegisterStream) {
    let str = &OutStream { id: h.stream_id, state: EMPTY, itl: &ItemList {}, wq: h.wq }
    l.estd_streams[h.stream_id] = str
}

function (l: &LoopyWriter).server_header_handler(hdr: &ServerHeaders) -> Error {
    let (str, ok) = l.estd_streams[hdr.stream_id]
    if not ok {
        if l.logger.v(LOG_LEVEL) {
            l.logger.infof("Unrecognized streamID %d in loopyWriter", hdr.stream_id)
        }
        return nil
    }
    if not hdr.end_stream {
        return l.write_header(hdr.stream_id, hdr.end_stream, hdr.hf, hdr.on_write)
    }
    if str.state != EMPTY {
        str.itl.enqueue(hdr)
        return nil
    }
    {
        let err = l.write_header(hdr.stream_id, hdr.end_stream, hdr.hf, hdr.on_write)
        if err != nil {
            return err
        }
    }
    return l.cleanup_stream_handler(hdr.cleanup)
}

function (mutable l: &LoopyWriter).client_header_handler(hdr: &ClientHeaders) -> Error {
    let str = &OutStream { id: hdr.stream_id, state: EMPTY, itl: &ItemList {}, wq: hdr.wq }
    if l.draining {
        hdr.on_orphaned(err_stream_drain)
        return nil
    }
    {
        let err = hdr.init_stream(str.id)
        if err != nil {
            return err
        }
    }
    {
        let err_1 = l.write_header(str.id, false, hdr.hf, hdr.on_write)
        if err_1 != nil {
            return err_1
        }
    }
    l.estd_streams[str.id] = str
    return nil
}

function (l: &LoopyWriter).write_header(stream_id: uint32, end_stream: boolean, hf: [hpack::HeaderField], on_write: () -> unit) -> Error {
    if on_write != nil {
        on_write()
    }
    l.h_buf.reset()
    for f in hf {
        {
            let mutable err = l.h_enc.write_field(f)
            if err != nil {
                if l.logger.v(LOG_LEVEL) {
                    l.logger.warningf("Encountered error while encoding headers: %v", err)
                }
            }
        }
    }
    let mutable err_1: Error = nil
    let mutable end_headers: boolean = false
    let mutable first: boolean = false
    first = true
    while not end_headers {
        let mutable size = l.h_buf.len()
        if size > HTTP2_MAX_FRAME_LEN {
            size = HTTP2_MAX_FRAME_LEN
        } else {
            end_headers = true
        }
        if first {
            first = false
            err_1 = l.framer.fr.write_headers(http2::HeadersFrameParam { stream_id: stream_id, block_fragment: l.h_buf.next(size), end_stream: end_stream, end_headers: end_headers })
        } else {
            err_1 = l.framer.fr.write_continuation(stream_id, end_headers, l.h_buf.next(size))
        }
        if err_1 != nil {
            return err_1
        }
    }
    return nil
}

function (l: &LoopyWriter).preprocess_data(df: &DataFrame) {
    let (mutable str, ok) = l.estd_streams[df.stream_id]
    if not ok {
        return
    }
    str.itl.enqueue(df)
    if str.state == EMPTY {
        str.state = ACTIVE
        l.active_streams.enqueue(str)
    }
}

function (l: &LoopyWriter).ping_handler(p: &Ping) -> Error {
    if not p.ack {
        l.bdp_est.timesnap(p.data)
    }
    return l.framer.fr.write_ping(p.ack, p.data)
}

function (l: &LoopyWriter).out_flow_control_size_request_handler(mutable o: &OutFlowControlSizeRequest) {
    o.resp.send(l.send_quota)
}

function (l: &LoopyWriter).out_stream_request_handler(mutable o: &OutStreamRequestForTesting) {
    o.resp.send(l.estd_streams[o.stream_id])
}

function (l: &LoopyWriter).cleanup_stream_handler(c: &CleanupStream) -> Error {
    c.on_write()
    {
        let (str, ok) = l.estd_streams[c.stream_id]
        if ok {
            l.estd_streams.remove(c.stream_id)
            str.reader.close()
            str.delete_self()
            {
                let mutable head = str.itl.dequeue_all()
                while head != nil {
                    {
                        let (df, ok_1) = try_as<&DataFrame>(head.it)
                        if ok_1 {
                            if not df.processing {
                                df.data.free()
                            }
                        }
                    }
                    head = head.next
                }
            }
        }
    }
    if c.rst {
        {
            let err = l.framer.fr.write_rst_stream(c.stream_id, c.rst_code)
            if err != nil {
                return err
            }
        }
    }
    if l.draining and (l.estd_streams.length() == 0) {
        return errors::new("finished processing active streams while in draining mode")
    }
    return nil
}

function (l: &LoopyWriter).early_abort_stream_handler(eas: &EarlyAbortStream) -> Error {
    if l.side == CLIENT_SIDE {
        return errors::new("earlyAbortStream not handled on client")
    }
    {
        let err = l.write_header(eas.stream_id, true, eas.hf, nil)
        if err != nil {
            return err
        }
    }
    if eas.rst {
        {
            let err_1 = l.framer.fr.write_rst_stream(eas.stream_id, http2::ERR_CODE_NO)
            if err_1 != nil {
                return err_1
            }
        }
    }
    return nil
}

function (mutable l: &LoopyWriter).incoming_go_away_handler(_: &IncomingGoAway) -> Error {
    if l.side == CLIENT_SIDE {
        l.draining = true
        if l.estd_streams.length() == 0 {
            return errors::new("received GOAWAY with no active streams")
        }
    }
    return nil
}

function (mutable l: &LoopyWriter).go_away_handler(g: &GoAway) -> Error {
    if l.ss_go_away_handler != nil {
        let (draining, err) = l.ss_go_away_handler(g)
        if err != nil {
            return err
        }
        l.draining = draining
    }
    return nil
}

function (l: &LoopyWriter).handle(i: any) -> Error {
    when i is {
        &IncomingWindowUpdate as i_1 => {
            l.incoming_window_update_handler(i_1)
        }
        &OutgoingWindowUpdate as i_1 => {
            return l.outgoing_window_update_handler(i_1)
        }
        &IncomingSettings as i_1 => {
            return l.incoming_settings_handler(i_1)
        }
        &OutgoingSettings as i_1 => {
            return l.outgoing_settings_handler(i_1)
        }
        &ClientHeaders as i_1 => {
            return l.client_header_handler(i_1)
        }
        &ServerHeaders as i_1 => {
            return l.server_header_handler(i_1)
        }
        &RegisterStream as i_1 => {
            l.register_stream_handler(i_1)
        }
        &CleanupStream as i_1 => {
            return l.cleanup_stream_handler(i_1)
        }
        &EarlyAbortStream as i_1 => {
            return l.early_abort_stream_handler(i_1)
        }
        &IncomingGoAway as i_1 => {
            return l.incoming_go_away_handler(i_1)
        }
        &DataFrame as i_1 => {
            l.preprocess_data(i_1)
        }
        &Ping as i_1 => {
            return l.ping_handler(i_1)
        }
        &GoAway as i_1 => {
            return l.go_away_handler(i_1)
        }
        &OutFlowControlSizeRequest as i_1 => {
            l.out_flow_control_size_request_handler(i_1)
        }
        &OutStreamRequestForTesting as i_1 => {
            l.out_stream_request_handler(i_1)
        }
        CloseConnection => {
            return err_conn_closing
        }
        _ => {
            let i_1 = i
            return fmt::errorf("transport: unknown control message type %T", i_1)
        }
    }
    return nil
}

function (mutable l: &LoopyWriter).apply_settings(ss: [http2::Setting]) {
    for s in ss {
        when s.id is {
            http2::SETTING_INITIAL_WINDOW_SIZE => {
                let o = l.oiws
                l.oiws = s.val
                if o < l.oiws {
                    for (_, stream) in l.estd_streams {
                        if stream.state == WAITING_ON_STREAM_QUOTA {
                            stream.state = ACTIVE
                            l.active_streams.enqueue(stream)
                        }
                    }
                }
            }
            http2::SETTING_HEADER_TABLE_SIZE => {
                update_header_tbl_size(l.h_enc, s.val)
            }
        }
    }
}

// processData removes the first stream from active streams, writes out at most 16KB
// of its data and then puts it at the end of activeStreams if there's still more data
// to be sent and stream has some stream-level flow control.
function (mutable l: &LoopyWriter).process_data() -> (boolean, Error) {
    if l.send_quota == 0 {
        return (true, nil)
    }
    let mutable str = l.active_streams.dequeue()
    if str == nil {
        return (true, nil)
    }
    let reader = &str.reader
    let mutable data_item = assert_as<&DataFrame>(str.itl.peek())
    if not data_item.processing {
        data_item.processing = true
        reader.reset(data_item.data)
        data_item.data.free()
    }
    let is_empty = (data_item.h.length() == 0) and (reader.remaining() == 0)
    let mutable max_size = HTTP2_MAX_FRAME_LEN
    let str_quota = (l.oiws as integer) - str.bytes_out_standing
    if (str_quota <= 0) and not is_empty {
        str.state = WAITING_ON_STREAM_QUOTA
        return (false, nil)
    }
    max_size = min(max_size, max(str_quota, 0))
    max_size = min(max_size, (l.send_quota as integer))
    let h_size = min(max_size, data_item.h.length())
    let d_size = min(max_size - h_size, reader.remaining())
    let remaining_bytes = (data_item.h.length() + reader.remaining()) - h_size - d_size
    let size = h_size + d_size
    l.write_buf = l.write_buf[..<0]
    if h_size > 0 {
        l.write_buf = l.write_buf.appending(data_item.h[..<h_size])
    }
    if d_size > 0 {
        let mutable err: Error = nil
        (l.write_buf, err) = reader.peek(d_size, l.write_buf)
        if err != nil {
            l.logger.errorf("unexpected error while reading Data frame payload: %v", err)
            return (false, err)
        }
    }
    str.wq.replenish(size)
    let mutable end_stream: boolean = false
    if data_item.end_stream and (remaining_bytes == 0) {
        end_stream = true
    }
    if data_item.on_each_write != nil {
        data_item.on_each_write()
    }
    let mutable err_1 = l.framer.write_data(data_item.stream_id, end_stream, l.write_buf)
    reader.discard(d_size)
    if l.write_buf.capacity() > MAX_WRITE_BUF_SIZE {
        l.write_buf = nil
    } else {
        clear(l.write_buf)
    }
    if err_1 != nil {
        return (false, err_1)
    }
    str.bytes_out_standing += size
    l.send_quota -= (size as uint32)
    data_item.h = data_item.h[h_size..]
    if remaining_bytes == 0 {
        reader.close()
        str.itl.dequeue()
    }
    return (false, l.update_stream_after_write(str))
}

function (l: &LoopyWriter).update_stream_after_write(mutable str: &OutStream) -> Error {
    if str.itl.is_empty() {
        str.state = EMPTY
    } else {
        {
            let (trailer, ok) = try_as<&ServerHeaders>(str.itl.peek())
            if ok {
                {
                    let err = l.write_header(trailer.stream_id, trailer.end_stream, trailer.hf, trailer.on_write)
                    if err != nil {
                        return err
                    }
                }
                {
                    let err_1 = l.cleanup_stream_handler(trailer.cleanup)
                    if err_1 != nil {
                        return err_1
                    }
                }
            } else if ((l.oiws as integer) - str.bytes_out_standing) <= 0 {
                str.state = WAITING_ON_STREAM_QUOTA
            } else {
                l.active_streams.enqueue(str)
            }
        }
    }
    return nil
}
