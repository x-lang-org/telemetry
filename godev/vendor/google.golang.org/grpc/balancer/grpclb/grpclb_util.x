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

module grpclb

import fmt
import sync
import time
import "google.golang.org/grpc/balancer"
import "google.golang.org/grpc/resolver"

const SUB_CONN_CACHE_TIME = time::SECOND * 10

// lbCacheClientConn is a wrapper balancer.ClientConn with a SubConn cache.
// SubConns will be kept in cache for subConnCacheTime before being shut down.
//
// Its NewSubconn and SubConn.Shutdown methods are updated to do cache first.
struct LbCacheClientConn {
    export balancer::ClientConn,
    timeout: time::Duration,
    mu: sync::Mutex,
    sub_conn_cache: {resolver::Address: &SubConnCacheEntry},
    sub_conn_to_addr: {balancer::SubConn: resolver::Address},
}

struct SubConnCacheEntry {
    sc: balancer::SubConn,
    cancel: () -> unit,
    abort_deleting: boolean,
}

function new_lb_cache_client_conn(cc: balancer::ClientConn) -> &LbCacheClientConn {
    return &LbCacheClientConn { ClientConn: cc, timeout: SUB_CONN_CACHE_TIME, sub_conn_cache: ({resolver::Address: &SubConnCacheEntry})::new(), sub_conn_to_addr: ({balancer::SubConn: resolver::Address})::new() }
}

export function (mutable ccc: &LbCacheClientConn).new_sub_conn(addrs: [resolver::Address], opts: balancer::NewSubConnOptions) -> (balancer::SubConn, Error) {
    if addrs.length() != 1 {
        return (nil, fmt::errorf("grpclb calling NewSubConn with addrs of length %v", addrs.length()))
    }
    let mutable addr_without_attrs = addrs[0]
    addr_without_attrs.attributes = nil
    ccc.mu.lock()
    defer ccc.mu.unlock()
    {
        let (entry, ok) = ccc.sub_conn_cache[addr_without_attrs]
        if ok {
            entry.cancel()
            ccc.sub_conn_cache.remove(addr_without_attrs)
            return (entry.sc, nil)
        }
    }
    let (mutable sc_new, err) = ccc.ClientConn.new_sub_conn(addrs, opts)
    if err != nil {
        return (nil, err)
    }
    sc_new = &LbCacheSubConn { SubConn: sc_new, ccc: ccc }
    ccc.sub_conn_to_addr[sc_new] = addr_without_attrs
    return (sc_new, nil)
}

export function (ccc: &LbCacheClientConn).remove_sub_conn(sc: balancer::SubConn) {
    logger.errorf("RemoveSubConn(%v) called unexpectedly", sc)
}

struct LbCacheSubConn {
    export balancer::SubConn,
    ccc: &LbCacheClientConn,
}

export function (sc: &LbCacheSubConn).shutdown() {
    let mutable ccc = sc.ccc
    ccc.mu.lock()
    defer ccc.mu.unlock()
    let (addr, ok) = ccc.sub_conn_to_addr[sc]
    if not ok {
        return
    }
    {
        let (mutable entry, ok_1) = ccc.sub_conn_cache[addr]
        if ok_1 {
            if entry.sc != sc {
                ccc.sub_conn_to_addr.remove(sc)
                sc.SubConn.shutdown()
            }
            return
        }
    }
    let mutable entry_1 = &SubConnCacheEntry { sc: sc }
    ccc.sub_conn_cache[addr] = entry_1
    let timer = time::after_func(ccc.timeout, function() {
        ccc.mu.lock()
        defer ccc.mu.unlock()
        if entry_1.abort_deleting {
            return
        }
        sc.SubConn.shutdown()
        ccc.sub_conn_to_addr.remove(sc)
        ccc.sub_conn_cache.remove(addr)
    })
    entry_1.cancel = function() {
        if not timer.stop() {
            entry_1.abort_deleting = true
        }
    }
}

export function (ccc: &LbCacheClientConn).update_state(mutable s: balancer::State) {
    s.picker = &LbCachePicker { Picker: s.picker }
    ccc.ClientConn.update_state(s)
}

function (ccc: &LbCacheClientConn).close_1() {
    ccc.mu.lock()
    defer ccc.mu.unlock()
    for (_, entry) in ccc.sub_conn_cache {
        entry.cancel()
    }
}

struct LbCachePicker {
    export balancer::Picker,
}

export function (cp: &LbCachePicker).pick(i: balancer::PickInfo) -> (balancer::PickResult, Error) {
    let (mutable res, err) = cp.Picker.pick(i)
    if err != nil {
        return (res, err)
    }
    res.sub_conn = assert_as<&LbCacheSubConn>(res.sub_conn).SubConn
    return (res, nil)
}
