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
import math
import net.url
import slices
import strings
import sync
import sync.atomic
import time
import "google.golang.org/grpc/balancer"
import "google.golang.org/grpc/balancer/base"
import "google.golang.org/grpc/balancer/pickfirst"
import "google.golang.org/grpc/codes"
import "google.golang.org/grpc/connectivity"
import "google.golang.org/grpc/credentials"
import "google.golang.org/grpc/experimental/stats" as expstats
import "google.golang.org/grpc/internal"
import "google.golang.org/grpc/internal/channelz"
import "google.golang.org/grpc/internal/grpcsync"
import "google.golang.org/grpc/internal/idle"
import "google.golang.org/grpc/internal/resolver" as iresolver
import "google.golang.org/grpc/internal/stats" as istats
import "google.golang.org/grpc/internal/transport"
import "google.golang.org/grpc/keepalive"
import "google.golang.org/grpc/resolver"
import "google.golang.org/grpc/serviceconfig"
import "google.golang.org/grpc/stats"
import "google.golang.org/grpc/status"
import "google.golang.org/grpc/balancer/roundrobin" as _
import "google.golang.org/grpc/internal/resolver/passthrough" as _
import "google.golang.org/grpc/internal/resolver/unix" as _
import "google.golang.org/grpc/resolver/dns" as _

// minimum time to give a connection to complete
const MIN_CONNECT_TIMEOUT = 20 * time::SECOND

// ErrClientConnClosing indicates that the operation is illegal because
// the ClientConn is closing.
//
// Deprecated: this error should not be relied upon by users; use the status
// code of Canceled instead.
export let err_client_conn_closing = status::error_val(codes::CANCELED, "grpc: the client connection is closing")
// errConnDrain indicates that the connection starts to be drained and does not accept any new RPCs.
let err_conn_drain = errors::new("grpc: the connection is drained")
// errConnClosing indicates that the connection is closing.
let err_conn_closing = errors::new("grpc: the connection is closing")
// errConnIdling indicates the connection is being closed as the channel
// is moving to an idle mode due to inactivity.
let err_conn_idling = errors::new("grpc: the connection is closing due to channel idleness")
// invalidDefaultServiceConfigErrPrefix is used to prefix the json parsing error for the default
// service config.
let invalid_default_service_config_err_prefix = "grpc: the provided default service config is invalid"
// PickFirstBalancerName is the name of the pick_first balancer.
export let pick_first_balancer_name = pickfirst::NAME

// The following errors are returned from Dial and DialContext
// errNoTransportSecurity indicates that there is no transport security
// being set for ClientConn. Users should either set one or explicitly
// call WithInsecure DialOption to disable security.
let err_no_transport_security = errors::new("grpc: no transport security set (use grpc.WithTransportCredentials(insecure.NewCredentials()) explicitly or set credentials)")
// errTransportCredsAndBundle indicates that creds bundle is used together
// with other individual Transport Credentials.
let err_transport_creds_and_bundle = errors::new("grpc: credentials.Bundle may not be used with individual TransportCredentials")
// errNoTransportCredsInBundle indicated that the configured creds bundle
// returned a transport credentials which was nil.
let err_no_transport_creds_in_bundle = errors::new("grpc: credentials.Bundle must return non-nil transport credentials")
// errTransportCredentialsMissing indicates that users want to transmit
// security information (e.g., OAuth2 token) which requires secure
// connection on an insecure connection.
let err_transport_credentials_missing = errors::new("grpc: the credentials require transport level security (use grpc.WithTransportCredentials() to set)")

let disconnections_metric = expstats::register_int64_count(expstats::MetricDescriptor { name: "grpc.subchannel.disconnections", description: "EXPERIMENTAL. Number of times the selected subchannel becomes disconnected.", unit: "{disconnection}", labels: ([string]) { "grpc.target" }, optional_labels: ([string]) { "grpc.lb.backend_service", "grpc.lb.locality", "grpc.disconnect_error" }, default: false })
let connection_attempts_succeeded_metric = expstats::register_int64_count(expstats::MetricDescriptor { name: "grpc.subchannel.connection_attempts_succeeded", description: "EXPERIMENTAL. Number of successful connection attempts.", unit: "{attempt}", labels: ([string]) { "grpc.target" }, optional_labels: ([string]) { "grpc.lb.backend_service", "grpc.lb.locality" }, default: false })
let connection_attempts_failed_metric = expstats::register_int64_count(expstats::MetricDescriptor { name: "grpc.subchannel.connection_attempts_failed", description: "EXPERIMENTAL. Number of failed connection attempts.", unit: "{attempt}", labels: ([string]) { "grpc.target" }, optional_labels: ([string]) { "grpc.lb.backend_service", "grpc.lb.locality" }, default: false })
let open_connections_metric = expstats::register_int64_up_down_count(expstats::MetricDescriptor { name: "grpc.subchannel.open_connections", description: "EXPERIMENTAL. Number of open connections.", unit: "{attempt}", labels: ([string]) { "grpc.target" }, optional_labels: ([string]) { "grpc.lb.backend_service", "grpc.security_level", "grpc.lb.locality" }, default: false })

const DEFAULT_CLIENT_MAX_RECEIVE_MESSAGE_SIZE = 1024 * 1024 * 4
const DEFAULT_CLIENT_MAX_SEND_MESSAGE_SIZE = math::MAX_INT32
// http2IOBufSize specifies the buffer size for sending frames.
const DEFAULT_WRITE_BUF_SIZE = 32 * 1024
const DEFAULT_READ_BUF_SIZE = 32 * 1024

struct DefaultConfigSelector {
    sc: &ServiceConfig,
}

export function (dcs: &DefaultConfigSelector).select_config(rpc_info: iresolver::RPCInfo) -> (&iresolver::RPCConfig, Error) {
    return (&iresolver::RPCConfig { context: rpc_info.context, method_config: get_method_config(dcs.sc, rpc_info.method) }, nil)
}

// NewClient creates a new gRPC "channel" for the target URI provided.  No I/O
// is performed.  Use of the ClientConn for RPCs will automatically cause it to
// connect.  The Connect method may be called to manually create a connection,
// but for most users this should be unnecessary.
//
// The target name syntax is defined in
// https://github.com/grpc/grpc/blob/master/doc/naming.md.  E.g. to use the dns
// name resolver, a "dns:///" prefix may be applied to the target.  The default
// name resolver will be used if no scheme is detected, or if the parsed scheme
// is not a registered name resolver.  The default resolver is "dns" but can be
// overridden using the resolver package's SetDefaultScheme.
//
// Examples:
//
//   - "foo.googleapis.com:8080"
//   - "dns:///foo.googleapis.com:8080"
//   - "dns:///foo.googleapis.com"
//   - "dns:///10.0.0.213:8080"
//   - "dns:///%5B2001:db8:85a3:8d3:1319:8a2e:370:7348%5D:443"
//   - "dns://8.8.8.8/foo.googleapis.com:8080"
//   - "dns://8.8.8.8/foo.googleapis.com"
//   - "zookeeper://zk.example.com:9900/example_service"
//
// The DialOptions returned by WithBlock, WithTimeout,
// WithReturnConnectionError, and FailOnNonTempDialError are ignored by this
// function.
export function new_client(target: string, opts: [DialOption]...) -> (&ClientConn, Error) {
    let mutable err: Error = nil
    _ = err
    let mutable cc = &ClientConn { target_field: target, conns: ({&AddrConn: struct {}})::new(), dopts: default_dial_options() }
    cc.retry_throttler.store((nil as (&RetryThrottler)))
    cc.safe_config_selector.update_config_selector(&DefaultConfigSelector { sc: nil })
    (cc.ctx, cc.cancel) = context::with_cancel(context::background())
    let mutable disable_global_opts = false
    for opt in opts {
        {
            let (_, ok) = try_as<&DisableGlobalDialOptions>(opt)
            if ok {
                disable_global_opts = true
                break
            }
        }
    }
    if not disable_global_opts {
        for opt_1 in global_dial_options {
            opt_1.apply(&cc.dopts)
        }
    }
    for opt_2 in opts {
        opt_2.apply(&cc.dopts)
    }
    {
        let mutable err_1 = cc.init_parsed_target_and_resolver_builder()
        if err_1 != nil {
            return (nil, err_1)
        }
    }
    for opt_3 in global_per_target_dial_options {
        opt_3.dial_option_for_target(cc.parsed_target.url).apply(&cc.dopts)
    }
    chain_unary_client_interceptors(cc)
    chain_stream_client_interceptors(cc)
    {
        let mutable err_2 = cc.validate_transport_credentials()
        if err_2 != nil {
            return (nil, err_2)
        }
    }
    if cc.dopts.default_service_config_raw_json != nil {
        let scpr = parse_service_config(*cc.dopts.default_service_config_raw_json, cc.dopts.max_call_attempts)
        if scpr.err != nil {
            return (nil, fmt::errorf("%s: %v", invalid_default_service_config_err_prefix, scpr.err))
        }
        (cc.dopts.default_service_config, _) = assert_as<&ServiceConfig>(scpr.config)
    }
    cc.keepalive_params = cc.dopts.copts.keepalive_params
    {
        err = cc.init_authority()
        if err != nil {
            return (nil, err)
        }
    }
    cc.channelz_registration(target)
    channelz::infof(logger, cc.channelz, "parsed dial target is: %#v", cc.parsed_target)
    channelz::infof(logger, cc.channelz, "Channel authority set to %q", cc.authority)
    cc.cs_mgr = new_connectivity_state_manager(cc.ctx, cc.channelz)
    cc.picker_wrapper = new_picker_wrapper()
    cc.metrics_recorder_list = istats::new_metrics_recorder_list(cc.dopts.copts.stats_handlers)
    cc.stats_handler = istats::new_combined_handler(cc.dopts.copts.stats_handlers...)
    cc.init_idle_state_locked()
    cc.idleness_mgr = idle::new_manager((cc as (&Idler)), cc.dopts.idle_timeout)
    return (cc, nil)
}

// Dial calls DialContext(context.Background(), target, opts...).
//
// Deprecated: use NewClient instead.  Will be supported throughout 1.x.
export function dial(target: string, opts: [DialOption]...) -> (&ClientConn, Error) {
    return dial_context(context::background(), target, opts...)
}

// DialContext calls NewClient and then exits idle mode.  If WithBlock(true) is
// used, it calls Connect and WaitForStateChange until either the context
// expires or the state of the ClientConn is Ready.
//
// One subtle difference between NewClient and Dial and DialContext is that the
// former uses "dns" as the default name resolver, while the latter use
// "passthrough" for backward compatibility.  This distinction should not matter
// to most users, but could matter to legacy users that specify a custom dialer
// and expect it to receive the target string directly.
//
// Deprecated: use NewClient instead.  Will be supported throughout 1.x.
export function dial_context(mutable ctx: context::Context, target: string, mutable opts: [DialOption]...) -> (&ClientConn, Error) {
    let mutable conn: &ClientConn = nil
    let mutable err: Error = nil
    function() {
        opts = ([DialOption]) { with_default_scheme("passthrough"), with_local_dns_resolution() }.extend(opts)
        let (cc, _tmp) = new_client(target, opts...)
        err = _tmp
        if err != nil {
            (conn, err) = (nil, err)
            return
        }
        defer function() {
            if err != nil {
                cc.close()
            }
        }()
        {
            let mutable err_1 = cc.exit_idle_mode_1()
            if err_1 != nil {
                (conn, err) = (nil, fmt::errorf("failed to exit idle mode: %w", err_1))
                return
            }
        }
        cc.idleness_mgr.unsafe_set_not_idle()
        if not cc.dopts.block {
            (conn, err) = (cc, nil)
            return
        }
        if cc.dopts.timeout > 0 {
            let mutable cancel: context::CancelFunc = nil
            (ctx, cancel) = context::with_timeout(ctx, cc.dopts.timeout)
            defer cancel()
        }
        defer function() {
            wait race {
                ctx.done().receive() => {
                    when {
                        (ctx.err() == err) => {
                            conn = nil
                        }
                        ((err == nil) or not cc.dopts.return_last_error) => {
                            (conn, err) = (nil, ctx.err())
                        }
                        _ => {
                            (conn, err) = (nil, fmt::errorf("%v: %v", ctx.err(), err))
                        }
                    }
                }
                _ => {
                }
            }
        }()
        loop {
            let s = cc.get_state()
            if s == connectivity::IDLE {
                cc.connect()
            }
            if s == connectivity::READY {
                (conn, err) = (cc, nil)
                return
            } else if cc.dopts.copts.fail_on_non_temp_dial_error and (s == connectivity::TRANSIENT_FAILURE) {
                {
                    err = cc.connection_error()
                    if err != nil {
                        let (terr, ok) = try_as<interface { function temporary() -> boolean }>(err)
                        if ok and not terr.temporary() {
                            (conn, err) = (nil, err)
                            return
                        }
                    }
                }
            }
            if not cc.wait_for_state_change(ctx, s) {
                {
                    err = cc.connection_error()
                    if (err != nil) and cc.dopts.return_last_error {
                        (conn, err) = (nil, err)
                        return
                    }
                }
                (conn, err) = (nil, ctx.err())
                return
            }
        }
    }()
    return (conn, err)
}

// addTraceEvent is a helper method to add a trace event on the channel. If the
// channel is a nested one, the same event is also added on the parent channel.
function (cc: &ClientConn).add_trace_event(msg: string) {
    let mutable ted = &channelz::TraceEvent { desc: fmt::sprintf("Channel %s", msg), severity: channelz::CT_INFO }
    if cc.dopts.channelz_parent != nil {
        ted.parent = &channelz::TraceEvent { desc: fmt::sprintf("Nested channel(id:%d) %s", cc.channelz.id, msg), severity: channelz::CT_INFO }
    }
    channelz::add_trace_event(logger, cc.channelz, 1, ted)
}

type Idler = ClientConn

export function (i: &Idler).enter_idle_mode() {
    (i as (&ClientConn)).enter_idle_mode_1()
}

export function (i: &Idler).exit_idle_mode() {
    (i as (&ClientConn)).exit_idle_mode_1()
}

// exitIdleMode moves the channel out of idle mode by recreating the name
// resolver and load balancer.  This should never be called directly; use
// cc.idlenessMgr.ExitIdleMode instead.
function (cc: &ClientConn).exit_idle_mode_1() -> Error {
    cc.mu.lock()
    if cc.conns == nil {
        cc.mu.unlock()
        return err_conn_closing
    }
    cc.mu.unlock()
    cc.cs_mgr.update_state_1(connectivity::CONNECTING)
    {
        let err = cc.resolver_wrapper.start()
        if err != nil {
            logger.warningf("Failed to start resolver: %v", err)
            cc.cs_mgr.update_state_1(connectivity::TRANSIENT_FAILURE)
            cc.mu.lock()
            cc.update_resolver_state_and_unlock(resolver::State {}, err)
            return fmt::errorf("failed to start resolver: %w", err)
        }
    }
    cc.add_trace_event("exiting idle mode")
    return nil
}

// initIdleStateLocked initializes common state to how it should be while idle.
function (mutable cc: &ClientConn).init_idle_state_locked() {
    cc.resolver_wrapper = new_cc_resolver_wrapper(cc)
    cc.balancer_wrapper = new_cc_balancer_wrapper(cc)
    cc.first_resolve_event = grpcsync::new_event()
    cc.conns = ({&AddrConn: struct {}})::new()
}

// enterIdleMode puts the channel in idle mode, and as part of it shuts down the
// name resolver, load balancer, and any subchannels.  This should never be
// called directly; use cc.idlenessMgr.EnterIdleMode instead.
function (cc: &ClientConn).enter_idle_mode_1() {
    cc.mu.lock()
    if cc.conns == nil {
        cc.mu.unlock()
        return
    }
    let conns = cc.conns
    let r_wrapper = cc.resolver_wrapper
    r_wrapper.close_1()
    cc.picker_wrapper.reset()
    let b_wrapper = cc.balancer_wrapper
    b_wrapper.close_1()
    cc.cs_mgr.update_state_1(connectivity::IDLE)
    cc.add_trace_event("entering idle mode")
    cc.init_idle_state_locked()
    cc.mu.unlock()
    r_wrapper.serializer.done().receive()
    b_wrapper.serializer.done().receive()
    for (ac, _) in conns {
        ac.tear_down(err_conn_idling)
    }
}

// validateTransportCredentials performs a series of checks on the configured
// transport credentials. It returns a non-nil error if any of these conditions
// are met:
//   - no transport creds and no creds bundle is configured
//   - both transport creds and creds bundle are configured
//   - creds bundle is configured, but it lacks a transport credentials
//   - insecure transport creds configured alongside call creds that require
//     transport level security
//
// If none of the above conditions are met, the configured credentials are
// deemed valid and a nil error is returned.
function (cc: &ClientConn).validate_transport_credentials() -> Error {
    if (cc.dopts.copts.transport_credentials == nil) and (cc.dopts.copts.creds_bundle == nil) {
        return err_no_transport_security
    }
    if (cc.dopts.copts.transport_credentials != nil) and (cc.dopts.copts.creds_bundle != nil) {
        return err_transport_creds_and_bundle
    }
    if (cc.dopts.copts.creds_bundle != nil) and (cc.dopts.copts.creds_bundle.transport_credentials() == nil) {
        return err_no_transport_creds_in_bundle
    }
    let mutable transport_creds = cc.dopts.copts.transport_credentials
    if transport_creds == nil {
        transport_creds = cc.dopts.copts.creds_bundle.transport_credentials()
    }
    if transport_creds.info().security_protocol == "insecure" {
        for cd in cc.dopts.copts.per_rpc_credentials {
            if cd.require_transport_security() {
                return err_transport_credentials_missing
            }
        }
    }
    return nil
}

// channelzRegistration registers the newly created ClientConn with channelz and
// stores the returned identifier in `cc.channelz`.  A channelz trace event is
// emitted for ClientConn creation. If the newly created ClientConn is a nested
// one, i.e a valid parent ClientConn ID is specified via a dial option, the
// trace event is also added to the parent.
//
// Doesn't grab cc.mu as this method is expected to be called only at Dial time.
function (mutable cc: &ClientConn).channelz_registration(target: string) {
    let (parent_channel, _) = try_as<&channelz::Channel>(cc.dopts.channelz_parent)
    cc.channelz = channelz::register_channel(parent_channel, target)
    cc.add_trace_event(fmt::sprintf("created for target %q", target))
}

// chainUnaryClientInterceptors chains all unary client interceptors into one.
function chain_unary_client_interceptors(mutable cc: &ClientConn) {
    let mutable interceptors = cc.dopts.chain_unary_ints
    if cc.dopts.unary_int != nil {
        interceptors = ([UnaryClientInterceptor]) { cc.dopts.unary_int }.extend(interceptors)
    }
    let mutable chained_int: UnaryClientInterceptor = nil
    if interceptors.length() == 0 {
        chained_int = nil
    } else if interceptors.length() == 1 {
        chained_int = interceptors[0]
    } else {
        chained_int = function(ctx: context::Context, method_1: string, req: any, reply: any, cc_1: &ClientConn, invoker: UnaryInvoker, opts: [CallOption]...) -> Error {
            return interceptors[0](ctx, method_1, req, reply, cc_1, get_chain_unary_invoker(interceptors, 0, invoker), opts...)
        }
    }
    cc.dopts.unary_int = chained_int
}

// getChainUnaryInvoker recursively generate the chained unary invoker.
function get_chain_unary_invoker(interceptors: [UnaryClientInterceptor], curr: integer, final_invoker: UnaryInvoker) -> UnaryInvoker {
    if curr == (interceptors.length() - 1) {
        return final_invoker
    }
    return function(ctx: context::Context, method_1: string, req: any, reply: any, cc: &ClientConn, opts: [CallOption]...) -> Error {
        return interceptors[curr + 1](ctx, method_1, req, reply, cc, get_chain_unary_invoker(interceptors, curr + 1, final_invoker), opts...)
    }
}

// chainStreamClientInterceptors chains all stream client interceptors into one.
function chain_stream_client_interceptors(mutable cc: &ClientConn) {
    let mutable interceptors = cc.dopts.chain_stream_ints
    if cc.dopts.stream_int != nil {
        interceptors = ([StreamClientInterceptor]) { cc.dopts.stream_int }.extend(interceptors)
    }
    let mutable chained_int: StreamClientInterceptor = nil
    if interceptors.length() == 0 {
        chained_int = nil
    } else if interceptors.length() == 1 {
        chained_int = interceptors[0]
    } else {
        chained_int = function(ctx: context::Context, desc: &StreamDesc, cc_1: &ClientConn, method_1: string, streamer: Streamer, opts: [CallOption]...) -> (ClientStream, Error) {
            return interceptors[0](ctx, desc, cc_1, method_1, get_chain_streamer(interceptors, 0, streamer), opts...)
        }
    }
    cc.dopts.stream_int = chained_int
}

// getChainStreamer recursively generate the chained client stream constructor.
function get_chain_streamer(interceptors: [StreamClientInterceptor], curr: integer, final_streamer: Streamer) -> Streamer {
    if curr == (interceptors.length() - 1) {
        return final_streamer
    }
    return function(ctx: context::Context, desc: &StreamDesc, cc: &ClientConn, method_1: string, opts: [CallOption]...) -> (ClientStream, Error) {
        return interceptors[curr + 1](ctx, desc, cc, method_1, get_chain_streamer(interceptors, curr + 1, final_streamer), opts...)
    }
}

// newConnectivityStateManager creates an connectivityStateManager with
// the specified channel.
function new_connectivity_state_manager(ctx: context::Context, channel: &channelz::Channel) -> &ConnectivityStateManager {
    return &ConnectivityStateManager { channelz: channel, pub_sub: grpcsync::new_pub_sub(ctx) }
}

// connectivityStateManager keeps the connectivity.State of ClientConn.
// This struct will eventually be exported so the balancers can access it.
//
// TODO: If possible, get rid of the `connectivityStateManager` type, and
// provide this functionality using the `PubSub`, to avoid keeping track of
// the connectivity state at two places.
struct ConnectivityStateManager {
    mu: sync::Mutex,
    state: connectivity::State,
    notify_chan: Channel<struct {}>,
    channelz: &channelz::Channel,
    pub_sub: &grpcsync::PubSub,
}

// updateState updates the connectivity.State of ClientConn.
// If there's a change it notifies goroutines waiting on state change to
// happen.
function (mutable csm: &ConnectivityStateManager).update_state_1(state: connectivity::State) {
    csm.mu.lock()
    defer csm.mu.unlock()
    if csm.state == connectivity::SHUTDOWN {
        return
    }
    if csm.state == state {
        return
    }
    csm.state = state
    csm.channelz.channel_metrics.state.store(&state)
    csm.pub_sub.publish(state)
    channelz::infof(logger, csm.channelz, "Channel Connectivity change to %v", state)
    if csm.notify_chan != nil {
        close(csm.notify_chan)
        csm.notify_chan = nil
    }
}

function (csm: &ConnectivityStateManager).get_state_1() -> connectivity::State {
    csm.mu.lock()
    defer csm.mu.unlock()
    return csm.state
}

function (mutable csm: &ConnectivityStateManager).get_notify_chan() -> Channel<struct {}> {
    csm.mu.lock()
    defer csm.mu.unlock()
    if csm.notify_chan == nil {
        csm.notify_chan = Channel<struct {}>::new()
    }
    return csm.notify_chan
}

// ClientConnInterface defines the functions clients need to perform unary and
// streaming RPCs.  It is implemented by *ClientConn, and is only intended to
// be referenced by generated code.
export interface ClientConnInterface {
    function invoke(ctx: context::Context, method: string, args: any, reply: any, opts: [CallOption]...) -> Error
    function new_stream(ctx: context::Context, desc: &StreamDesc, method: string, opts: [CallOption]...) -> (ClientStream, Error)
}

// Assert *ClientConn implements ClientConnInterface.
let _: ClientConnInterface = (nil as (&ClientConn))

// ClientConn represents a virtual connection to a conceptual endpoint, to
// perform RPCs.
//
// A ClientConn is free to have zero or more actual connections to the endpoint
// based on configuration, load, etc. It is also free to determine which actual
// endpoints to use and may change it every RPC, permitting client-side load
// balancing.
//
// A ClientConn encapsulates a range of functionality including name
// resolution, TCP connection establishment (with retries and backoff) and TLS
// handshakes. It also handles errors on established connections by
// re-resolving the name and reconnecting.
export struct ClientConn {
    ctx: context::Context,
    cancel: context::CancelFunc,
    target_field: string,
    parsed_target: resolver::Target,
    authority: string,
    dopts: DialOptions,
    channelz: &channelz::Channel,
    resolver_builder: resolver::Builder,
    idleness_mgr: &idle::Manager,
    metrics_recorder_list: &istats::MetricsRecorderList,
    stats_handler: stats::Handler,
    cs_mgr: &ConnectivityStateManager,
    picker_wrapper: &PickerWrapper,
    safe_config_selector: iresolver::SafeConfigSelector,
    retry_throttler: atomic::Value,
    mu: sync::RWMutex,
    resolver_wrapper: &CcResolverWrapper,
    balancer_wrapper: &CcBalancerWrapper,
    sc: &ServiceConfig,
    conns: {&AddrConn: struct {}},
    keepalive_params: keepalive::ClientParameters,
    first_resolve_event: &grpcsync::Event,
    lce_mu: sync::Mutex,
    last_connection_error: Error,
}

// WaitForStateChange waits until the connectivity.State of ClientConn changes from sourceState or
// ctx expires. A true value is returned in former case and false in latter.
export function (cc: &ClientConn).wait_for_state_change(ctx: context::Context, source_state: connectivity::State) -> boolean {
    let ch = cc.cs_mgr.get_notify_chan()
    if cc.cs_mgr.get_state_1() != source_state {
        return true
    }
    wait race {
        ctx.done().receive() => {
            return false
        }
        ch.receive() => {
            return true
        }
    }
}

// GetState returns the connectivity.State of ClientConn.
export function (cc: &ClientConn).get_state() -> connectivity::State {
    return cc.cs_mgr.get_state_1()
}

// Connect causes all subchannels in the ClientConn to attempt to connect if
// the channel is idle.  Does not wait for the connection attempts to begin
// before returning.
//
// # Experimental
//
// Notice: This API is EXPERIMENTAL and may be changed or removed in a later
// release.
export function (cc: &ClientConn).connect() {
    cc.idleness_mgr.exit_idle_mode()
    cc.mu.lock()
    cc.balancer_wrapper.exit_idle()
    cc.mu.unlock()
}

// waitForResolvedAddrs blocks until the resolver provides addresses or the
// context expires, whichever happens first.
//
// Error is nil unless the context expires first; otherwise returns a status
// error based on the context.
//
// The returned boolean indicates whether it did block or not. If the
// resolution has already happened once before, it returns false without
// blocking. Otherwise, it wait for the resolution and return true if
// resolution has succeeded or return false along with error if resolution has
// failed.
function (cc: &ClientConn).wait_for_resolved_addrs(ctx: context::Context) -> (boolean, Error) {
    if cc.first_resolve_event.has_fired() {
        return (false, nil)
    }
    internal::new_stream_waiting_for_resolver()
    wait race {
        cc.first_resolve_event.done().receive() => {
            return (true, nil)
        }
        ctx.done().receive() => {
            return (false, status::from_context_error(ctx.err()).err())
        }
        cc.ctx.done().receive() => {
            return (false, err_client_conn_closing)
        }
    }
}

let mutable empty_service_config: &ServiceConfig

function init() {
    let cfg = parse_service_config("{}", DEFAULT_MAX_CALL_ATTEMPTS)
    if cfg.err != nil {
        panic(fmt::sprintf("impossible error parsing empty service config: %v", cfg.err))
    }
    empty_service_config = assert_as<&ServiceConfig>(cfg.config)
    internal::subscribe_to_connectivity_state_changes = function(cc: &ClientConn, s: grpcsync::Subscriber) -> () -> unit {
        return cc.cs_mgr.pub_sub.subscribe(s)
    }
    internal::enter_idle_mode_for_testing = function(cc_1: &ClientConn) {
        cc_1.idleness_mgr.enter_idle_mode_for_testing()
    }
    internal::exit_idle_mode_for_testing = function(cc_2: &ClientConn) {
        cc_2.idleness_mgr.exit_idle_mode()
    }
}

function (cc: &ClientConn).maybe_apply_default_service_config() {
    if cc.sc != nil {
        cc.apply_service_config_and_balancer(cc.sc, nil)
        return
    }
    if cc.dopts.default_service_config != nil {
        cc.apply_service_config_and_balancer(cc.dopts.default_service_config, &DefaultConfigSelector { sc: cc.dopts.default_service_config })
    } else {
        cc.apply_service_config_and_balancer(empty_service_config, &DefaultConfigSelector { sc: empty_service_config })
    }
}

function (cc: &ClientConn).update_resolver_state_and_unlock(s: resolver::State, err: Error) -> Error {
    defer cc.first_resolve_event.fire()
    if cc.conns == nil {
        cc.mu.unlock()
        return nil
    }
    if err != nil {
        cc.maybe_apply_default_service_config()
        cc.balancer_wrapper.resolver_error(err)
        cc.mu.unlock()
        return balancer::err_bad_resolver_state
    }
    let mutable ret: Error = nil
    if cc.dopts.disable_service_config {
        channelz::infof(logger, cc.channelz, "ignoring service config from resolver (%v) and applying the default because service config is disabled", s.service_config)
        cc.maybe_apply_default_service_config()
    } else if s.service_config == nil {
        cc.maybe_apply_default_service_config()
    } else {
        {
            let (sc, ok) = try_as<&ServiceConfig>(s.service_config.config)
            if (s.service_config.err == nil) and ok {
                let mutable config_selector = iresolver::get_config_selector(s)
                if config_selector != nil {
                    if assert_as<&ServiceConfig>(s.service_config.config).methods.length() != 0 {
                        channelz::infof(logger, cc.channelz, "method configs in service config will be ignored due to presence of config selector")
                    }
                } else {
                    config_selector = &DefaultConfigSelector { sc: sc }
                }
                cc.apply_service_config_and_balancer(sc, config_selector)
            } else {
                ret = balancer::err_bad_resolver_state
                if cc.sc == nil {
                    cc.apply_failing_lb_locked(s.service_config)
                    cc.mu.unlock()
                    return ret
                }
            }
        }
    }
    let bal_cfg = cc.sc.lb_config
    let bw = cc.balancer_wrapper
    cc.mu.unlock()
    let uccs_err = bw.update_client_conn_state(&balancer::ClientConnState { resolver_state: s, balancer_config: bal_cfg })
    if ret == nil {
        ret = uccs_err
    }
    return ret
}

// applyFailingLBLocked is akin to configuring an LB policy on the channel which
// always fails RPCs. Here, an actual LB policy is not configured, but an always
// erroring picker is configured, which returns errors with information about
// what was invalid in the received service config. A config selector with no
// service config is configured, and the connectivity state of the channel is
// set to TransientFailure.
function (cc: &ClientConn).apply_failing_lb_locked(sc: &serviceconfig::ParseResult) {
    let mutable err: Error = nil
    if sc.err != nil {
        err = status::errorf(codes::UNAVAILABLE, "error parsing service config: %v", sc.err)
    } else {
        err = status::errorf(codes::UNAVAILABLE, "illegal service config type: %T", sc.config)
    }
    cc.safe_config_selector.update_config_selector(&DefaultConfigSelector { sc: nil })
    cc.picker_wrapper.update_picker(base::new_err_picker(err))
    cc.cs_mgr.update_state_1(connectivity::TRANSIENT_FAILURE)
}

// Makes a copy of the input addresses slice. Addresses are passed during
// subconn creation and address update operations.
function copy_addresses(in: [resolver::Address]) -> [resolver::Address] {
    let out = ([resolver::Address])::with_length(in.length())
    out.copy_from(in)
    return out
}

// newAddrConnLocked creates an addrConn for addrs and adds it to cc.conns.
//
// Caller needs to make sure len(addrs) > 0.
function (mutable cc: &ClientConn).new_addr_conn_locked(addrs: [resolver::Address], opts: balancer::NewSubConnOptions) -> (&AddrConn, Error) {
    if cc.conns == nil {
        return (nil, err_client_conn_closing)
    }
    let mutable ac = &AddrConn { state: connectivity::IDLE, cc: cc, addrs: copy_addresses(addrs), scopts: opts, dopts: cc.dopts, channelz: channelz::register_sub_channel(cc.channelz, ""), reset_backoff: Channel<struct {}>::new() }
    ac.update_telemetry_labels_locked()
    (ac.ctx, ac.cancel) = context::with_cancel(cc.ctx)
    ac.channelz.channel_metrics.target.store(&addrs[0].addr)
    channelz::add_trace_event(logger, ac.channelz, 0, &channelz::TraceEvent { desc: "Subchannel created", severity: channelz::CT_INFO, parent: &channelz::TraceEvent { desc: fmt::sprintf("Subchannel(id:%d) created", ac.channelz.id), severity: channelz::CT_INFO } })
    cc.conns[ac] = struct {} {}
    return (ac, nil)
}

// removeAddrConn removes the addrConn in the subConn from clientConn.
// It also tears down the ac with the given error.
function (cc: &ClientConn).remove_addr_conn(ac: &AddrConn, err: Error) {
    cc.mu.lock()
    if cc.conns == nil {
        cc.mu.unlock()
        return
    }
    cc.conns.remove(ac)
    cc.mu.unlock()
    ac.tear_down(err)
}

// Target returns the target string of the ClientConn.
export function (cc: &ClientConn).target() -> string {
    return cc.target_field
}

// CanonicalTarget returns the canonical target string used when creating cc.
//
// This always has the form "<scheme>://[authority]/<endpoint>".  For example:
//
//   - "dns:///example.com:42"
//   - "dns://8.8.8.8/example.com:42"
//   - "unix:///path/to/socket"
export function (cc: &ClientConn).canonical_target() -> string {
    return cc.parsed_target.string()
}

function (cc: &ClientConn).incr_calls_started() {
    cc.channelz.channel_metrics.calls_started.add(1)
    cc.channelz.channel_metrics.last_call_started_timestamp.store(time::now().unix_nano())
}

function (cc: &ClientConn).incr_calls_succeeded() {
    cc.channelz.channel_metrics.calls_succeeded.add(1)
}

function (cc: &ClientConn).incr_calls_failed() {
    cc.channelz.channel_metrics.calls_failed.add(1)
}

// connect starts creating a transport.
// It does nothing if the ac is not IDLE.
// TODO(bar) Move this to the addrConn section.
function (ac: &AddrConn).connect_1() {
    ac.mu.lock()
    if ac.state == connectivity::SHUTDOWN {
        if logger.v(2) {
            logger.infof("connect called on shutdown addrConn; ignoring.")
        }
        ac.mu.unlock()
        return
    }
    if ac.state != connectivity::IDLE {
        if logger.v(2) {
            logger.infof("connect called on addrConn in non-idle state (%v); ignoring.", ac.state)
        }
        ac.mu.unlock()
        return
    }
    ac.reset_transport_and_unlock()
}

// equalAddressIgnoringBalAttributes returns true is a and b are considered equal.
// This is different from the Equal method on the resolver.Address type which
// considers all fields to determine equality. Here, we only consider fields
// that are meaningful to the subConn.
function equal_address_ignoring_bal_attributes(a: &resolver::Address, b: &resolver::Address) -> boolean {
    return (a.addr == b.addr) and (a.server_name == b.server_name) and a.attributes.equal(b.attributes) and (a.metadata == b.metadata)
}

function equal_addresses_ignoring_bal_attributes(a: [resolver::Address], b: [resolver::Address]) -> boolean {
    return slices::equal_func(a, b, function(a_1: resolver::Address, b_1: resolver::Address) -> boolean {
        return equal_address_ignoring_bal_attributes(&a_1, &b_1)
    })
}

// updateAddrs updates ac.addrs with the new addresses list and handles active
// connections or connection attempts.
function (mutable ac: &AddrConn).update_addrs(mutable addrs: [resolver::Address]) {
    addrs = copy_addresses(addrs)
    let mutable limit = addrs.length()
    if limit > 5 {
        limit = 5
    }
    channelz::infof(logger, ac.channelz, "addrConn: updateAddrs addrs (%d of %d): %v", limit, addrs.length(), addrs[..<limit])
    ac.mu.lock()
    if equal_addresses_ignoring_bal_attributes(ac.addrs, addrs) {
        ac.mu.unlock()
        return
    }
    ac.addrs = addrs
    ac.update_telemetry_labels_locked()
    if (ac.state == connectivity::SHUTDOWN) or (ac.state == connectivity::TRANSIENT_FAILURE) or (ac.state == connectivity::IDLE) {
        ac.mu.unlock()
        return
    }
    if ac.state == connectivity::READY {
        for a in addrs {
            a.server_name = ac.cc.get_server_name(a)
            if equal_address_ignoring_bal_attributes(&a, &ac.cur_addr) {
                ac.mu.unlock()
                return
            }
        }
    }
    ac.cancel()
    (ac.ctx, ac.cancel) = context::with_cancel(ac.cc.ctx)
    if ac.transport != nil {
        defer ac.transport.graceful_close()
        ac.transport = nil
    }
    if addrs.length() == 0 {
        ac.update_connectivity_state(connectivity::IDLE, nil)
    }
    concurrently { ac.reset_transport_and_unlock() }
}

// getServerName determines the serverName to be used in the connection
// handshake. The default value for the serverName is the authority on the
// ClientConn, which either comes from the user's dial target or through an
// authority override specified using the WithAuthority dial option. Name
// resolvers can specify a per-address override for the serverName through the
// resolver.Address.ServerName field which is used only if the WithAuthority
// dial option was not used. The rationale is that per-address authority
// overrides specified by the name resolver can represent a security risk, while
// an override specified by the user is more dependable since they probably know
// what they are doing.
function (cc: &ClientConn).get_server_name(addr: resolver::Address) -> string {
    if cc.dopts.authority != "" {
        return cc.dopts.authority
    }
    if addr.server_name != "" {
        return addr.server_name
    }
    return cc.authority
}

function get_method_config(sc: &ServiceConfig, method_1: string) -> MethodConfig {
    if sc == nil {
        return MethodConfig {}
    }
    {
        let (m, ok) = sc.methods[method_1]
        if ok {
            return m
        }
    }
    let i = strings::last_index(method_1, "/")
    {
        let (m_1, ok_1) = sc.methods[method_1[..<i + 1]]
        if ok_1 {
            return m_1
        }
    }
    return sc.methods[""]
}

// GetMethodConfig gets the method config of the input method.
// If there's an exact match for input method (i.e. /service/method), we return
// the corresponding MethodConfig.
// If there isn't an exact match for the input method, we look for the service's default
// config under the service (i.e /service/) and then for the default for all services (empty string).
//
// If there is a default MethodConfig for the service, we return it.
// Otherwise, we return an empty MethodConfig.
export function (cc: &ClientConn).get_method_config(method_1: string) -> MethodConfig {
    cc.mu.r_lock()
    defer cc.mu.r_unlock()
    return get_method_config(cc.sc, method_1)
}

function (cc: &ClientConn).health_check_config() -> &HealthCheckConfig {
    cc.mu.r_lock()
    defer cc.mu.r_unlock()
    if cc.sc == nil {
        return nil
    }
    return cc.sc.health_check_config
}

function (mutable cc: &ClientConn).apply_service_config_and_balancer(sc: &ServiceConfig, config_selector: iresolver::ConfigSelector) {
    if sc == nil {
        return
    }
    cc.sc = sc
    if config_selector != nil {
        cc.safe_config_selector.update_config_selector(config_selector)
    }
    if cc.sc.retry_throttling != nil {
        let new_throttler = &RetryThrottler { tokens: cc.sc.retry_throttling.max_tokens, max: cc.sc.retry_throttling.max_tokens, thresh: cc.sc.retry_throttling.max_tokens / 2, ratio: cc.sc.retry_throttling.token_ratio }
        cc.retry_throttler.store(new_throttler)
    } else {
        cc.retry_throttler.store((nil as (&RetryThrottler)))
    }
}

function (cc: &ClientConn).resolve_now_1(o: resolver::ResolveNowOptions) {
    cc.mu.r_lock()
    cc.resolver_wrapper.resolve_now_1(o)
    cc.mu.r_unlock()
}

function (cc: &ClientConn).resolve_now_locked(o: resolver::ResolveNowOptions) {
    cc.resolver_wrapper.resolve_now_1(o)
}

// ResetConnectBackoff wakes up all subchannels in transient failure and causes
// them to attempt another connection immediately.  It also resets the backoff
// times used for subsequent attempts regardless of the current state.
//
// In general, this function should not be used.  Typical service or network
// outages result in a reasonable client reconnection strategy by default.
// However, if a previously unavailable network becomes available, this may be
// used to trigger an immediate reconnect.
//
// # Experimental
//
// Notice: This API is EXPERIMENTAL and may be changed or removed in a
// later release.
export function (cc: &ClientConn).reset_connect_backoff() {
    cc.mu.lock()
    let conns = cc.conns
    cc.mu.unlock()
    for (ac, _) in conns {
        ac.reset_connect_backoff_1()
    }
}

// Close tears down the ClientConn and all underlying connections.
export function (mutable cc: &ClientConn).close() -> Error {
    defer function() {
        cc.cancel()
        cc.cs_mgr.pub_sub.done().receive()
    }()
    cc.idleness_mgr.close()
    cc.mu.lock()
    if cc.conns == nil {
        cc.mu.unlock()
        return err_client_conn_closing
    }
    let conns = cc.conns
    cc.conns = nil
    cc.cs_mgr.update_state_1(connectivity::SHUTDOWN)
    cc.mu.unlock()
    cc.resolver_wrapper.close_1()
    cc.safe_config_selector.update_config_selector(&DefaultConfigSelector { sc: nil })
    cc.picker_wrapper.close_1()
    cc.balancer_wrapper.close_1()
    cc.resolver_wrapper.serializer.done().receive()
    cc.balancer_wrapper.serializer.done().receive()
    let wg: sync::WaitGroup = sync::WaitGroup {}
    for (ac, _) in conns {
        wg.add(1)
        concurrently { function(ac_1: &AddrConn) {
                defer wg.done()
                ac_1.tear_down(err_client_conn_closing)
            }(ac) }
    }
    wg.wait()
    cc.add_trace_event("deleted")
    channelz::remove_entry(cc.channelz.id)
    return nil
}

// addrConn is a network connection to a given address.
struct AddrConn {
    ctx: context::Context,
    cancel: context::CancelFunc,
    cc: &ClientConn,
    dopts: DialOptions,
    acbw: &AcBalancerWrapper,
    scopts: balancer::NewSubConnOptions,
    transport: transport::ClientTransport,
    mu: sync::Mutex,
    cur_addr: resolver::Address,
    addrs: [resolver::Address],
    state: connectivity::State,
    backoff_idx: integer,
    reset_backoff: Channel<struct {}>,
    channelz: &channelz::SubChannel,
    locality_label: string,
    backend_service_label: string,
    disconnect_error_label: string,
}

// Note: this requires a lock on ac.mu.
function (mutable ac: &AddrConn).update_connectivity_state(s: connectivity::State, last_err: Error) {
    if ac.state == s {
        return
    }
    if (ac.state == connectivity::READY) or ((ac.state == connectivity::CONNECTING) and (s == connectivity::IDLE)) {
        let mutable disconnect_error = ac.disconnect_error_label
        if disconnect_error == "" {
            disconnect_error = "unknown"
        }
        disconnections_metric.record(ac.cc.metrics_recorder_list, 1, ac.cc.target_field, ac.backend_service_label, ac.locality_label, disconnect_error)
        open_connections_metric.record(ac.cc.metrics_recorder_list, -1, ac.cc.target_field, ac.backend_service_label, ac.security_level_locked(), ac.locality_label)
    }
    ac.disconnect_error_label = ""
    ac.state = s
    ac.channelz.channel_metrics.state.store(&s)
    if last_err == nil {
        channelz::infof(logger, ac.channelz, "Subchannel Connectivity change to %v", s)
    } else {
        channelz::infof(logger, ac.channelz, "Subchannel Connectivity change to %v, last error: %s", s, last_err)
    }
    ac.acbw.update_state_1(s, last_err)
}

// adjustParams updates parameters used to create transports upon
// receiving a GoAway.
function (mutable ac: &AddrConn).adjust_params(r: transport::GoAwayReason) {
    if r == transport::GO_AWAY_TOO_MANY_PINGS {
        let v = 2 * ac.dopts.copts.keepalive_params.time
        ac.cc.mu.lock()
        if v > ac.cc.keepalive_params.time {
            ac.cc.keepalive_params.time = v
        }
        ac.cc.mu.unlock()
    }
}

// resetTransportAndUnlock unconditionally connects the addrConn.
//
// ac.mu must be held by the caller, and this function will guarantee it is released.
function (mutable ac: &AddrConn).reset_transport_and_unlock() {
    let ac_ctx = ac.ctx
    if ac_ctx.err() != nil {
        ac.mu.unlock()
        return
    }
    let addrs = ac.addrs
    let backoff_for = ac.dopts.bs.backoff(ac.backoff_idx)
    let mutable dial_duration = MIN_CONNECT_TIMEOUT
    if ac.dopts.min_connect_timeout != nil {
        dial_duration = ac.dopts.min_connect_timeout()
    }
    if dial_duration < backoff_for {
        dial_duration = backoff_for
    }
    let connect_deadline = time::now().add(dial_duration)
    ac.update_connectivity_state(connectivity::CONNECTING, nil)
    ac.mu.unlock()
    {
        let err = ac.try_all_addrs(ac_ctx, addrs, connect_deadline)
        if err != nil {
            if not errors::is(err, context::canceled) {
                connection_attempts_failed_metric.record(ac.cc.metrics_recorder_list, 1, ac.cc.target_field, ac.backend_service_label, ac.locality_label)
            } else {
                if logger.v(2) {
                    logger.infof("Context cancellation detected; not recording this as a failed connection attempt.")
                }
            }
            ac.cc.resolve_now_1(resolver::ResolveNowOptions {})
            ac.mu.lock()
            if ac_ctx.err() != nil {
                ac.mu.unlock()
                return
            }
            ac.update_connectivity_state(connectivity::TRANSIENT_FAILURE, err)
            let b = ac.reset_backoff
            ac.mu.unlock()
            let timer = time::new_timer(backoff_for)
            wait race {
                timer.c.receive() => {
                    ac.mu.lock()
                    ac.backoff_idx += 1
                    ac.mu.unlock()
                }
                b.receive() => {
                    timer.stop()
                }
                ac_ctx.done().receive() => {
                    timer.stop()
                    return
                }
            }
            ac.mu.lock()
            if ac_ctx.err() == nil {
                ac.update_connectivity_state(connectivity::IDLE, err)
            }
            ac.mu.unlock()
            return
        }
    }
    ac.mu.lock()
    connection_attempts_succeeded_metric.record(ac.cc.metrics_recorder_list, 1, ac.cc.target_field, ac.backend_service_label, ac.locality_label)
    open_connections_metric.record(ac.cc.metrics_recorder_list, 1, ac.cc.target_field, ac.backend_service_label, ac.security_level_locked(), ac.locality_label)
    ac.backoff_idx = 0
    ac.mu.unlock()
}

// updateTelemetryLabelsLocked calculates and caches the telemetry labels based on the
// first address in addrConn.
function (mutable ac: &AddrConn).update_telemetry_labels_locked() {
    let (labels_func, ok) = try_as<(resolver::Address) -> {string: string}>(internal::address_to_telemetry_labels)
    if not ok or (ac.addrs.length() == 0) {
        ac.locality_label = ""
        ac.backend_service_label = ""
        return
    }
    let labels = labels_func(ac.addrs[0])
    ac.locality_label = labels["grpc.lb.locality"]
    ac.backend_service_label = labels["grpc.lb.backend_service"]
}

struct SecurityLevelKey {
}

function (mutable ac: &AddrConn).security_level_locked() -> string {
    let mutable sec_level: string = ""
    if ac.transport == nil {
        (sec_level, _) = assert_as<string>(ac.cur_addr.attributes.value(SecurityLevelKey {}))
        return sec_level
    }
    let auth_info = ac.transport.peer().auth_info
    {
        let (ci, ok) = try_as<interface { function get_common_auth_info() -> credentials::CommonAuthInfo }>(auth_info)
        if ok {
            sec_level = ci.get_common_auth_info().security_level.string()
            ac.cur_addr.attributes = ac.cur_addr.attributes.with_value(SecurityLevelKey {}, sec_level)
        }
    }
    return sec_level
}

// tryAllAddrs tries to create a connection to the addresses, and stop when at
// the first successful one. It returns an error if no address was successfully
// connected, or updates ac appropriately with the new transport.
function (mutable ac: &AddrConn).try_all_addrs(ctx: context::Context, addrs: [resolver::Address], connect_deadline: time::Time) -> Error {
    let mutable first_conn_err: Error = nil
    for addr in addrs {
        ac.channelz.channel_metrics.target.store(&addr.addr)
        if ctx.err() != nil {
            return err_conn_closing
        }
        ac.mu.lock()
        ac.cc.mu.r_lock()
        ac.dopts.copts.keepalive_params = ac.cc.keepalive_params
        ac.cc.mu.r_unlock()
        let mutable copts = ac.dopts.copts
        if ac.scopts.creds_bundle != nil {
            copts.creds_bundle = ac.scopts.creds_bundle
        }
        ac.mu.unlock()
        channelz::infof(logger, ac.channelz, "Subchannel picks a new address %q to connect", addr.addr)
        let err = ac.create_transport(ctx, addr, copts, connect_deadline)
        if err == nil {
            return nil
        }
        if first_conn_err == nil {
            first_conn_err = err
        }
        ac.cc.update_connection_error(err)
    }
    return first_conn_err
}

// createTransport creates a connection to addr. It returns an error if the
// address was not successfully connected, or updates ac appropriately with the
// new transport.
function (mutable ac: &AddrConn).create_transport(ctx: context::Context, mutable addr: resolver::Address, mutable copts: transport::ConnectOptions, connect_deadline: time::Time) -> Error {
    addr.server_name = ac.cc.get_server_name(addr)
    let (hctx, hcancel) = context::with_cancel(ctx)
    let on_close = function(info: transport::GoAwayInfo) {
        ac.mu.lock()
        defer ac.mu.unlock()
        ac.adjust_params(info.reason)
        if ctx.err() != nil {
            return
        }
        hcancel()
        if ac.transport == nil {
            return
        }
        ac.transport = nil
        ac.disconnect_error_label = disconnect_error_string(info)
        ac.cc.resolve_now_1(resolver::ResolveNowOptions {})
        ac.update_connectivity_state(connectivity::IDLE, nil)
    }
    let (connect_ctx, cancel) = context::with_deadline(ctx, connect_deadline)
    defer cancel()
    copts.channelz_parent = ac.channelz
    let (new_tr, err) = transport::new_http2_client(connect_ctx, ac.cc.ctx, addr, copts, on_close)
    if err != nil {
        if logger.v(2) {
            logger.infof("Creating new client transport to %q: %v", addr, err)
        }
        hcancel()
        channelz::warningf(logger, ac.channelz, "grpc: addrConn.createTransport failed to connect to %s. Err: %v", addr, err)
        return err
    }
    ac.mu.lock()
    if ctx.err() != nil {
        ac.mu.unlock()
        new_tr.close(transport::err_conn_closing)
        return nil
    }
    defer ac.mu.unlock()
    if hctx.err() != nil {
        ac.update_connectivity_state(connectivity::IDLE, nil)
        return nil
    }
    ac.cur_addr = addr
    ac.transport = new_tr
    ac.start_health_check(hctx)
    return nil
}

// disconnectErrorString returns the grpc.disconnect_error metric label corresponding
// to the provided transport.GoAwayInfo, as specified by gRFC A94:
// https://github.com/grpc/proposal/blob/master/A94-grpc-subchannel-disconnections-metrics.md
function disconnect_error_string(info: transport::GoAwayInfo) -> string {
    if info.reason != transport::GO_AWAY_INVALID {
        return fmt::sprintf("GOAWAY %s", info.go_away_code.string())
    }
    if info.err == nil {
        return "unknown"
    }
    return disconnect_error_label(info.err)
}

// startHealthCheck starts the health checking stream (RPC) to watch the health
// stats of this connection if health checking is requested and configured.
//
// LB channel health checking is enabled when all requirements below are met:
// 1. it is not disabled by the user with the WithDisableHealthCheck DialOption
// 2. internal.HealthCheckFunc is set by importing the grpc/health package
// 3. a service config with non-empty healthCheckConfig field is provided
// 4. the load balancer requests it
//
// It sets addrConn to READY if the health checking stream is not started.
//
// Caller must hold ac.mu.
function (ac: &AddrConn).start_health_check(ctx: context::Context) {
    let mutable healthcheck_managing_state: boolean = false
    defer function() {
        if not healthcheck_managing_state {
            ac.update_connectivity_state(connectivity::READY, nil)
        }
    }()
    if ac.cc.dopts.disable_health_check {
        return
    }
    let health_check_config = ac.cc.health_check_config()
    if health_check_config == nil {
        return
    }
    if not ac.scopts.health_check_enabled {
        return
    }
    let health_check_func = internal::health_check_func
    if health_check_func == nil {
        channelz::error_val(logger, ac.channelz, "Health check is requested but health check function is not set.")
        return
    }
    healthcheck_managing_state = true
    let current_tr = ac.transport
    let new_stream = function(method_1: string) -> (any, Error) {
        ac.mu.lock()
        if ac.transport != current_tr {
            ac.mu.unlock()
            return (nil, status::error_val(codes::CANCELED, "the provided transport is no longer valid to use"))
        }
        ac.mu.unlock()
        return new_non_retry_client_stream(ctx, &StreamDesc { server_streams: true }, method_1, current_tr, ac)
    }
    let set_connectivity_state = function(s: connectivity::State, last_err: Error) {
        ac.mu.lock()
        defer ac.mu.unlock()
        if ac.transport != current_tr {
            return
        }
        ac.update_connectivity_state(s, last_err)
    }
    concurrently { function() {
        let err = health_check_func(ctx, new_stream, set_connectivity_state, health_check_config.service_name)
        if err != nil {
            if status::code(err) == codes::UNIMPLEMENTED {
                channelz::error_val(logger, ac.channelz, "Subchannel health check is unimplemented at server side, thus health check is disabled")
            } else {
                channelz::errorf(logger, ac.channelz, "Health checking failed: %v", err)
            }
        }
    }() }
}

function (mutable ac: &AddrConn).reset_connect_backoff_1() {
    ac.mu.lock()
    close(ac.reset_backoff)
    ac.backoff_idx = 0
    ac.reset_backoff = Channel<struct {}>::new()
    ac.mu.unlock()
}

// getReadyTransport returns the transport if ac's state is READY or nil if not.
function (ac: &AddrConn).get_ready_transport() -> transport::ClientTransport {
    ac.mu.lock()
    defer ac.mu.unlock()
    if ac.state == connectivity::READY {
        return ac.transport
    }
    return nil
}

// tearDown starts to tear down the addrConn.
//
// Note that tearDown doesn't remove ac from ac.cc.conns, so the addrConn struct
// will leak. In most cases, call cc.removeAddrConn() instead.
function (mutable ac: &AddrConn).tear_down(err: Error) {
    ac.mu.lock()
    if ac.state == connectivity::SHUTDOWN {
        ac.mu.unlock()
        return
    }
    let cur_tr = ac.transport
    ac.transport = nil
    if ac.disconnect_error_label == "" {
        ac.disconnect_error_label = "subchannel shutdown"
    }
    ac.update_connectivity_state(connectivity::SHUTDOWN, nil)
    ac.cancel()
    ac.cur_addr = resolver::Address {}
    channelz::add_trace_event(logger, ac.channelz, 0, &channelz::TraceEvent { desc: "Subchannel deleted", severity: channelz::CT_INFO, parent: &channelz::TraceEvent { desc: fmt::sprintf("Subchannel(id:%d) deleted", ac.channelz.id), severity: channelz::CT_INFO } })
    channelz::remove_entry(ac.channelz.id)
    ac.mu.unlock()
    if cur_tr != nil {
        if err == err_conn_drain {
            cur_tr.graceful_close()
        } else {
            cur_tr.close(err)
        }
    }
}

struct RetryThrottler {
    max: float,
    thresh: float,
    ratio: float,
    mu: sync::Mutex,
    tokens: float,
}

// throttle subtracts a retry token from the pool and returns whether a retry
// should be throttled (disallowed) based upon the retry throttling policy in
// the service config.
function (mutable rt: &RetryThrottler).throttle() -> boolean {
    if rt == nil {
        return false
    }
    rt.mu.lock()
    defer rt.mu.unlock()
    rt.tokens -= 1
    if rt.tokens < 0 {
        rt.tokens = 0
    }
    return rt.tokens <= rt.thresh
}

function (mutable rt: &RetryThrottler).successful_rpc() {
    if rt == nil {
        return
    }
    rt.mu.lock()
    defer rt.mu.unlock()
    rt.tokens += rt.ratio
    if rt.tokens > rt.max {
        rt.tokens = rt.max
    }
}

function (ac: &AddrConn).incr_calls_started() {
    ac.channelz.channel_metrics.calls_started.add(1)
    ac.channelz.channel_metrics.last_call_started_timestamp.store(time::now().unix_nano())
}

function (ac: &AddrConn).incr_calls_succeeded() {
    ac.channelz.channel_metrics.calls_succeeded.add(1)
}

function (ac: &AddrConn).incr_calls_failed() {
    ac.channelz.channel_metrics.calls_failed.add(1)
}

// ErrClientConnTimeout indicates that the ClientConn cannot establish the
// underlying connections within the specified timeout.
//
// Deprecated: This error is never returned by grpc and should not be
// referenced by users.
export let err_client_conn_timeout = errors::new("grpc: timed out when dialing")

// getResolver finds the scheme in the cc's resolvers or the global registry.
// scheme should always be lowercase (typically by virtue of url.Parse()
// performing proper RFC3986 behavior).
function (cc: &ClientConn).get_resolver(scheme: string) -> resolver::Builder {
    for rb in cc.dopts.resolvers {
        if scheme == rb.scheme() {
            return rb
        }
    }
    return resolver::get(scheme)
}

function (mutable cc: &ClientConn).update_connection_error(err: Error) {
    cc.lce_mu.lock()
    cc.last_connection_error = err
    cc.lce_mu.unlock()
}

function (cc: &ClientConn).connection_error() -> Error {
    cc.lce_mu.lock()
    defer cc.lce_mu.unlock()
    return cc.last_connection_error
}

// initParsedTargetAndResolverBuilder parses the user's dial target and stores
// the parsed target in `cc.parsedTarget`.
//
// The resolver to use is determined based on the scheme in the parsed target
// and the same is stored in `cc.resolverBuilder`.
//
// Doesn't grab cc.mu as this method is expected to be called only at Dial time.
function (mutable cc: &ClientConn).init_parsed_target_and_resolver_builder() -> Error {
    logger.infof("original dial target is: %q", cc.target_field)
    let mutable rb: resolver::Builder = nil
    let (mutable parsed_target, mutable err) = parse_target(cc.target_field)
    if err == nil {
        rb = cc.get_resolver(parsed_target.url.scheme)
        if rb != nil {
            cc.parsed_target = parsed_target
            cc.resolver_builder = rb
            return nil
        }
    }
    let mutable def_scheme = cc.dopts.default_scheme
    if internal::user_set_default_scheme {
        def_scheme = resolver::get_default_scheme()
    }
    let canonical_target = def_scheme + ":///" + cc.target_field
    (parsed_target, err) = parse_target(canonical_target)
    if err != nil {
        return err
    }
    rb = cc.get_resolver(parsed_target.url.scheme)
    if rb == nil {
        return fmt::errorf("could not get resolver for default scheme: %q", parsed_target.url.scheme)
    }
    cc.parsed_target = parsed_target
    cc.resolver_builder = rb
    return nil
}

// parseTarget uses RFC 3986 semantics to parse the given target into a
// resolver.Target struct containing url. Query params are stripped from the
// endpoint.
function parse_target(target: string) -> (resolver::Target, Error) {
    let (u, err) = url::parse(target)
    if err != nil {
        return (resolver::Target {}, err)
    }
    return (resolver::Target { url: *u }, nil)
}

// encodeAuthority escapes the authority string based on valid chars defined in
// https://datatracker.ietf.org/doc/html/rfc3986#section-3.2.
function encode_authority(authority: string) -> string {
    const UPPERHEX = "0123456789ABCDEF"
    let should_escape = function(c: byte) -> boolean {
        if (('a' <= c) and (c <= 'z')) or (('A' <= c) and (c <= 'Z')) or (('0' <= c) and (c <= '9')) {
            return false
        }
        when c is {
            '-' | '_' | '.' | '~' => {
                return false
            }
            '!' | '$' | '&' | '\'' | '(' | ')' | '*' | '+' | ',' | ';' | '=' => {
                return false
            }
            ':' | '[' | ']' | '@' => {
                return false
            }
        }
        return true
    }
    let mutable hex_count = 0
    {
        let mutable i = 0
        while i < authority.length() {
            let c_1 = authority[i]
            if should_escape(c_1) {
                hex_count += 1
            }
            i += 1
        }
    }
    if hex_count == 0 {
        return authority
    }
    let required = authority.length() + (2 * hex_count)
    let mutable t = ([byte])::with_length(required)
    let mutable j = 0
    {
        let mutable i_1 = 0
        while i_1 < authority.length() {
            {
                let c_2 = authority[i_1]
                when {
                    should_escape(c_2) => {
                        t[j] = '%'
                        t[j + 1] = UPPERHEX[c_2 >> 4]
                        t[j + 2] = UPPERHEX[c_2 & 15]
                        j += 3
                    }
                    _ => {
                        t[j] = authority[i_1]
                        j += 1
                    }
                }
            }
            i_1 += 1
        }
    }
    return (t as string)
}

// Determine channel authority. The order of precedence is as follows:
// - user specified authority override using `WithAuthority` dial option
// - creds' notion of server name for the authentication handshake
// - endpoint from dial target of the form "scheme://[authority]/endpoint"
//
// Stores the determined authority in `cc.authority`.
//
// Returns a non-nil error if the authority returned by the transport
// credentials do not match the authority configured through the dial option.
//
// Doesn't grab cc.mu as this method is expected to be called only at Dial time.
function (mutable cc: &ClientConn).init_authority() -> Error {
    let dopts = cc.dopts
    let mutable authority_from_creds = ""
    {
        let creds_1 = dopts.copts.transport_credentials
        if (creds_1 != nil) and (creds_1.info().server_name != "") {
            authority_from_creds = creds_1.info().server_name
        }
    }
    let authority_from_dial_option = dopts.authority
    if ((authority_from_creds != "") and (authority_from_dial_option != "")) and (authority_from_creds != authority_from_dial_option) {
        return fmt::errorf("ClientConn's authority from transport creds %q and dial option %q don't match", authority_from_creds, authority_from_dial_option)
    }
    let endpoint = cc.parsed_target.endpoint()
    if authority_from_dial_option != "" {
        cc.authority = authority_from_dial_option
    } else if authority_from_creds != "" {
        cc.authority = authority_from_creds
    } else {
        {
            let (auth, ok) = try_as<resolver::AuthorityOverrider>(cc.resolver_builder)
            if ok {
                cc.authority = auth.override_authority(cc.parsed_target)
            } else if strings::has_prefix(endpoint, ":") {
                cc.authority = "localhost" + encode_authority(endpoint)
            } else {
                cc.authority = encode_authority(endpoint)
            }
        }
    }
    return nil
}
