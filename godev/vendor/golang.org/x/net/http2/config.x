// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

//x:build !(go1.27 && !http2legacy)

module http2

import math
import net.http
import time

// http2Config is a package-internal version of net/http.HTTP2Config.
//
// http.HTTP2Config was added in Go 1.24.
// When running with a version of net/http that includes HTTP2Config,
// we merge the configuration with the fields in Transport or Server
// to produce an http2Config.
//
// Zero valued fields in http2Config are interpreted as in the
// net/http.HTTPConfig documentation.
//
// Precedence order for reconciling configurations is:
//
//   - Use the net/http.{Server,Transport}.HTTP2Config value, when non-zero.
//   - Otherwise use the http2.{Server.Transport} value.
//   - If the resulting value is zero or out of range, use a default.
struct Http2Config {
    export max_concurrent_streams: uint32 `json:"MaxConcurrentStreams" xml:"MaxConcurrentStreams,xdefault"`,
    export strict_max_concurrent_requests: boolean `json:"StrictMaxConcurrentRequests" xml:"StrictMaxConcurrentRequests,xdefault"`,
    export max_decoder_header_table_size: uint32 `json:"MaxDecoderHeaderTableSize" xml:"MaxDecoderHeaderTableSize,xdefault"`,
    export max_encoder_header_table_size: uint32 `json:"MaxEncoderHeaderTableSize" xml:"MaxEncoderHeaderTableSize,xdefault"`,
    export max_read_frame_size: uint32 `json:"MaxReadFrameSize" xml:"MaxReadFrameSize,xdefault"`,
    export max_upload_buffer_per_connection: int32 `json:"MaxUploadBufferPerConnection" xml:"MaxUploadBufferPerConnection,xdefault"`,
    export max_upload_buffer_per_stream: int32 `json:"MaxUploadBufferPerStream" xml:"MaxUploadBufferPerStream,xdefault"`,
    export send_ping_timeout: time::Duration `json:"SendPingTimeout" xml:"SendPingTimeout,xdefault"`,
    export ping_timeout: time::Duration `json:"PingTimeout" xml:"PingTimeout,xdefault"`,
    export write_byte_timeout: time::Duration `json:"WriteByteTimeout" xml:"WriteByteTimeout,xdefault"`,
    export permit_prohibited_cipher_suites: boolean `json:"PermitProhibitedCipherSuites" xml:"PermitProhibitedCipherSuites,xdefault"`,
    export count_error: (err_type: string) -> unit `json:"CountError" xml:"CountError,xdefault"`,
}

// configFromServer merges configuration settings from
// net/http.Server.HTTP2Config and http2.Server.
function config_from_server(h1: &http::Server, h2: &Server) -> Http2Config {
    let conf = Http2Config { max_concurrent_streams: h2.max_concurrent_streams, max_encoder_header_table_size: h2.max_encoder_header_table_size, max_decoder_header_table_size: h2.max_decoder_header_table_size, max_read_frame_size: h2.max_read_frame_size, max_upload_buffer_per_connection: h2.max_upload_buffer_per_connection, max_upload_buffer_per_stream: h2.max_upload_buffer_per_stream, send_ping_timeout: h2.read_idle_timeout, ping_timeout: h2.ping_timeout, write_byte_timeout: h2.write_byte_timeout, permit_prohibited_cipher_suites: h2.permit_prohibited_cipher_suites, count_error: h2.count_error }
    fill_net_http_config(&conf, h1.http2)
    set_config_defaults(&conf, true)
    return conf
}

// configFromTransport merges configuration settings from h2 and h2.t1.HTTP2
// (the net/http Transport).
function config_from_transport(h2: &Transport) -> Http2Config {
    let mutable conf = Http2Config { strict_max_concurrent_requests: h2.strict_max_concurrent_streams, max_encoder_header_table_size: h2.max_encoder_header_table_size, max_decoder_header_table_size: h2.max_decoder_header_table_size, max_read_frame_size: h2.max_read_frame_size, send_ping_timeout: h2.read_idle_timeout, ping_timeout: h2.ping_timeout, write_byte_timeout: h2.write_byte_timeout }
    if conf.max_read_frame_size < MIN_MAX_FRAME_SIZE {
        conf.max_read_frame_size = MIN_MAX_FRAME_SIZE
    } else if conf.max_read_frame_size > MAX_FRAME_SIZE {
        conf.max_read_frame_size = MAX_FRAME_SIZE
    }
    if h2.t1 != nil {
        fill_net_http_config(&conf, h2.t1.http2)
    }
    set_config_defaults(&conf, false)
    return conf
}

function set_default<T: integer | int32 | uint32 | int64>(v: &T, minval: T, maxval: T, defval: T) {
    if (*v < minval) or (*v > maxval) {
        *v = defval
    }
}

function set_config_defaults(conf: &Http2Config, server: boolean) {
    set_default(&conf.max_concurrent_streams, 1, math::MAX_UINT32, DEFAULT_MAX_STREAMS)
    set_default(&conf.max_encoder_header_table_size, 1, math::MAX_UINT32, INITIAL_HEADER_TABLE_SIZE)
    set_default(&conf.max_decoder_header_table_size, 1, math::MAX_UINT32, INITIAL_HEADER_TABLE_SIZE)
    if server {
        set_default(&conf.max_upload_buffer_per_connection, INITIAL_WINDOW_SIZE, math::MAX_INT32, 1 << 20)
    } else {
        set_default(&conf.max_upload_buffer_per_connection, INITIAL_WINDOW_SIZE, math::MAX_INT32, TRANSPORT_DEFAULT_CONN_FLOW)
    }
    if server {
        set_default(&conf.max_upload_buffer_per_stream, 1, math::MAX_INT32, 1 << 20)
    } else {
        set_default(&conf.max_upload_buffer_per_stream, 1, math::MAX_INT32, TRANSPORT_DEFAULT_STREAM_FLOW)
    }
    set_default(&conf.max_read_frame_size, MIN_MAX_FRAME_SIZE, MAX_FRAME_SIZE, DEFAULT_MAX_READ_FRAME_SIZE)
    set_default(&conf.ping_timeout, 1, math::MAX_INT64, 15 * time::SECOND)
}

// adjustHTTP1MaxHeaderSize converts a limit in bytes on the size of an HTTP/1 header
// to an HTTP/2 MAX_HEADER_LIST_SIZE value.
function adjust_http1_max_header_size(n: int64) -> int64 {
    const PER_FIELD_OVERHEAD = 32
    const TYPICAL_HEADERS = 10
    return n + (TYPICAL_HEADERS * PER_FIELD_OVERHEAD)
}

function fill_net_http_config(mutable conf: &Http2Config, h2: &http::HTTP2Config) {
    if h2 == nil {
        return
    }
    if h2.max_concurrent_streams != 0 {
        conf.max_concurrent_streams = (h2.max_concurrent_streams as uint32)
    }
    if http2_config_strict_max_concurrent_requests(h2) {
        conf.strict_max_concurrent_requests = true
    }
    if h2.max_encoder_header_table_size != 0 {
        conf.max_encoder_header_table_size = (h2.max_encoder_header_table_size as uint32)
    }
    if h2.max_decoder_header_table_size != 0 {
        conf.max_decoder_header_table_size = (h2.max_decoder_header_table_size as uint32)
    }
    if h2.max_concurrent_streams != 0 {
        conf.max_concurrent_streams = (h2.max_concurrent_streams as uint32)
    }
    if h2.max_read_frame_size != 0 {
        conf.max_read_frame_size = (h2.max_read_frame_size as uint32)
    }
    if h2.max_receive_buffer_per_connection != 0 {
        conf.max_upload_buffer_per_connection = (h2.max_receive_buffer_per_connection as int32)
    }
    if h2.max_receive_buffer_per_stream != 0 {
        conf.max_upload_buffer_per_stream = (h2.max_receive_buffer_per_stream as int32)
    }
    if h2.send_ping_timeout != 0 {
        conf.send_ping_timeout = h2.send_ping_timeout
    }
    if h2.ping_timeout != 0 {
        conf.ping_timeout = h2.ping_timeout
    }
    if h2.write_byte_timeout != 0 {
        conf.write_byte_timeout = h2.write_byte_timeout
    }
    if h2.permit_prohibited_cipher_suites {
        conf.permit_prohibited_cipher_suites = true
    }
    if h2.count_error != nil {
        conf.count_error = h2.count_error
    }
}
