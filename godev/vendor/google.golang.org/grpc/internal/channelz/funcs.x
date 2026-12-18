/*
 *
 * Copyright 2018 gRPC authors.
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

// Package channelz defines internal APIs for enabling channelz service, entry
// registration/deletion, and accessing channelz data. It also defines channelz
// metric struct formats.

module channelz

import sync.atomic
import time
import "google.golang.org/grpc/internal"

// IDGen is the global channelz entity ID generator.  It should not be used
// outside this package except by tests.
export let mutable id_gen: IDGenerator
let db = new_channel_map()
// EntriesPerPage defines the number of channelz entries to be shown on a web page.
export let entries_per_page = 50
let mutable cur_state: int32

// TurnOn turns on channelz data collection.
export function turn_on() {
    atomic::store_int32(&cur_state, 1)
}

function init() {
    internal::channelz_turn_off_for_testing = function() {
        atomic::store_int32(&cur_state, 0)
    }
}

// IsOn returns whether channelz data collection is on.
export function is_on() -> boolean {
    return atomic::load_int32(&cur_state) == 1
}

// GetTopChannels returns a slice of top channel's ChannelMetric, along with a
// boolean indicating whether there's more top channels to be queried for.
//
// The arg id specifies that only top channel with id at or above it will be
// included in the result. The returned slice is up to a length of the arg
// maxResults or EntriesPerPage if maxResults is zero, and is sorted in ascending
// id order.
export function get_top_channels(id: int64, max_results: integer) -> ([&Channel], boolean) {
    return db.get_top_channels(id, max_results)
}

// GetServers returns a slice of server's ServerMetric, along with a
// boolean indicating whether there's more servers to be queried for.
//
// The arg id specifies that only server with id at or above it will be included
// in the result. The returned slice is up to a length of the arg maxResults or
// EntriesPerPage if maxResults is zero, and is sorted in ascending id order.
export function get_servers(id: int64, max_results: integer) -> ([&Server], boolean) {
    return db.get_servers(id, max_results)
}

// GetServerSockets returns a slice of server's (identified by id) normal socket's
// SocketMetrics, along with a boolean indicating whether there's more sockets to
// be queried for.
//
// The arg startID specifies that only sockets with id at or above it will be
// included in the result. The returned slice is up to a length of the arg maxResults
// or EntriesPerPage if maxResults is zero, and is sorted in ascending id order.
export function get_server_sockets(id: int64, start_id: int64, max_results: integer) -> ([&Socket], boolean) {
    return db.get_server_sockets(id, start_id, max_results)
}

// GetChannel returns the Channel for the channel (identified by id).
export function get_channel(id: int64) -> &Channel {
    return db.get_channel(id)
}

// GetSubChannel returns the SubChannel for the subchannel (identified by id).
export function get_sub_channel(id: int64) -> &SubChannel {
    return db.get_sub_channel(id)
}

// GetSocket returns the Socket for the socket (identified by id).
export function get_socket(id: int64) -> &Socket {
    return db.get_socket(id)
}

// GetServer returns the ServerMetric for the server (identified by id).
export function get_server(id: int64) -> &Server {
    return db.get_server(id)
}

// RegisterChannel registers the given channel c in the channelz database with
// target as its target and reference name, and adds it to the child list of its
// parent.  parent == nil means no parent.
//
// Returns a unique channelz identifier assigned to this channel.
//
// If channelz is not turned ON, the channelz database is not mutated.
export function register_channel(parent: &Channel, target: string) -> &Channel {
    let id = id_gen.gen_id()
    if not is_on() {
        return &Channel { id: id }
    }
    let is_top_channel = parent == nil
    let cn = &Channel { id: id, ref_name: target, nested_chans_field: ({int64: string})::new(), sub_chans_field: ({int64: string})::new(), parent: parent, trace_field: &ChannelTrace { creation_time: time::now(), events: ([&TraceEvent_1])::with_capacity(get_max_trace_entry()) } }
    cn.channel_metrics.target.store(&target)
    db.add_channel(id, cn, is_top_channel, cn.get_parent_id())
    return cn
}

// RegisterSubChannel registers the given subChannel c in the channelz database
// with ref as its reference name, and adds it to the child list of its parent
// (identified by pid).
//
// Returns a unique channelz identifier assigned to this subChannel.
//
// If channelz is not turned ON, the channelz database is not mutated.
export function register_sub_channel(parent: &Channel, ref: string) -> &SubChannel {
    let id = id_gen.gen_id()
    let mutable sc = &SubChannel { id: id, ref_name: ref, parent: parent }
    if not is_on() {
        return sc
    }
    sc.sockets_field = ({int64: string})::new()
    sc.trace_field = &ChannelTrace { creation_time: time::now(), events: ([&TraceEvent_1])::with_capacity(get_max_trace_entry()) }
    db.add_sub_channel(id, sc, parent.id)
    return sc
}

// RegisterServer registers the given server s in channelz database. It returns
// the unique channelz tracking id assigned to this server.
//
// If channelz is not turned ON, the channelz database is not mutated.
export function register_server(ref: string) -> &Server {
    let id = id_gen.gen_id()
    if not is_on() {
        return &Server { id: id }
    }
    let svr = &Server { ref_name: ref, sockets: ({int64: string})::new(), listen_sockets_field: ({int64: string})::new(), id: id }
    db.add_server(id, svr)
    return svr
}

// RegisterSocket registers the given normal socket s in channelz database
// with ref as its reference name, and adds it to the child list of its parent
// (identified by skt.Parent, which must be set). It returns the unique channelz
// tracking id assigned to this normal socket.
//
// If channelz is not turned ON, the channelz database is not mutated.
export function register_socket(mutable skt: &Socket) -> &Socket {
    skt.id = id_gen.gen_id()
    if is_on() {
        db.add_socket(skt)
    }
    return skt
}

// RemoveEntry removes an entry with unique channelz tracking id to be id from
// channelz database.
//
// If channelz is not turned ON, this function is a no-op.
export function remove_entry(id: int64) {
    if not is_on() {
        return
    }
    db.remove_entry(id)
}

// IDGenerator is an incrementing atomic that tracks IDs for channelz entities.
export struct IDGenerator {
    id: int64,
}

// Reset resets the generated ID back to zero.  Should only be used at
// initialization or by tests sensitive to the ID number.
export function (i: &IDGenerator).reset() {
    atomic::store_int64(&i.id, 0)
}

function (i: &IDGenerator).gen_id() -> int64 {
    return atomic::add_int64(&i.id, 1)
}

// Identifier is an opaque channelz identifier used to expose channelz symbols
// outside of grpc.  Currently only implemented by Channel since no other
// types require exposure outside grpc.
export interface Identifier extends Entity {
    private function channelz_identifier()
}
