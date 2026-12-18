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

module channelz

import fmt
import sync
import sync.atomic
import time
import "google.golang.org/grpc/grpclog"

const DEFAULT_MAX_TRACE_ENTRY: int32 = 30

let mutable max_trace_entry = DEFAULT_MAX_TRACE_ENTRY

// SetMaxTraceEntry sets maximum number of trace entries per entity (i.e.
// channel/subchannel).  Setting it to 0 will disable channel tracing.
export function set_max_trace_entry(i: int32) {
    atomic::store_int32(&max_trace_entry, i)
}

// ResetMaxTraceEntryToDefault resets the maximum number of trace entries per
// entity to default.
export function reset_max_trace_entry_to_default() {
    atomic::store_int32(&max_trace_entry, DEFAULT_MAX_TRACE_ENTRY)
}

function get_max_trace_entry() -> integer {
    let i = atomic::load_int32(&max_trace_entry)
    return (i as integer)
}

// traceEvent is an internal representation of a single trace event
struct TraceEvent_1 {
    export desc: string `json:"Desc" xml:"Desc,xdefault"`,
    export severity: Severity `json:"Severity" xml:"Severity,xdefault"`,
    export timestamp: time::Time `json:"Timestamp" xml:"Timestamp,xdefault"`,
    export ref_id: int64 `json:"RefID" xml:"RefID,xdefault"`,
    export ref_name: string `json:"RefName" xml:"RefName,xdefault"`,
    export ref_type: RefChannelType `json:"RefType" xml:"RefType,xdefault"`,
}

// TraceEvent is what the caller of AddTraceEvent should provide to describe the
// event to be added to the channel trace.
//
// The Parent field is optional. It is used for an event that will be recorded
// in the entity's parent trace.
export struct TraceEvent {
    export desc: string `json:"Desc" xml:"Desc,xdefault"`,
    export severity: Severity `json:"Severity" xml:"Severity,xdefault"`,
    export parent: &TraceEvent `json:"Parent" xml:"Parent,xdefault"`,
}

// ChannelTrace provides tracing information for a channel.
// It tracks various events and metadata related to the channel's lifecycle
// and operations.
export struct ChannelTrace {
    cm: &ChannelMap,
    clear_called: boolean,
    export creation_time: time::Time `json:"CreationTime" xml:"CreationTime,xdefault"`,
    export event_num: int64 `json:"EventNum" xml:"EventNum,xdefault"`,
    mu: sync::Mutex,
    export events: [&TraceEvent_1] `json:"Events" xml:"Events,xdefault"`,
}

function (c: &ChannelTrace).copy() -> &ChannelTrace {
    return &ChannelTrace { creation_time: c.creation_time, event_num: c.event_num, events: (nil as ([&TraceEvent_1])).extend(c.events) }
}

function (mutable c: &ChannelTrace).append(mutable e: &TraceEvent_1) {
    c.mu.lock()
    if c.events.length() == get_max_trace_entry() {
        let del = c.events[0]
        c.events = c.events[1..]
        if del.ref_id != 0 {
            concurrently { function() {
                c.cm.mu.lock()
                c.cm.decr_trace_ref_count(del.ref_id)
                c.cm.mu.unlock()
            }() }
        }
    }
    e.timestamp = time::now()
    c.events = c.events.appending(e)
    c.event_num += 1
    c.mu.unlock()
}

function (mutable c: &ChannelTrace).clear() {
    if c.clear_called {
        return
    }
    c.clear_called = true
    c.mu.lock()
    for e in c.events {
        if e.ref_id != 0 {
            c.cm.decr_trace_ref_count(e.ref_id)
        }
    }
    c.mu.unlock()
}

// Severity is the severity level of a trace event.
// The canonical enumeration of all valid values is here:
// https://github.com/grpc/grpc-proto/blob/9b13d199cc0d4703c7ea26c9c330ba695866eb23/grpc/channelz/v1/channelz.proto#L126.
export type Severity = integer

// CtUnknown indicates unknown severity of a trace event.
export const CT_UNKNOWN: Severity = 0
// CtInfo indicates info level severity of a trace event.
export const CT_INFO: Severity = 1
// CtWarning indicates warning level severity of a trace event.
export const CT_WARNING: Severity = 2
// CtError indicates error level severity of a trace event.
export const CT_ERROR: Severity = 3

// RefChannelType is the type of the entity being referenced in a trace event.
export type RefChannelType = integer

// RefUnknown indicates an unknown entity type, the zero value for this type.
export const REF_UNKNOWN: RefChannelType = 0
// RefChannel indicates the referenced entity is a Channel.
export const REF_CHANNEL: RefChannelType = 1
// RefSubChannel indicates the referenced entity is a SubChannel.
export const REF_SUB_CHANNEL: RefChannelType = 2
// RefServer indicates the referenced entity is a Server.
export const REF_SERVER: RefChannelType = 3
// RefListenSocket indicates the referenced entity is a ListenSocket.
export const REF_LISTEN_SOCKET: RefChannelType = 4
// RefNormalSocket indicates the referenced entity is a NormalSocket.
export const REF_NORMAL_SOCKET: RefChannelType = 5

let ref_channel_type_to_string = ({RefChannelType: string}) { REF_UNKNOWN: "Unknown", REF_CHANNEL: "Channel", REF_SUB_CHANNEL: "SubChannel", REF_SERVER: "Server", REF_LISTEN_SOCKET: "ListenSocket", REF_NORMAL_SOCKET: "NormalSocket" }

// String returns a string representation of the RefChannelType
export function (r: RefChannelType).string() -> string {
    return ref_channel_type_to_string[r]
}

// AddTraceEvent adds trace related to the entity with specified id, using the
// provided TraceEventDesc.
//
// If channelz is not turned ON, this will simply log the event descriptions.
export function add_trace_event(l: grpclog::DepthLoggerV2, e: Entity, depth: integer, desc: &TraceEvent) {
    let d = fmt::sprintf("[%s] %s", e, desc.desc)
    when desc.severity is {
        CT_UNKNOWN | CT_INFO => {
            l.info_depth(depth + 1, d)
        }
        CT_WARNING => {
            l.warning_depth(depth + 1, d)
        }
        CT_ERROR => {
            l.error_depth(depth + 1, d)
        }
    }
    if get_max_trace_entry() == 0 {
        return
    }
    if is_on() {
        db.trace_event(e.id_1(), desc)
    }
}
