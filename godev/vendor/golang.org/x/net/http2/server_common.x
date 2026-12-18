// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module http2

import context
import errors
import net
import net.http
import time

// TrailerPrefix is a magic prefix for ResponseWriter.Header map keys
// that, if present, signals that the map entry is actually for
// the response trailers, and not the response headers. The prefix
// is stripped after the ServeHTTP call finishes and the values are
// sent in the trailers.
//
// This mechanism is intended only for trailers that are not known
// prior to the headers being written. If the set of trailers is fixed
// or known before the header is written, the normal Go trailers mechanism
// is preferred:
//
//	https://golang.org/pkg/net/http/#ResponseWriter
//	https://golang.org/pkg/net/http/#example_ResponseWriter_trailers
//
// Deprecated: Use [http.TrailerPrefix] instead.
export const TRAILER_PREFIX = "Trailer:"

// Push errors.
export let err_recursive_push = errors::new("http2: recursive push not allowed")
export let err_push_limit_reached = errors::new("http2: push would exceed peer's SETTINGS_MAX_CONCURRENT_STREAMS")

// ConfigureServer adds HTTP/2 support to a net/http Server.
//
// The configuration conf may be nil.
//
// ConfigureServer must be called before s begins serving.
//
// Deprecated: Set [http.Server.Protocols] instead.
export function configure_server(s: &http::Server, conf: &Server) -> Error {
    return configure_server_1(s, conf)
}

// Server is an HTTP/2 server.
//
// Deprecated: Use [http.Server] instead.
export struct Server {
    export max_handlers: integer `json:"MaxHandlers" xml:"MaxHandlers,xdefault"`,
    export max_concurrent_streams: uint32 `json:"MaxConcurrentStreams" xml:"MaxConcurrentStreams,xdefault"`,
    export max_decoder_header_table_size: uint32 `json:"MaxDecoderHeaderTableSize" xml:"MaxDecoderHeaderTableSize,xdefault"`,
    export max_encoder_header_table_size: uint32 `json:"MaxEncoderHeaderTableSize" xml:"MaxEncoderHeaderTableSize,xdefault"`,
    export max_read_frame_size: uint32 `json:"MaxReadFrameSize" xml:"MaxReadFrameSize,xdefault"`,
    export permit_prohibited_cipher_suites: boolean `json:"PermitProhibitedCipherSuites" xml:"PermitProhibitedCipherSuites,xdefault"`,
    export idle_timeout: time::Duration `json:"IdleTimeout" xml:"IdleTimeout,xdefault"`,
    export read_idle_timeout: time::Duration `json:"ReadIdleTimeout" xml:"ReadIdleTimeout,xdefault"`,
    export ping_timeout: time::Duration `json:"PingTimeout" xml:"PingTimeout,xdefault"`,
    export write_byte_timeout: time::Duration `json:"WriteByteTimeout" xml:"WriteByteTimeout,xdefault"`,
    export max_upload_buffer_per_connection: int32 `json:"MaxUploadBufferPerConnection" xml:"MaxUploadBufferPerConnection,xdefault"`,
    export max_upload_buffer_per_stream: int32 `json:"MaxUploadBufferPerStream" xml:"MaxUploadBufferPerStream,xdefault"`,
    export new_write_scheduler: () -> WriteScheduler `json:"NewWriteScheduler" xml:"NewWriteScheduler,xdefault"`,
    export count_error: (err_type: string) -> unit `json:"CountError" xml:"CountError,xdefault"`,
    state: &ServerInternalState,
}

// ServeConnOpts are options for the Server.ServeConn method.
//
// Deprecated: ServeConnOpts is deprecated.
export struct ServeConnOpts {
    export context_field: context::Context `json:"Context" xml:"Context,xdefault"`,
    export base_config_field: &http::Server `json:"BaseConfig" xml:"BaseConfig,xdefault"`,
    export handler_field: http::Handler `json:"Handler" xml:"Handler,xdefault"`,
    export upgrade_request: &http::Request `json:"UpgradeRequest" xml:"UpgradeRequest,xdefault"`,
    export settings: [byte] `json:"Settings" xml:"Settings,xdefault"`,
    export saw_client_preface: boolean `json:"SawClientPreface" xml:"SawClientPreface,xdefault"`,
}

// ServeConn serves HTTP/2 requests on the provided connection and
// blocks until the connection is no longer readable.
//
// ServeConn starts speaking HTTP/2 assuming that c has not had any
// reads or writes. It writes its initial settings frame and expects
// to be able to read the preface and settings frame from the
// client. If c has a ConnectionState method like a *tls.Conn, the
// ConnectionState is used to verify the TLS ciphersuite and to set
// the Request.TLS field in Handlers.
//
// ServeConn does not support h2c by itself. Any h2c support must be
// implemented in terms of providing a suitably-behaving net.Conn.
//
// The opts parameter is optional. If nil, default values are used.
//
// Deprecated: Use [http.Server.Serve] or [http.Server.ServeTLS] instead.
export function (s: &Server).serve_conn(c: net::Conn, mutable opts: &ServeConnOpts) {
    if opts == nil {
        opts = &ServeConnOpts {}
    }
    s.serve_conn_1(c, opts, nil)
}

function (o: &ServeConnOpts).context() -> context::Context {
    if (o != nil) and (o.context_field != nil) {
        return o.context_field
    }
    return context::background()
}

function (o: &ServeConnOpts).base_config() -> &http::Server {
    if (o != nil) and (o.base_config_field != nil) {
        return o.base_config_field
    }
    return &http::Server {}
}

function (o: &ServeConnOpts).handler() -> http::Handler {
    if o != nil {
        if o.handler_field != nil {
            return o.handler_field
        }
        if (o.base_config_field != nil) and (o.base_config_field.handler != nil) {
            return o.base_config_field.handler
        }
    }
    return http::default_serve_mux
}

function server_conn_base_context(c: net::Conn, opts: &ServeConnOpts) -> (context::Context, () -> unit) {
    let mutable ctx: context::Context = nil
    _ = ctx
    let mutable cancel: () -> unit = nil
    _ = cancel
    (ctx, cancel) = context::with_cancel(opts.context())
    ctx = context::with_value(ctx, http::local_addr_context_key, c.local_addr())
    {
        let hs = opts.base_config()
        if hs != nil {
            ctx = context::with_value(ctx, http::server_context_key, hs)
        }
    }
    return (ctx, cancel)
}
