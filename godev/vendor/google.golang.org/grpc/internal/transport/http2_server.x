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
import context
import errors
import fmt
import io
import math
import math.rand.v2 as rand
import net
import net.http
import strconv
import sync
import sync.atomic
import time
import "golang.org/x/net/http2"
import "golang.org/x/net/http2/hpack"
import "google.golang.org/protobuf/proto"
import "google.golang.org/grpc/internal"
import "google.golang.org/grpc/internal/envconfig"
import "google.golang.org/grpc/internal/grpclog"
import "google.golang.org/grpc/internal/grpcutil"
import "google.golang.org/grpc/internal/pretty"
import "google.golang.org/grpc/internal/status" as istatus
import "google.golang.org/grpc/internal/syscall"
import "google.golang.org/grpc/internal/transport/internal" as transportinternal
import "google.golang.org/grpc/mem"
import "google.golang.org/grpc/codes"
import "google.golang.org/grpc/credentials"
import "google.golang.org/grpc/internal/channelz"
import "google.golang.org/grpc/internal/grpcsync"
import "google.golang.org/grpc/keepalive"
import "google.golang.org/grpc/metadata"
import "google.golang.org/grpc/peer"
import "google.golang.org/grpc/stats"
import "google.golang.org/grpc/status"
import "google.golang.org/grpc/tap"

// ErrIllegalHeaderWrite indicates that setting header is illegal because of
// the stream's state.
export let err_illegal_header_write = status::error_val(codes::INTERNAL, "transport: SendHeader called multiple times")
// ErrHeaderListSizeLimitViolation indicates that the header list size is larger
// than the limit set by peer.
export let err_header_list_size_limit_violation = status::error_val(codes::INTERNAL, "transport: trying to send header list size larger than the limit set by peer")

// serverConnectionCounter counts the number of connections a server has seen
// (equal to the number of http2Servers created). Must be accessed atomically.
let mutable server_connection_counter: uint64

// http2Server implements the ServerTransport interface with HTTP2.
struct Http2Server {
    last_read: int64,
    done: Channel<struct {}>,
    conn: net::Conn,
    loopy: &LoopyWriter,
    reader_done: Channel<struct {}>,
    loopy_writer_done: Channel<struct {}>,
    peer_field: peer::Peer,
    in_tap_handle: tap::ServerInHandle,
    framer: &Framer,
    max_streams: uint32,
    control_buf: &ControlBuffer,
    fc: &TrInFlow,
    stats: stats::Handler,
    kp: keepalive::ServerParameters,
    kep: keepalive::EnforcementPolicy,
    last_ping_at: time::Time,
    ping_strikes: uint8,
    reset_ping_strikes: uint32,
    initial_window_size: int32,
    bdp_est: &BdpEstimator,
    max_send_header_list_size: &uint32,
    mu: sync::Mutex,
    drain_event: &grpcsync::Event,
    state: TransportState,
    active_streams: {uint32: &ServerStream},
    idle: time::Time,
    channelz: &channelz::Socket,
    buffer_pool: mem::BufferPool,
    connection_id: uint64,
    max_stream_mu: sync::Mutex,
    max_stream_id: uint32,
    logger: &grpclog::PrefixLogger,
    set_reset_ping_strikes: () -> unit,
}

// NewServerTransport creates a http2 transport with conn and configuration
// options from config.
//
// It returns a non-nil transport and a nil error on success. On failure, it
// returns a nil transport and a non-nil error. For a special case where the
// underlying conn gets closed before the client preface could be read, it
// returns a nil transport and a nil error.
export function new_server_transport(mutable conn: net::Conn, config: &ServerConfig) -> (ServerTransport, Error) {
    let mutable result_0: ServerTransport = nil
    let mutable err: Error = nil
    function() {
        let mutable auth_info: credentials::AuthInfo = nil
        let raw_conn = conn
        if config.credentials != nil {
            let mutable err_1: Error = nil
            (conn, auth_info, err_1) = config.credentials.server_handshake(raw_conn)
            if err_1 != nil {
                if (err_1 == credentials::err_conn_dispatched) or (err_1 == io::eof) {
                    (result_0, err) = (nil, err_1)
                    return
                }
                (result_0, err) = (nil, connection_errorf(false, err_1, "ServerHandshake(%q) failed: %v", raw_conn.remote_addr(), err_1))
                return
            }
        }
        let write_buf_size = config.write_buffer_size
        let read_buf_size = config.read_buffer_size
        let mutable max_header_list_size = DEFAULT_SERVER_MAX_HEADER_LIST_SIZE
        if envconfig::enable8_kb_default_header_list_size {
            max_header_list_size = UPCOMING_DEFAULT_HEADER_LIST_SIZE
        }
        if config.max_header_list_size != nil {
            max_header_list_size = *config.max_header_list_size
        }
        let framer = new_framer(conn, write_buf_size, read_buf_size, config.shared_write_buffer, max_header_list_size, config.buffer_pool)
        let mutable isettings = ([http2::Setting]) { http2::Setting { id: http2::SETTING_MAX_FRAME_SIZE, val: HTTP2_MAX_FRAME_LEN } }
        if config.max_streams != math::MAX_UINT32 {
            isettings = isettings.appending(http2::Setting { id: http2::SETTING_MAX_CONCURRENT_STREAMS, val: config.max_streams })
        }
        let mutable iwz = (INITIAL_WINDOW_SIZE as int32)
        if config.initial_window_size >= DEFAULT_WINDOW_SIZE {
            iwz = config.initial_window_size
        }
        let mutable icwz = (INITIAL_WINDOW_SIZE as int32)
        if config.initial_conn_window_size >= DEFAULT_WINDOW_SIZE {
            icwz = config.initial_conn_window_size
        }
        if iwz != DEFAULT_WINDOW_SIZE {
            isettings = isettings.appending(http2::Setting { id: http2::SETTING_INITIAL_WINDOW_SIZE, val: (iwz as uint32) })
        }
        if config.max_header_list_size != nil {
            isettings = isettings.appending(http2::Setting { id: http2::SETTING_MAX_HEADER_LIST_SIZE, val: *config.max_header_list_size })
        }
        if config.header_table_size != nil {
            isettings = isettings.appending(http2::Setting { id: http2::SETTING_HEADER_TABLE_SIZE, val: *config.header_table_size })
        }
        {
            let mutable err_2 = framer.fr.write_settings(isettings...)
            if err_2 != nil {
                (result_0, err) = (nil, connection_errorf(false, err_2, "transport: %v", err_2))
                return
            }
        }
        {
            let delta = ((icwz - DEFAULT_WINDOW_SIZE) as uint32)
            if delta > 0 {
                {
                    let mutable err_3 = framer.fr.write_window_update(0, delta)
                    if err_3 != nil {
                        (result_0, err) = (nil, connection_errorf(false, err_3, "transport: %v", err_3))
                        return
                    }
                }
            }
        }
        let mutable kp = config.keepalive_params
        if kp.max_connection_idle == 0 {
            kp.max_connection_idle = DEFAULT_MAX_CONNECTION_IDLE
        }
        if kp.max_connection_age == 0 {
            kp.max_connection_age = DEFAULT_MAX_CONNECTION_AGE
        }
        kp.max_connection_age += get_jitter(kp.max_connection_age)
        if kp.max_connection_age_grace == 0 {
            kp.max_connection_age_grace = DEFAULT_MAX_CONNECTION_AGE_GRACE
        }
        if kp.time == 0 {
            kp.time = DEFAULT_SERVER_KEEPALIVE_TIME
        }
        if kp.timeout == 0 {
            kp.timeout = DEFAULT_SERVER_KEEPALIVE_TIMEOUT
        }
        if kp.time != INFINITY {
            {
                err = syscall::set_tcp_user_timeout(raw_conn, kp.timeout)
                if err != nil {
                    (result_0, err) = (nil, connection_errorf(false, err, "transport: failed to set TCP_USER_TIMEOUT: %v", err))
                    return
                }
            }
        }
        let mutable kep = config.keepalive_policy
        if kep.min_time == 0 {
            kep.min_time = DEFAULT_KEEPALIVE_POLICY_MIN_TIME
        }
        let done = Channel<struct {}>::new()
        let peer_1 = peer::Peer { addr: conn.remote_addr(), local_addr: conn.local_addr(), auth_info: auth_info }
        let mutable t = &Http2Server { done: done, conn: conn, peer_field: peer_1, framer: framer, reader_done: Channel<struct {}>::new(), loopy_writer_done: Channel<struct {}>::new(), max_streams: config.max_streams, in_tap_handle: config.in_tap_handle, fc: &TrInFlow { limit: (icwz as uint32) }, state: REACHABLE, active_streams: ({uint32: &ServerStream})::new(), stats: config.stats_handler, kp: kp, idle: time::now(), kep: kep, initial_window_size: iwz, buffer_pool: config.buffer_pool }
        t.set_reset_ping_strikes = function() {
            atomic::store_uint32(&t.reset_ping_strikes, 1)
        }
        let mutable cz_security: credentials::ChannelzSecurityValue = nil
        {
            let (au, ok) = try_as<credentials::ChannelzSecurityInfo>(auth_info)
            if ok {
                cz_security = au.get_security_value()
            }
        }
        t.channelz = channelz::register_socket(&channelz::Socket { socket_type: channelz::SOCKET_TYPE_NORMAL, parent: config.channelz_parent, socket_metrics: channelz::SocketMetrics {}, ephemeral_metrics: t.socket_metrics, local_addr: t.peer_field.local_addr, remote_addr: t.peer_field.addr, socket_options: channelz::get_socket_option(t.conn), security: cz_security })
        t.logger = prefix_logger_for_server_transport(t)
        t.control_buf = new_control_buffer(t.done, SERVER_SIDE)
        if not config.static_window_size {
            t.bdp_est = &BdpEstimator { bdp: INITIAL_WINDOW_SIZE, update_flow_control: t.update_flow_control }
        }
        t.connection_id = atomic::add_uint64(&server_connection_counter, 1)
        t.framer.writer.flush()
        defer function() {
            if err != nil {
                t.close(err)
            }
        }()
        let preface = ([byte])::with_length(client_preface.length())
        {
            let (_, mutable err_4) = io::read_full(t.conn, preface)
            if err_4 != nil {
                if err_4 == io::eof {
                    (result_0, err) = (nil, io::eof)
                    return
                }
                (result_0, err) = (nil, connection_errorf(false, err_4, "transport: http2Server.HandleStreams failed to receive the preface from client: %v", err_4))
                return
            }
        }
        if not bytes::equal(preface, client_preface) {
            (result_0, err) = (nil, connection_errorf(false, nil, "transport: http2Server.HandleStreams received bogus greeting from client: %q", preface))
            return
        }
        let (frame, _tmp) = t.framer.fr.read_frame()
        err = _tmp
        if (err == io::eof) or (err == io::err_unexpected_eof) {
            (result_0, err) = (nil, err)
            return
        }
        if err != nil {
            (result_0, err) = (nil, connection_errorf(false, err, "transport: http2Server.HandleStreams failed to read initial settings frame: %v", err))
            return
        }
        atomic::store_int64(&t.last_read, time::now().unix_nano())
        let (sf, ok_1) = try_as<&http2::SettingsFrame>(frame)
        if not ok_1 {
            (result_0, err) = (nil, connection_errorf(false, nil, "transport: http2Server.HandleStreams saw invalid preface type %T from client", frame))
            return
        }
        t.handle_settings(sf)
        concurrently { function() {
            t.loopy = new_loopy_writer(SERVER_SIDE, t.framer, t.control_buf, t.bdp_est, t.conn, t.logger, t.outgoing_go_away_handler, t.buffer_pool)
            let err_5 = t.loopy.run()
            close(t.loopy_writer_done)
            if not is_io_error(err_5) {
                let timer = time::new_timer(time::SECOND)
                defer timer.stop()
                wait race {
                    t.reader_done.receive() => {
                    }
                    timer.c.receive() => {
                    }
                }
                t.conn.close()
            }
        }() }
        concurrently { t.keepalive() }
        (result_0, err) = (t, nil)
        return
    }()
    return (result_0, err)
}

// operateHeaders takes action on the decoded headers. Returns an error if fatal
// error encountered and transport needs to close, otherwise returns nil.
function (mutable t: &Http2Server).operate_headers(ctx: context::Context, frame: &http2::MetaHeadersFrame, handle: (&ServerStream) -> unit) -> Error {
    t.max_stream_mu.lock()
    defer t.max_stream_mu.unlock()
    let stream_id = frame.header().stream_id
    if ((stream_id % 2) != 1) or (stream_id <= t.max_stream_id) {
        return fmt::errorf("received an illegal stream id: %v. headers frame: %+v", stream_id, frame)
    }
    t.max_stream_id = stream_id
    if frame.truncated {
        t.control_buf.put(&CleanupStream { stream_id: stream_id, rst: true, rst_code: http2::ERR_CODE_FRAME_SIZE, on_write: function() {
        } })
        return nil
    }
    let mutable s = &ServerStream { Stream: Stream { id: stream_id, fc: InFlow { limit: (t.initial_window_size as uint32) } }, st: t, header_wire_length_field: (frame.header().length as integer) }
    s.Stream.buf.init(t.buffer_pool)
    // if false, content-type was missing or invalid
    let mutable is_grpc = false
    let mutable content_type = ""
    let mutable mdata = make(metadata::MD, frame.fields.length())
    let mutable http_method: string = ""
    // these are set if an error is encountered while parsing the headers
    let mutable protocol_error: boolean = false
    let mutable header_error: &status::Status = nil
    let mutable timeout_set: boolean = false
    let mutable timeout: time::Duration = 0
    for hf in frame.fields {
        when hf.name is {
            "content-type" => {
                let (content_subtype, valid_content_type) = grpcutil::content_subtype(hf.value)
                if not valid_content_type {
                    content_type = hf.value
                    break
                }
                mdata[hf.name] = mdata[hf.name].appending(hf.value)
                s.Stream.content_subtype = content_subtype
                is_grpc = true
            }
            "grpc-accept-encoding" => {
                mdata[hf.name] = mdata[hf.name].appending(hf.value)
                if hf.value == "" {
                    continue
                }
                let mutable compressors = hf.value
                if s.client_advertised_compressors_field != "" {
                    compressors = s.client_advertised_compressors_field + "," + compressors
                }
                s.client_advertised_compressors_field = compressors
            }
            "grpc-encoding" => {
                s.Stream.recv_compress = hf.value
            }
            ":method" => {
                http_method = hf.value
            }
            ":path" => {
                s.method_field = hf.value
            }
            "grpc-timeout" => {
                timeout_set = true
                let mutable err: Error = nil
                {
                    (timeout, err) = decode_timeout(hf.value)
                    if err != nil {
                        header_error = status::newf(codes::INTERNAL, "malformed grpc-timeout: %v", err)
                    }
                }
            }
            "connection" => {
                if t.logger.v(LOG_LEVEL) {
                    t.logger.infof("Received a HEADERS frame with a :connection header which makes the request malformed, as per the HTTP/2 spec")
                }
                protocol_error = true
            }
            _ => {
                if is_reserved_header(hf.name) and not is_whitelisted_header(hf.name) {
                    break
                }
                let (v, mutable err_1) = decode_metadata_header(hf.name, hf.value)
                if err_1 != nil {
                    header_error = status::newf(codes::INTERNAL, "malformed binary metadata %q in header %q: %v", hf.value, hf.name, err_1)
                    t.logger.warningf("Failed to decode metadata header (%q, %q): %v", hf.name, hf.value, err_1)
                    break
                }
                mdata[hf.name] = mdata[hf.name].appending(v)
            }
        }
    }
    if (mdata[":authority"].length() > 1) or (mdata["host"].length() > 1) {
        let err_msg = fmt::sprintf("num values of :authority: %v, num values of host: %v, both must only have 1 value as per HTTP/2 spec", mdata[":authority"].length(), mdata["host"].length())
        if t.logger.v(LOG_LEVEL) {
            t.logger.infof("Aborting the stream early: %v", err_msg)
        }
        t.write_early_abort(stream_id, s.Stream.content_subtype, status::new(codes::INTERNAL, err_msg), http::STATUS_BAD_REQUEST, not frame.stream_ended())
        return nil
    }
    if protocol_error {
        t.control_buf.put(&CleanupStream { stream_id: stream_id, rst: true, rst_code: http2::ERR_CODE_PROTOCOL, on_write: function() {
        } })
        return nil
    }
    if not is_grpc {
        t.write_early_abort(stream_id, s.Stream.content_subtype, status::newf(codes::INVALID_ARGUMENT, "invalid gRPC request content-type %q", content_type), http::STATUS_UNSUPPORTED_MEDIA_TYPE, not frame.stream_ended())
        return nil
    }
    if header_error != nil {
        t.write_early_abort(stream_id, s.Stream.content_subtype, header_error, http::STATUS_BAD_REQUEST, not frame.stream_ended())
        return nil
    }
    if mdata[":authority"].length() == 0 {
        {
            let (host, ok) = mdata["host"]
            if ok {
                mdata[":authority"] = host
                mdata.remove("host")
            }
        }
    } else {
        mdata.remove("host")
    }
    if mdata[":authority"].length() == 0 {
        t.write_early_abort(stream_id, s.Stream.content_subtype, status::new(codes::INTERNAL, "no host or :authority header present"), http::STATUS_BAD_REQUEST, not frame.stream_ended())
        return nil
    }
    if frame.stream_ended() {
        s.state = STREAM_READ_DONE
        s.write_1(RecvMsg { err: io::eof })
    }
    if timeout_set {
        (s.ctx, s.cancel) = context::with_timeout(ctx, timeout)
    } else {
        (s.ctx, s.cancel) = context::with_cancel(ctx)
    }
    if mdata.length() > 0 {
        s.ctx = metadata::new_incoming_context(s.ctx, mdata)
    }
    t.mu.lock()
    if t.state != REACHABLE {
        t.mu.unlock()
        s.cancel()
        return nil
    }
    if (t.active_streams.length() as uint32) >= t.max_streams {
        t.mu.unlock()
        t.control_buf.put(&CleanupStream { stream_id: stream_id, rst: true, rst_code: http2::ERR_CODE_REFUSED_STREAM, on_write: function() {
        } })
        s.cancel()
        return nil
    }
    if http_method != http::METHOD_POST {
        t.mu.unlock()
        let err_msg_1 = fmt::sprintf("Received a HEADERS frame with :method %q which should be POST", http_method)
        if t.logger.v(LOG_LEVEL) {
            t.logger.infof("Aborting the stream early: %v", err_msg_1)
        }
        t.write_early_abort(stream_id, s.Stream.content_subtype, status::new(codes::INTERNAL, err_msg_1), http::STATUS_METHOD_NOT_ALLOWED, not frame.stream_ended())
        s.cancel()
        return nil
    }
    if t.in_tap_handle != nil {
        let mutable err_2: Error = nil
        {
            (s.ctx, err_2) = t.in_tap_handle(s.ctx, &tap::Info { full_method_name: s.method_field, header: mdata })
            if err_2 != nil {
                t.mu.unlock()
                if t.logger.v(LOG_LEVEL) {
                    t.logger.infof("Aborting the stream early due to InTapHandle failure: %v", err_2)
                }
                let (mutable stat, ok_1) = status::from_error(err_2)
                if not ok_1 {
                    stat = status::new(codes::PERMISSION_DENIED, err_2.error())
                }
                t.write_early_abort(s.id, s.Stream.content_subtype, stat, http::STATUS_OK, not frame.stream_ended())
                return nil
            }
        }
    }
    if s.ctx.err() != nil {
        t.mu.unlock()
        let st = status::new(codes::DEADLINE_EXCEEDED, context::deadline_exceeded.error())
        t.write_early_abort(s.id, s.Stream.content_subtype, st, http::STATUS_OK, not frame.stream_ended())
        return nil
    }
    t.active_streams[stream_id] = s
    if t.active_streams.length() == 1 {
        t.idle = time::Time {}
    }
    if timeout_set {
        let cancel_updated = Channel<struct {}>::new()
        let timer = internal::time_after_func(timeout, function() {
            cancel_updated.receive()
            t.close_stream(s, true, http2::ERR_CODE_CANCEL, false)
        })
        let old_cancel = s.cancel
        s.cancel = function() {
            old_cancel()
            timer.stop()
        }
        close(cancel_updated)
    }
    t.mu.unlock()
    if channelz::is_on() {
        t.channelz.socket_metrics.streams_started.add(1)
        t.channelz.socket_metrics.last_remote_stream_created_timestamp.store(time::now().unix_nano())
    }
    s.read_requester = s
    s.ctx_done = s.ctx.done()
    s.Stream.wq.init(DEFAULT_WRITE_QUOTA, s.ctx_done)
    s.tr_reader = TransportReader { reader: RecvBufferReader { ctx: s.ctx, ctx_done: s.ctx_done, recv: &s.buf }, window_handler: s }
    t.control_buf.put(&RegisterStream { stream_id: s.id, wq: &s.wq })
    handle(s)
    return nil
}

// HandleStreams receives incoming streams using the given handler. This is
// typically run in a separate goroutine.
// traceCtx attaches trace to ctx and returns the new context.
export function (t: &Http2Server).handle_streams(ctx: context::Context, handle: (&ServerStream) -> unit) {
    defer function() {
        close(t.reader_done)
        t.loopy_writer_done.receive()
    }()
    loop {
        t.control_buf.throttle()
        let (frame, err) = t.framer.read_frame()
        atomic::store_int64(&t.last_read, time::now().unix_nano())
        if err != nil {
            {
                let (se, ok) = try_as<http2::StreamError>(err)
                if ok {
                    if t.logger.v(LOG_LEVEL) {
                        t.logger.warningf("Encountered http2.StreamError: %v", se)
                    }
                    t.mu.lock()
                    let s = t.active_streams[se.stream_id]
                    t.mu.unlock()
                    if s != nil {
                        t.close_stream(s, true, se.code, false)
                    } else {
                        t.control_buf.put(&CleanupStream { stream_id: se.stream_id, rst: true, rst_code: se.code, on_write: function() {
                        } })
                    }
                    continue
                }
            }
            t.close(err)
            return
        }
        when frame is {
            &http2::MetaHeadersFrame as frame_1 => {
                {
                    let err_1 = t.operate_headers(ctx, frame_1, handle)
                    if err_1 != nil {
                        t.control_buf.put(&GoAway { code: http2::ERR_CODE_PROTOCOL, debug_data: (err_1.error() as [byte]), close_conn: err_1 })
                        continue
                    }
                }
            }
            &ParsedDataFrame as frame_1 => {
                t.handle_data(frame_1)
                frame_1.data.free()
            }
            &http2::RSTStreamFrame as frame_1 => {
                t.handle_rst_stream(frame_1)
            }
            &http2::SettingsFrame as frame_1 => {
                t.handle_settings(frame_1)
            }
            &http2::PingFrame as frame_1 => {
                t.handle_ping(frame_1)
            }
            &http2::WindowUpdateFrame as frame_1 => {
                t.handle_window_update(frame_1)
            }
            &http2::GoAwayFrame => {
            }
            _ => {
                let frame_1 = frame
                if t.logger.v(LOG_LEVEL) {
                    t.logger.infof("Received unsupported frame type %T", frame_1)
                }
            }
        }
    }
}

function (t: &Http2Server).get_stream(f: http2::Frame) -> (&ServerStream, boolean) {
    t.mu.lock()
    defer t.mu.unlock()
    if t.active_streams == nil {
        return (nil, false)
    }
    let (s, ok) = t.active_streams[f.header().stream_id]
    if not ok {
        return (nil, false)
    }
    return (s, true)
}

// adjustWindow sends out extra window update over the initial window size
// of stream if the application is requesting data larger in size than
// the window.
function (t: &Http2Server).adjust_window(s: &ServerStream, n: uint32) {
    {
        let w = s.fc.maybe_adjust(n)
        if w > 0 {
            t.control_buf.put(&OutgoingWindowUpdate { stream_id: s.id, increment: w })
        }
    }
}

// updateWindow adjusts the inbound quota for the stream and the transport.
// Window updates will deliver to the controller for sending when
// the cumulative quota exceeds the corresponding threshold.
function (t: &Http2Server).update_window(s: &ServerStream, n: uint32) {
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
function (mutable t: &Http2Server).update_flow_control(n: uint32) {
    t.mu.lock()
    for (_, s) in t.active_streams {
        s.fc.new_limit(n)
    }
    t.initial_window_size = (n as int32)
    t.mu.unlock()
    t.control_buf.put(&OutgoingWindowUpdate { stream_id: 0, increment: t.fc.new_limit(n) })
    t.control_buf.put(&OutgoingSettings { ss: ([http2::Setting]) { http2::Setting { id: http2::SETTING_INITIAL_WINDOW_SIZE, val: n } } })
}

function (t: &Http2Server).handle_data(f: &ParsedDataFrame) {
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
    let (s, ok) = t.get_stream(f)
    if not ok {
        return
    }
    if s.get_state() == STREAM_READ_DONE {
        t.close_stream(s, true, http2::ERR_CODE_STREAM_CLOSED, false)
        return
    }
    if size > 0 {
        {
            let err = s.fc.on_data(size)
            if err != nil {
                t.close_stream(s, true, http2::ERR_CODE_FLOW_CONTROL, false)
                return
            }
        }
        let data_len = f.data.len()
        if f.header().flags.has(http2::FLAG_DATA_PADDED) {
            {
                let w_2 = s.fc.on_read(size - (data_len as uint32))
                if w_2 > 0 {
                    t.control_buf.put(&OutgoingWindowUpdate { stream_id: s.id, increment: w_2 })
                }
            }
        }
        if data_len > 0 {
            f.data.ref()
            s.write_1(RecvMsg { buffer: f.data })
        }
    }
    if f.stream_ended() {
        s.compare_and_swap_state(STREAM_ACTIVE, STREAM_READ_DONE)
        s.write_1(RecvMsg { err: io::eof })
    }
}

function (t: &Http2Server).handle_rst_stream(f: &http2::RSTStreamFrame) {
    {
        let (s, ok) = t.get_stream(f)
        if ok {
            t.close_stream(s, false, 0, false)
            return
        }
    }
    t.control_buf.put(&CleanupStream { stream_id: f.header().stream_id, rst: false, rst_code: 0, on_write: function() {
    } })
}

function (mutable t: &Http2Server).handle_settings(f: &http2::SettingsFrame) {
    if f.is_ack() {
        return
    }
    let mutable ss: [http2::Setting] = nil
    let mutable update_funcs: [() -> unit] = nil
    f.foreach_setting(function(s: http2::Setting) -> Error {
        when s.id is {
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
    t.control_buf.execute_and_put(function() -> boolean {
        for f_1 in update_funcs {
            f_1()
        }
        return true
    }, &IncomingSettings { ss: ss })
}

const MAX_PING_STRIKES = 2
const DEFAULT_PING_TIMEOUT = 2 * time::HOUR

function (mutable t: &Http2Server).handle_ping(f: &http2::PingFrame) {
    if f.is_ack() {
        if (f.data == go_away_ping.data) and (t.drain_event != nil) {
            t.drain_event.fire()
            return
        }
        if t.bdp_est != nil {
            t.bdp_est.calculate(f.data)
        }
        return
    }
    let ping_ack = &Ping { ack: true }
    ping_ack.data[..].copy_from(f.data[..])
    t.control_buf.put(ping_ack)
    let now = time::now()
    defer function() {
        t.last_ping_at = now
    }()
    if atomic::compare_and_swap_uint32(&t.reset_ping_strikes, 1, 0) {
        t.ping_strikes = 0
        return
    }
    t.mu.lock()
    let ns = t.active_streams.length()
    t.mu.unlock()
    if (ns < 1) and not t.kep.permit_without_stream {
        if t.last_ping_at.add(DEFAULT_PING_TIMEOUT).after(now) {
            t.ping_strikes += 1
        }
    } else {
        if t.last_ping_at.add(t.kep.min_time).after(now) {
            t.ping_strikes += 1
        }
    }
    if t.ping_strikes > MAX_PING_STRIKES {
        t.control_buf.put(&GoAway { code: http2::ERR_CODE_ENHANCE_YOUR_CALM, debug_data: ("too_many_pings" as [byte]), close_conn: errors::new("got too many pings from the client") })
    }
}

function (t: &Http2Server).handle_window_update(f: &http2::WindowUpdateFrame) {
    t.control_buf.put(&IncomingWindowUpdate { stream_id: f.header().stream_id, increment: f.increment })
}

function append_header_fields_from_md(mutable header_fields: [hpack::HeaderField], md: metadata::MD) -> [hpack::HeaderField] {
    for (k, vv) in md {
        if is_reserved_header(k) {
            continue
        }
        for v in vv {
            header_fields = header_fields.appending(hpack::HeaderField { name: k, value: encode_metadata_header(k, v) })
        }
    }
    return header_fields
}

function (t: &Http2Server).check_for_header_list_size(hf: [hpack::HeaderField]) -> boolean {
    if t.max_send_header_list_size == nil {
        return true
    }
    let mutable sz: int64 = 0
    for f in hf {
        sz += (f.size() as int64)
        if sz > ((*t.max_send_header_list_size) as int64) {
            if t.logger.v(LOG_LEVEL) {
                t.logger.infof("Header list size to send violates the maximum size (%d bytes) set by client", *t.max_send_header_list_size)
            }
            return false
        }
    }
    if not envconfig::enable8_kb_default_header_list_size and (sz > (UPCOMING_DEFAULT_HEADER_LIST_SIZE as int64)) {
        t.logger.warningf("Header list size to send (%d bytes) is larger than the upcoming default limit (%d bytes). In release v1.82.0, GRPC_GO_EXPERIMENTAL_ENABLE_8KB_DEFAULT_HEADER_LIST_SIZE will be enabled by default, enforcing this limit.", sz, UPCOMING_DEFAULT_HEADER_LIST_SIZE)
    }
    return true
}

// writeEarlyAbort sends an early abort response with the given HTTP status and
// gRPC status. If the header list size exceeds the peer's limit, it sends a
// RST_STREAM instead.
function (t: &Http2Server).write_early_abort(stream_id: uint32, content_subtype: string, stat: &status::Status, http_status: uint32, rst: boolean) {
    let mutable hf = ([hpack::HeaderField]) { hpack::HeaderField { name: ":status", value: strconv::itoa((http_status as integer)) }, hpack::HeaderField { name: "content-type", value: grpcutil::content_type(content_subtype) }, hpack::HeaderField { name: "grpc-status", value: strconv::itoa((stat.code() as integer)) }, hpack::HeaderField { name: "grpc-message", value: encode_grpc_message(stat.message()) } }
    {
        let p = istatus::raw_status_proto(stat)
        if p.get_details().length() > 0 {
            let (st_bytes, err) = proto::marshal(p)
            if err != nil {
                t.logger.errorf("Failed to marshal rpc status: %s, error: %v", pretty::to_json(p), err)
            }
            if err == nil {
                hf = hf.appending(hpack::HeaderField { name: grpc_status_details_bin_header, value: encode_bin_header(st_bytes) })
            }
        }
    }
    let (success, _) = t.control_buf.execute_and_put(function() -> boolean {
        return t.check_for_header_list_size(hf)
    }, &EarlyAbortStream { stream_id: stream_id, rst: rst, hf: hf })
    if not success {
        t.control_buf.put(&CleanupStream { stream_id: stream_id, rst: true, rst_code: http2::ERR_CODE_INTERNAL, on_write: function() {
        } })
    }
}

function (t: &Http2Server).stream_context_err(s: &ServerStream) -> Error {
    wait race {
        t.done.receive() => {
            return err_conn_closing
        }
        _ => {
        }
    }
    let mutable err = s.ctx.err()
    if err == nil {
        err = context::canceled
    }
    return context_err(err)
}

// WriteHeader sends the header metadata md back to the client.
function (t: &Http2Server).write_header(mutable s: &ServerStream, md: metadata::MD) -> Error {
    s.hdr_mu.lock()
    defer s.hdr_mu.unlock()
    if s.get_state() == STREAM_DONE {
        return t.stream_context_err(s)
    }
    if s.update_header_sent() {
        return err_illegal_header_write
    }
    if md.len() > 0 {
        if s.header_field.len() > 0 {
            s.header_field = metadata::join(s.header_field, md)
        } else {
            s.header_field = md
        }
    }
    {
        let err = t.write_header_locked(s)
        if err != nil {
            when err is {
                ConnectionError as e => {
                    return status::error_val(codes::UNAVAILABLE, e.desc)
                }
                _ => {
                    return status::convert(err).err()
                }
            }
        }
    }
    return nil
}

function (t: &Http2Server).write_header_locked(s: &ServerStream) -> Error {
    let mutable header_fields = ([hpack::HeaderField])::with_capacity(2)
    header_fields = header_fields.appending(hpack::HeaderField { name: ":status", value: "200" })
    header_fields = header_fields.appending(hpack::HeaderField { name: "content-type", value: grpcutil::content_type(s.Stream.content_subtype) })
    if s.Stream.send_compress != "" {
        header_fields = header_fields.appending(hpack::HeaderField { name: "grpc-encoding", value: s.Stream.send_compress })
    }
    header_fields = append_header_fields_from_md(header_fields, s.header_field)
    let hf = &ServerHeaders { stream_id: s.id, hf: header_fields, end_stream: false, on_write: t.set_reset_ping_strikes }
    let (success, err) = t.control_buf.execute_and_put(function() -> boolean {
        return t.check_for_header_list_size(hf.hf)
    }, hf)
    if not success {
        if err != nil {
            return err
        }
        t.close_stream(s, true, http2::ERR_CODE_INTERNAL, false)
        return err_header_list_size_limit_violation
    }
    if t.stats != nil {
        t.stats.handle_rpc(s.context(), &stats::OutHeader { header: s.header_field.copy(), compression: s.Stream.send_compress })
    }
    return nil
}

// writeStatus sends stream status to the client and terminates the stream.
// There is no further I/O operations being able to perform on this stream.
// TODO(zhaoq): Now it indicates the end of entire stream. Revisit if early
// OK is adopted.
function (t: &Http2Server).write_status_1(s: &ServerStream, st: &status::Status) -> Error {
    s.hdr_mu.lock()
    defer s.hdr_mu.unlock()
    if s.get_state() == STREAM_DONE {
        return nil
    }
    let mutable header_fields = ([hpack::HeaderField])::with_capacity(2)
    if not s.update_header_sent() {
        if s.header_field.length() > 0 {
            {
                let err = t.write_header_locked(s)
                if err != nil {
                    return err
                }
            }
        } else {
            header_fields = header_fields.appending(hpack::HeaderField { name: ":status", value: "200" })
            header_fields = header_fields.appending(hpack::HeaderField { name: "content-type", value: grpcutil::content_type(s.Stream.content_subtype) })
        }
    }
    header_fields = header_fields.appending(hpack::HeaderField { name: "grpc-status", value: strconv::itoa((st.code() as integer)) })
    header_fields = header_fields.appending(hpack::HeaderField { name: "grpc-message", value: encode_grpc_message(st.message()) })
    {
        let p = istatus::raw_status_proto(st)
        if p.get_details().length() > 0 {
            s.trailer_field.remove(grpc_status_details_bin_header)
            let (st_bytes, err_1) = proto::marshal(p)
            if err_1 != nil {
                t.logger.errorf("Failed to marshal rpc status: %s, error: %v", pretty::to_json(p), err_1)
            } else {
                header_fields = header_fields.appending(hpack::HeaderField { name: grpc_status_details_bin_header, value: encode_bin_header(st_bytes) })
            }
        }
    }
    header_fields = append_header_fields_from_md(header_fields, s.trailer_field)
    let trailing_header = &ServerHeaders { stream_id: s.id, hf: header_fields, end_stream: true, on_write: t.set_reset_ping_strikes }
    let (success, err_2) = t.control_buf.execute_and_put(function() -> boolean {
        return t.check_for_header_list_size(trailing_header.hf)
    }, nil)
    if not success {
        if err_2 != nil {
            return err_2
        }
        t.close_stream(s, true, http2::ERR_CODE_INTERNAL, false)
        return err_header_list_size_limit_violation
    }
    let rst = s.get_state() == STREAM_ACTIVE
    t.finish_stream(s, rst, http2::ERR_CODE_NO, trailing_header, true)
    if t.stats != nil {
        t.stats.handle_rpc(s.context(), &stats::OutTrailer { trailer: s.trailer_field.copy() })
    }
    return nil
}

// Write converts the data into HTTP2 data frame and sends it out. Non-nil error
// is returns if it fails (e.g., framing error, transport error).
function (t: &Http2Server).write_1(s: &ServerStream, hdr: [byte], data: mem::BufferSlice, _: &WriteOptions) -> Error {
    if not s.is_header_sent() {
        {
            let err = t.write_header(s, nil)
            if err != nil {
                return err
            }
        }
    } else {
        if s.get_state() == STREAM_DONE {
            return t.stream_context_err(s)
        }
    }
    let df = &DataFrame { stream_id: s.id, h: hdr, data: data, on_each_write: t.set_reset_ping_strikes }
    let data_len = data.len()
    {
        let err_1 = s.wq.get(((hdr.length() + data_len) as int32))
        if err_1 != nil {
            return t.stream_context_err(s)
        }
    }
    data.ref()
    {
        let err_2 = t.control_buf.put(df)
        if err_2 != nil {
            data.free()
            return err_2
        }
    }
    t.incr_msg_sent()
    return nil
}

// keepalive running in a separate goroutine does the following:
// 1. Gracefully closes an idle connection after a duration of keepalive.MaxConnectionIdle.
// 2. Gracefully closes any connection after a duration of keepalive.MaxConnectionAge.
// 3. Forcibly closes a connection after an additive period of keepalive.MaxConnectionAgeGrace over keepalive.MaxConnectionAge.
// 4. Makes sure a connection is alive by sending pings with a frequency of keepalive.Time and closes a non-responsive connection
// after an additional duration of keepalive.Timeout.
function (t: &Http2Server).keepalive() {
    let p = &Ping {}
    let mutable outstanding_ping = false
    let mutable kp_timeout_left = (0 as time::Duration)
    let mutable prev_nano = time::now().unix_nano()
    let idle_timer = time::new_timer(t.kp.max_connection_idle)
    let age_timer = time::new_timer(t.kp.max_connection_age)
    let kp_timer = time::new_timer(t.kp.time)
    defer function() {
        idle_timer.stop()
        age_timer.stop()
        kp_timer.stop()
    }()
    loop {
        wait race {
            idle_timer.c.receive() => {
                t.mu.lock()
                let idle = t.idle
                if idle.is_zero() {
                    t.mu.unlock()
                    idle_timer.reset(t.kp.max_connection_idle)
                    continue
                }
                let val = t.kp.max_connection_idle - time::since(idle)
                t.mu.unlock()
                if val <= 0 {
                    t.drain("max_idle")
                    return
                }
                idle_timer.reset(val)
            }
            age_timer.c.receive() => {
                t.drain("max_age")
                age_timer.reset(t.kp.max_connection_age_grace)
                wait race {
                    age_timer.c.receive() => {
                        if t.logger.v(LOG_LEVEL) {
                            t.logger.infof("Closing server transport due to maximum connection age")
                        }
                        t.control_buf.put(CloseConnection {})
                    }
                    t.done.receive() => {
                    }
                }
                return
            }
            kp_timer.c.receive() => {
                let last_read = atomic::load_int64(&t.last_read)
                if last_read > prev_nano {
                    outstanding_ping = false
                    kp_timer.reset(((last_read as time::Duration) + t.kp.time) - (time::now().unix_nano() as time::Duration))
                    prev_nano = last_read
                    continue
                }
                if outstanding_ping and (kp_timeout_left <= 0) {
                    t.close(fmt::errorf("keepalive ping not acked within timeout %s", t.kp.timeout))
                    return
                }
                if not outstanding_ping {
                    if channelz::is_on() {
                        t.channelz.socket_metrics.keep_alives_sent.add(1)
                    }
                    t.control_buf.put(p)
                    kp_timeout_left = t.kp.timeout
                    outstanding_ping = true
                }
                let sleep_duration = min(t.kp.time, kp_timeout_left)
                kp_timeout_left -= sleep_duration
                kp_timer.reset(sleep_duration)
            }
            t.done.receive() => {
                return
            }
        }
    }
}

// Close starts shutting down the http2Server transport.
// TODO(zhaoq): Now the destruction is not blocked on any pending streams. This
// could cause some resource issue. Revisit this later.
export function (mutable t: &Http2Server).close(err: Error) {
    t.mu.lock()
    if t.state == CLOSING {
        t.mu.unlock()
        return
    }
    if t.logger.v(LOG_LEVEL) {
        t.logger.infof("Closing: %v", err)
    }
    t.state = CLOSING
    let streams = t.active_streams
    t.active_streams = nil
    t.mu.unlock()
    t.control_buf.finish()
    close(t.done)
    {
        let err_1 = t.conn.close()
        if (err_1 != nil) and t.logger.v(LOG_LEVEL) {
            t.logger.infof("Error closing underlying net.Conn during Close: %v", err_1)
        }
    }
    channelz::remove_entry(t.channelz.id)
    for (_, s) in streams {
        s.cancel()
    }
}

// deleteStream deletes the stream s from transport's active streams.
function (mutable t: &Http2Server).delete_stream(s: &ServerStream, eos_received: boolean) {
    t.mu.lock()
    let (_, is_active) = t.active_streams[s.id]
    if is_active {
        t.active_streams.remove(s.id)
        if t.active_streams.length() == 0 {
            t.idle = time::now()
        }
    }
    t.mu.unlock()
    if is_active and channelz::is_on() {
        if eos_received {
            t.channelz.socket_metrics.streams_succeeded.add(1)
        } else {
            t.channelz.socket_metrics.streams_failed.add(1)
        }
    }
}

// finishStream closes the stream and puts the trailing headerFrame into controlbuf.
function (t: &Http2Server).finish_stream(s: &ServerStream, rst: boolean, rst_code: http2::ErrCode, mutable hdr: &ServerHeaders, eos_received: boolean) {
    let old_state = s.swap_state(STREAM_DONE)
    if old_state == STREAM_DONE {
        return
    }
    s.cancel()
    hdr.cleanup = &CleanupStream { stream_id: s.id, rst: rst, rst_code: rst_code, on_write: function() {
        t.delete_stream(s, eos_received)
    } }
    t.control_buf.put(hdr)
}

// closeStream clears the footprint of a stream when the stream is not needed any more.
function (t: &Http2Server).close_stream(s: &ServerStream, rst: boolean, rst_code: http2::ErrCode, eos_received: boolean) {
    s.swap_state(STREAM_DONE)
    s.cancel()
    t.delete_stream(s, eos_received)
    t.control_buf.put(&CleanupStream { stream_id: s.id, rst: rst, rst_code: rst_code, on_write: function() {
    } })
}

export function (mutable t: &Http2Server).drain(debug_data: string) {
    t.mu.lock()
    defer t.mu.unlock()
    if t.drain_event != nil {
        return
    }
    t.drain_event = grpcsync::new_event()
    t.control_buf.put(&GoAway { code: http2::ERR_CODE_NO, debug_data: (debug_data as [byte]), heads_up: true })
}

let go_away_ping = &Ping { data: ([byte; 8]) { 1, 6, 1, 8, 0, 3, 3, 9 } }

// Handles outgoing GoAway and returns true if loopy needs to put itself
// in draining mode.
function (mutable t: &Http2Server).outgoing_go_away_handler(g: &GoAway) -> (boolean, Error) {
    t.max_stream_mu.lock()
    t.mu.lock()
    if t.state == CLOSING {
        t.mu.unlock()
        t.max_stream_mu.unlock()
        return (false, err_conn_closing)
    }
    if not g.heads_up {
        t.state = DRAINING
        let sid = t.max_stream_id
        let mutable ret_err = g.close_conn
        if t.active_streams.length() == 0 {
            ret_err = errors::new("second GOAWAY written and no active streams left to process")
        }
        t.mu.unlock()
        t.max_stream_mu.unlock()
        {
            let err = t.framer.fr.write_go_away(sid, g.code, g.debug_data)
            if err != nil {
                return (false, err)
            }
        }
        t.framer.writer.flush()
        if ret_err != nil {
            return (false, ret_err)
        }
        return (true, nil)
    }
    t.mu.unlock()
    t.max_stream_mu.unlock()
    {
        let err_1 = t.framer.fr.write_go_away(math::MAX_UINT32, http2::ERR_CODE_NO, g.debug_data)
        if err_1 != nil {
            return (false, err_1)
        }
    }
    {
        let err_2 = t.framer.fr.write_ping(false, go_away_ping.data)
        if err_2 != nil {
            return (false, err_2)
        }
    }
    concurrently { function() {
        let timer = time::new_timer(5 * time::SECOND)
        defer timer.stop()
        wait race {
            t.drain_event.done().receive() => {
            }
            timer.c.receive() => {
            }
            t.done.receive() => {
                return
            }
        }
        t.control_buf.put(&GoAway { code: g.code, debug_data: g.debug_data })
    }() }
    return (false, nil)
}

function (t: &Http2Server).socket_metrics() -> &channelz::EphemeralSocketMetrics {
    return &channelz::EphemeralSocketMetrics { local_flow_control_window: (t.fc.get_size() as int64), remote_flow_control_window: t.get_out_flow_window() }
}

function (t: &Http2Server).incr_msg_sent() {
    if channelz::is_on() {
        t.channelz.socket_metrics.messages_sent.add(1)
        t.channelz.socket_metrics.last_message_sent_timestamp.store(transportinternal::time_now_func())
    }
}

function (t: &Http2Server).incr_msg_recv() {
    if channelz::is_on() {
        t.channelz.socket_metrics.messages_received.add(1)
        t.channelz.socket_metrics.last_message_received_timestamp.store(transportinternal::time_now_func())
    }
}

function (t: &Http2Server).get_out_flow_window() -> int64 {
    let resp = Channel<uint32>::new(1)
    let timer = time::new_timer(time::SECOND)
    defer timer.stop()
    t.control_buf.put(&OutFlowControlSizeRequest { resp: resp })
    wait race {
        let sz = resp.receive() => {
            return (sz as int64)
        }
        t.done.receive() => {
            return -1
        }
        timer.c.receive() => {
            return -2
        }
    }
}

// Peer returns the peer of the transport.
export function (t: &Http2Server).peer() -> &peer::Peer {
    return &peer::Peer { addr: t.peer_field.addr, local_addr: t.peer_field.local_addr, auth_info: t.peer_field.auth_info }
}

function get_jitter(v: time::Duration) -> time::Duration {
    if v == INFINITY {
        return 0
    }
    let r = ((v / 10) as int64)
    let j = rand::int64_n(2 * r) - r
    return (j as time::Duration)
}

struct ConnectionKey {
}

// GetConnection gets the connection from the context.
export function get_connection(ctx: context::Context) -> net::Conn {
    let (conn, _) = try_as<net::Conn>(ctx.value(ConnectionKey {}))
    return conn
}

// SetConnection adds the connection to the context to be able to get
// information about the destination ip and port for an incoming RPC. This also
// allows any unary or streaming interceptors to see the connection.
export function set_connection(ctx: context::Context, conn: net::Conn) -> context::Context {
    return context::with_value(ctx, ConnectionKey {}, conn)
}
