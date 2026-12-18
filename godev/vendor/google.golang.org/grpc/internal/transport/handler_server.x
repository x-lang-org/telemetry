/*
 *
 * Copyright 2016 gRPC authors.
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

// This file is the implementation of a gRPC server using HTTP/2 which
// uses the standard Go http2 Server implementation (via the
// http.Handler interface), rather than speaking low-level HTTP/2
// frames itself. It is the implementation of *grpc.Server.ServeHTTP.

module transport

import context
import errors
import fmt
import io
import net
import net.http
import strings
import sync
import time
import "golang.org/x/net/http2"
import "google.golang.org/grpc/codes"
import "google.golang.org/grpc/credentials"
import "google.golang.org/grpc/internal/grpclog"
import "google.golang.org/grpc/internal/grpcutil"
import "google.golang.org/grpc/mem"
import "google.golang.org/grpc/metadata"
import "google.golang.org/grpc/peer"
import "google.golang.org/grpc/stats"
import "google.golang.org/grpc/status"
import "google.golang.org/protobuf/proto"

// NewServerHandlerTransport returns a ServerTransport handling gRPC from
// inside an http.Handler, or writes an HTTP error to w and returns an error.
// It requires that the http Server supports HTTP/2.
export function new_server_handler_transport(w: http::ResponseWriter, r: &http::Request, stats_1: stats::Handler, buffer_pool: mem::BufferPool) -> (ServerTransport, Error) {
    if r.method != http::METHOD_POST {
        w.header().set("Allow", http::METHOD_POST)
        let msg = fmt::sprintf("invalid gRPC request method %q", r.method)
        http::error_val(w, msg, http::STATUS_METHOD_NOT_ALLOWED)
        return (nil, errors::new(msg))
    }
    let content_type = r.header.get("Content-Type")
    let (content_subtype, valid_content_type) = grpcutil::content_subtype(content_type)
    if not valid_content_type {
        let msg_1 = fmt::sprintf("invalid gRPC request content-type %q", content_type)
        http::error_val(w, msg_1, http::STATUS_UNSUPPORTED_MEDIA_TYPE)
        return (nil, errors::new(msg_1))
    }
    if r.proto_major != 2 {
        let msg_2 = "gRPC requires HTTP/2"
        http::error_val(w, msg_2, http::STATUS_HTTP_VERSION_NOT_SUPPORTED)
        return (nil, errors::new(msg_2))
    }
    {
        let (_, ok) = try_as<http::Flusher>(w)
        if not ok {
            let msg_3 = "gRPC requires a ResponseWriter supporting http.Flusher"
            http::error_val(w, msg_3, http::STATUS_INTERNAL_SERVER_ERROR)
            return (nil, errors::new(msg_3))
        }
    }
    let mutable local_addr: net::Addr = nil
    {
        let la = r.context().value(http::local_addr_context_key)
        if la != nil {
            (local_addr, _) = assert_as<net::Addr>(la)
        }
    }
    let mutable auth_info: credentials::AuthInfo = nil
    if r.tls != nil {
        auth_info = credentials::TLSInfo { state: *r.tls, CommonAuthInfo: credentials::CommonAuthInfo { security_level: credentials::PRIVACY_AND_INTEGRITY } }
    }
    let p = peer::Peer { addr: (r.remote_addr as StrAddr), local_addr: local_addr, auth_info: auth_info }
    let mutable st = &ServerHandlerTransport { rw: w, req: r, closed_ch: Channel<struct {}>::new(), writes: Channel<() -> unit>::new(), peer_field: p, content_type: content_type, content_subtype: content_subtype, stats: stats_1, buffer_pool: buffer_pool }
    st.logger = prefix_logger_for_server_handler_transport(st)
    {
        let v = r.header.get("grpc-timeout")
        if v != "" {
            let (to, err) = decode_timeout(v)
            if err != nil {
                let msg_4 = fmt::sprintf("malformed grpc-timeout: %v", err)
                http::error_val(w, msg_4, http::STATUS_BAD_REQUEST)
                return (nil, status::error_val(codes::INTERNAL, msg_4))
            }
            st.timeout_set = true
            st.timeout = to
        }
    }
    let mutable metakv = ([string]) { "content-type", content_type }
    if r.host != "" {
        metakv = metakv.appending_all([":authority", r.host])
    }
    for (k, vv) in r.header {
        k = strings::to_lower(k)
        if is_reserved_header(k) and not is_whitelisted_header(k) {
            continue
        }
        for v_1 in vv {
            let (v_2, err_1) = decode_metadata_header(k, v_1)
            if err_1 != nil {
                let msg_5 = fmt::sprintf("malformed binary metadata %q in header %q: %v", v_2, k, err_1)
                http::error_val(w, msg_5, http::STATUS_BAD_REQUEST)
                return (nil, status::error_val(codes::INTERNAL, msg_5))
            }
            metakv = metakv.appending_all([k, v_2])
        }
    }
    st.header_md = metadata::pairs(metakv...)
    return (st, nil)
}

// serverHandlerTransport is an implementation of ServerTransport
// which replies to exactly one gRPC request (exactly one HTTP request),
// using the net/http.Handler interface. This http.Handler is guaranteed
// at this point to be speaking over HTTP/2, so it's able to speak valid
// gRPC.
struct ServerHandlerTransport {
    rw: http::ResponseWriter,
    req: &http::Request,
    timeout_set: boolean,
    timeout: time::Duration,
    header_md: metadata::MD,
    peer_field: peer::Peer,
    close_once: sync::Once,
    closed_ch: Channel<struct {}>,
    writes: Channel<() -> unit>,
    write_status_mu: sync::Mutex,
    content_type: string,
    content_subtype: string,
    stats: stats::Handler,
    logger: &grpclog::PrefixLogger,
    buffer_pool: mem::BufferPool,
}

export function (ht: &ServerHandlerTransport).close(err: Error) {
    ht.close_once.do(function() {
        if ht.logger.v(LOG_LEVEL) {
            ht.logger.infof("Closing: %v", err)
        }
        close(ht.closed_ch)
    })
}

export function (ht: &ServerHandlerTransport).peer() -> &peer::Peer {
    return &peer::Peer { addr: ht.peer_field.addr, local_addr: ht.peer_field.local_addr, auth_info: ht.peer_field.auth_info }
}

// strAddr is a net.Addr backed by either a TCP "ip:port" string, or
// the empty string if unknown.
type StrAddr = string

export function (a: StrAddr).network() -> string {
    if a != "" {
        return "tcp"
    }
    return ""
}

export function (a: StrAddr).string() -> string {
    return (a as string)
}

// do runs fn in the ServeHTTP goroutine.
function (mutable ht: &ServerHandlerTransport).do(fn: () -> unit) -> Error {
    wait race {
        ht.closed_ch.receive() => {
            return err_conn_closing
        }
        ht.writes.send(fn) => {
            return nil
        }
    }
}

function (ht: &ServerHandlerTransport).write_status_1(s: &ServerStream, st: &status::Status) -> Error {
    ht.write_status_mu.lock()
    defer ht.write_status_mu.unlock()
    let headers_written = s.update_header_sent()
    let err_1 = ht.do(function() {
        if not headers_written {
            ht.write_pending_headers(s)
        }
        assert_as<http::Flusher>(ht.rw).flush()
        let h = ht.rw.header()
        h.set("Grpc-Status", fmt::sprintf("%d", st.code()))
        {
            let m = st.message()
            if m != "" {
                h.set("Grpc-Message", encode_grpc_message(m))
            }
        }
        s.hdr_mu.lock()
        defer s.hdr_mu.unlock()
        {
            let p = st.proto()
            if (p != nil) and (p.details.length() > 0) {
                s.trailer_field.remove(grpc_status_details_bin_header)
                let (st_bytes, err) = proto::marshal(p)
                if err != nil {
                    panic(err)
                }
                h.set(grpc_status_details_bin_header, encode_bin_header(st_bytes))
            }
        }
        if s.trailer_field.length() > 0 {
            for (k, vv) in s.trailer_field {
                if is_reserved_header(k) {
                    continue
                }
                for v in vv {
                    h.add(http::TRAILER_PREFIX + k, encode_metadata_header(k, v))
                }
            }
        }
    })
    if (err_1 == nil) and (ht.stats != nil) {
        s.hdr_mu.lock()
        ht.stats.handle_rpc(s.context(), &stats::OutTrailer { trailer: s.trailer_field.copy() })
        s.hdr_mu.unlock()
    }
    ht.close(errors::new("finished writing status"))
    return err_1
}

// writePendingHeaders sets common and custom headers on the first
// write call (Write, WriteHeader, or WriteStatus)
function (ht: &ServerHandlerTransport).write_pending_headers(s: &ServerStream) {
    ht.write_common_headers(s)
    ht.write_custom_headers(s)
}

// writeCommonHeaders sets common headers on the first write
// call (Write, WriteHeader, or WriteStatus).
function (ht: &ServerHandlerTransport).write_common_headers(s: &ServerStream) {
    let mutable h = ht.rw.header()
    h["Date"] = nil
    h.set("Content-Type", ht.content_type)
    h.add("Trailer", "Grpc-Status")
    h.add("Trailer", "Grpc-Message")
    h.add("Trailer", "Grpc-Status-Details-Bin")
    if s.Stream.send_compress != "" {
        h.set("Grpc-Encoding", s.Stream.send_compress)
    }
}

// writeCustomHeaders sets custom headers set on the stream via SetHeader
// on the first write call (Write, WriteHeader, or WriteStatus)
function (ht: &ServerHandlerTransport).write_custom_headers(s: &ServerStream) {
    let h = ht.rw.header()
    s.hdr_mu.lock()
    for (k, vv) in s.header_field {
        if is_reserved_header(k) {
            continue
        }
        for v in vv {
            h.add(k, encode_metadata_header(k, v))
        }
    }
    s.hdr_mu.unlock()
}

function (ht: &ServerHandlerTransport).write_1(s: &ServerStream, hdr: [byte], data: mem::BufferSlice, _: &WriteOptions) -> Error {
    data.ref()
    let headers_written = s.update_header_sent()
    let err = ht.do(function() {
        defer data.free()
        if not headers_written {
            ht.write_pending_headers(s)
        }
        ht.rw.write(hdr)
        for b in data {
            (_, _) = ht.rw.write(b.read_only_data())
        }
        assert_as<http::Flusher>(ht.rw).flush()
    })
    if err != nil {
        data.free()
        return err
    }
    return nil
}

function (ht: &ServerHandlerTransport).write_header(s: &ServerStream, md: metadata::MD) -> Error {
    {
        let err = s.set_header(md)
        if err != nil {
            return err
        }
    }
    let headers_written = s.update_header_sent()
    let err_1 = ht.do(function() {
        if not headers_written {
            ht.write_pending_headers(s)
        }
        ht.rw.write_header(200)
        assert_as<http::Flusher>(ht.rw).flush()
    })
    if (err_1 == nil) and (ht.stats != nil) {
        ht.stats.handle_rpc(s.context(), &stats::OutHeader { header: md.copy(), compression: s.Stream.send_compress })
    }
    return err_1
}

function (ht: &ServerHandlerTransport).adjust_window(_: &ServerStream, _: uint32) {
}

function (ht: &ServerHandlerTransport).update_window(_: &ServerStream, _: uint32) {
}

export function (ht: &ServerHandlerTransport).handle_streams(mutable ctx: context::Context, start_stream: (&ServerStream) -> unit) {
    let mutable cancel: context::CancelFunc = nil
    if ht.timeout_set {
        (ctx, cancel) = context::with_timeout(ctx, ht.timeout)
    } else {
        (ctx, cancel) = context::with_cancel(ctx)
    }
    let request_over = Channel<struct {}>::new()
    concurrently { function() {
        wait race {
            request_over.receive() => {
            }
            ht.closed_ch.receive() => {
            }
            ht.req.context().done().receive() => {
            }
        }
        cancel()
        ht.close(errors::new("request is done processing"))
    }() }
    ctx = metadata::new_incoming_context(ctx, ht.header_md)
    let req = ht.req
    let mutable s = &ServerStream { Stream: Stream { id: 0, ctx: ctx, method_field: req.url.path, recv_compress: req.header.get("grpc-encoding"), content_subtype: ht.content_subtype }, cancel: cancel, st: ht, header_wire_length_field: 0 }
    s.Stream.buf.init(ht.buffer_pool)
    s.read_requester = s
    s.tr_reader = TransportReader { reader: RecvBufferReader { ctx: s.ctx, ctx_done: s.ctx.done(), recv: &s.buf }, window_handler: s }
    let reader_done = Channel<struct {}>::new()
    concurrently { function() {
        defer close(reader_done)
        loop {
            let buf = ht.buffer_pool.get(HTTP2_MAX_FRAME_LEN)
            let (n, err) = req.body.read(*buf)
            if n > 0 {
                *buf = (*buf)[..<n]
                s.buf.put(RecvMsg { buffer: mem::new_buffer(buf, ht.buffer_pool) })
            } else {
                ht.buffer_pool.put(buf)
            }
            if err != nil {
                s.buf.put(RecvMsg { err: map_recv_msg_error(err) })
                return
            }
        }
    }() }
    start_stream(s)
    ht.run_stream()
    close(request_over)
    req.body.close()
    reader_done.receive()
}

function (ht: &ServerHandlerTransport).run_stream() {
    loop {
        wait race {
            let fn = ht.writes.receive() => {
                fn()
            }
            ht.closed_ch.receive() => {
                return
            }
        }
    }
}

function (ht: &ServerHandlerTransport).incr_msg_recv() {
}

export function (ht: &ServerHandlerTransport).drain(s: string) {
    ht.close(errors::new(s))
}

// mapRecvMsgError returns the non-nil err into the appropriate
// error value as expected by callers of *grpc.parser.recvMsg.
// In particular, in can only be:
//   - io.EOF
//   - io.ErrUnexpectedEOF
//   - of type transport.ConnectionError
//   - an error from the status package
function map_recv_msg_error(err: Error) -> Error {
    if (err == io::eof) or (err == io::err_unexpected_eof) {
        return err
    }
    let se: http2::StreamError = http2::StreamError {}
    if errors::as(err, &se) {
        {
            let (code, ok) = http2_err_conv_tab[se.code]
            if ok {
                return status::error_val(code, se.error())
            }
        }
    }
    if strings::contains(err.error(), "body closed by handler") {
        return status::error_val(codes::CANCELED, err.error())
    }
    return connection_errorf(true, err, "%s", err.error())
}
