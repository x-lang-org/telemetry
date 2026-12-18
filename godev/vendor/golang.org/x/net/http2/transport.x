// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

//x:build !(go1.27 && !http2legacy)

// Transport code.

module http2

import bufio
import bytes
import compress.flate
import compress.gzip
import context
import crypto.rand
import crypto.tls
import errors
import fmt
import io
import io.fs
import log
import math
import math.bits
import net
import net.http
import net.http.httptrace
import net.textproto
import slices
import strconv
import sync
import sync.atomic
import time
import "golang.org/x/net/http/httpguts"
import "golang.org/x/net/http2/hpack"
import "golang.org/x/net/internal/httpcommon"

// transportDefaultConnFlow is how many connection-level flow control
// tokens we give the server at start-up, past the default 64k.
const TRANSPORT_DEFAULT_CONN_FLOW = 1 << 30
// transportDefaultStreamFlow is how many stream-level flow
// control tokens we announce to the peer, and how many bytes
// we buffer per stream.
const TRANSPORT_DEFAULT_STREAM_FLOW = 4 << 20
const DEFAULT_USER_AGENT = "Go-http-client/2.0"
// initialMaxConcurrentStreams is a connections maxConcurrentStreams until
// it's received servers initial SETTINGS frame, which corresponds with the
// spec's minimum recommended value.
const INITIAL_MAX_CONCURRENT_STREAMS = 100
// defaultMaxConcurrentStreams is a connections default maxConcurrentStreams
// if the server doesn't include one in its initial SETTINGS frame.
const DEFAULT_MAX_CONCURRENT_STREAMS = 1000

struct TransportInternal {
    t1: &http::Transport,
    conn_pool_once: sync::Once,
    conn_pool_or_def: ClientConnPool,
    private &TransportTestHooks,
}

struct TransportTestHooks {
    newclientconn: (&ClientConn) -> unit,
}

function (t: &Transport).max_header_list_size_1() -> uint32 {
    let mutable n = (t.max_header_list_size as int64)
    if (t.t1 != nil) and (t.t1.max_response_header_bytes != 0) {
        n = t.t1.max_response_header_bytes
        if n > 0 {
            n = adjust_http1_max_header_size(n)
        }
    }
    if n <= 0 {
        return 10 << 20
    }
    if n >= 0xffffffff {
        return 0
    }
    return (n as uint32)
}

function (t: &Transport).disable_compression_1() -> boolean {
    return t.disable_compression or ((t.t1 != nil) and t.t1.disable_compression)
}

function configure_transport_1(t1: &http::Transport) -> Error {
    let (_, err) = configure_transports_1(t1)
    return err
}

function configure_transports_1(mutable t1: &http::Transport) -> (&Transport, Error) {
    let mutable conn_pool = &ClientConnPool_1 {}
    let t2 = &Transport { conn_pool_field: NoDialClientConnPool { ClientConnPool_1: conn_pool }, TransportInternal: TransportInternal { t1: t1 } }
    conn_pool.t = t2
    {
        let err = register_https_protocol(t1, NoDialH2RoundTripper { Transport: t2 })
        if err != nil {
            return (nil, err)
        }
    }
    if t1.tls_client_config == nil {
        t1.tls_client_config = &tls::Config {}
    }
    if not str_slice_contains(t1.tls_client_config.next_protos, "h2") {
        t1.tls_client_config.next_protos = ([string]) { "h2" }.extend(t1.tls_client_config.next_protos)
    }
    if not str_slice_contains(t1.tls_client_config.next_protos, "http/1.1") {
        t1.tls_client_config.next_protos = t1.tls_client_config.next_protos.appending("http/1.1")
    }
    let upgrade_fn = function(scheme: string, authority: string, c: net::Conn) -> http::RoundTripper {
        let addr = authority_addr(scheme, authority)
        {
            let (used, err_1) = conn_pool.add_conn_if_needed(addr, t2, c)
            if err_1 != nil {
                concurrently { c.close() }
                return ErringRoundTripper { err: err_1 }
            } else if not used {
                concurrently { c.close() }
            }
        }
        if scheme == "http" {
            return (t2 as (&UnencryptedTransport))
        }
        return t2
    }
    if t1.tls_next_proto == nil {
        t1.tls_next_proto = ({string: (string, &tls::Conn) -> http::RoundTripper})::new()
    }
    t1.tls_next_proto[NEXT_PROTO_TLS] = function(authority_1: string, c_1: &tls::Conn) -> http::RoundTripper {
        return upgrade_fn("https", authority_1, c_1)
    }
    t1.tls_next_proto[NEXT_PROTO_UNENCRYPTED_HTTP2] = function(authority_2: string, c_2: &tls::Conn) -> http::RoundTripper {
        let (nc, err_2) = unencrypted_net_conn_from_tls_conn(c_2)
        if err_2 != nil {
            concurrently { c_2.close() }
            return ErringRoundTripper { err: err_2 }
        }
        return upgrade_fn("http", authority_2, nc)
    }
    return (t2, nil)
}

// unencryptedTransport is a Transport with a RoundTrip method that
// always permits http:// URLs.
type UnencryptedTransport = Transport

export function (t: &UnencryptedTransport).round_trip(req: &http::Request) -> (&http::Response, Error) {
    return (t as (&Transport)).round_trip_opt(req, RoundTripOpt { allow_http: true })
}

function (t: &Transport).conn_pool() -> ClientConnPool {
    t.conn_pool_once.do(t.init_conn_pool)
    return t.conn_pool_or_def
}

function (mutable t: &Transport).init_conn_pool() {
    if t.conn_pool_field != nil {
        t.conn_pool_or_def = t.conn_pool_field
    } else {
        t.conn_pool_or_def = &ClientConnPool_1 { t: t }
    }
}

// ClientConn is the state of a single HTTP/2 client connection to an
// HTTP/2 server.
//
// Deprecated: Use [http.ClientConn] instead.
export struct ClientConn {
    t: &Transport,
    tconn: net::Conn,
    tls_state: &tls::ConnectionState,
    atomic_reused: uint32,
    single_use: boolean,
    get_conn_called: boolean,
    reader_done: Channel<struct {}>,
    reader_err: Error,
    idle_timeout: time::Duration,
    idle_timer: &time::Timer,
    mu: sync::Mutex,
    cond: &sync::Cond,
    flow: ConnOutflow,
    inflow: Inflow,
    do_not_reuse: boolean,
    closing: boolean,
    closed: boolean,
    closed_on_idle: boolean,
    seen_settings: boolean,
    seen_settings_chan: Channel<struct {}>,
    want_settings_ack: boolean,
    go_away: &GoAwayFrame,
    go_away_debug: string,
    streams: {uint32: &ClientStream},
    streams_reserved: integer,
    next_stream_id: uint32,
    pending_requests: integer,
    pings: {[byte; 8]: Channel<struct {}>},
    br: &bufio::Reader,
    last_active: time::Time,
    last_idle: time::Time,
    max_frame_size: uint32,
    max_concurrent_streams: uint32,
    peer_max_header_list_size: uint64,
    peer_max_header_table_size: uint32,
    initial_stream_recv_window_size: int32,
    read_idle_timeout: time::Duration,
    ping_timeout: time::Duration,
    extended_connect_allowed: boolean,
    strict_max_concurrent_streams: boolean,
    rst_stream_pings_blocked: boolean,
    pending_resets: integer,
    read_before_stream_id: uint32,
    req_header_mu: Channel<struct {}>,
    internal_state_hook: () -> unit,
    wmu: sync::Mutex,
    bw: &bufio::Writer,
    fr: &Framer,
    werr: Error,
    hbuf: bytes::Buffer,
    henc: &hpack::Encoder,
}

// clientStream is the state for a single HTTP/2 stream. One of these
// is created for each Transport.RoundTrip call.
struct ClientStream {
    cc: &ClientConn,
    ctx: context::Context,
    req_cancel: Channel<struct {}>,
    trace: &httptrace::ClientTrace,
    export id: uint32 `json:"ID" xml:"ID,xdefault"`,
    buf_pipe: Pipe,
    requested_gzip: boolean,
    is_head: boolean,
    abort_once: sync::Once,
    abort: Channel<struct {}>,
    abort_err: Error,
    peer_closed: Channel<struct {}>,
    donec: Channel<struct {}>,
    on100: Channel<struct {}>,
    resp_header_recv: Channel<struct {}>,
    res: &http::Response,
    flow: Outflow,
    inflow: Inflow,
    bytes_remain: int64,
    read_err: Error,
    req_body: io::ReadCloser,
    req_body_content_length: int64,
    req_body_closed: Channel<struct {}>,
    sent_end_stream: boolean,
    sent_headers: boolean,
    first_byte: boolean,
    past_headers: boolean,
    past_trailers: boolean,
    read_closed: boolean,
    read_aborted: boolean,
    total_header_size: int64,
    trailer: http::Header,
    res_trailer: &http::Header,
}

let mutable got1xx_func_for_tests: (integer, textproto::MIMEHeader) -> Error

// get1xxTraceFunc returns the value of request's httptrace.ClientTrace.Got1xxResponse func,
// if any. It returns nil if not set or if the Go version is too old.
function (cs: &ClientStream).get1xx_trace_func() -> (integer, textproto::MIMEHeader) -> Error {
    {
        let fn = got1xx_func_for_tests
        if fn != nil {
            return fn
        }
    }
    return trace_got1xx_response_func(cs.trace)
}

function (cs: &ClientStream).abort_stream(err: Error) {
    cs.cc.mu.lock()
    defer cs.cc.mu.unlock()
    cs.abort_stream_locked(err)
}

function (mutable cs: &ClientStream).abort_stream_locked(err: Error) {
    cs.abort_once.do(function() {
        cs.abort_err = err
        close(cs.abort)
    })
    if cs.req_body != nil {
        cs.close_req_body_locked()
    }
    if cs.cc.cond != nil {
        cs.cc.cond.broadcast()
    }
}

function (cs: &ClientStream).abort_request_body_write() {
    let cc = cs.cc
    cc.mu.lock()
    defer cc.mu.unlock()
    if (cs.req_body != nil) and (cs.req_body_closed == nil) {
        cs.close_req_body_locked()
        cc.cond.broadcast()
    }
}

function (mutable cs: &ClientStream).close_req_body_locked() {
    if cs.req_body_closed != nil {
        return
    }
    cs.req_body_closed = Channel<struct {}>::new()
    let req_body_closed = cs.req_body_closed
    concurrently { function() {
        cs.req_body.close()
        close(req_body_closed)
    }() }
}

struct StickyErrWriter {
    conn: net::Conn,
    timeout: time::Duration,
    err: &Error,
}

export function (sew: StickyErrWriter).write(p: [byte]) -> (integer, Error) {
    let mutable n: integer = 0
    _ = n
    let mutable err: Error = nil
    _ = err
    if *sew.err != nil {
        return (0, *sew.err)
    }
    (n, err) = write_with_byte_timeout(sew.conn, sew.timeout, p)
    *sew.err = err
    return (n, err)
}

function (t: &Transport).round_trip_opt_1(req: &http::Request, opt: RoundTripOpt) -> (&http::Response, Error) {
    when req.url.scheme is {
        "https" => {
        }
        "http" => {
            if not t.allow_http and not opt.allow_http {
                return (nil, errors::new("http2: unencrypted HTTP/2 not enabled"))
            }
        }
        _ => {
            return (nil, errors::new("http2: unsupported scheme"))
        }
    }
    return t.round_trip_via_pool(req, opt, t.conn_pool())
}

function (t: &Transport).close_idle_connections_1() {
    {
        let (cp, ok) = try_as<ClientConnPoolIdleCloser>(t.conn_pool())
        if ok {
            cp.close_idle_connections_1()
        }
    }
}

function (t: &Transport).dial_client_conn(ctx: context::Context, addr: string, single_use: boolean) -> (&ClientConn, Error) {
    let (host, _, mutable err) = net::split_host_port(addr)
    if err != nil {
        return (nil, err)
    }
    let (tconn, _tmp) = t.dial_tls(ctx, "tcp", addr, t.new_tls_config(host))
    err = _tmp
    if err != nil {
        return (nil, err)
    }
    return t.new_client_conn_1(tconn, single_use, nil)
}

function (t: &Transport).new_tls_config(host: string) -> &tls::Config {
    let mutable cfg = &tls::Config {}
    if t.tls_client_config != nil {
        *cfg = *t.tls_client_config.clone()
    }
    if not str_slice_contains(cfg.next_protos, NEXT_PROTO_TLS) {
        cfg.next_protos = ([string]) { NEXT_PROTO_TLS }.extend(cfg.next_protos)
    }
    if cfg.server_name == "" {
        cfg.server_name = host
    }
    return cfg
}

// disableKeepAlives reports whether connections should be closed as
// soon as possible after handling the first request.
function (t: &Transport).disable_keep_alives() -> boolean {
    return (t.t1 != nil) and t.t1.disable_keep_alives
}

function (t: &Transport).expect_continue_timeout() -> time::Duration {
    if t.t1 == nil {
        return 0
    }
    return t.t1.expect_continue_timeout
}

function (t: &Transport).new_user_client_conn(c: net::Conn) -> (&ClientConn, Error) {
    return t.new_client_conn_1(c, t.disable_keep_alives(), nil)
}

function (t: &Transport).new_client_conn_1(mutable c: net::Conn, single_use: boolean, internal_state_hook: () -> unit) -> (&ClientConn, Error) {
    let conf = config_from_transport(t)
    let mutable cc = &ClientConn { t: t, tconn: c, reader_done: Channel<struct {}>::new(), next_stream_id: 1, max_frame_size: 16 << 10, initial_stream_recv_window_size: conf.max_upload_buffer_per_stream, max_concurrent_streams: INITIAL_MAX_CONCURRENT_STREAMS, strict_max_concurrent_streams: conf.strict_max_concurrent_requests, peer_max_header_list_size: 0xffffffffffffffff, streams: ({uint32: &ClientStream})::new(), single_use: single_use, seen_settings_chan: Channel<struct {}>::new(), want_settings_ack: true, read_idle_timeout: conf.send_ping_timeout, ping_timeout: conf.ping_timeout, pings: ({[byte; 8]: Channel<struct {}>})::new(), req_header_mu: Channel<struct {}>::new(1), last_active: time::now(), internal_state_hook: internal_state_hook }
    if t.TransportTestHooks != nil {
        t.TransportTestHooks.newclientconn(cc)
        c = cc.tconn
    }
    if verbose_logs {
        t.vlogf("http2: Transport creating client conn %p to %v", cc, c.remote_addr())
    }
    cc.cond = sync::new_cond(&cc.mu)
    cc.flow.init_1()
    cc.bw = bufio::new_writer(StickyErrWriter { conn: c, timeout: conf.write_byte_timeout, err: &cc.werr })
    cc.br = bufio::new_reader(c)
    cc.fr = new_framer(cc.bw, cc.br)
    cc.fr.set_max_read_frame_size(conf.max_read_frame_size)
    if t.count_error != nil {
        cc.fr.count_error = t.count_error
    }
    let max_header_table_size = conf.max_decoder_header_table_size
    cc.fr.read_meta_headers = hpack::new_decoder(max_header_table_size, nil)
    cc.fr.max_header_list_size = t.max_header_list_size_1()
    cc.henc = hpack::new_encoder(&cc.hbuf)
    cc.henc.set_max_dynamic_table_size_limit(conf.max_encoder_header_table_size)
    cc.peer_max_header_table_size = INITIAL_HEADER_TABLE_SIZE
    {
        let (cs, ok) = try_as<ConnectionStater>(c)
        if ok {
            let state = cs.connection_state()
            cc.tls_state = &state
        }
    }
    let mutable initial_settings = ([Setting]) { Setting { id: SETTING_ENABLE_PUSH, val: 0 }, Setting { id: SETTING_INITIAL_WINDOW_SIZE, val: (cc.initial_stream_recv_window_size as uint32) } }
    initial_settings = initial_settings.appending(Setting { id: SETTING_MAX_FRAME_SIZE, val: conf.max_read_frame_size })
    {
        let max_1 = t.max_header_list_size_1()
        if max_1 != 0 {
            initial_settings = initial_settings.appending(Setting { id: SETTING_MAX_HEADER_LIST_SIZE, val: max_1 })
        }
    }
    if max_header_table_size != INITIAL_HEADER_TABLE_SIZE {
        initial_settings = initial_settings.appending(Setting { id: SETTING_HEADER_TABLE_SIZE, val: max_header_table_size })
    }
    cc.bw.write(client_preface)
    cc.fr.write_settings(initial_settings...)
    cc.fr.write_window_update(0, (conf.max_upload_buffer_per_connection as uint32))
    cc.inflow.init_1(conf.max_upload_buffer_per_connection + INITIAL_WINDOW_SIZE)
    cc.bw.flush()
    if cc.werr != nil {
        cc.close()
        return (nil, cc.werr)
    }
    {
        let d = t.idle_conn_timeout_1()
        if d != 0 {
            cc.idle_timeout = d
            cc.idle_timer = time::after_func(d, cc.on_idle_timeout)
        }
    }
    concurrently { cc.read_loop() }
    return (cc, nil)
}

function (cc: &ClientConn).health_check() {
    let ping_timeout = cc.ping_timeout
    let (ctx, cancel) = context::with_timeout(context::background(), ping_timeout)
    defer cancel()
    cc.vlogf("http2: Transport sending health check")
    let err = cc.ping(ctx)
    if err != nil {
        cc.vlogf("http2: Transport health check failure: %v", err)
        cc.close_for_lost_ping()
    } else {
        cc.vlogf("http2: Transport health check success")
    }
}

function (mutable cc: &ClientConn).set_do_not_reuse_1() {
    cc.mu.lock()
    defer cc.mu.unlock()
    cc.do_not_reuse = true
}

function (mutable cc: &ClientConn).set_go_away(f: &GoAwayFrame) {
    cc.mu.lock()
    defer cc.mu.unlock()
    let old = cc.go_away
    cc.go_away = f
    if cc.go_away_debug == "" {
        cc.go_away_debug = (f.debug_data() as string)
    }
    if (old != nil) and (old.err_code != ERR_CODE_NO) {
        cc.go_away.err_code = old.err_code
    }
    let last = f.last_stream_id
    for (stream_id, cs) in cc.streams {
        if stream_id <= last {
            continue
        }
        if (stream_id == 1) and (cc.go_away.err_code != ERR_CODE_NO) {
            cs.abort_stream_locked(fmt::errorf("http2: Transport received GOAWAY from server ErrCode:%v", cc.go_away.err_code))
        } else {
            cs.abort_stream_locked(err_client_conn_got_go_away)
        }
    }
}

function (cc: &ClientConn).can_take_new_request_1() -> boolean {
    cc.mu.lock()
    defer cc.mu.unlock()
    return cc.can_take_new_request_locked()
}

function (mutable cc: &ClientConn).reserve_new_request_1() -> boolean {
    cc.mu.lock()
    defer cc.mu.unlock()
    {
        let st = cc.idle_state_locked()
        if not st.can_take_new_request {
            return false
        }
    }
    cc.streams_reserved += 1
    return true
}

function (cc: &ClientConn).state_1() -> ClientConnState {
    cc.wmu.lock()
    let mutable max_concurrent = cc.max_concurrent_streams
    if not cc.seen_settings {
        max_concurrent = 0
    }
    cc.wmu.unlock()
    cc.mu.lock()
    defer cc.mu.unlock()
    return ClientConnState { closed: cc.closed, closing: cc.closing or cc.single_use or cc.do_not_reuse or (cc.go_away != nil), streams_active: cc.streams.length() + cc.pending_resets, streams_reserved: cc.streams_reserved, streams_pending: cc.pending_requests, last_idle: cc.last_idle, max_concurrent_streams: max_concurrent }
}

// clientConnIdleState describes the suitability of a client
// connection to initiate a new RoundTrip request.
struct ClientConnIdleState {
    can_take_new_request: boolean,
}

function (cc: &ClientConn).idle_state() -> ClientConnIdleState {
    cc.mu.lock()
    defer cc.mu.unlock()
    return cc.idle_state_locked()
}

function (cc: &ClientConn).idle_state_locked() -> ClientConnIdleState {
    let mutable st: ClientConnIdleState = ClientConnIdleState {}
    _ = st
    if cc.single_use and (cc.next_stream_id > 1) {
        return st
    }
    let mutable max_concurrent_okay: boolean = false
    if cc.strict_max_concurrent_streams {
        max_concurrent_okay = true
    } else {
        max_concurrent_okay = cc.current_request_count_locked() < (cc.max_concurrent_streams as integer)
    }
    st.can_take_new_request = max_concurrent_okay and cc.is_usable_locked()
    if (cc.next_stream_id == 1) and (cc.streams_reserved == 0) and cc.closed and not cc.closed_on_idle {
        st.can_take_new_request = true
    }
    return st
}

function (cc: &ClientConn).is_usable_locked() -> boolean {
    return (cc.go_away == nil) and not cc.closed and not cc.closing and not cc.do_not_reuse and (((cc.next_stream_id as int64) + (2 * (cc.pending_requests as int64))) < math::MAX_INT32) and not cc.too_idle_locked()
}

// canReserveLocked reports whether a net/http.ClientConn can reserve a slot on this conn.
//
// This follows slightly different rules than clientConnIdleState.canTakeNewRequest.
// We only permit reservations up to the conn's concurrency limit.
// This differs from ClientConn.ReserveNewRequest, which permits reservations
// past the limit when StrictMaxConcurrentStreams is set.
function (cc: &ClientConn).can_reserve_locked() -> boolean {
    if cc.current_request_count_locked() >= (cc.max_concurrent_streams as integer) {
        return false
    }
    if not cc.is_usable_locked() {
        return false
    }
    return true
}

// currentRequestCountLocked reports the number of concurrency slots currently in use,
// including active streams, reserved slots, and reset streams waiting for acknowledgement.
function (cc: &ClientConn).current_request_count_locked() -> integer {
    return cc.streams.length() + cc.streams_reserved + cc.pending_resets
}

function (cc: &ClientConn).can_take_new_request_locked() -> boolean {
    let st = cc.idle_state_locked()
    return st.can_take_new_request
}

// availableLocked reports the number of concurrency slots available.
function (cc: &ClientConn).available_locked() -> integer {
    if not cc.can_take_new_request_locked() {
        return 0
    }
    return max(0, (cc.max_concurrent_streams as integer) - cc.current_request_count_locked())
}

// tooIdleLocked reports whether this connection has been been sitting idle
// for too much wall time.
function (cc: &ClientConn).too_idle_locked() -> boolean {
    return (cc.idle_timeout != 0) and not cc.last_idle.is_zero() and (time::since(cc.last_idle.round(0)) > cc.idle_timeout)
}

// onIdleTimeout is called from a time.AfterFunc goroutine. It will
// only be called when we're idle, but because we're coming from a new
// goroutine, there could be a new request coming in at the same time,
// so this simply calls the synchronized closeIfIdle to shut down this
// connection. The timer could just call closeIfIdle, but this is more
// clear.
function (cc: &ClientConn).on_idle_timeout() {
    cc.close_if_idle()
}

function (cc: &ClientConn).close_conn_1() {
    let t = time::after_func(250 * time::MILLISECOND, cc.force_close_conn)
    defer t.stop()
    cc.tconn.close()
    cc.maybe_call_state_hook()
}

// A tls.Conn.Close can hang for a long time if the peer is unresponsive.
// Try to shut it down more aggressively.
function (cc: &ClientConn).force_close_conn() {
    let (tc, ok) = try_as<&tls::Conn>(cc.tconn)
    if not ok {
        return
    }
    {
        let nc = tc.net_conn()
        if nc != nil {
            nc.close()
        }
    }
}

function (mutable cc: &ClientConn).close_if_idle() {
    cc.mu.lock()
    if (cc.streams.length() > 0) or (cc.streams_reserved > 0) {
        cc.mu.unlock()
        return
    }
    cc.closed = true
    cc.closed_on_idle = true
    let next_id = cc.next_stream_id
    cc.mu.unlock()
    if verbose_logs {
        cc.vlogf("http2: Transport closing idle conn %p (forSingleUse=%v, maxStream=%v)", cc, cc.single_use, next_id - 2)
    }
    cc.close_conn_1()
}

function (cc: &ClientConn).stop_idle_timer() {
    if cc.idle_timer != nil {
        cc.idle_timer.stop()
    }
}

function (cc: &ClientConn).is_do_not_reuse_and_idle() -> boolean {
    cc.mu.lock()
    defer cc.mu.unlock()
    return cc.do_not_reuse and (cc.streams.length() == 0)
}

let shutdown_enter_wait_state_hook = function() {
}

function (mutable cc: &ClientConn).shutdown_1(ctx: context::Context) -> Error {
    {
        let err = cc.send_go_away()
        if err != nil {
            return err
        }
    }
    let done = Channel<struct {}>::new()
    let mutable cancelled = false
    concurrently { function() {
        cc.mu.lock()
        defer cc.mu.unlock()
        loop {
            if (cc.streams.length() == 0) or cc.closed {
                cc.closed = true
                close(done)
                break
            }
            if cancelled {
                break
            }
            cc.cond.wait()
        }
    }() }
    shutdown_enter_wait_state_hook()
    wait race {
        done.receive() => {
            cc.close_conn_1()
            return nil
        }
        ctx.done().receive() => {
            cc.mu.lock()
            cancelled = true
            cc.cond.broadcast()
            cc.mu.unlock()
            return ctx.err()
        }
    }
}

function (mutable cc: &ClientConn).send_go_away() -> Error {
    cc.mu.lock()
    let closing = cc.closing
    cc.closing = true
    let max_stream_id = cc.next_stream_id
    cc.mu.unlock()
    if closing {
        return nil
    }
    cc.wmu.lock()
    defer cc.wmu.unlock()
    {
        let err = cc.fr.write_go_away(max_stream_id, ERR_CODE_NO, nil)
        if err != nil {
            return err
        }
    }
    {
        let err_1 = cc.bw.flush()
        if err_1 != nil {
            return err_1
        }
    }
    return nil
}

function (mutable cc: &ClientConn).go_away_and_close(code: ErrCode) {
    cc.mu.lock()
    let closed = cc.closed
    cc.closing = true
    cc.closed = true
    cc.mu.unlock()
    if closed {
        return
    }
    {
        let f = cc.fr.count_error
        if f != nil {
            f(fmt::sprintf("conn_close_error_%s", code.string_token()))
        }
    }
    let done = Channel<struct {}>::new()
    concurrently { function() {
        defer close(done)
        cc.wmu.lock()
        cc.fr.write_go_away(0, code, nil)
        cc.bw.flush()
        cc.wmu.unlock()
    }() }
    wait race {
        done.receive() => {
        }
        time::after(250 * time::MILLISECOND).receive() => {
        }
    }
    cc.close_for_error(fmt::errorf("http2: closing connection with %v", code))
}

// closes the client connection immediately. In-flight requests are interrupted.
// err is sent to streams.
function (mutable cc: &ClientConn).close_for_error(err: Error) {
    cc.mu.lock()
    cc.closed = true
    for (_, cs) in cc.streams {
        cs.abort_stream_locked(err)
    }
    cc.cond.broadcast()
    cc.mu.unlock()
    cc.close_conn_1()
}

function (cc: &ClientConn).close_1() -> Error {
    cc.close_for_error(err_client_conn_force_closed)
    return nil
}

// closes the client connection immediately. In-flight requests are interrupted.
function (cc: &ClientConn).close_for_lost_ping() {
    let err = errors::new("http2: client connection lost")
    {
        let f = cc.t.count_error
        if f != nil {
            f("conn_close_lost_ping")
        }
    }
    cc.close_for_error(err)
}

// errRequestCanceled is a copy of net/http's errRequestCanceled because it's not
// exported. At least they'll be DeepEqual for h1-vs-h2 comparisons tests.
let err_request_canceled = errors::new("net/http: request canceled")

function (cc: &ClientConn).response_header_timeout() -> time::Duration {
    if cc.t.t1 != nil {
        return cc.t.t1.response_header_timeout
    }
    return 0
}

// actualContentLength returns a sanitized version of
// req.ContentLength, where 0 actually means zero (not unknown) and -1
// means unknown.
function actual_content_length(req: &http::Request) -> int64 {
    if (req.body == nil) or (req.body == http::no_body) {
        return 0
    }
    if req.content_length != 0 {
        return req.content_length
    }
    return -1
}

function (cc: &ClientConn).decr_stream_reservations() {
    cc.mu.lock()
    defer cc.mu.unlock()
    cc.decr_stream_reservations_locked()
}

function (mutable cc: &ClientConn).decr_stream_reservations_locked() {
    if cc.streams_reserved > 0 {
        cc.streams_reserved -= 1
    }
}

function (cc: &ClientConn).round_trip_1(req: &http::Request) -> (&http::Response, Error) {
    return cc.internal_round_trip(req, nil)
}

function (cc: &ClientConn).internal_round_trip(req: &http::Request, streamf: (&ClientStream) -> unit) -> (&http::Response, Error) {
    let ctx = req.context()
    let mutable cs = &ClientStream { cc: cc, ctx: ctx, req_cancel: req.cancel, is_head: req.method == "HEAD", req_body: req.body, req_body_content_length: actual_content_length(req), trace: httptrace::context_client_trace(ctx), peer_closed: Channel<struct {}>::new(), abort: Channel<struct {}>::new(), resp_header_recv: Channel<struct {}>::new(), donec: Channel<struct {}>::new() }
    cs.requested_gzip = httpcommon::is_request_gzip(req.method, req.header, cc.t.disable_compression_1())
    concurrently { cs.do_request(req, streamf) }
    let wait_done = function() -> Error {
        wait race {
            cs.donec.receive() => {
                return nil
            }
            ctx.done().receive() => {
                return ctx.err()
            }
            cs.req_cancel.receive() => {
                return err_request_canceled
            }
        }
    }
    let handle_response_headers = function() -> (&http::Response, Error) {
        let mutable res = cs.res
        if res.status_code > 299 {
            cs.abort_request_body_write()
        }
        res.request = req
        res.tls = cc.tls_state
        if (res.body == no_body) and (actual_content_length(req) == 0) {
            {
                let err = wait_done()
                if err != nil {
                    return (nil, err)
                }
            }
        }
        return (res, nil)
    }
    let cancel_request = function(cs_1: &ClientStream, err_1: Error) -> Error {
        cs_1.cc.mu.lock()
        let body_closed = cs_1.req_body_closed
        cs_1.cc.mu.unlock()
        if body_closed != nil {
            body_closed.receive()
        }
        return err_1
    }
    loop {
        wait race {
            cs.resp_header_recv.receive() => {
                return handle_response_headers()
            }
            cs.abort.receive() => {
                wait race {
                    cs.resp_header_recv.receive() => {
                        return handle_response_headers()
                    }
                    _ => {
                        wait_done()
                        return (nil, cs.abort_err)
                    }
                }
            }
            ctx.done().receive() => {
                let err_2 = ctx.err()
                cs.abort_stream(err_2)
                return (nil, cancel_request(cs, err_2))
            }
            cs.req_cancel.receive() => {
                cs.abort_stream(err_request_canceled)
                return (nil, cancel_request(cs, err_request_canceled))
            }
        }
    }
}

// doRequest runs for the duration of the request lifetime.
//
// It sends the request and performs post-request cleanup (closing Request.Body, etc.).
function (cs: &ClientStream).do_request(req: &http::Request, streamf: (&ClientStream) -> unit) {
    let err = cs.write_request(req, streamf)
    cs.cleanup_write_request(err)
}

let err_extended_connect_not_supported = errors::new("net/http: extended connect not supported by peer")

// writeRequest sends a request.
//
// It returns nil after the request is written, the response read,
// and the request stream is half-closed by the peer.
//
// It returns non-nil if the request ends otherwise.
// If the returned error is StreamError, the error Code may be used in resetting the stream.
function (mutable cs: &ClientStream).write_request(req: &http::Request, streamf: (&ClientStream) -> unit) -> Error {
    let mutable err: Error = nil
    function() {
        let mutable cc = cs.cc
        let ctx = cs.ctx
        let mutable is_extended_connect: boolean = false
        if (req.method == "CONNECT") and (req.header.get(":protocol") != "") {
            is_extended_connect = true
        }
        if cc.req_header_mu == nil {
            panic("RoundTrip on uninitialized ClientConn")
        }
        if is_extended_connect {
            wait race {
                cs.req_cancel.receive() => {
                    err = err_request_canceled
                    return
                }
                ctx.done().receive() => {
                    err = ctx.err()
                    return
                }
                cc.seen_settings_chan.receive() => {
                    if not cc.extended_connect_allowed {
                        err = err_extended_connect_not_supported
                        return
                    }
                }
            }
        }
        wait race {
            cc.req_header_mu.send(struct {} {}) => {
            }
            cs.req_cancel.receive() => {
                err = err_request_canceled
                return
            }
            ctx.done().receive() => {
                err = ctx.err()
                return
            }
        }
        cc.mu.lock()
        if cc.idle_timer != nil {
            cc.idle_timer.stop()
        }
        cc.decr_stream_reservations_locked()
        {
            let mutable err_1 = cc.await_open_slot_for_stream_locked(cs)
            if err_1 != nil {
                cc.mu.unlock()
                cc.req_header_mu.receive()
                err = err_1
                return
            }
        }
        cc.add_stream_locked(cs)
        if is_connection_close_request(req) {
            cc.do_not_reuse = true
        }
        cc.mu.unlock()
        if streamf != nil {
            streamf(cs)
        }
        let mutable continue_timeout = cc.t.expect_continue_timeout()
        if continue_timeout != 0 {
            if not httpguts::header_values_contains_token(req.header["Expect"], "100-continue") {
                continue_timeout = 0
            } else {
                cs.on100 = Channel<struct {}>::new(1)
            }
        }
        err = cs.encode_and_write_headers(req)
        cc.req_header_mu.receive()
        if err != nil {
            err = err
            return
        }
        let has_body = cs.req_body_content_length != 0
        if not has_body {
            cs.sent_end_stream = true
        } else {
            if continue_timeout != 0 {
                trace_wait100_continue(cs.trace)
                let timer = time::new_timer(continue_timeout)
                wait race {
                    timer.c.receive() => {
                        err = nil
                    }
                    cs.on100.receive() => {
                        err = nil
                    }
                    cs.abort.receive() => {
                        err = cs.abort_err
                    }
                    ctx.done().receive() => {
                        err = ctx.err()
                    }
                    cs.req_cancel.receive() => {
                        err = err_request_canceled
                    }
                }
                timer.stop()
                if err != nil {
                    trace_wrote_request(cs.trace, err)
                    err = err
                    return
                }
            }
            {
                err = cs.write_request_body(req)
                if err != nil {
                    if err != err_stop_req_body_write {
                        trace_wrote_request(cs.trace, err)
                        err = err
                        return
                    }
                } else {
                    cs.sent_end_stream = true
                }
            }
        }
        trace_wrote_request(cs.trace, err)
        let mutable resp_header_timer: Channel<time::Time> = nil
        let mutable resp_header_recv: Channel<struct {}> = nil
        {
            let d = cc.response_header_timeout()
            if d != 0 {
                let timer_1 = time::new_timer(d)
                defer timer_1.stop()
                resp_header_timer = timer_1.c
                resp_header_recv = cs.resp_header_recv
            }
        }
        loop {
            wait race {
                cs.peer_closed.receive() => {
                    err = nil
                    return
                }
                resp_header_timer.receive() => {
                    err = err_timeout
                    return
                }
                resp_header_recv.receive() => {
                    resp_header_recv = nil
                    resp_header_timer = nil
                }
                cs.abort.receive() => {
                    err = cs.abort_err
                    return
                }
                ctx.done().receive() => {
                    err = ctx.err()
                    return
                }
                cs.req_cancel.receive() => {
                    err = err_request_canceled
                    return
                }
            }
        }
    }()
    return err
}

function (mutable cs: &ClientStream).encode_and_write_headers(req: &http::Request) -> Error {
    let cc = cs.cc
    let ctx = cs.ctx
    cc.wmu.lock()
    defer cc.wmu.unlock()
    wait race {
        cs.abort.receive() => {
            return cs.abort_err
        }
        ctx.done().receive() => {
            return ctx.err()
        }
        cs.req_cancel.receive() => {
            return err_request_canceled
        }
        _ => {
        }
    }
    cc.hbuf.reset()
    let (res, mutable err) = encode_request_headers(req, cs.requested_gzip, cc.peer_max_header_list_size, function(name: string, value: string) {
        cc.write_header_1(name, value)
    })
    if err != nil {
        return fmt::errorf("http2: %w", err)
    }
    let hdrs = cc.hbuf.bytes()
    let end_stream = not res.has_body and not res.has_trailers
    cs.sent_headers = true
    err = cc.write_headers_1(cs.id, end_stream, (cc.max_frame_size as integer), hdrs)
    trace_wrote_headers(cs.trace)
    return err
}

function encode_request_headers(req: &http::Request, add_gzip_header: boolean, peer_max_header_list_size: uint64, headerf: (name: string, value: string) -> unit) -> (httpcommon::EncodeHeadersResult, Error) {
    return httpcommon::encode_headers(req.context(), httpcommon::EncodeHeadersParam { request: httpcommon::Request { header: req.header, trailer: req.trailer, url: req.url, host: req.host, method: req.method, actual_content_length: actual_content_length(req) }, add_gzip_header: add_gzip_header, peer_max_header_list_size: peer_max_header_list_size, default_user_agent: DEFAULT_USER_AGENT }, headerf)
}

// cleanupWriteRequest performs post-request tasks.
//
// If err (the result of writeRequest) is non-nil and the stream is not closed,
// cleanupWriteRequest will send a reset to the peer.
function (mutable cs: &ClientStream).cleanup_write_request(mutable err: Error) {
    let mutable cc = cs.cc
    if cs.id == 0 {
        cc.decr_stream_reservations()
    }
    cc.mu.lock()
    let mutable must_close_body = false
    if (cs.req_body != nil) and (cs.req_body_closed == nil) {
        must_close_body = true
        cs.req_body_closed = Channel<struct {}>::new()
    }
    let body_closed = cs.req_body_closed
    let close_on_idle = cc.single_use or cc.do_not_reuse or cc.t.disable_keep_alives() or (cc.go_away != nil)
    let read_since_stream = cc.read_before_stream_id > cs.id
    cc.mu.unlock()
    if must_close_body {
        cs.req_body.close()
        close(body_closed)
    }
    if body_closed != nil {
        body_closed.receive()
    }
    if (err != nil) and cs.sent_end_stream {
        wait race {
            cs.peer_closed.receive() => {
                err = nil
            }
            _ => {
            }
        }
    }
    if err != nil {
        cs.abort_stream(err)
        {
            let (ce, ok) = try_as<ConnectionError>(err)
            if ok {
                cc.go_away_and_close((ce as ErrCode))
            } else if cs.sent_headers {
                {
                    let (se, ok_1) = try_as<StreamError>(err)
                    if ok_1 {
                        if se.cause != err_from_peer {
                            cc.write_stream_reset(cs.id, se.code, false, err)
                        }
                    } else {
                        let mutable ping = false
                        if not close_on_idle and not read_since_stream {
                            cc.mu.lock()
                            if not cc.rst_stream_pings_blocked {
                                if cc.pending_resets == 0 {
                                    ping = true
                                }
                                cc.pending_resets += 1
                            }
                            cc.mu.unlock()
                        }
                        cc.write_stream_reset(cs.id, ERR_CODE_CANCEL, ping, err)
                    }
                }
            }
        }
        cs.buf_pipe.close_with_error(err)
    } else {
        if cs.sent_headers and not cs.sent_end_stream {
            cc.write_stream_reset(cs.id, ERR_CODE_NO, false, nil)
        }
        cs.buf_pipe.close_with_error(err_request_canceled)
    }
    if cs.id != 0 {
        cc.forget_stream_id(cs.id)
    }
    cc.wmu.lock()
    let werr = cc.werr
    cc.wmu.unlock()
    if werr != nil {
        cc.close()
    }
    close(cs.donec)
    cc.maybe_call_state_hook()
}

// awaitOpenSlotForStreamLocked waits until len(streams) < maxConcurrentStreams.
// Must hold cc.mu.
function (mutable cc: &ClientConn).await_open_slot_for_stream_locked(cs: &ClientStream) -> Error {
    loop {
        if cc.closed and (cc.next_stream_id == 1) and (cc.streams_reserved == 0) {
            return err_client_conn_not_established
        }
        cc.last_active = time::now()
        if cc.closed or not cc.can_take_new_request_locked() {
            return err_client_conn_unusable
        }
        cc.last_idle = time::Time {}
        if cc.current_request_count_locked() < (cc.max_concurrent_streams as integer) {
            return nil
        }
        cc.pending_requests += 1
        cc.cond.wait()
        cc.pending_requests -= 1
        wait race {
            cs.abort.receive() => {
                return cs.abort_err
            }
            _ => {
            }
        }
    }
}

// requires cc.wmu be held
function (cc: &ClientConn).write_headers_1(stream_id: uint32, end_stream: boolean, max_frame_size: integer, mutable hdrs: [byte]) -> Error {
    let mutable first = true
    while (hdrs.length() > 0) and (cc.werr == nil) {
        let mutable chunk = hdrs
        if chunk.length() > max_frame_size {
            chunk = chunk[..<max_frame_size]
        }
        hdrs = hdrs[chunk.length()..]
        let end_headers = hdrs.length() == 0
        if first {
            cc.fr.write_headers(HeadersFrameParam { stream_id: stream_id, block_fragment: chunk, end_stream: end_stream, end_headers: end_headers })
            first = false
        } else {
            cc.fr.write_continuation(stream_id, end_headers, chunk)
        }
    }
    cc.bw.flush()
    return cc.werr
}

// internal error values; they don't escape to callers
// abort request body write; don't send cancel
let err_stop_req_body_write = errors::new("http2: aborting request body write")
// abort request body write, but send stream reset of cancel.
let err_stop_req_body_write_and_cancel = errors::new("http2: canceling request")
let err_req_body_too_long = errors::new("http2: request body larger than specified content length")

// frameScratchBufferLen returns the length of a buffer to use for
// outgoing request bodies to read/write to/from.
//
// It returns max(1, min(peer's advertised max frame size,
// Request.ContentLength+1, 512KB)).
function (cs: &ClientStream).frame_scratch_buffer_len(max_frame_size: integer) -> integer {
    const MAX = 512 << 10
    let mutable n = (max_frame_size as int64)
    if n > MAX {
        n = MAX
    }
    {
        let cl = cs.req_body_content_length
        if (cl != -1) and ((cl + 1) < n) {
            n = cl + 1
        }
    }
    if n < 1 {
        return 1
    }
    return (n as integer)
}

// Seven bufPools manage different frame sizes. This helps to avoid scenarios where long-running
// streaming requests using small frame sizes occupy large buffers initially allocated for prior
// requests needing big buffers. The size ranges are as follows:
// {0 KB, 16 KB], {16 KB, 32 KB], {32 KB, 64 KB], {64 KB, 128 KB], {128 KB, 256 KB],
// {256 KB, 512 KB], {512 KB, infinity}
// In practice, the maximum scratch buffer size should not exceed 512 KB due to
// frameScratchBufferLen(maxFrameSize), thus the "infinity pool" should never be used.
// It exists mainly as a safety measure, for potential future increases in max buffer size.
let mutable buf_pools: [sync::Pool; 7]

function buf_pool_index(mutable size: integer) -> integer {
    if size <= 16384 {
        return 0
    }
    size -= 1
    let bits_1 = bits::len((size as uint))
    let index = bits_1 - 14
    if index >= buf_pools.length() {
        return buf_pools.length() - 1
    }
    return index
}

function (cs: &ClientStream).write_request_body(req: &http::Request) -> Error {
    let mutable err: Error = nil
    function() {
        let cc = cs.cc
        let body = cs.req_body
        let mutable sent_end = false
        let has_trailers = req.trailer != nil
        let mutable remain_len = cs.req_body_content_length
        let has_content_len = remain_len != -1
        cc.mu.lock()
        let max_frame_size = (cc.max_frame_size as integer)
        cc.mu.unlock()
        let scratch_len = cs.frame_scratch_buffer_len(max_frame_size)
        let mutable buf: [byte] = nil
        let index = buf_pool_index(scratch_len)
        {
            let (bp, ok) = try_as<&[byte]>(buf_pools[index].get())
            if ok and ((*bp).length() >= scratch_len) {
                defer buf_pools[index].put(bp)
                buf = *bp
            } else {
                buf = ([byte])::with_length(scratch_len)
                defer buf_pools[index].put(&buf)
            }
        }
        let mutable saw_eof: boolean = false
        while not saw_eof {
            let (n, mutable err_1) = body.read(buf)
            if has_content_len {
                remain_len -= (n as int64)
                if (remain_len == 0) and (err_1 == nil) {
                    let scratch: [byte; 1] = ([byte; 1])::zero()
                    let mutable n1: integer = 0
                    (n1, err_1) = body.read(scratch[..])
                    remain_len -= (n1 as int64)
                }
                if remain_len < 0 {
                    err_1 = err_req_body_too_long
                    err = err_1
                    return
                }
            }
            if err_1 != nil {
                cc.mu.lock()
                let body_closed = cs.req_body_closed != nil
                cc.mu.unlock()
                when {
                    body_closed => {
                        err = err_stop_req_body_write
                        return
                    }
                    (err_1 == io::eof) => {
                        saw_eof = true
                        err_1 = nil
                    }
                    _ => {
                        err = err_1
                        return
                    }
                }
            }
            let mutable remain = buf[..<n]
            while (remain.length() > 0) and (err_1 == nil) {
                let mutable allowed: int32 = 0
                (allowed, err_1) = cs.await_flow_control(remain.length())
                if err_1 != nil {
                    err = err_1
                    return
                }
                cc.wmu.lock()
                let data = remain[..<allowed]
                remain = remain[allowed..]
                sent_end = saw_eof and (remain.length() == 0) and not has_trailers
                err_1 = cc.fr.write_data(cs.id, sent_end, data)
                if err_1 == nil {
                    err_1 = cc.bw.flush()
                }
                cc.wmu.unlock()
            }
            if err_1 != nil {
                err = err_1
                return
            }
        }
        if sent_end {
            err = nil
            return
        }
        cc.mu.lock()
        let trailer = req.trailer
        err = cs.abort_err
        cc.mu.unlock()
        if err != nil {
            err = err
            return
        }
        cc.wmu.lock()
        defer cc.wmu.unlock()
        let mutable trls: [byte] = nil
        if trailer.length() > 0 {
            (trls, err) = cc.encode_trailers(trailer)
            if err != nil {
                err = err
                return
            }
        }
        if trls.length() > 0 {
            err = cc.write_headers_1(cs.id, true, max_frame_size, trls)
        } else {
            err = cc.fr.write_data(cs.id, true, nil)
        }
        {
            let ferr = cc.bw.flush()
            if (ferr != nil) and (err == nil) {
                err = ferr
            }
        }
        err = err
        return
    }()
    return err
}

// awaitFlowControl waits for [1, min(maxBytes, cc.cs.maxFrameSize)] flow
// control tokens from the server.
// It returns either the non-zero number of tokens taken or an error
// if the stream is dead.
function (cs: &ClientStream).await_flow_control(max_bytes: integer) -> (int32, Error) {
    let cc = cs.cc
    let ctx = cs.ctx
    cc.mu.lock()
    defer cc.mu.unlock()
    loop {
        if cc.closed {
            return (0, err_client_conn_closed)
        }
        if cs.req_body_closed != nil {
            return (0, err_stop_req_body_write)
        }
        wait race {
            cs.abort.receive() => {
                return (0, cs.abort_err)
            }
            ctx.done().receive() => {
                return (0, ctx.err())
            }
            cs.req_cancel.receive() => {
                return (0, err_request_canceled)
            }
            _ => {
            }
        }
        let (avail, ok) = cs.flow.available_1()
        if not ok {
            return (0, (ERR_CODE_FLOW_CONTROL as ConnectionError))
        }
        if avail > 0 {
            let mutable take = avail
            if (take as integer) > max_bytes {
                take = (max_bytes as int32)
            }
            if take > (cc.max_frame_size as int32) {
                take = (cc.max_frame_size as int32)
            }
            cs.flow.take(take)
            return (take, nil)
        }
        cc.cond.wait()
    }
}

// requires cc.wmu be held.
function (cc: &ClientConn).encode_trailers(trailer: http::Header) -> ([byte], Error) {
    cc.hbuf.reset()
    let mutable hl_size = (0 as uint64)
    for (k, vv) in trailer {
        for v in vv {
            let hf = hpack::HeaderField { name: k, value: v }
            hl_size += (hf.size() as uint64)
        }
    }
    if hl_size > cc.peer_max_header_list_size {
        return (nil, err_request_header_list_size)
    }
    for (k_1, vv_1) in trailer {
        let (low_key, ascii) = httpcommon::lower_header(k_1)
        if not ascii {
            continue
        }
        for v_1 in vv_1 {
            cc.write_header_1(low_key, v_1)
        }
    }
    return (cc.hbuf.bytes(), nil)
}

function (cc: &ClientConn).write_header_1(name: string, value: string) {
    if verbose_logs {
        log::printf("http2: Transport encoding header %q = %q", name, value)
    }
    cc.henc.write_field(hpack::HeaderField { name: name, value: value })
}

struct ResAndError {
    _: Incomparable,
    res: &http::Response,
    err: Error,
}

// requires cc.mu be held.
function (mutable cc: &ClientConn).add_stream_locked(mutable cs: &ClientStream) {
    cs.flow.conn = &cc.flow
    cs.inflow.init_1(cc.initial_stream_recv_window_size)
    cs.id = cc.next_stream_id
    cc.next_stream_id += 2
    cc.streams[cs.id] = cs
    if cs.id == 0 {
        panic("assigned stream ID 0")
    }
}

function (mutable cc: &ClientConn).forget_stream_id(id: uint32) {
    cc.mu.lock()
    let slen = cc.streams.length()
    cc.streams.remove(id)
    if cc.streams.length() != (slen - 1) {
        panic("forgetting unknown stream id")
    }
    cc.last_active = time::now()
    if (cc.streams.length() == 0) and (cc.idle_timer != nil) {
        cc.idle_timer.reset(cc.idle_timeout)
        cc.last_idle = time::now()
    }
    cc.cond.broadcast()
    let close_on_idle = cc.single_use or cc.do_not_reuse or cc.t.disable_keep_alives() or (cc.go_away != nil)
    if close_on_idle and (cc.streams_reserved == 0) and (cc.streams.length() == 0) {
        if verbose_logs {
            cc.vlogf("http2: Transport closing idle conn %p (forSingleUse=%v, maxStream=%v)", cc, cc.single_use, cc.next_stream_id - 2)
        }
        cc.closed = true
        defer cc.close_conn_1()
    }
    cc.mu.unlock()
}

// clientConnReadLoop is the state owned by the clientConn's frame-reading readLoop.
struct ClientConnReadLoop {
    _: Incomparable,
    cc: &ClientConn,
}

// readLoop runs in its own goroutine and reads and dispatches frames.
function (mutable cc: &ClientConn).read_loop() {
    let rl = &ClientConnReadLoop { cc: cc }
    defer rl.cleanup()
    cc.reader_err = rl.run()
    {
        let (ce, ok) = try_as<ConnectionError>(cc.reader_err)
        if ok {
            cc.wmu.lock()
            cc.fr.write_go_away(0, (ce as ErrCode), nil)
            cc.wmu.unlock()
        }
    }
}

function is_eof_or_net_read_error(err: Error) -> boolean {
    if err == io::eof {
        return true
    }
    let (ne, ok) = try_as<&net::OpError>(err)
    return ok and (ne.op == "read")
}

function (rl: &ClientConnReadLoop).cleanup() {
    let mutable cc = rl.cc
    defer cc.close_conn_1()
    defer close(cc.reader_done)
    if cc.idle_timer != nil {
        cc.idle_timer.stop()
    }
    let mutable err = cc.reader_err
    cc.mu.lock()
    if (cc.go_away != nil) and is_eof_or_net_read_error(err) {
        err = GoAwayError { last_stream_id: cc.go_away.last_stream_id, err_code: cc.go_away.err_code, debug_data: cc.go_away_debug }
    } else if err == io::eof {
        err = io::err_unexpected_eof
    }
    cc.closed = true
    let mutable unused_wait_time = 5 * time::SECOND
    if (cc.idle_timeout > 0) and (unused_wait_time > cc.idle_timeout) {
        unused_wait_time = cc.idle_timeout
    }
    let idle_time = time::now().sub(cc.last_active)
    if (atomic::load_uint32(&cc.atomic_reused) == 0) and (idle_time < unused_wait_time) and not cc.closed_on_idle {
        cc.idle_timer = time::after_func(unused_wait_time - idle_time, function() {
            cc.t.conn_pool().mark_dead(cc)
        })
    } else {
        cc.mu.unlock()
        cc.t.conn_pool().mark_dead(cc)
        cc.mu.lock()
    }
    for (_, cs) in cc.streams {
        wait race {
            cs.peer_closed.receive() => {
            }
            _ => {
                cs.abort_stream_locked(err)
            }
        }
    }
    cc.cond.broadcast()
    cc.mu.unlock()
    if not cc.seen_settings {
        cc.extended_connect_allowed = true
        close(cc.seen_settings_chan)
    }
}

// countReadFrameError calls Transport.CountError with a string
// representing err.
function (cc: &ClientConn).count_read_frame_error(err: Error) {
    let f = cc.t.count_error
    if (f == nil) or (err == nil) {
        return
    }
    {
        let (ce, ok) = try_as<ConnectionError>(err)
        if ok {
            let err_code = (ce as ErrCode)
            f(fmt::sprintf("read_frame_conn_error_%s", err_code.string_token()))
            return
        }
    }
    if errors::is(err, io::eof) {
        f("read_frame_eof")
        return
    }
    if errors::is(err, io::err_unexpected_eof) {
        f("read_frame_unexpected_eof")
        return
    }
    if errors::is(err, err_frame_too_large) {
        f("read_frame_too_large")
        return
    }
    f("read_frame_other")
}

function (rl: &ClientConnReadLoop).run() -> Error {
    let cc = rl.cc
    let mutable got_settings = false
    let read_idle_timeout = cc.read_idle_timeout
    let mutable t: &time::Timer = nil
    if read_idle_timeout != 0 {
        t = time::after_func(read_idle_timeout, cc.health_check)
    }
    loop {
        let (f, mutable err) = cc.fr.read_frame()
        if t != nil {
            t.reset(read_idle_timeout)
        }
        if err != nil {
            cc.vlogf("http2: Transport readFrame error on conn %p: (%T) %v", cc, err, err)
        }
        {
            let (mutable se, ok) = try_as<StreamError>(err)
            if ok {
                {
                    let cs = rl.stream_by_id(se.stream_id, NOT_HEADER_OR_DATA_FRAME)
                    if cs != nil {
                        if se.cause == nil {
                            se.cause = cc.fr.err_detail
                        }
                        rl.end_stream_error(cs, se)
                    }
                }
                continue
            } else if err != nil {
                cc.count_read_frame_error(err)
                return err
            }
        }
        if verbose_logs {
            cc.vlogf("http2: Transport received %s", summarize_frame(f))
        }
        if not got_settings {
            {
                let (_, ok_1) = try_as<&SettingsFrame>(f)
                if not ok_1 {
                    cc.logf("protocol error: received %T before a SETTINGS frame", f)
                    return (ERR_CODE_PROTOCOL as ConnectionError)
                }
            }
            got_settings = true
        }
        when f is {
            &MetaHeadersFrame as f_1 => {
                err = rl.process_headers(f_1)
            }
            &DataFrame as f_1 => {
                err = rl.process_data(f_1)
            }
            &GoAwayFrame as f_1 => {
                err = rl.process_go_away(f_1)
            }
            &RSTStreamFrame as f_1 => {
                err = rl.process_reset_stream(f_1)
            }
            &SettingsFrame as f_1 => {
                err = rl.process_settings(f_1)
            }
            &PushPromiseFrame as f_1 => {
                err = rl.process_push_promise(f_1)
            }
            &WindowUpdateFrame as f_1 => {
                err = rl.process_window_update(f_1)
            }
            &PingFrame as f_1 => {
                err = rl.process_ping(f_1)
            }
            _ => {
                let f_1 = f
                cc.logf("Transport: unhandled response frame type %T", f_1)
            }
        }
        if err != nil {
            if verbose_logs {
                cc.vlogf("http2: Transport conn %p received error from processing frame %v: %v", cc, summarize_frame(f), err)
            }
            return err
        }
    }
}

function (rl: &ClientConnReadLoop).process_headers(f: &MetaHeadersFrame) -> Error {
    let mutable cs = rl.stream_by_id(f.stream_id, HEADER_OR_DATA_FRAME)
    if cs == nil {
        return nil
    }
    if cs.read_closed {
        rl.end_stream_error(cs, StreamError { stream_id: f.stream_id, code: ERR_CODE_PROTOCOL, cause: errors::new("protocol error: headers after END_STREAM") })
        return nil
    }
    if not cs.first_byte {
        if cs.trace != nil {
            trace_first_response_byte(cs.trace)
        }
        cs.first_byte = true
    }
    if not cs.past_headers {
        cs.past_headers = true
    } else {
        return rl.process_trailers(cs, f)
    }
    let (res, err) = rl.handle_response(cs, f)
    if err != nil {
        {
            let (_, ok) = try_as<ConnectionError>(err)
            if ok {
                return err
            }
        }
        rl.end_stream_error(cs, StreamError { stream_id: f.stream_id, code: ERR_CODE_PROTOCOL, cause: err })
        return nil
    }
    if res == nil {
        return nil
    }
    cs.res_trailer = &res.trailer
    cs.res = res
    close(cs.resp_header_recv)
    if f.stream_ended() {
        rl.end_stream(cs)
    }
    return nil
}

// may return error types nil, or ConnectionError. Any other error value
// is a StreamError of type ErrCodeProtocol. The returned error in that case
// is the detail.
//
// As a special case, handleResponse may return (nil, nil) to skip the
// frame (currently only used for 1xx responses).
function (rl: &ClientConnReadLoop).handle_response(mutable cs: &ClientStream, f: &MetaHeadersFrame) -> (&http::Response, Error) {
    if f.truncated {
        return (nil, err_response_header_list_size)
    }
    let status = f.pseudo_value("status")
    if status == "" {
        return (nil, errors::new("malformed response from server: missing status pseudo header"))
    }
    let (status_code, err) = strconv::atoi(status)
    if err != nil {
        return (nil, errors::new("malformed response from server: malformed non-numeric status pseudo header"))
    }
    let regular_fields = f.regular_fields()
    let mutable strs = ([string])::with_length(regular_fields.length())
    let mutable header = http::Header::with_capacity(regular_fields.length())
    let mutable res = &http::Response { proto: "HTTP/2.0", proto_major: 2, header: header, status_code: status_code, status: status + " " + http::status_text(status_code) }
    for hf in regular_fields {
        let key = httpcommon::canonical_header(hf.name)
        if key == "Trailer" {
            let mutable t = res.trailer
            if t == nil {
                t = http::Header::new()
                res.trailer = t
            }
            foreach_header_element(hf.value, function(v: string) {
                t[httpcommon::canonical_header(v)] = nil
            })
        } else {
            let mutable vv = header[key]
            if (vv == nil) and (strs.length() > 0) {
                (vv, strs) = (strs[..<1].with_max_capacity(1), strs[1..])
                vv[0] = hf.value
                header[key] = vv
            } else {
                header[key] = vv.appending(hf.value)
            }
        }
    }
    if (status_code >= 100) and (status_code <= 199) {
        if f.stream_ended() {
            return (nil, errors::new("1xx informational response with END_STREAM flag"))
        }
        {
            let fn = cs.get1xx_trace_func()
            if fn != nil {
                {
                    let err_1 = fn(status_code, (header as textproto::MIMEHeader))
                    if err_1 != nil {
                        return (nil, err_1)
                    }
                }
            } else {
                let mutable limit = (cs.cc.t.max_header_list_size_1() as int64)
                {
                    let t1 = cs.cc.t.t1
                    if (t1 != nil) and (t1.max_response_header_bytes > limit) {
                        limit = t1.max_response_header_bytes
                    }
                }
                for h in f.fields {
                    cs.total_header_size += (h.size() as int64)
                }
                if cs.total_header_size > limit {
                    if verbose_logs {
                        log::printf("http2: 1xx informational responses too large")
                    }
                    return (nil, errors::new("header list too large"))
                }
            }
        }
        if status_code == 100 {
            trace_got100_continue(cs.trace)
            wait race {
                cs.on100.send(struct {} {}) => {
                }
                _ => {
                }
            }
        }
        cs.past_headers = false
        return (nil, nil)
    }
    for k in conn_headers {
        res.header.remove(k)
    }
    res.content_length = -1
    {
        let (clens, ok) = res.header["Content-Length"]
        if ok {
            let conflicting = slices::contains_func(clens[1..], function(clen: string) -> boolean {
                return clen != clens[0]
            })
            let (cl, err_2) = strconv::parse_uint(clens[0], 10, 63)
            if conflicting or (err_2 != nil) {
                res.header.remove("Content-Length")
            } else {
                res.header["Content-Length"] = clens[..<1]
                res.content_length = (cl as int64)
            }
        }
    }
    if (res.content_length < 0) and f.stream_ended() and not cs.is_head {
        res.content_length = 0
    }
    if cs.is_head {
        res.body = no_body
        return (res, nil)
    }
    if f.stream_ended() {
        if res.content_length > 0 {
            res.body = MissingBody {}
        } else {
            res.body = no_body
        }
        return (res, nil)
    }
    cs.buf_pipe.set_buffer(&DataBuffer { expected: res.content_length })
    cs.bytes_remain = res.content_length
    res.body = TransportResponseBody { cs: cs }
    if cs.requested_gzip and ascii_equal_fold(res.header.get("Content-Encoding"), "gzip") {
        res.header.del("Content-Encoding")
        res.header.del("Content-Length")
        res.content_length = -1
        res.body = &GzipReader { body: res.body }
        res.uncompressed = true
    }
    return (res, nil)
}

function (rl: &ClientConnReadLoop).process_trailers(mutable cs: &ClientStream, f: &MetaHeadersFrame) -> Error {
    if cs.past_trailers {
        return (ERR_CODE_PROTOCOL as ConnectionError)
    }
    cs.past_trailers = true
    if not f.stream_ended() {
        return (ERR_CODE_PROTOCOL as ConnectionError)
    }
    if f.pseudo_fields().length() > 0 {
        return (ERR_CODE_PROTOCOL as ConnectionError)
    }
    let mutable trailer = http::Header::new()
    for hf in f.regular_fields() {
        let key = httpcommon::canonical_header(hf.name)
        trailer[key] = trailer[key].appending(hf.value)
    }
    cs.trailer = trailer
    rl.end_stream(cs)
    return nil
}

// transportResponseBody is the concrete type of Transport.RoundTrip's
// Response.Body. It is an io.ReadCloser.
struct TransportResponseBody {
    cs: &ClientStream,
}

export function (b: TransportResponseBody).read(p: [byte]) -> (integer, Error) {
    let mutable n: integer = 0
    let mutable err: Error = nil
    function() {
        let mutable cs = b.cs
        let cc = cs.cc
        if cs.read_err != nil {
            (n, err) = (0, cs.read_err)
            return
        }
        (n, err) = b.cs.buf_pipe.read(p)
        if cs.bytes_remain != -1 {
            if (n as int64) > cs.bytes_remain {
                n = (cs.bytes_remain as integer)
                if err == nil {
                    err = errors::new("net/http: server replied with more than declared Content-Length; truncated")
                    cs.abort_stream(err)
                }
                cs.read_err = err
                (n, err) = ((cs.bytes_remain as integer), err)
                return
            }
            cs.bytes_remain -= (n as int64)
            if (err == io::eof) and (cs.bytes_remain > 0) {
                err = io::err_unexpected_eof
                cs.read_err = err
                (n, err) = (n, err)
                return
            }
        }
        if n == 0 {
            return
        }
        cc.mu.lock()
        let conn_add = cc.inflow.add(n)
        let mutable stream_add: int32 = 0
        if err == nil {
            stream_add = cs.inflow.add(n)
        }
        cc.mu.unlock()
        if (conn_add != 0) or (stream_add != 0) {
            cc.wmu.lock()
            defer cc.wmu.unlock()
            if conn_add != 0 {
                cc.fr.write_window_update(0, must_uint31(conn_add))
            }
            if stream_add != 0 {
                cc.fr.write_window_update(cs.id, must_uint31(stream_add))
            }
            cc.bw.flush()
        }
        return
    }()
    return (n, err)
}

let err_closed_response_body = errors::new("http2: response body closed")

export function (b: TransportResponseBody).close() -> Error {
    let cs = b.cs
    let cc = cs.cc
    cs.buf_pipe.break_with_error(err_closed_response_body)
    cs.abort_stream(err_closed_response_body)
    let unread = cs.buf_pipe.len()
    if unread > 0 {
        cc.mu.lock()
        let conn_add = cc.inflow.add(unread)
        cc.mu.unlock()
        cc.wmu.lock()
        if conn_add > 0 {
            cc.fr.write_window_update(0, (conn_add as uint32))
        }
        cc.bw.flush()
        cc.wmu.unlock()
    }
    wait race {
        cs.donec.receive() => {
        }
        cs.ctx.done().receive() => {
            return nil
        }
        cs.req_cancel.receive() => {
            return err_request_canceled
        }
    }
    return nil
}

function (rl: &ClientConnReadLoop).process_data(f: &DataFrame) -> Error {
    let cc = rl.cc
    let cs = rl.stream_by_id(f.stream_id, HEADER_OR_DATA_FRAME)
    let data = f.data()
    if cs == nil {
        cc.mu.lock()
        let never_sent = cc.next_stream_id
        cc.mu.unlock()
        if f.stream_id >= never_sent {
            cc.logf("http2: Transport received unsolicited DATA frame; closing connection")
            return (ERR_CODE_PROTOCOL as ConnectionError)
        }
        if f.length > 0 {
            cc.mu.lock()
            let ok = cc.inflow.take(f.length)
            let conn_add = cc.inflow.add((f.length as integer))
            cc.mu.unlock()
            if not ok {
                return (ERR_CODE_FLOW_CONTROL as ConnectionError)
            }
            if conn_add > 0 {
                cc.wmu.lock()
                cc.fr.write_window_update(0, (conn_add as uint32))
                cc.bw.flush()
                cc.wmu.unlock()
            }
        }
        return nil
    }
    if cs.read_closed {
        cc.logf("protocol error: received DATA after END_STREAM")
        rl.end_stream_error(cs, StreamError { stream_id: f.stream_id, code: ERR_CODE_PROTOCOL })
        return nil
    }
    if not cs.past_headers {
        cc.logf("protocol error: received DATA before a HEADERS frame")
        rl.end_stream_error(cs, StreamError { stream_id: f.stream_id, code: ERR_CODE_PROTOCOL })
        return nil
    }
    if f.length > 0 {
        if cs.is_head and (data.length() > 0) {
            cc.logf("protocol error: received DATA on a HEAD request")
            rl.end_stream_error(cs, StreamError { stream_id: f.stream_id, code: ERR_CODE_PROTOCOL })
            return nil
        }
        cc.mu.lock()
        if not take_inflows(&cc.inflow, &cs.inflow, f.length) {
            cc.mu.unlock()
            return (ERR_CODE_FLOW_CONTROL as ConnectionError)
        }
        let mutable refund: integer = 0
        {
            let pad = (f.length as integer) - data.length()
            if pad > 0 {
                refund += pad
            }
        }
        let mutable did_reset = false
        let mutable err: Error = nil
        if data.length() > 0 {
            {
                (_, err) = cs.buf_pipe.write(data)
                if err != nil {
                    did_reset = true
                    refund += data.length()
                }
            }
        }
        let send_conn = cc.inflow.add(refund)
        let mutable send_stream: int32 = 0
        if not did_reset {
            send_stream = cs.inflow.add(refund)
        }
        cc.mu.unlock()
        if (send_conn > 0) or (send_stream > 0) {
            cc.wmu.lock()
            if send_conn > 0 {
                cc.fr.write_window_update(0, (send_conn as uint32))
            }
            if send_stream > 0 {
                cc.fr.write_window_update(cs.id, (send_stream as uint32))
            }
            cc.bw.flush()
            cc.wmu.unlock()
        }
        if err != nil {
            rl.end_stream_error(cs, err)
            return nil
        }
    }
    if f.stream_ended() {
        rl.end_stream(cs)
    }
    return nil
}

function (rl: &ClientConnReadLoop).end_stream(mutable cs: &ClientStream) {
    if not cs.read_closed {
        cs.read_closed = true
        rl.cc.mu.lock()
        defer rl.cc.mu.unlock()
        cs.buf_pipe.close_with_error_and_code(io::eof, cs.copy_trailers)
        close(cs.peer_closed)
    }
}

function (rl: &ClientConnReadLoop).end_stream_error(mutable cs: &ClientStream, err: Error) {
    cs.read_aborted = true
    cs.abort_stream(err)
}

function (rl: &ClientConnReadLoop).end_stream_error_locked(mutable cs: &ClientStream, err: Error) {
    cs.read_aborted = true
    cs.abort_stream_locked(err)
}

// Constants passed to streamByID for documentation purposes.
const HEADER_OR_DATA_FRAME = true
const NOT_HEADER_OR_DATA_FRAME = false

// streamByID returns the stream with the given id, or nil if no stream has that id.
// If headerOrData is true, it clears rst.StreamPingsBlocked.
function (rl: &ClientConnReadLoop).stream_by_id(id: uint32, header_or_data: boolean) -> &ClientStream {
    rl.cc.mu.lock()
    defer rl.cc.mu.unlock()
    return rl.stream_by_id_locked(id, header_or_data)
}

function (mutable rl: &ClientConnReadLoop).stream_by_id_locked(id: uint32, header_or_data: boolean) -> &ClientStream {
    if header_or_data {
        rl.cc.rst_stream_pings_blocked = false
    }
    rl.cc.read_before_stream_id = rl.cc.next_stream_id
    let cs = rl.cc.streams[id]
    if (cs != nil) and not cs.read_aborted {
        return cs
    }
    return nil
}

function (cs: &ClientStream).copy_trailers() {
    for (k, vv) in cs.trailer {
        let t = cs.res_trailer
        if *t == nil {
            *t = http::Header::new()
        }
        (*t)[k] = vv
    }
}

function (rl: &ClientConnReadLoop).process_go_away(f: &GoAwayFrame) -> Error {
    let cc = rl.cc
    cc.t.conn_pool().mark_dead(cc)
    if f.err_code != 0 {
        cc.vlogf("transport got GOAWAY with error code = %v", f.err_code)
        {
            let fn = cc.t.count_error
            if fn != nil {
                fn("recv_goaway_" + f.err_code.string_token())
            }
        }
    }
    cc.set_go_away(f)
    return nil
}

function (rl: &ClientConnReadLoop).process_settings(f: &SettingsFrame) -> Error {
    let cc = rl.cc
    cc.wmu.lock()
    defer cc.wmu.unlock()
    {
        let err = rl.process_settings_no_write(f)
        if err != nil {
            return err
        }
    }
    if not f.is_ack() {
        cc.fr.write_settings_ack()
        cc.bw.flush()
    }
    return nil
}

function (rl: &ClientConnReadLoop).process_settings_no_write(f: &SettingsFrame) -> Error {
    let mutable cc = rl.cc
    defer cc.maybe_call_state_hook()
    cc.mu.lock()
    defer cc.mu.unlock()
    if f.is_ack() {
        if cc.want_settings_ack {
            cc.want_settings_ack = false
            return nil
        }
        return (ERR_CODE_PROTOCOL as ConnectionError)
    }
    let mutable seen_max_concurrent_streams: boolean = false
    let err_1 = f.foreach_setting(function(s: Setting) -> Error {
        {
            let err = s.valid()
            if err != nil {
                return err
            }
        }
        when s.id is {
            SETTING_MAX_FRAME_SIZE => {
                cc.max_frame_size = s.val
            }
            SETTING_MAX_CONCURRENT_STREAMS => {
                cc.max_concurrent_streams = s.val
                seen_max_concurrent_streams = true
            }
            SETTING_MAX_HEADER_LIST_SIZE => {
                cc.peer_max_header_list_size = (s.val as uint64)
            }
            SETTING_INITIAL_WINDOW_SIZE => {
                if not cc.flow.change_initial_window_size((s.val as int64)) {
                    return (ERR_CODE_FLOW_CONTROL as ConnectionError)
                }
                cc.cond.broadcast()
            }
            SETTING_HEADER_TABLE_SIZE => {
                cc.henc.set_max_dynamic_table_size(s.val)
                cc.peer_max_header_table_size = s.val
            }
            SETTING_ENABLE_CONNECT_PROTOCOL => {
                if not cc.seen_settings {
                    cc.extended_connect_allowed = s.val == 1
                }
            }
            _ => {
                cc.vlogf("Unhandled Setting: %v", s)
            }
        }
        return nil
    })
    if err_1 != nil {
        return err_1
    }
    if not cc.seen_settings {
        if not seen_max_concurrent_streams {
            cc.max_concurrent_streams = DEFAULT_MAX_CONCURRENT_STREAMS
        }
        close(cc.seen_settings_chan)
        cc.seen_settings = true
    }
    return nil
}

function (rl: &ClientConnReadLoop).process_window_update(f: &WindowUpdateFrame) -> Error {
    let cc = rl.cc
    cc.mu.lock()
    defer cc.mu.unlock()
    if f.stream_id == 0 {
        if not cc.flow.add((f.increment as int32)) {
            return (ERR_CODE_FLOW_CONTROL as ConnectionError)
        }
    } else {
        let cs = rl.stream_by_id_locked(f.stream_id, NOT_HEADER_OR_DATA_FRAME)
        if cs == nil {
            return nil
        }
        if not cs.flow.add((f.increment as int32)) {
            if cs.flow.conn.flow_err {
                return (ERR_CODE_FLOW_CONTROL as ConnectionError)
            }
            rl.end_stream_error_locked(cs, StreamError { stream_id: f.stream_id, code: ERR_CODE_FLOW_CONTROL })
            return nil
        }
    }
    cc.cond.broadcast()
    return nil
}

function (rl: &ClientConnReadLoop).process_reset_stream(f: &RSTStreamFrame) -> Error {
    let cs = rl.stream_by_id(f.stream_id, NOT_HEADER_OR_DATA_FRAME)
    if cs == nil {
        return nil
    }
    let mutable serr = stream_error(cs.id, f.err_code)
    serr.cause = err_from_peer
    if f.err_code == ERR_CODE_PROTOCOL {
        rl.cc.set_do_not_reuse()
    }
    {
        let fn = cs.cc.t.count_error
        if fn != nil {
            fn("recv_rststream_" + f.err_code.string_token())
        }
    }
    cs.abort_stream(serr)
    cs.buf_pipe.close_with_error(serr)
    return nil
}

// Ping sends a PING frame to the server and waits for the ack.
function (mutable cc: &ClientConn).ping_1(ctx: context::Context) -> Error {
    let c = Channel<struct {}>::new()
    let p: [byte; 8] = ([byte; 8])::zero()
    loop {
        {
            let (_, err) = rand::read(p[..])
            if err != nil {
                return err
            }
        }
        cc.mu.lock()
        {
            let (_, found) = cc.pings[p]
            if not found {
                cc.pings[p] = c
                cc.mu.unlock()
                break
            }
        }
        cc.mu.unlock()
    }
    let mutable ping_error: Error = nil
    let errc = Channel<struct {}>::new()
    concurrently { function() {
        cc.wmu.lock()
        defer cc.wmu.unlock()
        {
            ping_error = cc.fr.write_ping(false, p)
            if ping_error != nil {
                close(errc)
                return
            }
        }
        {
            ping_error = cc.bw.flush()
            if ping_error != nil {
                close(errc)
                return
            }
        }
    }() }
    wait race {
        c.receive() => {
            return nil
        }
        errc.receive() => {
            return ping_error
        }
        ctx.done().receive() => {
            return ctx.err()
        }
        cc.reader_done.receive() => {
            return cc.reader_err
        }
    }
}

function (rl: &ClientConnReadLoop).process_ping(f: &PingFrame) -> Error {
    if f.is_ack() {
        let mutable cc = rl.cc
        defer cc.maybe_call_state_hook()
        cc.mu.lock()
        defer cc.mu.unlock()
        {
            let (c, ok) = cc.pings[f.data]
            if ok {
                close(c)
                cc.pings.remove(f.data)
            }
        }
        if cc.pending_resets > 0 {
            cc.pending_resets = 0
            cc.rst_stream_pings_blocked = true
            cc.cond.broadcast()
        }
        return nil
    }
    let mutable cc_1 = rl.cc
    cc_1.wmu.lock()
    defer cc_1.wmu.unlock()
    {
        let err = cc_1.fr.write_ping(true, f.data)
        if err != nil {
            return err
        }
    }
    return cc_1.bw.flush()
}

function (rl: &ClientConnReadLoop).process_push_promise(f: &PushPromiseFrame) -> Error {
    return (ERR_CODE_PROTOCOL as ConnectionError)
}

// writeStreamReset sends a RST_STREAM frame.
// When ping is true, it also sends a PING frame with a random payload.
function (cc: &ClientConn).write_stream_reset(stream_id: uint32, code: ErrCode, ping: boolean, err: Error) {
    cc.wmu.lock()
    cc.fr.write_rst_stream(stream_id, code)
    if ping {
        let payload: [byte; 8] = ([byte; 8])::zero()
        rand::read(payload[..])
        cc.fr.write_ping(false, payload)
    }
    cc.bw.flush()
    cc.wmu.unlock()
}

let err_response_header_list_size = errors::new("http2: response header list larger than advertised limit")
let err_request_header_list_size = httpcommon::err_request_header_list_size

function (cc: &ClientConn).logf(format: string, args: [any]...) {
    cc.t.logf(format, args...)
}

function (cc: &ClientConn).vlogf(format: string, args: [any]...) {
    cc.t.vlogf(format, args...)
}

let no_body: io::ReadCloser = NoBodyReader {}

struct NoBodyReader {
}

export function (self_recv: NoBodyReader).close() -> Error {
    return nil
}

export function (self_recv: NoBodyReader).read(_: [byte]) -> (integer, Error) {
    return (0, io::eof)
}

struct MissingBody {
}

export function (self_recv: MissingBody).close() -> Error {
    return nil
}

export function (self_recv: MissingBody).read(_: [byte]) -> (integer, Error) {
    return (0, io::err_unexpected_eof)
}

function str_slice_contains(ss: [string], s: string) -> boolean {
    for v in ss {
        if v == s {
            return true
        }
    }
    return false
}

struct ErringRoundTripper {
    err: Error,
}

export function (rt: ErringRoundTripper).round_trip_err() -> Error {
    return rt.err
}

export function (rt: ErringRoundTripper).round_trip(_: &http::Request) -> (&http::Response, Error) {
    return (nil, rt.err)
}

let err_concurrent_read_on_res_body = errors::new("http2: concurrent read on response body")

// gzipReader wraps a response body so it can lazily
// get gzip.Reader from the pool on the first call to Read.
// After Close is called it puts gzip.Reader to the pool immediately
// if there is no Read in progress or later when Read completes.
struct GzipReader {
    _: Incomparable,
    body: io::ReadCloser,
    mu: sync::Mutex,
    zr: &gzip::Reader,
    zerr: Error,
}

struct EofReader {
}

export function (self_recv: EofReader).read(_: [byte]) -> (integer, Error) {
    return (0, io::eof)
}

export function (self_recv: EofReader).read_byte() -> (byte, Error) {
    return (0, io::eof)
}

let gzip_pool = sync::Pool { new: function() -> any {
    return &gzip::Reader {}
} }

// gzipPoolGet gets a gzip.Reader from the pool and resets it to read from r.
function gzip_pool_get(r: io::Reader) -> (&gzip::Reader, Error) {
    let zr = assert_as<&gzip::Reader>(gzip_pool.get())
    {
        let err = zr.reset(r)
        if err != nil {
            gzip_pool_put(zr)
            return (nil, err)
        }
    }
    return (zr, nil)
}

// gzipPoolPut puts a gzip.Reader back into the pool.
function gzip_pool_put(zr: &gzip::Reader) {
    let r: flate::Reader = EofReader {}
    zr.reset(r)
    gzip_pool.put(zr)
}

// acquire returns a gzip.Reader for reading response body.
// The reader must be released after use.
function (mutable gz: &GzipReader).acquire() -> (&gzip::Reader, Error) {
    gz.mu.lock()
    defer gz.mu.unlock()
    if gz.zerr != nil {
        return (nil, gz.zerr)
    }
    if gz.zr == nil {
        (gz.zr, gz.zerr) = gzip_pool_get(gz.body)
        if gz.zerr != nil {
            return (nil, gz.zerr)
        }
    }
    let ret = gz.zr
    (gz.zr, gz.zerr) = (nil, err_concurrent_read_on_res_body)
    return (ret, nil)
}

// release returns the gzip.Reader to the pool if Close was called during Read.
function (mutable gz: &GzipReader).release_1(zr: &gzip::Reader) {
    gz.mu.lock()
    defer gz.mu.unlock()
    if gz.zerr == err_concurrent_read_on_res_body {
        (gz.zr, gz.zerr) = (zr, nil)
    } else {
        gzip_pool_put(zr)
    }
}

// close returns the gzip.Reader to the pool immediately or
// signals release to do so after Read completes.
function (mutable gz: &GzipReader).close_1() {
    gz.mu.lock()
    defer gz.mu.unlock()
    if (gz.zerr == nil) and (gz.zr != nil) {
        gzip_pool_put(gz.zr)
        gz.zr = nil
    }
    gz.zerr = fs::err_closed
}

export function (gz: &GzipReader).read(p: [byte]) -> (integer, Error) {
    let mutable n: integer = 0
    let mutable err: Error = nil
    function() {
        let (zr, _tmp) = gz.acquire()
        err = _tmp
        if err != nil {
            (n, err) = (0, err)
            return
        }
        defer gz.release_1(zr)
        (n, err) = zr.read(p)
        return
    }()
    return (n, err)
}

export function (gz: &GzipReader).close() -> Error {
    gz.close_1()
    return gz.body.close()
}

// isConnectionCloseRequest reports whether req should use its own
// connection for a single request and then close the connection.
function is_connection_close_request(req: &http::Request) -> boolean {
    return req.close or httpguts::header_values_contains_token(req.header["Connection"], "close")
}

// registerHTTPSProtocol calls Transport.RegisterProtocol but
// converting panics into errors.
function register_https_protocol(t: &http::Transport, rt: NoDialH2RoundTripper) -> Error {
    let mutable err: Error = nil
    function() {
        defer function() {
            {
                let e = recover()
                if e != nil {
                    err = fmt::errorf("%v", e)
                }
            }
        }()
        t.register_protocol("https", rt)
        err = nil
        return
    }()
    return err
}

// noDialH2RoundTripper is a RoundTripper which only tries to complete the request
// if there's already a cached connection to the host.
// (The field is exported so it can be accessed via reflect from net/http; tested
// by TestNoDialH2RoundTripperType)
//
// A noDialH2RoundTripper is registered with http1.Transport.RegisterProtocol,
// and the http1.Transport can use type assertions to call non-RoundTrip methods on it.
// This lets us expose, for example, NewClientConn to net/http.
struct NoDialH2RoundTripper {
    export &Transport,
}

export function (rt: NoDialH2RoundTripper).round_trip(req: &http::Request) -> (&http::Response, Error) {
    let (res, err) = rt.Transport.round_trip(req)
    if is_no_cached_conn_error(err) {
        return (nil, http::err_skip_alt_protocol)
    }
    return (res, err)
}

export function (rt: NoDialH2RoundTripper).new_client_conn(conn: net::Conn, internal_state_hook: () -> unit) -> (http::RoundTripper, Error) {
    let tr = rt.Transport
    let (mutable cc, err) = tr.new_client_conn_1(conn, tr.disable_keep_alives(), internal_state_hook)
    if err != nil {
        return (nil, err)
    }
    cc.strict_max_concurrent_streams = true
    return (NetHTTPClientConn { cc: cc }, nil)
}

// netHTTPClientConn wraps ClientConn and implements the interface net/http expects from
// the RoundTripper returned by NewClientConn.
struct NetHTTPClientConn {
    cc: &ClientConn,
}

export function (cc: NetHTTPClientConn).round_trip(req: &http::Request) -> (&http::Response, Error) {
    return cc.cc.round_trip(req)
}

export function (cc: NetHTTPClientConn).close() -> Error {
    return cc.cc.close()
}

export function (cc: NetHTTPClientConn).err() -> Error {
    cc.cc.mu.lock()
    defer cc.cc.mu.unlock()
    if cc.cc.closed {
        return errors::new("connection closed")
    }
    return nil
}

export function (mutable cc: NetHTTPClientConn).reserve() -> Error {
    defer cc.cc.maybe_call_state_hook()
    cc.cc.mu.lock()
    defer cc.cc.mu.unlock()
    if not cc.cc.can_reserve_locked() {
        return errors::new("connection is unavailable")
    }
    cc.cc.streams_reserved += 1
    return nil
}

export function (mutable cc: NetHTTPClientConn).release() {
    defer cc.cc.maybe_call_state_hook()
    cc.cc.mu.lock()
    defer cc.cc.mu.unlock()
    if cc.cc.streams_reserved > 0 {
        cc.cc.streams_reserved -= 1
    }
}

export function (cc: NetHTTPClientConn).available() -> integer {
    cc.cc.mu.lock()
    defer cc.cc.mu.unlock()
    return cc.cc.available_locked()
}

export function (cc: NetHTTPClientConn).in_flight() -> integer {
    cc.cc.mu.lock()
    defer cc.cc.mu.unlock()
    return cc.cc.current_request_count_locked()
}

function (cc: &ClientConn).maybe_call_state_hook() {
    if cc.internal_state_hook != nil {
        cc.internal_state_hook()
    }
}

function (t: &Transport).idle_conn_timeout_1() -> time::Duration {
    if t.idle_conn_timeout != 0 {
        return t.idle_conn_timeout
    }
    if t.t1 != nil {
        return t.t1.idle_conn_timeout
    }
    return 0
}

function trace_get_conn(req: &http::Request, host_port: string) {
    let trace = httptrace::context_client_trace(req.context())
    if (trace == nil) or (trace.get_conn == nil) {
        return
    }
    trace.get_conn(host_port)
}

function trace_got_conn(req: &http::Request, cc: &ClientConn, reused: boolean) {
    let trace = httptrace::context_client_trace(req.context())
    if (trace == nil) or (trace.got_conn == nil) {
        return
    }
    let mutable ci = httptrace::GotConnInfo { conn: cc.tconn }
    ci.reused = reused
    cc.mu.lock()
    ci.was_idle = (cc.streams.length() == 0) and reused
    if ci.was_idle and not cc.last_active.is_zero() {
        ci.idle_time = time::since(cc.last_active)
    }
    cc.mu.unlock()
    trace.got_conn(ci)
}

function trace_wrote_headers(trace: &httptrace::ClientTrace) {
    if (trace != nil) and (trace.wrote_headers != nil) {
        trace.wrote_headers()
    }
}

function trace_got100_continue(trace: &httptrace::ClientTrace) {
    if (trace != nil) and (trace.got100_continue != nil) {
        trace.got100_continue()
    }
}

function trace_wait100_continue(trace: &httptrace::ClientTrace) {
    if (trace != nil) and (trace.wait100_continue != nil) {
        trace.wait100_continue()
    }
}

function trace_wrote_request(trace: &httptrace::ClientTrace, err: Error) {
    if (trace != nil) and (trace.wrote_request != nil) {
        trace.wrote_request(httptrace::WroteRequestInfo { err: err })
    }
}

function trace_first_response_byte(trace: &httptrace::ClientTrace) {
    if (trace != nil) and (trace.got_first_response_byte != nil) {
        trace.got_first_response_byte()
    }
}

function trace_got1xx_response_func(trace: &httptrace::ClientTrace) -> (integer, textproto::MIMEHeader) -> Error {
    if trace != nil {
        return trace.got1xx_response
    }
    return nil
}
