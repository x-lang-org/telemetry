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
import net
import net.http
import reflect
import runtime
import runtime.pprof
import strings
import sync
import sync.atomic
import time
import "google.golang.org/grpc/codes"
import "google.golang.org/grpc/credentials"
import "google.golang.org/grpc/encoding"
import "google.golang.org/grpc/encoding/proto"
import "google.golang.org/grpc/experimental/stats" as estats
import "google.golang.org/grpc/grpclog"
import "google.golang.org/grpc/internal"
import "google.golang.org/grpc/internal/binarylog"
import "google.golang.org/grpc/internal/channelz"
import "google.golang.org/grpc/internal/envconfig"
import "google.golang.org/grpc/internal/grpcsync"
import "google.golang.org/grpc/internal/grpcutil"
import "google.golang.org/grpc/internal/stats" as istats
import "google.golang.org/grpc/internal/transport"
import "google.golang.org/grpc/keepalive"
import "google.golang.org/grpc/mem"
import "google.golang.org/grpc/metadata"
import "google.golang.org/grpc/peer" as peer_pkg
import "google.golang.org/grpc/stats"
import "google.golang.org/grpc/status"
import "google.golang.org/grpc/tap"

const DEFAULT_SERVER_MAX_RECEIVE_MESSAGE_SIZE = 1024 * 1024 * 4
const DEFAULT_SERVER_MAX_SEND_MESSAGE_SIZE = math::MAX_INT32
// Server transports are tracked in a map which is keyed on listener
// address. For regular gRPC traffic, connections are accepted in Serve()
// through a call to Accept(), and we use the actual listener address as key
// when we add it to the map. But for connections received through
// ServeHTTP(), we do not have a listener and hence use this dummy value.
const LISTENER_ADDRESS_FOR_SERVE_HTTP = "listenerAddressForServeHTTP"

function init() {
    internal::get_server_credentials = function(srv: &Server) -> credentials::TransportCredentials {
        return srv.opts.creds
    }
    internal::is_registered_method = function(srv_1: &Server, method_1: string) -> boolean {
        return srv_1.is_registered_method(method_1)
    }
    internal::server_from_context = server_from_context
    internal::add_global_server_options = function(opt: [ServerOption]...) {
        global_server_options = global_server_options.extend(opt)
    }
    internal::clear_global_server_options = function() {
        global_server_options = nil
    }
    internal::binary_logger = binary_logger
    internal::join_server_options = new_join_server_option
    internal::buffer_pool = buffer_pool
    internal::metrics_recorder_for_server = function(srv_2: &Server) -> estats::MetricsRecorder {
        return istats::new_metrics_recorder_list(srv_2.opts.stats_handlers)
    }
    internal::xds_filter_wrapper_option = xds_filter_wrapper_option
}

let status_ok = status::new(codes::OK, "")

let logger = grpclog::component("core")

// MethodHandler is a function type that processes a unary RPC method call.
export type MethodHandler = (srv: any, ctx: context::Context, dec: (any) -> Error, interceptor: UnaryServerInterceptor) -> (any, Error)

// MethodDesc represents an RPC service's method specification.
export struct MethodDesc {
    export method_name: string `json:"MethodName" xml:"MethodName,xdefault"`,
    export handler: MethodHandler `json:"Handler" xml:"Handler,xdefault"`,
}

// ServiceDesc represents an RPC service's specification.
export struct ServiceDesc {
    export service_name: string `json:"ServiceName" xml:"ServiceName,xdefault"`,
    export handler_type: any `json:"HandlerType" xml:"HandlerType,xdefault"`,
    export methods: [MethodDesc] `json:"Methods" xml:"Methods,xdefault"`,
    export streams: [StreamDesc] `json:"Streams" xml:"Streams,xdefault"`,
    export metadata: any `json:"Metadata" xml:"Metadata,xdefault"`,
}

// serviceInfo wraps information about a service. It is very similar to
// ServiceDesc and is constructed from it for internal purposes.
struct ServiceInfo_1 {
    service_impl: any,
    streams: {string: &StreamDesc},
    mdata: any,
}

// Server is a gRPC server to serve RPC requests.
export struct Server {
    opts: ServerOptions,
    stats_handler: stats::Handler,
    mu: sync::Mutex,
    lis: {net::Listener: boolean},
    conns: {string: {transport::ServerTransport: boolean}},
    serve_field: boolean,
    drain: boolean,
    cv: &sync::Cond,
    services: {string: &ServiceInfo_1},
    events: TraceEventLog,
    quit: &grpcsync::Event,
    done: &grpcsync::Event,
    channelz_remove_once: sync::Once,
    serve_wg: sync::WaitGroup,
    handlers_wg: sync::WaitGroup,
    channelz: &channelz::Server,
    server_worker_channel: Channel<() -> unit>,
    server_worker_channel_close: () -> unit,
}

struct ServerOptions {
    creds: credentials::TransportCredentials,
    codec: BaseCodec,
    cp: Compressor,
    dc: Decompressor,
    unary_int: UnaryServerInterceptor,
    stream_int: StreamServerInterceptor,
    chain_unary_ints: [UnaryServerInterceptor],
    chain_stream_ints: [StreamServerInterceptor],
    binary_logger: binarylog::Logger,
    in_tap_handle: tap::ServerInHandle,
    stats_handlers: [stats::Handler],
    max_concurrent_streams: uint32,
    max_receive_message_size: integer,
    max_send_message_size: integer,
    unknown_stream_desc: &StreamDesc,
    keepalive_params: keepalive::ServerParameters,
    keepalive_policy: keepalive::EnforcementPolicy,
    initial_window_size: int32,
    initial_conn_window_size: int32,
    write_buffer_size: integer,
    read_buffer_size: integer,
    shared_write_buffer: boolean,
    connection_timeout: time::Duration,
    max_header_list_size: &uint32,
    header_table_size: &uint32,
    num_server_workers: uint32,
    buffer_pool: mem::BufferPool,
    wait_for_handlers: boolean,
    static_window_size: boolean,
    stream_wrapper: (ServerStream) -> (ServerStream, Error),
}

let default_server_options = ServerOptions { max_concurrent_streams: math::MAX_UINT32, max_receive_message_size: DEFAULT_SERVER_MAX_RECEIVE_MESSAGE_SIZE, max_send_message_size: DEFAULT_SERVER_MAX_SEND_MESSAGE_SIZE, connection_timeout: 120 * time::SECOND, write_buffer_size: DEFAULT_WRITE_BUF_SIZE, shared_write_buffer: true, read_buffer_size: DEFAULT_READ_BUF_SIZE, buffer_pool: mem::default_buffer_pool() }

let mutable global_server_options: [ServerOption]

// A ServerOption sets options such as credentials, codec and keepalive parameters, etc.
export interface ServerOption {
    private function apply(&ServerOptions)
}

// EmptyServerOption does not alter the server configuration. It can be embedded
// in another structure to build custom server options.
//
// # Experimental
//
// Notice: This type is EXPERIMENTAL and may be changed or removed in a
// later release.
export struct EmptyServerOption {
}

function (self_recv: EmptyServerOption).apply(_: &ServerOptions) {
}

// funcServerOption wraps a function that modifies serverOptions into an
// implementation of the ServerOption interface.
struct FuncServerOption {
    f: (&ServerOptions) -> unit,
}

function (fdo: &FuncServerOption).apply(do: &ServerOptions) {
    fdo.f(do)
}

function new_func_server_option(f: (&ServerOptions) -> unit) -> &FuncServerOption {
    return &FuncServerOption { f: f }
}

// joinServerOption provides a way to combine arbitrary number of server
// options into one.
struct JoinServerOption {
    opts: [ServerOption],
}

function (mdo: &JoinServerOption).apply(do: &ServerOptions) {
    for opt in mdo.opts {
        opt.apply(do)
    }
}

function new_join_server_option(opts: [ServerOption]...) -> ServerOption {
    return &JoinServerOption { opts: opts }
}

// SharedWriteBuffer allows reusing per-connection transport write buffer.
// If this option is set to true every connection will release the buffer after
// flushing the data on the wire.
//
// Deprecated: shared write buffer is enabled by default. SharedWriteBuffer
// will be removed in a future release.
export function shared_write_buffer(val: boolean) -> ServerOption {
    return new_func_server_option(function(mutable o: &ServerOptions) {
        o.shared_write_buffer = val
    })
}

// WriteBufferSize determines how much data can be batched before doing a write
// on the wire. The default value for this buffer is 32KB. Zero or negative
// values will disable the write buffer such that each write will be on underlying
// connection. Note: A Send call may not directly translate to a write.
export function write_buffer_size(s: integer) -> ServerOption {
    return new_func_server_option(function(mutable o: &ServerOptions) {
        o.write_buffer_size = s
    })
}

// ReadBufferSize lets you set the size of read buffer, this determines how much
// data can be read at most for one read syscall. The default value for this
// buffer is 32KB. Zero or negative values will disable read buffer for a
// connection so data framer can access the underlying conn directly.
export function read_buffer_size(s: integer) -> ServerOption {
    return new_func_server_option(function(mutable o: &ServerOptions) {
        o.read_buffer_size = s
    })
}

// InitialWindowSize returns a ServerOption that sets window size for stream.
// The lower bound for window size is 64K and any value smaller than that will be ignored.
export function initial_window_size(s: int32) -> ServerOption {
    return new_func_server_option(function(mutable o: &ServerOptions) {
        o.initial_window_size = s
        o.static_window_size = true
    })
}

// InitialConnWindowSize returns a ServerOption that sets window size for a connection.
// The lower bound for window size is 64K and any value smaller than that will be ignored.
export function initial_conn_window_size(s: int32) -> ServerOption {
    return new_func_server_option(function(mutable o: &ServerOptions) {
        o.initial_conn_window_size = s
        o.static_window_size = true
    })
}

// StaticStreamWindowSize returns a ServerOption to set the initial stream
// window size to the value provided and disables dynamic flow control.
// The lower bound for window size is 64K and any value smaller than that
// will be ignored.
//
// Note that this also disables dynamic flow control for the connection,
// falling back to a default static connection-level window of 64KB. To
// use a larger connection-level window, you must also use the
// [StaticConnWindowSize] ServerOption.
//
// Most users should not configure static flow control windows unless
// operating in a memory-constrained environment.
export function static_stream_window_size(s: int32) -> ServerOption {
    return new_func_server_option(function(mutable o: &ServerOptions) {
        o.initial_window_size = s
        o.static_window_size = true
    })
}

// StaticConnWindowSize returns a ServerOption to set the initial connection
// window size to the value provided and disables dynamic flow control.
// The lower bound for window size is 64K and any value smaller than that
// will be ignored.
//
// Note that this also disables dynamic flow control for individual streams,
// falling back to a default static connection-level window of 64KB. To
// explicitly configure the stream-level window size, you must also use the
// [StaticStreamWindowSize] ServerOption.
//
// Most users should not configure static flow control windows unless
// operating in a memory-constrained environment.
export function static_conn_window_size(s: int32) -> ServerOption {
    return new_func_server_option(function(mutable o: &ServerOptions) {
        o.initial_conn_window_size = s
        o.static_window_size = true
    })
}

// KeepaliveParams returns a ServerOption that sets keepalive and max-age parameters for the server.
export function keepalive_params(mutable kp: keepalive::ServerParameters) -> ServerOption {
    if (kp.time > 0) and (kp.time < internal::keepalive_min_server_ping_time) {
        logger.warning("Adjusting keepalive ping interval to minimum period of 1s")
        kp.time = internal::keepalive_min_server_ping_time
    }
    return new_func_server_option(function(mutable o: &ServerOptions) {
        o.keepalive_params = kp
    })
}

// KeepaliveEnforcementPolicy returns a ServerOption that sets keepalive enforcement policy for the server.
export function keepalive_enforcement_policy(kep: keepalive::EnforcementPolicy) -> ServerOption {
    return new_func_server_option(function(mutable o: &ServerOptions) {
        o.keepalive_policy = kep
    })
}

// CustomCodec returns a ServerOption that sets a codec for message marshaling and unmarshaling.
//
// This will override any lookups by content-subtype for Codecs registered with RegisterCodec.
//
// Deprecated: register codecs using encoding.RegisterCodec. The server will
// automatically use registered codecs based on the incoming requests' headers.
// See also
// https://github.com/grpc/grpc-go/blob/master/Documentation/encoding.md#using-a-codec.
// Will be supported throughout 1.x.
export function custom_codec(codec: Codec) -> ServerOption {
    return new_func_server_option(function(mutable o: &ServerOptions) {
        o.codec = new_codec_v0_bridge(codec)
    })
}

// ForceServerCodec returns a ServerOption that sets a codec for message
// marshaling and unmarshaling.
//
// This will override any lookups by content-subtype for Codecs registered
// with RegisterCodec.
//
// See Content-Type on
// https://github.com/grpc/grpc/blob/master/doc/PROTOCOL-HTTP2.md#requests for
// more details. Also see the documentation on RegisterCodec and
// CallContentSubtype for more details on the interaction between encoding.Codec
// and content-subtype.
//
// This function is provided for advanced users; prefer to register codecs
// using encoding.RegisterCodec.
// The server will automatically use registered codecs based on the incoming
// requests' headers. See also
// https://github.com/grpc/grpc-go/blob/master/Documentation/encoding.md#using-a-codec.
// Will be supported throughout 1.x.
//
// # Experimental
//
// Notice: This API is EXPERIMENTAL and may be changed or removed in a
// later release.
export function force_server_codec(codec: encoding::Codec) -> ServerOption {
    return new_func_server_option(function(mutable o: &ServerOptions) {
        o.codec = new_codec_v1_bridge(codec)
    })
}

// ForceServerCodecV2 is the equivalent of ForceServerCodec, but for the new
// CodecV2 interface.
//
// Will be supported throughout 1.x.
//
// # Experimental
//
// Notice: This API is EXPERIMENTAL and may be changed or removed in a
// later release.
export function force_server_codec_v2(codec_v2: encoding::CodecV2) -> ServerOption {
    return new_func_server_option(function(mutable o: &ServerOptions) {
        o.codec = codec_v2
    })
}

// RPCCompressor returns a ServerOption that sets a compressor for outbound
// messages.  For backward compatibility, all outbound messages will be sent
// using this compressor, regardless of incoming message compression.  By
// default, server messages will be sent using the same compressor with which
// request messages were sent.
//
// Deprecated: use encoding.RegisterCompressor instead. Will be supported
// throughout 1.x.
export function rpc_compressor(cp: Compressor) -> ServerOption {
    return new_func_server_option(function(mutable o: &ServerOptions) {
        o.cp = cp
    })
}

// RPCDecompressor returns a ServerOption that sets a decompressor for inbound
// messages.  It has higher priority than decompressors registered via
// encoding.RegisterCompressor.
//
// Deprecated: use encoding.RegisterCompressor instead. Will be supported
// throughout 1.x.
export function rpc_decompressor(dc: Decompressor) -> ServerOption {
    return new_func_server_option(function(mutable o: &ServerOptions) {
        o.dc = dc
    })
}

// MaxMsgSize returns a ServerOption to set the max message size in bytes the server can receive.
// If this is not set, gRPC uses the default limit.
//
// Deprecated: use MaxRecvMsgSize instead. Will be supported throughout 1.x.
export function max_msg_size(m: integer) -> ServerOption {
    return max_recv_msg_size(m)
}

// MaxRecvMsgSize returns a ServerOption to set the max message size in bytes the server can receive.
// If this is not set, gRPC uses the default 4MB.
export function max_recv_msg_size(m: integer) -> ServerOption {
    return new_func_server_option(function(mutable o: &ServerOptions) {
        o.max_receive_message_size = m
    })
}

// MaxSendMsgSize returns a ServerOption to set the max message size in bytes the server can send.
// If this is not set, gRPC uses the default `math.MaxInt32`.
export function max_send_msg_size(m: integer) -> ServerOption {
    return new_func_server_option(function(mutable o: &ServerOptions) {
        o.max_send_message_size = m
    })
}

// MaxConcurrentStreams returns a ServerOption that will apply a limit on the number
// of concurrent streams to each ServerTransport.
export function max_concurrent_streams(mutable n: uint32) -> ServerOption {
    if n == 0 {
        n = math::MAX_UINT32
    }
    return new_func_server_option(function(mutable o: &ServerOptions) {
        o.max_concurrent_streams = n
    })
}

// Creds returns a ServerOption that sets credentials for server connections.
export function creds(c: credentials::TransportCredentials) -> ServerOption {
    return new_func_server_option(function(mutable o: &ServerOptions) {
        o.creds = c
    })
}

// UnaryInterceptor returns a ServerOption that sets the UnaryServerInterceptor for the
// server. Only one unary interceptor can be installed. The construction of multiple
// interceptors (e.g., chaining) can be implemented at the caller.
export function unary_interceptor(i: UnaryServerInterceptor) -> ServerOption {
    return new_func_server_option(function(mutable o: &ServerOptions) {
        if o.unary_int != nil {
            panic("The unary server interceptor was already set and may not be reset.")
        }
        o.unary_int = i
    })
}

// ChainUnaryInterceptor returns a ServerOption that specifies the chained interceptor
// for unary RPCs. The first interceptor will be the outer most,
// while the last interceptor will be the inner most wrapper around the real call.
// All unary interceptors added by this method will be chained.
export function chain_unary_interceptor(interceptors: [UnaryServerInterceptor]...) -> ServerOption {
    return new_func_server_option(function(mutable o: &ServerOptions) {
        o.chain_unary_ints = o.chain_unary_ints.extend(interceptors)
    })
}

// StreamInterceptor returns a ServerOption that sets the StreamServerInterceptor for the
// server. Only one stream interceptor can be installed.
export function stream_interceptor(i: StreamServerInterceptor) -> ServerOption {
    return new_func_server_option(function(mutable o: &ServerOptions) {
        if o.stream_int != nil {
            panic("The stream server interceptor was already set and may not be reset.")
        }
        o.stream_int = i
    })
}

// ChainStreamInterceptor returns a ServerOption that specifies the chained interceptor
// for streaming RPCs. The first interceptor will be the outer most,
// while the last interceptor will be the inner most wrapper around the real call.
// All stream interceptors added by this method will be chained.
export function chain_stream_interceptor(interceptors: [StreamServerInterceptor]...) -> ServerOption {
    return new_func_server_option(function(mutable o: &ServerOptions) {
        o.chain_stream_ints = o.chain_stream_ints.extend(interceptors)
    })
}

// InTapHandle returns a ServerOption that sets the tap handle for all the server
// transport to be created. Only one can be installed.
//
// # Experimental
//
// Notice: This API is EXPERIMENTAL and may be changed or removed in a
// later release.
export function in_tap_handle(h: tap::ServerInHandle) -> ServerOption {
    return new_func_server_option(function(mutable o: &ServerOptions) {
        if o.in_tap_handle != nil {
            panic("The tap handle was already set and may not be reset.")
        }
        o.in_tap_handle = h
    })
}

// StatsHandler returns a ServerOption that sets the stats handler for the server.
export function stats_handler(h: stats::Handler) -> ServerOption {
    return new_func_server_option(function(mutable o: &ServerOptions) {
        if h == nil {
            logger.error("ignoring nil parameter in grpc.StatsHandler ServerOption")
            return
        }
        o.stats_handlers = o.stats_handlers.appending(h)
    })
}

// binaryLogger returns a ServerOption that can set the binary logger for the
// server.
function binary_logger(bl: binarylog::Logger) -> ServerOption {
    return new_func_server_option(function(mutable o: &ServerOptions) {
        o.binary_logger = bl
    })
}

// UnknownServiceHandler returns a ServerOption that allows for adding a custom
// unknown service handler. The provided method is a bidi-streaming RPC service
// handler that will be invoked instead of returning the "unimplemented" gRPC
// error whenever a request is received for an unregistered service or method.
// The handling function and stream interceptor (if set) have full access to
// the ServerStream, including its Context.
export function unknown_service_handler(stream_handler: StreamHandler) -> ServerOption {
    return new_func_server_option(function(mutable o: &ServerOptions) {
        o.unknown_stream_desc = &StreamDesc { stream_name: "unknown_service_handler", handler: stream_handler, client_streams: true, server_streams: true }
    })
}

// ConnectionTimeout returns a ServerOption that sets the timeout for
// connection establishment (up to and including HTTP/2 handshaking) for all
// new connections.  If this is not set, the default is 120 seconds.  A zero or
// negative value will result in an immediate timeout.
//
// # Experimental
//
// Notice: This API is EXPERIMENTAL and may be changed or removed in a
// later release.
export function connection_timeout(d: time::Duration) -> ServerOption {
    return new_func_server_option(function(mutable o: &ServerOptions) {
        o.connection_timeout = d
    })
}

// MaxHeaderListSizeServerOption is a ServerOption that sets the max
// (uncompressed) size of header list that the server is prepared to accept.
export struct MaxHeaderListSizeServerOption {
    export max_header_list_size: uint32 `json:"MaxHeaderListSize" xml:"MaxHeaderListSize,xdefault"`,
}

function (o: MaxHeaderListSizeServerOption).apply(mutable so: &ServerOptions) {
    so.max_header_list_size = &o.max_header_list_size
}

// MaxHeaderListSize returns a ServerOption that sets the max (uncompressed) size
// of header list that the server is prepared to accept.
export function max_header_list_size(s: uint32) -> ServerOption {
    return MaxHeaderListSizeServerOption { max_header_list_size: s }
}

// HeaderTableSize returns a ServerOption that sets the size of dynamic
// header table for stream.
//
// # Experimental
//
// Notice: This API is EXPERIMENTAL and may be changed or removed in a
// later release.
export function header_table_size(s: uint32) -> ServerOption {
    return new_func_server_option(function(mutable o: &ServerOptions) {
        o.header_table_size = &s
    })
}

// NumStreamWorkers returns a ServerOption that sets the number of worker
// goroutines that should be used to process incoming streams. Setting this to
// zero (default) will disable workers and spawn a new goroutine for each
// stream.
//
// # Experimental
//
// Notice: This API is EXPERIMENTAL and may be changed or removed in a
// later release.
export function num_stream_workers(num_server_workers: uint32) -> ServerOption {
    return new_func_server_option(function(mutable o: &ServerOptions) {
        o.num_server_workers = num_server_workers
    })
}

// WaitForHandlers cause Stop to wait until all outstanding method handlers have
// exited before returning.  If false, Stop will return as soon as all
// connections have closed, but method handlers may still be running. By
// default, Stop does not wait for method handlers to return.
//
// # Experimental
//
// Notice: This API is EXPERIMENTAL and may be changed or removed in a
// later release.
export function wait_for_handlers(w: boolean) -> ServerOption {
    return new_func_server_option(function(mutable o: &ServerOptions) {
        o.wait_for_handlers = w
    })
}

function buffer_pool(buffer_pool_1: mem::BufferPool) -> ServerOption {
    return new_func_server_option(function(mutable o: &ServerOptions) {
        o.buffer_pool = buffer_pool_1
    })
}

// xdsFilterWrapperOption returns a ServerOption that sets the server-level
// stream wrapper (used internally by xDS server filters).
function xds_filter_wrapper_option(w: (ServerStream) -> (ServerStream, Error)) -> ServerOption {
    return new_func_server_option(function(mutable o: &ServerOptions) {
        o.stream_wrapper = w
    })
}

// serverWorkerResetThreshold defines how often the stack must be reset. Every
// N requests, by spawning a new goroutine in its place, a worker can reset its
// stack so that large stacks don't live in memory forever. 2^16 should allow
// each goroutine stack to live for at least a few seconds in a typical
// workload (assuming a QPS of a few thousand requests/sec).
const SERVER_WORKER_RESET_THRESHOLD = 1 << 16

// serverWorker blocks on a *transport.ServerStream channel forever and waits
// for data to be fed by serveStreams. This allows multiple requests to be
// processed by the same goroutine, removing the need for expensive stack
// re-allocations (see the runtime.morestack problem [1]).
//
// [1] https://github.com/golang/go/issues/18138
function (s: &Server).server_worker() {
    {
        let mutable completed = 0
        while completed < SERVER_WORKER_RESET_THRESHOLD {
            let (f, ok) = s.server_worker_channel.receive()
            if not ok {
                return
            }
            f()
            completed += 1
        }
    }
    concurrently { s.server_worker() }
}

// initServerWorkers creates worker goroutines and a channel to process incoming
// connections to reduce the time spent overall on runtime.morestack.
function (mutable s: &Server).init_server_workers() {
    s.server_worker_channel = Channel<() -> unit>::new()
    s.server_worker_channel_close = sync::once_func(function() {
        close(s.server_worker_channel)
    })
    {
        let mutable i = (0 as uint32)
        while i < s.opts.num_server_workers {
            concurrently { s.server_worker() }
            i += 1
        }
    }
}

// NewServer creates a gRPC server which has no service registered and has not
// started to accept requests yet.
export function new_server(opt: [ServerOption]...) -> &Server {
    let opts = default_server_options
    for o in global_server_options {
        o.apply(&opts)
    }
    for o_1 in opt {
        o_1.apply(&opts)
    }
    let mutable s = &Server { lis: ({net::Listener: boolean})::new(), opts: opts, stats_handler: istats::new_combined_handler(opts.stats_handlers...), conns: ({string: {transport::ServerTransport: boolean}})::new(), services: ({string: &ServiceInfo_1})::new(), quit: grpcsync::new_event(), done: grpcsync::new_event(), channelz: channelz::register_server("") }
    chain_unary_server_interceptors(s)
    chain_stream_server_interceptors(s)
    s.cv = sync::new_cond(&s.mu)
    if enable_tracing {
        let (_, file, line, _) = runtime::caller(1)
        s.events = new_trace_event_log("grpc.Server", fmt::sprintf("%s:%d", file, line))
    }
    if s.opts.num_server_workers > 0 {
        s.init_server_workers()
    }
    channelz::info(logger, s.channelz, "Server created")
    return s
}

// printf records an event in s's event log, unless s has been stopped.
// REQUIRES s.mu is held.
function (s: &Server).printf_1(format: string, a: [any]...) {
    if s.events != nil {
        s.events.printf(format, a...)
    }
}

// errorf records an error in s's event log, unless s has been stopped.
// REQUIRES s.mu is held.
function (s: &Server).errorf_1(format: string, a: [any]...) {
    if s.events != nil {
        s.events.errorf(format, a...)
    }
}

// ServiceRegistrar wraps a single method that supports service registration. It
// enables users to pass concrete types other than grpc.Server to the service
// registration methods exported by the IDL generated code.
export interface ServiceRegistrar {
    function register_service(desc: &ServiceDesc, impl: any)
}

// RegisterService registers a service and its implementation to the gRPC
// server. It is called from the IDL generated code. This must be called before
// invoking Serve. If ss is non-nil (for legacy code), its type is checked to
// ensure it implements sd.HandlerType.
export function (s: &Server).register_service(sd: &ServiceDesc, ss: any) {
    if ss != nil {
        let ht = reflect::type_of(sd.handler_type).elem()
        let st = reflect::type_of(ss)
        if not st.implements(ht) {
            logger.fatalf("grpc: Server.RegisterService found the handler of type %v that does not satisfy %v", st, ht)
        }
    }
    s.register(sd, ss)
}

function (mutable s: &Server).register(sd: &ServiceDesc, ss: any) {
    s.mu.lock()
    defer s.mu.unlock()
    s.printf_1("RegisterService(%q)", sd.service_name)
    if s.serve_field {
        logger.fatalf("grpc: Server.RegisterService after Server.Serve for %q", sd.service_name)
    }
    {
        let (_, ok) = s.services[sd.service_name]
        if ok {
            logger.fatalf("grpc: Server.RegisterService found duplicate service registration for %q", sd.service_name)
        }
    }
    let mutable info = &ServiceInfo_1 { service_impl: ss, streams: ({string: &StreamDesc})::new(), mdata: sd.metadata }
    for i in 0..<sd.streams.length() {
        let d = &sd.streams[i]
        info.streams[d.stream_name] = d
    }
    for i_1 in 0..<sd.methods.length() {
        let d_1 = &sd.methods[i_1]
        info.streams[d_1.method_name] = &StreamDesc { stream_name: d_1.method_name, handler: s.wrap_unary_handler(d_1), server_streams: false, client_streams: false }
    }
    s.services[sd.service_name] = info
}

// MethodInfo contains the information of an RPC including its method name and type.
export struct MethodInfo {
    export name: string `json:"Name" xml:"Name,xdefault"`,
    export is_client_stream: boolean `json:"IsClientStream" xml:"IsClientStream,xdefault"`,
    export is_server_stream: boolean `json:"IsServerStream" xml:"IsServerStream,xdefault"`,
}

// ServiceInfo contains unary RPC method info, streaming RPC method info and metadata for a service.
export struct ServiceInfo {
    export methods: [MethodInfo] `json:"Methods" xml:"Methods,xdefault"`,
    export metadata: any `json:"Metadata" xml:"Metadata,xdefault"`,
}

// GetServiceInfo returns a map from service names to ServiceInfo.
// Service names include the package names, in the form of <package>.<service>.
export function (s: &Server).get_service_info() -> {string: ServiceInfo} {
    let mutable ret = ({string: ServiceInfo})::new()
    for (n, srv) in s.services {
        let mutable methods = ([MethodInfo])::with_capacity(srv.streams.length())
        for (m, d) in srv.streams {
            if not d.client_streams and not d.server_streams {
                methods = methods.appending(MethodInfo { name: m, is_client_stream: false, is_server_stream: false })
            }
        }
        for (m_1, d_1) in srv.streams {
            if d_1.client_streams or d_1.server_streams {
                methods = methods.appending(MethodInfo { name: m_1, is_client_stream: d_1.client_streams, is_server_stream: d_1.server_streams })
            }
        }
        ret[n] = ServiceInfo { methods: methods, metadata: srv.mdata }
    }
    return ret
}

// ErrServerStopped indicates that the operation is now illegal because of
// the server being stopped.
export let err_server_stopped = errors::new("grpc: the server has been stopped")

struct ListenSocket {
    export Listener: net::Listener,
    channelz: &channelz::Socket,
}

export function (recv_target: ListenSocket).accept() -> (net::Conn, Error) {
    return recv_target.Listener.accept()
}

export function (recv_target: ListenSocket).addr() -> net::Addr {
    return recv_target.Listener.addr()
}

export function (l: &ListenSocket).close() -> Error {
    let err = l.Listener.close()
    channelz::remove_entry(l.channelz.id)
    channelz::info(logger, l.channelz, "ListenSocket deleted")
    return err
}

// Serve accepts incoming connections on the listener lis, creating a new
// ServerTransport and service goroutine for each. The service goroutines
// read gRPC requests and then call the registered handlers to reply to them.
// Serve returns when lis.Accept fails with fatal errors.  lis will be closed when
// this method returns.
// Serve will return a non-nil error unless Stop or GracefulStop is called.
//
// Note: All supported releases of Go (as of December 2023) override the OS
// defaults for TCP keepalive time and interval to 15s. To enable TCP keepalive
// with OS defaults for keepalive time and interval, callers need to do the
// following two things:
//   - pass a net.Listener created by calling the Listen method on a
//     net.ListenConfig with the `KeepAlive` field set to a negative value. This
//     will result in the Go standard library not overriding OS defaults for TCP
//     keepalive interval and time. But this will also result in the Go standard
//     library not enabling TCP keepalives by default.
//   - override the Accept method on the passed in net.Listener and set the
//     SO_KEEPALIVE socket option to enable TCP keepalives, with OS defaults.
export function (mutable s: &Server).serve(lis: net::Listener) -> Error {
    s.mu.lock()
    s.printf_1("serving")
    s.serve_field = true
    if s.lis == nil {
        s.mu.unlock()
        lis.close()
        return err_server_stopped
    }
    s.serve_wg.add(1)
    defer function() {
        s.serve_wg.done()
        if s.quit.has_fired() {
            s.done.done().receive()
        }
    }()
    let ls = &ListenSocket { Listener: lis, channelz: channelz::register_socket(&channelz::Socket { socket_type: channelz::SOCKET_TYPE_LISTEN, parent: s.channelz, ref_name: lis.addr().string(), local_addr: lis.addr(), socket_options: channelz::get_socket_option(lis) }) }
    s.lis[ls] = true
    defer function() {
        s.mu.lock()
        if (s.lis != nil) and s.lis[ls] {
            ls.close()
            s.lis.remove(ls)
        }
        s.mu.unlock()
    }()
    s.mu.unlock()
    channelz::info(logger, ls.channelz, "ListenSocket created")
    let mutable temp_delay: time::Duration = 0
    loop {
        let (raw_conn, err) = lis.accept()
        if err != nil {
            {
                let (ne, ok) = try_as<interface { function temporary() -> boolean }>(err)
                if ok and ne.temporary() {
                    if temp_delay == 0 {
                        temp_delay = 5 * time::MILLISECOND
                    } else {
                        temp_delay *= 2
                        temp_delay = min(temp_delay, 1 * time::SECOND)
                    }
                    s.mu.lock()
                    s.printf_1("Accept error: %v; retrying in %v", err, temp_delay)
                    s.mu.unlock()
                    let timer = time::new_timer(temp_delay)
                    wait race {
                        timer.c.receive() => {
                        }
                        s.quit.done().receive() => {
                            timer.stop()
                            return nil
                        }
                    }
                    continue
                }
            }
            s.mu.lock()
            s.printf_1("done serving; Accept = %v", err)
            s.mu.unlock()
            if s.quit.has_fired() {
                return nil
            }
            return err
        }
        temp_delay = 0
        s.serve_wg.add(1)
        concurrently { function() {
            s.handle_raw_conn(lis.addr().string(), raw_conn)
            s.serve_wg.done()
        }() }
    }
}

// handleRawConn forks a goroutine to handle a just-accepted connection that
// has not had any I/O performed on it yet.
function (s: &Server).handle_raw_conn(lis_addr: string, raw_conn: net::Conn) {
    if s.quit.has_fired() {
        raw_conn.close()
        return
    }
    raw_conn.set_deadline(time::now().add(s.opts.connection_timeout))
    let st = s.new_http2_transport(raw_conn)
    raw_conn.set_deadline(time::Time {})
    if st == nil {
        return
    }
    {
        let (cc, ok) = try_as<interface { function pass_server_transport(transport::ServerTransport) }>(raw_conn)
        if ok {
            cc.pass_server_transport(st)
        }
    }
    if not s.add_conn(lis_addr, st) {
        return
    }
    concurrently { function() {
        s.serve_streams(context::background(), st, raw_conn)
        s.remove_conn(lis_addr, st)
    }() }
}

// newHTTP2Transport sets up a http/2 transport (using the
// gRPC http2 server transport in transport/http2_server.go).
function (s: &Server).new_http2_transport(c: net::Conn) -> transport::ServerTransport {
    let config = &transport::ServerConfig { max_streams: s.opts.max_concurrent_streams, connection_timeout: s.opts.connection_timeout, credentials: s.opts.creds, in_tap_handle: s.opts.in_tap_handle, stats_handler: s.stats_handler, keepalive_params: s.opts.keepalive_params, keepalive_policy: s.opts.keepalive_policy, initial_window_size: s.opts.initial_window_size, initial_conn_window_size: s.opts.initial_conn_window_size, write_buffer_size: s.opts.write_buffer_size, read_buffer_size: s.opts.read_buffer_size, shared_write_buffer: s.opts.shared_write_buffer, channelz_parent: s.channelz, max_header_list_size: s.opts.max_header_list_size, header_table_size: s.opts.header_table_size, buffer_pool: s.opts.buffer_pool, static_window_size: s.opts.static_window_size }
    let (st, err) = transport::new_server_transport(c, config)
    if err != nil {
        s.mu.lock()
        s.errorf_1("NewServerTransport(%q) failed: %v", c.remote_addr(), err)
        s.mu.unlock()
        if err != credentials::err_conn_dispatched {
            if err != io::eof {
                channelz::info(logger, s.channelz, "grpc: Server.Serve failed to create ServerTransport: ", err)
            }
            c.close()
        }
        return nil
    }
    return st
}

function (mutable s: &Server).serve_streams(mutable ctx: context::Context, st: transport::ServerTransport, raw_conn: net::Conn) {
    ctx = transport::set_connection(ctx, raw_conn)
    ctx = peer_pkg::new_context(ctx, st.peer())
    if s.stats_handler != nil {
        ctx = s.stats_handler.tag_conn(ctx, &stats::ConnTagInfo { remote_addr: st.peer().addr, local_addr: st.peer().local_addr })
        s.stats_handler.handle_conn(ctx, &stats::ConnBegin {})
    }
    defer function() {
        st.close(errors::new("finished serving streams for the server transport"))
        if s.stats_handler != nil {
            s.stats_handler.handle_conn(ctx, &stats::ConnEnd {})
        }
    }()
    let stream_quota = new_handler_quota(s.opts.max_concurrent_streams)
    st.handle_streams(ctx, function(stream: &transport::ServerStream) {
        s.handlers_wg.add(1)
        stream_quota.acquire()
        let f = function() {
            defer stream_quota.release()
            defer s.handlers_wg.done()
            s.handle_stream(st, stream)
        }
        if s.opts.num_server_workers > 0 {
            wait race {
                s.server_worker_channel.send(f) => {
                    return
                }
                _ => {
                }
            }
        }
        concurrently { f() }
    })
}

let _: http::Handler = (nil as (&Server))

// ServeHTTP implements the Go standard library's http.Handler
// interface by responding to the gRPC request r, by looking up
// the requested gRPC method in the gRPC server s.
//
// The provided HTTP request must have arrived on an HTTP/2
// connection. When using the Go standard library's server,
// practically this means that the Request must also have arrived
// over TLS.
//
// To share one port (such as 443 for https) between gRPC and an
// existing http.Handler, use a root http.Handler such as:
//
//	if r.ProtoMajor == 2 && strings.HasPrefix(
//		r.Header.Get("Content-Type"), "application/grpc") {
//		grpcServer.ServeHTTP(w, r)
//	} else {
//		yourMux.ServeHTTP(w, r)
//	}
//
// Note that ServeHTTP uses Go's HTTP/2 server implementation which is totally
// separate from grpc-go's HTTP/2 server. Performance and features may vary
// between the two paths. ServeHTTP does not support some gRPC features
// available through grpc-go's HTTP/2 server.
//
// # Experimental
//
// Notice: This API is EXPERIMENTAL and may be changed or removed in a
// later release.
export function (s: &Server).serve_http(w: http::ResponseWriter, r: &http::Request) {
    let (st, err) = transport::new_server_handler_transport(w, r, s.stats_handler, s.opts.buffer_pool)
    if err != nil {
        return
    }
    if not s.add_conn(LISTENER_ADDRESS_FOR_SERVE_HTTP, st) {
        return
    }
    defer s.remove_conn(LISTENER_ADDRESS_FOR_SERVE_HTTP, st)
    s.serve_streams(r.context(), st, nil)
}

function (mutable s: &Server).add_conn(addr: string, st: transport::ServerTransport) -> boolean {
    s.mu.lock()
    defer s.mu.unlock()
    if s.conns == nil {
        st.close(errors::new("Server.addConn called when server has already been stopped"))
        return false
    }
    if s.drain {
        st.drain("")
    }
    if s.conns[addr] == nil {
        s.conns[addr] = ({transport::ServerTransport: boolean})::new()
    }
    s.conns[addr][st] = true
    return true
}

function (s: &Server).remove_conn(addr: string, st: transport::ServerTransport) {
    s.mu.lock()
    defer s.mu.unlock()
    let conns = s.conns[addr]
    if conns != nil {
        conns.remove(st)
        if conns.length() == 0 {
            s.conns.remove(addr)
        }
        s.cv.broadcast()
    }
}

function (s: &Server).incr_calls_started() {
    s.channelz.server_metrics.calls_started.add(1)
    s.channelz.server_metrics.last_call_started_timestamp.store(time::now().unix_nano())
}

function (s: &Server).incr_calls_succeeded() {
    s.channelz.server_metrics.calls_succeeded.add(1)
}

function (s: &Server).incr_calls_failed() {
    s.channelz.server_metrics.calls_failed.add(1)
}

// chainUnaryServerInterceptors chains all unary server interceptors into one.
function chain_unary_server_interceptors(mutable s: &Server) {
    let mutable interceptors = s.opts.chain_unary_ints
    if s.opts.unary_int != nil {
        interceptors = ([UnaryServerInterceptor]) { s.opts.unary_int }.extend(s.opts.chain_unary_ints)
    }
    let mutable chained_int: UnaryServerInterceptor = nil
    if interceptors.length() == 0 {
        chained_int = nil
    } else if interceptors.length() == 1 {
        chained_int = interceptors[0]
    } else {
        chained_int = chain_unary_interceptors(interceptors)
    }
    s.opts.unary_int = chained_int
}

function chain_unary_interceptors(interceptors: [UnaryServerInterceptor]) -> UnaryServerInterceptor {
    return function(ctx: context::Context, req: any, info: &UnaryServerInfo, handler: UnaryHandler) -> (any, Error) {
        return interceptors[0](ctx, req, info, get_chain_unary_handler(interceptors, 0, info, handler))
    }
}

function get_chain_unary_handler(interceptors: [UnaryServerInterceptor], curr: integer, info: &UnaryServerInfo, final_handler: UnaryHandler) -> UnaryHandler {
    if curr == (interceptors.length() - 1) {
        return final_handler
    }
    return function(ctx: context::Context, req: any) -> (any, Error) {
        return interceptors[curr + 1](ctx, req, info, get_chain_unary_handler(interceptors, curr + 1, info, final_handler))
    }
}

// chainStreamServerInterceptors chains all stream server interceptors into one.
function chain_stream_server_interceptors(mutable s: &Server) {
    let mutable interceptors = s.opts.chain_stream_ints
    if s.opts.stream_int != nil {
        interceptors = ([StreamServerInterceptor]) { s.opts.stream_int }.extend(s.opts.chain_stream_ints)
    }
    let mutable chained_int: StreamServerInterceptor = nil
    if interceptors.length() == 0 {
        chained_int = nil
    } else if interceptors.length() == 1 {
        chained_int = interceptors[0]
    } else {
        chained_int = chain_stream_interceptors(interceptors)
    }
    s.opts.stream_int = chained_int
}

function chain_stream_interceptors(interceptors: [StreamServerInterceptor]) -> StreamServerInterceptor {
    return function(srv: any, ss: ServerStream, info: &StreamServerInfo, handler: StreamHandler) -> Error {
        return interceptors[0](srv, ss, info, get_chain_stream_handler(interceptors, 0, info, handler))
    }
}

function get_chain_stream_handler(interceptors: [StreamServerInterceptor], curr: integer, info: &StreamServerInfo, final_handler: StreamHandler) -> StreamHandler {
    if curr == (interceptors.length() - 1) {
        return final_handler
    }
    return function(srv: any, stream: ServerStream) -> Error {
        return interceptors[curr + 1](srv, stream, info, get_chain_stream_handler(interceptors, curr + 1, info, final_handler))
    }
}

// wrapUnaryHandler converts a standard Unary Method Descriptor into a
// StreamHandler, allowing Unary RPCs to be processed via the same unified
// pipeline as Streaming RPCs.
function (s: &Server).wrap_unary_handler(md: &MethodDesc) -> StreamHandler {
    return function(srv: any, stream: ServerStream) -> Error {
        let df = function(v: any) -> Error {
            return stream.recv_msg(v)
        }
        let (reply, err) = md.handler(srv, stream.context(), df, s.opts.unary_int)
        if err != nil {
            return err
        }
        return stream.send_msg(reply)
    }
}

function (s: &Server).process_rpc(mutable ctx: context::Context, stream: &transport::ServerStream, info: &ServiceInfo_1, sd: &StreamDesc, tr_info: &TraceInfo) -> Error {
    let mutable err: Error = nil
    function() {
        if channelz::is_on() {
            s.incr_calls_started()
        }
        let sh = s.stats_handler
        let mutable stats_begin: &stats::Begin = nil
        if sh != nil {
            stats_begin = &stats::Begin { begin_time: time::now(), is_client_stream: sd.client_streams, is_server_stream: sd.server_streams }
            sh.handle_rpc(ctx, stats_begin)
        }
        ctx = new_context_with_server_transport_stream(ctx, stream)
        let mutable ss = &ServerStream_1 { ctx: ctx, s: stream, p: Parser { r: stream, buffer_pool: s.opts.buffer_pool }, codec: s.get_codec(stream.content_subtype()), desc: sd, max_receive_message_size: s.opts.max_receive_message_size, max_send_message_size: s.opts.max_send_message_size, tr_info: tr_info, stats_handler: sh }
        if (sh != nil) or (tr_info != nil) or channelz::is_on() {
            defer function() {
                if tr_info != nil {
                    ss.mu.lock()
                    if (err != nil) and (err != io::eof) {
                        ss.tr_info.tr.lazy_log(&FmtStringer { format: "%v", a: ([any]) { err } }, true)
                        ss.tr_info.tr.set_error()
                    }
                    ss.tr_info.tr.finish()
                    ss.tr_info.tr = nil
                    ss.mu.unlock()
                }
                if sh != nil {
                    let mutable end = &stats::End { begin_time: stats_begin.begin_time, end_time: time::now() }
                    if (err != nil) and (err != io::eof) {
                        end.error = to_rpc_err(err)
                    }
                    sh.handle_rpc(ctx, end)
                }
                if channelz::is_on() {
                    if (err != nil) and (err != io::eof) {
                        s.incr_calls_failed()
                    } else {
                        s.incr_calls_succeeded()
                    }
                }
            }()
        }
        {
            let ml = binarylog::get_method_logger(stream.method())
            if ml != nil {
                ss.binlogs = ss.binlogs.appending(ml)
            }
        }
        if s.opts.binary_logger != nil {
            {
                let ml_1 = s.opts.binary_logger.get_method_logger(stream.method())
                if ml_1 != nil {
                    ss.binlogs = ss.binlogs.appending(ml_1)
                }
            }
        }
        if ss.binlogs.length() != 0 {
            let (md, _) = metadata::from_incoming_context(ctx)
            let mutable log_entry = &binarylog::ClientHeader { header: md, method_name: stream.method(), peer_addr: nil }
            {
                let (deadline, ok) = ctx.deadline()
                if ok {
                    log_entry.timeout = time::until(deadline)
                    if log_entry.timeout < 0 {
                        log_entry.timeout = 0
                    }
                }
            }
            {
                let a = md[":authority"]
                if a.length() > 0 {
                    log_entry.authority = a[0]
                }
            }
            {
                let (peer_1, ok_1) = peer_pkg::from_context(ss.context())
                if ok_1 {
                    log_entry.peer_addr = peer_1.addr
                }
            }
            for binlog in ss.binlogs {
                binlog.log(ctx, log_entry)
            }
        }
        {
            let rc = stream.recv_compress()
            if (s.opts.dc != nil) and (s.opts.dc.type() == rc) {
                ss.decompressor_v0 = s.opts.dc
            } else if (rc != "") and (rc != encoding::IDENTITY) {
                ss.decompressor_v1 = encoding::get_compressor(rc)
                if ss.decompressor_v1 == nil {
                    let st = status::newf(codes::UNIMPLEMENTED, "grpc: Decompressor is not installed for grpc-encoding %q", rc)
                    ss.s.write_status(st)
                    err = st.err()
                    return
                }
            }
        }
        if s.opts.cp != nil {
            ss.compressor_v0 = s.opts.cp
            ss.send_compressor_name = s.opts.cp.type()
        } else {
            {
                let rc_1 = stream.recv_compress()
                if (rc_1 != "") and (rc_1 != encoding::IDENTITY) {
                    ss.compressor_v1 = encoding::get_compressor(rc_1)
                    if ss.compressor_v1 != nil {
                        ss.send_compressor_name = rc_1
                    }
                }
            }
        }
        if ss.send_compressor_name != "" {
            {
                let err_1 = stream.set_send_compress(ss.send_compressor_name)
                if err_1 != nil {
                    err = status::errorf(codes::INTERNAL, "grpc: failed to set send compressor: %v", err_1)
                    return
                }
            }
        }
        ss.ctx = new_context_with_rpc_info(ss.ctx, false, ss.codec, ss.compressor_v0, ss.compressor_v1)
        let mutable app_err: Error = nil
        let mutable wrapped_stream: ServerStream = ss
        if s.opts.stream_wrapper != nil {
            (wrapped_stream, app_err) = s.opts.stream_wrapper(ss)
        }
        if app_err == nil {
            if tr_info != nil {
                tr_info.tr.lazy_log(&tr_info.first_line, false)
            }
            let mutable server: any = nil
            if info != nil {
                server = info.service_impl
            }
            if (s.opts.stream_int == nil) or (not sd.client_streams and not sd.server_streams) {
                app_err = sd.handler(server, wrapped_stream)
            } else {
                let info_1 = &StreamServerInfo { full_method: stream.method(), is_client_stream: sd.client_streams, is_server_stream: sd.server_streams }
                app_err = s.opts.stream_int(server, wrapped_stream, info_1, sd.handler)
            }
        }
        if app_err != nil {
            let (mutable app_status, ok_2) = status::from_error(app_err)
            if not ok_2 {
                app_status = status::from_context_error(app_err)
                app_err = app_status.err()
            }
            if tr_info != nil {
                ss.mu.lock()
                ss.tr_info.tr.lazy_log((app_status.message() as Stringer), true)
                ss.tr_info.tr.set_error()
                ss.mu.unlock()
            }
            if ss.binlogs.length() != 0 {
                if not ss.server_header_binlogged {
                    {
                        let (h, _) = ss.s.header()
                        if h.len() > 0 {
                            let sh_1 = &binarylog::ServerHeader { header: h }
                            ss.server_header_binlogged = true
                            for binlog_1 in ss.binlogs {
                                binlog_1.log(ctx, sh_1)
                            }
                        }
                    }
                }
                let st_1 = &binarylog::ServerTrailer { trailer: ss.s.trailer(), err: app_err }
                for binlog_2 in ss.binlogs {
                    binlog_2.log(ctx, st_1)
                }
            }
            {
                let err_2 = ss.s.write_status(app_status)
                if err_2 != nil {
                    channelz::warningf(logger, s.channelz, "grpc: Server.processRPC failed to write status: %v", err_2)
                }
            }
            err = app_err
            return
        }
        if tr_info != nil {
            ss.mu.lock()
            ss.tr_info.tr.lazy_log(("OK" as Stringer), false)
            ss.mu.unlock()
        }
        if ss.binlogs.length() != 0 {
            let st_2 = &binarylog::ServerTrailer { trailer: ss.s.trailer(), err: app_err }
            for binlog_3 in ss.binlogs {
                binlog_3.log(ctx, st_2)
            }
        }
        {
            let err_3 = ss.s.write_status(status_ok)
            if err_3 != nil {
                channelz::warningf(logger, s.channelz, "grpc: Server.processRPC failed to write status: %v", err_3)
            }
        }
        err = err
        return
    }()
    return err
}

function (s: &Server).handle_malformed_method_name(stream: &transport::ServerStream, ti: &TraceInfo) {
    if ti != nil {
        ti.tr.lazy_log(&FmtStringer { format: "Malformed method name %q", a: ([any]) { stream.method() } }, true)
        ti.tr.set_error()
    }
    let err_desc = fmt::sprintf("malformed method name: %q", stream.method())
    {
        let err = stream.write_status(status::new(codes::UNIMPLEMENTED, err_desc))
        if err != nil {
            if ti != nil {
                ti.tr.lazy_log(&FmtStringer { format: "%v", a: ([any]) { err } }, true)
                ti.tr.set_error()
            }
            channelz::warningf(logger, s.channelz, "grpc: Server.handleStream failed to write status: %v", err)
        }
    }
    if ti != nil {
        ti.tr.finish()
    }
}

function (s: &Server).handle_stream(t: transport::ServerTransport, stream: &transport::ServerStream) {
    let mutable ctx = stream.context()
    ctx = context_with_server(ctx, s)
    if (envconfig::label_server_goroutines & envconfig::GOROUTINE_LABEL_SERVER_METHOD) != 0 {
        ctx = pprof::with_labels(ctx, pprof::labels("grpc.method", stream.method()))
        pprof::set_goroutine_labels(ctx)
    }
    let mutable ti: &TraceInfo = nil
    if enable_tracing {
        let tr = new_trace("grpc.Recv." + method_family(stream.method()), stream.method())
        ctx = new_trace_context(ctx, tr)
        ti = &TraceInfo { tr: tr, first_line: FirstLine { client: false, remote_addr: t.peer().addr } }
        {
            let (dl, ok) = ctx.deadline()
            if ok {
                ti.first_line.deadline = time::until(dl)
            }
        }
    }
    let (sm, found) = strings::cut_prefix(stream.method(), "/")
    if not found {
        s.handle_malformed_method_name(stream, ti)
        return
    }
    let pos = strings::last_index(sm, "/")
    if pos == -1 {
        s.handle_malformed_method_name(stream, ti)
        return
    }
    let service = sm[..<pos]
    let method_1 = sm[pos + 1..]
    if s.stats_handler != nil {
        let (md, _) = metadata::from_incoming_context(ctx)
        ctx = s.stats_handler.tag_rpc(ctx, &stats::RPCTagInfo { full_method_name: stream.method() })
        s.stats_handler.handle_rpc(ctx, &stats::InHeader { full_method: stream.method(), remote_addr: t.peer().addr, local_addr: t.peer().local_addr, compression: stream.recv_compress(), wire_length: stream.header_wire_length(), header: md })
    }
    stream.set_context(ctx)
    let (srv, known_service) = s.services[service]
    if known_service {
        {
            let (sd, ok_1) = srv.streams[method_1]
            if ok_1 {
                s.process_rpc(ctx, stream, srv, sd, ti)
                return
            }
        }
    }
    {
        let unknown_desc = s.opts.unknown_stream_desc
        if unknown_desc != nil {
            s.process_rpc(ctx, stream, nil, unknown_desc, ti)
            return
        }
    }
    let mutable err_desc: string = ""
    if not known_service {
        err_desc = fmt::sprintf("unknown service %v", service)
    } else {
        err_desc = fmt::sprintf("unknown method %v for service %v", method_1, service)
    }
    if ti != nil {
        ti.tr.lazy_printf("%s", err_desc)
        ti.tr.set_error()
    }
    {
        let err = stream.write_status(status::new(codes::UNIMPLEMENTED, err_desc))
        if err != nil {
            if ti != nil {
                ti.tr.lazy_log(&FmtStringer { format: "%v", a: ([any]) { err } }, true)
                ti.tr.set_error()
            }
            channelz::warningf(logger, s.channelz, "grpc: Server.handleStream failed to write status: %v", err)
        }
    }
    if ti != nil {
        ti.tr.finish()
    }
}

// The key to save ServerTransportStream in the context.
struct StreamKey {
}

// NewContextWithServerTransportStream creates a new context from ctx and
// attaches stream to it.
//
// # Experimental
//
// Notice: This API is EXPERIMENTAL and may be changed or removed in a
// later release.
export function new_context_with_server_transport_stream(ctx: context::Context, stream: ServerTransportStream) -> context::Context {
    return context::with_value(ctx, StreamKey {}, stream)
}

// ServerTransportStream is a minimal interface that a transport stream must
// implement. This can be used to mock an actual transport stream for tests of
// handler code that use, for example, grpc.SetHeader (which requires some
// stream to be in context).
//
// See also NewContextWithServerTransportStream.
//
// # Experimental
//
// Notice: This type is EXPERIMENTAL and may be changed or removed in a
// later release.
export interface ServerTransportStream {
    function method() -> string
    function set_header(md: metadata::MD) -> Error
    function send_header(md: metadata::MD) -> Error
    function set_trailer(md: metadata::MD) -> Error
}

// ServerTransportStreamFromContext returns the ServerTransportStream saved in
// ctx. Returns nil if the given context has no stream associated with it
// (which implies it is not an RPC invocation context).
//
// # Experimental
//
// Notice: This API is EXPERIMENTAL and may be changed or removed in a
// later release.
export function server_transport_stream_from_context(ctx: context::Context) -> ServerTransportStream {
    let (s, _) = try_as<ServerTransportStream>(ctx.value(StreamKey {}))
    return s
}

// Stop stops the gRPC server. It immediately closes all open
// connections and listeners.
// It cancels all active RPCs on the server side and the corresponding
// pending RPCs on the client side will get notified by connection
// errors.
export function (s: &Server).stop() {
    s.stop_1(false)
}

// GracefulStop stops the gRPC server gracefully. It stops the server from
// accepting new connections and RPCs and blocks until all the pending RPCs are
// finished.
export function (s: &Server).graceful_stop() {
    s.stop_1(true)
}

function (mutable s: &Server).stop_1(graceful: boolean) {
    s.quit.fire()
    defer s.done.fire()
    s.channelz_remove_once.do(function() {
        channelz::remove_entry(s.channelz.id)
    })
    s.mu.lock()
    s.close_listeners_locked()
    s.mu.unlock()
    s.serve_wg.wait()
    s.mu.lock()
    defer s.mu.unlock()
    if graceful {
        s.drain_all_server_transports_locked()
    } else {
        s.close_server_transports_locked()
    }
    while s.conns.length() != 0 {
        s.cv.wait()
    }
    s.conns = nil
    if s.opts.num_server_workers > 0 {
        s.server_worker_channel_close()
    }
    if graceful or s.opts.wait_for_handlers {
        s.mu.unlock()
        s.handlers_wg.wait()
        s.mu.lock()
    }
    if s.events != nil {
        s.events.finish()
        s.events = nil
    }
}

// s.mu must be held by the caller.
function (s: &Server).close_server_transports_locked() {
    for (_, conns) in s.conns {
        for (st, _) in conns {
            st.close(errors::new("Server.Stop called"))
        }
    }
}

// s.mu must be held by the caller.
function (mutable s: &Server).drain_all_server_transports_locked() {
    if not s.drain {
        for (_, conns) in s.conns {
            for (st, _) in conns {
                st.drain("graceful_stop")
            }
        }
        s.drain = true
    }
}

// s.mu must be held by the caller.
function (mutable s: &Server).close_listeners_locked() {
    for (lis, _) in s.lis {
        lis.close()
    }
    s.lis = nil
}

// contentSubtype must be lowercase
// cannot return nil
function (s: &Server).get_codec(content_subtype: string) -> BaseCodec {
    if s.opts.codec != nil {
        return s.opts.codec
    }
    if content_subtype == "" {
        return get_codec(proto::NAME)
    }
    let codec = get_codec(content_subtype)
    if codec == nil {
        logger.warningf("Unsupported codec %q. Defaulting to %q for now. This will start to fail in future releases.", content_subtype, proto::NAME)
        return get_codec(proto::NAME)
    }
    return codec
}

struct ServerKey {
}

// serverFromContext gets the Server from the context.
function server_from_context(ctx: context::Context) -> &Server {
    let (s, _) = try_as<&Server>(ctx.value(ServerKey {}))
    return s
}

// contextWithServer sets the Server in the context.
function context_with_server(ctx: context::Context, server: &Server) -> context::Context {
    return context::with_value(ctx, ServerKey {}, server)
}

// isRegisteredMethod returns whether the passed in method is registered as a
// method on the server. /service/method and service/method will match if the
// service and method are registered on the server.
function (s: &Server).is_registered_method(mutable service_method: string) -> boolean {
    if (service_method != "") and (service_method[0] == '/') {
        service_method = service_method[1..]
    }
    let pos = strings::last_index(service_method, "/")
    if pos == -1 {
        return false
    }
    let service = service_method[..<pos]
    let method_1 = service_method[pos + 1..]
    let (srv, known_service) = s.services[service]
    if known_service {
        {
            let (_, ok) = srv.streams[method_1]
            if ok {
                return true
            }
        }
    }
    return false
}

// SetHeader sets the header metadata to be sent from the server to the client.
// The context provided must be the context passed to the server's handler.
//
// Streaming RPCs should prefer the SetHeader method of the ServerStream.
//
// When called multiple times, all the provided metadata will be merged.  All
// the metadata will be sent out when one of the following happens:
//
//   - grpc.SendHeader is called, or for streaming handlers, stream.SendHeader.
//   - The first response message is sent.  For unary handlers, this occurs when
//     the handler returns; for streaming handlers, this can happen when stream's
//     SendMsg method is called.
//   - An RPC status is sent out (error or success).  This occurs when the handler
//     returns.
//
// SetHeader will fail if called after any of the events above.
//
// The error returned is compatible with the status package.  However, the
// status code will often not match the RPC status as seen by the client
// application, and therefore, should not be relied upon for this purpose.
export function set_header(ctx: context::Context, md: metadata::MD) -> Error {
    if md.len() == 0 {
        return nil
    }
    let stream = server_transport_stream_from_context(ctx)
    if stream == nil {
        return status::errorf(codes::INTERNAL, "grpc: failed to fetch the stream from the context %v", ctx)
    }
    return stream.set_header(md)
}

// SendHeader sends header metadata. It may be called at most once, and may not
// be called after any event that causes headers to be sent (see SetHeader for
// a complete list).  The provided md and headers set by SetHeader() will be
// sent.
//
// The error returned is compatible with the status package.  However, the
// status code will often not match the RPC status as seen by the client
// application, and therefore, should not be relied upon for this purpose.
export function send_header(ctx: context::Context, md: metadata::MD) -> Error {
    let stream = server_transport_stream_from_context(ctx)
    if stream == nil {
        return status::errorf(codes::INTERNAL, "grpc: failed to fetch the stream from the context %v", ctx)
    }
    {
        let err = stream.send_header(md)
        if err != nil {
            return to_rpc_err(err)
        }
    }
    return nil
}

// SetSendCompressor sets a compressor for outbound messages from the server.
// It must not be called after any event that causes headers to be sent
// (see ServerStream.SetHeader for the complete list). Provided compressor is
// used when below conditions are met:
//
//   - compressor is registered via encoding.RegisterCompressor
//   - compressor name must exist in the client advertised compressor names
//     sent in grpc-accept-encoding header. Use ClientSupportedCompressors to
//     get client supported compressor names.
//
// The context provided must be the context passed to the server's handler.
// It must be noted that compressor name encoding.Identity disables the
// outbound compression.
// By default, server messages will be sent using the same compressor with
// which request messages were sent.
//
// It is not safe to call SetSendCompressor concurrently with SendHeader and
// SendMsg.
//
// # Experimental
//
// Notice: This function is EXPERIMENTAL and may be changed or removed in a
// later release.
export function set_send_compressor(ctx: context::Context, name: string) -> Error {
    let (stream, ok) = try_as<&transport::ServerStream>(server_transport_stream_from_context(ctx))
    if not ok or (stream == nil) {
        return fmt::errorf("failed to fetch the stream from the given context")
    }
    {
        let err = validate_send_compressor(name, stream.client_advertised_compressors())
        if err != nil {
            return fmt::errorf("unable to set send compressor: %w", err)
        }
    }
    return stream.set_send_compress(name)
}

// ClientSupportedCompressors returns compressor names advertised by the client
// via grpc-accept-encoding header.
//
// The context provided must be the context passed to the server's handler.
//
// # Experimental
//
// Notice: This function is EXPERIMENTAL and may be changed or removed in a
// later release.
export function client_supported_compressors(ctx: context::Context) -> ([string], Error) {
    let (stream, ok) = try_as<&transport::ServerStream>(server_transport_stream_from_context(ctx))
    if not ok or (stream == nil) {
        return (nil, fmt::errorf("failed to fetch the stream from the given context %v", ctx))
    }
    return (stream.client_advertised_compressors(), nil)
}

// SetTrailer sets the trailer metadata that will be sent when an RPC returns.
// When called more than once, all the provided metadata will be merged.
//
// The error returned is compatible with the status package.  However, the
// status code will often not match the RPC status as seen by the client
// application, and therefore, should not be relied upon for this purpose.
export function set_trailer(ctx: context::Context, md: metadata::MD) -> Error {
    if md.len() == 0 {
        return nil
    }
    let stream = server_transport_stream_from_context(ctx)
    if stream == nil {
        return status::errorf(codes::INTERNAL, "grpc: failed to fetch the stream from the context %v", ctx)
    }
    return stream.set_trailer(md)
}

// Method returns the method string for the server context.  The returned
// string is in the format of "/service/method".
export function method(ctx: context::Context) -> (string, boolean) {
    let s = server_transport_stream_from_context(ctx)
    if s == nil {
        return ("", false)
    }
    return (s.method(), true)
}

// validateSendCompressor returns an error when given compressor name cannot be
// handled by the server or the client based on the advertised compressors.
function validate_send_compressor(name: string, client_compressors: [string]) -> Error {
    if name == encoding::IDENTITY {
        return nil
    }
    if not grpcutil::is_compressor_name_registered(name) {
        return fmt::errorf("compressor not registered %q", name)
    }
    for c in client_compressors {
        if c == name {
            return nil
        }
    }
    return fmt::errorf("client does not support compressor %q", name)
}

// atomicSemaphore implements a blocking, counting semaphore. acquire should be
// called synchronously; release may be called asynchronously.
struct AtomicSemaphore {
    n: atomic::Int64,
    wait: Channel<struct {}>,
}

function (q: &AtomicSemaphore).acquire() {
    if q.n.add(-1) < 0 {
        q.wait.receive()
    }
}

function (mutable q: &AtomicSemaphore).release() {
    if q.n.add(1) <= 0 {
        q.wait.send(struct {} {})
    }
}

function new_handler_quota(n: uint32) -> &AtomicSemaphore {
    let a = &AtomicSemaphore { wait: Channel<struct {}>::new(1) }
    a.n.store((n as int64))
    return a
}
