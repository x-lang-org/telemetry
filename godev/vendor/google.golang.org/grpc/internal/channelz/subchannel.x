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

module channelz

import fmt
import sync.atomic

// SubChannel is the channelz representation of a subchannel.
export struct SubChannel {
    export Entity,
    export id: int64 `json:"ID" xml:"ID,xdefault"`,
    export ref_name: string `json:"RefName" xml:"RefName,xdefault"`,
    close_called: boolean,
    sockets_field: {int64: string},
    parent: &Channel,
    trace_field: &ChannelTrace,
    trace_ref_count: int32,
    export channel_metrics: ChannelMetrics `json:"ChannelMetrics" xml:"ChannelMetrics,xdefault"`,
}

export function (sc: &SubChannel).string() -> string {
    return fmt::sprintf("%s SubChannel #%d", sc.parent, sc.id)
}

function (sc: &SubChannel).id_1() -> int64 {
    return sc.id
}

// Sockets returns a copy of the sockets map associated with the SubChannel.
export function (sc: &SubChannel).sockets() -> {int64: string} {
    db.mu.r_lock()
    defer db.mu.r_unlock()
    return copy_map(sc.sockets_field)
}

// Trace returns a copy of the ChannelTrace associated with the SubChannel.
export function (sc: &SubChannel).trace() -> &ChannelTrace {
    db.mu.r_lock()
    defer db.mu.r_unlock()
    return sc.trace_field.copy()
}

function (mutable sc: &SubChannel).add_child(id: int64, e: Entry) {
    {
        let (v, ok) = try_as<&Socket>(e)
        if ok and (v.socket_type == SOCKET_TYPE_NORMAL) {
            sc.sockets_field[id] = v.ref_name
        } else {
            logger.errorf("cannot add a child (id = %d) of type %T to a subChannel", id, e)
        }
    }
}

function (sc: &SubChannel).delete_child(id: int64) {
    sc.sockets_field.remove(id)
    sc.delete_self_if_ready()
}

function (mutable sc: &SubChannel).trigger_delete() {
    sc.close_called = true
    sc.delete_self_if_ready()
}

function (sc: &SubChannel).get_parent_id() -> int64 {
    return sc.parent.id
}

// deleteSelfFromTree tries to delete the subchannel from the channelz entry relation tree, which
// means deleting the subchannel reference from its parent's child list.
//
// In order for a subchannel to be deleted from the tree, it must meet the criteria that, removal of
// the corresponding grpc object has been invoked, and the subchannel does not have any children left.
//
// The returned boolean value indicates whether the channel has been successfully deleted from tree.
function (sc: &SubChannel).delete_self_from_tree() -> boolean {
    if not sc.close_called or (sc.sockets_field.length() != 0) {
        return false
    }
    sc.parent.delete_child(sc.id)
    return true
}

// deleteSelfFromMap checks whether it is valid to delete the subchannel from the map, which means
// deleting the subchannel from channelz's tracking entirely. Users can no longer use id to query
// the subchannel, and its memory will be garbage collected.
//
// The trace reference count of the subchannel must be 0 in order to be deleted from the map. This is
// specified in the channel tracing gRFC that as long as some other trace has reference to an entity,
// the trace of the referenced entity must not be deleted. In order to release the resource allocated
// by grpc, the reference to the grpc object is reset to a dummy object.
//
// deleteSelfFromMap must be called after deleteSelfFromTree returns true.
//
// It returns a bool to indicate whether the channel can be safely deleted from map.
function (sc: &SubChannel).delete_self_from_map() -> boolean {
    return sc.get_trace_ref_count() == 0
}

// deleteSelfIfReady tries to delete the subchannel itself from the channelz database.
// The delete process includes two steps:
//  1. delete the subchannel from the entry relation tree, i.e. delete the subchannel reference from
//     its parent's child list.
//  2. delete the subchannel from the map, i.e. delete the subchannel entirely from channelz. Lookup
//     by id will return entry not found error.
function (sc: &SubChannel).delete_self_if_ready() {
    if not sc.delete_self_from_tree() {
        return
    }
    if not sc.delete_self_from_map() {
        return
    }
    db.delete_entry(sc.id)
    sc.trace_field.clear()
}

function (sc: &SubChannel).get_channel_trace() -> &ChannelTrace {
    return sc.trace_field
}

function (sc: &SubChannel).incr_trace_ref_count() {
    atomic::add_int32(&sc.trace_ref_count, 1)
}

function (sc: &SubChannel).decr_trace_ref_count() {
    atomic::add_int32(&sc.trace_ref_count, -1)
}

function (sc: &SubChannel).get_trace_ref_count() -> integer {
    let i = atomic::load_int32(&sc.trace_ref_count)
    return (i as integer)
}

function (sc: &SubChannel).get_ref_name() -> string {
    return sc.ref_name
}
