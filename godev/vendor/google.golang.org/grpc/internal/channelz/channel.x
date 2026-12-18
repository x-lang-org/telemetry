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
import "google.golang.org/grpc/connectivity"

// Channel represents a channel within channelz, which includes metrics and
// internal channelz data, such as channelz id, child list, etc.
export struct Channel {
    export Entity,
    export id: int64 `json:"ID" xml:"ID,xdefault"`,
    export ref_name: string `json:"RefName" xml:"RefName,xdefault"`,
    close_called: boolean,
    nested_chans_field: {int64: string},
    sub_chans_field: {int64: string},
    export parent: &Channel `json:"Parent" xml:"Parent,xdefault"`,
    trace_field: &ChannelTrace,
    trace_ref_count: int32,
    export channel_metrics: ChannelMetrics `json:"ChannelMetrics" xml:"ChannelMetrics,xdefault"`,
}

// Implemented to make Channel implement the Identifier interface used for
// nesting.
function (c: &Channel).channelz_identifier() {
}

// String returns a string representation of the Channel, including its parent
// entity and ID.
export function (c: &Channel).string() -> string {
    if c.parent == nil {
        return fmt::sprintf("Channel #%d", c.id)
    }
    return fmt::sprintf("%s Channel #%d", c.parent, c.id)
}

function (c: &Channel).id_1() -> int64 {
    return c.id
}

// SubChans returns a copy of the map of sub-channels associated with the
// Channel.
export function (c: &Channel).sub_chans() -> {int64: string} {
    db.mu.r_lock()
    defer db.mu.r_unlock()
    return copy_map(c.sub_chans_field)
}

// NestedChans returns a copy of the map of nested channels associated with the
// Channel.
export function (c: &Channel).nested_chans() -> {int64: string} {
    db.mu.r_lock()
    defer db.mu.r_unlock()
    return copy_map(c.nested_chans_field)
}

// Trace returns a copy of the Channel's trace data.
export function (c: &Channel).trace() -> &ChannelTrace {
    db.mu.r_lock()
    defer db.mu.r_unlock()
    return c.trace_field.copy()
}

// ChannelMetrics holds connectivity state, target and call metrics for the
// channel within channelz.
export struct ChannelMetrics {
    export state: (atomic::Pointer<connectivity::State>) `json:"State" xml:"State,xdefault"`,
    export target: (atomic::Pointer<string>) `json:"Target" xml:"Target,xdefault"`,
    export calls_started: atomic::Int64 `json:"CallsStarted" xml:"CallsStarted,xdefault"`,
    export calls_succeeded: atomic::Int64 `json:"CallsSucceeded" xml:"CallsSucceeded,xdefault"`,
    export calls_failed: atomic::Int64 `json:"CallsFailed" xml:"CallsFailed,xdefault"`,
    export last_call_started_timestamp: atomic::Int64 `json:"LastCallStartedTimestamp" xml:"LastCallStartedTimestamp,xdefault"`,
}

// CopyFrom copies the metrics in o to c.  For testing only.
export function (c: &ChannelMetrics).copy_from(o: &ChannelMetrics) {
    c.state.store(o.state.load())
    c.target.store(o.target.load())
    c.calls_started.store(o.calls_started.load())
    c.calls_succeeded.store(o.calls_succeeded.load())
    c.calls_failed.store(o.calls_failed.load())
    c.last_call_started_timestamp.store(o.last_call_started_timestamp.load())
}

// Equal returns true iff the metrics of c are the same as the metrics of o.
// For testing only.
export function (c: &ChannelMetrics).equal(o: any) -> boolean {
    let (oc, ok) = try_as<&ChannelMetrics>(o)
    if not ok {
        return false
    }
    if (c.state.load() == nil) != (oc.state.load() == nil) {
        return false
    }
    if (c.state.load() != nil) and (*c.state.load() != *oc.state.load()) {
        return false
    }
    if (c.target.load() == nil) != (oc.target.load() == nil) {
        return false
    }
    if (c.target.load() != nil) and (*c.target.load() != *oc.target.load()) {
        return false
    }
    return (c.calls_started.load() == oc.calls_started.load()) and (c.calls_failed.load() == oc.calls_failed.load()) and (c.calls_succeeded.load() == oc.calls_succeeded.load()) and (c.last_call_started_timestamp.load() == oc.last_call_started_timestamp.load())
}

function str_from_pointer(s: &string) -> string {
    if s == nil {
        return ""
    }
    return *s
}

// String returns a string representation of the ChannelMetrics, including its
// state, target, and call metrics.
export function (c: &ChannelMetrics).string() -> string {
    return fmt::sprintf("State: %v, Target: %s, CallsStarted: %v, CallsSucceeded: %v, CallsFailed: %v, LastCallStartedTimestamp: %v", c.state.load(), str_from_pointer(c.target.load()), c.calls_started.load(), c.calls_succeeded.load(), c.calls_failed.load(), c.last_call_started_timestamp.load())
}

// NewChannelMetricForTesting creates a new instance of ChannelMetrics with
// specified initial values for testing purposes.
export function new_channel_metric_for_testing(state: connectivity::State, target: string, started: int64, succeeded: int64, failed: int64, timestamp: int64) -> &ChannelMetrics {
    let c = &ChannelMetrics {}
    c.state.store(&state)
    c.target.store(&target)
    c.calls_started.store(started)
    c.calls_succeeded.store(succeeded)
    c.calls_failed.store(failed)
    c.last_call_started_timestamp.store(timestamp)
    return c
}

function (mutable c: &Channel).add_child(id: int64, e: Entry) {
    when e is {
        &SubChannel as v => {
            c.sub_chans_field[id] = v.ref_name
        }
        &Channel as v => {
            c.nested_chans_field[id] = v.ref_name
        }
        _ => {
            logger.errorf("cannot add a child (id = %d) of type %T to a channel", id, e)
        }
    }
}

function (c: &Channel).delete_child(id: int64) {
    c.sub_chans_field.remove(id)
    c.nested_chans_field.remove(id)
    c.delete_self_if_ready()
}

function (mutable c: &Channel).trigger_delete() {
    c.close_called = true
    c.delete_self_if_ready()
}

function (c: &Channel).get_parent_id() -> int64 {
    if c.parent == nil {
        return -1
    }
    return c.parent.id
}

// deleteSelfFromTree tries to delete the channel from the channelz entry relation tree, which means
// deleting the channel reference from its parent's child list.
//
// In order for a channel to be deleted from the tree, it must meet the criteria that, removal of the
// corresponding grpc object has been invoked, and the channel does not have any children left.
//
// The returned boolean value indicates whether the channel has been successfully deleted from tree.
function (c: &Channel).delete_self_from_tree() -> boolean {
    if not c.close_called or ((c.sub_chans_field.length() + c.nested_chans_field.length()) != 0) {
        return false
    }
    if c.parent != nil {
        c.parent.delete_child(c.id)
    }
    return true
}

// deleteSelfFromMap checks whether it is valid to delete the channel from the map, which means
// deleting the channel from channelz's tracking entirely. Users can no longer use id to query the
// channel, and its memory will be garbage collected.
//
// The trace reference count of the channel must be 0 in order to be deleted from the map. This is
// specified in the channel tracing gRFC that as long as some other trace has reference to an entity,
// the trace of the referenced entity must not be deleted. In order to release the resource allocated
// by grpc, the reference to the grpc object is reset to a dummy object.
//
// deleteSelfFromMap must be called after deleteSelfFromTree returns true.
//
// It returns a bool to indicate whether the channel can be safely deleted from map.
function (c: &Channel).delete_self_from_map() -> boolean {
    return c.get_trace_ref_count() == 0
}

// deleteSelfIfReady tries to delete the channel itself from the channelz database.
// The delete process includes two steps:
//  1. delete the channel from the entry relation tree, i.e. delete the channel reference from its
//     parent's child list.
//  2. delete the channel from the map, i.e. delete the channel entirely from channelz. Lookup by id
//     will return entry not found error.
function (c: &Channel).delete_self_if_ready() {
    if not c.delete_self_from_tree() {
        return
    }
    if not c.delete_self_from_map() {
        return
    }
    db.delete_entry(c.id)
    c.trace_field.clear()
}

function (c: &Channel).get_channel_trace() -> &ChannelTrace {
    return c.trace_field
}

function (c: &Channel).incr_trace_ref_count() {
    atomic::add_int32(&c.trace_ref_count, 1)
}

function (c: &Channel).decr_trace_ref_count() {
    atomic::add_int32(&c.trace_ref_count, -1)
}

function (c: &Channel).get_trace_ref_count() -> integer {
    let i = atomic::load_int32(&c.trace_ref_count)
    return (i as integer)
}

function (c: &Channel).get_ref_name() -> string {
    return c.ref_name
}
