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

// Package grpclb defines a grpclb balancer.
//
// To install grpclb balancer, import this package as:
//
//	import _ "google.golang.org/grpc/balancer/grpclb"

module grpclb

import context
import errors
import fmt
import sync
import time
import "google.golang.org/grpc"
import "google.golang.org/grpc/balancer"
import "google.golang.org/grpc/balancer/base"
import "google.golang.org/grpc/balancer/grpclb/state" as grpclbstate
import "google.golang.org/grpc/connectivity"
import "google.golang.org/grpc/credentials"
import "google.golang.org/grpc/grpclog"
import "google.golang.org/grpc/internal"
import "google.golang.org/grpc/internal/backoff"
import "google.golang.org/grpc/internal/grpclog" as internalgrpclog
import "google.golang.org/grpc/internal/pretty"
import "google.golang.org/grpc/internal/resolver/dns"
import "google.golang.org/grpc/resolver"
import "google.golang.org/grpc/resolver/manual"
import "google.golang.org/protobuf/types/known/durationpb"
import "google.golang.org/grpc/balancer/grpclb/grpc_lb_v1" as lbpb

const LB_TOKEN_KEY = "lb-token"
const DEFAULT_FALLBACK_TIMEOUT = 10 * time::SECOND
const GRPCLB_NAME = "grpclb"

let err_server_terminated_connection = errors::new("grpclb: failed to recv server list: server terminated connection")

let logger = grpclog::component("grpclb")

function convert_duration(d: &durationpb::Duration) -> time::Duration {
    if d == nil {
        return 0
    }
    return ((d.seconds as time::Duration) * time::SECOND) + ((d.nanos as time::Duration) * time::NANOSECOND)
}

// Client API for LoadBalancer service.
// Mostly copied from generated pb.go file.
// To avoid circular dependency.
struct LoadBalancerClient {
    cc: &grpc::ClientConn,
}

export function (c: &LoadBalancerClient).balance_load(ctx: context::Context, opts: [grpc::CallOption]...) -> (&BalanceLoadClientStream, Error) {
    let desc = &grpc::StreamDesc { stream_name: "BalanceLoad", server_streams: true, client_streams: true }
    let (stream, err) = c.cc.new_stream(ctx, desc, "/grpc.lb.v1.LoadBalancer/BalanceLoad", opts...)
    if err != nil {
        return (nil, err)
    }
    let x = &BalanceLoadClientStream { ClientStream: stream }
    return (x, nil)
}

struct BalanceLoadClientStream {
    export grpc::ClientStream,
}

export function (x: &BalanceLoadClientStream).send(m: &lbpb::LoadBalanceRequest) -> Error {
    return x.ClientStream.send_msg(m)
}

export function (x: &BalanceLoadClientStream).recv() -> (&lbpb::LoadBalanceResponse, Error) {
    let m = &lbpb::LoadBalanceResponse {}
    {
        let err = x.ClientStream.recv_msg(m)
        if err != nil {
            return (nil, err)
        }
    }
    return (m, nil)
}

function init() {
    balancer::register(new_lb_builder())
    dns::enable_srv_lookups = true
}

// newLBBuilder creates a builder for grpclb.
function new_lb_builder() -> balancer::Builder {
    return new_lb_builder_with_fallback_timeout(DEFAULT_FALLBACK_TIMEOUT)
}

// newLBBuilderWithFallbackTimeout creates a grpclb builder with the given
// fallbackTimeout. If no response is received from the remote balancer within
// fallbackTimeout, the backend addresses from the resolved address list will be
// used.
//
// Only call this function when a non-default fallback timeout is needed.
function new_lb_builder_with_fallback_timeout(fallback_timeout: time::Duration) -> balancer::Builder {
    return &LbBuilder { fallback_timeout: fallback_timeout }
}

struct LbBuilder {
    fallback_timeout: time::Duration,
}

export function (b: &LbBuilder).name() -> string {
    return GRPCLB_NAME
}

export function (b: &LbBuilder).build(cc: balancer::ClientConn, opt: balancer::BuildOptions) -> balancer::Balancer {
    let mutable mr = manual::new_builder_with_scheme("grpclb-internal")
    mr.resolve_now_callback = cc.resolve_now
    let mutable lb = &LbBalancer { cc: new_lb_cache_client_conn(cc), dial_target: opt.target.endpoint(), target: opt.target.endpoint(), opt: opt, fallback_timeout: b.fallback_timeout, done_ch: Channel<struct {}>::new(), manual_resolver: mr, sub_conns: ({resolver::Address: balancer::SubConn})::new(), sc_states: ({balancer::SubConn: connectivity::State})::new(), picker: base::new_err_picker(balancer::err_no_sub_conn_available), client_stats: new_rpc_stats(), backoff: backoff::default_exponential }
    lb.logger = internalgrpclog::new_prefix_logger(logger, fmt::sprintf("[grpclb %p] ", lb))
    let mutable err: Error = nil
    if opt.creds_bundle != nil {
        (lb.grpclb_client_conn_creds, err) = opt.creds_bundle.new_with_mode(internal::CREDS_BUNDLE_MODE_BALANCER)
        if err != nil {
            lb.logger.warningf("Failed to create credentials used for connecting to grpclb: %v", err)
        }
        (lb.grpclb_backend_creds, err) = opt.creds_bundle.new_with_mode(internal::CREDS_BUNDLE_MODE_BACKEND_FROM_BALANCER)
        if err != nil {
            lb.logger.warningf("Failed to create credentials used for connecting to backends returned by grpclb: %v", err)
        }
    }
    return lb
}

struct LbBalancer {
    cc: &LbCacheClientConn,
    dial_target: string,
    target: string,
    opt: balancer::BuildOptions,
    logger: &internalgrpclog::PrefixLogger,
    use_pick_first: boolean,
    grpclb_client_conn_creds: credentials::Bundle,
    grpclb_backend_creds: credentials::Bundle,
    fallback_timeout: time::Duration,
    done_ch: Channel<struct {}>,
    manual_resolver: &manual::Resolver,
    cc_remote_lb: &RemoteBalancerCCWrapper,
    backoff: backoff::Strategy,
    client_stats: &RpcStats,
    mu: sync::Mutex,
    full_server_list: [&lbpb::Server],
    backend_addrs: [resolver::Address],
    backend_addrs_without_metadata: [resolver::Address],
    state: connectivity::State,
    sub_conns: {resolver::Address: balancer::SubConn},
    sc_states: {balancer::SubConn: connectivity::State},
    picker: balancer::Picker,
    remote_balancer_connected: boolean,
    server_list_received: boolean,
    in_fallback: boolean,
    resolved_backend_addrs: [resolver::Address],
    conn_err: Error,
}

// regeneratePicker takes a snapshot of the balancer, and generates a picker from
// it. The picker
//   - always returns ErrTransientFailure if the balancer is in TransientFailure,
//   - does two layer roundrobin pick otherwise.
//
// Caller must hold lb.mu.
function (mutable lb: &LbBalancer).regenerate_picker(reset_drop: boolean) {
    if lb.state == connectivity::TRANSIENT_FAILURE {
        lb.picker = base::new_err_picker(fmt::errorf("all SubConns are in TransientFailure, last connection error: %v", lb.conn_err))
        return
    }
    if lb.state == connectivity::CONNECTING {
        lb.picker = base::new_err_picker(balancer::err_no_sub_conn_available)
        return
    }
    let mutable ready_s_cs: [balancer::SubConn] = nil
    if lb.use_pick_first {
        for (_, sc) in lb.sub_conns {
            ready_s_cs = ready_s_cs.appending(sc)
            break
        }
    } else {
        for a in lb.backend_addrs_without_metadata {
            {
                let (sc_1, ok) = lb.sub_conns[a]
                if ok {
                    {
                        let (st, ok_1) = lb.sc_states[sc_1]
                        if ok_1 and (st == connectivity::READY) {
                            ready_s_cs = ready_s_cs.appending(sc_1)
                        }
                    }
                }
            }
        }
    }
    if ready_s_cs.length() <= 0 {
        lb.picker = base::new_err_picker(balancer::err_no_sub_conn_available)
        return
    }
    if lb.in_fallback {
        lb.picker = new_rr_picker(ready_s_cs)
        return
    }
    if reset_drop {
        lb.picker = new_lb_picker(lb.full_server_list, ready_s_cs, lb.client_stats)
        return
    }
    let (prev_lb_picker, ok_2) = try_as<&LbPicker>(lb.picker)
    if not ok_2 {
        lb.picker = new_lb_picker(lb.full_server_list, ready_s_cs, lb.client_stats)
        return
    }
    prev_lb_picker.update_ready_s_cs(ready_s_cs)
}

// aggregateSubConnStats calculate the aggregated state of SubConns in
// lb.SubConns. These SubConns are subconns in use (when switching between
// fallback and grpclb). lb.scState contains states for all SubConns, including
// those in cache (SubConns are cached for 10 seconds after shutdown).
//
//	The aggregated state is:
//	- If at least one SubConn in Ready, the aggregated state is Ready;
//	- Else if at least one SubConn in Connecting or IDLE, the aggregated state is Connecting;
//	  - It's OK to consider IDLE as Connecting. SubConns never stay in IDLE,
//	    they start to connect immediately. But there's a race between the overall
//	    state is reported, and when the new SubConn state arrives. And SubConns
//	    never go back to IDLE.
//	- Else the aggregated state is TransientFailure.
function (lb: &LbBalancer).aggregate_sub_conn_states() -> connectivity::State {
    let mutable num_connecting: uint64 = 0
    for (_, sc) in lb.sub_conns {
        {
            let (state, ok) = lb.sc_states[sc]
            if ok {
                when state is {
                    connectivity::READY => {
                        return connectivity::READY
                    }
                    connectivity::CONNECTING | connectivity::IDLE => {
                        num_connecting += 1
                    }
                }
            }
        }
    }
    if num_connecting > 0 {
        return connectivity::CONNECTING
    }
    return connectivity::TRANSIENT_FAILURE
}

// UpdateSubConnState is unused; NewSubConn's options always specifies
// updateSubConnState as the listener.
export function (lb: &LbBalancer).update_sub_conn_state(sc: balancer::SubConn, scs: balancer::SubConnState) {
    lb.logger.errorf("UpdateSubConnState(%v, %+v) called unexpectedly", sc, scs)
}

function (mutable lb: &LbBalancer).update_sub_conn_state_1(sc: balancer::SubConn, scs: balancer::SubConnState) {
    let s = scs.connectivity_state
    if lb.logger.v(2) {
        lb.logger.infof("SubConn state change: %p, %v", sc, s)
    }
    lb.mu.lock()
    defer lb.mu.unlock()
    let (old_s, ok) = lb.sc_states[sc]
    if not ok {
        if lb.logger.v(2) {
            lb.logger.infof("Received state change for an unknown SubConn: %p, %v", sc, s)
        }
        return
    }
    lb.sc_states[sc] = s
    when s is {
        connectivity::IDLE => {
            sc.connect()
        }
        connectivity::SHUTDOWN => {
            lb.sc_states.remove(sc)
        }
        connectivity::TRANSIENT_FAILURE => {
            lb.conn_err = scs.connection_error
        }
    }
    lb.update_state_and_picker((old_s == connectivity::READY) != (s == connectivity::READY), false)
    if lb.state != connectivity::READY {
        if not lb.in_fallback and not lb.remote_balancer_connected {
            lb.refresh_sub_conns(lb.resolved_backend_addrs, true, lb.use_pick_first)
        }
    }
}

// updateStateAndPicker re-calculate the aggregated state, and regenerate picker
// if overall state is changed.
//
// If forceRegeneratePicker is true, picker will be regenerated.
function (mutable lb: &LbBalancer).update_state_and_picker(force_regenerate_picker: boolean, reset_drop: boolean) {
    let old_aggr_state = lb.state
    lb.state = lb.aggregate_sub_conn_states()
    if force_regenerate_picker or (lb.state != old_aggr_state) {
        lb.regenerate_picker(reset_drop)
    }
    let mutable cc: balancer::ClientConn = lb.cc
    if lb.use_pick_first {
        cc = lb.cc.ClientConn
    }
    cc.update_state(balancer::State { connectivity_state: lb.state, picker: lb.picker })
}

// fallbackToBackendsAfter blocks for fallbackTimeout and falls back to use
// resolved backends (backends received from resolver, not from remote balancer)
// if no connection to remote balancers was successful.
function (lb: &LbBalancer).fallback_to_backends_after(fallback_timeout: time::Duration) {
    let timer = time::new_timer(fallback_timeout)
    defer timer.stop()
    wait race {
        timer.c.receive() => {
        }
        lb.done_ch.receive() => {
            return
        }
    }
    lb.mu.lock()
    if lb.in_fallback or lb.server_list_received {
        lb.mu.unlock()
        return
    }
    lb.refresh_sub_conns(lb.resolved_backend_addrs, true, lb.use_pick_first)
    lb.mu.unlock()
}

function (mutable lb: &LbBalancer).handle_service_config(gc: &GrpclbServiceConfig) {
    lb.mu.lock()
    defer lb.mu.unlock()
    if gc != nil {
        let mutable target = lb.dial_target
        if gc.service_name != "" {
            target = gc.service_name
        }
        if target != lb.target {
            lb.target = target
            if lb.cc_remote_lb != nil {
                lb.cc_remote_lb.cancel_remote_balancer_call()
            }
        }
    }
    let new_use_pick_first = child_is_pick_first(gc)
    if lb.use_pick_first == new_use_pick_first {
        return
    }
    if lb.logger.v(2) {
        lb.logger.infof("Switching mode. Is pick_first used for backends? %v", new_use_pick_first)
    }
    lb.refresh_sub_conns(lb.backend_addrs, lb.in_fallback, new_use_pick_first)
}

export function (lb: &LbBalancer).resolver_error(_: Error) {
}

export function (mutable lb: &LbBalancer).update_client_conn_state(ccs: balancer::ClientConnState) -> Error {
    if lb.logger.v(2) {
        lb.logger.infof("UpdateClientConnState: %s", pretty::to_json(ccs))
    }
    let (gc, _) = try_as<&GrpclbServiceConfig>(ccs.balancer_config)
    lb.handle_service_config(gc)
    let backend_addrs = ccs.resolver_state.addresses
    let mutable remote_balancer_addrs: [resolver::Address] = nil
    {
        let sd = grpclbstate::get(ccs.resolver_state)
        if sd != nil {
            remote_balancer_addrs = sd.balancer_addresses
        }
    }
    if (backend_addrs.length() + remote_balancer_addrs.length()) == 0 {
        return balancer::err_bad_resolver_state
    }
    if remote_balancer_addrs.length() == 0 {
        if lb.cc_remote_lb != nil {
            lb.cc_remote_lb.close_1()
            lb.cc_remote_lb = nil
        }
    } else if lb.cc_remote_lb == nil {
        {
            let err = lb.new_remote_balancer_cc_wrapper()
            if err != nil {
                return err
            }
        }
        concurrently { lb.fallback_to_backends_after(lb.fallback_timeout) }
    }
    if lb.cc_remote_lb != nil {
        lb.manual_resolver.update_state(resolver::State { addresses: remote_balancer_addrs })
    }
    lb.mu.lock()
    lb.resolved_backend_addrs = backend_addrs
    if (remote_balancer_addrs.length() == 0) or lb.in_fallback {
        lb.refresh_sub_conns(lb.resolved_backend_addrs, true, lb.use_pick_first)
    }
    lb.mu.unlock()
    return nil
}

export function (lb: &LbBalancer).close() {
    wait race {
        lb.done_ch.receive() => {
            return
        }
        _ => {
        }
    }
    close(lb.done_ch)
    if lb.cc_remote_lb != nil {
        lb.cc_remote_lb.close_1()
    }
    lb.cc.close_1()
}

export function (lb: &LbBalancer).exit_idle() {
}
