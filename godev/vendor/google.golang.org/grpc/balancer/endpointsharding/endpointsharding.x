/*
 *
 * Copyright 2024 gRPC authors.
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

// Package endpointsharding implements a load balancing policy that manages
// homogeneous child policies each owning a single endpoint.
//
// # Experimental
//
// Notice: This package is EXPERIMENTAL and may be changed or removed in a
// later release.

module endpointsharding

import errors
import math.rand.v2 as rand
import sync
import sync.atomic
import "google.golang.org/grpc/balancer"
import "google.golang.org/grpc/balancer/base"
import "google.golang.org/grpc/connectivity"
import "google.golang.org/grpc/resolver"

let rand_int_n = rand::int_n

// ChildState is the state of a child balancer.
export struct ChildState {
    export endpoint: resolver::Endpoint `json:"Endpoint" xml:"Endpoint,xdefault"`,
    export state: balancer::State `json:"State" xml:"State,xdefault"`,
    export exit_idle: () -> unit `json:"ExitIdle" xml:"ExitIdle,xdefault"`,
}

// Options configure the behaviour of the endpointsharding balancer.
export struct Options {
    export disable_auto_reconnect: boolean `json:"DisableAutoReconnect" xml:"DisableAutoReconnect,xdefault"`,
}

// ChildBuilderFunc creates a new balancer with the ClientConn. It has the same
// type as the balancer.Builder.Build method.
export type ChildBuilderFunc = (cc: balancer::ClientConn, opts: balancer::BuildOptions) -> balancer::Balancer

// NewBalancer returns a load balancing policy that manages homogeneous child
// policies each owning a single endpoint. The endpointsharding balancer
// forwards the LoadBalancingConfig in ClientConn state updates to its children.
export function new_balancer(cc: balancer::ClientConn, opts: balancer::BuildOptions, child_builder: ChildBuilderFunc, es_opts: Options) -> balancer::Balancer {
    return &EndpointSharding { cc: cc, b_opts: opts, es_opts: es_opts, child_builder: child_builder, endpoints: resolver::new_endpoint_map<&EndpointState>() }
}

// endpointSharding is a balancer that wraps child balancers. It creates a child
// balancer with child config for every unique Endpoint received. It updates the
// child states on any update from parent or child.
struct EndpointSharding {
    cc: balancer::ClientConn,
    b_opts: balancer::BuildOptions,
    es_opts: Options,
    child_builder: ChildBuilderFunc,
    mu: sync::Mutex,
    endpoints: &resolver::EndpointMap<&EndpointState>,
    inhibit_child_updates: boolean,
}

// rotateEndpoints returns a slice of all the input endpoints rotated a random
// amount.
function rotate_endpoints(es: [resolver::Endpoint]) -> [resolver::Endpoint] {
    let n = es.length()
    if n == 0 {
        return es
    }
    let r = rand_int_n(n)
    let ret = ([resolver::Endpoint])::with_length(n)
    ret.copy_from(es[r..])
    ret[n - r..].copy_from(es[..<r])
    return ret
}

// UpdateClientConnState creates a child for new endpoints and deletes children
// for endpoints that are no longer present. It also updates all the children,
// and sends a single synchronous update of the childrens' aggregated state at
// the end of the UpdateClientConnState operation.
//
// Returns the first error found from a child, but fully processes the update.
export function (mutable es: &EndpointSharding).update_client_conn_state(state: balancer::ClientConnState) -> Error {
    es.inhibit_updates_from_children()
    let mutable ret_err: Error = nil
    let new_endpoints = resolver::new_endpoint_map<&EndpointState>()
    for endpoint in rotate_endpoints(state.resolver_state.endpoints) {
        {
            let (_, ok) = new_endpoints.get(endpoint)
            if ok {
                continue
            }
        }
        let (mutable ep_state, ok_1) = es.endpoints.get(endpoint)
        if ok_1 {
            ep_state.endpoint = endpoint
        } else {
            ep_state = &EndpointState { ClientConn: es.cc, parent: es, endpoint: endpoint, disable_auto_reconnect: es.es_opts.disable_auto_reconnect }
            ep_state.child_lb = es.child_builder(ep_state, es.b_opts)
        }
        new_endpoints.set(endpoint, ep_state)
        {
            let err = ep_state.update_client_conn_state_1(balancer::ClientConnState { balancer_config: state.balancer_config, resolver_state: resolver::State { endpoints: ([resolver::Endpoint]) { endpoint }, attributes: state.resolver_state.attributes } })
            if (err != nil) and (ret_err == nil) {
                ret_err = err
            }
        }
    }
    for (e, child) in es.endpoints.all() {
        {
            let (_, ok_2) = new_endpoints.get(e)
            if not ok_2 {
                child.close_1()
            }
        }
    }
    if new_endpoints.len() == 0 {
        ret_err = balancer::err_bad_resolver_state
    }
    es.mu.lock()
    es.endpoints = new_endpoints
    es.inhibit_child_updates = false
    es.update_state_locked()
    es.mu.unlock()
    return ret_err
}

// ResolverError forwards the resolver error to all of the endpointSharding's
// children and sends a single synchronous update of the childStates at the end
// of the ResolverError operation.
export function (es: &EndpointSharding).resolver_error(err: Error) {
    es.inhibit_updates_from_children()
    for (_, child) in es.endpoints.all() {
        child.resolver_error_1(err)
    }
    es.allow_updates_from_children()
}

export function (es: &EndpointSharding).update_sub_conn_state(_: balancer::SubConn, _: balancer::SubConnState) {
}

export function (es: &EndpointSharding).close() {
    es.inhibit_updates_from_children()
    for (_, child) in es.endpoints.all() {
        child.close_1()
    }
}

export function (es: &EndpointSharding).exit_idle() {
    es.inhibit_updates_from_children()
    for (_, child) in es.endpoints.all() {
        child.exit_idle_1()
    }
    es.allow_updates_from_children()
}

function (mutable es: &EndpointSharding).inhibit_updates_from_children() {
    es.mu.lock()
    es.inhibit_child_updates = true
    es.mu.unlock()
}

function (mutable es: &EndpointSharding).allow_updates_from_children() {
    es.mu.lock()
    es.inhibit_child_updates = false
    es.update_state_locked()
    es.mu.unlock()
}

// updateStateLocked updates this component's state. It sends the aggregated
// state, and a picker with round robin behavior with all the child states
// present if needed. This method must only be called when inhibitChildUpdates
// is false.
//
// Caller must hold es.mu.
function (es: &EndpointSharding).update_state_locked() {
    let mutable ready_pickers: [balancer::Picker] = nil
    let mutable connecting_pickers: [balancer::Picker] = nil
    let mutable idle_pickers: [balancer::Picker] = nil
    let mutable transient_failure_pickers: [balancer::Picker] = nil
    let mutable child_states = ([ChildState])::with_capacity(es.endpoints.len())
    for (_, ep_state) in es.endpoints.all() {
        let child_state = ChildState { endpoint: ep_state.endpoint, state: ep_state.state, exit_idle: function() {
            concurrently { ep_state.exit_idle_1() }
        } }
        child_states = child_states.appending(child_state)
        let child_picker = child_state.state.picker
        when child_state.state.connectivity_state is {
            connectivity::READY => {
                ready_pickers = ready_pickers.appending(child_picker)
            }
            connectivity::CONNECTING => {
                connecting_pickers = connecting_pickers.appending(child_picker)
            }
            connectivity::IDLE => {
                idle_pickers = idle_pickers.appending(child_picker)
            }
            connectivity::TRANSIENT_FAILURE => {
                transient_failure_pickers = transient_failure_pickers.appending(child_picker)
            }
        }
    }
    let mutable agg_state: connectivity::State = 0
    let mutable pickers: [balancer::Picker] = nil
    if ready_pickers.length() >= 1 {
        agg_state = connectivity::READY
        pickers = ready_pickers
    } else if connecting_pickers.length() >= 1 {
        agg_state = connectivity::CONNECTING
        pickers = connecting_pickers
    } else if idle_pickers.length() >= 1 {
        agg_state = connectivity::IDLE
        pickers = idle_pickers
    } else if transient_failure_pickers.length() >= 1 {
        agg_state = connectivity::TRANSIENT_FAILURE
        pickers = transient_failure_pickers
    } else {
        agg_state = connectivity::TRANSIENT_FAILURE
        pickers = ([balancer::Picker]) { base::new_err_picker(errors::new("no children to pick from")) }
    }
    es.cc.update_state(balancer::State { connectivity_state: agg_state, picker: &PickerWithChildStates { pickers: pickers, child_states: child_states, next: (rand_int_n(pickers.length()) as uint32) } })
}

// pickerWithChildStates delegates to the pickers it holds in a round robin
// fashion. It also contains the childStates of all the endpointSharding's
// children.
struct PickerWithChildStates {
    pickers: [balancer::Picker],
    child_states: [ChildState],
    next: uint32,
}

export function (p: &PickerWithChildStates).pick(info: balancer::PickInfo) -> (balancer::PickResult, Error) {
    let next_index = atomic::add_uint32(&p.next, 1)
    let picker = p.pickers[next_index % (p.pickers.length() as uint32)]
    return picker.pick(info)
}

// ChildStatesFromPicker returns the state of all the children managed by the
// endpoint sharding balancer that created this picker.
export function child_states_from_picker(picker: balancer::Picker) -> [ChildState] {
    let (p, ok) = try_as<&PickerWithChildStates>(picker)
    if not ok {
        return nil
    }
    return p.child_states
}

// endpointState is the internal state maintained for each endpoint.
struct EndpointState {
    export balancer::ClientConn,
    parent: &EndpointSharding,
    endpoint: resolver::Endpoint,
    state: balancer::State,
    disable_auto_reconnect: boolean,
    child_mu: sync::Mutex,
    child_lb: balancer::Balancer,
    closed: boolean,
}

export function (mutable es: &EndpointState).update_state(state: balancer::State) {
    es.parent.mu.lock()
    es.state = state
    if not es.parent.inhibit_child_updates {
        es.parent.update_state_locked()
    }
    es.parent.mu.unlock()
    if (state.connectivity_state == connectivity::IDLE) and not es.disable_auto_reconnect {
        concurrently { es.exit_idle_1() }
    }
}

function (es: &EndpointState).update_client_conn_state_1(state: balancer::ClientConnState) -> Error {
    es.child_mu.lock()
    let err = es.child_lb.update_client_conn_state(state)
    es.child_mu.unlock()
    return err
}

function (es: &EndpointState).resolver_error_1(err: Error) {
    es.child_mu.lock()
    es.child_lb.resolver_error(err)
    es.child_mu.unlock()
}

function (mutable es: &EndpointState).close_1() {
    es.child_mu.lock()
    if not es.closed {
        es.closed = true
        es.child_lb.close()
    }
    es.child_mu.unlock()
}

function (es: &EndpointState).exit_idle_1() {
    es.child_mu.lock()
    if not es.closed {
        es.child_lb.exit_idle()
    }
    es.child_mu.unlock()
}
