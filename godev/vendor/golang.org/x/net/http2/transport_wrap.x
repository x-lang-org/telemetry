// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

//x:build go1.27 && !http2legacy

// Transport wrapping a net/http.Transport.

module http2

import context
import crypto.tls
import errors
import math
import net
import net.http
import net.http.httptrace
import slices
import sync
import time

function configure_transport_1(t1: &http::Transport) -> Error {
    let (_, err) = configure_transports_1(t1)
    return err
}

function configure_transports_1(mutable t1: &http::Transport) -> (&Transport, Error) {
    let tr2 = &Transport {}
    tr2.configure(t1)
    if t1.tls_client_config == nil {
        t1.tls_client_config = &tls::Config {}
    }
    if t1.protocols == nil {
        t1.protocols = &http::Protocols {}
        t1.protocols.set_http1(true)
    }
    t1.protocols.set_http2(true)
    return (tr2, nil)
}

// transportConfig is passed to net/http.Transport.RegisterProtocol("http/2", config).
// It provides the net/http.Transport with access to the configuration in the
// x/net/http2.Transport.
struct TransportConfig {
    t: &Transport,
}

// Registered is called by net/http.Transport.RegisterProtocol,
// to let us know that it understands the registration mechanism we're using.
export function (mutable t: TransportConfig).registered(t1: &http::Transport) {
    t.t.lazyt1 = t1
}

// GetClientConnStateFunc is called to provide us with a function
// which may be used to fetch additional state from a ClientConn.
export function (mutable t: TransportConfig).get_client_conn_state_func(f: (&http::ClientConn) -> any) {
    t.t.get_cc_state = f
}

export function (t: TransportConfig).disable_compression() -> boolean {
    return t.t.disable_compression
}

export function (t: TransportConfig).max_header_list_size() -> int64 {
    return (t.t.max_header_list_size as int64)
}

export function (t: TransportConfig).idle_conn_timeout() -> time::Duration {
    return t.t.idle_conn_timeout
}

export function (t: TransportConfig).http2_config() -> http::HTTP2Config {
    return http::HTTP2Config { strict_max_concurrent_requests: t.t.strict_max_concurrent_streams, max_decoder_header_table_size: (t.t.max_decoder_header_table_size as integer), max_encoder_header_table_size: (t.t.max_encoder_header_table_size as integer), max_read_frame_size: (t.t.max_read_frame_size as integer), send_ping_timeout: t.t.read_idle_timeout, ping_timeout: t.t.ping_timeout, write_byte_timeout: t.t.write_byte_timeout, count_error: t.t.count_error }
}

// ExternalRoundTrip reports whether the Transport wants to take control of the RoundTrip call.
// If the user hasn't configured a custom connection pool, we leave the RoundTrip up to net/http.
export function (t: TransportConfig).external_round_trip() -> boolean {
    return t.t.conn_pool_field != nil
}

// RoundTrip is used when the http.Transport is passing control of the full
// RoundTrip to us--connection pooling, retries, etc.
//
// This is only used when the http2.Transport has a user-provided ConnPool.
// Any other time, net/http handles everything.
export function (t: TransportConfig).round_trip(req: &http::Request) -> (&http::Response, Error) {
    if t.t.conn_pool_field == nil {
        return (nil, http::err_skip_alt_protocol)
    }
    return t.t.round_trip(req)
}

// netConnContextKey passes a net.Conn to http.Transport.NewClientConn.
// See http2.Transport.NewClientConn.
struct NetConnContextKey {
}

// ConnFromContext lets the http.Transport fetch a net.Conn out of a context
// passed to NewClientConn. See http2.Transport.NewClientConn.
export function (t: TransportConfig).conn_from_context(ctx: context::Context) -> net::Conn {
    let (nc, _) = try_as<net::Conn>(ctx.value(NetConnContextKey {}))
    return nc
}

// http2TransportContextKey marks a RoundTrip as needing its dial handled by the http2.Transport.
// We set this for http2.RoundTrip calls, where the historical behavior is to use the
// http2.Transport's dialer.
struct Http2TransportContextKey {
}

// DialFromContext dials a new connection using the http2.Transport's DialTLS/DialTLSContext.
export function (t: TransportConfig).dial_from_context(ctx: context::Context, network: string, address: string) -> (net::Conn, Error) {
    let (dial, _) = try_as<&TransportRoundTripState>(ctx.value(Http2TransportContextKey {}))
    if dial == nil {
        return (nil, errors::err_unsupported)
    }
    return t.t.dial_for_round_trip(ctx, dial, network, address)
}

struct TransportInternal {
    init_once: sync::Once,
    lazyt1: &http::Transport,
    get_cc_state: (&http::ClientConn) -> any,
    dial_mu: sync::Mutex,
    dials: {string: &TransportDialState},
}

struct TransportDialState {
    dialc: Channel<struct {}>,
    dial_err: Error,
    rtdonec: Channel<struct {}>,
}

function (t: &Transport).init_1() -> &http::Transport {
    t.init_once.do(function() {
        if t.lazyt1 != nil {
            return
        }
        let t1 = &http::Transport {}
        t.configure(t1)
    })
    return t.lazyt1
}

function (t: &Transport).configure(t1: &http::Transport) {
    t1.register_protocol("http/2", TransportConfig { t: t })
    if t.lazyt1 != t1 {
        panic("http2: net/http does not support this version of x/net/http2")
    }
}

// transportRoundTripState is the state of the dial for an http2.Transport.RoundTrip.
struct TransportRoundTripState {
    mu: sync::Mutex,
    rtdone: boolean,
    rtdonec: Channel<struct {}>,
    gotconnc: Channel<struct {}>,
}

// startDial is called when a dial starts.
//
// It returns done=true if the RoundTrip has already returned,
// in which case we should skip dialing.
function (mutable dial: &TransportRoundTripState).start_dial() -> (Channel<struct {}>, boolean) {
    dial.mu.lock()
    defer dial.mu.unlock()
    if dial.rtdone {
        return (nil, true)
    }
    if dial.rtdonec == nil {
        dial.rtdonec = Channel<struct {}>::new()
    }
    dial.gotconnc = Channel<struct {}>::new()
    return (dial.gotconnc, false)
}

// gotConn is called when RoundTrip gets a connection.
// This may happen multiple times per RoundTrip, if a request is retried.
function (mutable dial: &TransportRoundTripState).got_conn() {
    dial.mu.lock()
    defer dial.mu.unlock()
    if dial.gotconnc != nil {
        close(dial.gotconnc)
        dial.gotconnc = nil
    }
}

// roundTripDone is called when RoundTrip returns.
function (mutable dial: &TransportRoundTripState).round_trip_done() {
    dial.mu.lock()
    defer dial.mu.unlock()
    dial.rtdone = true
    if dial.rtdonec != nil {
        close(dial.rtdonec)
    }
}

function (t: &Transport).round_trip_opt_1(mutable req: &http::Request, opt: RoundTripOpt) -> (&http::Response, Error) {
    let t1 = t.init_1()
    if (req.url.scheme == "http") and not t.allow_http {
        return (nil, errors::new("http2: unencrypted HTTP/2 not enabled"))
    }
    if t.conn_pool_field != nil {
        return t.round_trip_via_pool(req, opt, t.conn_pool_field)
    }
    let dial = &TransportRoundTripState {}
    defer dial.round_trip_done()
    let mutable ctx = context::with_value(req.context(), Http2TransportContextKey {}, dial)
    ctx = httptrace::with_client_trace(ctx, &httptrace::ClientTrace { got_conn: function(_: httptrace::GotConnInfo) {
        dial.got_conn()
    } })
    req = req.with_context(ctx)
    return t1.round_trip(req)
}

let err_coalesced_dial_abandoned = errors::new("http2: abandoned coalesced dial")

const COALESCED_DIAL_RETRY_TIMEOUT = 50 * time::MILLISECOND

// dialForRoundTrip is called (indirectly) by net/http when dialing a new connection
// for a request call which originated as an http2.Transport.RoundTrip call.
//
// It uses the http2.Transport's Dial hooks and coalesces dials.
function (mutable t: &Transport).dial_for_round_trip(ctx: context::Context, dial: &TransportRoundTripState, network: string, address: string) -> (net::Conn, Error) {
    let (gotconnc, rtdone) = dial.start_dial()
    if rtdone {
        return (nil, err_coalesced_dial_abandoned)
    }
    let mutable state: &TransportDialState = nil
    loop {
        t.dial_mu.lock()
        if t.dials == nil {
            t.dials = ({string: &TransportDialState})::new()
        }
        let leader = t.dials[address]
        if leader == nil {
            state = &TransportDialState { dialc: Channel<struct {}>::new(), rtdonec: dial.rtdonec }
            t.dials[address] = state
        }
        t.dial_mu.unlock()
        if leader == nil {
            break
        }
        let mutable done = false
        let mutable leaderdialc = leader.dialc
        let mutable leaderrtdonec = leader.rtdonec
        let mutable timerc: Channel<time::Time> = nil
        while not done {
            if (leaderdialc == nil) and (leaderrtdonec == nil) and (timerc == nil) {
                timerc = time::after(COALESCED_DIAL_RETRY_TIMEOUT)
            }
            wait race {
                leaderdialc.receive() => {
                    if leader.dial_err != nil {
                        return (nil, leader.dial_err)
                    }
                    leaderdialc = nil
                }
                leaderrtdonec.receive() => {
                    leaderrtdonec = nil
                }
                timerc.receive() => {
                    done = true
                }
                dial.rtdonec.receive() => {
                    return (nil, err_coalesced_dial_abandoned)
                }
                gotconnc.receive() => {
                    return (nil, err_coalesced_dial_abandoned)
                }
                ctx.done().receive() => {
                    return (nil, ctx.err())
                }
            }
        }
    }
    let mutable tls_conf = t.tls_client_config
    if tls_conf == nil {
        tls_conf = &tls::Config {}
    } else {
        tls_conf = tls_conf.clone()
    }
    if not slices::contains(tls_conf.next_protos, "h2") {
        tls_conf.next_protos = ([string]) { "h2" }.extend(tls_conf.next_protos)
    }
    if tls_conf.server_name == "" {
        let (host, _, err) = net::split_host_port(address)
        if err == nil {
            tls_conf.server_name = host
        }
    }
    let (nc, err_1) = t.dial_tls(ctx, network, address, tls_conf)
    t.dial_mu.lock()
    t.dials.remove(address)
    t.dial_mu.unlock()
    state.dial_err = err_1
    close(state.dialc)
    return (nc, err_1)
}

function (t: &Transport).close_idle_connections_1() {
    let t1 = t.init_1()
    t1.close_idle_connections()
}

function (t: &Transport).new_user_client_conn(c: net::Conn) -> (&ClientConn, Error) {
    let t1 = t.init_1()
    let ctx = context::with_value(context::background(), NetConnContextKey {}, c)
    let (nhcc, err) = t1.new_client_conn(ctx, "http/2", "")
    if err != nil {
        return (nil, err)
    }
    let cc = &ClientConn { cc: nhcc, tr: t, tconn: c }
    nhcc.set_state_hook(cc.state_hook)
    return (cc, nil)
}

// ClientConn is the state of a single HTTP/2 client connection to an
// HTTP/2 server.
//
// Deprecated: Use [http.ClientConn] instead.
export struct ClientConn {
    cc: &http::ClientConn,
    tconn: net::Conn,
    tr: &Transport,
    do_not_reuse: boolean,
    mu: sync::Mutex,
    closing: boolean,
    closed: boolean,
    round_trips: integer,
    reserved: integer,
    starting: integer,
    pending: integer,
    max_concurrent: integer,
    last_idle: time::Time,
    shutdownc: Channel<struct {}>,
    atomic_reused: uint32,
}

function (mutable cc: &ClientConn).round_trip_1(req: &http::Request) -> (&http::Response, Error) {
    let (have_reservation, mutable err) = function() -> (boolean, Error) {
        cc.mu.lock()
        defer cc.mu.unlock()
        if cc.do_not_reuse {
            return (false, err_client_conn_unusable)
        }
        cc.starting += 1
        cc.round_trips += 1
        if cc.reserved == 0 {
            return (false, nil)
        }
        cc.reserved -= 1
        return (true, nil)
    }()
    if err != nil {
        return (nil, err)
    }
    if not have_reservation and (cc.cc.reserve() != nil) {
        cc.mu.lock()
        cc.pending += 1
        cc.mu.unlock()
    }
    let (resp, _tmp) = cc.cc.round_trip(req)
    err = _tmp
    cc.mu.lock()
    cc.starting -= 1
    if cc.pending > 0 {
        cc.pending -= 1
    }
    cc.update_state_locked()
    cc.mu.unlock()
    return (resp, err)
}

function (cc: &ClientConn).can_take_new_request_1() -> boolean {
    return (cc.cc.available() > 0) and not cc.do_not_reuse
}

function (cc: &ClientConn).close_1() -> Error {
    return cc.cc.close()
}

function (cc: &ClientConn).ping_1(ctx: context::Context) -> Error {
    let (_, err) = cc.cc.round_trip((&http::Request { method: ":ping" }).with_context(ctx))
    return err
}

function (mutable cc: &ClientConn).reserve_new_request_1() -> boolean {
    {
        let err = cc.cc.reserve()
        if err != nil {
            return false
        }
    }
    let mutable reserved = true
    cc.mu.lock()
    if cc.do_not_reuse {
        reserved = false
    } else {
        cc.reserved += 1
    }
    cc.mu.unlock()
    if not reserved {
        cc.cc.release()
    }
    return reserved
}

function (mutable cc: &ClientConn).set_do_not_reuse_1() {
    cc.mu.lock()
    defer cc.mu.unlock()
    cc.do_not_reuse = true
    cc.closing = true
}

function (mutable cc: &ClientConn).shutdown_1(ctx: context::Context) -> Error {
    cc.mu.lock()
    let in_flight = cc.cc.in_flight() + cc.starting
    if (in_flight > 0) and (cc.shutdownc == nil) {
        cc.shutdownc = Channel<struct {}>::new()
    }
    let shutdownc = cc.shutdownc
    cc.mu.unlock()
    if shutdownc != nil {
        wait race {
            shutdownc.receive() => {
            }
            ctx.done().receive() => {
                return ctx.err()
            }
        }
    }
    cc.cc.close()
    return nil
}

function (mutable cc: &ClientConn).state_1() -> ClientConnState {
    cc.mu.lock()
    defer cc.mu.unlock()
    cc.update_state_locked()
    let mutable got_stats: boolean = false
    let mutable streams_active: integer = 0
    if cc.tr.get_cc_state != nil {
        let (stats, ok) = try_as<interface { function streams_active() -> integer; function max_concurrent_streams() -> integer }>(cc.tr.get_cc_state(cc.cc))
        if ok {
            got_stats = true
            streams_active = stats.streams_active()
            cc.max_concurrent = stats.max_concurrent_streams()
        }
    }
    if not got_stats {
        streams_active = cc.cc.in_flight() - cc.reserved
        if not cc.closed {
            cc.max_concurrent = cc.cc.available() + cc.cc.in_flight()
        }
    }
    return ClientConnState { closed: cc.closed, closing: cc.closing, streams_active: streams_active, streams_reserved: cc.reserved, streams_pending: cc.pending, max_concurrent_streams: (min((cc.max_concurrent as int64), math::MAX_UINT32) as uint32), last_idle: cc.last_idle }
}

// stateHook is the http.ClientConn's state hook.
function (cc: &ClientConn).state_hook(_: &http::ClientConn) {
    cc.mu.lock()
    defer cc.mu.unlock()
    cc.update_state_locked()
}

function (mutable cc: &ClientConn).update_state_locked() {
    if (cc.cc.err() != nil) and not cc.closed {
        cc.closing = true
        cc.closed = true
        if cc.tr.conn_pool_field != nil {
            concurrently { cc.tr.conn_pool_field.mark_dead(cc) }
        }
    }
    if (cc.cc.in_flight() == 0) and (cc.round_trips > 0) and (cc.starting == 0) {
        cc.last_idle = time::now()
    }
    if (cc.shutdownc != nil) and ((cc.cc.in_flight() + cc.starting) == 0) {
        close(cc.shutdownc)
        cc.shutdownc = nil
    }
}

function (cc: &ClientConn).stop_idle_timer() {
}

// traceGotConn is (when http2legacy is not enabled) only used for tracing
// connections acquired while using a user-provided ClientConnPool.
function trace_got_conn(req: &http::Request, cc: &ClientConn, reused: boolean) {
    let trace = httptrace::context_client_trace(req.context())
    if (trace == nil) or (trace.got_conn == nil) {
        return
    }
    let mutable ci = httptrace::GotConnInfo { conn: cc.tconn }
    ci.reused = reused
    trace.got_conn(ci)
}
