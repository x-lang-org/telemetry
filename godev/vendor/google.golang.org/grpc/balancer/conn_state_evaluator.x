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

module balancer

import "google.golang.org/grpc/connectivity"

// ConnectivityStateEvaluator takes the connectivity states of multiple SubConns
// and returns one aggregated connectivity state.
//
// It's not thread safe.
export struct ConnectivityStateEvaluator {
    num_ready: uint64,
    num_connecting: uint64,
    num_transient_failure: uint64,
    num_idle: uint64,
}

// RecordTransition records state change happening in subConn and based on that
// it evaluates what aggregated state should be.
//
//   - If at least one SubConn in Ready, the aggregated state is Ready;
//   - Else if at least one SubConn in Connecting, the aggregated state is Connecting;
//   - Else if at least one SubConn is Idle, the aggregated state is Idle;
//   - Else if at least one SubConn is TransientFailure (or there are no SubConns), the aggregated state is Transient Failure.
//
// Shutdown is not considered.
export function (mutable cse: &ConnectivityStateEvaluator).record_transition(old_state: connectivity::State, new_state: connectivity::State) -> connectivity::State {
    for (idx, state) in ([connectivity::State]) { old_state, new_state } {
        let update_val = (2 * (idx as uint64)) - 1
        when state is {
            connectivity::READY => {
                cse.num_ready += update_val
            }
            connectivity::CONNECTING => {
                cse.num_connecting += update_val
            }
            connectivity::TRANSIENT_FAILURE => {
                cse.num_transient_failure += update_val
            }
            connectivity::IDLE => {
                cse.num_idle += update_val
            }
        }
    }
    return cse.current_state()
}

// CurrentState returns the current aggregate conn state by evaluating the counters
export function (cse: &ConnectivityStateEvaluator).current_state() -> connectivity::State {
    if cse.num_ready > 0 {
        return connectivity::READY
    }
    if cse.num_connecting > 0 {
        return connectivity::CONNECTING
    }
    if cse.num_idle > 0 {
        return connectivity::IDLE
    }
    return connectivity::TRANSIENT_FAILURE
}
