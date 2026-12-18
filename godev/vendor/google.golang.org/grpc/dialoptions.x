/*
 *
 * Copyright 2018 gRPC authors.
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
import net
import net.url
import time
import "google.golang.org/grpc/backoff"
import "google.golang.org/grpc/channelz"
import "google.golang.org/grpc/credentials"
import "google.golang.org/grpc/credentials/insecure"
import "google.golang.org/grpc/internal"
import "google.golang.org/grpc/internal/backoff" as internalbackoff
import "google.golang.org/grpc/internal/binarylog"
import "google.golang.org/grpc/internal/transport"
import "google.golang.org/grpc/keepalive"
import "google.golang.org/grpc/mem"
import "google.golang.org/grpc/resolver"
import "google.golang.org/grpc/stats"

// https://github.com/grpc/proposal/blob/master/A6-client-retries.md#limits-on-retries-and-hedges
const DEFAULT_MAX_CALL_ATTEMPTS = 5

function init() {
    internal::add_global_dial_options = function(opt: [DialOption]...) {
        global_dial_options = global_dial_options.extend(opt)
    }
    internal::clear_global_dial_options = function() {
        global_dial_options = nil
    }
    internal::add_global_per_target_dial_options = function(opt_1: any) {
        {
            let (ptdo, ok) = try_as<PerTargetDialOption>(opt_1)
            if ok {
                global_per_target_dial_options = global_per_target_dial_options.appending(ptdo)
            }
        }
    }
    internal::clear_global_per_target_dial_options = function() {
        global_per_target_dial_options = nil
    }
    internal::with_binary_logger = with_binary_logger
    internal::join_dial_options = new_join_dial_option
    internal::disable_global_dial_options = new_disable_global_dial_options
    internal::with_buffer_pool = with_buffer_pool
}

// dialOptions configure a Dial call. dialOptions are set by the DialOption
// values passed to Dial.
struct DialOptions {
    unary_int: UnaryClientInterceptor,
    stream_int: StreamClientInterceptor,
    chain_unary_ints: [UnaryClientInterceptor],
    chain_stream_ints: [StreamClientInterceptor],
    compressor_v0: Compressor,
    dc: Decompressor,
    bs: internalbackoff::Strategy,
    block: boolean,
    return_last_error: boolean,
    timeout: time::Duration,
    authority: string,
    binary_logger: binarylog::Logger,
    copts: transport::ConnectOptions,
    call_options: [CallOption],
    channelz_parent: channelz::Identifier,
    disable_service_config: boolean,
    disable_retry: boolean,
    disable_health_check: boolean,
    min_connect_timeout: () -> time::Duration,
    default_service_config: &ServiceConfig,
    default_service_config_raw_json: &string,
    resolvers: [resolver::Builder],
    idle_timeout: time::Duration,
    default_scheme: string,
    max_call_attempts: integer,
    enable_local_dns_resolution: boolean,
    use_proxy: boolean,
}

// DialOption configures how we set up the connection.
export interface DialOption {
    private function apply(&DialOptions)
}

let mutable global_dial_options: [DialOption]

// perTargetDialOption takes a parsed target and returns a dial option to apply.
//
// This gets called after NewClient() parses the target, and allows per target
// configuration set through a returned DialOption. The DialOption will not take
// effect if specifies a resolver builder, as that Dial Option is factored in
// while parsing target.
interface PerTargetDialOption {
    function dial_option_for_target(parsed_target: url::URL) -> DialOption
}

let mutable global_per_target_dial_options: [PerTargetDialOption]

// EmptyDialOption does not alter the dial configuration. It can be embedded in
// another structure to build custom dial options.
//
// # Experimental
//
// Notice: This type is EXPERIMENTAL and may be changed or removed in a
// later release.
export struct EmptyDialOption {
}

function (self_recv: EmptyDialOption).apply(_: &DialOptions) {
}

struct DisableGlobalDialOptions {
}

function (self_recv: DisableGlobalDialOptions).apply(_: &DialOptions) {
}

// newDisableGlobalDialOptions returns a DialOption that prevents the ClientConn
// from applying the global DialOptions (set via AddGlobalDialOptions).
function new_disable_global_dial_options() -> DialOption {
    return &DisableGlobalDialOptions {}
}

// funcDialOption wraps a function that modifies dialOptions into an
// implementation of the DialOption interface.
struct FuncDialOption {
    f: (&DialOptions) -> unit,
}

function (fdo: &FuncDialOption).apply(do: &DialOptions) {
    fdo.f(do)
}

function new_func_dial_option(f: (&DialOptions) -> unit) -> &FuncDialOption {
    return &FuncDialOption { f: f }
}

struct JoinDialOption {
    opts: [DialOption],
}

function (jdo: &JoinDialOption).apply(do: &DialOptions) {
    for opt in jdo.opts {
        opt.apply(do)
    }
}

function new_join_dial_option(opts: [DialOption]...) -> DialOption {
    return &JoinDialOption { opts: opts }
}

// WithSharedWriteBuffer allows reusing per-connection transport write buffer.
// If this option is set to true every connection will release the buffer after
// flushing the data on the wire.
//
// Deprecated: shared write buffer is enabled by default. WithSharedWriteBuffer
// will be removed in a future release.
export function with_shared_write_buffer(val: boolean) -> DialOption {
    return new_func_dial_option(function(mutable o: &DialOptions) {
        o.copts.shared_write_buffer = val
    })
}

// WithWriteBufferSize determines how much data can be batched before doing a
// write on the wire. The default value for this buffer is 32KB.
//
// Zero or negative values will disable the write buffer such that each write
// will be on underlying connection. Note: A Send call may not directly
// translate to a write.
export function with_write_buffer_size(s: integer) -> DialOption {
    return new_func_dial_option(function(mutable o: &DialOptions) {
        o.copts.write_buffer_size = s
    })
}

// WithReadBufferSize lets you set the size of read buffer, this determines how
// much data can be read at most for each read syscall.
//
// The default value for this buffer is 32KB. Zero or negative values will
// disable read buffer for a connection so data framer can access the
// underlying conn directly.
export function with_read_buffer_size(s: integer) -> DialOption {
    return new_func_dial_option(function(mutable o: &DialOptions) {
        o.copts.read_buffer_size = s
    })
}

// WithInitialWindowSize returns a DialOption which sets the value for initial
// window size on a stream. The lower bound for window size is 64K and any value
// smaller than that will be ignored.
export function with_initial_window_size(s: int32) -> DialOption {
    return new_func_dial_option(function(mutable o: &DialOptions) {
        o.copts.initial_window_size = s
        o.copts.static_window_size = true
    })
}

// WithInitialConnWindowSize returns a DialOption which sets the value for
// initial window size on a connection. The lower bound for window size is 64K
// and any value smaller than that will be ignored.
export function with_initial_conn_window_size(s: int32) -> DialOption {
    return new_func_dial_option(function(mutable o: &DialOptions) {
        o.copts.initial_conn_window_size = s
        o.copts.static_window_size = true
    })
}

// WithStaticStreamWindowSize returns a DialOption which sets the initial
// stream window size to the value provided and disables dynamic flow control.
//
// Note that this also disables dynamic flow control for the connection,
// falling back to a default static connection-level window of 64KB. To
// use a larger connection-level window, you must also use the
// [WithStaticConnWindowSize] DialOption.
//
// Most users should not configure static flow control windows unless
// operating in a memory-constrained environment.
export function with_static_stream_window_size(s: int32) -> DialOption {
    return new_func_dial_option(function(mutable o: &DialOptions) {
        o.copts.initial_window_size = s
        o.copts.static_window_size = true
    })
}

// WithStaticConnWindowSize returns a DialOption which sets the initial
// connection window size to the value provided and disables dynamic flow
// control.
//
// Note that this also disables dynamic flow control for individual streams,
// falling back to a default static connection-level window of 64KB. To
// explicitly configure the stream-level window size, you must also use the
// [WithStaticStreamWindowSize] DialOption.
//
// Most users should not configure static flow control windows unless
// operating in a memory-constrained environment.
export function with_static_conn_window_size(s: int32) -> DialOption {
    return new_func_dial_option(function(mutable o: &DialOptions) {
        o.copts.initial_conn_window_size = s
        o.copts.static_window_size = true
    })
}

// WithMaxMsgSize returns a DialOption which sets the maximum message size the
// client can receive.
//
// Deprecated: use WithDefaultCallOptions(MaxCallRecvMsgSize(s)) instead.  Will
// be supported throughout 1.x.
export function with_max_msg_size(s: integer) -> DialOption {
    return with_default_call_options(max_call_recv_msg_size(s))
}

// WithDefaultCallOptions returns a DialOption which sets the default
// CallOptions for calls over the connection.
export function with_default_call_options(cos: [CallOption]...) -> DialOption {
    return new_func_dial_option(function(mutable o: &DialOptions) {
        o.call_options = o.call_options.extend(cos)
    })
}

// WithCodec returns a DialOption which sets a codec for message marshaling and
// unmarshaling.
//
// Deprecated: use WithDefaultCallOptions(ForceCodec(_)) instead.  Will be
// supported throughout 1.x.
export function with_codec(c: Codec) -> DialOption {
    return with_default_call_options(call_custom_codec(c))
}

// WithCompressor returns a DialOption which sets a Compressor to use for
// message compression. It has lower priority than the compressor set by the
// UseCompressor CallOption.
//
// Deprecated: use UseCompressor instead.  Will be supported throughout 1.x.
export function with_compressor(cp: Compressor) -> DialOption {
    return new_func_dial_option(function(mutable o: &DialOptions) {
        o.compressor_v0 = cp
    })
}

// WithDecompressor returns a DialOption which sets a Decompressor to use for
// incoming message decompression.  If incoming response messages are encoded
// using the decompressor's Type(), it will be used.  Otherwise, the message
// encoding will be used to look up the compressor registered via
// encoding.RegisterCompressor, which will then be used to decompress the
// message.  If no compressor is registered for the encoding, an Unimplemented
// status error will be returned.
//
// Deprecated: use encoding.RegisterCompressor instead.  Will be supported
// throughout 1.x.
export function with_decompressor(dc: Decompressor) -> DialOption {
    return new_func_dial_option(function(mutable o: &DialOptions) {
        o.dc = dc
    })
}

// WithConnectParams configures the ClientConn to use the provided ConnectParams
// for creating and maintaining connections to servers.
//
// The backoff configuration specified as part of the ConnectParams overrides
// all defaults specified in
// https://github.com/grpc/grpc/blob/master/doc/connection-backoff.md. Consider
// using the backoff.DefaultConfig as a base, in cases where you want to
// override only a subset of the backoff configuration.
export function with_connect_params(p: ConnectParams) -> DialOption {
    return new_func_dial_option(function(mutable o: &DialOptions) {
        o.bs = internalbackoff::Exponential { config: p.backoff }
        o.min_connect_timeout = function() -> time::Duration {
            return p.min_connect_timeout
        }
    })
}

// WithBackoffMaxDelay configures the dialer to use the provided maximum delay
// when backing off after failed connection attempts.
//
// Deprecated: use WithConnectParams instead. Will be supported throughout 1.x.
export function with_backoff_max_delay(md: time::Duration) -> DialOption {
    return with_backoff_config(BackoffConfig { max_delay: md })
}

// WithBackoffConfig configures the dialer to use the provided backoff
// parameters after connection failures.
//
// Deprecated: use WithConnectParams instead. Will be supported throughout 1.x.
export function with_backoff_config(b: BackoffConfig) -> DialOption {
    let mutable bc = backoff::default_config
    bc.max_delay = b.max_delay
    return with_backoff(internalbackoff::Exponential { config: bc })
}

// withBackoff sets the backoff strategy used for connectRetryNum after a failed
// connection attempt.
//
// This can be exported if arbitrary backoff strategies are allowed by gRPC.
function with_backoff(bs: internalbackoff::Strategy) -> DialOption {
    return new_func_dial_option(function(mutable o: &DialOptions) {
        o.bs = bs
    })
}

// WithBlock returns a DialOption which makes callers of Dial block until the
// underlying connection is up. Without this, Dial returns immediately and
// connecting the server happens in background.
//
// Use of this feature is not recommended.  For more information, please see:
// https://github.com/grpc/grpc-go/blob/master/Documentation/anti-patterns.md
//
// Deprecated: this DialOption is not supported by NewClient.
// Will be supported throughout 1.x.
export function with_block() -> DialOption {
    return new_func_dial_option(function(mutable o: &DialOptions) {
        o.block = true
    })
}

// WithReturnConnectionError returns a DialOption which makes the client connection
// return a string containing both the last connection error that occurred and
// the context.DeadlineExceeded error.
// Implies WithBlock()
//
// Use of this feature is not recommended.  For more information, please see:
// https://github.com/grpc/grpc-go/blob/master/Documentation/anti-patterns.md
//
// Deprecated: this DialOption is not supported by NewClient.
// Will be supported throughout 1.x.
export function with_return_connection_error() -> DialOption {
    return new_func_dial_option(function(mutable o: &DialOptions) {
        o.block = true
        o.return_last_error = true
    })
}

// WithInsecure returns a DialOption which disables transport security for this
// ClientConn. Under the hood, it uses insecure.NewCredentials().
//
// Note that using this DialOption with per-RPC credentials (through
// WithCredentialsBundle or WithPerRPCCredentials) which require transport
// security is incompatible and will cause RPCs to fail.
//
// Deprecated: use WithTransportCredentials and insecure.NewCredentials()
// instead. Will be supported throughout 1.x.
export function with_insecure() -> DialOption {
    return new_func_dial_option(function(mutable o: &DialOptions) {
        o.copts.transport_credentials = insecure::new_credentials()
    })
}

// WithNoProxy returns a DialOption which disables the use of proxies for this
// ClientConn. This is ignored if WithDialer or WithContextDialer are used.
//
// # Experimental
//
// Notice: This API is EXPERIMENTAL and may be changed or removed in a
// later release.
export function with_no_proxy() -> DialOption {
    return new_func_dial_option(function(mutable o: &DialOptions) {
        o.use_proxy = false
    })
}

// WithLocalDNSResolution forces local DNS name resolution even when a proxy is
// specified in the environment.  By default, the server name is provided
// directly to the proxy as part of the CONNECT handshake. This is ignored if
// WithNoProxy is used.
//
// # Experimental
//
// Notice: This API is EXPERIMENTAL and may be changed or removed in a
// later release.
export function with_local_dns_resolution() -> DialOption {
    return new_func_dial_option(function(mutable o: &DialOptions) {
        o.enable_local_dns_resolution = true
    })
}

// WithTransportCredentials returns a DialOption which configures a connection
// level security credentials (e.g., TLS/SSL). This should not be used together
// with WithCredentialsBundle.
export function with_transport_credentials(creds_1: credentials::TransportCredentials) -> DialOption {
    return new_func_dial_option(function(mutable o: &DialOptions) {
        o.copts.transport_credentials = creds_1
    })
}

// WithPerRPCCredentials returns a DialOption which sets credentials and places
// auth state on each outbound RPC.
export function with_per_rpc_credentials(creds_1: credentials::PerRPCCredentials) -> DialOption {
    return new_func_dial_option(function(mutable o: &DialOptions) {
        o.copts.per_rpc_credentials = o.copts.per_rpc_credentials.appending(creds_1)
    })
}

// WithCredentialsBundle returns a DialOption to set a credentials bundle for
// the ClientConn.WithCreds. This should not be used together with
// WithTransportCredentials.
//
// # Experimental
//
// Notice: This API is EXPERIMENTAL and may be changed or removed in a
// later release.
export function with_credentials_bundle(b: credentials::Bundle) -> DialOption {
    return new_func_dial_option(function(mutable o: &DialOptions) {
        o.copts.creds_bundle = b
    })
}

// WithTimeout returns a DialOption that configures a timeout for dialing a
// ClientConn initially. This is valid if and only if WithBlock() is present.
//
// Deprecated: this DialOption is not supported by NewClient.
// Will be supported throughout 1.x.
export function with_timeout(d: time::Duration) -> DialOption {
    return new_func_dial_option(function(mutable o: &DialOptions) {
        o.timeout = d
    })
}

// WithContextDialer returns a DialOption that sets a dialer to create
// connections. If FailOnNonTempDialError() is set to true, and an error is
// returned by f, gRPC checks the error's Temporary() method to decide if it
// should try to reconnect to the network address.
//
// Note that gRPC by default performs name resolution on the target passed to
// NewClient. To bypass name resolution and cause the target string to be
// passed directly to the dialer here instead, use the "passthrough" resolver
// by specifying it in the target string, e.g. "passthrough:target".
//
// Note: All supported releases of Go (as of December 2023) override the OS
// defaults for TCP keepalive time and interval to 15s. To enable TCP keepalive
// with OS defaults for keepalive time and interval, use a net.Dialer that sets
// the KeepAlive field to a negative value, and sets the SO_KEEPALIVE socket
// option to true from the Control field. For a concrete example of how to do
// this, see internal.NetDialerWithTCPKeepalive().
//
// For more information, please see [issue 23459] in the Go GitHub repo.
//
// [issue 23459]: https://github.com/golang/go/issues/23459
export function with_context_dialer(f: (context::Context, string) -> (net::Conn, Error)) -> DialOption {
    return new_func_dial_option(function(mutable o: &DialOptions) {
        o.copts.dialer = f
    })
}

// WithDialer returns a DialOption that specifies a function to use for dialing
// network addresses. If FailOnNonTempDialError() is set to true, and an error
// is returned by f, gRPC checks the error's Temporary() method to decide if it
// should try to reconnect to the network address.
//
// Deprecated: use WithContextDialer instead.  Will be supported throughout
// 1.x.
export function with_dialer(f: (string, time::Duration) -> (net::Conn, Error)) -> DialOption {
    return with_context_dialer(function(ctx: context::Context, addr: string) -> (net::Conn, Error) {
        {
            let (deadline, ok) = ctx.deadline()
            if ok {
                return f(addr, time::until(deadline))
            }
        }
        return f(addr, 0)
    })
}

// WithStatsHandler returns a DialOption that specifies the stats handler for
// all the RPCs and underlying network connections in this ClientConn.
export function with_stats_handler(h: stats::Handler) -> DialOption {
    return new_func_dial_option(function(mutable o: &DialOptions) {
        if h == nil {
            logger.error("ignoring nil parameter in grpc.WithStatsHandler ClientOption")
            return
        }
        o.copts.stats_handlers = o.copts.stats_handlers.appending(h)
    })
}

// withBinaryLogger returns a DialOption that specifies the binary logger for
// this ClientConn.
function with_binary_logger(bl: binarylog::Logger) -> DialOption {
    return new_func_dial_option(function(mutable o: &DialOptions) {
        o.binary_logger = bl
    })
}

// FailOnNonTempDialError returns a DialOption that specifies if gRPC fails on
// non-temporary dial errors. If f is true, and dialer returns a non-temporary
// error, gRPC will fail the connection to the network address and won't try to
// reconnect. The default value of FailOnNonTempDialError is false.
//
// FailOnNonTempDialError only affects the initial dial, and does not do
// anything useful unless you are also using WithBlock().
//
// Use of this feature is not recommended.  For more information, please see:
// https://github.com/grpc/grpc-go/blob/master/Documentation/anti-patterns.md
//
// Deprecated: this DialOption is not supported by NewClient.
// This API may be changed or removed in a
// later release.
export function fail_on_non_temp_dial_error(f: boolean) -> DialOption {
    return new_func_dial_option(function(mutable o: &DialOptions) {
        o.copts.fail_on_non_temp_dial_error = f
    })
}

// WithUserAgent returns a DialOption that specifies a user agent string for all
// the RPCs.
export function with_user_agent(s: string) -> DialOption {
    return new_func_dial_option(function(mutable o: &DialOptions) {
        o.copts.user_agent = s + " " + GRPC_UA
    })
}

// WithKeepaliveParams returns a DialOption that specifies keepalive parameters
// for the client transport.
//
// Keepalive is disabled by default.
export function with_keepalive_params(mutable kp: keepalive::ClientParameters) -> DialOption {
    if kp.time < internal::keepalive_min_ping_time {
        logger.warningf("Adjusting keepalive ping interval to minimum period of %v", internal::keepalive_min_ping_time)
        kp.time = internal::keepalive_min_ping_time
    }
    return new_func_dial_option(function(mutable o: &DialOptions) {
        o.copts.keepalive_params = kp
    })
}

// WithUnaryInterceptor returns a DialOption that specifies the interceptor for
// unary RPCs.
export function with_unary_interceptor(f: UnaryClientInterceptor) -> DialOption {
    return new_func_dial_option(function(mutable o: &DialOptions) {
        o.unary_int = f
    })
}

// WithChainUnaryInterceptor returns a DialOption that specifies the chained
// interceptor for unary RPCs. The first interceptor will be the outer most,
// while the last interceptor will be the inner most wrapper around the real call.
// All interceptors added by this method will be chained, and the interceptor
// defined by WithUnaryInterceptor will always be prepended to the chain.
export function with_chain_unary_interceptor(interceptors: [UnaryClientInterceptor]...) -> DialOption {
    return new_func_dial_option(function(mutable o: &DialOptions) {
        o.chain_unary_ints = o.chain_unary_ints.extend(interceptors)
    })
}

// WithStreamInterceptor returns a DialOption that specifies the interceptor for
// streaming RPCs.
export function with_stream_interceptor(f: StreamClientInterceptor) -> DialOption {
    return new_func_dial_option(function(mutable o: &DialOptions) {
        o.stream_int = f
    })
}

// WithChainStreamInterceptor returns a DialOption that specifies the chained
// interceptor for streaming RPCs. The first interceptor will be the outer most,
// while the last interceptor will be the inner most wrapper around the real call.
// All interceptors added by this method will be chained, and the interceptor
// defined by WithStreamInterceptor will always be prepended to the chain.
export function with_chain_stream_interceptor(interceptors: [StreamClientInterceptor]...) -> DialOption {
    return new_func_dial_option(function(mutable o: &DialOptions) {
        o.chain_stream_ints = o.chain_stream_ints.extend(interceptors)
    })
}

// WithAuthority returns a DialOption that specifies the value to be used as the
// :authority pseudo-header and as the server name in authentication handshake.
// This overrides all other ways of setting authority on the channel, but can be
// overridden per-call by using grpc.CallAuthority.
export function with_authority(a: string) -> DialOption {
    return new_func_dial_option(function(mutable o: &DialOptions) {
        o.authority = a
    })
}

// WithChannelzParentID returns a DialOption that specifies the channelz ID of
// current ClientConn's parent. This function is used in nested channel creation
// (e.g. grpclb dial).
//
// # Experimental
//
// Notice: This API is EXPERIMENTAL and may be changed or removed in a
// later release.
export function with_channelz_parent_id(c: channelz::Identifier) -> DialOption {
    return new_func_dial_option(function(mutable o: &DialOptions) {
        o.channelz_parent = c
    })
}

// WithDisableServiceConfig returns a DialOption that causes gRPC to ignore any
// service config provided by the resolver and provides a hint to the resolver
// to not fetch service configs.
//
// Note that this dial option only disables service config from resolver. If
// default service config is provided, gRPC will use the default service config.
export function with_disable_service_config() -> DialOption {
    return new_func_dial_option(function(mutable o: &DialOptions) {
        o.disable_service_config = true
    })
}

// WithDefaultServiceConfig returns a DialOption that configures the default
// service config, which will be used in cases where:
//
// 1. WithDisableServiceConfig is also used, or
//
// 2. The name resolver does not provide a service config or provides an
// invalid service config.
//
// The parameter s is the JSON representation of the default service config.
// For more information about service configs, see:
// https://github.com/grpc/grpc/blob/master/doc/service_config.md
// For a simple example of usage, see:
// examples/features/load_balancing/client/main.go
export function with_default_service_config(s: string) -> DialOption {
    return new_func_dial_option(function(mutable o: &DialOptions) {
        o.default_service_config_raw_json = &s
    })
}

// WithDisableRetry returns a DialOption that disables retries, even if the
// service config enables them.  This does not impact transparent retries, which
// will happen automatically if no data is written to the wire or if the RPC is
// unprocessed by the remote server.
export function with_disable_retry() -> DialOption {
    return new_func_dial_option(function(mutable o: &DialOptions) {
        o.disable_retry = true
    })
}

// MaxHeaderListSizeDialOption is a DialOption that specifies the maximum
// (uncompressed) size of header list that the client is prepared to accept.
export struct MaxHeaderListSizeDialOption {
    export max_header_list_size: uint32 `json:"MaxHeaderListSize" xml:"MaxHeaderListSize,xdefault"`,
}

function (o: MaxHeaderListSizeDialOption).apply(mutable do: &DialOptions) {
    do.copts.max_header_list_size = &o.max_header_list_size
}

// WithMaxHeaderListSize returns a DialOption that specifies the maximum
// (uncompressed) size of header list that the client is prepared to accept.
export function with_max_header_list_size(s: uint32) -> DialOption {
    return MaxHeaderListSizeDialOption { max_header_list_size: s }
}

// WithDisableHealthCheck disables the LB channel health checking for all
// SubConns of this ClientConn.
//
// # Experimental
//
// Notice: This API is EXPERIMENTAL and may be changed or removed in a
// later release.
export function with_disable_health_check() -> DialOption {
    return new_func_dial_option(function(mutable o: &DialOptions) {
        o.disable_health_check = true
    })
}

function default_dial_options() -> DialOptions {
    return DialOptions { copts: transport::ConnectOptions { read_buffer_size: DEFAULT_READ_BUF_SIZE, write_buffer_size: DEFAULT_WRITE_BUF_SIZE, shared_write_buffer: true, user_agent: GRPC_UA, buffer_pool: mem::default_buffer_pool() }, bs: internalbackoff::default_exponential, idle_timeout: 30 * time::MINUTE, default_scheme: "dns", max_call_attempts: DEFAULT_MAX_CALL_ATTEMPTS, use_proxy: true, enable_local_dns_resolution: false }
}

// withMinConnectDeadline specifies the function that clientconn uses to
// get minConnectDeadline. This can be used to make connection attempts happen
// faster/slower.
//
// For testing purpose only.
function with_min_connect_deadline(f: () -> time::Duration) -> DialOption {
    return new_func_dial_option(function(mutable o: &DialOptions) {
        o.min_connect_timeout = f
    })
}

// withDefaultScheme is used to allow Dial to use "passthrough" as the default
// name resolver, while NewClient uses "dns" otherwise.
function with_default_scheme(s: string) -> DialOption {
    return new_func_dial_option(function(mutable o: &DialOptions) {
        o.default_scheme = s
    })
}

// WithResolvers allows a list of resolver implementations to be registered
// locally with the ClientConn without needing to be globally registered via
// resolver.Register.  They will be matched against the scheme used for the
// current Dial only, and will take precedence over the global registry.
//
// # Experimental
//
// Notice: This API is EXPERIMENTAL and may be changed or removed in a
// later release.
export function with_resolvers(rs: [resolver::Builder]...) -> DialOption {
    return new_func_dial_option(function(mutable o: &DialOptions) {
        o.resolvers = o.resolvers.extend(rs)
    })
}

// WithIdleTimeout returns a DialOption that configures an idle timeout for the
// channel. If the channel is idle for the configured timeout, i.e there are no
// ongoing RPCs and no new RPCs are initiated, the channel will enter idle mode
// and as a result the name resolver and load balancer will be shut down. The
// channel will exit idle mode when the Connect() method is called or when an
// RPC is initiated.
//
// A default timeout of 30 minutes will be used if this dial option is not set
// at dial time and idleness can be disabled by passing a timeout of zero.
//
// # Experimental
//
// Notice: This API is EXPERIMENTAL and may be changed or removed in a
// later release.
export function with_idle_timeout(d: time::Duration) -> DialOption {
    return new_func_dial_option(function(mutable o: &DialOptions) {
        o.idle_timeout = d
    })
}

// WithMaxCallAttempts returns a DialOption that configures the maximum number
// of attempts per call (including retries and hedging) using the channel.
// Service owners may specify a higher value for these parameters, but higher
// values will be treated as equal to the maximum value by the client
// implementation. This mitigates security concerns related to the service
// config being transferred to the client via DNS.
//
// A value of 5 will be used if this dial option is not set or n < 2.
export function with_max_call_attempts(mutable n: integer) -> DialOption {
    return new_func_dial_option(function(mutable o: &DialOptions) {
        if n < 2 {
            n = DEFAULT_MAX_CALL_ATTEMPTS
        }
        o.max_call_attempts = n
    })
}

function with_buffer_pool(buffer_pool_1: mem::BufferPool) -> DialOption {
    return new_func_dial_option(function(mutable o: &DialOptions) {
        o.copts.buffer_pool = buffer_pool_1
    })
}
