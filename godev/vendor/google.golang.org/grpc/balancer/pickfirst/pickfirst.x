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

// Package pickfirst contains the pick_first load balancing policy which
// is the universal leaf policy.

module pickfirst

import cmp
import encoding.json
import errors
import fmt
import math
import net
import net.netip
import slices
import sync
import time
import "google.golang.org/grpc/balancer"
import "google.golang.org/grpc/balancer/pickfirst/internal"
import "google.golang.org/grpc/connectivity"
import "google.golang.org/grpc/experimental/balancer/weight"
import "google.golang.org/grpc/grpclog"
import "google.golang.org/grpc/internal/envconfig"
import "google.golang.org/grpc/internal/grpclog" as internalgrpclog
import "google.golang.org/grpc/internal/pretty"
import "google.golang.org/grpc/resolver"
import "google.golang.org/grpc/serviceconfig"

function init() {
    balancer::register(PickfirstBuilder {})
}

// Name is the name of the pick_first balancer.
export const NAME = "pick_first"

// enableHealthListenerKeyType is a unique key type used in resolver
// attributes to indicate whether the health listener usage is enabled.
struct EnableHealthListenerKeyType {
}

let logger = grpclog::component("pick-first-leaf-lb")

// TODO: change to pick-first when this becomes the default pick_first policy.
const LOG_PREFIX = "[pick-first-leaf-lb %p] "
// connectionDelayInterval is the time to wait for during the happy eyeballs
// pass before starting the next connection attempt.
const CONNECTION_DELAY_INTERVAL = 250 * time::MILLISECOND

type IpAddrFamily = integer

// ipAddrFamilyUnknown represents strings that can't be parsed as an IP
// address.
const IP_ADDR_FAMILY_UNKNOWN: IpAddrFamily = 0
const IP_ADDR_FAMILY_V4: IpAddrFamily = 1
const IP_ADDR_FAMILY_V6: IpAddrFamily = 2

struct PickfirstBuilder {
}

export function (self_recv: PickfirstBuilder).build(cc: balancer::ClientConn, _: balancer::BuildOptions) -> balancer::Balancer {
    let mutable b = &PickfirstBalancer { cc: cc, sub_conns: resolver::new_address_map_v2<&ScData>(), state: connectivity::CONNECTING, cancel_connection_timer: function() {
    } }
    b.logger = internalgrpclog::new_prefix_logger(logger, fmt::sprintf(LOG_PREFIX, b))
    return b
}

export function (b: PickfirstBuilder).name() -> string {
    return NAME
}

export function (self_recv: PickfirstBuilder).parse_config(js: json::RawMessage) -> (serviceconfig::LoadBalancingConfig, Error) {
    let cfg: PfConfig = PfConfig {}
    {
        let err = json::unmarshal(js, &cfg)
        if err != nil {
            return (nil, fmt::errorf("pickfirst: unable to unmarshal LB policy config: %s, error: %v", (js as string), err))
        }
    }
    return (cfg, nil)
}

// EnableHealthListener updates the state to configure pickfirst for using a
// generic health listener.
//
// # Experimental
//
// Notice: This API is EXPERIMENTAL and may be changed or removed in a later
// release.
export function enable_health_listener(mutable state: resolver::State) -> resolver::State {
    state.attributes = state.attributes.with_value(EnableHealthListenerKeyType {}, true)
    return state
}

struct PfConfig {
    export serviceconfig::LoadBalancingConfig `json:"-"`,
    export shuffle_address_list: boolean `json:"shuffleAddressList" xml:"ShuffleAddressList,xdefault"`,
}

// scData keeps track of the current state of the subConn.
// It is not safe for concurrent access.
struct ScData {
    sub_conn: balancer::SubConn,
    addr: resolver::Address,
    raw_connectivity_state: connectivity::State,
    effective_state: connectivity::State,
    last_err: Error,
    connection_failed_in_first_pass: boolean,
}

function (b: &PickfirstBalancer).new_sc_data(addr: resolver::Address) -> (&ScData, Error) {
    let mutable sd = &ScData { raw_connectivity_state: connectivity::IDLE, effective_state: connectivity::IDLE, addr: addr }
    let (sc, err) = b.cc.new_sub_conn(([resolver::Address]) { addr }, balancer::NewSubConnOptions { state_listener: function(state: balancer::SubConnState) {
        b.update_sub_conn_state_1(sd, state)
    } })
    if err != nil {
        return (nil, err)
    }
    sd.sub_conn = sc
    return (sd, nil)
}

struct PickfirstBalancer {
    logger: &internalgrpclog::PrefixLogger,
    cc: balancer::ClientConn,
    mu: sync::Mutex,
    state: connectivity::State,
    sub_conns: &resolver::AddressMapV2<&ScData>,
    address_list: AddressList,
    first_pass: boolean,
    num_tf: integer,
    cancel_connection_timer: () -> unit,
    health_checking_enabled: boolean,
}

// ResolverError is called by the ClientConn when the name resolver produces
// an error or when pickfirst determined the resolver update to be invalid.
export function (b: &PickfirstBalancer).resolver_error(err: Error) {
    b.mu.lock()
    defer b.mu.unlock()
    b.resolver_error_locked(err)
}

function (b: &PickfirstBalancer).resolver_error_locked(err: Error) {
    if b.logger.v(2) {
        b.logger.infof("Received error from the name resolver: %v", err)
    }
    if (b.state != connectivity::TRANSIENT_FAILURE) and (b.address_list.size() > 0) {
        if b.logger.v(2) {
            b.logger.infof("Ignoring resolver error because balancer is using a previous good update.")
        }
        return
    }
    b.update_balancer_state(balancer::State { connectivity_state: connectivity::TRANSIENT_FAILURE, picker: &Picker { err: fmt::errorf("name resolver error: %v", err) } })
}

export function (mutable b: &PickfirstBalancer).update_client_conn_state(state: balancer::ClientConnState) -> Error {
    b.mu.lock()
    defer b.mu.unlock()
    b.cancel_connection_timer()
    if (state.resolver_state.addresses.length() == 0) and (state.resolver_state.endpoints.length() == 0) {
        b.close_sub_conns_locked()
        b.address_list.update_addrs(nil)
        b.resolver_error_locked(errors::new("produced zero addresses"))
        return balancer::err_bad_resolver_state
    }
    b.health_checking_enabled = state.resolver_state.attributes.value(EnableHealthListenerKeyType {}) != nil
    let (cfg, ok) = try_as<PfConfig>(state.balancer_config)
    if (state.balancer_config != nil) and not ok {
        return fmt::errorf("pickfirst: received illegal BalancerConfig (type %T): %v: %w", state.balancer_config, state.balancer_config, balancer::err_bad_resolver_state)
    }
    if b.logger.v(2) {
        b.logger.infof("Received new config %s, resolver state %s", pretty::to_json(cfg), pretty::to_json(state.resolver_state))
    }
    let mutable new_addrs: [resolver::Address] = nil
    {
        let mutable endpoints = state.resolver_state.endpoints
        if endpoints.length() != 0 {
            if cfg.shuffle_address_list {
                if envconfig::pick_first_weighted_shuffling {
                    struct WeightedEndpoint {
                        endpoint: resolver::Endpoint,
                        weight: float,
                    }
                    let mutable weighted_endpoints: [WeightedEndpoint] = nil
                    for endpoint in endpoints {
                        let u = internal::rand_float64()
                        let weight_1 = weight_attribute(endpoint)
                        weighted_endpoints = weighted_endpoints.appending(WeightedEndpoint { endpoint: endpoint, weight: math::pow(u, 1.0 / (weight_1 as float)) })
                    }
                    slices::sort_func(weighted_endpoints, function(a: WeightedEndpoint, b_1: WeightedEndpoint) -> integer {
                        return cmp::compare(b_1.weight, a.weight)
                    })
                    let mutable sorted_endpoints = ([resolver::Endpoint])::with_length(endpoints.length())
                    for (i, we) in weighted_endpoints {
                        sorted_endpoints[i] = we.endpoint
                    }
                    endpoints = sorted_endpoints
                } else {
                    endpoints = slices::clone(endpoints)
                    internal::rand_shuffle(endpoints.length(), function(i_1: integer, j: integer) {
                        (endpoints[i_1], endpoints[j]) = (endpoints[j], endpoints[i_1])
                    })
                }
            }
            for endpoint_1 in endpoints {
                new_addrs = new_addrs.extend(endpoint_1.addresses)
            }
        } else {
            new_addrs = state.resolver_state.addresses
            if cfg.shuffle_address_list {
                new_addrs = ([resolver::Address])::with_length(0).extend(new_addrs)
                internal::rand_shuffle(new_addrs.length(), function(i_2: integer, j_1: integer) {
                    (new_addrs[i_2], new_addrs[j_1]) = (new_addrs[j_1], new_addrs[i_2])
                })
            }
        }
    }
    new_addrs = de_dup_addresses(new_addrs)
    new_addrs = interleave_addresses(new_addrs)
    let prev_addr = b.address_list.current_address()
    let (prev_sc_data, found) = b.sub_conns.get(prev_addr)
    let prev_addrs_count = b.address_list.size()
    let is_prev_raw_connectivity_state_ready = found and (prev_sc_data.raw_connectivity_state == connectivity::READY)
    b.address_list.update_addrs(new_addrs)
    if is_prev_raw_connectivity_state_ready and b.address_list.seek_to(prev_addr) {
        return nil
    }
    b.reconcile_sub_conns_locked(new_addrs)
    if is_prev_raw_connectivity_state_ready or (b.state == connectivity::CONNECTING) or (prev_addrs_count == 0) {
        b.force_update_concluded_state_locked(balancer::State { connectivity_state: connectivity::CONNECTING, picker: &Picker { err: balancer::err_no_sub_conn_available } })
        b.start_first_pass_locked()
    } else if b.state == connectivity::TRANSIENT_FAILURE {
        b.start_first_pass_locked()
    }
    return nil
}

// UpdateSubConnState is unused as a StateListener is always registered when
// creating SubConns.
export function (b: &PickfirstBalancer).update_sub_conn_state(sub_conn: balancer::SubConn, state: balancer::SubConnState) {
    b.logger.errorf("UpdateSubConnState(%v, %+v) called unexpectedly", sub_conn, state)
}

export function (mutable b: &PickfirstBalancer).close() {
    b.mu.lock()
    defer b.mu.unlock()
    b.close_sub_conns_locked()
    b.cancel_connection_timer()
    b.state = connectivity::SHUTDOWN
}

// ExitIdle moves the balancer out of idle state. It can be called concurrently
// by the idlePicker and clientConn so access to variables should be
// synchronized.
export function (b: &PickfirstBalancer).exit_idle() {
    b.mu.lock()
    defer b.mu.unlock()
    if b.state == connectivity::IDLE {
        b.update_balancer_state(balancer::State { connectivity_state: connectivity::CONNECTING, picker: &Picker { err: balancer::err_no_sub_conn_available } })
        b.start_first_pass_locked()
    }
}

function (mutable b: &PickfirstBalancer).start_first_pass_locked() {
    b.first_pass = true
    b.num_tf = 0
    for (_, sd) in b.sub_conns.all() {
        sd.connection_failed_in_first_pass = false
    }
    b.request_connection_locked()
}

function (mutable b: &PickfirstBalancer).close_sub_conns_locked() {
    for (_, sd) in b.sub_conns.all() {
        sd.sub_conn.shutdown()
    }
    b.sub_conns = resolver::new_address_map_v2<&ScData>()
}

// deDupAddresses ensures that each address appears only once in the slice.
function de_dup_addresses(addrs: [resolver::Address]) -> [resolver::Address] {
    let seen_addrs = resolver::new_address_map_v2<boolean>()
    let mutable ret_addrs = ([resolver::Address])::with_length(0)
    for addr in addrs {
        {
            let (_, ok) = seen_addrs.get(addr)
            if ok {
                continue
            }
        }
        seen_addrs.set(addr, true)
        ret_addrs = ret_addrs.appending(addr)
    }
    return ret_addrs
}

// interleaveAddresses interleaves addresses of both families (IPv4 and IPv6)
// as per RFC-8305 section 4.
// Whichever address family is first in the list is followed by an address of
// the other address family; that is, if the first address in the list is IPv6,
// then the first IPv4 address should be moved up in the list to be second in
// the list. It doesn't support configuring "First Address Family Count", i.e.
// there will always be a single member of the first address family at the
// beginning of the interleaved list.
// Addresses that are neither IPv4 nor IPv6 are treated as part of a third
// "unknown" family for interleaving.
// See: https://datatracker.ietf.org/doc/html/rfc8305#autoid-6
function interleave_addresses(addrs: [resolver::Address]) -> [resolver::Address] {
    let mutable family_addrs_map = ({IpAddrFamily: [resolver::Address]})::new()
    let mutable interleaving_order = ([IpAddrFamily])::with_length(0)
    for addr in addrs {
        let family = address_family(addr.addr)
        {
            let (_, found) = family_addrs_map[family]
            if not found {
                interleaving_order = interleaving_order.appending(family)
            }
        }
        family_addrs_map[family] = family_addrs_map[family].appending(addr)
    }
    let mutable interleaved_addrs = ([resolver::Address])::with_capacity(addrs.length())
    {
        let mutable cur_family_idx = 0
        while interleaved_addrs.length() < addrs.length() {
            let family_1 = interleaving_order[cur_family_idx]
            let remaining_members = family_addrs_map[family_1]
            if remaining_members.length() > 0 {
                interleaved_addrs = interleaved_addrs.appending(remaining_members[0])
                family_addrs_map[family_1] = remaining_members[1..]
            }
            cur_family_idx = (cur_family_idx + 1) % interleaving_order.length()
        }
    }
    return interleaved_addrs
}

// addressFamily returns the ipAddrFamily after parsing the address string.
// If the address isn't of the format "ip-address:port", it returns
// ipAddrFamilyUnknown. The address may be valid even if it's not an IP when
// using a resolver like passthrough where the address may be a hostname in
// some format that the dialer can resolve.
function address_family(address: string) -> IpAddrFamily {
    let (host, _, mutable err) = net::split_host_port(address)
    if err != nil {
        return IP_ADDR_FAMILY_UNKNOWN
    }
    let (ip, _tmp) = netip::parse_addr(host)
    err = _tmp
    if err != nil {
        return IP_ADDR_FAMILY_UNKNOWN
    }
    when {
        (ip.is4() or ip.is4_in6()) => {
            return IP_ADDR_FAMILY_V4
        }
        ip.is6() => {
            return IP_ADDR_FAMILY_V6
        }
        _ => {
            return IP_ADDR_FAMILY_UNKNOWN
        }
    }
}

// reconcileSubConnsLocked updates the active subchannels based on a new address
// list from the resolver. It does this by:
//   - closing subchannels: any existing subchannels associated with addresses
//     that are no longer in the updated list are shut down.
//   - removing subchannels: entries for these closed subchannels are removed
//     from the subchannel map.
//
// This ensures that the subchannel map accurately reflects the current set of
// addresses received from the name resolver.
function (b: &PickfirstBalancer).reconcile_sub_conns_locked(new_addrs: [resolver::Address]) {
    let new_addrs_map = resolver::new_address_map_v2<boolean>()
    for addr in new_addrs {
        new_addrs_map.set(addr, true)
    }
    for (old_addr, _) in b.sub_conns.all() {
        {
            let (_, ok) = new_addrs_map.get(old_addr)
            if ok {
                continue
            }
        }
        let (val, _) = b.sub_conns.get(old_addr)
        val.sub_conn.shutdown()
        b.sub_conns.delete(old_addr)
    }
}

// shutdownRemainingLocked shuts down remaining subConns. Called when a subConn
// becomes ready, which means that all other subConn must be shutdown.
function (mutable b: &PickfirstBalancer).shutdown_remaining_locked(selected: &ScData) {
    b.cancel_connection_timer()
    for (_, sd) in b.sub_conns.all() {
        if sd.sub_conn != selected.sub_conn {
            sd.sub_conn.shutdown()
        }
    }
    b.sub_conns = resolver::new_address_map_v2<&ScData>()
    b.sub_conns.set(selected.addr, selected)
}

// requestConnectionLocked starts connecting on the subchannel corresponding to
// the current address. If no subchannel exists, one is created. If the current
// subchannel is in TransientFailure, a connection to the next address is
// attempted until a subchannel is found.
function (b: &PickfirstBalancer).request_connection_locked() {
    if not b.address_list.is_valid() {
        return
    }
    let mutable last_err: Error = nil
    {
        let mutable valid = true
        while valid {
            let cur_addr = b.address_list.current_address()
            let (mutable sd, ok) = b.sub_conns.get(cur_addr)
            if not ok {
                let mutable err: Error = nil
                (sd, err) = b.new_sc_data(cur_addr)
                if err != nil {
                    if b.logger.v(2) {
                        b.logger.infof("Failed to create a subConn for address %v: %v", cur_addr.string(), err)
                    }
                    return
                }
                b.sub_conns.set(cur_addr, sd)
            }
            when sd.raw_connectivity_state is {
                connectivity::IDLE => {
                    sd.sub_conn.connect()
                    b.schedule_next_connection_locked()
                    return
                }
                connectivity::TRANSIENT_FAILURE => {
                    sd.connection_failed_in_first_pass = true
                    last_err = sd.last_err
                    valid = b.address_list.increment()
                    continue
                }
                connectivity::CONNECTING => {
                    b.schedule_next_connection_locked()
                    return
                }
                _ => {
                    b.logger.errorf("SubConn with unexpected state %v present in SubConns map.", sd.raw_connectivity_state)
                    return
                }
            }
            valid = b.address_list.increment()
        }
    }
    b.end_first_pass_if_possible_locked(last_err)
}

function (mutable b: &PickfirstBalancer).schedule_next_connection_locked() {
    b.cancel_connection_timer()
    if not b.address_list.has_next() {
        return
    }
    let cur_addr = b.address_list.current_address()
    let mutable cancelled = false
    let close_fn = internal::time_after_func(CONNECTION_DELAY_INTERVAL, function() {
        b.mu.lock()
        defer b.mu.unlock()
        if cancelled {
            return
        }
        if b.logger.v(2) {
            b.logger.infof("Happy Eyeballs timer expired while waiting for connection to %q.", cur_addr.addr)
        }
        if b.address_list.increment() {
            b.request_connection_locked()
        }
    })
    b.cancel_connection_timer = sync::once_func(function() {
        cancelled = true
        close_fn()
    })
}

function (mutable b: &PickfirstBalancer).update_sub_conn_state_1(mutable sd: &ScData, new_state: balancer::SubConnState) {
    b.mu.lock()
    defer b.mu.unlock()
    let old_state = sd.raw_connectivity_state
    sd.raw_connectivity_state = new_state.connectivity_state
    if not b.is_active_sc_data(sd) {
        return
    }
    if new_state.connectivity_state == connectivity::SHUTDOWN {
        sd.effective_state = connectivity::SHUTDOWN
        return
    }
    if new_state.connectivity_state == connectivity::TRANSIENT_FAILURE {
        sd.connection_failed_in_first_pass = true
    }
    if new_state.connectivity_state == connectivity::READY {
        b.shutdown_remaining_locked(sd)
        if not b.address_list.seek_to(sd.addr) {
            b.logger.errorf("Address %q not found address list in %v", sd.addr, b.address_list.addresses)
            return
        }
        if not b.health_checking_enabled {
            if b.logger.v(2) {
                b.logger.infof("SubConn %p reported connectivity state READY and the health listener is disabled. Transitioning SubConn to READY.", sd.sub_conn)
            }
            sd.effective_state = connectivity::READY
            b.update_balancer_state(balancer::State { connectivity_state: connectivity::READY, picker: &Picker { result: balancer::PickResult { sub_conn: sd.sub_conn } } })
            return
        }
        if b.logger.v(2) {
            b.logger.infof("SubConn %p reported connectivity state READY. Registering health listener.", sd.sub_conn)
        }
        sd.effective_state = connectivity::CONNECTING
        b.update_balancer_state(balancer::State { connectivity_state: connectivity::CONNECTING, picker: &Picker { err: balancer::err_no_sub_conn_available } })
        sd.sub_conn.register_health_listener(function(scs: balancer::SubConnState) {
            b.update_sub_conn_health_state(sd, scs)
        })
        return
    }
    if (old_state == connectivity::READY) or ((old_state == connectivity::CONNECTING) and (new_state.connectivity_state == connectivity::IDLE)) {
        b.shutdown_remaining_locked(sd)
        sd.effective_state = new_state.connectivity_state
        b.address_list.reset()
        b.update_balancer_state(balancer::State { connectivity_state: connectivity::IDLE, picker: &IdlePicker { exit_idle: sync::once_func(b.exit_idle) } })
        return
    }
    if b.first_pass {
        when new_state.connectivity_state is {
            connectivity::CONNECTING => {
                if sd.effective_state != connectivity::TRANSIENT_FAILURE {
                    sd.effective_state = connectivity::CONNECTING
                    b.update_balancer_state(balancer::State { connectivity_state: connectivity::CONNECTING, picker: &Picker { err: balancer::err_no_sub_conn_available } })
                }
            }
            connectivity::TRANSIENT_FAILURE => {
                sd.last_err = new_state.connection_error
                sd.effective_state = connectivity::TRANSIENT_FAILURE
                {
                    let cur_addr = b.address_list.current_address()
                    if equal_address_ignoring_bal_attributes(&cur_addr, &sd.addr) {
                        b.cancel_connection_timer()
                        if b.address_list.increment() {
                            b.request_connection_locked()
                            return
                        }
                    }
                }
                b.end_first_pass_if_possible_locked(new_state.connection_error)
            }
        }
        return
    }
    when new_state.connectivity_state is {
        connectivity::TRANSIENT_FAILURE => {
            b.num_tf = (b.num_tf + 1) % b.sub_conns.len()
            sd.last_err = new_state.connection_error
            if (b.num_tf % b.sub_conns.len()) == 0 {
                b.update_balancer_state(balancer::State { connectivity_state: connectivity::TRANSIENT_FAILURE, picker: &Picker { err: new_state.connection_error } })
            }
        }
        connectivity::IDLE => {
            sd.sub_conn.connect()
        }
    }
}

// endFirstPassIfPossibleLocked ends the first happy-eyeballs pass if all the
// addresses are tried and their SubConns have reported a failure.
function (mutable b: &PickfirstBalancer).end_first_pass_if_possible_locked(last_err: Error) {
    if b.address_list.is_valid() {
        return
    }
    for (_, sd) in b.sub_conns.all() {
        if not sd.connection_failed_in_first_pass {
            return
        }
    }
    b.first_pass = false
    b.update_balancer_state(balancer::State { connectivity_state: connectivity::TRANSIENT_FAILURE, picker: &Picker { err: last_err } })
    for (_, sd_1) in b.sub_conns.all() {
        if sd_1.raw_connectivity_state == connectivity::IDLE {
            sd_1.sub_conn.connect()
        }
    }
}

function (b: &PickfirstBalancer).is_active_sc_data(sd: &ScData) -> boolean {
    let (active_sd, found) = b.sub_conns.get(sd.addr)
    return found and (active_sd == sd)
}

function (b: &PickfirstBalancer).update_sub_conn_health_state(mutable sd: &ScData, state: balancer::SubConnState) {
    b.mu.lock()
    defer b.mu.unlock()
    if not b.is_active_sc_data(sd) {
        return
    }
    sd.effective_state = state.connectivity_state
    when state.connectivity_state is {
        connectivity::READY => {
            b.update_balancer_state(balancer::State { connectivity_state: connectivity::READY, picker: &Picker { result: balancer::PickResult { sub_conn: sd.sub_conn } } })
        }
        connectivity::TRANSIENT_FAILURE => {
            b.update_balancer_state(balancer::State { connectivity_state: connectivity::TRANSIENT_FAILURE, picker: &Picker { err: fmt::errorf("pickfirst: health check failure: %v", state.connection_error) } })
        }
        connectivity::CONNECTING => {
            b.update_balancer_state(balancer::State { connectivity_state: connectivity::CONNECTING, picker: &Picker { err: balancer::err_no_sub_conn_available } })
        }
        _ => {
            b.logger.errorf("Got unexpected health update for SubConn %p: %v", state)
        }
    }
}

// updateBalancerState stores the state reported to the channel and calls
// ClientConn.UpdateState(). As an optimization, it avoids sending duplicate
// updates to the channel.
function (b: &PickfirstBalancer).update_balancer_state(new_state: balancer::State) {
    if (new_state.connectivity_state == b.state) and (b.state != connectivity::TRANSIENT_FAILURE) {
        return
    }
    b.force_update_concluded_state_locked(new_state)
}

// forceUpdateConcludedStateLocked stores the state reported to the channel and
// calls ClientConn.UpdateState().
// A separate function is defined to force update the ClientConn state since the
// channel doesn't correctly assume that LB policies start in CONNECTING and
// relies on LB policy to send an initial CONNECTING update.
function (mutable b: &PickfirstBalancer).force_update_concluded_state_locked(new_state: balancer::State) {
    b.state = new_state.connectivity_state
    b.cc.update_state(new_state)
}

struct Picker {
    result: balancer::PickResult,
    err: Error,
}

export function (p: &Picker).pick(_: balancer::PickInfo) -> (balancer::PickResult, Error) {
    return (p.result, p.err)
}

// idlePicker is used when the SubConn is IDLE and kicks the SubConn into
// CONNECTING when Pick is called.
struct IdlePicker {
    exit_idle: () -> unit,
}

export function (i: &IdlePicker).pick(_: balancer::PickInfo) -> (balancer::PickResult, Error) {
    i.exit_idle()
    return (balancer::PickResult {}, balancer::err_no_sub_conn_available)
}

// addressList manages sequentially iterating over addresses present in a list
// of endpoints. It provides a 1 dimensional view of the addresses present in
// the endpoints.
// This type is not safe for concurrent access.
struct AddressList {
    addresses: [resolver::Address],
    idx: integer,
}

function (al: &AddressList).is_valid() -> boolean {
    return al.idx < al.addresses.length()
}

function (al: &AddressList).size() -> integer {
    return al.addresses.length()
}

// increment moves to the next index in the address list.
// This method returns false if it went off the list, true otherwise.
function (mutable al: &AddressList).increment() -> boolean {
    if not al.is_valid() {
        return false
    }
    al.idx += 1
    return al.idx < al.addresses.length()
}

// currentAddress returns the current address pointed to in the addressList.
// If the list is in an invalid state, it returns an empty address instead.
function (al: &AddressList).current_address() -> resolver::Address {
    if not al.is_valid() {
        return resolver::Address {}
    }
    return al.addresses[al.idx]
}

function (mutable al: &AddressList).reset() {
    al.idx = 0
}

function (mutable al: &AddressList).update_addrs(addrs: [resolver::Address]) {
    al.addresses = addrs
    al.reset()
}

// seekTo returns false if the needle was not found and the current index was
// left unchanged.
function (mutable al: &AddressList).seek_to(needle: resolver::Address) -> boolean {
    for (ai, addr) in al.addresses {
        if not equal_address_ignoring_bal_attributes(&addr, &needle) {
            continue
        }
        al.idx = ai
        return true
    }
    return false
}

// hasNext returns whether incrementing the addressList will result in moving
// past the end of the list. If the list has already moved past the end, it
// returns false.
function (al: &AddressList).has_next() -> boolean {
    if not al.is_valid() {
        return false
    }
    return (al.idx + 1) < al.addresses.length()
}

// equalAddressIgnoringBalAttributes returns true is a and b are considered
// equal. This is different from the Equal method on the resolver.Address type
// which considers all fields to determine equality. Here, we only consider
// fields that are meaningful to the SubConn.
function equal_address_ignoring_bal_attributes(a: &resolver::Address, b: &resolver::Address) -> boolean {
    return (a.addr == b.addr) and (a.server_name == b.server_name) and a.attributes.equal(b.attributes)
}

// weightAttribute is a convenience function which returns the value of the
// weight endpoint Attribute.
//
// When used in the xDS context, the weight attribute is guaranteed to be
// non-zero. But, when used in a non-xDS context, the weight attribute could be
// unset. A Default of 1 is used in the latter case.
function weight_attribute(e: resolver::Endpoint) -> uint32 {
    let w = weight::from_endpoint(e).weight
    if w == 0 {
        return 1
    }
    return w
}
