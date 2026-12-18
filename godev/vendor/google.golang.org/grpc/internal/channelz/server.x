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

// Server is the channelz representation of a server.
export struct Server {
    export Entity,
    export id: int64 `json:"ID" xml:"ID,xdefault"`,
    export ref_name: string `json:"RefName" xml:"RefName,xdefault"`,
    export server_metrics: ServerMetrics `json:"ServerMetrics" xml:"ServerMetrics,xdefault"`,
    close_called: boolean,
    sockets: {int64: string},
    listen_sockets_field: {int64: string},
    cm: &ChannelMap,
}

// ServerMetrics defines a struct containing metrics for servers.
export struct ServerMetrics {
    export calls_started: atomic::Int64 `json:"CallsStarted" xml:"CallsStarted,xdefault"`,
    export calls_succeeded: atomic::Int64 `json:"CallsSucceeded" xml:"CallsSucceeded,xdefault"`,
    export calls_failed: atomic::Int64 `json:"CallsFailed" xml:"CallsFailed,xdefault"`,
    export last_call_started_timestamp: atomic::Int64 `json:"LastCallStartedTimestamp" xml:"LastCallStartedTimestamp,xdefault"`,
}

// NewServerMetricsForTesting returns an initialized ServerMetrics.
export function new_server_metrics_for_testing(started: int64, succeeded: int64, failed: int64, timestamp: int64) -> &ServerMetrics {
    let sm = &ServerMetrics {}
    sm.calls_started.store(started)
    sm.calls_succeeded.store(succeeded)
    sm.calls_failed.store(failed)
    sm.last_call_started_timestamp.store(timestamp)
    return sm
}

// CopyFrom copies the metrics data from the provided ServerMetrics
// instance into the current instance.
export function (sm: &ServerMetrics).copy_from(o: &ServerMetrics) {
    sm.calls_started.store(o.calls_started.load())
    sm.calls_succeeded.store(o.calls_succeeded.load())
    sm.calls_failed.store(o.calls_failed.load())
    sm.last_call_started_timestamp.store(o.last_call_started_timestamp.load())
}

// ListenSockets returns the listening sockets for s.
export function (s: &Server).listen_sockets() -> {int64: string} {
    db.mu.r_lock()
    defer db.mu.r_unlock()
    return copy_map(s.listen_sockets_field)
}

// String returns a printable description of s.
export function (s: &Server).string() -> string {
    return fmt::sprintf("Server #%d", s.id)
}

function (s: &Server).id_1() -> int64 {
    return s.id
}

function (mutable s: &Server).add_child(id: int64, e: Entry) {
    when e is {
        &Socket as v => {
            when v.socket_type is {
                SOCKET_TYPE_NORMAL => {
                    s.sockets[id] = v.ref_name
                }
                SOCKET_TYPE_LISTEN => {
                    s.listen_sockets_field[id] = v.ref_name
                }
            }
        }
        _ => {
            logger.errorf("cannot add a child (id = %d) of type %T to a server", id, e)
        }
    }
}

function (s: &Server).delete_child(id: int64) {
    s.sockets.remove(id)
    s.listen_sockets_field.remove(id)
    s.delete_self_if_ready()
}

function (mutable s: &Server).trigger_delete() {
    s.close_called = true
    s.delete_self_if_ready()
}

function (s: &Server).delete_self_if_ready() {
    if not s.close_called or ((s.sockets.length() + s.listen_sockets_field.length()) != 0) {
        return
    }
    s.cm.delete_entry(s.id)
}

function (s: &Server).get_parent_id() -> int64 {
    return 0
}
