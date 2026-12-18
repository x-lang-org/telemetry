// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module http2

import context
import crypto.tls
import errors
import fmt
import log
import math.rand as mathrand
import net
import net.http
import strings
import sync.atomic
import time
import "golang.org/x/net/idna"

// ConfigureTransport configures a net/http HTTP/1 Transport to use HTTP/2.
// It returns an error if t1 has already been HTTP/2-enabled.
//
// Use ConfigureTransports instead to configure the HTTP/2 Transport.
//
// Deprecated: Set [http.Transport.Protocols] instead.
export function configure_transport(t1: &http::Transport) -> Error {
    return configure_transport_1(t1)
}

// ConfigureTransports configures a net/http HTTP/1 Transport to use HTTP/2.
// It returns a new HTTP/2 Transport for further configuration.
// It returns an error if t1 has already been HTTP/2-enabled.
//
// Deprecated: Set [http.Transport.Protocols] instead.
export function configure_transports(t1: &http::Transport) -> (&Transport, Error) {
    return configure_transports_1(t1)
}

// Transport is an HTTP/2 Transport.
//
// A Transport internally caches connections to servers. It is safe
// for concurrent use by multiple goroutines.
//
// Deprecated: Use [http.Transport] instead.
export struct Transport {
    export dial_tls_context: (ctx: context::Context, network: string, addr: string, cfg: &tls::Config) -> (net::Conn, Error) `json:"DialTLSContext" xml:"DialTLSContext,xdefault"`,
    export dial_tls_field: (network: string, addr: string, cfg: &tls::Config) -> (net::Conn, Error) `json:"DialTLS" xml:"DialTLS,xdefault"`,
    export tls_client_config: &tls::Config `json:"TLSClientConfig" xml:"TLSClientConfig,xdefault"`,
    export conn_pool_field: ClientConnPool `json:"ConnPool" xml:"ConnPool,xdefault"`,
    export disable_compression: boolean `json:"DisableCompression" xml:"DisableCompression,xdefault"`,
    export allow_http: boolean `json:"AllowHTTP" xml:"AllowHTTP,xdefault"`,
    export max_header_list_size: uint32 `json:"MaxHeaderListSize" xml:"MaxHeaderListSize,xdefault"`,
    export max_read_frame_size: uint32 `json:"MaxReadFrameSize" xml:"MaxReadFrameSize,xdefault"`,
    export max_decoder_header_table_size: uint32 `json:"MaxDecoderHeaderTableSize" xml:"MaxDecoderHeaderTableSize,xdefault"`,
    export max_encoder_header_table_size: uint32 `json:"MaxEncoderHeaderTableSize" xml:"MaxEncoderHeaderTableSize,xdefault"`,
    export strict_max_concurrent_streams: boolean `json:"StrictMaxConcurrentStreams" xml:"StrictMaxConcurrentStreams,xdefault"`,
    export idle_conn_timeout: time::Duration `json:"IdleConnTimeout" xml:"IdleConnTimeout,xdefault"`,
    export read_idle_timeout: time::Duration `json:"ReadIdleTimeout" xml:"ReadIdleTimeout,xdefault"`,
    export ping_timeout: time::Duration `json:"PingTimeout" xml:"PingTimeout,xdefault"`,
    export write_byte_timeout: time::Duration `json:"WriteByteTimeout" xml:"WriteByteTimeout,xdefault"`,
    export count_error: (err_type: string) -> unit `json:"CountError" xml:"CountError,xdefault"`,
    private TransportInternal,
}

let err_client_conn_closed = errors::new("http2: client conn is closed")
let err_client_conn_not_established = errors::new("http2: client conn could not be established")
let err_client_conn_got_go_away = errors::new("http2: Transport received Server's graceful shutdown GOAWAY")
let err_client_conn_force_closed = errors::new("http2: client connection force closed via ClientConn.Close")
let err_client_conn_unusable = errors::new("http2: client conn not usable")

// ClientConnPool manages a pool of HTTP/2 client connections.
//
// Deprecated: To create a custom connection pool, implement
// [http.RoundTripper]. Use [http.Transport.NewClientConn]
// to create connections for the pool.
export interface ClientConnPool {
    function get_client_conn(req: &http::Request, addr: string) -> (&ClientConn, Error)
    function mark_dead(&ClientConn)
}

// ClientConnState describes the state of a ClientConn.
//
// Deprecated: Use [http.ClientConn] instead.
export struct ClientConnState {
    export closed: boolean `json:"Closed" xml:"Closed,xdefault"`,
    export closing: boolean `json:"Closing" xml:"Closing,xdefault"`,
    export streams_active: integer `json:"StreamsActive" xml:"StreamsActive,xdefault"`,
    export streams_reserved: integer `json:"StreamsReserved" xml:"StreamsReserved,xdefault"`,
    export streams_pending: integer `json:"StreamsPending" xml:"StreamsPending,xdefault"`,
    export max_concurrent_streams: uint32 `json:"MaxConcurrentStreams" xml:"MaxConcurrentStreams,xdefault"`,
    export last_idle: time::Time `json:"LastIdle" xml:"LastIdle,xdefault"`,
}

// RoundTripOpt are options for the Transport.RoundTripOpt method.
//
// Deprecated: There are no options to set.
export struct RoundTripOpt {
    export only_cached_conn: boolean `json:"OnlyCachedConn" xml:"OnlyCachedConn,xdefault"`,
    allow_http: boolean,
}

// Deprecated: Use [http.Transport.RoundTrip] instead.
export function (t: &Transport).round_trip(req: &http::Request) -> (&http::Response, Error) {
    return t.round_trip_opt(req, RoundTripOpt {})
}

// RoundTripOpt is like RoundTrip, but takes options.
//
// Deprecated: Use [http.Transport.RoundTrip] instead.
export function (t: &Transport).round_trip_opt(req: &http::Request, opt: RoundTripOpt) -> (&http::Response, Error) {
    return t.round_trip_opt_1(req, opt)
}

// CloseIdleConnections closes any connections which were previously
// connected from previous requests but are now sitting idle.
// It does not interrupt any connections currently in use.
//
// Deprecated: Use [http.Transport.CloseIdleConnections] instead.
export function (t: &Transport).close_idle_connections() {
    t.close_idle_connections_1()
}

// NewClientConn is deprecated.
//
// Deprecated: Use [http.Transport.NewClientConn] instead.
export function (t: &Transport).new_client_conn(c: net::Conn) -> (&ClientConn, Error) {
    return t.new_user_client_conn(c)
}

// authorityAddr returns a given authority (a host/IP, or host:port / ip:port)
// and returns a host:port. The port 443 is added if needed.
function authority_addr(scheme: string, authority: string) -> string {
    let (mutable host, mutable port, err) = net::split_host_port(authority)
    if err != nil {
        host = authority
        port = ""
    }
    if port == "" {
        port = "443"
        if scheme == "http" {
            port = "80"
        }
    }
    if not is_ascii(host) {
        {
            let (a, err_1) = idna::lookup.to_ascii(host)
            if (err_1 == nil) and (a != "") {
                host = a
            }
        }
    }
    if strings::has_prefix(host, "[") and strings::has_suffix(host, "]") {
        return host + ":" + port
    }
    return net::join_host_port(host, port)
}

function (t: &Transport).round_trip_via_pool(mutable req: &http::Request, opt: RoundTripOpt, pool: ClientConnPool) -> (&http::Response, Error) {
    let addr = authority_addr(req.url.scheme, req.url.host)
    {
        let mutable retry = 0
        loop {
            let (cc, mutable err) = pool.get_client_conn(req, addr)
            if err != nil {
                t.vlogf("http2: Transport failed to get client conn for %s: %v", addr, err)
                return (nil, err)
            }
            let reused = not atomic::compare_and_swap_uint32(&cc.atomic_reused, 0, 1)
            trace_got_conn(req, cc, reused)
            let (res, _tmp) = cc.round_trip(req)
            err = _tmp
            if (err != nil) and (retry <= 6) {
                let round_trip_err = err
                {
                    (req, err) = should_retry_request(req, err)
                    if err == nil {
                        if retry == 0 {
                            t.vlogf("RoundTrip retrying after failure: %v", round_trip_err)
                            retry += 1
                            continue
                        }
                        let mutable backoff = (((1 as uint) << ((retry as uint) - 1)) as float)
                        backoff += backoff * (0.1 * mathrand::float64_val())
                        let d = time::SECOND * (backoff as time::Duration)
                        let tm = time::new_timer(d)
                        wait race {
                            tm.c.receive() => {
                                t.vlogf("RoundTrip retrying after failure: %v", round_trip_err)
                                retry += 1
                                continue
                            }
                            req.context().done().receive() => {
                                tm.stop()
                                err = req.context().err()
                            }
                        }
                    }
                }
            }
            if err == err_client_conn_not_established {
                cc.stop_idle_timer()
                pool.mark_dead(cc)
            }
            if err != nil {
                t.vlogf("RoundTrip failure: %v", err)
                return (nil, err)
            }
            return (res, nil)
            retry += 1
        }
    }
}

// shouldRetryRequest is called by RoundTrip when a request fails to get
// response headers. It is always called with a non-nil error.
// It returns either a request to retry (either the same request, or a
// modified clone), or an error if the request can't be replayed.
function should_retry_request(req: &http::Request, err: Error) -> (&http::Request, Error) {
    if not can_retry_error(err) {
        return (nil, err)
    }
    if (req.body == nil) or (req.body == http::no_body) {
        return (req, nil)
    }
    if req.get_body != nil {
        let (body, err_1) = req.get_body()
        if err_1 != nil {
            return (nil, err_1)
        }
        let mutable new_req = *req
        new_req.body = body
        return (&new_req, nil)
    }
    if err == err_client_conn_unusable {
        return (req, nil)
    }
    return (nil, fmt::errorf("http2: Transport: cannot retry err [%v] after Request.Body was written; define Request.GetBody to avoid this error", err))
}

function can_retry_error(err: Error) -> boolean {
    if (err == err_client_conn_unusable) or (err == err_client_conn_got_go_away) {
        return true
    }
    {
        let (se, ok) = try_as<StreamError>(err)
        if ok {
            return se.code == ERR_CODE_REFUSED_STREAM
        }
    }
    return false
}

function (t: &Transport).vlogf(format: string, args: [any]...) {
    if verbose_logs {
        t.logf(format, args...)
    }
}

function (t: &Transport).logf(format: string, args: [any]...) {
    log::printf(format, args...)
}

function (t: &Transport).dial_tls(ctx: context::Context, network: string, addr: string, tls_cfg: &tls::Config) -> (net::Conn, Error) {
    if t.dial_tls_context != nil {
        return t.dial_tls_context(ctx, network, addr, tls_cfg)
    } else if t.dial_tls_field != nil {
        return t.dial_tls_field(network, addr, tls_cfg)
    }
    let (tls_cn, err) = t.dial_tls_with_context(ctx, network, addr, tls_cfg)
    if err != nil {
        return (nil, err)
    }
    let state = tls_cn.connection_state()
    {
        let p = state.negotiated_protocol
        if p != NEXT_PROTO_TLS {
            return (nil, fmt::errorf("http2: unexpected ALPN protocol %q; want %q", p, NEXT_PROTO_TLS))
        }
    }
    if not state.negotiated_protocol_is_mutual {
        return (nil, errors::new("http2: could not negotiate protocol mutually"))
    }
    return (tls_cn, nil)
}

// dialTLSWithContext uses tls.Dialer, added in Go 1.15, to open a TLS
// connection.
function (t: &Transport).dial_tls_with_context(ctx: context::Context, network: string, addr: string, cfg: &tls::Config) -> (&tls::Conn, Error) {
    let dialer = &tls::Dialer { config: cfg }
    let (cn, err) = dialer.dial_context(ctx, network, addr)
    if err != nil {
        return (nil, err)
    }
    let tls_cn = assert_as<&tls::Conn>(cn)
    return (tls_cn, nil)
}

// GoAwayError is returned by the Transport when the server closes the
// TCP connection after sending a GOAWAY frame.
//
// Deprecated: GoAwayError is deprecated.
export struct GoAwayError {
    export last_stream_id: uint32 `json:"LastStreamID" xml:"LastStreamID,xdefault"`,
    export err_code: ErrCode `json:"ErrCode" xml:"ErrCode,xdefault"`,
    export debug_data: string `json:"DebugData" xml:"DebugData,xdefault"`,
}

export function (e: GoAwayError).error() -> string {
    return fmt::sprintf("http2: server sent GOAWAY and closed the connection; LastStreamID=%v, ErrCode=%v, debug=%q", e.last_stream_id, e.err_code, e.debug_data)
}

// noCachedConnError is the concrete type of ErrNoCachedConn, which
// needs to be detected by net/http regardless of whether it's its
// bundled version (in h2_bundle.go with a rewritten type name) or
// from a user's x/net/http2. As such, as it has a unique method name
// (IsHTTP2NoCachedConnError) that net/http sniffs for via func
// isNoCachedConnError.
struct NoCachedConnError {
}

export function (self_recv: NoCachedConnError).is_http2_no_cached_conn_error() {
}

export function (self_recv: NoCachedConnError).error() -> string {
    return "http2: no cached connection was available"
}

// isNoCachedConnError reports whether err is of type noCachedConnError
// or its equivalent renamed type in net/http2's h2_bundle.go. Both types
// may coexist in the same running program.
function is_no_cached_conn_error(err: Error) -> boolean {
    let (_, ok) = try_as<interface { function is_http2_no_cached_conn_error() }>(err)
    return ok
}

export let err_no_cached_conn: Error = NoCachedConnError {}
