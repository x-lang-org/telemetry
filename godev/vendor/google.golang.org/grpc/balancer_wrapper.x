/*
 *
 * Copyright 2017 gRPC authors.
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
import fmt
import sync
import "google.golang.org/grpc/balancer"
import "google.golang.org/grpc/codes"
import "google.golang.org/grpc/connectivity"
import "google.golang.org/grpc/experimental/stats"
import "google.golang.org/grpc/internal"
import "google.golang.org/grpc/internal/balancer/gracefulswitch"
import "google.golang.org/grpc/internal/channelz"
import "google.golang.org/grpc/internal/grpcsync"
import "google.golang.org/grpc/resolver"
import "google.golang.org/grpc/status"

// noOpRegisterHealthListenerFn is used when client side health checking is
// disabled. It sends a single READY update on the registered listener.
let no_op_register_health_listener_fn = function(_: context::Context, listener: (balancer::SubConnState) -> unit) -> () -> unit {
    listener(balancer::SubConnState { connectivity_state: connectivity::READY })
    return function() {
    }
}

// ccBalancerWrapper sits between the ClientConn and the Balancer.
//
// ccBalancerWrapper implements methods corresponding to the ones on the
// balancer.Balancer interface. The ClientConn is free to call these methods
// concurrently and the ccBalancerWrapper ensures that calls from the ClientConn
// to the Balancer happen in order by performing them in the serializer, without
// any mutexes held.
//
// ccBalancerWrapper also implements the balancer.ClientConn interface and is
// passed to the Balancer implementations. It invokes unexported methods on the
// ClientConn to handle these calls from the Balancer.
//
// It uses the gracefulswitch.Balancer internally to ensure that balancer
// switches happen in a graceful manner.
struct CcBalancerWrapper {
    export internal::EnforceClientConnEmbedding,
    cc: &ClientConn,
    opts: balancer::BuildOptions,
    serializer: &grpcsync::CallbackSerializer,
    serializer_cancel: context::CancelFunc,
    cur_balancer_name: string,
    balancer: &gracefulswitch::Balancer,
    mu: sync::Mutex,
    closed: boolean,
}

// newCCBalancerWrapper creates a new balancer wrapper in idle state. The
// underlying balancer is not created until the updateClientConnState() method
// is invoked.
function new_cc_balancer_wrapper(cc: &ClientConn) -> &CcBalancerWrapper {
    let (ctx, cancel) = context::with_cancel(cc.ctx)
    let mutable ccb = &CcBalancerWrapper { cc: cc, opts: balancer::BuildOptions { dial_creds: cc.dopts.copts.transport_credentials, creds_bundle: cc.dopts.copts.creds_bundle, dialer: cc.dopts.copts.dialer, authority: cc.authority, custom_user_agent: cc.dopts.copts.user_agent, channelz_parent: cc.channelz, target: cc.parsed_target }, serializer: grpcsync::new_callback_serializer(ctx), serializer_cancel: cancel }
    ccb.balancer = gracefulswitch::new_balancer(ccb, ccb.opts)
    return ccb
}

export function (ccb: &CcBalancerWrapper).metrics_recorder() -> stats::MetricsRecorder {
    return ccb.cc.metrics_recorder_list
}

// updateClientConnState is invoked by grpc to push a ClientConnState update to
// the underlying balancer.  This is always executed from the serializer, so
// it is safe to call into the balancer here.
function (mutable ccb: &CcBalancerWrapper).update_client_conn_state(ccs: &balancer::ClientConnState) -> Error {
    let mutable err_ch = Channel<Error>::new()
    let uccs = function(ctx: context::Context) {
        defer close(err_ch)
        if (ctx.err() != nil) or (ccb.balancer == nil) {
            return
        }
        let name = gracefulswitch::child_name(ccs.balancer_config)
        if ccb.cur_balancer_name != name {
            ccb.cur_balancer_name = name
            channelz::infof(logger, ccb.cc.channelz, "Channel switches to new LB policy %q", name)
        }
        let err = ccb.balancer.update_client_conn_state(*ccs)
        if logger.v(2) and (err != nil) {
            logger.infof("error from balancer.UpdateClientConnState: %v", err)
        }
        err_ch.send(err)
    }
    let on_failure = function() {
        close(err_ch)
    }
    ccb.serializer.schedule_or(uccs, on_failure)
    return err_ch.receive()
}

// resolverError is invoked by grpc to push a resolver error to the underlying
// balancer.  The call to the balancer is executed from the serializer.
function (ccb: &CcBalancerWrapper).resolver_error(err: Error) {
    ccb.serializer.try_schedule(function(ctx: context::Context) {
        if (ctx.err() != nil) or (ccb.balancer == nil) {
            return
        }
        ccb.balancer.resolver_error(err)
    })
}

// close initiates async shutdown of the wrapper.  cc.mu must be held when
// calling this function.  To determine the wrapper has finished shutting down,
// the channel should block on ccb.serializer.Done() without cc.mu held.
function (mutable ccb: &CcBalancerWrapper).close_1() {
    ccb.mu.lock()
    ccb.closed = true
    ccb.mu.unlock()
    channelz::info(logger, ccb.cc.channelz, "ccBalancerWrapper: closing")
    ccb.serializer.try_schedule(function(_: context::Context) {
        if ccb.balancer == nil {
            return
        }
        ccb.balancer.close()
        ccb.balancer = nil
    })
    ccb.serializer_cancel()
}

// exitIdle invokes the balancer's exitIdle method in the serializer.
function (ccb: &CcBalancerWrapper).exit_idle() {
    ccb.serializer.try_schedule(function(ctx: context::Context) {
        if (ctx.err() != nil) or (ccb.balancer == nil) {
            return
        }
        ccb.balancer.exit_idle()
    })
}

export function (ccb: &CcBalancerWrapper).new_sub_conn(addrs: [resolver::Address], opts: balancer::NewSubConnOptions) -> (balancer::SubConn, Error) {
    ccb.cc.mu.lock()
    defer ccb.cc.mu.unlock()
    ccb.mu.lock()
    if ccb.closed {
        ccb.mu.unlock()
        return (nil, fmt::errorf("balancer is being closed; no new SubConns allowed"))
    }
    ccb.mu.unlock()
    if addrs.length() == 0 {
        return (nil, fmt::errorf("grpc: cannot create SubConn with empty address list"))
    }
    let (mutable ac, err) = ccb.cc.new_addr_conn_locked(addrs, opts)
    if err != nil {
        channelz::warningf(logger, ccb.cc.channelz, "acBalancerWrapper: NewSubConn: failed to newAddrConn: %v", err)
        return (nil, err)
    }
    let acbw = &AcBalancerWrapper { ccb: ccb, ac: ac, producers: ({balancer::ProducerBuilder: &RefCountedProducer})::new(), state_listener: opts.state_listener, health_data: new_health_data(connectivity::IDLE) }
    ac.acbw = acbw
    return (acbw, nil)
}

export function (ccb: &CcBalancerWrapper).remove_sub_conn(_: balancer::SubConn) {
    logger.errorf("ccb RemoveSubConn(%v) called unexpectedly, sc")
}

export function (ccb: &CcBalancerWrapper).update_addresses(sc: balancer::SubConn, addrs: [resolver::Address]) {
    let (acbw, ok) = try_as<&AcBalancerWrapper>(sc)
    if not ok {
        return
    }
    acbw.update_addresses(addrs)
}

export function (ccb: &CcBalancerWrapper).update_state(s: balancer::State) {
    ccb.cc.mu.lock()
    defer ccb.cc.mu.unlock()
    if ccb.cc.conns == nil {
        return
    }
    ccb.mu.lock()
    if ccb.closed {
        ccb.mu.unlock()
        return
    }
    ccb.mu.unlock()
    ccb.cc.picker_wrapper.update_picker(s.picker)
    ccb.cc.cs_mgr.update_state_1(s.connectivity_state)
}

export function (ccb: &CcBalancerWrapper).resolve_now(o: resolver::ResolveNowOptions) {
    ccb.cc.mu.r_lock()
    defer ccb.cc.mu.r_unlock()
    ccb.mu.lock()
    if ccb.closed {
        ccb.mu.unlock()
        return
    }
    ccb.mu.unlock()
    ccb.cc.resolve_now_locked(o)
}

export function (ccb: &CcBalancerWrapper).target() -> string {
    return ccb.cc.target_field
}

// acBalancerWrapper is a wrapper on top of ac for balancers.
// It implements balancer.SubConn interface.
struct AcBalancerWrapper {
    export internal::EnforceSubConnEmbedding,
    ac: &AddrConn,
    ccb: &CcBalancerWrapper,
    state_listener: (balancer::SubConnState) -> unit,
    producers_mu: sync::Mutex,
    producers: {balancer::ProducerBuilder: &RefCountedProducer},
    health_mu: sync::Mutex,
    health_data: &HealthData,
}

// healthData holds data related to health state reporting.
struct HealthData {
    connectivity_state: connectivity::State,
    close_health_producer: () -> unit,
}

function new_health_data(s: connectivity::State) -> &HealthData {
    return &HealthData { connectivity_state: s, close_health_producer: function() {
    } }
}

// updateState is invoked by grpc to push a subConn state update to the
// underlying balancer.
function (mutable acbw: &AcBalancerWrapper).update_state_1(s: connectivity::State, err: Error) {
    acbw.ccb.serializer.try_schedule(function(ctx: context::Context) {
        if (ctx.err() != nil) or (acbw.ccb.balancer == nil) {
            return
        }
        acbw.close_producers()
        let scs = balancer::SubConnState { connectivity_state: s, connection_error: err }
        acbw.health_mu.lock()
        acbw.health_data = new_health_data(scs.connectivity_state)
        acbw.health_mu.unlock()
        acbw.state_listener(scs)
    })
}

export function (acbw: &AcBalancerWrapper).string() -> string {
    return fmt::sprintf("SubConn(id:%d)", acbw.ac.channelz.id)
}

export function (acbw: &AcBalancerWrapper).update_addresses(addrs: [resolver::Address]) {
    acbw.ac.update_addrs(addrs)
}

export function (acbw: &AcBalancerWrapper).connect() {
    concurrently { acbw.ac.connect_1() }
}

export function (acbw: &AcBalancerWrapper).shutdown() {
    acbw.close_producers()
    acbw.ccb.cc.remove_addr_conn(acbw.ac, err_conn_drain)
}

// NewStream begins a streaming RPC on the addrConn.  If the addrConn is not
// ready, blocks until it is or ctx expires.  Returns an error when the context
// expires or the addrConn is shut down.
export function (acbw: &AcBalancerWrapper).new_stream(ctx: context::Context, desc: &StreamDesc, method_1: string, opts: [CallOption]...) -> (ClientStream, Error) {
    let transport = acbw.ac.get_ready_transport()
    if transport == nil {
        return (nil, status::errorf(codes::UNAVAILABLE, "SubConn state is not Ready"))
    }
    return new_non_retry_client_stream(ctx, desc, method_1, transport, acbw.ac, opts...)
}

// Invoke performs a unary RPC.  If the addrConn is not ready, returns
// errSubConnNotReady.
export function (acbw: &AcBalancerWrapper).invoke(ctx: context::Context, method_1: string, args: any, reply: any, opts: [CallOption]...) -> Error {
    let (cs, err) = acbw.new_stream(ctx, unary_stream_desc, method_1, opts...)
    if err != nil {
        return err
    }
    {
        let err_1 = cs.send_msg(args)
        if err_1 != nil {
            return err_1
        }
    }
    return cs.recv_msg(reply)
}

struct RefCountedProducer {
    producer: balancer::Producer,
    refs: integer,
    close: () -> unit,
}

export function (mutable acbw: &AcBalancerWrapper).get_or_build_producer(pb: balancer::ProducerBuilder) -> (balancer::Producer, () -> unit) {
    acbw.producers_mu.lock()
    defer acbw.producers_mu.unlock()
    let mutable p_data = acbw.producers[pb]
    if p_data == nil {
        let (p, close_fn) = pb.build(acbw)
        p_data = &RefCountedProducer { producer: p, close: close_fn }
        acbw.producers[pb] = p_data
    }
    p_data.refs += 1
    let unref = function() {
        acbw.producers_mu.lock()
        p_data.refs -= 1
        if p_data.refs == 0 {
            defer p_data.close()
            acbw.producers.remove(pb)
        }
        acbw.producers_mu.unlock()
    }
    return (p_data.producer, sync::once_func(unref))
}

function (acbw: &AcBalancerWrapper).close_producers() {
    acbw.producers_mu.lock()
    defer acbw.producers_mu.unlock()
    for (pb, p_data) in acbw.producers {
        p_data.refs = 0
        p_data.close()
        acbw.producers.remove(pb)
    }
}

// healthProducerRegisterFn is a type alias for the health producer's function
// for registering listeners.
alias HealthProducerRegisterFn = (context::Context, balancer::SubConn, string, (balancer::SubConnState) -> unit) -> () -> unit

// healthListenerRegFn returns a function to register a listener for health
// updates. If client side health checks are disabled, the registered listener
// will get a single READY (raw connectivity state) update.
//
// Client side health checking is enabled when all the following
// conditions are satisfied:
// 1. Health checking is not disabled using the dial option.
// 2. The health package is imported.
// 3. The health check config is present in the service config.
function (acbw: &AcBalancerWrapper).health_listener_reg_fn() -> (context::Context, (balancer::SubConnState) -> unit) -> () -> unit {
    if acbw.ccb.cc.dopts.disable_health_check {
        return no_op_register_health_listener_fn
    }
    let cfg = acbw.ac.cc.health_check_config()
    if cfg == nil {
        return no_op_register_health_listener_fn
    }
    let reg_health_lis_fn = internal::register_client_health_check_listener
    if reg_health_lis_fn == nil {
        channelz::error_val(logger, acbw.ac.channelz, "Health check is requested but health package is not imported.")
        return no_op_register_health_listener_fn
    }
    return function(ctx: context::Context, listener: (balancer::SubConnState) -> unit) -> () -> unit {
        return assert_as<HealthProducerRegisterFn>(reg_health_lis_fn)(ctx, acbw, cfg.service_name, listener)
    }
}

// RegisterHealthListener accepts a health listener from the LB policy. It sends
// updates to the health listener as long as the SubConn's connectivity state
// doesn't change and a new health listener is not registered. To invalidate
// the currently registered health listener, acbw updates the healthData. If a
// nil listener is registered, the active health listener is dropped.
export function (mutable acbw: &AcBalancerWrapper).register_health_listener(listener: (balancer::SubConnState) -> unit) {
    acbw.health_mu.lock()
    defer acbw.health_mu.unlock()
    acbw.health_data.close_health_producer()
    if acbw.health_data.connectivity_state != connectivity::READY {
        return
    }
    let mutable hd = new_health_data(connectivity::READY)
    acbw.health_data = hd
    if listener == nil {
        return
    }
    let register_fn = acbw.health_listener_reg_fn()
    acbw.ccb.serializer.try_schedule(function(ctx: context::Context) {
        if (ctx.err() != nil) or (acbw.ccb.balancer == nil) {
            return
        }
        acbw.health_mu.lock()
        defer acbw.health_mu.unlock()
        if acbw.health_data != hd {
            return
        }
        let listener_wrapper = function(scs: balancer::SubConnState) {
            acbw.ccb.serializer.try_schedule(function(ctx_1: context::Context) {
                if (ctx_1.err() != nil) or (acbw.ccb.balancer == nil) {
                    return
                }
                acbw.health_mu.lock()
                defer acbw.health_mu.unlock()
                if acbw.health_data != hd {
                    return
                }
                listener(scs)
            })
        }
        hd.close_health_producer = register_fn(ctx, listener_wrapper)
    })
}
