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

module grpc

import context
import errors
import fmt
import io
import math
import math.rand.v2 as rand
import strconv
import strings
import sync
import sync.atomic
import time
import "google.golang.org/grpc/balancer"
import "google.golang.org/grpc/codes"
import "google.golang.org/grpc/encoding"
import "google.golang.org/grpc/internal"
import "google.golang.org/grpc/internal/balancerload"
import "google.golang.org/grpc/internal/binarylog"
import "google.golang.org/grpc/internal/channelz"
import "google.golang.org/grpc/internal/grpcutil"
import "google.golang.org/grpc/internal/metadata" as imetadata
import "google.golang.org/grpc/internal/resolver" as iresolver
import "google.golang.org/grpc/internal/serviceconfig"
import "google.golang.org/grpc/internal/status" as istatus
import "google.golang.org/grpc/internal/transport"
import "google.golang.org/grpc/mem"
import "google.golang.org/grpc/metadata"
import "google.golang.org/grpc/peer" as peer_pkg
import "google.golang.org/grpc/stats"
import "google.golang.org/grpc/status"

let metadata_from_outgoing_context_raw = assert_as<(context::Context) -> (metadata::MD, [[string]], boolean)>(internal::from_outgoing_context_raw)

// StreamHandler defines the handler called by gRPC server to complete the
// execution of a streaming RPC. srv is the service implementation on which the
// RPC was invoked.
//
// If a StreamHandler returns an error, it should either be produced by the
// status package, or be one of the context errors. Otherwise, gRPC will use
// codes.Unknown as the status code and err.Error() as the status message of the
// RPC.
export type StreamHandler = (srv: any, stream: ServerStream) -> Error

// StreamDesc represents a streaming RPC service's method specification.  Used
// on the server when registering services and on the client when initiating
// new streams.
export struct StreamDesc {
    export stream_name: string `json:"StreamName" xml:"StreamName,xdefault"`,
    export handler: StreamHandler `json:"Handler" xml:"Handler,xdefault"`,
    export server_streams: boolean `json:"ServerStreams" xml:"ServerStreams,xdefault"`,
    export client_streams: boolean `json:"ClientStreams" xml:"ClientStreams,xdefault"`,
}

// Stream defines the common interface a client or server stream has to satisfy.
//
// Deprecated: See ClientStream and ServerStream documentation instead.
export interface Stream {
    function context() -> context::Context
    function send_msg(m: any) -> Error
    function recv_msg(m: any) -> Error
}

// ClientStream defines the client-side behavior of a streaming RPC.
//
// All errors returned from ClientStream methods are compatible with the
// status package.
export interface ClientStream {
    function header() -> (metadata::MD, Error)
    function trailer() -> metadata::MD
    function close_send() -> Error
    function context() -> context::Context
    function send_msg(m: any) -> Error
    function recv_msg(m: any) -> Error
}

// clientStreamWrapper wraps a ClientStream and handles SendMsg, CloseSend, and
// RecvMsg parities based on the nature of stream.
struct ClientStreamWrapper {
    export ClientStream,
    desc: &StreamDesc,
    close_send_called: atomic::Bool,
}

// CloseSend closes the send direction of the stream. The implementation ensures
// that CloseSend is only called once on the underlying ClientStream, even if
// CloseSend is called multiple times on the wrapper.
export function (w: &ClientStreamWrapper).close_send() -> Error {
    if w.close_send_called.swap(true) {
        return nil
    }
    return w.ClientStream.close_send()
}

// SendMsg sends message m across the stream. For RPCs where client can call
// SendMsg only once, i.e. only server-streaming RPCs, it converts io.EOF to nil
// and immediately calls CloseSend to trigger any interceptor hooks.
export function (w: &ClientStreamWrapper).send_msg(m: any) -> Error {
    let err = w.ClientStream.send_msg(m)
    if w.desc.client_streams {
        return err
    }
    if err == io::eof {
        return nil
    }
    if err != nil {
        return err
    }
    {
        let err_1 = w.close_send()
        if (err_1 != nil) and (err_1 != io::eof) {
            return err_1
        }
    }
    return nil
}

// RecvMsg receives message m from the stream. For non-server-streaming RPCs
// (unary and client-streaming), it calls the underlying RecvMsg a second time
// after receiving the first message to get the trailers.
export function (w: &ClientStreamWrapper).recv_msg(m: any) -> Error {
    let mutable err = w.ClientStream.recv_msg(m)
    if err != nil {
        return err
    }
    if w.desc.server_streams {
        return nil
    }
    err = w.ClientStream.recv_msg(m)
    if err == io::eof {
        return nil
    }
    if err == nil {
        return status::error_val(codes::INTERNAL, "cardinality violation: expected <EOF> for non server-streaming RPCs, but received another message")
    }
    return err
}

// NewStream creates a new Stream for the client side. This is typically
// called by generated code. ctx is used for the lifetime of the stream.
//
// To ensure resources are not leaked due to the stream returned, one of the following
// actions must be performed:
//
//  1. Call Close on the ClientConn.
//  2. Cancel the context provided.
//  3. Call RecvMsg until a non-nil error is returned. A protobuf-generated
//     client-streaming RPC, for instance, might use the helper function
//     CloseAndRecv (note that CloseSend does not Recv, therefore is not
//     guaranteed to release all resources).
//  4. Receive a non-nil, non-io.EOF error from Header or SendMsg.
//
// If none of the above happen, a goroutine and a context will be leaked, and grpc
// will not call the optionally-configured stats handler with a stats.End message.
export function (cc: &ClientConn).new_stream(ctx: context::Context, desc: &StreamDesc, method_1: string, mutable opts: [CallOption]...) -> (ClientStream, Error) {
    opts = combine(cc.dopts.call_options, opts)
    if cc.dopts.stream_int != nil {
        return cc.dopts.stream_int(ctx, desc, cc, method_1, new_client_stream_1, opts...)
    }
    return new_client_stream_1(ctx, desc, cc, method_1, opts...)
}

// NewClientStream is a wrapper for ClientConn.NewStream.
export function new_client_stream(ctx: context::Context, desc: &StreamDesc, cc: &ClientConn, method_1: string, opts: [CallOption]...) -> (ClientStream, Error) {
    return cc.new_stream(ctx, desc, method_1, opts...)
}

let mutable empty_method_config = serviceconfig::MethodConfig {}

// endOfClientStream performs cleanup actions required for both successful and
// failed streams. This includes incrementing channelz stats and invoking all
// registered OnFinish call options.
function end_of_client_stream(cc: &ClientConn, err: Error, opts: [CallOption]...) {
    if channelz::is_on() {
        if err != nil {
            cc.incr_calls_failed()
        } else {
            cc.incr_calls_succeeded()
        }
    }
    for o in opts {
        {
            let (o_1, ok) = try_as<OnFinishCallOption>(o)
            if ok {
                o_1.on_finish(err)
            }
        }
    }
}

// clientInterceptor is structurally identical to the ClientInterceptor defined
// in internal/xds/httpfilter/httpfilter.go. It is defined locally here so that
// we can type-assert the generic Interceptor field in iresolver.RPCConfig
// without introducing a dependency on xDS packages.
interface ClientInterceptor {
    function new_stream(ctx: context::Context, ri: iresolver::RPCInfo, new_stream: (ctx: context::Context, opts: [CallOption]...) -> (ClientStream, Error), opts: [CallOption]...) -> (ClientStream, Error)
    function close()
}

function new_client_stream_1(mutable ctx: context::Context, desc: &StreamDesc, cc: &ClientConn, method_1: string, mutable opts: [CallOption]...) -> (ClientStream, Error) {
    let mutable result_0: ClientStream = nil
    let mutable err: Error = nil
    function() {
        if channelz::is_on() {
            cc.incr_calls_started()
        }
        defer function() {
            if err != nil {
                end_of_client_stream(cc, err, opts...)
            }
        }()
        cc.idleness_mgr.on_call_begin()
        opts = ([CallOption]) { on_finish(function(_: Error) {
            cc.idleness_mgr.on_call_end()
        }) }.extend(opts)
        {
            let (md, added, ok) = metadata_from_outgoing_context_raw(ctx)
            if ok {
                {
                    let mutable err_1 = imetadata::validate(md)
                    if err_1 != nil {
                        (result_0, err) = (nil, status::error_val(codes::INTERNAL, err_1.error()))
                        return
                    }
                }
                for kvs in added {
                    {
                        let mutable i = 0
                        while i < kvs.length() {
                            {
                                let mutable err_2 = imetadata::validate_pair(kvs[i], kvs[i + 1])
                                if err_2 != nil {
                                    (result_0, err) = (nil, status::error_val(codes::INTERNAL, err_2.error()))
                                    return
                                }
                            }
                            i += 2
                        }
                    }
                }
            }
        }
        let (name_resolution_delayed, _tmp) = cc.wait_for_resolved_addrs(ctx)
        err = _tmp
        if err != nil {
            (result_0, err) = (nil, err)
            return
        }
        let mutable mc = &empty_method_config
        let mutable on_commit: () -> unit = nil
        let mutable new_stream = function(ctx_1: context::Context, opts_1: [CallOption]...) -> (ClientStream, Error) {
            return new_client_stream_with_params(ctx_1, desc, cc, method_1, mc, on_commit, name_resolution_delayed, opts_1...)
        }
        let mutable rpc_info = iresolver::RPCInfo { context: ctx, method: method_1, authority: cc.authority }
        let (rpc_config, _tmp_1) = cc.safe_config_selector.select_config(rpc_info)
        err = _tmp_1
        if err != nil {
            {
                let (st, ok_1) = status::from_error(err)
                if ok_1 {
                    if istatus::is_restricted_control_plane_code(st) {
                        err = status::errorf(codes::INTERNAL, "config selector returned illegal status: %v", err)
                    }
                    (result_0, err) = (nil, err)
                    return
                }
            }
            (result_0, err) = (nil, to_rpc_err(err))
            return
        }
        if rpc_config != nil {
            if rpc_config.context != nil {
                ctx = rpc_config.context
            }
            mc = &rpc_config.method_config
            if rpc_config.on_committed != nil {
                on_commit = rpc_config.on_committed
                opts = opts.appending(on_finish(function(_: Error) {
                    rpc_config.on_committed()
                }))
            }
            if rpc_config.interceptor != nil {
                rpc_info.context = nil
                let ns = new_stream
                {
                    let (interceptor, ok_2) = try_as<ClientInterceptor>(rpc_config.interceptor)
                    if ok_2 {
                        new_stream = function(ctx_2: context::Context, opts_2: [CallOption]...) -> (ClientStream, Error) {
                            let (cs, err_3) = interceptor.new_stream(ctx_2, rpc_info, ns, opts_2...)
                            if err_3 != nil {
                                return (nil, to_rpc_err(err_3))
                            }
                            return (cs, nil)
                        }
                    } else {
                        (result_0, err) = (nil, status::errorf(codes::INTERNAL, "invalid client interceptor type %T", rpc_config.interceptor))
                        return
                    }
                }
            }
        }
        let (cs_1, _tmp_2) = new_stream(ctx, opts...)
        err = _tmp_2
        if err != nil {
            (result_0, err) = (nil, err)
            return
        }
        (result_0, err) = (&ClientStreamWrapper { ClientStream: cs_1, desc: desc }, nil)
        return
    }()
    return (result_0, err)
}

function new_client_stream_with_params(mutable ctx: context::Context, desc: &StreamDesc, cc: &ClientConn, method_1: string, mc: &serviceconfig::MethodConfig, on_commit: () -> unit, name_resolution_delayed: boolean, opts: [CallOption]...) -> (ClientStream, Error) {
    let mutable result_0: ClientStream = nil
    let mutable err: Error = nil
    function() {
        let mutable call_info = default_call_info()
        if mc.wait_for_ready != nil {
            call_info.fail_fast = not *mc.wait_for_ready
        }
        let mutable cancel: context::CancelFunc = nil
        if (mc.timeout != nil) and (*mc.timeout >= 0) {
            (ctx, cancel) = context::with_timeout(ctx, *mc.timeout)
        } else {
            (ctx, cancel) = context::with_cancel(ctx)
        }
        defer function() {
            if err != nil {
                cancel()
            }
        }()
        for o in opts {
            {
                let err_1 = o.before(call_info)
                if err_1 != nil {
                    (result_0, err) = (nil, to_rpc_err(err_1))
                    return
                }
            }
        }
        call_info.max_send_message_size = get_max_size(mc.max_req_size, call_info.max_send_message_size, DEFAULT_CLIENT_MAX_SEND_MESSAGE_SIZE)
        call_info.max_receive_message_size = get_max_size(mc.max_resp_size, call_info.max_receive_message_size, DEFAULT_CLIENT_MAX_RECEIVE_MESSAGE_SIZE)
        {
            let err_2 = set_call_info_codec(call_info)
            if err_2 != nil {
                (result_0, err) = (nil, err_2)
                return
            }
        }
        let mutable call_hdr = &transport::CallHdr { host: cc.authority, method: method_1, content_subtype: call_info.content_subtype, authority: call_info.authority }
        {
            let allowed = call_info.accepted_response_compressors
            if allowed.length() > 0 {
                let header_value = strings::join(allowed, ",")
                call_hdr.accepted_compressors = &header_value
            }
        }
        let mutable compressor_v0: Compressor = nil
        let mutable compressor_v1: encoding::Compressor = nil
        {
            let ct = call_info.compressor_name
            if ct != "" {
                call_hdr.send_compress = ct
                if ct != encoding::IDENTITY {
                    compressor_v1 = encoding::get_compressor(ct)
                    if compressor_v1 == nil {
                        (result_0, err) = (nil, status::errorf(codes::INTERNAL, "grpc: Compressor is not installed for requested grpc-encoding %q", ct))
                        return
                    }
                }
            } else if cc.dopts.compressor_v0 != nil {
                call_hdr.send_compress = cc.dopts.compressor_v0.type()
                compressor_v0 = cc.dopts.compressor_v0
            }
        }
        if call_info.creds != nil {
            call_hdr.creds = call_info.creds
        }
        let mutable cs = &ClientStream_1 { call_hdr: call_hdr, ctx: ctx, method_config: mc, opts: opts, call_info: call_info, cc: cc, desc: desc, codec: call_info.codec, compressor_v0: compressor_v0, compressor_v1: compressor_v1, cancel: cancel, first_attempt: true, on_commit: on_commit, name_resolution_delay: name_resolution_delayed }
        if not cc.dopts.disable_retry {
            cs.retry_throttler = assert_as<&RetryThrottler>(cc.retry_throttler.load())
        }
        {
            let ml = binarylog::get_method_logger(method_1)
            if ml != nil {
                cs.binlogs = cs.binlogs.appending(ml)
            }
        }
        if cc.dopts.binary_logger != nil {
            {
                let ml_1 = cc.dopts.binary_logger.get_method_logger(method_1)
                if ml_1 != nil {
                    cs.binlogs = cs.binlogs.appending(ml_1)
                }
            }
        }
        let op = function(a: &CsAttempt) -> Error {
            {
                let err_3 = a.get_transport()
                if err_3 != nil {
                    return err_3
                }
            }
            {
                let err_4 = a.new_stream_1()
                if err_4 != nil {
                    return err_4
                }
            }
            cs.attempt = a
            return nil
        }
        {
            let err_5 = cs.with_retry(op, function() {
                cs.buffer_for_retry_locked(0, op, nil)
            })
            if err_5 != nil {
                (result_0, err) = (nil, err_5)
                return
            }
        }
        if cs.binlogs.length() != 0 {
            let (md, _) = metadata::from_outgoing_context(ctx)
            let mutable log_entry = &binarylog::ClientHeader { on_client_side: true, header: md, method_name: method_1, authority: cs.cc.authority }
            {
                let (deadline, ok) = ctx.deadline()
                if ok {
                    log_entry.timeout = time::until(deadline)
                    if log_entry.timeout < 0 {
                        log_entry.timeout = 0
                    }
                }
            }
            for binlog in cs.binlogs {
                binlog.log(cs.ctx, log_entry)
            }
        }
        if desc != unary_stream_desc {
            concurrently { function() {
                wait race {
                    cc.ctx.done().receive() => {
                        cs.finish_1(err_client_conn_closing)
                    }
                    ctx.done().receive() => {
                        cs.finish_1(to_rpc_err(ctx.err()))
                    }
                }
            }() }
        }
        (result_0, err) = (cs, nil)
        return
    }()
    return (result_0, err)
}

// newAttemptLocked creates a new csAttempt without a transport or stream.
function (cs: &ClientStream_1).new_attempt_locked(is_transparent: boolean) -> (&CsAttempt, Error) {
    {
        let err = cs.ctx.err()
        if err != nil {
            return (nil, to_rpc_err(err))
        }
    }
    {
        let err_1 = cs.cc.ctx.err()
        if err_1 != nil {
            return (nil, err_client_conn_closing)
        }
    }
    let mutable ctx = new_context_with_rpc_info(cs.ctx, cs.call_info.fail_fast, cs.call_info.codec, cs.compressor_v0, cs.compressor_v1)
    let method_1 = cs.call_hdr.method
    let mutable begin_time: time::Time = time::Time {}
    let sh = cs.cc.stats_handler
    if sh != nil {
        begin_time = time::now()
        ctx = sh.tag_rpc(ctx, &stats::RPCTagInfo { full_method_name: method_1, fail_fast: cs.call_info.fail_fast, name_resolution_delay: cs.name_resolution_delay })
        sh.handle_rpc(ctx, &stats::Begin { client: true, begin_time: begin_time, fail_fast: cs.call_info.fail_fast, is_client_stream: cs.desc.client_streams, is_server_stream: cs.desc.server_streams, is_transparent_retry_attempt: is_transparent })
    }
    let mutable tr_info: &TraceInfo = nil
    if enable_tracing {
        tr_info = &TraceInfo { tr: new_trace("grpc.Sent." + method_family(method_1), method_1), first_line: FirstLine { client: true } }
        {
            let (deadline, ok) = ctx.deadline()
            if ok {
                tr_info.first_line.deadline = time::until(deadline)
            }
        }
        tr_info.tr.lazy_log(&tr_info.first_line, false)
        ctx = new_trace_context(ctx, tr_info.tr)
    }
    if cs.cc.parsed_target.url.scheme == internal::grpc_resolver_scheme_extra_metadata {
        ctx = grpcutil::with_extra_metadata(ctx, metadata::pairs("content-type", grpcutil::content_type(cs.call_hdr.content_subtype)))
    }
    return (&CsAttempt { ctx: ctx, begin_time: begin_time, cs: cs, decompressor_v0: cs.cc.dopts.dc, stats_handler: sh, tr_info: tr_info }, nil)
}

function (mutable a: &CsAttempt).get_transport() -> Error {
    let cs = a.cs
    let pick_info = balancer::PickInfo { ctx: a.ctx, full_method_name: cs.call_hdr.method }
    let (pick, mutable err) = cs.cc.picker_wrapper.pick(a.ctx, cs.call_info.fail_fast, pick_info)
    (a.transport, a.pick_result) = (pick.transport, pick.result)
    if err != nil {
        {
            let (de, ok) = try_as<DropError>(err)
            if ok {
                err = de.Error
                a.drop = true
            }
        }
        return err
    }
    if a.tr_info != nil {
        a.tr_info.first_line.set_remote_addr(a.transport.peer().addr)
    }
    if pick.blocked and (a.stats_handler != nil) {
        a.stats_handler.handle_rpc(a.ctx, &stats::DelayedPickComplete {})
    }
    return nil
}

function (mutable a: &CsAttempt).new_stream_1() -> Error {
    let cs = a.cs
    let mutable call_hdr = *cs.call_hdr
    call_hdr.previous_attempts = cs.num_retries
    if a.pick_result.metadata != nil {
        {
            let err = imetadata::validate(a.pick_result.metadata)
            if err != nil {
                return status::error_val(codes::INTERNAL, err.error())
            }
        }
        let (mutable md, _) = metadata::from_outgoing_context(a.ctx)
        md = metadata::join(md, a.pick_result.metadata)
        a.ctx = metadata::new_outgoing_context(a.ctx, md)
        if cs.call_info.authority == "" {
            {
                let auth_md = a.pick_result.metadata.get(":authority")
                if auth_md.length() > 0 {
                    call_hdr.authority = auth_md[0]
                }
            }
        }
    }
    let (s, err_1) = a.transport.new_stream(a.ctx, &call_hdr, a.stats_handler)
    if err_1 != nil {
        let (nse, ok) = try_as<&transport::NewStreamError>(err_1)
        if not ok {
            return err_1
        }
        if nse.allow_transparent_retry {
            a.allow_transparent_retry = true
        }
        return to_rpc_err(nse.err)
    }
    a.transport_stream = s
    a.ctx = s.context()
    a.parser = Parser { r: s, buffer_pool: a.cs.cc.dopts.copts.buffer_pool }
    return nil
}

// clientStream implements a client side Stream.
struct ClientStream_1 {
    call_hdr: &transport::CallHdr,
    opts: [CallOption],
    call_info: &CallInfo,
    cc: &ClientConn,
    desc: &StreamDesc,
    codec: BaseCodec,
    compressor_v0: Compressor,
    compressor_v1: encoding::Compressor,
    cancel: context::CancelFunc,
    method_config: &MethodConfig,
    ctx: context::Context,
    retry_throttler: &RetryThrottler,
    binlogs: [binarylog::MethodLogger],
    mu: sync::Mutex,
    num_retries: integer,
    num_retries_since_pushback: integer,
    attempt: &CsAttempt,
    on_commit: () -> unit,
    replay_buffer: [ReplayOp],
    replay_buffer_size: integer,
    sent_last: boolean,
    received_first_msg: boolean,
    server_header_binlogged: boolean,
    name_resolution_delay: boolean,
    first_attempt: boolean,
    finished: boolean,
    committed: boolean,
}

struct ReplayOp {
    op: (a: &CsAttempt) -> Error,
    cleanup: () -> unit,
}

// csAttempt implements a single transport stream attempt within a
// clientStream.
struct CsAttempt {
    ctx: context::Context,
    cs: &ClientStream_1,
    transport: transport::ClientTransport,
    transport_stream: &transport::ClientStream,
    parser: Parser,
    pick_result: balancer::PickResult,
    decompressor_v0: Decompressor,
    decompressor_v1: encoding::Compressor,
    mu: sync::Mutex,
    tr_info: &TraceInfo,
    stats_handler: stats::Handler,
    begin_time: time::Time,
    decompressor_set: boolean,
    allow_transparent_retry: boolean,
    drop: boolean,
    finished: boolean,
}

function (mutable cs: &ClientStream_1).commit_attempt_locked() {
    if not cs.committed and (cs.on_commit != nil) {
        cs.on_commit()
    }
    cs.committed = true
    for op in cs.replay_buffer {
        if op.cleanup != nil {
            op.cleanup()
        }
    }
    cs.replay_buffer = nil
}

function (cs: &ClientStream_1).commit_attempt() {
    cs.mu.lock()
    cs.commit_attempt_locked()
    cs.mu.unlock()
}

// shouldRetry returns nil if the RPC should be retried; otherwise it returns
// the error that should be returned by the operation.  If the RPC should be
// retried, the bool indicates whether it is being retried transparently.
function (a: &CsAttempt).should_retry(err: Error) -> (boolean, Error) {
    let mutable cs = a.cs
    if cs.finished or cs.committed or a.drop {
        return (false, err)
    }
    if (a.transport_stream == nil) and a.allow_transparent_retry {
        return (true, nil)
    }
    let mutable unprocessed = false
    if a.transport_stream != nil {
        a.transport_stream.done().receive()
        unprocessed = a.transport_stream.unprocessed()
    }
    if cs.first_attempt and unprocessed {
        return (true, nil)
    }
    if cs.cc.dopts.disable_retry {
        return (false, err)
    }
    let mutable pushback = 0
    let mutable has_pushback = false
    if a.transport_stream != nil {
        if not a.transport_stream.trailers_only() {
            return (false, err)
        }
        let sps = a.transport_stream.trailer()["grpc-retry-pushback-ms"]
        if sps.length() == 1 {
            let mutable e: Error = nil
            {
                (pushback, e) = strconv::atoi(sps[0])
                if (e != nil) or (pushback < 0) {
                    channelz::infof(logger, cs.cc.channelz, "Server retry pushback specified to abort (%q).", sps[0])
                    cs.retry_throttler.throttle()
                    return (false, err)
                }
            }
            has_pushback = true
        } else if sps.length() > 1 {
            channelz::warningf(logger, cs.cc.channelz, "Server retry pushback specified multiple values (%q); not retrying.", sps)
            cs.retry_throttler.throttle()
            return (false, err)
        }
    }
    let mutable code_1: codes::Code = 0
    if a.transport_stream != nil {
        code_1 = a.transport_stream.status().code()
    } else {
        code_1 = status::code(err)
    }
    let rp = cs.method_config.retry_policy
    if (rp == nil) or not rp.retryable_status_codes[code_1] {
        return (false, err)
    }
    if cs.retry_throttler.throttle() {
        return (false, err)
    }
    if (cs.num_retries + 1) >= rp.max_attempts {
        return (false, fmt::errorf("max retries exhausted: failed after %d attempts: %w", cs.num_retries + 1, err))
    }
    let mutable dur: time::Duration = 0
    if has_pushback {
        dur = time::MILLISECOND * (pushback as time::Duration)
        cs.num_retries_since_pushback = 0
    } else {
        let fact = math::pow(rp.backoff_multiplier, (cs.num_retries_since_pushback as float))
        let mutable cur = min((rp.initial_backoff as float) * fact, (rp.max_backoff as float))
        cur *= 0.8 + (0.4 * rand::float64_val())
        dur = ((cur as int64) as time::Duration)
        cs.num_retries_since_pushback += 1
    }
    let t = time::new_timer(dur)
    wait race {
        t.c.receive() => {
            cs.num_retries += 1
            return (false, nil)
        }
        cs.ctx.done().receive() => {
            t.stop()
            return (false, status::from_context_error(cs.ctx.err()).err())
        }
    }
}

// Returns nil if a retry was performed and succeeded; error otherwise.
function (mutable cs: &ClientStream_1).retry_locked(mutable attempt: &CsAttempt, mutable last_err: Error) -> Error {
    loop {
        attempt.finish_1(to_rpc_err(last_err))
        let (is_transparent, mutable err) = attempt.should_retry(last_err)
        if err != nil {
            cs.commit_attempt_locked()
            return err
        }
        cs.first_attempt = false
        (attempt, err) = cs.new_attempt_locked(is_transparent)
        if err != nil {
            return err
        }
        {
            last_err = cs.replay_buffer_locked(attempt)
            if last_err == nil {
                return nil
            }
        }
    }
}

export function (cs: &ClientStream_1).context() -> context::Context {
    cs.commit_attempt()
    if cs.attempt.transport_stream != nil {
        return cs.attempt.transport_stream.context()
    }
    return cs.ctx
}

function (mutable cs: &ClientStream_1).with_retry(op: (a: &CsAttempt) -> Error, on_success: () -> unit) -> Error {
    cs.mu.lock()
    loop {
        if cs.committed {
            cs.mu.unlock()
            return to_rpc_err(op(cs.attempt))
        }
        if cs.replay_buffer.length() == 0 {
            let mutable err: Error = nil
            {
                (cs.attempt, err) = cs.new_attempt_locked(false)
                if err != nil {
                    cs.mu.unlock()
                    cs.finish_1(err)
                    return err
                }
            }
        }
        let a = cs.attempt
        cs.mu.unlock()
        let mutable err_1 = op(a)
        cs.mu.lock()
        if a != cs.attempt {
            continue
        }
        if err_1 == io::eof {
            a.transport_stream.done().receive()
        }
        if (err_1 == nil) or ((err_1 == io::eof) and (a.transport_stream.status().code() == codes::OK)) {
            on_success()
            cs.mu.unlock()
            return err_1
        }
        {
            let mutable err_2 = cs.retry_locked(a, err_1)
            if err_2 != nil {
                cs.mu.unlock()
                return err_2
            }
        }
    }
}

export function (mutable cs: &ClientStream_1).header() -> (metadata::MD, Error) {
    let mutable m: metadata::MD = nil
    let mutable err_1 = cs.with_retry(function(a: &CsAttempt) -> Error {
        let mutable err: Error = nil
        (m, err) = a.transport_stream.header()
        return to_rpc_err(err)
    }, cs.commit_attempt_locked)
    if (m == nil) and (err_1 == nil) {
        err_1 = io::eof
    }
    if err_1 != nil {
        cs.finish_1(err_1)
        return (nil, nil)
    }
    if (cs.binlogs.length() != 0) and not cs.server_header_binlogged and (m != nil) {
        let mutable log_entry = &binarylog::ServerHeader { on_client_side: true, header: m, peer_addr: nil }
        {
            let (peer_1, ok) = peer_pkg::from_context(cs.context())
            if ok {
                log_entry.peer_addr = peer_1.addr
            }
        }
        cs.server_header_binlogged = true
        for binlog in cs.binlogs {
            binlog.log(cs.ctx, log_entry)
        }
    }
    return (m, nil)
}

export function (cs: &ClientStream_1).trailer() -> metadata::MD {
    cs.commit_attempt()
    if cs.attempt.transport_stream == nil {
        return nil
    }
    return cs.attempt.transport_stream.trailer()
}

function (cs: &ClientStream_1).replay_buffer_locked(attempt: &CsAttempt) -> Error {
    for f in cs.replay_buffer {
        {
            let err = f.op(attempt)
            if err != nil {
                return err
            }
        }
    }
    return nil
}

function (mutable cs: &ClientStream_1).buffer_for_retry_locked(sz: integer, op: (a: &CsAttempt) -> Error, cleanup: () -> unit) {
    if cs.committed {
        return
    }
    cs.replay_buffer_size += sz
    if cs.replay_buffer_size > cs.call_info.max_retry_rpc_buffer_size {
        cs.commit_attempt_locked()
        cleanup()
        return
    }
    cs.replay_buffer = cs.replay_buffer.appending(ReplayOp { op: op, cleanup: cleanup })
}

export function (mutable cs: &ClientStream_1).send_msg(m: any) -> Error {
    let mutable err: Error = nil
    function() {
        defer function() {
            if (err != nil) and (err != io::eof) {
                cs.finish_1(err)
            }
        }()
        if cs.sent_last {
            err = status::errorf(codes::INTERNAL, "SendMsg called after CloseSend")
            return
        }
        if not cs.desc.client_streams {
            cs.sent_last = true
        }
        let (hdr, data, payload, pf, _tmp) = prepare_msg(m, cs.codec, cs.compressor_v0, cs.compressor_v1, cs.cc.dopts.copts.buffer_pool)
        err = _tmp
        if err != nil {
            err = err
            return
        }
        defer function() {
            data.free()
            if pf.is_compressed() {
                payload.free()
            }
        }()
        let data_len = data.len()
        let payload_len = payload.len()
        if payload_len > *cs.call_info.max_send_message_size {
            err = status::errorf(codes::RESOURCE_EXHAUSTED, "trying to send message larger than max (%d vs. %d)", payload_len, *cs.call_info.max_send_message_size)
            return
        }
        payload.ref()
        let op = function(a: &CsAttempt) -> Error {
            return a.send_msg_1(m, hdr, payload, data_len, payload_len)
        }
        let mutable on_success_called = false
        err = cs.with_retry(op, function() {
            cs.buffer_for_retry_locked(hdr.length() + payload_len, op, payload.free)
            on_success_called = true
        })
        if not on_success_called {
            payload.free()
        }
        if (cs.binlogs.length() != 0) and (err == nil) {
            let cm = &binarylog::ClientMessage { on_client_side: true, message: data.materialize() }
            for binlog in cs.binlogs {
                binlog.log(cs.ctx, cm)
            }
        }
        err = err
        return
    }()
    return err
}

export function (cs: &ClientStream_1).recv_msg(m: any) -> Error {
    if (cs.binlogs.length() != 0) and not cs.server_header_binlogged {
        cs.header()
    }
    let mutable recv_info: &PayloadInfo = nil
    if cs.binlogs.length() != 0 {
        recv_info = &PayloadInfo {}
        defer recv_info.free()
    }
    let err = cs.with_retry(function(a: &CsAttempt) -> Error {
        return a.recv_msg_1(m, recv_info)
    }, cs.commit_attempt_locked)
    if (cs.binlogs.length() != 0) and (err == nil) {
        let sm = &binarylog::ServerMessage { on_client_side: true, message: recv_info.uncompressed_bytes.materialize() }
        for binlog in cs.binlogs {
            binlog.log(cs.ctx, sm)
        }
    }
    if err != nil {
        cs.finish_1(err)
    }
    return err
}

export function (mutable cs: &ClientStream_1).close_send() -> Error {
    if cs.sent_last {
        return nil
    }
    cs.sent_last = true
    let op = function(a: &CsAttempt) -> Error {
        a.transport_stream.write(nil, nil, &transport::WriteOptions { last: true })
        return nil
    }
    cs.with_retry(op, function() {
        cs.buffer_for_retry_locked(0, op, nil)
    })
    if cs.binlogs.length() != 0 {
        let chc = &binarylog::ClientHalfClose { on_client_side: true }
        for binlog in cs.binlogs {
            binlog.log(cs.ctx, chc)
        }
    }
    return nil
}

function (mutable cs: &ClientStream_1).finish_1(mutable err: Error) {
    if err == io::eof {
        err = nil
    }
    cs.mu.lock()
    if cs.finished {
        cs.mu.unlock()
        return
    }
    cs.finished = true
    cs.commit_attempt_locked()
    let attempt_created = cs.attempt != nil
    if attempt_created {
        cs.attempt.finish_1(err)
        if cs.attempt.transport_stream != nil {
            for o in cs.opts {
                o.after(cs.call_info, cs.attempt)
            }
        }
    }
    cs.mu.unlock()
    if cs.binlogs.length() != 0 {
        when err is {
            err_context_canceled | err_context_deadline | err_client_conn_closing => {
                let c = &binarylog::Cancel { on_client_side: true }
                for binlog in cs.binlogs {
                    binlog.log(cs.ctx, c)
                }
            }
            _ => {
                let mutable log_entry = &binarylog::ServerTrailer { on_client_side: true, trailer: cs.trailer(), err: err }
                {
                    let (peer_1, ok) = peer_pkg::from_context(cs.context())
                    if ok {
                        log_entry.peer_addr = peer_1.addr
                    }
                }
                for binlog_1 in cs.binlogs {
                    binlog_1.log(cs.ctx, log_entry)
                }
            }
        }
    }
    if err == nil {
        cs.retry_throttler.successful_rpc()
    }
    if attempt_created {
        end_of_client_stream(cs.cc, err, cs.opts...)
    }
    cs.cancel()
}

function (a: &CsAttempt).send_msg_1(m: any, hdr: [byte], payld: mem::BufferSlice, data_length: integer, payload_length: integer) -> Error {
    let cs = a.cs
    if a.tr_info != nil {
        a.mu.lock()
        if a.tr_info.tr != nil {
            a.tr_info.tr.lazy_log(&Payload { sent: true, msg: m }, true)
        }
        a.mu.unlock()
    }
    {
        let err = a.transport_stream.write(hdr, payld, &transport::WriteOptions { last: not cs.desc.client_streams })
        if err != nil {
            return io::eof
        }
    }
    if a.stats_handler != nil {
        a.stats_handler.handle_rpc(a.ctx, out_payload(true, m, data_length, payload_length, time::now()))
    }
    return nil
}

function (mutable a: &CsAttempt).recv_msg_1(m: any, mutable pay_info: &PayloadInfo) -> Error {
    let mutable cs = a.cs
    if (a.stats_handler != nil) and (pay_info == nil) {
        pay_info = &PayloadInfo {}
        defer pay_info.free()
    }
    if not a.decompressor_set {
        {
            let ct = a.transport_stream.recv_compress()
            if (ct != "") and (ct != encoding::IDENTITY) {
                if (a.decompressor_v0 == nil) or (a.decompressor_v0.type() != ct) {
                    a.decompressor_v0 = nil
                    a.decompressor_v1 = encoding::get_compressor(ct)
                }
                if not accepted_compressor_allows(cs.call_info.accepted_response_compressors, ct) {
                    return status::errorf(codes::INTERNAL, "grpc: peer compressed the response with %q which is not allowed by AcceptCompressors", ct)
                }
            } else {
                a.decompressor_v0 = nil
            }
        }
        a.decompressor_set = true
    }
    {
        let err_1 = recv(&a.parser, cs.codec, a.transport_stream, a.decompressor_v0, m, *cs.call_info.max_receive_message_size, pay_info, a.decompressor_v1, false)
        if err_1 != nil {
            if err_1 == io::eof {
                {
                    let status_err = a.transport_stream.status().err()
                    if status_err != nil {
                        return status_err
                    }
                }
                if not cs.desc.server_streams and not cs.received_first_msg {
                    return status::error_val(codes::INTERNAL, "cardinality violation: received no response message from non-server-streaming RPC")
                }
                return io::eof
            }
            return to_rpc_err(err_1)
        }
    }
    cs.received_first_msg = true
    if a.tr_info != nil {
        a.mu.lock()
        if a.tr_info.tr != nil {
            a.tr_info.tr.lazy_log(&Payload { sent: false, msg: m }, true)
        }
        a.mu.unlock()
    }
    if a.stats_handler != nil {
        a.stats_handler.handle_rpc(a.ctx, &stats::InPayload { client: true, recv_time: time::now(), payload: m, wire_length: pay_info.compressed_length + HEADER_LEN, compressed_length: pay_info.compressed_length, length: pay_info.uncompressed_bytes.len() })
    }
    return nil
}

function (mutable a: &CsAttempt).finish_1(mutable err: Error) {
    a.mu.lock()
    if a.finished {
        a.mu.unlock()
        return
    }
    a.finished = true
    if err == io::eof {
        err = nil
    }
    let mutable tr: metadata::MD = nil
    if a.transport_stream != nil {
        a.transport_stream.close(err)
        tr = a.transport_stream.trailer()
    }
    if a.pick_result.done != nil {
        let mutable br = false
        if a.transport_stream != nil {
            br = a.transport_stream.bytes_received()
        }
        a.pick_result.done(balancer::DoneInfo { err: err, trailer: tr, bytes_sent: a.transport_stream != nil, bytes_received: br, server_load: balancerload::parse(tr) })
    }
    if a.stats_handler != nil {
        a.stats_handler.handle_rpc(a.ctx, &stats::End { client: true, begin_time: a.begin_time, end_time: time::now(), trailer: tr, error: err })
    }
    if (a.tr_info != nil) and (a.tr_info.tr != nil) {
        if err == nil {
            a.tr_info.tr.lazy_printf("RPC: [OK]")
        } else {
            a.tr_info.tr.lazy_printf("RPC: [%v]", err)
            a.tr_info.tr.set_error()
        }
        a.tr_info.tr.finish()
        a.tr_info.tr = nil
    }
    a.mu.unlock()
}

// newNonRetryClientStream creates a ClientStream with the specified transport, on the
// given addrConn.
//
// It's expected that the given transport is either the same one in addrConn, or
// is already closed. To avoid race, transport is specified separately, instead
// of using ac.transport.
//
// Main difference between this and ClientConn.NewStream:
// - no retry
// - no service config (or wait for service config)
// - no tracing or stats
function new_non_retry_client_stream(mutable ctx: context::Context, desc: &StreamDesc, method_1: string, t: transport::ClientTransport, ac: &AddrConn, opts: [CallOption]...) -> (ClientStream, Error) {
    let mutable result_0: ClientStream = nil
    let mutable err: Error = nil
    function() {
        if t == nil {
            (result_0, err) = (nil, errors::new("transport provided is nil"))
            return
        }
        let mutable c = &CallInfo {}
        let (_tmp, cancel) = context::with_cancel(ctx)
        ctx = _tmp
        defer function() {
            if err != nil {
                cancel()
            }
        }()
        for o in opts {
            {
                let mutable err_1 = o.before(c)
                if err_1 != nil {
                    (result_0, err) = (nil, to_rpc_err(err_1))
                    return
                }
            }
        }
        c.max_receive_message_size = get_max_size(nil, c.max_receive_message_size, DEFAULT_CLIENT_MAX_RECEIVE_MESSAGE_SIZE)
        c.max_send_message_size = get_max_size(nil, c.max_send_message_size, DEFAULT_SERVER_MAX_SEND_MESSAGE_SIZE)
        {
            let mutable err_2 = set_call_info_codec(c)
            if err_2 != nil {
                (result_0, err) = (nil, err_2)
                return
            }
        }
        let mutable call_hdr = &transport::CallHdr { host: ac.cc.authority, method: method_1, content_subtype: c.content_subtype }
        let mutable cp: Compressor = nil
        let mutable comp: encoding::Compressor = nil
        {
            let ct = c.compressor_name
            if ct != "" {
                call_hdr.send_compress = ct
                if ct != encoding::IDENTITY {
                    comp = encoding::get_compressor(ct)
                    if comp == nil {
                        (result_0, err) = (nil, status::errorf(codes::INTERNAL, "grpc: Compressor is not installed for requested grpc-encoding %q", ct))
                        return
                    }
                }
            } else if ac.cc.dopts.compressor_v0 != nil {
                call_hdr.send_compress = ac.cc.dopts.compressor_v0.type()
                cp = ac.cc.dopts.compressor_v0
            }
        }
        if c.creds != nil {
            call_hdr.creds = c.creds
        }
        let mutable as_ = &AddrConnStream { call_hdr: call_hdr, ac: ac, ctx: ctx, cancel: cancel, opts: opts, call_info: c, desc: desc, codec: c.codec, send_compressor_v0: cp, send_compressor_v1: comp, decompressor_v0: ac.cc.dopts.dc, transport: t }
        let (s, _tmp_1) = as_.transport.new_stream(as_.ctx, as_.call_hdr, nil)
        err = _tmp_1
        if err != nil {
            err = to_rpc_err(err)
            (result_0, err) = (nil, err)
            return
        }
        as_.transport_stream = s
        as_.parser = Parser { r: s, buffer_pool: ac.dopts.copts.buffer_pool }
        ac.incr_calls_started()
        if desc != unary_stream_desc {
            concurrently { function() {
                ac.mu.lock()
                let ac_ctx = ac.ctx
                ac.mu.unlock()
                wait race {
                    ac_ctx.done().receive() => {
                        as_.finish_1(status::error_val(codes::CANCELED, "grpc: the SubConn is closing"))
                    }
                    ctx.done().receive() => {
                        as_.finish_1(to_rpc_err(ctx.err()))
                    }
                }
            }() }
        }
        (result_0, err) = (&ClientStreamWrapper { ClientStream: as_, desc: desc }, nil)
        return
    }()
    return (result_0, err)
}

struct AddrConnStream {
    transport_stream: &transport::ClientStream,
    ac: &AddrConn,
    call_hdr: &transport::CallHdr,
    cancel: context::CancelFunc,
    opts: [CallOption],
    call_info: &CallInfo,
    transport: transport::ClientTransport,
    ctx: context::Context,
    desc: &StreamDesc,
    codec: BaseCodec,
    send_compressor_v0: Compressor,
    send_compressor_v1: encoding::Compressor,
    decompressor_v0: Decompressor,
    decompressor_v1: encoding::Compressor,
    mu: sync::Mutex,
    parser: Parser,
    sent_last: boolean,
    received_first_msg: boolean,
    decompressor_set: boolean,
    finished: boolean,
}

export function (as_: &AddrConnStream).header() -> (metadata::MD, Error) {
    let (m, err) = as_.transport_stream.header()
    if err != nil {
        as_.finish_1(to_rpc_err(err))
    }
    return (m, err)
}

export function (as_: &AddrConnStream).trailer() -> metadata::MD {
    return as_.transport_stream.trailer()
}

export function (mutable as_: &AddrConnStream).close_send() -> Error {
    if as_.sent_last {
        return nil
    }
    as_.sent_last = true
    as_.transport_stream.write(nil, nil, &transport::WriteOptions { last: true })
    return nil
}

export function (as_: &AddrConnStream).context() -> context::Context {
    return as_.transport_stream.context()
}

export function (mutable as_: &AddrConnStream).send_msg(m: any) -> Error {
    let mutable err: Error = nil
    function() {
        defer function() {
            if (err != nil) and (err != io::eof) {
                as_.finish_1(err)
            }
        }()
        if as_.sent_last {
            err = status::errorf(codes::INTERNAL, "SendMsg called after CloseSend")
            return
        }
        if not as_.desc.client_streams {
            as_.sent_last = true
        }
        let (hdr, data, payload, pf, _tmp) = prepare_msg(m, as_.codec, as_.send_compressor_v0, as_.send_compressor_v1, as_.ac.dopts.copts.buffer_pool)
        err = _tmp
        if err != nil {
            err = err
            return
        }
        defer function() {
            data.free()
            if pf.is_compressed() {
                payload.free()
            }
        }()
        if payload.len() > *as_.call_info.max_send_message_size {
            err = status::errorf(codes::RESOURCE_EXHAUSTED, "trying to send message larger than max (%d vs. %d)", payload.len(), *as_.call_info.max_send_message_size)
            return
        }
        {
            let mutable err_1 = as_.transport_stream.write(hdr, payload, &transport::WriteOptions { last: not as_.desc.client_streams })
            if err_1 != nil {
                err = io::eof
                return
            }
        }
        err = nil
        return
    }()
    return err
}

export function (mutable as_: &AddrConnStream).recv_msg(m: any) -> Error {
    let mutable err: Error = nil
    function() {
        defer function() {
            if err != nil {
                as_.finish_1(err)
            }
        }()
        if not as_.decompressor_set {
            {
                let ct = as_.transport_stream.recv_compress()
                if (ct != "") and (ct != encoding::IDENTITY) {
                    if (as_.decompressor_v0 == nil) or (as_.decompressor_v0.type() != ct) {
                        as_.decompressor_v0 = nil
                        as_.decompressor_v1 = encoding::get_compressor(ct)
                    }
                    if not accepted_compressor_allows(as_.call_info.accepted_response_compressors, ct) {
                        err = status::errorf(codes::INTERNAL, "grpc: peer compressed the response with %q which is not allowed by AcceptCompressors", ct)
                        return
                    }
                } else {
                    as_.decompressor_v0 = nil
                }
            }
            as_.decompressor_set = true
        }
        {
            let err_1 = recv(&as_.parser, as_.codec, as_.transport_stream, as_.decompressor_v0, m, *as_.call_info.max_receive_message_size, nil, as_.decompressor_v1, false)
            if err_1 != nil {
                if err_1 == io::eof {
                    {
                        let status_err = as_.transport_stream.status().err()
                        if status_err != nil {
                            err = status_err
                            return
                        }
                    }
                    if not as_.desc.server_streams and not as_.received_first_msg {
                        err = status::error_val(codes::INTERNAL, "cardinality violation: received no response message from non-server-streaming RPC")
                        return
                    }
                    err = io::eof
                    return
                }
                err = to_rpc_err(err_1)
                return
            }
        }
        as_.received_first_msg = true
        err = nil
        return
    }()
    return err
}

function (mutable as_: &AddrConnStream).finish_1(mutable err: Error) {
    as_.mu.lock()
    if as_.finished {
        as_.mu.unlock()
        return
    }
    as_.finished = true
    if err == io::eof {
        err = nil
    }
    if as_.transport_stream != nil {
        as_.transport_stream.close(err)
    }
    if err != nil {
        as_.ac.incr_calls_failed()
    } else {
        as_.ac.incr_calls_succeeded()
    }
    as_.cancel()
    as_.mu.unlock()
}

// ServerStream defines the server-side behavior of a streaming RPC.
//
// Errors returned from ServerStream methods are compatible with the status
// package.  However, the status code will often not match the RPC status as
// seen by the client application, and therefore, should not be relied upon for
// this purpose.
export interface ServerStream {
    function set_header(metadata::MD) -> Error
    function send_header(metadata::MD) -> Error
    function set_trailer(metadata::MD)
    function context() -> context::Context
    function send_msg(m: any) -> Error
    function recv_msg(m: any) -> Error
}

// serverStream implements a server side Stream.
struct ServerStream_1 {
    ctx: context::Context,
    s: &transport::ServerStream,
    p: Parser,
    codec: BaseCodec,
    desc: &StreamDesc,
    compressor_v0: Compressor,
    compressor_v1: encoding::Compressor,
    decompressor_v0: Decompressor,
    decompressor_v1: encoding::Compressor,
    send_compressor_name: string,
    max_receive_message_size: integer,
    max_send_message_size: integer,
    mu: sync::Mutex,
    tr_info: &TraceInfo,
    stats_handler: stats::Handler,
    binlogs: [binarylog::MethodLogger],
    recv_first_msg: boolean,
    server_header_binlogged: boolean,
}

export function (ss: &ServerStream_1).context() -> context::Context {
    return ss.ctx
}

export function (ss: &ServerStream_1).set_header(md: metadata::MD) -> Error {
    if md.len() == 0 {
        return nil
    }
    let err = imetadata::validate(md)
    if err != nil {
        return status::error_val(codes::INTERNAL, err.error())
    }
    return ss.s.set_header(md)
}

export function (mutable ss: &ServerStream_1).send_header(md: metadata::MD) -> Error {
    let mutable err = imetadata::validate(md)
    if err != nil {
        return status::error_val(codes::INTERNAL, err.error())
    }
    err = ss.s.send_header(md)
    if (ss.binlogs.length() != 0) and not ss.server_header_binlogged {
        let (h, _) = ss.s.header()
        let sh = &binarylog::ServerHeader { header: h }
        ss.server_header_binlogged = true
        for binlog in ss.binlogs {
            binlog.log(ss.ctx, sh)
        }
    }
    return err
}

export function (ss: &ServerStream_1).set_trailer(md: metadata::MD) {
    if md.len() == 0 {
        return
    }
    {
        let err = imetadata::validate(md)
        if err != nil {
            logger.errorf("stream: failed to validate md when setting trailer, err: %v", err)
        }
    }
    ss.s.set_trailer(md)
}

export function (mutable ss: &ServerStream_1).send_msg(m: any) -> Error {
    let mutable err: Error = nil
    function() {
        defer function() {
            if ss.tr_info != nil {
                ss.mu.lock()
                if ss.tr_info.tr != nil {
                    if err == nil {
                        ss.tr_info.tr.lazy_log(&Payload { sent: true, msg: m }, true)
                    } else {
                        ss.tr_info.tr.lazy_log(&FmtStringer { format: "%v", a: ([any]) { err } }, true)
                        ss.tr_info.tr.set_error()
                    }
                }
                ss.mu.unlock()
            }
            if (err != nil) and (err != io::eof) {
                let (st, _) = status::from_error(to_rpc_err(err))
                ss.s.write_status(st)
            }
        }()
        {
            let send_compressors_name = ss.s.send_compress()
            if send_compressors_name != ss.send_compressor_name {
                ss.compressor_v1 = encoding::get_compressor(send_compressors_name)
                ss.send_compressor_name = send_compressors_name
            }
        }
        let (hdr, data, payload, pf, _tmp) = prepare_msg(m, ss.codec, ss.compressor_v0, ss.compressor_v1, ss.p.buffer_pool)
        err = _tmp
        if err != nil {
            err = err
            return
        }
        defer function() {
            data.free()
            if pf.is_compressed() {
                payload.free()
            }
        }()
        let data_len = data.len()
        let payload_len = payload.len()
        if payload_len > ss.max_send_message_size {
            err = status::errorf(codes::RESOURCE_EXHAUSTED, "trying to send message larger than max (%d vs. %d)", payload_len, ss.max_send_message_size)
            return
        }
        {
            let mutable err_1 = ss.s.write(hdr, payload, &transport::WriteOptions { last: false })
            if err_1 != nil {
                err = to_rpc_err(err_1)
                return
            }
        }
        if ss.binlogs.length() != 0 {
            if not ss.server_header_binlogged {
                let (h, _) = ss.s.header()
                let sh = &binarylog::ServerHeader { header: h }
                ss.server_header_binlogged = true
                for binlog in ss.binlogs {
                    binlog.log(ss.ctx, sh)
                }
            }
            let sm = &binarylog::ServerMessage { message: data.materialize() }
            for binlog_1 in ss.binlogs {
                binlog_1.log(ss.ctx, sm)
            }
        }
        if ss.stats_handler != nil {
            ss.stats_handler.handle_rpc(ss.s.context(), out_payload(false, m, data_len, payload_len, time::now()))
        }
        err = nil
        return
    }()
    return err
}

export function (mutable ss: &ServerStream_1).recv_msg(m: any) -> Error {
    let mutable err: Error = nil
    function() {
        defer function() {
            if ss.tr_info != nil {
                ss.mu.lock()
                if ss.tr_info.tr != nil {
                    if err == nil {
                        ss.tr_info.tr.lazy_log(&Payload { sent: false, msg: m }, true)
                    } else if err != io::eof {
                        ss.tr_info.tr.lazy_log(&FmtStringer { format: "%v", a: ([any]) { err } }, true)
                        ss.tr_info.tr.set_error()
                    }
                }
                ss.mu.unlock()
            }
            if (err != nil) and (err != io::eof) {
                let (st, _) = status::from_error(to_rpc_err(err))
                ss.s.write_status(st)
            }
        }()
        let mutable pay_info: &PayloadInfo = nil
        if (ss.stats_handler != nil) or (ss.binlogs.length() != 0) {
            pay_info = &PayloadInfo {}
            defer pay_info.free()
        }
        {
            let mutable err_1 = recv(&ss.p, ss.codec, ss.s, ss.decompressor_v0, m, ss.max_receive_message_size, pay_info, ss.decompressor_v1, true)
            if err_1 != nil {
                if err_1 == io::eof {
                    if ss.binlogs.length() != 0 {
                        let chc = &binarylog::ClientHalfClose {}
                        for binlog in ss.binlogs {
                            binlog.log(ss.ctx, chc)
                        }
                    }
                    if not ss.desc.client_streams and not ss.recv_first_msg {
                        err = status::error_val(codes::INTERNAL, "cardinality violation: received no request message from non-client-streaming RPC")
                        return
                    }
                    err = err_1
                    return
                }
                if err_1 == io::err_unexpected_eof {
                    err_1 = status::error_val(codes::INTERNAL, io::err_unexpected_eof.error())
                }
                err = to_rpc_err(err_1)
                return
            }
        }
        ss.recv_first_msg = true
        if ss.stats_handler != nil {
            ss.stats_handler.handle_rpc(ss.s.context(), &stats::InPayload { recv_time: time::now(), payload: m, length: pay_info.uncompressed_bytes.len(), wire_length: pay_info.compressed_length + HEADER_LEN, compressed_length: pay_info.compressed_length })
        }
        if ss.binlogs.length() != 0 {
            let cm = &binarylog::ClientMessage { message: pay_info.uncompressed_bytes.materialize() }
            for binlog_1 in ss.binlogs {
                binlog_1.log(ss.ctx, cm)
            }
        }
        if ss.desc.client_streams {
            err = nil
            return
        }
        {
            let mutable err_2 = recv(&ss.p, ss.codec, ss.s, ss.decompressor_v0, m, ss.max_receive_message_size, nil, ss.decompressor_v1, true)
            if err_2 == io::eof {
                err = nil
                return
            } else if err_2 != nil {
                err = err_2
                return
            }
        }
        err = status::error_val(codes::INTERNAL, "cardinality violation: received multiple request messages for non-client-streaming RPC")
        return
    }()
    return err
}

// MethodFromServerStream returns the method string for the input stream.
// The returned string is in the format of "/service/method".
export function method_from_server_stream(stream: ServerStream) -> (string, boolean) {
    return method(stream.context())
}

// prepareMsg returns the hdr, payload and data using the compressors passed or
// using the passed preparedmsg. The returned boolean indicates whether
// compression was made and therefore whether the payload needs to be freed in
// addition to the returned data. Freeing the payload if the returned boolean is
// false can lead to undefined behavior.
function prepare_msg(m: any, codec: BaseCodec, cp: Compressor, comp: encoding::Compressor, pool: mem::BufferPool) -> ([byte], mem::BufferSlice, mem::BufferSlice, PayloadFormat, Error) {
    let mutable hdr: [byte] = nil
    _ = hdr
    let mutable data: mem::BufferSlice = nil
    _ = data
    let mutable payload: mem::BufferSlice = nil
    _ = payload
    let mutable pf: PayloadFormat = 0
    _ = pf
    let mutable err: Error = nil
    _ = err
    {
        let (prepared_msg, ok) = try_as<&PreparedMsg>(m)
        if ok {
            return (prepared_msg.hdr, prepared_msg.encoded_data, prepared_msg.payload, prepared_msg.pf, nil)
        }
    }
    (data, err) = encode(codec, m)
    if err != nil {
        return (nil, nil, nil, 0, err)
    }
    let (comp_data, _tmp, _tmp_1) = compress(data, cp, comp, pool)
    pf = _tmp
    err = _tmp_1
    if err != nil {
        data.free()
        return (nil, nil, nil, 0, err)
    }
    (hdr, payload) = msg_header(data, comp_data, pf)
    return (hdr, data, payload, pf, nil)
}
