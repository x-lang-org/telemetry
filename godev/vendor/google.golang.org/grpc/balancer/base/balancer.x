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

module base

import errors
import fmt
import "google.golang.org/grpc/balancer"
import "google.golang.org/grpc/connectivity"
import "google.golang.org/grpc/grpclog"
import "google.golang.org/grpc/resolver"

let logger = grpclog::component("balancer")

struct BaseBuilder {
    name_field: string,
    picker_builder: PickerBuilder,
    config: Config,
}

export function (bb: &BaseBuilder).build(cc: balancer::ClientConn, _: balancer::BuildOptions) -> balancer::Balancer {
    let mutable bal = &BaseBalancer { cc: cc, picker_builder: bb.picker_builder, sub_conns: resolver::new_address_map_v2<balancer::SubConn>(), sc_states: ({balancer::SubConn: connectivity::State})::new(), cs_evltr: &balancer::ConnectivityStateEvaluator {}, config: bb.config, state: connectivity::CONNECTING }
    bal.picker = new_err_picker(balancer::err_no_sub_conn_available)
    return bal
}

export function (bb: &BaseBuilder).name() -> string {
    return bb.name_field
}

struct BaseBalancer {
    cc: balancer::ClientConn,
    picker_builder: PickerBuilder,
    cs_evltr: &balancer::ConnectivityStateEvaluator,
    state: connectivity::State,
    sub_conns: &resolver::AddressMapV2<balancer::SubConn>,
    sc_states: {balancer::SubConn: connectivity::State},
    picker: balancer::Picker,
    config: Config,
    resolver_err: Error,
    conn_err: Error,
}

export function (mutable b: &BaseBalancer).resolver_error(err: Error) {
    b.resolver_err = err
    if b.sub_conns.len() == 0 {
        b.state = connectivity::TRANSIENT_FAILURE
    }
    if b.state != connectivity::TRANSIENT_FAILURE {
        return
    }
    b.regenerate_picker()
    b.cc.update_state(balancer::State { connectivity_state: b.state, picker: b.picker })
}

export function (mutable b: &BaseBalancer).update_client_conn_state(s: balancer::ClientConnState) -> Error {
    if logger.v(2) {
        logger.info("base.baseBalancer: got new ClientConn state: ", s)
    }
    b.resolver_err = nil
    let addrs_set = resolver::new_address_map_v2<any>()
    for a in s.resolver_state.addresses {
        addrs_set.set(a, nil)
        {
            let (_, ok) = b.sub_conns.get(a)
            if not ok {
                let mutable sc: balancer::SubConn = nil
                let opts = balancer::NewSubConnOptions { health_check_enabled: b.config.health_check, state_listener: function(scs: balancer::SubConnState) {
                    b.update_sub_conn_state_1(sc, scs)
                } }
                let (_tmp, err) = b.cc.new_sub_conn(([resolver::Address]) { a }, opts)
                sc = _tmp
                if err != nil {
                    logger.warningf("base.baseBalancer: failed to create new SubConn: %v", err)
                    continue
                }
                b.sub_conns.set(a, sc)
                b.sc_states[sc] = connectivity::IDLE
                b.cs_evltr.record_transition(connectivity::SHUTDOWN, connectivity::IDLE)
                sc.connect()
            }
        }
    }
    for (a_1, sc_1) in b.sub_conns.all() {
        {
            let (_, ok_1) = addrs_set.get(a_1)
            if not ok_1 {
                sc_1.shutdown()
                b.sub_conns.delete(a_1)
            }
        }
    }
    if s.resolver_state.addresses.length() == 0 {
        b.resolver_error(errors::new("produced zero addresses"))
        return balancer::err_bad_resolver_state
    }
    b.regenerate_picker()
    b.cc.update_state(balancer::State { connectivity_state: b.state, picker: b.picker })
    return nil
}

// mergeErrors builds an error from the last connection error and the last
// resolver error.  Must only be called if b.state is TransientFailure.
function (b: &BaseBalancer).merge_errors() -> Error {
    if b.conn_err == nil {
        return fmt::errorf("last resolver error: %v", b.resolver_err)
    }
    if b.resolver_err == nil {
        return fmt::errorf("last connection error: %v", b.conn_err)
    }
    return fmt::errorf("last connection error: %v; last resolver error: %v", b.conn_err, b.resolver_err)
}

// regeneratePicker takes a snapshot of the balancer, and generates a picker
// from it. The picker is
//   - errPicker if the balancer is in TransientFailure,
//   - built by the pickerBuilder with all READY SubConns otherwise.
function (mutable b: &BaseBalancer).regenerate_picker() {
    if b.state == connectivity::TRANSIENT_FAILURE {
        b.picker = new_err_picker(b.merge_errors())
        return
    }
    let mutable ready_s_cs = ({balancer::SubConn: SubConnInfo})::new()
    for (addr, sc) in b.sub_conns.all() {
        {
            let (st, ok) = b.sc_states[sc]
            if ok and (st == connectivity::READY) {
                ready_s_cs[sc] = SubConnInfo { address: addr }
            }
        }
    }
    b.picker = b.picker_builder.build(PickerBuildInfo { ready_s_cs: ready_s_cs })
}

// UpdateSubConnState is a nop because a StateListener is always set in NewSubConn.
export function (b: &BaseBalancer).update_sub_conn_state(sc: balancer::SubConn, state: balancer::SubConnState) {
    logger.errorf("base.baseBalancer: UpdateSubConnState(%v, %+v) called unexpectedly", sc, state)
}

function (mutable b: &BaseBalancer).update_sub_conn_state_1(sc: balancer::SubConn, state: balancer::SubConnState) {
    let s = state.connectivity_state
    if logger.v(2) {
        logger.infof("base.baseBalancer: handle SubConn state change: %p, %v", sc, s)
    }
    let (old_s, ok) = b.sc_states[sc]
    if not ok {
        if logger.v(2) {
            logger.infof("base.baseBalancer: got state changes for an unknown SubConn: %p, %v", sc, s)
        }
        return
    }
    if (old_s == connectivity::TRANSIENT_FAILURE) and ((s == connectivity::CONNECTING) or (s == connectivity::IDLE)) {
        if s == connectivity::IDLE {
            sc.connect()
        }
        return
    }
    b.sc_states[sc] = s
    when s is {
        connectivity::IDLE => {
            sc.connect()
        }
        connectivity::SHUTDOWN => {
            b.sc_states.remove(sc)
        }
        connectivity::TRANSIENT_FAILURE => {
            b.conn_err = state.connection_error
        }
    }
    b.state = b.cs_evltr.record_transition(old_s, s)
    if ((s == connectivity::READY) != (old_s == connectivity::READY)) or (b.state == connectivity::TRANSIENT_FAILURE) {
        b.regenerate_picker()
    }
    b.cc.update_state(balancer::State { connectivity_state: b.state, picker: b.picker })
}

// Close is a nop because base balancer doesn't have internal state to clean up,
// and it doesn't need to call Shutdown for the SubConns.
export function (b: &BaseBalancer).close() {
}

// ExitIdle is a nop because the base balancer attempts to stay connected to
// all SubConns at all times.
export function (b: &BaseBalancer).exit_idle() {
}

// NewErrPicker returns a Picker that always returns err on Pick().
export function new_err_picker(err: Error) -> balancer::Picker {
    return &ErrPicker { err: err }
}

// NewErrPickerV2 is temporarily defined for backward compatibility reasons.
//
// Deprecated: use NewErrPicker instead.
export let new_err_picker_v2 = new_err_picker

struct ErrPicker {
    err: Error,
}

export function (p: &ErrPicker).pick(_: balancer::PickInfo) -> (balancer::PickResult, Error) {
    return (balancer::PickResult {}, p.err)
}
