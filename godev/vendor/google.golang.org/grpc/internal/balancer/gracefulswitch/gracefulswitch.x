/*
 *
 * Copyright 2022 gRPC authors.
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

// Package gracefulswitch implements a graceful switch load balancer.

module gracefulswitch

import errors
import fmt
import sync
import "google.golang.org/grpc/balancer"
import "google.golang.org/grpc/balancer/base"
import "google.golang.org/grpc/connectivity"
import "google.golang.org/grpc/resolver"

let err_balancer_closed = errors::new("gracefulSwitchBalancer is closed")

let _: balancer::Balancer = (nil as (&Balancer))

// NewBalancer returns a graceful switch Balancer.
export function new_balancer(cc: balancer::ClientConn, opts: balancer::BuildOptions) -> &Balancer {
    return &Balancer { cc: cc, b_opts: opts }
}

// Balancer is a utility to gracefully switch from one balancer to
// a new balancer. It implements the balancer.Balancer interface.
export struct Balancer {
    b_opts: balancer::BuildOptions,
    cc: balancer::ClientConn,
    mu: sync::Mutex,
    balancer_current: &BalancerWrapper,
    balancer_pending: &BalancerWrapper,
    closed: boolean,
    current_mu: sync::Mutex,
    active_goroutines: sync::WaitGroup,
}

// swap swaps out the current lb with the pending lb and updates the ClientConn.
// The caller must hold gsb.mu.
function (mutable gsb: &Balancer).swap() {
    gsb.cc.update_state(gsb.balancer_pending.last_state)
    let cur = gsb.balancer_current
    gsb.balancer_current = gsb.balancer_pending
    gsb.balancer_pending = nil
    gsb.active_goroutines.add(1)
    concurrently { function() {
        defer gsb.active_goroutines.done()
        gsb.current_mu.lock()
        defer gsb.current_mu.unlock()
        cur.close()
    }() }
}

// Helper function that checks if the balancer passed in is current or pending.
// The caller must hold gsb.mu.
function (gsb: &Balancer).balancer_current_or_pending(bw: &BalancerWrapper) -> boolean {
    return (bw == gsb.balancer_current) or (bw == gsb.balancer_pending)
}

// SwitchTo initializes the graceful switch process, which completes based on
// connectivity state changes on the current/pending balancer. Thus, the switch
// process is not complete when this method returns. This method must be called
// synchronously alongside the rest of the balancer.Balancer methods this
// Graceful Switch Balancer implements.
//
// Deprecated: use ParseConfig and pass a parsed config to UpdateClientConnState
// to cause the Balancer to automatically change to the new child when necessary.
export function (gsb: &Balancer).switch_to(builder: balancer::Builder) -> Error {
    let (_, err) = gsb.switch_to_1(builder)
    return err
}

function (mutable gsb: &Balancer).switch_to_1(builder: balancer::Builder) -> (&BalancerWrapper, Error) {
    gsb.mu.lock()
    if gsb.closed {
        gsb.mu.unlock()
        return (nil, err_balancer_closed)
    }
    let mutable bw = &BalancerWrapper { ClientConn: gsb.cc, builder: builder, gsb: gsb, last_state: balancer::State { connectivity_state: connectivity::CONNECTING, picker: base::new_err_picker(balancer::err_no_sub_conn_available) }, subconns: ({balancer::SubConn: boolean})::new() }
    let bal_to_close = gsb.balancer_pending
    if gsb.balancer_current == nil {
        gsb.balancer_current = bw
    } else {
        gsb.balancer_pending = bw
    }
    gsb.mu.unlock()
    bal_to_close.close()
    let new_balancer_1 = builder.build(bw, gsb.b_opts)
    if new_balancer_1 == nil {
        gsb.mu.lock()
        if gsb.balancer_pending != nil {
            gsb.balancer_pending = nil
        } else {
            gsb.balancer_current = nil
        }
        gsb.mu.unlock()
        return (nil, balancer::err_bad_resolver_state)
    }
    bw.Balancer = new_balancer_1
    return (bw, nil)
}

// Returns nil if the graceful switch balancer is closed.
function (gsb: &Balancer).latest_balancer() -> &BalancerWrapper {
    gsb.mu.lock()
    defer gsb.mu.unlock()
    if gsb.balancer_pending != nil {
        return gsb.balancer_pending
    }
    return gsb.balancer_current
}

// UpdateClientConnState forwards the update to the latest balancer created.
//
// If the state's BalancerConfig is the config returned by a call to
// gracefulswitch.ParseConfig, then this function will automatically SwitchTo
// the balancer indicated by the config before forwarding its config to it, if
// necessary.
export function (gsb: &Balancer).update_client_conn_state(mutable state: balancer::ClientConnState) -> Error {
    let mutable bal_to_update = gsb.latest_balancer()
    let (gsb_cfg, ok) = try_as<&LbConfig>(state.balancer_config)
    if ok {
        if (bal_to_update == nil) or (gsb_cfg.child_builder.name() != bal_to_update.builder.name()) {
            let mutable err: Error = nil
            (bal_to_update, err) = gsb.switch_to_1(gsb_cfg.child_builder)
            if err != nil {
                return fmt::errorf("could not switch to new child balancer: %w", err)
            }
        }
        state.balancer_config = gsb_cfg.child_config
    }
    if bal_to_update == nil {
        return err_balancer_closed
    }
    return bal_to_update.update_client_conn_state(state)
}

// ResolverError forwards the error to the latest balancer created.
export function (gsb: &Balancer).resolver_error(err: Error) {
    let bal_to_update = gsb.latest_balancer()
    if bal_to_update == nil {
        gsb.cc.update_state(balancer::State { connectivity_state: connectivity::TRANSIENT_FAILURE, picker: base::new_err_picker(err) })
        return
    }
    bal_to_update.resolver_error(err)
}

// ExitIdle forwards the call to the latest balancer created.
//
// If the latest balancer does not support ExitIdle, the subConns are
// re-connected to manually.
export function (gsb: &Balancer).exit_idle() {
    let bal_to_update = gsb.latest_balancer()
    if bal_to_update == nil {
        return
    }
    bal_to_update.exit_idle()
}

// updateSubConnState forwards the update to the appropriate child.
function (gsb: &Balancer).update_sub_conn_state_1(sc: balancer::SubConn, state: balancer::SubConnState, cb: (balancer::SubConnState) -> unit) {
    gsb.current_mu.lock()
    defer gsb.current_mu.unlock()
    gsb.mu.lock()
    let mutable bal_to_update: &BalancerWrapper = nil
    if (gsb.balancer_current != nil) and gsb.balancer_current.subconns[sc] {
        bal_to_update = gsb.balancer_current
    } else if (gsb.balancer_pending != nil) and gsb.balancer_pending.subconns[sc] {
        bal_to_update = gsb.balancer_pending
    }
    if bal_to_update == nil {
        gsb.mu.unlock()
        return
    }
    if state.connectivity_state == connectivity::SHUTDOWN {
        bal_to_update.subconns.remove(sc)
    }
    gsb.mu.unlock()
    if cb != nil {
        cb(state)
    } else {
        bal_to_update.update_sub_conn_state(sc, state)
    }
}

// UpdateSubConnState forwards the update to the appropriate child.
export function (gsb: &Balancer).update_sub_conn_state(sc: balancer::SubConn, state: balancer::SubConnState) {
    gsb.update_sub_conn_state_1(sc, state, nil)
}

// Close closes any active child balancers.
export function (mutable gsb: &Balancer).close() {
    gsb.mu.lock()
    gsb.closed = true
    let current_balancer_to_close = gsb.balancer_current
    gsb.balancer_current = nil
    let pending_balancer_to_close = gsb.balancer_pending
    gsb.balancer_pending = nil
    gsb.mu.unlock()
    current_balancer_to_close.close()
    pending_balancer_to_close.close()
    gsb.active_goroutines.wait()
}

// balancerWrapper wraps a balancer.Balancer, and overrides some Balancer
// methods to help cleanup SubConns created by the wrapped balancer.
//
// It implements the balancer.ClientConn interface and is passed down in that
// capacity to the wrapped balancer. It maintains a set of subConns created by
// the wrapped balancer and calls from the latter to create/update/shutdown
// SubConns update this set before being forwarded to the parent ClientConn.
// State updates from the wrapped balancer can result in invocation of the
// graceful switch logic.
struct BalancerWrapper {
    export balancer::ClientConn,
    export balancer::Balancer,
    gsb: &Balancer,
    builder: balancer::Builder,
    last_state: balancer::State,
    subconns: {balancer::SubConn: boolean},
}

// Close closes the underlying LB policy and shuts down the subconns it
// created. bw must not be referenced via balancerCurrent or balancerPending in
// gsb when called. gsb.mu must not be held.  Does not panic with a nil
// receiver.
export function (bw: &BalancerWrapper).close() {
    if bw == nil {
        return
    }
    bw.Balancer.close()
    bw.gsb.mu.lock()
    for (sc, _) in bw.subconns {
        sc.shutdown()
    }
    bw.gsb.mu.unlock()
}

export function (mutable bw: &BalancerWrapper).update_state(state: balancer::State) {
    bw.gsb.mu.lock()
    defer bw.gsb.mu.unlock()
    bw.last_state = state
    if not bw.gsb.balancer_current_or_pending(bw) {
        return
    }
    if bw == bw.gsb.balancer_current {
        if (state.connectivity_state != connectivity::READY) and (bw.gsb.balancer_pending != nil) {
            bw.gsb.swap()
            return
        }
        bw.gsb.cc.update_state(state)
        return
    }
    if (state.connectivity_state != connectivity::CONNECTING) or (bw.gsb.balancer_current.last_state.connectivity_state != connectivity::READY) {
        bw.gsb.swap()
    }
}

export function (mutable bw: &BalancerWrapper).new_sub_conn(addrs: [resolver::Address], mutable opts: balancer::NewSubConnOptions) -> (balancer::SubConn, Error) {
    bw.gsb.mu.lock()
    if not bw.gsb.balancer_current_or_pending(bw) {
        bw.gsb.mu.unlock()
        return (nil, fmt::errorf("%T at address %p that called NewSubConn is deleted", bw, bw))
    }
    bw.gsb.mu.unlock()
    let mutable sc: balancer::SubConn = nil
    let old_listener = opts.state_listener
    opts.state_listener = function(state: balancer::SubConnState) {
        bw.gsb.update_sub_conn_state_1(sc, state, old_listener)
    }
    let (_tmp, err) = bw.gsb.cc.new_sub_conn(addrs, opts)
    sc = _tmp
    if err != nil {
        return (nil, err)
    }
    bw.gsb.mu.lock()
    if not bw.gsb.balancer_current_or_pending(bw) {
        sc.shutdown()
        bw.gsb.mu.unlock()
        return (nil, fmt::errorf("%T at address %p that called NewSubConn is deleted", bw, bw))
    }
    bw.subconns[sc] = true
    bw.gsb.mu.unlock()
    return (sc, nil)
}

export function (bw: &BalancerWrapper).resolve_now(opts: resolver::ResolveNowOptions) {
    if bw != bw.gsb.latest_balancer() {
        return
    }
    bw.gsb.cc.resolve_now(opts)
}

export function (bw: &BalancerWrapper).remove_sub_conn(sc: balancer::SubConn) {
    sc.shutdown()
}

export function (bw: &BalancerWrapper).update_addresses(sc: balancer::SubConn, addrs: [resolver::Address]) {
    bw.gsb.mu.lock()
    if not bw.gsb.balancer_current_or_pending(bw) {
        bw.gsb.mu.unlock()
        return
    }
    bw.gsb.mu.unlock()
    bw.gsb.cc.update_addresses(sc, addrs)
}
