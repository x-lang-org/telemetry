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

import context
import fmt
import io
import math
import net
import net.http
import path.filepath
import strconv
import strings
import sync
import sync.atomic
import time
import "golang.org/x/net/http2"
import "golang.org/x/net/http2/hpack"
import "google.golang.org/grpc/codes"
import "google.golang.org/grpc/credentials"
import "google.golang.org/grpc/internal"
import "google.golang.org/grpc/internal/channelz"
import "google.golang.org/grpc/internal/credentials" as icredentials
import "google.golang.org/grpc/internal/envconfig"
import "google.golang.org/grpc/internal/grpclog"
import "google.golang.org/grpc/internal/grpcsync"
import "google.golang.org/grpc/internal/grpcutil"
import "google.golang.org/grpc/internal/metadata" as imetadata
import "google.golang.org/grpc/internal/proxyattributes"
import "google.golang.org/grpc/internal/stats" as istats
import "google.golang.org/grpc/internal/status" as istatus
import "google.golang.org/grpc/internal/syscall" as isyscall
import "google.golang.org/grpc/internal/transport/networktype"
import "google.golang.org/grpc/keepalive"
import "google.golang.org/grpc/mem"
import "google.golang.org/grpc/metadata"
import "google.golang.org/grpc/peer"
import "google.golang.org/grpc/resolver"
import "google.golang.org/grpc/stats"
import "google.golang.org/grpc/status"

// clientConnectionCounter counts the number of connections a client has
// initiated (equal to the number of http2Clients created). Must be accessed
// atomically.
let mutable client_connection_counter: uint64

let go_away_loopy_writer_timeout = 5 * time::SECOND

// clientThrottleTimeout is the maximum amount of time for which the client
// stops reading from the connection because too many frames queued in
// response to the server (see maxQueuedTransportResponseFrames) are waiting
// to be written. After that, the client closes the connection instead of
// waiting forever, since the server is most likely not reading.
let client_throttle_timeout = 10 * time::SECOND

let metadata_from_outgoing_context_raw = assert_as<(context::Context) -> (metadata::MD, [[string]], boolean)>(internal::from_outgoing_context_raw)

// http2Client implements the ClientTransport interface with HTTP2.
struct Http2Client {
    last_read: int64,
    ctx: context::Context,
    cancel: context::CancelFunc,
    ctx_done: Channel<struct {}>,
    user_agent: string,
    address: resolver::Address,
    md: metadata::MD,
    conn: net::Conn,
    loopy: &LoopyWriter,
    remote_addr: net::Addr,
    local_addr: net::Addr,
    auth_info: credentials::AuthInfo,
    reader_done: Channel<struct {}>,
    writer_done: Channel<struct {}>,
    go_away_field: Channel<struct {}>,
    keepalive_done: Channel<struct {}>,
    framer: &Framer,
    control_buf: &ControlBuffer,
    fc: &TrInFlow,
    scheme: string,
    is_secure: boolean,
    per_rpc_creds: [credentials::PerRPCCredentials],
    kp: keepalive::ClientParameters,
    keepalive_enabled: boolean,
    throttle_timeout: time::Duration,
    stats_handler: stats::Handler,
    initial_window_size: int32,
    max_send_header_list_size: &uint32,
    bdp_est: &BdpEstimator,
    max_concurrent_streams: uint32,
    stream_quota: int64,
    streams_quota_available: Channel<struct {}>,
    waiting_streams: uint32,
    registered_compressors: string,
    mu: sync::Mutex,
    next_id: uint32,
    state: TransportState,
    active_streams: {uint32: &ClientStream},
    prev_go_away_id: uint32,
    go_away_reason: GoAwayReason,
    go_away_debug_message: string,
    go_away_code: http2::ErrCode,
    kp_dormancy_cond: &sync::Cond,
    kp_dormant: boolean,
    channelz: &channelz::Socket,
    on_close: OnCloseFunc,
    buffer_pool: mem::BufferPool,
    connection_id: uint64,
    logger: &grpclog::PrefixLogger,
}

function dial(ctx: context::Context, fn: (context::Context, string) -> (net::Conn, Error), addr: resolver::Address, grpc_ua: string) -> (net::Conn, Error) {
    let mutable address = addr.addr
    let (mutable network_type, ok) = networktype::get(addr)
    if fn != nil {
        if (network_type == "unix") and not strings::has_prefix(address, "\x00") {
            if filepath::is_abs(address) {
                return fn(ctx, "unix://" + address)
            }
            return fn(ctx, "unix:" + address)
        }
        return fn(ctx, address)
    }
    if not ok {
        (network_type, address) = parse_dial_target(address)
    }
    {
        let (opts, present) = proxyattributes::get(addr)
        if present {
            return proxy_dial(ctx, addr, grpc_ua, opts)
        }
    }
    return internal::net_dialer_with_tcp_keepalive().dial_context(ctx, network_type, address)
}

function is_temporary(err: Error) -> boolean {
    when err is {
        interface { function temporary() -> boolean } as err_1 => {
            return err_1.temporary()
        }
        interface { function timeout() -> boolean } as err_1 => {
            return err_1.timeout()
        }
    }
    return true
}

// NewHTTP2Client constructs a connected ClientTransport to addr based on HTTP2
// and starts to receive messages on it. Non-nil error returns if construction
// fails.
export function new_http2_client(mutable connect_ctx: context::Context, mutable ctx: context::Context, addr: resolver::Address, opts: ConnectOptions, on_close: OnCloseFunc) -> (ClientTransport, Error) {
    let mutable result_0: ClientTransport = nil
    let mutable err: Error = nil
    function() {
        let mutable scheme = "http"
        let (_tmp, cancel) = context::with_cancel(ctx)
        ctx = _tmp
        defer function() {
            if err != nil {
                cancel()
            }
        }()
        connect_ctx = icredentials::new_client_handshake_info_context(connect_ctx, credentials::ClientHandshakeInfo { attributes: addr.attributes })
        let (mutable conn, _tmp_1) = dial(connect_ctx, opts.dialer, addr, opts.user_agent)
        err = _tmp_1
        if err != nil {
            if opts.fail_on_non_temp_dial_error {
                (result_0, err) = (nil, connection_errorf(is_temporary(err), err, "transport: error while dialing: %v", err))
                return
            }
            (result_0, err) = (nil, connection_errorf(true, err, "transport: Error while dialing: %v", err))
            return
        }
        defer function(conn_1: net::Conn) {
            if err != nil {
                conn_1.close()
            }
        }(conn)
        let ctx_monitor_done = grpcsync::new_event()
        let (new_client_ctx, new_client_done) = context::with_cancel(connect_ctx)
        defer function() {
            new_client_done()
            ctx_monitor_done.done().receive()
        }()
        concurrently { function(conn_2: net::Conn) {
                defer ctx_monitor_done.fire()
                new_client_ctx.done().receive()
                {
                    let err_1 = connect_ctx.err()
                    if err_1 != nil {
                        if logger.v(LOG_LEVEL) {
                            logger.infof("Aborting due to connect deadline expiring: %v", err_1)
                        }
                        conn_2.close()
                    }
                }
            }(conn) }
        let mutable kp = opts.keepalive_params
        if kp.time == 0 {
            kp.time = DEFAULT_CLIENT_KEEPALIVE_TIME
        }
        if kp.timeout == 0 {
            kp.timeout = DEFAULT_CLIENT_KEEPALIVE_TIMEOUT
        }
        let mutable keepalive_enabled = false
        if kp.time != INFINITY {
            {
                err = isyscall::set_tcp_user_timeout(conn, kp.timeout)
                if err != nil {
                    (result_0, err) = (nil, connection_errorf(false, err, "transport: failed to set TCP_USER_TIMEOUT: %v", err))
                    return
                }
            }
            keepalive_enabled = true
        }
        let mutable is_secure: boolean = false
        let mutable auth_info: credentials::AuthInfo = nil
        let mutable transport_creds = opts.transport_credentials
        let mutable per_rpc_creds = opts.per_rpc_credentials
        {
            let b = opts.creds_bundle
            if b != nil {
                {
                    let mutable t = b.transport_credentials()
                    if t != nil {
                        transport_creds = t
                    }
                }
                {
                    let mutable t_1 = b.per_rpc_credentials()
                    if t_1 != nil {
                        per_rpc_creds = per_rpc_creds.appending(t_1)
                    }
                }
            }
        }
        if transport_creds != nil {
            (conn, auth_info, err) = transport_creds.client_handshake(connect_ctx, addr.server_name, conn)
            if err != nil {
                (result_0, err) = (nil, connection_errorf(is_temporary(err), err, "transport: authentication handshake failed: %v", err))
                return
            }
            for cd in per_rpc_creds {
                if cd.require_transport_security() {
                    {
                        let (ci, ok) = try_as<interface { function get_common_auth_info() -> credentials::CommonAuthInfo }>(auth_info)
                        if ok {
                            let sec_level = ci.get_common_auth_info().security_level
                            if (sec_level != credentials::INVALID_SECURITY_LEVEL) and (sec_level < credentials::PRIVACY_AND_INTEGRITY) {
                                (result_0, err) = (nil, connection_errorf(true, nil, "transport: cannot send secure credentials on an insecure connection"))
                                return
                            }
                        }
                    }
                }
            }
            is_secure = true
            if transport_creds.info().security_protocol == "tls" {
                scheme = "https"
            }
        }
        let mutable icwz = (INITIAL_WINDOW_SIZE as int32)
        if opts.initial_conn_window_size >= DEFAULT_WINDOW_SIZE {
            icwz = opts.initial_conn_window_size
        }
        let write_buf_size = opts.write_buffer_size
        let read_buf_size = opts.read_buffer_size
        let mutable max_header_list_size = DEFAULT_CLIENT_MAX_HEADER_LIST_SIZE
        if envconfig::enable8_kb_default_header_list_size {
            max_header_list_size = UPCOMING_DEFAULT_HEADER_LIST_SIZE
        }
        if opts.max_header_list_size != nil {
            max_header_list_size = *opts.max_header_list_size
        }
        let mutable t_2 = &Http2Client { ctx: ctx, ctx_done: ctx.done(), cancel: cancel, user_agent: opts.user_agent, registered_compressors: grpcutil::registered_compressors(), address: addr, conn: conn, remote_addr: conn.remote_addr(), local_addr: conn.local_addr(), auth_info: auth_info, reader_done: Channel<struct {}>::new(), writer_done: Channel<struct {}>::new(), go_away_field: Channel<struct {}>::new(), keepalive_done: Channel<struct {}>::new(), framer: new_framer(conn, write_buf_size, read_buf_size, opts.shared_write_buffer, max_header_list_size, opts.buffer_pool), fc: &TrInFlow { limit: (icwz as uint32) }, scheme: scheme, active_streams: ({uint32: &ClientStream})::new(), is_secure: is_secure, per_rpc_creds: per_rpc_creds, kp: kp, stats_handler: istats::new_combined_handler(opts.stats_handlers...), initial_window_size: INITIAL_WINDOW_SIZE, next_id: 1, max_concurrent_streams: DEFAULT_MAX_STREAMS_CLIENT, stream_quota: DEFAULT_MAX_STREAMS_CLIENT, streams_quota_available: Channel<struct {}>::new(1), keepalive_enabled: keepalive_enabled, throttle_timeout: client_throttle_timeout, buffer_pool: opts.buffer_pool, on_close: on_close }
        let mutable cz_security: credentials::ChannelzSecurityValue = nil
        {
            let (au, ok_1) = try_as<credentials::ChannelzSecurityInfo>(auth_info)
            if ok_1 {
                cz_security = au.get_security_value()
            }
        }
        t_2.channelz = channelz::register_socket(&channelz::Socket { socket_type: channelz::SOCKET_TYPE_NORMAL, parent: opts.channelz_parent, socket_metrics: channelz::SocketMetrics {}, ephemeral_metrics: t_2.socket_metrics, local_addr: t_2.local_addr, remote_addr: t_2.remote_addr, socket_options: channelz::get_socket_option(t_2.conn), security: cz_security })
        t_2.logger = prefix_logger_for_client_transport(t_2)
        t_2.ctx = peer::new_context(t_2.ctx, t_2.peer())
        {
            let (md, ok_2) = try_as<&metadata::MD>(addr.metadata)
            if ok_2 {
                t_2.md = *md
            } else {
                {
                    let md_1 = imetadata::get(addr)
                    if md_1 != nil {
                        t_2.md = md_1
                    }
                }
            }
        }
        t_2.control_buf = new_control_buffer(t_2.ctx_done, CLIENT_SIDE)
        if opts.initial_window_size >= DEFAULT_WINDOW_SIZE {
            t_2.initial_window_size = opts.initial_window_size
        }
        if not opts.static_window_size {
            t_2.bdp_est = &BdpEstimator { bdp: INITIAL_WINDOW_SIZE, update_flow_control: t_2.update_flow_control }
        }
        if t_2.stats_handler != nil {
            t_2.ctx = t_2.stats_handler.tag_conn(t_2.ctx, &stats::ConnTagInfo { remote_addr: t_2.remote_addr, local_addr: t_2.local_addr })
            t_2.stats_handler.handle_conn(t_2.ctx, &stats::ConnBegin { client: true })
        }
        if t_2.keepalive_enabled {
            t_2.kp_dormancy_cond = sync::new_cond(&t_2.mu)
            concurrently { t_2.keepalive() }
        }
        let reader_err_ch = Channel<Error>::new(1)
        concurrently { t_2.reader(reader_err_ch) }
        defer function() {
            if err != nil {
                close(t_2.writer_done)
                t_2.close(err)
            }
        }()
        let (n, _tmp_2) = t_2.conn.write(client_preface)
        err = _tmp_2
        if err != nil {
            err = connection_errorf(true, err, "transport: failed to write client preface: %v", err)
            (result_0, err) = (nil, err)
            return
        }
        if n != client_preface.length() {
            err = connection_errorf(true, nil, "transport: preface mismatch, wrote %d bytes; want %d", n, client_preface.length())
            (result_0, err) = (nil, err)
            return
        }
        let mutable ss: [http2::Setting] = nil
        if t_2.initial_window_size != DEFAULT_WINDOW_SIZE {
            ss = ss.appending(http2::Setting { id: http2::SETTING_INITIAL_WINDOW_SIZE, val: (t_2.initial_window_size as uint32) })
        }
        if opts.max_header_list_size != nil {
            ss = ss.appending(http2::Setting { id: http2::SETTING_MAX_HEADER_LIST_SIZE, val: *opts.max_header_list_size })
        }
        err = t_2.framer.fr.write_settings(ss...)
        if err != nil {
            err = connection_errorf(true, err, "transport: failed to write initial settings frame: %v", err)
            (result_0, err) = (nil, err)
            return
        }
        {
            let delta = ((icwz - DEFAULT_WINDOW_SIZE) as uint32)
            if delta > 0 {
                {
                    let mutable err_2 = t_2.framer.fr.write_window_update(0, delta)
                    if err_2 != nil {
                        err_2 = connection_errorf(true, err_2, "transport: failed to write window update: %v", err_2)
                        (result_0, err) = (nil, err_2)
                        return
                    }
                }
            }
        }
        t_2.connection_id = atomic::add_uint64(&client_connection_counter, 1)
        {
            let mutable err_3 = t_2.framer.writer.flush()
            if err_3 != nil {
                (result_0, err) = (nil, err_3)
                return
            }
        }
        {
            err = reader_err_ch.receive()
            if err != nil {
                (result_0, err) = (nil, err)
                return
            }
        }
        concurrently { function() {
            t_2.loopy = new_loopy_writer(CLIENT_SIDE, t_2.framer, t_2.control_buf, t_2.bdp_est, t_2.conn, t_2.logger, t_2.outgoing_go_away_handler, t_2.buffer_pool)
            {
                let err_4 = t_2.loopy.run()
                if not is_io_error(err_4) {
                    t_2.conn.close()
                }
            }
            close(t_2.writer_done)
        }() }
        (result_0, err) = (t_2, nil)
        return
    }()
    return (result_0, err)
}

function (t: &Http2Client).new_stream_1(ctx: context::Context, call_hdr: &CallHdr, handler: stats::Handler) -> &ClientStream {
    let mutable s = &ClientStream { Stream: Stream { method_field: call_hdr.method, send_compress: call_hdr.send_compress, content_subtype: call_hdr.content_subtype }, ct: t, done_field: Channel<struct {}>::new(), header_chan: Channel<struct {}>::new(), stats_handler: handler }
    s.Stream.buf.init(t.buffer_pool)
    s.Stream.wq.init(DEFAULT_WRITE_QUOTA, s.done_field)
    s.read_requester = s
    s.ctx = ctx
    s.tr_reader = TransportReader { reader: RecvBufferReader { ctx: s.ctx, ctx_done: s.ctx.done(), recv: &s.buf, client_stream: s }, window_handler: s }
    return s
}

export function (t: &Http2Client).peer() -> &peer::Peer {
    return &peer::Peer { addr: t.remote_addr, auth_info: t.auth_info, local_addr: t.local_addr }
}

// OutgoingGoAwayHandler writes a GOAWAY to the connection.  Always returns (false, err) as we want the GoAway
// to be the last frame loopy writes to the transport.
function (t: &Http2Client).outgoing_go_away_handler(g: &GoAway) -> (boolean, Error) {
    t.mu.lock()
    let max_stream_id_1 = t.next_id - 2
    t.mu.unlock()
    {
        let err = t.framer.fr.write_go_away(max_stream_id_1, http2::ERR_CODE_NO, g.debug_data)
        if err != nil {
            return (false, err)
        }
    }
    return (false, g.close_conn)
}

function (t: &Http2Client).create_header_fields(ctx: context::Context, call_hdr: &CallHdr) -> ([hpack::HeaderField], Error) {
    let aud = t.create_audience(call_hdr)
    let ri = credentials::RequestInfo { method: call_hdr.method, auth_info: t.auth_info }
    let ctx_with_request_info = credentials::new_context_with_request_info(ctx, ri)
    let (auth_data, mutable err) = t.get_tr_auth_data(ctx_with_request_info, aud)
    if err != nil {
        return (nil, err)
    }
    let (call_auth_data, _tmp) = t.get_call_auth_data(ctx_with_request_info, aud, call_hdr)
    err = _tmp
    if err != nil {
        return (nil, err)
    }
    let mutable hf_len = 7
    hf_len += auth_data.length() + call_auth_data.length()
    let mutable registered_compressors = t.registered_compressors
    if call_hdr.accepted_compressors != nil {
        registered_compressors = *call_hdr.accepted_compressors
    }
    if call_hdr.previous_attempts > 0 {
        hf_len += 1
    }
    if call_hdr.send_compress != "" {
        hf_len += 1
    }
    if registered_compressors != "" {
        hf_len += 1
    }
    {
        let (_, ok) = ctx.deadline()
        if ok {
            hf_len += 1
        }
    }
    let (md, added, md_ok) = metadata_from_outgoing_context_raw(ctx)
    if md_ok {
        for vv in md {
            hf_len += vv.length()
        }
        for vv_1 in added {
            hf_len += vv_1.length() / 2
        }
    }
    for (_, vv_2) in t.md {
        hf_len += vv_2.length()
    }
    let mutable header_fields = ([hpack::HeaderField])::with_capacity(hf_len)
    header_fields = header_fields.appending(hpack::HeaderField { name: ":method", value: "POST" })
    header_fields = header_fields.appending(hpack::HeaderField { name: ":scheme", value: t.scheme })
    header_fields = header_fields.appending(hpack::HeaderField { name: ":path", value: call_hdr.method })
    header_fields = header_fields.appending(hpack::HeaderField { name: ":authority", value: call_hdr.host })
    header_fields = header_fields.appending(hpack::HeaderField { name: "content-type", value: grpcutil::content_type(call_hdr.content_subtype) })
    header_fields = header_fields.appending(hpack::HeaderField { name: "user-agent", value: t.user_agent })
    header_fields = header_fields.appending(hpack::HeaderField { name: "te", value: "trailers" })
    if call_hdr.previous_attempts > 0 {
        header_fields = header_fields.appending(hpack::HeaderField { name: "grpc-previous-rpc-attempts", value: strconv::itoa(call_hdr.previous_attempts) })
    }
    if call_hdr.send_compress != "" {
        header_fields = header_fields.appending(hpack::HeaderField { name: "grpc-encoding", value: call_hdr.send_compress })
        if not grpcutil::is_compressor_name_registered(call_hdr.send_compress) {
            if registered_compressors != "" {
                registered_compressors += ","
            }
            registered_compressors += call_hdr.send_compress
        }
    }
    if registered_compressors != "" {
        header_fields = header_fields.appending(hpack::HeaderField { name: "grpc-accept-encoding", value: registered_compressors })
    }
    {
        let (dl, ok_1) = ctx.deadline()
        if ok_1 {
            let timeout = time::until(dl)
            if timeout <= 0 {
                return (nil, status::error_val(codes::DEADLINE_EXCEEDED, context::deadline_exceeded.error()))
            }
            header_fields = header_fields.appending(hpack::HeaderField { name: "grpc-timeout", value: grpcutil::encode_duration(timeout) })
        }
    }
    for (k, v) in auth_data {
        header_fields = header_fields.appending(hpack::HeaderField { name: k, value: encode_metadata_header(k, v) })
    }
    for (k_1, v_1) in call_auth_data {
        header_fields = header_fields.appending(hpack::HeaderField { name: k_1, value: encode_metadata_header(k_1, v_1) })
    }
    if md_ok {
        let mutable k_2: string = ""
        for (k_3, vv_3) in md {
            if is_reserved_header(k_3) {
                continue
            }
            for v_2 in vv_3 {
                header_fields = header_fields.appending(hpack::HeaderField { name: k_3, value: encode_metadata_header(k_3, v_2) })
            }
        }
        for vv_4 in added {
            for (i, v_3) in vv_4 {
                if (i % 2) == 0 {
                    k_2 = strings::to_lower(v_3)
                    continue
                }
                if is_reserved_header(k_2) {
                    continue
                }
                header_fields = header_fields.appending(hpack::HeaderField { name: k_2, value: encode_metadata_header(k_2, v_3) })
            }
        }
    }
    for (k_4, vv_5) in t.md {
        if is_reserved_header(k_4) {
            continue
        }
        {
            let mutable err_1 = imetadata::validate_pair(k_4, vv_5...)
            if err_1 != nil {
                return (nil, status::error_val(codes::INTERNAL, err_1.error()))
            }
        }
        for v_4 in vv_5 {
            header_fields = header_fields.appending(hpack::HeaderField { name: k_4, value: encode_metadata_header(k_4, v_4) })
        }
    }
    return (header_fields, nil)
}

function (t: &Http2Client).create_audience(call_hdr: &CallHdr) -> string {
    if (t.per_rpc_creds.length() == 0) and (call_hdr.creds == nil) {
        return ""
    }
    let host = strings::trim_suffix(call_hdr.host, ":443")
    let mutable pos = strings::last_index(call_hdr.method, "/")
    if pos == -1 {
        pos = call_hdr.method.length()
    }
    return "https://" + host + call_hdr.method[..<pos]
}

function (t: &Http2Client).get_tr_auth_data(ctx: context::Context, audience: string) -> ({string: string}, Error) {
    if t.per_rpc_creds.length() == 0 {
        return (nil, nil)
    }
    let mutable auth_data = ({string: string})::new()
    for c in t.per_rpc_creds {
        let (data, mutable err) = c.get_request_metadata(ctx, audience)
        if err != nil {
            {
                let (st, ok) = status::from_error(err)
                if ok {
                    if istatus::is_restricted_control_plane_code(st) {
                        err = status::errorf(codes::INTERNAL, "transport: received per-RPC creds error with illegal status: %v", err)
                    }
                    return (nil, err)
                }
            }
            return (nil, status::errorf(codes::UNAUTHENTICATED, "transport: per-RPC creds failed due to error: %v", err))
        }
        for (k, v) in data {
            k = strings::to_lower(k)
            {
                let mutable err_1 = imetadata::validate_pair(k, v)
                if err_1 != nil {
                    return (nil, status::error_val(codes::INTERNAL, err_1.error()))
                }
            }
            auth_data[k] = v
        }
    }
    return (auth_data, nil)
}

function (t: &Http2Client).get_call_auth_data(ctx: context::Context, audience: string, call_hdr: &CallHdr) -> ({string: string}, Error) {
    let mutable call_auth_data: {string: string} = nil
    {
        let call_creds = call_hdr.creds
        if call_creds != nil {
            if call_creds.require_transport_security() {
                let (ri, _) = credentials::request_info_from_context(ctx)
                if not t.is_secure or (credentials::check_security_level(ri.auth_info, credentials::PRIVACY_AND_INTEGRITY) != nil) {
                    return (nil, status::error_val(codes::UNAUTHENTICATED, "transport: cannot send secure credentials on an insecure connection"))
                }
            }
            let (data, mutable err) = call_creds.get_request_metadata(ctx, audience)
            if err != nil {
                {
                    let (st, ok) = status::from_error(err)
                    if ok {
                        if istatus::is_restricted_control_plane_code(st) {
                            err = status::errorf(codes::INTERNAL, "transport: received per-RPC creds error with illegal status: %v", err)
                        }
                        return (nil, err)
                    }
                }
                return (nil, status::errorf(codes::INTERNAL, "transport: per-RPC creds failed due to error: %v", err))
            }
            call_auth_data = ({string: string})::with_capacity(data.length())
            for (k, v) in data {
                k = strings::to_lower(k)
                {
                    let mutable err_1 = imetadata::validate_pair(k, v)
                    if err_1 != nil {
                        return (nil, status::error_val(codes::INTERNAL, err_1.error()))
                    }
                }
                call_auth_data[k] = v
            }
        }
    }
    return (call_auth_data, nil)
}

// NewStreamError wraps an error and reports additional information.  Typically
// NewStream errors result in transparent retry, as they mean nothing went onto
// the wire.  However, there are two notable exceptions:
//
//  1. If the stream headers violate the max header list size allowed by the
//     server.  It's possible this could succeed on another transport, even if
//     it's unlikely, but do not transparently retry.
//  2. If the credentials errored when requesting their headers.  In this case,
//     it's possible a retry can fix the problem, but indefinitely transparently
//     retrying is not appropriate as it is likely the credentials, if they can
//     eventually succeed, would need I/O to do so.
export struct NewStreamError {
    export err: Error `json:"Err" xml:"Err,xdefault"`,
    export allow_transparent_retry: boolean `json:"AllowTransparentRetry" xml:"AllowTransparentRetry,xdefault"`,
}

export function (e: NewStreamError).error() -> string {
    return e.err.error()
}

// NewStream creates a stream and registers it into the transport as "active"
// streams.  All non-nil errors returned will be *NewStreamError.
export function (mutable t: &Http2Client).new_stream(mutable ctx: context::Context, mutable call_hdr: &CallHdr, handler: stats::Handler) -> (&ClientStream, Error) {
    ctx = peer::new_context(ctx, t.peer())
    if t.address.server_name != "" {
        let mutable new_call_hdr = *call_hdr
        new_call_hdr.host = t.address.server_name
        call_hdr = &new_call_hdr
    }
    if call_hdr.authority != "" {
        let (auth, ok) = try_as<credentials::AuthorityValidator>(t.auth_info)
        if not ok {
            return (nil, &NewStreamError { err: status::errorf(codes::UNAVAILABLE, "credentials type %q does not implement the AuthorityValidator interface, but authority override specified with CallAuthority call option", t.auth_info.auth_type()) })
        }
        {
            let err = auth.validate_authority(call_hdr.authority)
            if err != nil {
                return (nil, &NewStreamError { err: status::errorf(codes::UNAVAILABLE, "failed to validate authority %q : %v", call_hdr.authority, err) })
            }
        }
        let mutable new_call_hdr_1 = *call_hdr
        new_call_hdr_1.host = call_hdr.authority
        call_hdr = &new_call_hdr_1
    }
    let (header_fields, err_1) = t.create_header_fields(ctx, call_hdr)
    if err_1 != nil {
        return (nil, &NewStreamError { err: err_1, allow_transparent_retry: false })
    }
    let mutable s = t.new_stream_1(ctx, call_hdr, handler)
    let cleanup = function(err_2: Error) {
        if s.swap_state(STREAM_DONE) == STREAM_DONE {
            return
        }
        s.unprocessed_field.store(true)
        s.write_1(RecvMsg { err: err_2 })
        close(s.done_field)
        if atomic::compare_and_swap_uint32(&s.header_chan_closed, 0, 1) {
            close(s.header_chan)
        }
    }
    let mutable hdr = &ClientHeaders { hf: header_fields, init_stream: function(_: uint32) -> Error {
        t.mu.lock()
        if t.state == CLOSING {
            t.mu.unlock()
            cleanup(err_conn_closing)
            return err_conn_closing
        }
        if channelz::is_on() {
            t.channelz.socket_metrics.streams_started.add(1)
            t.channelz.socket_metrics.last_local_stream_created_timestamp.store(time::now().unix_nano())
        }
        if t.kp_dormant {
            t.kp_dormancy_cond.signal()
        }
        t.mu.unlock()
        return nil
    }, on_orphaned: cleanup, wq: &s.wq }
    let mutable first_try = true
    let mutable ch: Channel<struct {}> = nil
    let mutable transport_drain_required = false
    let check_for_stream_quota = function() -> boolean {
        if t.stream_quota <= 0 {
            if first_try {
                t.waiting_streams += 1
            }
            ch = t.streams_quota_available
            return false
        }
        if not first_try {
            t.waiting_streams -= 1
        }
        t.stream_quota -= 1
        t.mu.lock()
        if (t.state == DRAINING) or (t.active_streams == nil) {
            t.mu.unlock()
            return false
        }
        hdr.stream_id = t.next_id
        t.next_id += 2
        transport_drain_required = t.next_id > max_stream_id
        s.id = hdr.stream_id
        s.fc = InFlow { limit: (t.initial_window_size as uint32) }
        t.active_streams[s.id] = s
        t.mu.unlock()
        if (t.stream_quota > 0) and (t.waiting_streams > 0) {
            wait race {
                t.streams_quota_available.send(struct {} {}) => {
                }
                _ => {
                }
            }
        }
        return true
    }
    let mutable hdr_list_size_err: Error = nil
    let check_for_header_list_size = function() -> boolean {
        if t.max_send_header_list_size == nil {
            return true
        }
        let mutable sz: int64 = 0
        for f in hdr.hf {
            sz += (f.size() as int64)
            if sz > ((*t.max_send_header_list_size) as int64) {
                hdr_list_size_err = status::errorf(codes::INTERNAL, "header list size to send violates the maximum size (%d bytes) set by server", *t.max_send_header_list_size)
                return false
            }
        }
        if not envconfig::enable8_kb_default_header_list_size and (sz > (UPCOMING_DEFAULT_HEADER_LIST_SIZE as int64)) {
            t.logger.warningf("Header list size to send (%d bytes) is larger than the upcoming default limit (%d bytes). In release v1.82.0, GRPC_GO_EXPERIMENTAL_ENABLE_8KB_DEFAULT_HEADER_LIST_SIZE will be enabled by default, enforcing this limit.", sz, UPCOMING_DEFAULT_HEADER_LIST_SIZE)
        }
        return true
    }
    loop {
        let (success, err_3) = t.control_buf.execute_and_put(function() -> boolean {
            return check_for_header_list_size() and check_for_stream_quota()
        }, hdr)
        if err_3 != nil {
            return (nil, &NewStreamError { err: err_3, allow_transparent_retry: true })
        }
        if success {
            break
        }
        if hdr_list_size_err != nil {
            return (nil, &NewStreamError { err: hdr_list_size_err })
        }
        first_try = false
        wait race {
            ch.receive() => {
            }
            ctx.done().receive() => {
                return (nil, &NewStreamError { err: context_err(ctx.err()) })
            }
            t.go_away_field.receive() => {
                return (nil, &NewStreamError { err: err_stream_drain, allow_transparent_retry: true })
            }
            t.ctx.done().receive() => {
                return (nil, &NewStreamError { err: err_conn_closing, allow_transparent_retry: true })
            }
        }
    }
    if s.stats_handler != nil {
        let (mutable header, ok_1) = metadata::from_outgoing_context(ctx)
        if ok_1 {
            header.set("user-agent", t.user_agent)
        } else {
            header = metadata::pairs("user-agent", t.user_agent)
        }
        s.stats_handler.handle_rpc(s.ctx, &stats::OutHeader { client: true, full_method: call_hdr.method, remote_addr: t.remote_addr, local_addr: t.local_addr, compression: call_hdr.send_compress, header: header, authority: call_hdr.host })
    }
    if transport_drain_required {
        if t.logger.v(LOG_LEVEL) {
            t.logger.infof("Draining transport: t.nextID > MaxStreamID")
        }
        t.graceful_close()
    }
    return (s, nil)
}

function (mutable t: &Http2Client).close_stream(mutable s: &ClientStream, err: Error, rst: boolean, rst_code: http2::ErrCode, st: &status::Status, mdata: {string: [string]}, eos_received: boolean) {
    if s.swap_state(STREAM_DONE) == STREAM_DONE {
        s.done_field.receive()
        return
    }
    s.status_field = st
    if mdata.length() > 0 {
        s.trailer_field = mdata
    }
    if err != nil {
        s.write_1(RecvMsg { err: err })
    }
    if atomic::compare_and_swap_uint32(&s.header_chan_closed, 0, 1) {
        s.no_headers = true
        close(s.header_chan)
    }
    let cleanup = &CleanupStream { stream_id: s.id, on_write: function() {
        t.mu.lock()
        if t.active_streams != nil {
            t.active_streams.remove(s.id)
        }
        t.mu.unlock()
        if channelz::is_on() {
            if eos_received {
                t.channelz.socket_metrics.streams_succeeded.add(1)
            } else {
                t.channelz.socket_metrics.streams_failed.add(1)
            }
        }
    }, rst: rst, rst_code: rst_code }
    let add_back_stream_quota = function() -> boolean {
        t.stream_quota += 1
        if (t.stream_quota > 0) and (t.waiting_streams > 0) {
            wait race {
                t.streams_quota_available.send(struct {} {}) => {
                }
                _ => {
                }
            }
        }
        return true
    }
    t.control_buf.execute_and_put(add_back_stream_quota, cleanup)
    close(s.done_field)
}

// Close kicks off the shutdown process of the transport. This should be called
// only once on a transport. Once it is called, the transport should not be
// accessed anymore.
export function (mutable t: &Http2Client).close(mutable err: Error) {
    t.conn.set_write_deadline(time::now().add(time::SECOND * 10))
    t.conn.set_read_deadline(time::now().add(time::SECOND))
    t.mu.lock()
    if t.state == CLOSING {
        t.mu.unlock()
        return
    }
    if t.logger.v(LOG_LEVEL) {
        t.logger.infof("Closing: %v", err)
    }
    if t.state != DRAINING {
        t.on_close(GoAwayInfo { reason: GO_AWAY_INVALID, go_away_code: http2::ERR_CODE_NO, err: err })
    }
    t.state = CLOSING
    let streams = t.active_streams
    t.active_streams = nil
    if t.kp_dormant {
        t.kp_dormancy_cond.signal()
    }
    let go_away_debug_message = t.go_away_debug_message
    t.mu.unlock()
    t.control_buf.put(&GoAway { code: http2::ERR_CODE_NO, debug_data: ("client transport shutdown" as [byte]), close_conn: err })
    let timer = time::new_timer(go_away_loopy_writer_timeout)
    defer timer.stop()
    wait race {
        t.writer_done.receive() => {
        }
        timer.c.receive() => {
            t.logger.infof("Failed to write a GOAWAY frame as part of connection close after %s. Giving up and closing the transport.", go_away_loopy_writer_timeout)
        }
    }
    t.cancel()
    t.conn.close()
    t.reader_done.receive()
    if t.keepalive_enabled {
        t.keepalive_done.receive()
    }
    channelz::remove_entry(t.channelz.id)
    let mutable st: &status::Status = nil
    if go_away_debug_message.length() > 0 {
        st = status::newf(codes::UNAVAILABLE, "closing transport due to: %v, received prior goaway: %v", err, go_away_debug_message)
        err = st.err()
    } else {
        st = status::new(codes::UNAVAILABLE, err.error())
    }
    for (_, s) in streams {
        t.close_stream(s, err, false, http2::ERR_CODE_NO, st, nil, false)
    }
    if t.stats_handler != nil {
        t.stats_handler.handle_conn(t.ctx, &stats::ConnEnd { client: true })
    }
}

// GracefulClose sets the state to draining, which prevents new streams from
// being created and causes the transport to be closed when the last active
// stream is closed.  If there are no active streams, the transport is closed
// immediately.  This does nothing if the transport is already draining or
// closing.
export function (mutable t: &Http2Client).graceful_close() {
    t.mu.lock()
    if (t.state == DRAINING) or (t.state == CLOSING) {
        t.mu.unlock()
        return
    }
    if t.logger.v(LOG_LEVEL) {
        t.logger.infof("GracefulClose called")
    }
    t.on_close(GoAwayInfo { reason: GO_AWAY_INVALID, go_away_code: http2::ERR_CODE_NO })
    t.state = DRAINING
    let active = t.active_streams.length()
    t.mu.unlock()
    if active == 0 {
        t.close(connection_errorf(true, nil, "no active streams left to process while draining"))
        return
    }
    t.control_buf.put(&IncomingGoAway {})
}

// Write formats the data into HTTP2 data frame(s) and sends it out. The caller
// should proceed only if Write returns nil.
function (t: &Http2Client).write_1(s: &ClientStream, hdr: [byte], data: mem::BufferSlice, opts: &WriteOptions) -> Error {
    if opts.last {
        if not s.compare_and_swap_state(STREAM_ACTIVE, STREAM_WRITE_DONE) {
            return err_stream_done
        }
    } else if s.get_state() != STREAM_ACTIVE {
        return err_stream_done
    }
    let df = &DataFrame { stream_id: s.id, end_stream: opts.last, h: hdr, data: data }
    let data_len = data.len()
    if (hdr != nil) or (data_len != 0) {
        {
            let err = s.wq.get(((hdr.length() + data_len) as int32))
            if err != nil {
                return err
            }
        }
    }
    data.ref()
    {
        let err_1 = t.control_buf.put(df)
        if err_1 != nil {
            data.free()
            return err_1
        }
    }
    t.incr_msg_sent()
    return nil
}

function (t: &Http2Client).get_stream(f: http2::Frame) -> &ClientStream {
    t.mu.lock()
    let s = t.active_streams[f.header().stream_id]
    t.mu.unlock()
    return s
}

// adjustWindow sends out extra window update over the initial window size
// of stream if the application is requesting data larger in size than
// the window.
function (t: &Http2Client).adjust_window(s: &ClientStream, n: uint32) {
    {
        let w = s.fc.maybe_adjust(n)
        if w > 0 {
            t.control_buf.put(&OutgoingWindowUpdate { stream_id: s.id, increment: w })
        }
    }
}

// updateWindow adjusts the inbound quota for the stream.
// Window updates will be sent out when the cumulative quota
// exceeds the corresponding threshold.
function (t: &Http2Client).update_window(s: &ClientStream, n: uint32) {
    {
        let w = s.fc.on_read(n)
        if w > 0 {
            t.control_buf.put(&OutgoingWindowUpdate { stream_id: s.id, increment: w })
        }
    }
}

// updateFlowControl updates the incoming flow control windows
// for the transport and the stream based on the current bdp
// estimation.
function (mutable t: &Http2Client).update_flow_control(n: uint32) {
    let update_iws = function() -> boolean {
        t.initial_window_size = (n as int32)
        t.mu.lock()
        for (_, s) in t.active_streams {
            s.fc.new_limit(n)
        }
        t.mu.unlock()
        return true
    }
    t.control_buf.execute_and_put(update_iws, &OutgoingWindowUpdate { stream_id: 0, increment: t.fc.new_limit(n) })
    t.control_buf.put(&OutgoingSettings { ss: ([http2::Setting]) { http2::Setting { id: http2::SETTING_INITIAL_WINDOW_SIZE, val: n } } })
}

function (t: &Http2Client).handle_data(f: &ParsedDataFrame) {
    let size = f.header().length
    let mutable send_bdp_ping: boolean = false
    if t.bdp_est != nil {
        send_bdp_ping = t.bdp_est.add(size)
    }
    {
        let w = t.fc.on_data(size)
        if w > 0 {
            t.control_buf.put(&OutgoingWindowUpdate { stream_id: 0, increment: w })
        }
    }
    if send_bdp_ping {
        {
            let w_1 = t.fc.reset()
            if w_1 > 0 {
                t.control_buf.put(&OutgoingWindowUpdate { stream_id: 0, increment: w_1 })
            }
        }
        t.control_buf.put(bdp_ping)
    }
    let s = t.get_stream(f)
    if s == nil {
        return
    }
    if size > 0 {
        {
            let err = s.fc.on_data(size)
            if err != nil {
                t.close_stream(s, io::eof, true, http2::ERR_CODE_FLOW_CONTROL, status::new(codes::INTERNAL, err.error()), nil, false)
                return
            }
        }
    }
    if s.non_grpc_status != nil {
        let st = s.handle_non_grpc_data(f)
        if st != nil {
            t.close_stream(s, st.err(), true, http2::ERR_CODE_PROTOCOL, st, nil, true)
            return
        }
        {
            let w_2 = s.fc.on_read(size)
            if w_2 > 0 {
                t.control_buf.put(&OutgoingWindowUpdate { stream_id: s.id, increment: w_2 })
            }
        }
        return
    }
    if size > 0 {
        let data_len = f.data.len()
        if f.header().flags.has(http2::FLAG_DATA_PADDED) {
            {
                let w_3 = s.fc.on_read(size - (data_len as uint32))
                if w_3 > 0 {
                    t.control_buf.put(&OutgoingWindowUpdate { stream_id: s.id, increment: w_3 })
                }
            }
        }
        if data_len > 0 {
            f.data.ref()
            s.write_1(RecvMsg { buffer: f.data })
        }
    }
    if f.stream_ended() {
        let rst_stream = s.get_state() == STREAM_ACTIVE
        t.close_stream(s, io::eof, rst_stream, http2::ERR_CODE_NO, status::new(codes::INTERNAL, "server closed the stream without sending trailers"), nil, true)
    }
}

function (t: &Http2Client).handle_rst_stream(f: &http2::RSTStreamFrame) {
    let s = t.get_stream(f)
    if s == nil {
        return
    }
    if f.err_code == http2::ERR_CODE_REFUSED_STREAM {
        s.unprocessed_field.store(true)
    }
    let (mutable status_code, ok) = http2_err_conv_tab[f.err_code]
    if not ok {
        if t.logger.v(LOG_LEVEL) {
            t.logger.infof("Received a RST_STREAM frame with code %q, but found no mapped gRPC status", f.err_code)
        }
        status_code = codes::UNKNOWN
    }
    if status_code == codes::CANCELED {
        {
            let (d, ok_1) = s.ctx.deadline()
            if ok_1 and not d.after(time::now()) {
                status_code = codes::DEADLINE_EXCEEDED
            }
        }
    }
    let st = status::newf(status_code, "stream terminated by RST_STREAM with error code: %v", f.err_code)
    t.close_stream(s, st.err(), false, http2::ERR_CODE_NO, st, nil, false)
}

function (mutable t: &Http2Client).handle_settings(f: &http2::SettingsFrame, is_first: boolean) {
    if f.is_ack() {
        return
    }
    let mutable max_streams: &uint32 = nil
    let mutable ss: [http2::Setting] = nil
    let mutable update_funcs: [() -> unit] = nil
    f.foreach_setting(function(s: http2::Setting) -> Error {
        when s.id is {
            http2::SETTING_MAX_CONCURRENT_STREAMS => {
                max_streams = new(uint32)
                *max_streams = s.val
            }
            http2::SETTING_MAX_HEADER_LIST_SIZE => {
                update_funcs = update_funcs.appending(function() {
                    t.max_send_header_list_size = new(uint32)
                    *t.max_send_header_list_size = s.val
                })
            }
            _ => {
                ss = ss.appending(s)
            }
        }
        return nil
    })
    if is_first and (max_streams == nil) {
        max_streams = new(uint32)
        *max_streams = math::MAX_UINT32
    }
    let sf = &IncomingSettings { ss: ss }
    if max_streams != nil {
        let update_stream_quota = function() {
            let delta = ((*max_streams) as int64) - (t.max_concurrent_streams as int64)
            t.max_concurrent_streams = *max_streams
            t.stream_quota += delta
            if (delta > 0) and (t.waiting_streams > 0) {
                close(t.streams_quota_available)
                t.streams_quota_available = Channel<struct {}>::new(1)
            }
        }
        update_funcs = update_funcs.appending(update_stream_quota)
    }
    t.control_buf.execute_and_put(function() -> boolean {
        for f_1 in update_funcs {
            f_1()
        }
        return true
    }, sf)
}

function (t: &Http2Client).handle_ping(f: &http2::PingFrame) {
    if f.is_ack() {
        if t.bdp_est != nil {
            t.bdp_est.calculate(f.data)
        }
        return
    }
    let ping_ack = &Ping { ack: true }
    ping_ack.data[..].copy_from(f.data[..])
    t.control_buf.put(ping_ack)
}

function (mutable t: &Http2Client).handle_go_away(f: &http2::GoAwayFrame) -> Error {
    t.mu.lock()
    if t.state == CLOSING {
        t.mu.unlock()
        return nil
    }
    if (f.err_code == http2::ERR_CODE_ENHANCE_YOUR_CALM) and ((f.debug_data() as string) == "too_many_pings") {
        logger.errorf("Client received GoAway with error code ENHANCE_YOUR_CALM and debug data equal to ASCII \"too_many_pings\".")
    }
    let id = f.last_stream_id
    if (id > 0) and ((id % 2) == 0) {
        t.mu.unlock()
        return connection_errorf(true, nil, "received goaway with non-zero even-numbered stream id: %v", id)
    }
    wait race {
        t.go_away_field.receive() => {
            if id > t.prev_go_away_id {
                t.mu.unlock()
                return connection_errorf(true, nil, "received goaway with stream id: %v, which exceeds stream id of previous goaway: %v", id, t.prev_go_away_id)
            }
        }
        _ => {
            t.set_go_away_reason(f)
            close(t.go_away_field)
            defer t.control_buf.put(&IncomingGoAway {})
            if t.state != DRAINING {
                t.on_close(GoAwayInfo { reason: t.go_away_reason, go_away_code: t.go_away_code })
                t.state = DRAINING
            }
        }
    }
    let mutable upper_limit = t.prev_go_away_id
    if upper_limit == 0 {
        upper_limit = math::MAX_UINT32
    }
    t.prev_go_away_id = id
    if t.active_streams.length() == 0 {
        t.mu.unlock()
        return connection_errorf(true, nil, "received goaway and there are no active streams")
    }
    let mutable streams_to_close = ([&ClientStream])::with_length(0)
    for (stream_id, stream) in t.active_streams {
        if (stream_id > id) and (stream_id <= upper_limit) {
            stream.unprocessed_field.store(true)
            streams_to_close = streams_to_close.appending(stream)
        }
    }
    t.mu.unlock()
    for stream_1 in streams_to_close {
        t.close_stream(stream_1, err_stream_drain, false, http2::ERR_CODE_NO, status_go_away, nil, false)
    }
    return nil
}

// setGoAwayReason sets the value of t.goAwayReason based
// on the GoAway frame received.
// It expects a lock on transport's mutex to be held by
// the caller.
function (mutable t: &Http2Client).set_go_away_reason(f: &http2::GoAwayFrame) {
    t.go_away_reason = GO_AWAY_NO_REASON
    if f.err_code == http2::ERR_CODE_ENHANCE_YOUR_CALM {
        if (f.debug_data() as string) == "too_many_pings" {
            t.go_away_reason = GO_AWAY_TOO_MANY_PINGS
        }
    }
    if f.debug_data().length() == 0 {
        t.go_away_debug_message = fmt::sprintf("code: %s", f.err_code)
    } else {
        t.go_away_debug_message = fmt::sprintf("code: %s, debug data: %q", f.err_code, (f.debug_data() as string))
    }
    t.go_away_code = f.err_code
}

export function (t: &Http2Client).get_go_away_reason() -> (GoAwayReason, string) {
    t.mu.lock()
    defer t.mu.unlock()
    return (t.go_away_reason, t.go_away_debug_message)
}

function (t: &Http2Client).handle_window_update(f: &http2::WindowUpdateFrame) {
    t.control_buf.put(&IncomingWindowUpdate { stream_id: f.header().stream_id, increment: f.increment })
}

// operateHeaders takes action on the decoded headers.
function (t: &Http2Client).operate_headers(frame: &http2::MetaHeadersFrame) {
    let mutable s = t.get_stream(frame)
    if s == nil {
        return
    }
    let end_stream = frame.stream_ended()
    s.bytes_received_field.store(true)
    let initial_header = atomic::load_uint32(&s.header_chan_closed) == 0
    if not initial_header and not end_stream {
        let st = status::new(codes::INTERNAL, "a HEADERS frame cannot appear in the middle of a stream")
        t.close_stream(s, st.err(), true, http2::ERR_CODE_PROTOCOL, st, nil, false)
        return
    }
    if frame.truncated {
        let se = status::new(codes::INTERNAL, "peer header list size exceeded limit")
        t.close_stream(s, se.err(), true, http2::ERR_CODE_FRAME_SIZE, se, nil, end_stream)
        return
    }
    if s.non_grpc_status != nil {
        if end_stream {
            let st_1 = s.finalize_non_grpc_status()
            t.close_stream(s, st_1.err(), true, http2::ERR_CODE_PROTOCOL, st_1, nil, true)
        }
        return
    }
    // If a gRPC Response-Headers has already been received, then it means
    // that the peer is speaking gRPC and we are in gRPC mode.
    let mutable is_grpc = not initial_header
    let mutable mdata = ({string: [string]})::new()
    let mutable content_type_err = "malformed header: missing HTTP content-type"
    let mutable grpc_message: string = ""
    let mutable recv_compress: string = ""
    let mutable http_status_err: string = ""
    // the code from the grpc-status header, if present
    let mutable grpc_status_code = codes::UNKNOWN
    // headerError is set if an error is encountered while parsing the headers
    let mutable header_error: string = ""
    let mutable http_status: string = ""
    for hf in frame.fields {
        when hf.name is {
            "content-type" => {
                {
                    let (_, valid_content_type) = grpcutil::content_subtype(hf.value)
                    if not valid_content_type {
                        content_type_err = fmt::sprintf("transport: received unexpected content-type %q", hf.value)
                        break
                    }
                }
                content_type_err = ""
                mdata[hf.name] = mdata[hf.name].appending(hf.value)
                is_grpc = true
            }
            "grpc-encoding" => {
                recv_compress = hf.value
            }
            "grpc-status" => {
                let (code, err) = strconv::parse_int(hf.value, 10, 32)
                if err != nil {
                    let se_1 = status::new(codes::UNKNOWN, fmt::sprintf("transport: malformed grpc-status: %v", err))
                    t.close_stream(s, se_1.err(), true, http2::ERR_CODE_PROTOCOL, se_1, nil, end_stream)
                    return
                }
                grpc_status_code = ((code as uint32) as codes::Code)
            }
            "grpc-message" => {
                grpc_message = decode_grpc_message(hf.value)
            }
            ":status" => {
                http_status = hf.value
            }
            _ => {
                if is_reserved_header(hf.name) and not is_whitelisted_header(hf.name) {
                    break
                }
                let (v, err_1) = decode_metadata_header(hf.name, hf.value)
                if err_1 != nil {
                    header_error = fmt::sprintf("transport: malformed %s: %v", hf.name, err_1)
                    logger.warningf("Failed to decode metadata header (%q, %q): %v", hf.name, hf.value, err_1)
                    break
                }
                mdata[hf.name] = mdata[hf.name].appending(v)
            }
        }
    }
    if not is_grpc {
        let mutable grpc_error_code = codes::INTERNAL
        if http_status == "" {
            http_status_err = "malformed header: missing HTTP status"
        } else {
            let (status_code, err_2) = strconv::atoi(http_status)
            if err_2 != nil {
                let se_2 = status::new(grpc_error_code, fmt::sprintf("transport: malformed http-status: %v", err_2))
                t.close_stream(s, se_2.err(), true, http2::ERR_CODE_PROTOCOL, se_2, nil, end_stream)
                return
            }
            if (status_code >= 100) and (status_code < 200) {
                if end_stream {
                    let se_3 = status::new(codes::INTERNAL, fmt::sprintf("protocol error: informational header with status code %d must not have END_STREAM set", status_code))
                    t.close_stream(s, se_3.err(), true, http2::ERR_CODE_PROTOCOL, se_3, nil, end_stream)
                }
                return
            }
            http_status_err = fmt::sprintf("unexpected HTTP status code received from server: %d (%s)", status_code, http::status_text(status_code))
            let mutable ok: boolean = false
            (grpc_error_code, ok) = http_status_conv_tab[status_code]
            if not ok {
                grpc_error_code = codes::UNKNOWN
            }
        }
        let mutable errs: [string] = nil
        if http_status_err != "" {
            errs = errs.appending(http_status_err)
        }
        if content_type_err != "" {
            errs = errs.appending(content_type_err)
        }
        let se_4 = status::new(grpc_error_code, strings::join(errs, "; "))
        if end_stream {
            t.close_stream(s, se_4.err(), true, http2::ERR_CODE_PROTOCOL, se_4, nil, true)
            return
        }
        s.start_non_grpc_data_collection(se_4)
        return
    }
    if header_error != "" {
        let se_5 = status::new(codes::INTERNAL, header_error)
        t.close_stream(s, se_5.err(), true, http2::ERR_CODE_PROTOCOL, se_5, nil, end_stream)
        return
    }
    if not end_stream {
        if atomic::compare_and_swap_uint32(&s.header_chan_closed, 0, 1) {
            s.header_valid = true
            s.Stream.recv_compress = recv_compress
            if mdata.length() > 0 {
                s.header_field = mdata
            }
            close(s.header_chan)
        }
    }
    if s.stats_handler != nil {
        if not end_stream {
            s.stats_handler.handle_rpc(s.ctx, &stats::InHeader { client: true, wire_length: (frame.header().length as integer), header: (mdata as metadata::MD).copy(), compression: s.Stream.recv_compress })
        } else {
            s.stats_handler.handle_rpc(s.ctx, &stats::InTrailer { client: true, wire_length: (frame.header().length as integer), trailer: (mdata as metadata::MD).copy() })
        }
    }
    if not end_stream {
        return
    }
    let status_1 = istatus::new_with_proto(grpc_status_code, grpc_message, mdata[grpc_status_details_bin_header])
    let rst_stream = s.get_state() == STREAM_ACTIVE
    t.close_stream(s, io::eof, rst_stream, http2::ERR_CODE_NO, status_1, mdata, true)
}

// readServerPreface reads and handles the initial settings frame from the
// server.
function (t: &Http2Client).read_server_preface() -> Error {
    let (frame, err) = t.framer.fr.read_frame()
    if err != nil {
        return connection_errorf(true, err, "error reading server preface: %v", err)
    }
    let (sf, ok) = try_as<&http2::SettingsFrame>(frame)
    if not ok {
        return connection_errorf(true, nil, "initial http2 frame from server is not a settings frame: %T", frame)
    }
    t.handle_settings(sf, true)
    return nil
}

// reader verifies the server preface and reads all subsequent data from
// network connection.  If the server preface is not read successfully, an
// error is pushed to errCh; otherwise errCh is closed with no error.
function (t: &Http2Client).reader(mutable err_ch: Channel<Error>) {
    let mutable err_close: Error = nil
    defer function() {
        close(t.reader_done)
        if err_close != nil {
            t.close(err_close)
        }
    }()
    {
        let err = t.read_server_preface()
        if err != nil {
            err_ch.send(err)
            return
        }
    }
    close(err_ch)
    if t.keepalive_enabled {
        atomic::store_int64(&t.last_read, time::now().unix_nano())
    }
    loop {
        {
            let err_1 = t.control_buf.throttle_with_timeout(t.throttle_timeout)
            if err_1 != nil {
                t.logger.warningf("Closing connection since the server is not reading: %v", err_1)
                err_close = connection_errorf(true, err_1, "closing connection since the server is not reading: %v", err_1)
                return
            }
        }
        let (frame, err_2) = t.framer.read_frame()
        if t.keepalive_enabled {
            atomic::store_int64(&t.last_read, time::now().unix_nano())
        }
        if err_2 != nil {
            {
                let (se, ok) = try_as<http2::StreamError>(err_2)
                if ok {
                    t.mu.lock()
                    let s = t.active_streams[se.stream_id]
                    t.mu.unlock()
                    if s != nil {
                        let code = http2_err_conv_tab[se.code]
                        let error_detail = t.framer.error_detail()
                        let mutable msg: string = ""
                        if error_detail != nil {
                            msg = error_detail.error()
                        } else {
                            msg = "received invalid frame"
                        }
                        t.close_stream(s, status::error_val(code, msg), true, http2::ERR_CODE_PROTOCOL, status::new(code, msg), nil, false)
                    }
                    continue
                }
            }
            err_close = connection_errorf(true, err_2, "error reading from server: %v", err_2)
            return
        }
        when frame is {
            &http2::MetaHeadersFrame as frame_1 => {
                t.operate_headers(frame_1)
            }
            &ParsedDataFrame as frame_1 => {
                t.handle_data(frame_1)
                frame_1.data.free()
            }
            &http2::RSTStreamFrame as frame_1 => {
                t.handle_rst_stream(frame_1)
            }
            &http2::SettingsFrame as frame_1 => {
                t.handle_settings(frame_1, false)
            }
            &http2::PingFrame as frame_1 => {
                t.handle_ping(frame_1)
            }
            &http2::GoAwayFrame as frame_1 => {
                err_close = t.handle_go_away(frame_1)
            }
            &http2::WindowUpdateFrame as frame_1 => {
                t.handle_window_update(frame_1)
            }
            _ => {
                let frame_1 = frame
                if logger.v(LOG_LEVEL) {
                    logger.errorf("transport: http2Client.reader got unhandled frame type %v.", frame_1)
                }
            }
        }
    }
}

// keepalive running in a separate goroutine makes sure the connection is alive by sending pings.
function (mutable t: &Http2Client).keepalive() {
    let mutable err: Error = nil
    defer function() {
        close(t.keepalive_done)
        if err != nil {
            t.close(err)
        }
    }()
    let p = &Ping { data: ([byte; 8])::zero() }
    let mutable outstanding_ping = false
    let mutable timeout_left = (0 as time::Duration)
    let mutable prev_nano = time::now().unix_nano()
    let timer = time::new_timer(t.kp.time)
    loop {
        wait race {
            timer.c.receive() => {
                let last_read = atomic::load_int64(&t.last_read)
                if last_read > prev_nano {
                    outstanding_ping = false
                    timer.reset(((last_read as time::Duration) + t.kp.time) - (time::now().unix_nano() as time::Duration))
                    prev_nano = last_read
                    continue
                }
                if outstanding_ping and (timeout_left <= 0) {
                    err = connection_errorf(true, nil, "keepalive ping failed to receive ACK within timeout")
                    return
                }
                t.mu.lock()
                if t.state == CLOSING {
                    t.mu.unlock()
                    return
                }
                if (t.active_streams.length() < 1) and not t.kp.permit_without_stream {
                    outstanding_ping = false
                    t.kp_dormant = true
                    t.kp_dormancy_cond.wait()
                }
                t.kp_dormant = false
                t.mu.unlock()
                if not outstanding_ping {
                    if channelz::is_on() {
                        t.channelz.socket_metrics.keep_alives_sent.add(1)
                    }
                    t.control_buf.put(p)
                    timeout_left = t.kp.timeout
                    outstanding_ping = true
                }
                let sleep_duration = min(t.kp.time, timeout_left)
                timeout_left -= sleep_duration
                timer.reset(sleep_duration)
            }
            t.ctx.done().receive() => {
                if not timer.stop() {
                    timer.c.receive()
                }
                return
            }
        }
    }
}

export function (t: &Http2Client).error() -> Channel<struct {}> {
    return t.ctx.done()
}

export function (t: &Http2Client).go_away() -> Channel<struct {}> {
    return t.go_away_field
}

function (t: &Http2Client).socket_metrics() -> &channelz::EphemeralSocketMetrics {
    return &channelz::EphemeralSocketMetrics { local_flow_control_window: (t.fc.get_size() as int64), remote_flow_control_window: t.get_out_flow_window() }
}

function (t: &Http2Client).incr_msg_sent() {
    if channelz::is_on() {
        t.channelz.socket_metrics.messages_sent.add(1)
        t.channelz.socket_metrics.last_message_sent_timestamp.store(time::now().unix_nano())
    }
}

function (t: &Http2Client).incr_msg_recv() {
    if channelz::is_on() {
        t.channelz.socket_metrics.messages_received.add(1)
        t.channelz.socket_metrics.last_message_received_timestamp.store(time::now().unix_nano())
    }
}

function (t: &Http2Client).get_out_flow_window() -> int64 {
    let resp = Channel<uint32>::new(1)
    let timer = time::new_timer(time::SECOND)
    defer timer.stop()
    t.control_buf.put(&OutFlowControlSizeRequest { resp: resp })
    wait race {
        let sz = resp.receive() => {
            return (sz as int64)
        }
        t.ctx_done.receive() => {
            return -1
        }
        timer.c.receive() => {
            return -2
        }
    }
}

function (t: &Http2Client).state_for_testing() -> TransportState {
    t.mu.lock()
    defer t.mu.unlock()
    return t.state
}
