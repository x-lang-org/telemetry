// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

//x:build go1.27 && !http2legacy

// Server wrapping a net/http.Server.

module http2

import context
import crypto.tls
import errors
import net
import net.http
import slices
import sync
import time

struct ServerInternalState {
    s1: &http::Server,
    init_once: sync::Once,
    serve_conn_func: (context::Context, net::Conn, http::Handler, boolean, &http::Request, [byte]) -> unit,
}

function configure_server_1(mutable s: &http::Server, mutable conf: &Server) -> Error {
    if s == nil {
        panic("nil *http.Server")
    }
    if conf == nil {
        conf = &Server {}
    }
    if conf.state != nil {
        panic("ConfigureServer may be called only once per Server")
    }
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
    if s.tls_config == nil {
        s.tls_config = &tls::Config {}
    }
    if not slices::contains(s.tls_config.next_protos, NEXT_PROTO_TLS) {
        s.tls_config.next_protos = s.tls_config.next_protos.appending(NEXT_PROTO_TLS)
    }
    if not slices::contains(s.tls_config.next_protos, "http/1.1") {
        s.tls_config.next_protos = s.tls_config.next_protos.appending("http/1.1")
    }
    conf.state = &ServerInternalState { s1: s }
    let sconfig = &ServerConfig { s: conf }
    {
        let err = s.serve(sconfig)
        if (err != nil) or (sconfig.serve_conn_func_field == nil) {
            panic("http2: net/http does not support this version of x/net/http2")
        }
    }
    conf.state.serve_conn_func = sconfig.serve_conn_func_field
    return nil
}

struct ServerConfig {
    s: &Server,
    serve_conn_func_field: (context::Context, net::Conn, http::Handler, boolean, &http::Request, [byte]) -> unit,
}

export function (self_recv: &ServerConfig).accept() -> (net::Conn, Error) {
    return (nil, errors::new("unexpected call to Accept"))
}

export function (self_recv: &ServerConfig).close() -> Error {
    return nil
}

export function (self_recv: &ServerConfig).addr() -> net::Addr {
    return nil
}

export function (mutable s: &ServerConfig).serve_conn_func(f: (context::Context, net::Conn, http::Handler, boolean, &http::Request, [byte]) -> unit) {
    s.serve_conn_func_field = f
}

export function (s: &ServerConfig).http2_config() -> http::HTTP2Config {
    return http::HTTP2Config { max_concurrent_streams: (s.s.max_concurrent_streams as integer), max_decoder_header_table_size: (s.s.max_decoder_header_table_size as integer), max_encoder_header_table_size: (s.s.max_encoder_header_table_size as integer), max_read_frame_size: (s.s.max_read_frame_size as integer), permit_prohibited_cipher_suites: s.s.permit_prohibited_cipher_suites, max_receive_buffer_per_connection: (s.s.max_upload_buffer_per_connection as integer), max_receive_buffer_per_stream: (s.s.max_upload_buffer_per_stream as integer), send_ping_timeout: s.s.read_idle_timeout, ping_timeout: s.s.ping_timeout, write_byte_timeout: s.s.write_byte_timeout, count_error: s.s.count_error }
}

export function (s: &ServerConfig).idle_timeout() -> time::Duration {
    return s.s.idle_timeout
}

struct ServerConn {
}

function (s: &Server).serve_conn_1(c: net::Conn, opts: &ServeConnOpts, _: (&ServerConn) -> unit) {
    let mutable serve_conn_func: (context::Context, net::Conn, http::Handler, boolean, &http::Request, [byte]) -> unit = nil
    when {
        (opts.base_config_field != nil) => {
            let h1 = &http::Server { tls_config: opts.base_config_field.tls_config, read_timeout: opts.base_config_field.read_timeout, read_header_timeout: opts.base_config_field.read_header_timeout, write_timeout: opts.base_config_field.write_timeout, idle_timeout: opts.base_config_field.idle_timeout, max_header_bytes: opts.base_config_field.max_header_bytes, conn_state: opts.base_config_field.conn_state, error_log: opts.base_config_field.error_log, base_context: opts.base_config_field.base_context, conn_context: opts.base_config_field.conn_context, http2: opts.base_config_field.http2 }
            let sconfig = &ServerConfig { s: s }
            {
                let err = h1.serve(sconfig)
                if (err != nil) or (sconfig.serve_conn_func_field == nil) {
                    panic("http2: net/http does not support this version of x/net/http2")
                }
            }
            serve_conn_func = sconfig.serve_conn_func_field
        }
        (s.state != nil) => {
            serve_conn_func = s.state.serve_conn_func
        }
        _ => {
            let h1_1 = &http::Server {}
            let sconfig_1 = &ServerConfig { s: s }
            {
                let err_1 = h1_1.serve(sconfig_1)
                if (err_1 != nil) or (sconfig_1.serve_conn_func_field == nil) {
                    panic("http2: net/http does not support this version of x/net/http2")
                }
            }
            serve_conn_func = sconfig_1.serve_conn_func_field
        }
    }
    let (ctx, cancel) = server_conn_base_context(c, opts)
    defer cancel()
    serve_conn_func(ctx, c, opts.handler(), opts.saw_client_preface, opts.upgrade_request, opts.settings)
}

// FrameWriteRequest is a request to write a frame.
//
// Deprecated: User-provided write schedulers are deprecated.
export struct FrameWriteRequest {
}

export function (wr: FrameWriteRequest).stream_id() -> uint32 {
    return 0
}

export function (wr: FrameWriteRequest).data_size() -> integer {
    return 0
}

export function (wr: FrameWriteRequest).consume(n: int32) -> (FrameWriteRequest, FrameWriteRequest, integer) {
    return (FrameWriteRequest {}, FrameWriteRequest {}, 0)
}

export function (wr: FrameWriteRequest).string() -> string {
    return ""
}

// NewPriorityWriteScheduler is deprecated.
//
// Deprecated: User-provided write schedulers are deprecated.
export function new_priority_write_scheduler(cfg: &PriorityWriteSchedulerConfig) -> WriteScheduler {
    return UnsupportedWriteScheduler {}
}

// NewRandomWriteScheduler is deprecated.
//
// Deprecated: User-provided write schedulers are deprecated.
export function new_random_write_scheduler() -> WriteScheduler {
    return UnsupportedWriteScheduler {}
}

struct UnsupportedWriteScheduler {
}

export function (self_recv: UnsupportedWriteScheduler).open_stream(stream_id: uint32, options: OpenStreamOptions) {
}

export function (self_recv: UnsupportedWriteScheduler).close_stream(stream_id: uint32) {
}

export function (self_recv: UnsupportedWriteScheduler).adjust_stream(stream_id: uint32, priority: PriorityParam) {
}

export function (self_recv: UnsupportedWriteScheduler).push(wr: FrameWriteRequest) {
}

export function (self_recv: UnsupportedWriteScheduler).pop() -> (FrameWriteRequest, boolean) {
    return (FrameWriteRequest {}, false)
}
