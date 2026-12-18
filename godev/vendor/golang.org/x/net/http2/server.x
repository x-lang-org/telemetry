// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

//x:build !(go1.27 && !http2legacy)

// TODO: turn off the serve goroutine when idle, so
// an idle conn only has the readFrames goroutine active. (which could
// also be optimized probably to pin less memory in crypto/tls). This
// would involve tracking when the serve goroutine is active (atomic
// int32 read/CAS probably?) and starting it up when frames arrive,
// and shutting it down when all handlers exit. the occasional PING
// packets could use time.AfterFunc to call sc.wakeStartServeLoop()
// (which is a no-op if already running) and then queue the PING write
// as normal. The serve loop would then exit in most cases (if no
// Handlers running) and not be woken up again until the PING packet
// returns.

// TODO (maybe): add a mechanism for Handlers to going into
// half-closed-local mode (rw.(io.Closer) test?) but not exit their
// handler, and continue to be able to read from the
// Request.Body. This would be a somewhat semantic change from HTTP/1
// (or at least what we expose in net/http), so I'd probably want to
// add it there too. For now, this package says that returning from
// the Handler ServeHTTP function means you're both done reading and
// done writing, without a way to stop just one or the other.

module http2

import bufio
import bytes
import context
import crypto.rand
import crypto.tls
import errors
import fmt
import io
import log
import math
import net
import net.http
import net.textproto
import net.url
import os
import reflect
import runtime
import slices
import strconv
import strings
import sync
import time
import "golang.org/x/net/http/httpguts"
import "golang.org/x/net/http2/hpack"
import "golang.org/x/net/internal/httpcommon"

const PREFACE_TIMEOUT = 10 * time::SECOND
const FIRST_SETTINGS_TIMEOUT = 2 * time::SECOND
const HANDLER_CHUNK_WRITE_SIZE = 4 << 10
const DEFAULT_MAX_STREAMS = 250
// maxQueuedControlFrames is the maximum number of control frames like
// SETTINGS, PING and RST_STREAM that will be queued for writing before
// the connection is closed to prevent memory exhaustion attacks.
const MAX_QUEUED_CONTROL_FRAMES = 10000

let err_client_disconnected = errors::new("client disconnected")
let err_closed_body = errors::new("body closed by handler")
let err_handler_complete = errors::new("http2: request body closed due to handler exiting")
let err_stream_closed = errors::new("http2: stream closed")

let response_writer_state_pool = sync::Pool { new: function() -> any {
    let mutable rws = &ResponseWriterState {}
    rws.bw = bufio::new_writer_size(ChunkWriter { rws: rws }, HANDLER_CHUNK_WRITE_SIZE)
    return rws
} }

// Test hooks.
let mutable test_hook_on_conn: () -> unit
let mutable test_hook_get_server_conn: (&ServerConn) -> unit
let mutable test_hook_on_panic_mu: &sync::Mutex
let mutable test_hook_on_panic: (sc: &ServerConn, panic_val: any) -> boolean

struct ServerInternalState {
    mu: sync::Mutex,
    active_conns: {&ServerConn: struct {}},
    err_chan_pool: sync::Pool,
    test_new_conn: (&ServerConn) -> unit,
}

function (mutable s: &ServerInternalState).register_conn(sc: &ServerConn) {
    if s == nil {
        return
    }
    s.mu.lock()
    s.active_conns[sc] = struct {} {}
    s.mu.unlock()
}

function (s: &ServerInternalState).unregister_conn(sc: &ServerConn) {
    if s == nil {
        return
    }
    s.mu.lock()
    s.active_conns.remove(sc)
    s.mu.unlock()
}

function (s: &ServerInternalState).start_graceful_shutdown() {
    if s == nil {
        return
    }
    s.mu.lock()
    for (sc, _) in s.active_conns {
        sc.start_graceful_shutdown()
    }
    s.mu.unlock()
}

// Global error channel pool used for uninitialized Servers.
// We use a per-Server pool when possible to avoid using channels across synctest bubbles.
let err_chan_pool = sync::Pool { new: function() -> any {
    return Channel<Error>::new(1)
} }

function (s: &ServerInternalState).get_err_chan() -> Channel<Error> {
    if s == nil {
        return assert_as<Channel<Error>>(err_chan_pool.get())
    }
    return assert_as<Channel<Error>>(s.err_chan_pool.get())
}

function (s: &ServerInternalState).put_err_chan(ch: Channel<Error>) {
    if s == nil {
        err_chan_pool.put(ch)
        return
    }
    s.err_chan_pool.put(ch)
}

function configure_server_1(mutable s: &http::Server, mutable conf: &Server) -> Error {
    if s == nil {
        panic("nil *http.Server")
    }
    if conf == nil {
        conf = &Server {}
    }
    conf.state = &ServerInternalState { active_conns: ({&ServerConn: struct {}})::new(), err_chan_pool: sync::Pool { new: function() -> any {
        return Channel<Error>::new(1)
    } } }
    {
        let (h1, mutable h2) = (s, conf)
        if h2.idle_timeout == 0 {
            if h1.idle_timeout != 0 {
                h2.idle_timeout = h1.idle_timeout
            } else {
                h2.idle_timeout = h1.read_timeout
            }
        }
    }
    s.register_on_shutdown(conf.state.start_graceful_shutdown)
    if s.tls_config == nil {
        s.tls_config = &tls::Config {}
    } else if (s.tls_config.cipher_suites != nil) and (s.tls_config.min_version < tls::VERSION_TLS13) {
        let mutable have_required = false
        for cs in s.tls_config.cipher_suites {
            when cs is {
                tls::TLS_ECDHE_RSA_WITH_AES_128_GCM_SHA256 | tls::TLS_ECDHE_ECDSA_WITH_AES_128_GCM_SHA256 => {
                    have_required = true
                }
            }
        }
        if not have_required {
            return fmt::errorf("http2: TLSConfig.CipherSuites is missing an HTTP/2-required AES_128_GCM_SHA256 cipher (need at least one of TLS_ECDHE_RSA_WITH_AES_128_GCM_SHA256 or TLS_ECDHE_ECDSA_WITH_AES_128_GCM_SHA256)")
        }
    }
    s.tls_config.prefer_server_cipher_suites = true
    if not str_slice_contains(s.tls_config.next_protos, NEXT_PROTO_TLS) {
        s.tls_config.next_protos = s.tls_config.next_protos.appending(NEXT_PROTO_TLS)
    }
    if not str_slice_contains(s.tls_config.next_protos, "http/1.1") {
        s.tls_config.next_protos = s.tls_config.next_protos.appending("http/1.1")
    }
    if s.tls_next_proto == nil {
        s.tls_next_proto = ({string: (&http::Server, &tls::Conn, http::Handler) -> unit})::new()
    }
    let proto_handler = function(hs: &http::Server, c: net::Conn, h: http::Handler, saw_client_preface: boolean) {
        if test_hook_on_conn != nil {
            test_hook_on_conn()
        }
        let mutable ctx: context::Context = nil
        interface BaseContexter {
            function base_context() -> context::Context
        }
        {
            let (bc, ok) = try_as<BaseContexter>(h)
            if ok {
                ctx = bc.base_context()
            }
        }
        conf.serve_conn(c, &ServeConnOpts { context_field: ctx, handler_field: h, base_config_field: hs, saw_client_preface: saw_client_preface })
    }
    s.tls_next_proto[NEXT_PROTO_TLS] = function(hs_1: &http::Server, c_1: &tls::Conn, h_1: http::Handler) {
        proto_handler(hs_1, c_1, h_1, false)
    }
    s.tls_next_proto[NEXT_PROTO_UNENCRYPTED_HTTP2] = function(hs_2: &http::Server, c_2: &tls::Conn, h_2: http::Handler) {
        let (nc, err) = unencrypted_net_conn_from_tls_conn(c_2)
        if err != nil {
            {
                let lg = hs_2.error_log
                if lg != nil {
                    lg.print(err)
                } else {
                    log::print(err)
                }
            }
            concurrently { c_2.close() }
            return
        }
        proto_handler(hs_2, nc, h_2, true)
    }
    return nil
}

function (s: &Server).serve_conn_1(c: net::Conn, mutable opts: &ServeConnOpts, newf: (&ServerConn) -> unit) {
    let (base_ctx, cancel) = server_conn_base_context(c, opts)
    defer cancel()
    let http1srv = opts.base_config()
    let conf = config_from_server(http1srv, s)
    let mutable sc = &ServerConn { srv: s, hs: http1srv, conn: c, base_ctx: base_ctx, remote_addr_str: c.remote_addr().string(), bw: new_buffered_writer(c, conf.write_byte_timeout), handler: opts.handler(), streams: ({uint32: &Stream})::new(), read_frame_ch: Channel<ReadFrameResult>::new(), want_write_frame_ch: Channel<FrameWriteRequest>::new(8), serve_msg_ch: Channel<any>::new(8), wrote_frame_ch: Channel<FrameWriteResult>::new(1), body_read_ch: Channel<BodyReadMsg>::new(), done_serving: Channel<struct {}>::new(), client_max_streams: math::MAX_UINT32, adv_max_streams: conf.max_concurrent_streams, initial_stream_recv_window_size: conf.max_upload_buffer_per_stream, max_frame_size: INITIAL_MAX_FRAME_SIZE, ping_timeout: conf.ping_timeout, count_error_func: conf.count_error, serve_g: new_goroutine_lock(), push_enabled: true, saw_client_preface: opts.saw_client_preface }
    if newf != nil {
        newf(sc)
    }
    if (s.state != nil) and (s.state.test_new_conn != nil) {
        s.state.test_new_conn(sc)
    }
    s.state.register_conn(sc)
    defer s.state.unregister_conn(sc)
    if sc.hs.write_timeout > 0 {
        sc.conn.set_write_deadline(time::Time {})
    }
    when {
        (s.new_write_scheduler != nil) => {
            sc.write_sched = s.new_write_scheduler()
        }
        client_priority_disabled(http1srv) => {
            sc.write_sched = new_round_robin_write_scheduler()
        }
        _ => {
            sc.write_sched = new_priority_write_scheduler_rfc9218()
        }
    }
    sc.flow.init_1()
    sc.inflow.init_1(INITIAL_WINDOW_SIZE)
    sc.hpack_encoder = hpack::new_encoder(&sc.header_write_buf)
    sc.hpack_encoder.set_max_dynamic_table_size_limit(conf.max_encoder_header_table_size)
    let mutable fr = new_framer(sc.bw, c)
    if conf.count_error != nil {
        fr.count_error = conf.count_error
    }
    fr.read_meta_headers = hpack::new_decoder(conf.max_decoder_header_table_size, nil)
    fr.max_header_list_size = sc.max_header_list_size_1()
    fr.set_max_read_frame_size(conf.max_read_frame_size)
    sc.framer_field = fr
    {
        let (tc, ok) = try_as<ConnectionStater>(c)
        if ok {
            sc.tls_state = &tls::ConnectionState {}
            *sc.tls_state = tc.connection_state()
            if sc.tls_state.version < tls::VERSION_TLS12 {
                sc.reject_conn(ERR_CODE_INADEQUATE_SECURITY, "TLS version too low")
                return
            }
            if sc.tls_state.server_name == "" {
            }
            if not conf.permit_prohibited_cipher_suites and is_bad_cipher(sc.tls_state.cipher_suite) {
                sc.reject_conn(ERR_CODE_INADEQUATE_SECURITY, fmt::sprintf("Prohibited TLS 1.2 Cipher Suite: %x", sc.tls_state.cipher_suite))
                return
            }
        }
    }
    if opts.settings != nil {
        let mutable fr_1 = &SettingsFrame { FrameHeader: FrameHeader { valid: true }, p: opts.settings }
        {
            let err = fr_1.foreach_setting(sc.process_setting)
            if err != nil {
                sc.reject_conn(ERR_CODE_PROTOCOL, "invalid settings")
                return
            }
        }
        opts.settings = nil
    }
    {
        let hook = test_hook_get_server_conn
        if hook != nil {
            hook(sc)
        }
    }
    if opts.upgrade_request != nil {
        sc.upgrade_request(opts.upgrade_request)
        opts.upgrade_request = nil
    }
    sc.serve(conf)
}

function (sc: &ServerConn).reject_conn(err: ErrCode, debug: string) {
    sc.vlogf("http2: server rejecting conn: %v, %s", err, debug)
    sc.framer_field.write_go_away(0, err, (debug as [byte]))
    sc.bw.flush()
    sc.conn.close()
}

struct ServerConn {
    srv: &Server,
    hs: &http::Server,
    conn: net::Conn,
    bw: &BufferedWriter,
    handler: http::Handler,
    base_ctx: context::Context,
    framer_field: &Framer,
    done_serving: Channel<struct {}>,
    read_frame_ch: Channel<ReadFrameResult>,
    want_write_frame_ch: Channel<FrameWriteRequest>,
    wrote_frame_ch: Channel<FrameWriteResult>,
    body_read_ch: Channel<BodyReadMsg>,
    serve_msg_ch: Channel<any>,
    flow: ConnOutflow,
    inflow: Inflow,
    tls_state: &tls::ConnectionState,
    remote_addr_str: string,
    write_sched: WriteScheduler,
    count_error_func: (err_type: string) -> unit,
    serve_g: GoroutineLock,
    push_enabled: boolean,
    saw_client_preface: boolean,
    saw_first_settings: boolean,
    need_to_send_settings_ack: boolean,
    unacked_settings: integer,
    pending_encoder_table_size: boolean,
    encoder_table_size_min: uint32,
    encoder_table_size: uint32,
    queued_control_frames: integer,
    client_max_streams: uint32,
    adv_max_streams: uint32,
    cur_client_streams: uint32,
    cur_pushed_streams: uint32,
    cur_handlers: uint32,
    max_client_stream_id: uint32,
    max_push_promise_id: uint32,
    streams: {uint32: &Stream},
    unstarted_handlers: [UnstartedHandler],
    initial_stream_recv_window_size: int32,
    max_frame_size: int32,
    peer_max_header_list_size: uint32,
    canon_header: {string: string},
    canon_header_keys_size: integer,
    writing_frame: boolean,
    writing_frame_async: boolean,
    needs_frame_flush: boolean,
    in_go_away: boolean,
    in_frame_schedule_loop: boolean,
    need_to_send_go_away: boolean,
    ping_sent: boolean,
    sent_ping_data: [byte; 8],
    go_away_code: ErrCode,
    shutdown_timer: &time::Timer,
    idle_timer: &time::Timer,
    read_idle_timeout: time::Duration,
    ping_timeout: time::Duration,
    read_idle_timer: &time::Timer,
    header_write_buf: bytes::Buffer,
    hpack_encoder: &hpack::Encoder,
    shutdown_once: sync::Once,
    has_intermediary: boolean,
    priority_aware: boolean,
}

function (sc: &ServerConn).write_sched_ignores_rfc7540() -> boolean {
    when sc.write_sched is {
        &PriorityWriteSchedulerRFC9218 => {
            return true
        }
        &RandomWriteScheduler => {
            return true
        }
        &RoundRobinWriteScheduler => {
            return true
        }
        _ => {
            return false
        }
    }
}

function (sc: &ServerConn).max_header_list_size_1() -> uint32 {
    let mutable n = sc.hs.max_header_bytes
    if n <= 0 {
        n = http::DEFAULT_MAX_HEADER_BYTES
    }
    return (adjust_http1_max_header_size((n as int64)) as uint32)
}

function (sc: &ServerConn).cur_open_streams() -> uint32 {
    sc.serve_g.check()
    return sc.cur_client_streams + sc.cur_pushed_streams
}

// stream represents a stream. This is the minimal metadata needed by
// the serve goroutine. Most of the actual stream state is owned by
// the http.Handler's goroutine in the responseWriter. Because the
// responseWriter's responseWriterState is recycled at the end of a
// handler, this struct intentionally has no pointer to the
// *responseWriter{,State} itself, as the Handler ending nils out the
// responseWriter's state field.
struct Stream {
    sc: &ServerConn,
    id: uint32,
    body: &Pipe,
    req_body: &RequestBody,
    cw: CloseWaiter,
    ctx: context::Context,
    cancel_ctx: () -> unit,
    body_bytes: int64,
    decl_body_bytes: int64,
    flow: Outflow,
    inflow: Inflow,
    state: StreamState,
    reset_queued: boolean,
    got_trailer_header: boolean,
    wrote_headers: boolean,
    read_deadline: &time::Timer,
    write_deadline: &time::Timer,
    close_err: Error,
    trailer: http::Header,
    req_trailer: http::Header,
}

export function (sc: &ServerConn).framer() -> &Framer {
    return sc.framer_field
}

export function (sc: &ServerConn).close_conn() -> Error {
    return sc.conn.close()
}

export function (sc: &ServerConn).flush() -> Error {
    return sc.bw.flush()
}

export function (sc: &ServerConn).header_encoder() -> (&hpack::Encoder, &bytes::Buffer) {
    return (sc.hpack_encoder, &sc.header_write_buf)
}

function (sc: &ServerConn).state_1(stream_id: uint32) -> (StreamState, &Stream) {
    sc.serve_g.check()
    {
        let (st, ok) = sc.streams[stream_id]
        if ok {
            return (st.state, st)
        }
    }
    if (stream_id % 2) == 1 {
        if stream_id <= sc.max_client_stream_id {
            return (STATE_CLOSED, nil)
        }
    } else {
        if stream_id <= sc.max_push_promise_id {
            return (STATE_CLOSED, nil)
        }
    }
    return (STATE_IDLE, nil)
}

// setConnState calls the net/http ConnState hook for this connection, if configured.
// Note that the net/http package does StateNew and StateClosed for us.
// There is currently no plan for StateHijacked or hijacking HTTP/2 connections.
function (sc: &ServerConn).set_conn_state(state: http::ConnState) {
    if sc.hs.conn_state != nil {
        sc.hs.conn_state(sc.conn, state)
    }
}

function (sc: &ServerConn).vlogf(format: string, args: [any]...) {
    if verbose_logs {
        sc.logf(format, args...)
    }
}

function (sc: &ServerConn).logf(format: string, args: [any]...) {
    {
        let lg = sc.hs.error_log
        if lg != nil {
            lg.printf(format, args...)
        } else {
            log::printf(format, args...)
        }
    }
}

// errno returns v's underlying uintptr, else 0.
//
// TODO: remove this helper function once http2 can use build
// tags. See comment in isClosedConnError.
function errno(v: Error) -> uintptr {
    {
        let rv = reflect::value_of(v)
        if rv.kind() == reflect::UINTPTR {
            return (rv.uint() as uintptr)
        }
    }
    return 0
}

// isClosedConnError reports whether err is an error from use of a closed
// network connection.
function is_closed_conn_error(err: Error) -> boolean {
    if err == nil {
        return false
    }
    if errors::is(err, net::err_closed) {
        return true
    }
    if runtime::GOOS == "windows" {
        {
            let (oe, ok) = try_as<&net::OpError>(err)
            if ok and (oe.op == "read") {
                {
                    let (se, ok_1) = try_as<&os::SyscallError>(oe.err)
                    if ok_1 and (se.syscall == "wsarecv") {
                        const WSAECONNABORTED = 10053
                        const WSAECONNRESET = 10054
                        {
                            let n = errno(se.err)
                            if (n == WSAECONNRESET) or (n == WSAECONNABORTED) {
                                return true
                            }
                        }
                    }
                }
            }
        }
    }
    return false
}

function (sc: &ServerConn).condlogf(err: Error, format: string, args: [any]...) {
    if err == nil {
        return
    }
    if (err == io::eof) or (err == io::err_unexpected_eof) or is_closed_conn_error(err) or (err == err_preface_timeout) {
        sc.vlogf(format, args...)
    } else {
        sc.logf(format, args...)
    }
}

// maxCachedCanonicalHeadersKeysSize is an arbitrarily-chosen limit on the size
// of the entries in the canonHeader cache.
// This should be larger than the size of unique, uncommon header keys likely to
// be sent by the peer, while not so high as to permit unreasonable memory usage
// if the peer sends an unbounded number of unique header keys.
const MAX_CACHED_CANONICAL_HEADERS_KEYS_SIZE = 2048

function (mutable sc: &ServerConn).canonical_header(v: string) -> string {
    sc.serve_g.check()
    let (mutable cv, mutable ok) = httpcommon::cached_canonical_header(v)
    if ok {
        return cv
    }
    (cv, ok) = sc.canon_header[v]
    if ok {
        return cv
    }
    if sc.canon_header == nil {
        sc.canon_header = ({string: string})::new()
    }
    cv = http::canonical_header_key(v)
    let size = 100 + (v.length() * 2)
    if (sc.canon_header_keys_size + size) <= MAX_CACHED_CANONICAL_HEADERS_KEYS_SIZE {
        sc.canon_header[v] = cv
        sc.canon_header_keys_size += size
    }
    return cv
}

struct ReadFrameResult {
    f: Frame,
    err: Error,
    read_more: () -> unit,
}

// readFrames is the loop that reads incoming frames.
// It takes care to only read one frame at a time, blocking until the
// consumer is done with the frame.
// It's run on its own goroutine.
function (mutable sc: &ServerConn).read_frames() {
    let mutable gate = Channel<struct {}>::new()
    let gate_done = function() {
        gate.send(struct {} {})
    }
    loop {
        let (f, err) = sc.framer_field.read_frame()
        wait race {
            sc.read_frame_ch.send(ReadFrameResult { f: f, err: err, read_more: gate_done }) => {
            }
            sc.done_serving.receive() => {
                return
            }
        }
        wait race {
            gate.receive() => {
            }
            sc.done_serving.receive() => {
                return
            }
        }
        if terminal_read_frame_error(err) {
            return
        }
    }
}

// frameWriteResult is the message passed from writeFrameAsync to the serve goroutine.
struct FrameWriteResult {
    _: Incomparable,
    wr: FrameWriteRequest,
    err: Error,
}

// writeFrameAsync runs in its own goroutine and writes a single frame
// and then reports when it's done.
// At most one goroutine can be running writeFrameAsync at a time per
// serverConn.
function (mutable sc: &ServerConn).write_frame_async(wr: FrameWriteRequest, wd: &WriteData) {
    let mutable err: Error = nil
    if wd == nil {
        err = wr.write.write_frame(sc)
    } else {
        err = sc.framer_field.end_write()
    }
    sc.wrote_frame_ch.send(FrameWriteResult { wr: wr, err: err })
}

function (sc: &ServerConn).close_all_streams_on_conn_close() {
    sc.serve_g.check()
    for (_, st) in sc.streams {
        sc.close_stream_1(st, err_client_disconnected)
    }
}

function (sc: &ServerConn).stop_shutdown_timer() {
    sc.serve_g.check()
    {
        let t = sc.shutdown_timer
        if t != nil {
            t.stop()
        }
    }
}

function (sc: &ServerConn).note_panic() {
    if test_hook_on_panic_mu != nil {
        test_hook_on_panic_mu.lock()
        defer test_hook_on_panic_mu.unlock()
    }
    if test_hook_on_panic != nil {
        {
            let e = recover()
            if e != nil {
                if test_hook_on_panic(sc, e) {
                    panic(e)
                }
            }
        }
    }
}

function (mutable sc: &ServerConn).serve(conf: Http2Config) {
    sc.serve_g.check()
    defer sc.note_panic()
    defer sc.conn.close()
    defer sc.close_all_streams_on_conn_close()
    defer sc.stop_shutdown_timer()
    defer close(sc.done_serving)
    if verbose_logs {
        sc.vlogf("http2: server connection from %v on %p", sc.conn.remote_addr(), sc.hs)
    }
    let mutable settings = WriteSettings { Setting { id: SETTING_MAX_FRAME_SIZE, val: conf.max_read_frame_size }, Setting { id: SETTING_MAX_CONCURRENT_STREAMS, val: sc.adv_max_streams }, Setting { id: SETTING_MAX_HEADER_LIST_SIZE, val: sc.max_header_list_size_1() }, Setting { id: SETTING_HEADER_TABLE_SIZE, val: conf.max_decoder_header_table_size }, Setting { id: SETTING_INITIAL_WINDOW_SIZE, val: (sc.initial_stream_recv_window_size as uint32) } }
    if not disable_extended_connect_protocol {
        settings = settings.appending(Setting { id: SETTING_ENABLE_CONNECT_PROTOCOL, val: 1 })
    }
    if sc.write_sched_ignores_rfc7540() {
        settings = settings.appending(Setting { id: SETTING_NO_RFC7540_PRIORITIES, val: 1 })
    }
    sc.write_frame(FrameWriteRequest { write: settings })
    sc.unacked_settings += 1
    {
        let diff = conf.max_upload_buffer_per_connection - INITIAL_WINDOW_SIZE
        if diff > 0 {
            sc.send_window_update(nil, (diff as integer))
        }
    }
    {
        let err = sc.read_preface()
        if err != nil {
            sc.condlogf(err, "http2: server: error reading preface from client %v: %v", sc.conn.remote_addr(), err)
            return
        }
    }
    sc.set_conn_state(http::STATE_ACTIVE)
    sc.set_conn_state(http::STATE_IDLE)
    if sc.srv.idle_timeout > 0 {
        sc.idle_timer = time::after_func(sc.srv.idle_timeout, sc.on_idle_timer)
        defer sc.idle_timer.stop()
    }
    if conf.send_ping_timeout > 0 {
        sc.read_idle_timeout = conf.send_ping_timeout
        sc.read_idle_timer = time::after_func(conf.send_ping_timeout, sc.on_read_idle_timer)
        defer sc.read_idle_timer.stop()
    }
    concurrently { sc.read_frames() }
    let mutable settings_timer = time::after_func(FIRST_SETTINGS_TIMEOUT, sc.on_settings_timer)
    defer settings_timer.stop()
    let mutable last_frame_time = time::now()
    let mutable loop_num = 0
    loop {
        loop_num += 1
        wait race {
            let wr = sc.want_write_frame_ch.receive() => {
                {
                    let (se, ok) = try_as<StreamError>(wr.write)
                    if ok {
                        sc.reset_stream(se)
                        break
                    }
                }
                sc.write_frame(wr)
            }
            let res = sc.wrote_frame_ch.receive() => {
                sc.wrote_frame(res)
            }
            let res_1 = sc.read_frame_ch.receive() => {
                last_frame_time = time::now()
                if sc.writing_frame_async {
                    wait race {
                        let wrote_res = sc.wrote_frame_ch.receive() => {
                            sc.wrote_frame(wrote_res)
                        }
                        _ => {
                        }
                    }
                }
                if not sc.process_frame_from_reader(res_1) {
                    return
                }
                res_1.read_more()
                if settings_timer != nil {
                    settings_timer.stop()
                    settings_timer = nil
                }
            }
            let m = sc.body_read_ch.receive() => {
                sc.note_body_read(m.st, m.n)
            }
            let msg = sc.serve_msg_ch.receive() => {
                when msg is {
                    (integer) -> unit as v => {
                        v(loop_num)
                    }
                    &ServerMessage as v => {
                        when v is {
                            settings_timer_msg => {
                                sc.logf("timeout waiting for SETTINGS frames from %v", sc.conn.remote_addr())
                                return
                            }
                            idle_timer_msg => {
                                sc.vlogf("connection is idle")
                                sc.go_away(ERR_CODE_NO)
                            }
                            read_idle_timer_msg => {
                                sc.handle_ping_timer(last_frame_time)
                            }
                            shutdown_timer_msg => {
                                sc.vlogf("GOAWAY close timer fired; closing conn from %v", sc.conn.remote_addr())
                                return
                            }
                            graceful_shutdown_msg => {
                                sc.start_graceful_shutdown_internal()
                            }
                            handler_done_msg => {
                                sc.handler_done()
                            }
                            _ => {
                                panic("unknown timer")
                            }
                        }
                    }
                    &StartPushRequest as v => {
                        sc.start_push(v)
                    }
                    (&ServerConn) -> unit as v => {
                        v(sc)
                    }
                    _ => {
                        let v = msg
                        panic(fmt::sprintf("unexpected type %T", v))
                    }
                }
            }
        }
        if sc.queued_control_frames > MAX_QUEUED_CONTROL_FRAMES {
            sc.vlogf("http2: too many control frames in send queue, closing connection")
            return
        }
        let sent_go_away = sc.in_go_away and not sc.need_to_send_go_away and not sc.writing_frame
        let graceful_shutdown_complete = (sc.go_away_code == ERR_CODE_NO) and (sc.cur_open_streams() == 0)
        if sent_go_away and (sc.shutdown_timer == nil) and ((sc.go_away_code != ERR_CODE_NO) or graceful_shutdown_complete) {
            sc.shut_down_in(go_away_timeout)
        }
    }
}

function (mutable sc: &ServerConn).handle_ping_timer(last_frame_read_time: time::Time) {
    if sc.ping_sent {
        sc.logf("timeout waiting for PING response")
        {
            let f = sc.count_error_func
            if f != nil {
                f("conn_close_lost_ping")
            }
        }
        sc.conn.close()
        return
    }
    let ping_at = last_frame_read_time.add(sc.read_idle_timeout)
    let now = time::now()
    if ping_at.after(now) {
        sc.read_idle_timer.reset(ping_at.sub(now))
        return
    }
    sc.ping_sent = true
    (_, _) = rand::read(sc.sent_ping_data[..])
    sc.write_frame(FrameWriteRequest { write: &WritePing { data: sc.sent_ping_data } })
    sc.read_idle_timer.reset(sc.ping_timeout)
}

type ServerMessage = integer

// Message values sent to serveMsgCh.
let settings_timer_msg = new(ServerMessage)
let idle_timer_msg = new(ServerMessage)
let read_idle_timer_msg = new(ServerMessage)
let shutdown_timer_msg = new(ServerMessage)
let graceful_shutdown_msg = new(ServerMessage)
let handler_done_msg = new(ServerMessage)

function (sc: &ServerConn).on_settings_timer() {
    sc.send_serve_msg(settings_timer_msg)
}

function (sc: &ServerConn).on_idle_timer() {
    sc.send_serve_msg(idle_timer_msg)
}

function (sc: &ServerConn).on_read_idle_timer() {
    sc.send_serve_msg(read_idle_timer_msg)
}

function (sc: &ServerConn).on_shutdown_timer() {
    sc.send_serve_msg(shutdown_timer_msg)
}

function (mutable sc: &ServerConn).send_serve_msg(msg: any) {
    sc.serve_g.check_not_on()
    wait race {
        sc.serve_msg_ch.send(msg) => {
        }
        sc.done_serving.receive() => {
        }
    }
}

let err_preface_timeout = errors::new("timeout waiting for client preface")

// readPreface reads the ClientPreface greeting from the peer or
// returns errPrefaceTimeout on timeout, or an error if the greeting
// is invalid.
function (sc: &ServerConn).read_preface() -> Error {
    if sc.saw_client_preface {
        return nil
    }
    let mutable errc = Channel<Error>::new(1)
    concurrently { function() {
        let buf = ([byte])::with_length(CLIENT_PREFACE.length())
        {
            let (_, err) = io::read_full(sc.conn, buf)
            if err != nil {
                errc.send(err)
            } else if not bytes::equal(buf, client_preface) {
                errc.send(fmt::errorf("bogus greeting %q", buf))
            } else {
                errc.send(nil)
            }
        }
    }() }
    let timer = time::new_timer(PREFACE_TIMEOUT)
    defer timer.stop()
    wait race {
        timer.c.receive() => {
            return err_preface_timeout
        }
        let err_1 = errc.receive() => {
            if err_1 == nil {
                if verbose_logs {
                    sc.vlogf("http2: server: client %v said hello", sc.conn.remote_addr())
                }
            }
            return err_1
        }
    }
}

let write_data_pool = sync::Pool { new: function() -> any {
    return &WriteData {}
} }

// writeDataFromHandler writes DATA response frames from a handler on
// the given stream.
function (sc: &ServerConn).write_data_from_handler(stream: &Stream, data: [byte], end_stream: boolean) -> Error {
    let ch = sc.srv.state.get_err_chan()
    let write_arg = assert_as<&WriteData>(write_data_pool.get())
    *write_arg = WriteData { stream_id: stream.id, p: data, end_stream: end_stream }
    let mutable err = sc.write_frame_from_handler(FrameWriteRequest { write: write_arg, stream: stream, done: ch })
    if err != nil {
        return err
    }
    let mutable frame_write_done: boolean = false
    wait race {
        err = ch.receive() => {
            frame_write_done = true
        }
        sc.done_serving.receive() => {
            return err_client_disconnected
        }
        stream.cw.receive() => {
            wait race {
                err = ch.receive() => {
                    frame_write_done = true
                }
                _ => {
                    return err_stream_closed
                }
            }
        }
    }
    sc.srv.state.put_err_chan(ch)
    if frame_write_done {
        write_data_pool.put(write_arg)
    }
    return err
}

// writeFrameFromHandler sends wr to sc.wantWriteFrameCh, but aborts
// if the connection has gone away.
//
// This must not be run from the serve goroutine itself, else it might
// deadlock writing to sc.wantWriteFrameCh (which is only mildly
// buffered and is read by serve itself). If you're on the serve
// goroutine, call writeFrame instead.
function (mutable sc: &ServerConn).write_frame_from_handler(wr: FrameWriteRequest) -> Error {
    sc.serve_g.check_not_on()
    wait race {
        sc.want_write_frame_ch.send(wr) => {
            return nil
        }
        sc.done_serving.receive() => {
            return err_client_disconnected
        }
    }
}

// writeFrame schedules a frame to write and sends it if there's nothing
// already being written.
//
// There is no pushback here (the serve goroutine never blocks). It's
// the http.Handlers that block, waiting for their previous frames to
// make it onto the wire
//
// If you're not on the serve goroutine, use writeFrameFromHandler instead.
function (mutable sc: &ServerConn).write_frame(mutable wr: FrameWriteRequest) {
    sc.serve_g.check()
    let mutable ignore_write: boolean = false
    if wr.stream_id() != 0 {
        let (_, is_reset) = try_as<StreamError>(wr.write)
        {
            let (state, _) = sc.state_1(wr.stream_id())
            if (state == STATE_CLOSED) and not is_reset {
                ignore_write = true
            }
        }
    }
    when wr.write is {
        &WriteResHeaders => {
            wr.stream.wrote_headers = true
        }
        Write100ContinueHeadersFrame => {
            if wr.stream.wrote_headers {
                if wr.done != nil {
                    panic("wr.done != nil for write100ContinueHeadersFrame")
                }
                ignore_write = true
            }
        }
    }
    if not ignore_write {
        if wr.is_control() {
            sc.queued_control_frames += 1
            if sc.queued_control_frames < 0 {
                sc.conn.close()
            }
        }
        sc.write_sched.push(wr)
    }
    sc.schedule_frame_write()
}

// startFrameWrite starts a goroutine to write wr (in a separate
// goroutine since that might block on the network), and updates the
// serve goroutine's state about the world, updated from info in wr.
function (mutable sc: &ServerConn).start_frame_write(wr: FrameWriteRequest) {
    sc.serve_g.check()
    if sc.writing_frame {
        panic("internal error: can only be writing one frame at a time")
    }
    let st = wr.stream
    if st != nil {
        when st.state is {
            STATE_HALF_CLOSED_LOCAL => {
                when wr.write is {
                    StreamError | HandlerPanicRST | WriteWindowUpdate => {
                    }
                    _ => {
                        panic(fmt::sprintf("internal error: attempt to send frame on a half-closed-local stream: %v", wr))
                    }
                }
            }
            STATE_CLOSED => {
                panic(fmt::sprintf("internal error: attempt to send frame on a closed stream: %v", wr))
            }
        }
    }
    {
        let (mutable wpp, ok) = try_as<&WritePushPromise>(wr.write)
        if ok {
            let mutable err: Error = nil
            (wpp.promised_id, err) = wpp.allocate_promised_id()
            if err != nil {
                sc.writing_frame_async = false
                wr.reply_to_writer(err)
                return
            }
        }
    }
    sc.writing_frame = true
    sc.needs_frame_flush = true
    if sc.pending_encoder_table_size {
        sc.pending_encoder_table_size = false
        sc.hpack_encoder.set_max_dynamic_table_size(sc.encoder_table_size_min)
        sc.hpack_encoder.set_max_dynamic_table_size(sc.encoder_table_size)
    }
    if wr.write.stays_within_buffer(sc.bw.available()) {
        sc.writing_frame_async = false
        let mutable err_1 = wr.write.write_frame(sc)
        sc.wrote_frame(FrameWriteResult { wr: wr, err: err_1 })
    } else {
        {
            let (wd, ok_1) = try_as<&WriteData>(wr.write)
            if ok_1 {
                sc.framer_field.start_write_data_padded(wd.stream_id, wd.end_stream, wd.p, nil)
                sc.writing_frame_async = true
                concurrently { sc.write_frame_async(wr, wd) }
            } else {
                sc.writing_frame_async = true
                concurrently { sc.write_frame_async(wr, nil) }
            }
        }
    }
}

// errHandlerPanicked is the error given to any callers blocked in a read from
// Request.Body when the main goroutine panics. Since most handlers read in the
// main ServeHTTP goroutine, this will show up rarely.
let err_handler_panicked = errors::new("http2: handler panicked")

// wroteFrame is called on the serve goroutine with the result of
// whatever happened on writeFrameAsync.
function (mutable sc: &ServerConn).wrote_frame(res: FrameWriteResult) {
    sc.serve_g.check()
    if not sc.writing_frame {
        panic("internal error: expected to be already writing a frame")
    }
    sc.writing_frame = false
    sc.writing_frame_async = false
    if res.err != nil {
        sc.conn.close()
    }
    let wr = res.wr
    if write_ends_stream(wr.write) {
        let mutable st = wr.stream
        if st == nil {
            panic("internal error: expecting non-nil stream")
        }
        when st.state is {
            STATE_OPEN => {
                st.state = STATE_HALF_CLOSED_LOCAL
                sc.reset_stream(stream_error(st.id, ERR_CODE_NO))
            }
            STATE_HALF_CLOSED_REMOTE => {
                sc.close_stream_1(st, err_handler_complete)
            }
        }
    } else {
        when wr.write is {
            StreamError as v => {
                {
                    let (mutable st_1, ok) = sc.streams[v.stream_id]
                    if ok {
                        sc.close_stream_1(st_1, v)
                    }
                }
            }
            HandlerPanicRST => {
                sc.close_stream_1(wr.stream, err_handler_panicked)
            }
        }
    }
    wr.reply_to_writer(res.err)
    sc.schedule_frame_write()
}

// scheduleFrameWrite tickles the frame writing scheduler.
//
// If a frame is already being written, nothing happens. This will be called again
// when the frame is done being written.
//
// If a frame isn't being written and we need to send one, the best frame
// to send is selected by writeSched.
//
// If a frame isn't being written and there's nothing else to send, we
// flush the write buffer.
function (mutable sc: &ServerConn).schedule_frame_write() {
    sc.serve_g.check()
    if sc.writing_frame or sc.in_frame_schedule_loop {
        return
    }
    sc.in_frame_schedule_loop = true
    while not sc.writing_frame_async {
        if sc.flow.flow_err and (not sc.in_go_away or (sc.go_away_code == ERR_CODE_NO)) {
            sc.in_go_away = true
            sc.need_to_send_go_away = true
            sc.go_away_code = ERR_CODE_FLOW_CONTROL
        }
        if sc.need_to_send_go_away {
            sc.need_to_send_go_away = false
            sc.start_frame_write(FrameWriteRequest { write: &WriteGoAway { max_stream_id: sc.max_client_stream_id, code: sc.go_away_code } })
            continue
        }
        if sc.need_to_send_settings_ack {
            sc.need_to_send_settings_ack = false
            sc.start_frame_write(FrameWriteRequest { write: WriteSettingsAck {} })
            continue
        }
        if not sc.in_go_away or (sc.go_away_code == ERR_CODE_NO) {
            {
                let (wr, ok) = sc.write_sched.pop()
                if ok {
                    if wr.is_control() {
                        sc.queued_control_frames -= 1
                    }
                    sc.start_frame_write(wr)
                    continue
                }
            }
            if sc.flow.flow_err {
                continue
            }
        }
        if sc.needs_frame_flush {
            sc.start_frame_write(FrameWriteRequest { write: FlushFrameWriter {} })
            sc.needs_frame_flush = false
            continue
        }
        break
    }
    sc.in_frame_schedule_loop = false
}

// startGracefulShutdown gracefully shuts down a connection. This
// sends GOAWAY with ErrCodeNo to tell the client we're gracefully
// shutting down. The connection isn't closed until all current
// streams are done.
//
// startGracefulShutdown returns immediately; it does not wait until
// the connection has shut down.
function (sc: &ServerConn).start_graceful_shutdown() {
    sc.serve_g.check_not_on()
    sc.shutdown_once.do(function() {
        sc.send_serve_msg(graceful_shutdown_msg)
    })
}

// After sending GOAWAY with an error code (non-graceful shutdown), the
// connection will close after goAwayTimeout.
//
// If we close the connection immediately after sending GOAWAY, there may
// be unsent data in our kernel receive buffer, which will cause the kernel
// to send a TCP RST on close() instead of a FIN. This RST will abort the
// connection immediately, whether or not the client had received the GOAWAY.
//
// Ideally we should delay for at least 1 RTT + epsilon so the client has
// a chance to read the GOAWAY and stop sending messages. Measuring RTT
// is hard, so we approximate with 1 second. See golang.org/issue/18701.
//
// This is a var so it can be shorter in tests, where all requests uses the
// loopback interface making the expected RTT very small.
//
// TODO: configurable?
let go_away_timeout = 1 * time::SECOND

function (sc: &ServerConn).start_graceful_shutdown_internal() {
    sc.go_away(ERR_CODE_NO)
}

function (mutable sc: &ServerConn).go_away(code: ErrCode) {
    sc.serve_g.check()
    if sc.in_go_away {
        if sc.go_away_code == ERR_CODE_NO {
            sc.go_away_code = code
        }
        return
    }
    sc.in_go_away = true
    sc.need_to_send_go_away = true
    sc.go_away_code = code
    sc.schedule_frame_write()
}

function (mutable sc: &ServerConn).shut_down_in(d: time::Duration) {
    sc.serve_g.check()
    sc.shutdown_timer = time::after_func(d, sc.on_shutdown_timer)
}

function (sc: &ServerConn).reset_stream(se: StreamError) {
    sc.serve_g.check()
    sc.write_frame(FrameWriteRequest { write: se })
    {
        let (mutable st, ok) = sc.streams[se.stream_id]
        if ok {
            st.reset_queued = true
        }
    }
}

// processFrameFromReader processes the serve loop's read from readFrameCh from the
// frame-reading goroutine.
// processFrameFromReader returns whether the connection should be kept open.
function (mutable sc: &ServerConn).process_frame_from_reader(res: ReadFrameResult) -> boolean {
    sc.serve_g.check()
    let mutable err = res.err
    if err != nil {
        if err == err_frame_too_large {
            sc.go_away(ERR_CODE_FRAME_SIZE)
            return true
        }
        let client_gone = (err == io::eof) or (err == io::err_unexpected_eof) or is_closed_conn_error(err)
        if client_gone {
            return false
        }
    } else {
        let f = res.f
        if verbose_logs {
            sc.vlogf("http2: server read frame %v", summarize_frame(f))
        }
        err = sc.process_frame(f)
        if err == nil {
            return true
        }
    }
    when err is {
        StreamError as ev => {
            sc.reset_stream(ev)
            return true
        }
        GoAwayFlowError => {
            sc.go_away(ERR_CODE_FLOW_CONTROL)
            return true
        }
        ConnectionError as ev => {
            if res.f != nil {
                {
                    let id = res.f.header().stream_id
                    if id > sc.max_client_stream_id {
                        sc.max_client_stream_id = id
                    }
                }
            }
            sc.logf("http2: server connection error from %v: %v", sc.conn.remote_addr(), ev)
            sc.go_away((ev as ErrCode))
            return true
        }
        _ => {
            if res.err != nil {
                sc.vlogf("http2: server closing client connection; error reading frame from client %s: %v", sc.conn.remote_addr(), err)
            } else {
                sc.logf("http2: server closing client connection: %v", err)
            }
            return false
        }
    }
}

function (mutable sc: &ServerConn).process_frame(f: Frame) -> Error {
    sc.serve_g.check()
    if not sc.saw_first_settings {
        {
            let (_, ok) = try_as<&SettingsFrame>(f)
            if not ok {
                return sc.count_error("first_settings", (ERR_CODE_PROTOCOL as ConnectionError))
            }
        }
        sc.saw_first_settings = true
    }
    if sc.in_go_away and ((sc.go_away_code != ERR_CODE_NO) or (f.header().stream_id > sc.max_client_stream_id)) {
        {
            let (f_1, ok_1) = try_as<&DataFrame>(f)
            if ok_1 {
                if not sc.inflow.take(f_1.length) {
                    return sc.count_error("data_flow", stream_error(f_1.header().stream_id, ERR_CODE_FLOW_CONTROL))
                }
                sc.send_window_update(nil, (f_1.length as integer))
            }
        }
        return nil
    }
    when f is {
        &SettingsFrame as f_2 => {
            return sc.process_settings(f_2)
        }
        &MetaHeadersFrame as f_2 => {
            return sc.process_headers(f_2)
        }
        &WindowUpdateFrame as f_2 => {
            return sc.process_window_update(f_2)
        }
        &PingFrame as f_2 => {
            return sc.process_ping(f_2)
        }
        &DataFrame as f_2 => {
            return sc.process_data(f_2)
        }
        &RSTStreamFrame as f_2 => {
            return sc.process_reset_stream(f_2)
        }
        &PriorityFrame as f_2 => {
            return sc.process_priority(f_2)
        }
        &GoAwayFrame as f_2 => {
            return sc.process_go_away(f_2)
        }
        &PushPromiseFrame => {
            return sc.count_error("push_promise", (ERR_CODE_PROTOCOL as ConnectionError))
        }
        &PriorityUpdateFrame as f_2 => {
            return sc.process_priority_update(f_2)
        }
        _ => {
            let f_2 = f
            sc.vlogf("http2: server ignoring frame: %v", f_2.header())
            return nil
        }
    }
}

function (mutable sc: &ServerConn).process_ping(f: &PingFrame) -> Error {
    sc.serve_g.check()
    if f.is_ack() {
        if sc.ping_sent and (sc.sent_ping_data == f.data) {
            sc.ping_sent = false
            sc.read_idle_timer.reset(sc.read_idle_timeout)
        }
        return nil
    }
    if f.stream_id != 0 {
        return sc.count_error("ping_on_stream", (ERR_CODE_PROTOCOL as ConnectionError))
    }
    sc.write_frame(FrameWriteRequest { write: WritePingAck { pf: f } })
    return nil
}

function (sc: &ServerConn).process_window_update(f: &WindowUpdateFrame) -> Error {
    sc.serve_g.check()
    when {
        (f.stream_id != 0) => {
            let (state, st) = sc.state_1(f.stream_id)
            if state == STATE_IDLE {
                return sc.count_error("stream_idle", (ERR_CODE_PROTOCOL as ConnectionError))
            }
            if st == nil {
                return nil
            }
            if not st.flow.add((f.increment as int32)) {
                if st.flow.conn.flow_err {
                    return sc.count_error("bad_flow", (ERR_CODE_FLOW_CONTROL as ConnectionError))
                }
                return sc.count_error("bad_flow", stream_error(f.stream_id, ERR_CODE_FLOW_CONTROL))
            }
        }
        _ => {
            if not sc.flow.add((f.increment as int32)) {
                return GoAwayFlowError {}
            }
        }
    }
    sc.schedule_frame_write()
    return nil
}

function (sc: &ServerConn).process_reset_stream(f: &RSTStreamFrame) -> Error {
    sc.serve_g.check()
    let (state, st) = sc.state_1(f.stream_id)
    if state == STATE_IDLE {
        return sc.count_error("reset_idle_stream", (ERR_CODE_PROTOCOL as ConnectionError))
    }
    if st != nil {
        st.cancel_ctx()
        sc.close_stream_1(st, stream_error(f.stream_id, f.err_code))
    }
    return nil
}

function (mutable sc: &ServerConn).close_stream_1(mutable st: &Stream, mutable err: Error) {
    sc.serve_g.check()
    if (st.state == STATE_IDLE) or (st.state == STATE_CLOSED) {
        panic(fmt::sprintf("invariant; can't close stream in state %v", st.state))
    }
    st.state = STATE_CLOSED
    if st.read_deadline != nil {
        st.read_deadline.stop()
    }
    if st.write_deadline != nil {
        st.write_deadline.stop()
    }
    if st.is_pushed() {
        sc.cur_pushed_streams -= 1
    } else {
        sc.cur_client_streams -= 1
    }
    sc.streams.remove(st.id)
    if sc.streams.length() == 0 {
        sc.set_conn_state(http::STATE_IDLE)
        if (sc.srv.idle_timeout > 0) and (sc.idle_timer != nil) {
            sc.idle_timer.reset(sc.srv.idle_timeout)
        }
        if h1_server_keep_alives_disabled(sc.hs) {
            sc.start_graceful_shutdown_internal()
        }
    }
    {
        let p = st.body
        if p != nil {
            p.close_with_error(err)
        }
    }
    {
        let (e, ok) = try_as<StreamError>(err)
        if ok {
            if e.cause != nil {
                err = e.cause
            } else {
                err = err_stream_closed
            }
        }
    }
    st.close_err = err
    st.cancel_ctx()
    st.cw.close()
    sc.write_sched.close_stream(st.id)
}

function (mutable sc: &ServerConn).process_settings(f: &SettingsFrame) -> Error {
    sc.serve_g.check()
    if f.is_ack() {
        sc.unacked_settings -= 1
        if sc.unacked_settings < 0 {
            return sc.count_error("ack_mystery", (ERR_CODE_PROTOCOL as ConnectionError))
        }
        return nil
    }
    if (f.num_settings() > 100) or f.has_duplicates() {
        return sc.count_error("settings_big_or_dups", (ERR_CODE_PROTOCOL as ConnectionError))
    }
    {
        let err = f.foreach_setting(sc.process_setting)
        if err != nil {
            return err
        }
    }
    sc.need_to_send_settings_ack = true
    sc.schedule_frame_write()
    return nil
}

function (mutable sc: &ServerConn).process_setting(s: Setting) -> Error {
    sc.serve_g.check()
    {
        let err = s.valid()
        if err != nil {
            return err
        }
    }
    if verbose_logs {
        sc.vlogf("http2: server processing setting %v", s)
    }
    when s.id is {
        SETTING_HEADER_TABLE_SIZE => {
            if not sc.pending_encoder_table_size or (s.val < sc.encoder_table_size_min) {
                sc.encoder_table_size_min = s.val
            }
            sc.encoder_table_size = s.val
            sc.pending_encoder_table_size = true
        }
        SETTING_ENABLE_PUSH => {
            sc.push_enabled = s.val != 0
        }
        SETTING_MAX_CONCURRENT_STREAMS => {
            sc.client_max_streams = s.val
        }
        SETTING_INITIAL_WINDOW_SIZE => {
            return sc.process_setting_initial_window_size(s.val)
        }
        SETTING_MAX_FRAME_SIZE => {
            sc.max_frame_size = (s.val as int32)
        }
        SETTING_MAX_HEADER_LIST_SIZE => {
            sc.peer_max_header_list_size = s.val
        }
        SETTING_ENABLE_CONNECT_PROTOCOL => {
        }
        SETTING_NO_RFC7540_PRIORITIES => {
            if s.val > 1 {
                return (ERR_CODE_PROTOCOL as ConnectionError)
            }
        }
        _ => {
            if verbose_logs {
                sc.vlogf("http2: server ignoring unknown setting %v", s)
            }
        }
    }
    return nil
}

function (sc: &ServerConn).process_setting_initial_window_size(val: uint32) -> Error {
    sc.serve_g.check()
    if not sc.flow.change_initial_window_size((val as int64)) {
        return sc.count_error("setting_win_size", (ERR_CODE_FLOW_CONTROL as ConnectionError))
    }
    return nil
}

function (sc: &ServerConn).process_data(f: &DataFrame) -> Error {
    sc.serve_g.check()
    let id = f.header().stream_id
    let data = f.data()
    let (state, mutable st) = sc.state_1(id)
    if (id == 0) or (state == STATE_IDLE) {
        return sc.count_error("data_on_idle", (ERR_CODE_PROTOCOL as ConnectionError))
    }
    if (st == nil) or (state != STATE_OPEN) or st.got_trailer_header or st.reset_queued {
        if not sc.inflow.take(f.length) {
            return sc.count_error("data_flow", stream_error(id, ERR_CODE_FLOW_CONTROL))
        }
        sc.send_window_update(nil, (f.length as integer))
        if (st != nil) and st.reset_queued {
            return nil
        }
        return sc.count_error("closed", stream_error(id, ERR_CODE_STREAM_CLOSED))
    }
    if st.body == nil {
        panic("internal error: should have a body in this state")
    }
    if (st.decl_body_bytes != -1) and ((st.body_bytes + (data.length() as int64)) > st.decl_body_bytes) {
        if not sc.inflow.take(f.length) {
            return sc.count_error("data_flow", stream_error(id, ERR_CODE_FLOW_CONTROL))
        }
        sc.send_window_update(nil, (f.length as integer))
        st.body.close_with_error(fmt::errorf("sender tried to send more than declared Content-Length of %d bytes", st.decl_body_bytes))
        return sc.count_error("send_too_much", stream_error(id, ERR_CODE_PROTOCOL))
    }
    if f.length > 0 {
        if not take_inflows(&sc.inflow, &st.inflow, f.length) {
            return sc.count_error("flow_on_data_length", stream_error(id, ERR_CODE_FLOW_CONTROL))
        }
        if data.length() > 0 {
            st.body_bytes += (data.length() as int64)
            let (wrote, err) = st.body.write(data)
            if err != nil {
                sc.send_window_update(nil, (f.length as integer) - wrote)
                return nil
            }
            if wrote != data.length() {
                panic("internal error: bad Writer")
            }
        }
        let pad = (f.length as int32) - (data.length() as int32)
        sc.send_window_update32(nil, pad)
        sc.send_window_update32(st, pad)
    }
    if f.stream_ended() {
        st.end_stream()
    }
    return nil
}

function (mutable sc: &ServerConn).process_go_away(f: &GoAwayFrame) -> Error {
    sc.serve_g.check()
    if f.err_code != ERR_CODE_NO {
        sc.logf("http2: received GOAWAY %+v, starting graceful shutdown", f)
    } else {
        sc.vlogf("http2: received GOAWAY %+v, starting graceful shutdown", f)
    }
    sc.start_graceful_shutdown_internal()
    sc.push_enabled = false
    return nil
}

// isPushed reports whether the stream is server-initiated.
function (st: &Stream).is_pushed() -> boolean {
    return (st.id % 2) == 0
}

// endStream closes a Request.Body's pipe. It is called when a DATA
// frame says a request body is over (or after trailers).
function (mutable st: &Stream).end_stream() {
    let sc = st.sc
    sc.serve_g.check()
    if (st.decl_body_bytes != -1) and (st.decl_body_bytes != st.body_bytes) {
        st.body.close_with_error(fmt::errorf("request declared a Content-Length of %d but only wrote %d bytes", st.decl_body_bytes, st.body_bytes))
    } else {
        st.body.close_with_error_and_code(io::eof, st.copy_trailers_to_handler_request)
        st.body.close_with_error(io::eof)
    }
    st.state = STATE_HALF_CLOSED_REMOTE
}

// copyTrailersToHandlerRequest is run in the Handler's goroutine in
// its Request.Body.Read just before it gets io.EOF.
function (mutable st: &Stream).copy_trailers_to_handler_request() {
    for (k, vv) in st.trailer {
        {
            let (_, ok) = st.req_trailer[k]
            if ok {
                st.req_trailer[k] = vv
            }
        }
    }
}

// onReadTimeout is run on its own goroutine (from time.AfterFunc)
// when the stream's ReadTimeout has fired.
function (st: &Stream).on_read_timeout() {
    if st.body != nil {
        st.body.close_with_error(fmt::errorf("%w", os::err_deadline_exceeded))
    }
}

// onWriteTimeout is run on its own goroutine (from time.AfterFunc)
// when the stream's WriteTimeout has fired.
function (st: &Stream).on_write_timeout() {
    st.sc.write_frame_from_handler(FrameWriteRequest { write: StreamError { stream_id: st.id, code: ERR_CODE_INTERNAL, cause: os::err_deadline_exceeded } })
}

function (mutable sc: &ServerConn).process_headers(f: &MetaHeadersFrame) -> Error {
    sc.serve_g.check()
    let id = f.stream_id
    if (id % 2) != 1 {
        return sc.count_error("headers_even", (ERR_CODE_PROTOCOL as ConnectionError))
    }
    {
        let mutable st = sc.streams[f.stream_id]
        if st != nil {
            if st.reset_queued {
                return nil
            }
            if st.state == STATE_HALF_CLOSED_REMOTE {
                return sc.count_error("headers_half_closed", stream_error(id, ERR_CODE_STREAM_CLOSED))
            }
            return st.process_trailer_headers(f)
        }
    }
    if id <= sc.max_client_stream_id {
        return sc.count_error("stream_went_down", (ERR_CODE_PROTOCOL as ConnectionError))
    }
    sc.max_client_stream_id = id
    if sc.idle_timer != nil {
        sc.idle_timer.stop()
    }
    if (sc.cur_client_streams + 1) > sc.adv_max_streams {
        if sc.unacked_settings == 0 {
            return sc.count_error("over_max_streams", stream_error(id, ERR_CODE_PROTOCOL))
        }
        return sc.count_error("over_max_streams_race", stream_error(id, ERR_CODE_REFUSED_STREAM))
    }
    let mutable initial_state = STATE_OPEN
    if f.stream_ended() {
        initial_state = STATE_HALF_CLOSED_REMOTE
    }
    let mutable initial_priority = default_rfc9218_priority(sc.priority_aware and not sc.has_intermediary)
    {
        let (_, ok) = try_as<&PriorityWriteSchedulerRFC9218>(sc.write_sched)
        if ok and not sc.has_intermediary {
            let (header_priority, priority_aware, has_intermediary) = f.rfc9218_priority(sc.priority_aware)
            initial_priority = header_priority
            sc.has_intermediary = has_intermediary
            if priority_aware {
                sc.priority_aware = true
            }
        }
    }
    let mutable st_1 = sc.new_stream(id, 0, initial_state, initial_priority)
    if f.has_priority() {
        {
            let err = sc.check_priority(f.stream_id, f.priority)
            if err != nil {
                return err
            }
        }
        if not sc.write_sched_ignores_rfc7540() {
            sc.write_sched.adjust_stream(st_1.id, f.priority)
        }
    }
    let (rw, req, err_1) = sc.new_writer_and_request(st_1, f)
    if err_1 != nil {
        return err_1
    }
    st_1.req_trailer = req.trailer
    if st_1.req_trailer != nil {
        st_1.trailer = http::Header::new()
    }
    st_1.body = st_1.req_body.pipe
    st_1.decl_body_bytes = req.content_length
    let mutable handler = sc.handler.serve_http
    if f.truncated {
        handler = handle_header_list_too_long
    } else {
        {
            let err_2 = check_valid_http2_request_headers(req.header)
            if err_2 != nil {
                handler = new400_handler(err_2)
            }
        }
    }
    if sc.hs.read_timeout > 0 {
        sc.conn.set_read_deadline(time::Time {})
        st_1.read_deadline = time::after_func(sc.hs.read_timeout, st_1.on_read_timeout)
    }
    return sc.schedule_handler(st_1, rw, req, handler)
}

function (mutable sc: &ServerConn).upgrade_request(req: &http::Request) {
    sc.serve_g.check()
    let id = (1 as uint32)
    sc.max_client_stream_id = id
    let mutable st = sc.new_stream(id, 0, STATE_HALF_CLOSED_REMOTE, default_rfc9218_priority(sc.priority_aware and not sc.has_intermediary))
    st.req_trailer = req.trailer
    if st.req_trailer != nil {
        st.trailer = http::Header::new()
    }
    let rw = sc.new_response_writer(st, req)
    if sc.hs.read_timeout > 0 {
        sc.conn.set_read_deadline(time::Time {})
    }
    sc.cur_handlers += 1
    concurrently { sc.run_handler(rw, req, sc.handler.serve_http) }
}

function (mutable st: &Stream).process_trailer_headers(f: &MetaHeadersFrame) -> Error {
    let sc = st.sc
    sc.serve_g.check()
    if st.got_trailer_header {
        return sc.count_error("dup_trailers", (ERR_CODE_PROTOCOL as ConnectionError))
    }
    st.got_trailer_header = true
    if not f.stream_ended() {
        return sc.count_error("trailers_not_ended", stream_error(st.id, ERR_CODE_PROTOCOL))
    }
    if f.pseudo_fields().length() > 0 {
        return sc.count_error("trailers_pseudo", stream_error(st.id, ERR_CODE_PROTOCOL))
    }
    if st.trailer != nil {
        for hf in f.regular_fields() {
            let key = sc.canonical_header(hf.name)
            if not httpguts::valid_trailer_header(key) {
                return sc.count_error("trailers_bogus", stream_error(st.id, ERR_CODE_PROTOCOL))
            }
            st.trailer[key] = st.trailer[key].appending(hf.value)
        }
    }
    st.end_stream()
    return nil
}

function (sc: &ServerConn).check_priority(stream_id: uint32, p: PriorityParam) -> Error {
    if stream_id == p.stream_dep {
        return sc.count_error("priority", stream_error(stream_id, ERR_CODE_PROTOCOL))
    }
    return nil
}

function (sc: &ServerConn).process_priority(f: &PriorityFrame) -> Error {
    {
        let err = sc.check_priority(f.stream_id, f.PriorityParam)
        if err != nil {
            return err
        }
    }
    if sc.write_sched_ignores_rfc7540() {
        return nil
    }
    sc.write_sched.adjust_stream(f.stream_id, f.PriorityParam)
    return nil
}

function (mutable sc: &ServerConn).process_priority_update(f: &PriorityUpdateFrame) -> Error {
    sc.priority_aware = true
    {
        let (_, ok) = try_as<&PriorityWriteSchedulerRFC9218>(sc.write_sched)
        if not ok {
            return nil
        }
    }
    let (p, ok_1) = parse_rfc9218_priority(f.priority, sc.priority_aware)
    if not ok_1 {
        return sc.count_error("unparsable_priority_update", stream_error(f.prioritized_stream_id, ERR_CODE_PROTOCOL))
    }
    sc.write_sched.adjust_stream(f.prioritized_stream_id, p)
    return nil
}

function (mutable sc: &ServerConn).new_stream(id: uint32, pusher_id: uint32, state: StreamState, priority: PriorityParam) -> &Stream {
    sc.serve_g.check()
    if id == 0 {
        panic("internal error: cannot create stream with id 0")
    }
    let (ctx, cancel_ctx) = context::with_cancel(sc.base_ctx)
    let mutable st = &Stream { sc: sc, id: id, state: state, ctx: ctx, cancel_ctx: cancel_ctx }
    st.cw.init()
    st.flow.conn = &sc.flow
    st.inflow.init_1(sc.initial_stream_recv_window_size)
    if sc.hs.write_timeout > 0 {
        st.write_deadline = time::after_func(sc.hs.write_timeout, st.on_write_timeout)
    }
    sc.streams[id] = st
    sc.write_sched.open_stream(st.id, OpenStreamOptions { pusher_id: pusher_id, priority: priority })
    if st.is_pushed() {
        sc.cur_pushed_streams += 1
    } else {
        sc.cur_client_streams += 1
    }
    if sc.cur_open_streams() == 1 {
        sc.set_conn_state(http::STATE_ACTIVE)
    }
    return st
}

function (sc: &ServerConn).new_writer_and_request(mutable st: &Stream, f: &MetaHeadersFrame) -> (&ResponseWriter, &http::Request, Error) {
    sc.serve_g.check()
    let mutable rp = httpcommon::ServerRequestParam { method: f.pseudo_value("method"), scheme: f.pseudo_value("scheme"), authority: f.pseudo_value("authority"), path: f.pseudo_value("path"), protocol: f.pseudo_value("protocol") }
    if disable_extended_connect_protocol and (rp.protocol != "") {
        return (nil, nil, sc.count_error("bad_connect", stream_error(f.stream_id, ERR_CODE_PROTOCOL)))
    }
    let is_connect = rp.method == "CONNECT"
    if is_connect {
        if (rp.protocol == "") and ((rp.path != "") or (rp.scheme != "") or (rp.authority == "")) {
            return (nil, nil, sc.count_error("bad_connect", stream_error(f.stream_id, ERR_CODE_PROTOCOL)))
        }
    } else if (rp.method == "") or (rp.path == "") or ((rp.scheme != "https") and (rp.scheme != "http")) {
        return (nil, nil, sc.count_error("bad_path_method", stream_error(f.stream_id, ERR_CODE_PROTOCOL)))
    }
    let header = http::Header::new()
    rp.header = header
    for hf in f.regular_fields() {
        header.add(sc.canonical_header(hf.name), hf.value)
    }
    if rp.authority == "" {
        rp.authority = header.get("Host")
    }
    if rp.protocol != "" {
        header.set(":protocol", rp.protocol)
    }
    let (rw, mutable req, err) = sc.new_writer_and_request_no_body(st, rp)
    if err != nil {
        return (nil, nil, err)
    }
    let body_open = not f.stream_ended()
    if body_open {
        {
            let (vv, ok) = rp.header["Content-Length"]
            if ok {
                {
                    let (cl, err_1) = strconv::parse_uint(vv[0], 10, 63)
                    if err_1 == nil {
                        req.content_length = (cl as int64)
                    } else {
                        req.content_length = 0
                    }
                }
            } else {
                req.content_length = -1
            }
        }
        st.req_body.pipe = &Pipe { b: &DataBuffer { expected: req.content_length } }
    }
    return (rw, req, nil)
}

function (sc: &ServerConn).new_writer_and_request_no_body(mutable st: &Stream, rp: httpcommon::ServerRequestParam) -> (&ResponseWriter, &http::Request, Error) {
    sc.serve_g.check()
    let mutable tls_state: &tls::ConnectionState = nil
    if rp.scheme == "https" {
        tls_state = sc.tls_state
    }
    let res = httpcommon::new_server_request(rp)
    if res.invalid_reason != "" {
        return (nil, nil, sc.count_error(res.invalid_reason, stream_error(st.id, ERR_CODE_PROTOCOL)))
    }
    st.req_body = &RequestBody { conn: sc, stream: st, needs_continue: res.needs_continue }
    let req = (&http::Request { method: rp.method, url: res.url, remote_addr: sc.remote_addr_str, header: rp.header, request_uri: res.request_uri, proto: "HTTP/2.0", proto_major: 2, proto_minor: 0, tls: tls_state, host: rp.authority, body: st.req_body, trailer: res.trailer }).with_context(st.ctx)
    let rw = sc.new_response_writer(st, req)
    return (rw, req, nil)
}

function (sc: &ServerConn).new_response_writer(st: &Stream, req: &http::Request) -> &ResponseWriter {
    let mutable rws = assert_as<&ResponseWriterState>(response_writer_state_pool.get())
    let bw_save = rws.bw
    *rws = ResponseWriterState {}
    rws.conn = sc
    rws.bw = bw_save
    rws.bw.reset(ChunkWriter { rws: rws })
    rws.stream = st
    rws.req = req
    return &ResponseWriter { rws: rws }
}

struct UnstartedHandler {
    stream_id: uint32,
    rw: &ResponseWriter,
    req: &http::Request,
    handler: (http::ResponseWriter, &http::Request) -> unit,
    body: &Pipe,
}

// scheduleHandler starts a handler goroutine,
// or schedules one to start as soon as an existing handler finishes.
function (mutable sc: &ServerConn).schedule_handler(st: &Stream, rw: &ResponseWriter, req: &http::Request, handler: (http::ResponseWriter, &http::Request) -> unit) -> Error {
    sc.serve_g.check()
    let max_handlers = sc.adv_max_streams
    if sc.cur_handlers < max_handlers {
        sc.cur_handlers += 1
        concurrently { sc.run_handler(rw, req, handler) }
        return nil
    }
    if sc.unstarted_handlers.length() > ((4 * sc.adv_max_streams) as integer) {
        return sc.count_error("too_many_early_resets", (ERR_CODE_ENHANCE_YOUR_CALM as ConnectionError))
    }
    sc.unstarted_handlers = sc.unstarted_handlers.appending(UnstartedHandler { stream_id: st.id, rw: rw, req: req, handler: handler, body: st.body })
    return nil
}

function (mutable sc: &ServerConn).handler_done() {
    sc.serve_g.check()
    sc.cur_handlers -= 1
    let mutable i = 0
    let max_handlers = sc.adv_max_streams
    while i < sc.unstarted_handlers.length() {
        let u = sc.unstarted_handlers[i]
        if sc.streams[u.stream_id] == nil {
            if u.body != nil {
                u.body.break_with_error(err_closed_body)
                sc.send_window_update(nil, u.body.len())
            }
            i += 1
            continue
        }
        if sc.cur_handlers >= max_handlers {
            break
        }
        sc.cur_handlers += 1
        concurrently { sc.run_handler(u.rw, u.req, u.handler) }
        sc.unstarted_handlers[i] = UnstartedHandler {}
        i += 1
    }
    sc.unstarted_handlers = sc.unstarted_handlers[i..]
    if sc.unstarted_handlers.length() == 0 {
        sc.unstarted_handlers = nil
    }
}

// Run on its own goroutine.
function (sc: &ServerConn).run_handler(rw: &ResponseWriter, req: &http::Request, handler: (http::ResponseWriter, &http::Request) -> unit) {
    defer sc.send_serve_msg(handler_done_msg)
    let mutable did_panic = true
    defer function() {
        rw.rws.stream.cancel_ctx()
        {
            let b = rw.rws.stream.req_body
            if b != nil {
                b.close()
            }
        }
        if req.multipart_form != nil {
            req.multipart_form.remove_all()
        }
        if did_panic {
            let e = recover()
            sc.write_frame_from_handler(FrameWriteRequest { write: HandlerPanicRST { stream_id: rw.rws.stream.id }, stream: rw.rws.stream })
            if (e != nil) and (e != http::err_abort_handler) {
                const SIZE = 64 << 10
                let mutable buf = ([byte])::with_length(SIZE)
                buf = buf[..<runtime::stack(buf, false)]
                sc.logf("http2: panic serving %v: %v\n%s", sc.conn.remote_addr(), e, buf)
            }
            return
        }
        rw.handler_done()
    }()
    handler(rw, req)
    did_panic = false
}

function handle_header_list_too_long(w: http::ResponseWriter, r: &http::Request) {
    const STATUS_REQUEST_HEADER_FIELDS_TOO_LARGE = 431
    w.write_header(STATUS_REQUEST_HEADER_FIELDS_TOO_LARGE)
    io::write_string(w, "<h1>HTTP Error 431</h1><p>Request Header Field(s) Too Large</p>")
}

// called from handler goroutines.
// h may be nil.
function (sc: &ServerConn).write_headers_1(st: &Stream, header_data: &WriteResHeaders) -> Error {
    sc.serve_g.check_not_on()
    let mutable errc: Channel<Error> = nil
    if header_data.h != nil {
        errc = sc.srv.state.get_err_chan()
    }
    {
        let err = sc.write_frame_from_handler(FrameWriteRequest { write: header_data, stream: st, done: errc })
        if err != nil {
            return err
        }
    }
    if errc != nil {
        wait race {
            let err_1 = errc.receive() => {
                sc.srv.state.put_err_chan(errc)
                return err_1
            }
            sc.done_serving.receive() => {
                return err_client_disconnected
            }
            st.cw.receive() => {
                return err_stream_closed
            }
        }
    }
    return nil
}

// called from handler goroutines.
function (sc: &ServerConn).write100_continue_headers(st: &Stream) {
    sc.write_frame_from_handler(FrameWriteRequest { write: Write100ContinueHeadersFrame { stream_id: st.id }, stream: st })
}

// A bodyReadMsg tells the server loop that the http.Handler read n
// bytes of the DATA from the client on the given stream.
struct BodyReadMsg {
    st: &Stream,
    n: integer,
}

// called from handler goroutines.
// Notes that the handler for the given stream ID read n bytes of its body
// and schedules flow control tokens to be sent.
function (mutable sc: &ServerConn).note_body_read_from_handler(st: &Stream, n: integer, err: Error) {
    sc.serve_g.check_not_on()
    if n > 0 {
        wait race {
            sc.body_read_ch.send(BodyReadMsg { st: st, n: n }) => {
            }
            sc.done_serving.receive() => {
            }
        }
    }
}

function (sc: &ServerConn).note_body_read(st: &Stream, n: integer) {
    sc.serve_g.check()
    sc.send_window_update(nil, n)
    if (st != nil) and (st.state != STATE_HALF_CLOSED_REMOTE) and (st.state != STATE_CLOSED) {
        sc.send_window_update(st, n)
    }
}

// st may be nil for conn-level
function (sc: &ServerConn).send_window_update32(st: &Stream, n: int32) {
    sc.send_window_update(st, (n as integer))
}

// st may be nil for conn-level
function (sc: &ServerConn).send_window_update(st: &Stream, n: integer) {
    sc.serve_g.check()
    let mutable stream_id: uint32 = 0
    let mutable send: int32 = 0
    if st == nil {
        send = sc.inflow.add(n)
    } else {
        stream_id = st.id
        send = st.inflow.add(n)
    }
    if send == 0 {
        return
    }
    sc.write_frame(FrameWriteRequest { write: WriteWindowUpdate { stream_id: stream_id, n: (send as uint32) }, stream: st })
}

// requestBody is the Handler's Request.Body type.
// Read and Close may be called concurrently.
struct RequestBody {
    _: Incomparable,
    stream: &Stream,
    conn: &ServerConn,
    close_once: sync::Once,
    saw_eof: boolean,
    pipe: &Pipe,
    needs_continue: boolean,
}

export function (b: &RequestBody).close() -> Error {
    b.close_once.do(function() {
        if b.pipe != nil {
            b.pipe.break_with_error(err_closed_body)
            {
                let unread = b.pipe.len()
                if unread > 0 {
                    b.conn.note_body_read_from_handler(nil, unread, err_closed_body)
                }
            }
        }
    })
    return nil
}

export function (mutable b: &RequestBody).read(p: [byte]) -> (integer, Error) {
    let mutable n: integer = 0
    _ = n
    let mutable err: Error = nil
    _ = err
    if b.needs_continue {
        b.needs_continue = false
        b.conn.write100_continue_headers(b.stream)
    }
    if (b.pipe == nil) or b.saw_eof {
        return (0, io::eof)
    }
    (n, err) = b.pipe.read(p)
    if err == io::eof {
        b.saw_eof = true
    }
    b.conn.note_body_read_from_handler(b.stream, n, err)
    return (n, err)
}

// responseWriter is the http.ResponseWriter implementation. It's
// intentionally small (1 pointer wide) to minimize garbage. The
// responseWriterState pointer inside is zeroed at the end of a
// request (in handlerDone) and calls on the responseWriter thereafter
// simply crash (caller's mistake), but the much larger responseWriterState
// and buffers are reused between multiple requests.
struct ResponseWriter {
    rws: &ResponseWriterState,
}

// Optional http.ResponseWriter interfaces implemented.
let _: http::CloseNotifier = (nil as (&ResponseWriter))
let _: http::Flusher = (nil as (&ResponseWriter))
let _: StringWriter = (nil as (&ResponseWriter))

struct ResponseWriterState {
    stream: &Stream,
    req: &http::Request,
    conn: &ServerConn,
    bw: &bufio::Writer,
    handler_header: http::Header,
    snap_header: http::Header,
    trailers: [string],
    status: integer,
    wrote_header: boolean,
    sent_header: boolean,
    handler_done: boolean,
    sent_content_len: int64,
    wrote_bytes: int64,
    close_notifier_mu: sync::Mutex,
    close_notifier_ch: Channel<boolean>,
}

struct ChunkWriter {
    rws: &ResponseWriterState,
}

export function (cw: ChunkWriter).write(p: [byte]) -> (integer, Error) {
    let mutable n: integer = 0
    _ = n
    let mutable err: Error = nil
    _ = err
    (n, err) = cw.rws.write_chunk(p)
    if err == err_stream_closed {
        err = cw.rws.stream.close_err
    }
    return (n, err)
}

function (rws: &ResponseWriterState).has_trailers() -> boolean {
    return rws.trailers.length() > 0
}

function (rws: &ResponseWriterState).has_nonempty_trailers() -> boolean {
    for trailer in rws.trailers {
        {
            let (_, ok) = rws.handler_header[trailer]
            if ok {
                return true
            }
        }
    }
    return false
}

// declareTrailer is called for each Trailer header when the
// response header is written. It notes that a header will need to be
// written in the trailers at the end of the response.
function (mutable rws: &ResponseWriterState).declare_trailer(mutable k: string) {
    k = http::canonical_header_key(k)
    if not httpguts::valid_trailer_header(k) {
        rws.conn.logf("ignoring invalid trailer %q", k)
        return
    }
    rws.trailers = rws.trailers.appending(k)
}

// writeChunk writes chunks from the bufio.Writer. But because
// bufio.Writer may bypass its chunking, sometimes p may be
// arbitrarily large.
//
// writeChunk is also responsible (on the first chunk) for sending the
// HEADER response.
function (mutable rws: &ResponseWriterState).write_chunk(p: [byte]) -> (integer, Error) {
    let mutable err: Error = nil
    _ = err
    if not rws.wrote_header {
        rws.write_header_1(200)
    }
    if rws.handler_done {
        rws.promote_undeclared_trailers()
    }
    let is_head_resp = rws.req.method == "HEAD"
    if not rws.sent_header {
        rws.sent_header = true
        let mutable ctype: string = ""
        let mutable clen: string = ""
        {
            clen = rws.snap_header.get("Content-Length")
            if clen != "" {
                rws.snap_header.del("Content-Length")
                {
                    let (cl, mutable err_1) = strconv::parse_uint(clen, 10, 63)
                    if err_1 == nil {
                        rws.sent_content_len = (cl as int64)
                    } else {
                        clen = ""
                    }
                }
            }
        }
        let (_, has_content_length) = rws.snap_header["Content-Length"]
        if not has_content_length and (clen == "") and rws.handler_done and body_allowed_for_status(rws.status) and ((p.length() > 0) or not is_head_resp) {
            clen = strconv::itoa(p.length())
        }
        let (_, has_content_type) = rws.snap_header["Content-Type"]
        let ce = rws.snap_header.get("Content-Encoding")
        let has_ce = ce.length() > 0
        if not has_ce and not has_content_type and body_allowed_for_status(rws.status) and (p.length() > 0) {
            ctype = http::detect_content_type(p)
        }
        let mutable date: string = ""
        {
            let (_, ok) = rws.snap_header["Date"]
            if not ok {
                date = time::now().utc().format(http::TIME_FORMAT)
            }
        }
        for v in rws.snap_header["Trailer"] {
            foreach_header_element(v, rws.declare_trailer)
        }
        {
            let (_, ok_1) = rws.snap_header["Connection"]
            if ok_1 {
                let v_1 = rws.snap_header.get("Connection")
                rws.snap_header.remove("Connection")
                if v_1 == "close" {
                    rws.conn.start_graceful_shutdown()
                }
            }
        }
        let end_stream = (rws.handler_done and not rws.has_trailers() and (p.length() == 0)) or is_head_resp
        err = rws.conn.write_headers_1(rws.stream, &WriteResHeaders { stream_id: rws.stream.id, http_res_code: rws.status, h: rws.snap_header, end_stream: end_stream, content_type: ctype, content_length: clen, date: date })
        if err != nil {
            return (0, err)
        }
        if end_stream {
            return (0, nil)
        }
    }
    if is_head_resp {
        return (p.length(), nil)
    }
    if (p.length() == 0) and not rws.handler_done {
        return (0, nil)
    }
    let has_nonempty_trailers = rws.handler_done and rws.has_nonempty_trailers()
    let end_stream_1 = rws.handler_done and not has_nonempty_trailers
    if (p.length() > 0) or end_stream_1 {
        {
            let mutable err_2 = rws.conn.write_data_from_handler(rws.stream, p, end_stream_1)
            if err_2 != nil {
                return (0, err_2)
            }
        }
    }
    if has_nonempty_trailers {
        if rws.trailers.length() > 1 {
            slices::sort(rws.trailers)
            rws.trailers = slices::compact(rws.trailers)
        }
        err = rws.conn.write_headers_1(rws.stream, &WriteResHeaders { stream_id: rws.stream.id, h: rws.handler_header, trailers: rws.trailers, end_stream: true })
        return (p.length(), err)
    }
    return (p.length(), nil)
}

// promoteUndeclaredTrailers permits http.Handlers to set trailers
// after the header has already been flushed. Because the Go
// ResponseWriter interface has no way to set Trailers (only the
// Header), and because we didn't want to expand the ResponseWriter
// interface, and because nobody used trailers, and because RFC 7230
// says you SHOULD (but not must) predeclare any trailers in the
// header, the official ResponseWriter rules said trailers in Go must
// be predeclared, and then we reuse the same ResponseWriter.Header()
// map to mean both Headers and Trailers. When it's time to write the
// Trailers, we pick out the fields of Headers that were declared as
// trailers. That worked for a while, until we found the first major
// user of Trailers in the wild: gRPC (using them only over http2),
// and gRPC libraries permit setting trailers mid-stream without
// predeclaring them. So: change of plans. We still permit the old
// way, but we also permit this hack: if a Header() key begins with
// "Trailer:", the suffix of that key is a Trailer. Because ':' is an
// invalid token byte anyway, there is no ambiguity. (And it's already
// filtered out) It's mildly hacky, but not terrible.
//
// This method runs after the Handler is done and promotes any Header
// fields to be trailers.
function (mutable rws: &ResponseWriterState).promote_undeclared_trailers() {
    for (k, vv) in rws.handler_header {
        if not strings::has_prefix(k, TRAILER_PREFIX) {
            continue
        }
        let trailer_key = strings::trim_prefix(k, TRAILER_PREFIX)
        rws.declare_trailer(trailer_key)
        rws.handler_header[http::canonical_header_key(trailer_key)] = vv
    }
}

export function (w: &ResponseWriter).set_read_deadline(deadline: time::Time) -> Error {
    let mutable st = w.rws.stream
    if not deadline.is_zero() and deadline.before(time::now()) {
        st.on_read_timeout()
        return nil
    }
    w.rws.conn.send_serve_msg(function(sc: &ServerConn) {
        if st.read_deadline != nil {
            if not st.read_deadline.stop() {
                return
            }
        }
        if deadline.is_zero() {
            st.read_deadline = nil
        } else if st.read_deadline == nil {
            st.read_deadline = time::after_func(deadline.sub(time::now()), st.on_read_timeout)
        } else {
            st.read_deadline.reset(deadline.sub(time::now()))
        }
    })
    return nil
}

export function (w: &ResponseWriter).set_write_deadline(deadline: time::Time) -> Error {
    let mutable st = w.rws.stream
    if not deadline.is_zero() and deadline.before(time::now()) {
        st.on_write_timeout()
        return nil
    }
    w.rws.conn.send_serve_msg(function(sc: &ServerConn) {
        if st.write_deadline != nil {
            if not st.write_deadline.stop() {
                return
            }
        }
        if deadline.is_zero() {
            st.write_deadline = nil
        } else if st.write_deadline == nil {
            st.write_deadline = time::after_func(deadline.sub(time::now()), st.on_write_timeout)
        } else {
            st.write_deadline.reset(deadline.sub(time::now()))
        }
    })
    return nil
}

export function (w: &ResponseWriter).enable_full_duplex() -> Error {
    return nil
}

export function (w: &ResponseWriter).flush() {
    w.flush_error()
}

export function (w: &ResponseWriter).flush_error() -> Error {
    let rws = w.rws
    if rws == nil {
        panic("Header called after Handler finished")
    }
    let mutable err: Error = nil
    if rws.bw.buffered() > 0 {
        err = rws.bw.flush()
    } else {
        (_, err) = ChunkWriter { rws: rws }.write(nil)
        if err == nil {
            wait race {
                rws.stream.cw.receive() => {
                    err = rws.stream.close_err
                }
                _ => {
                }
            }
        }
    }
    return err
}

export function (w: &ResponseWriter).close_notify() -> Channel<boolean> {
    let mutable rws = w.rws
    if rws == nil {
        panic("CloseNotify called after Handler finished")
    }
    rws.close_notifier_mu.lock()
    let mutable ch = rws.close_notifier_ch
    if ch == nil {
        ch = Channel<boolean>::new(1)
        rws.close_notifier_ch = ch
        let cw = rws.stream.cw
        concurrently { function() {
            cw.wait()
            ch.send(true)
        }() }
    }
    rws.close_notifier_mu.unlock()
    return ch
}

export function (w: &ResponseWriter).header() -> http::Header {
    let mutable rws = w.rws
    if rws == nil {
        panic("Header called after Handler finished")
    }
    if rws.handler_header == nil {
        rws.handler_header = http::Header::new()
    }
    return rws.handler_header
}

// checkWriteHeaderCode is a copy of net/http's checkWriteHeaderCode.
function check_write_header_code(code: integer) {
    if (code < 100) or (code > 999) {
        panic(fmt::sprintf("invalid WriteHeader code %v", code))
    }
}

export function (w: &ResponseWriter).write_header(code: integer) {
    let rws = w.rws
    if rws == nil {
        panic("WriteHeader called after Handler finished")
    }
    rws.write_header_1(code)
}

function (mutable rws: &ResponseWriterState).write_header_1(code: integer) {
    if rws.wrote_header {
        return
    }
    check_write_header_code(code)
    if (code >= 100) and (code <= 199) {
        let mutable h = rws.handler_header
        let (_, cl) = h["Content-Length"]
        let (_, te) = h["Transfer-Encoding"]
        if cl or te {
            h = h.clone()
            h.del("Content-Length")
            h.del("Transfer-Encoding")
        }
        rws.conn.write_headers_1(rws.stream, &WriteResHeaders { stream_id: rws.stream.id, http_res_code: code, h: h, end_stream: rws.handler_done and not rws.has_trailers() })
        return
    }
    rws.wrote_header = true
    rws.status = code
    if rws.handler_header.length() > 0 {
        rws.snap_header = clone_header(rws.handler_header)
    }
}

function clone_header(h: http::Header) -> http::Header {
    let mutable h2 = http::Header::with_capacity(h.length())
    for (k, vv) in h {
        let vv2 = ([string])::with_length(vv.length())
        vv2.copy_from(vv)
        h2[k] = vv2
    }
    return h2
}

// The Life Of A Write is like this:
//
// * Handler calls w.Write or w.WriteString ->
// * -> rws.bw (*bufio.Writer) ->
// * (Handler might call Flush)
// * -> chunkWriter{rws}
// * -> responseWriterState.writeChunk(p []byte)
// * -> responseWriterState.writeChunk (most of the magic; see comment there)
export function (w: &ResponseWriter).write(p: [byte]) -> (integer, Error) {
    return w.write_1(p.length(), p, "")
}

export function (w: &ResponseWriter).write_string(s: string) -> (integer, Error) {
    return w.write_1(s.length(), nil, s)
}

// either dataB or dataS is non-zero.
function (w: &ResponseWriter).write_1(len_data: integer, data_b: [byte], data_s: string) -> (integer, Error) {
    let mutable rws = w.rws
    if rws == nil {
        panic("Write called after Handler finished")
    }
    if not rws.wrote_header {
        w.write_header(200)
    }
    if not body_allowed_for_status(rws.status) {
        return (0, http::err_body_not_allowed)
    }
    rws.wrote_bytes += (data_b.length() as int64) + (data_s.length() as int64)
    if (rws.sent_content_len != 0) and (rws.wrote_bytes > rws.sent_content_len) {
        return (0, errors::new("http2: handler wrote more than declared Content-Length"))
    }
    if data_b != nil {
        return rws.bw.write(data_b)
    } else {
        return rws.bw.write_string(data_s)
    }
}

function (mutable w: &ResponseWriter).handler_done() {
    let mutable rws = w.rws
    rws.handler_done = true
    w.flush()
    w.rws = nil
    response_writer_state_pool.put(rws)
}

let _: http::Pusher = (nil as (&ResponseWriter))

export function (w: &ResponseWriter).push(target: string, mutable opts: &http::PushOptions) -> Error {
    let st = w.rws.stream
    let mutable sc = st.sc
    sc.serve_g.check_not_on()
    if st.is_pushed() {
        return err_recursive_push
    }
    if opts == nil {
        opts = &http::PushOptions {}
    }
    if opts.method == "" {
        opts.method = "GET"
    }
    if opts.header == nil {
        opts.header = http::Header::new()
    }
    let mutable want_scheme = "http"
    if w.rws.req.tls != nil {
        want_scheme = "https"
    }
    let (mutable u, err) = url::parse(target)
    if err != nil {
        return err
    }
    if u.scheme == "" {
        if not strings::has_prefix(target, "/") {
            return fmt::errorf("target must be an absolute URL or an absolute path: %q", target)
        }
        u.scheme = want_scheme
        u.host = w.rws.req.host
    } else {
        if u.scheme != want_scheme {
            return fmt::errorf("cannot push URL with scheme %q from request with scheme %q", u.scheme, want_scheme)
        }
        if u.host == "" {
            return errors::new("URL must have a host")
        }
    }
    for (k, _) in opts.header {
        if strings::has_prefix(k, ":") {
            return fmt::errorf("promised request headers cannot include pseudo header %q", k)
        }
        if ascii_equal_fold(k, "content-length") or ascii_equal_fold(k, "content-encoding") or ascii_equal_fold(k, "trailer") or ascii_equal_fold(k, "te") or ascii_equal_fold(k, "expect") or ascii_equal_fold(k, "host") {
            return fmt::errorf("promised request headers cannot include %q", k)
        }
    }
    {
        let err_1 = check_valid_http2_request_headers(opts.header)
        if err_1 != nil {
            return err_1
        }
    }
    if (opts.method != "GET") and (opts.method != "HEAD") {
        return fmt::errorf("method %q must be GET or HEAD", opts.method)
    }
    let msg = &StartPushRequest { parent: st, method: opts.method, url: u, header: clone_header(opts.header), done: sc.srv.state.get_err_chan() }
    wait race {
        sc.done_serving.receive() => {
            return err_client_disconnected
        }
        st.cw.receive() => {
            return err_stream_closed
        }
        sc.serve_msg_ch.send(msg) => {
        }
    }
    wait race {
        sc.done_serving.receive() => {
            return err_client_disconnected
        }
        st.cw.receive() => {
            return err_stream_closed
        }
        let err_2 = msg.done.receive() => {
            sc.srv.state.put_err_chan(msg.done)
            return err_2
        }
    }
}

struct StartPushRequest {
    parent: &Stream,
    method: string,
    url: &url::URL,
    header: http::Header,
    done: Channel<Error>,
}

function (mutable sc: &ServerConn).start_push(mutable msg: &StartPushRequest) {
    sc.serve_g.check()
    if (msg.parent.state != STATE_OPEN) and (msg.parent.state != STATE_HALF_CLOSED_REMOTE) {
        msg.done.send(err_stream_closed)
        return
    }
    if not sc.push_enabled {
        msg.done.send(http::err_not_supported)
        return
    }
    let allocate_promised_id = function() -> (uint32, Error) {
        sc.serve_g.check()
        if not sc.push_enabled {
            return (0, http::err_not_supported)
        }
        if (sc.cur_pushed_streams + 1) > sc.client_max_streams {
            return (0, err_push_limit_reached)
        }
        if (sc.max_push_promise_id + 2) >= (1 << 31) {
            sc.start_graceful_shutdown_internal()
            return (0, err_push_limit_reached)
        }
        sc.max_push_promise_id += 2
        let promised_id = sc.max_push_promise_id
        let promised = sc.new_stream(promised_id, msg.parent.id, STATE_HALF_CLOSED_REMOTE, default_rfc9218_priority(sc.priority_aware and not sc.has_intermediary))
        let (rw, req, err) = sc.new_writer_and_request_no_body(promised, httpcommon::ServerRequestParam { method: msg.method, scheme: msg.url.scheme, authority: msg.url.host, path: msg.url.request_uri(), header: clone_header(msg.header) })
        if err != nil {
            panic(fmt::sprintf("newWriterAndRequestNoBody(%+v): %v", msg.url, err))
        }
        sc.cur_handlers += 1
        concurrently { sc.run_handler(rw, req, sc.handler.serve_http) }
        return (promised_id, nil)
    }
    sc.write_frame(FrameWriteRequest { write: &WritePushPromise { stream_id: msg.parent.id, method: msg.method, url: msg.url, h: msg.header, allocate_promised_id: allocate_promised_id }, stream: msg.parent, done: msg.done })
}

// foreachHeaderElement splits v according to the "#rule" construction
// in RFC 7230 section 7 and calls fn for each non-empty element.
function foreach_header_element(mutable v: string, fn: (string) -> unit) {
    v = textproto::trim_string(v)
    if v == "" {
        return
    }
    if not strings::contains(v, ",") {
        fn(v)
        return
    }
    for f in strings::split(v, ",") {
        {
            f = textproto::trim_string(f)
            if f != "" {
                fn(f)
            }
        }
    }
}

// From http://httpwg.org/specs/rfc7540.html#rfc.section.8.1.2.2
let conn_headers = ([string]) { "Connection", "Keep-Alive", "Proxy-Connection", "Transfer-Encoding", "Upgrade" }

// checkValidHTTP2RequestHeaders checks whether h is a valid HTTP/2 request,
// per RFC 7540 Section 8.1.2.2.
// The returned error is reported to users.
function check_valid_http2_request_headers(h: http::Header) -> Error {
    for k in conn_headers {
        {
            let (_, ok) = h[k]
            if ok {
                return fmt::errorf("request header %q is not valid in HTTP/2", k)
            }
        }
    }
    let te = h["Te"]
    if (te.length() > 0) and ((te.length() > 1) or ((te[0] != "trailers") and (te[0] != ""))) {
        return errors::new("request header \"TE\" may only be \"trailers\" in HTTP/2")
    }
    return nil
}

function new400_handler(err: Error) -> http::HandlerFunc {
    return function(w: http::ResponseWriter, r: &http::Request) {
        http::error_val(w, err.error(), http::STATUS_BAD_REQUEST)
    }
}

// h1ServerKeepAlivesDisabled reports whether hs has its keep-alives
// disabled. See comments on h1ServerShutdownChan above for why
// the code is written this way.
function h1_server_keep_alives_disabled(hs: &http::Server) -> boolean {
    let x: any = hs
    interface I {
        private function do_keep_alives() -> boolean
    }
    {
        let (hs_1, ok) = try_as<I>(x)
        if ok {
            return not hs_1.do_keep_alives()
        }
    }
    return false
}

function (sc: &ServerConn).count_error(name: string, err: Error) -> Error {
    if (sc == nil) or (sc.srv == nil) {
        return err
    }
    let f = sc.count_error_func
    if f == nil {
        return err
    }
    let mutable typ: string = ""
    let mutable code: ErrCode = 0
    when err is {
        ConnectionError as e => {
            typ = "conn"
            code = (e as ErrCode)
        }
        StreamError as e => {
            typ = "stream"
            code = (e.code as ErrCode)
        }
        _ => {
            return err
        }
    }
    let mutable code_str = err_code_name[code]
    if code_str == "" {
        code_str = strconv::itoa((code as integer))
    }
    f(fmt::sprintf("%s_%s_%s", typ, code_str, name))
    return err
}
