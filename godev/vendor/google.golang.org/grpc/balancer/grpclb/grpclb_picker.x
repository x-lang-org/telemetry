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

module grpclb

import math.rand.v2 as rand
import sync
import sync.atomic
import "google.golang.org/grpc/balancer"
import "google.golang.org/grpc/balancer/grpclb/grpc_lb_v1" as lbpb
import "google.golang.org/grpc/codes"
import "google.golang.org/grpc/status"

// rpcStats is same as lbpb.ClientStats, except that numCallsDropped is a map
// instead of a slice.
struct RpcStats {
    num_calls_started: int64,
    num_calls_finished: int64,
    num_calls_finished_with_client_failed_to_send: int64,
    num_calls_finished_known_received: int64,
    mu: sync::Mutex,
    num_calls_dropped: {string: int64},
}

function new_rpc_stats() -> &RpcStats {
    return &RpcStats { num_calls_dropped: ({string: int64})::new() }
}

function is_zero_stats(stats: &lbpb::ClientStats) -> boolean {
    return (stats.calls_finished_with_drop.length() == 0) and (stats.num_calls_started == 0) and (stats.num_calls_finished == 0) and (stats.num_calls_finished_with_client_failed_to_send == 0) and (stats.num_calls_finished_known_received == 0)
}

// toClientStats converts rpcStats to lbpb.ClientStats, and clears rpcStats.
function (mutable s: &RpcStats).to_client_stats() -> &lbpb::ClientStats {
    let mutable stats = &lbpb::ClientStats { num_calls_started: atomic::swap_int64(&s.num_calls_started, 0), num_calls_finished: atomic::swap_int64(&s.num_calls_finished, 0), num_calls_finished_with_client_failed_to_send: atomic::swap_int64(&s.num_calls_finished_with_client_failed_to_send, 0), num_calls_finished_known_received: atomic::swap_int64(&s.num_calls_finished_known_received, 0) }
    s.mu.lock()
    let dropped = s.num_calls_dropped
    s.num_calls_dropped = ({string: int64})::new()
    s.mu.unlock()
    for (token, count) in dropped {
        stats.calls_finished_with_drop = stats.calls_finished_with_drop.appending(&lbpb::ClientStatsPerToken { load_balance_token: token, num_calls: count })
    }
    return stats
}

function (mutable s: &RpcStats).drop(token: string) {
    atomic::add_int64(&s.num_calls_started, 1)
    s.mu.lock()
    s.num_calls_dropped[token] += 1
    s.mu.unlock()
    atomic::add_int64(&s.num_calls_finished, 1)
}

function (s: &RpcStats).failed_to_send() {
    atomic::add_int64(&s.num_calls_started, 1)
    atomic::add_int64(&s.num_calls_finished_with_client_failed_to_send, 1)
    atomic::add_int64(&s.num_calls_finished, 1)
}

function (s: &RpcStats).known_received() {
    atomic::add_int64(&s.num_calls_started, 1)
    atomic::add_int64(&s.num_calls_finished_known_received, 1)
    atomic::add_int64(&s.num_calls_finished, 1)
}

// rrPicker does roundrobin on subConns. It's typically used when there's no
// response from remote balancer, and grpclb falls back to the resolved
// backends.
//
// It guaranteed that len(subConns) > 0.
struct RrPicker {
    mu: sync::Mutex,
    sub_conns: [balancer::SubConn],
    sub_conns_next: integer,
}

function new_rr_picker(ready_s_cs: [balancer::SubConn]) -> &RrPicker {
    return &RrPicker { sub_conns: ready_s_cs, sub_conns_next: rand::int_n(ready_s_cs.length()) }
}

export function (mutable p: &RrPicker).pick(_: balancer::PickInfo) -> (balancer::PickResult, Error) {
    p.mu.lock()
    defer p.mu.unlock()
    let sc = p.sub_conns[p.sub_conns_next]
    p.sub_conns_next = (p.sub_conns_next + 1) % p.sub_conns.length()
    return (balancer::PickResult { sub_conn: sc }, nil)
}

// lbPicker does two layers of picks:
//
// First layer: roundrobin on all servers in serverList, including drops and backends.
// - If it picks a drop, the RPC will fail as being dropped.
// - If it picks a backend, do a second layer pick to pick the real backend.
//
// Second layer: roundrobin on all READY backends.
//
// It's guaranteed that len(serverList) > 0.
struct LbPicker {
    mu: sync::Mutex,
    server_list: [&lbpb::Server],
    server_list_next: integer,
    sub_conns: [balancer::SubConn],
    sub_conns_next: integer,
    stats: &RpcStats,
}

function new_lb_picker(server_list: [&lbpb::Server], ready_s_cs: [balancer::SubConn], stats: &RpcStats) -> &LbPicker {
    return &LbPicker { server_list: server_list, sub_conns: ready_s_cs, sub_conns_next: rand::int_n(ready_s_cs.length()), stats: stats }
}

export function (mutable p: &LbPicker).pick(_: balancer::PickInfo) -> (balancer::PickResult, Error) {
    p.mu.lock()
    defer p.mu.unlock()
    let s = p.server_list[p.server_list_next]
    p.server_list_next = (p.server_list_next + 1) % p.server_list.length()
    if s.drop {
        p.stats.drop(s.load_balance_token)
        return (balancer::PickResult {}, status::errorf(codes::UNAVAILABLE, "request dropped by grpclb"))
    }
    if p.sub_conns.length() <= 0 {
        return (balancer::PickResult {}, balancer::err_no_sub_conn_available)
    }
    let sc = p.sub_conns[p.sub_conns_next]
    p.sub_conns_next = (p.sub_conns_next + 1) % p.sub_conns.length()
    let done = function(info: balancer::DoneInfo) {
        if not info.bytes_sent {
            p.stats.failed_to_send()
        } else if info.bytes_received {
            p.stats.known_received()
        }
    }
    return (balancer::PickResult { sub_conn: sc, done: done }, nil)
}

function (mutable p: &LbPicker).update_ready_s_cs(ready_s_cs: [balancer::SubConn]) {
    p.mu.lock()
    defer p.mu.unlock()
    p.sub_conns = ready_s_cs
    p.sub_conns_next = p.sub_conns_next % ready_s_cs.length()
}
