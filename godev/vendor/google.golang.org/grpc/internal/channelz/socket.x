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
import net
import sync.atomic
import "google.golang.org/grpc/credentials"

// SocketMetrics defines the struct that the implementor of Socket interface
// should return from ChannelzMetric().
export struct SocketMetrics {
    export streams_started: atomic::Int64 `json:"StreamsStarted" xml:"StreamsStarted,xdefault"`,
    export streams_succeeded: atomic::Int64 `json:"StreamsSucceeded" xml:"StreamsSucceeded,xdefault"`,
    export streams_failed: atomic::Int64 `json:"StreamsFailed" xml:"StreamsFailed,xdefault"`,
    export messages_sent: atomic::Int64 `json:"MessagesSent" xml:"MessagesSent,xdefault"`,
    export messages_received: atomic::Int64 `json:"MessagesReceived" xml:"MessagesReceived,xdefault"`,
    export keep_alives_sent: atomic::Int64 `json:"KeepAlivesSent" xml:"KeepAlivesSent,xdefault"`,
    export last_local_stream_created_timestamp: atomic::Int64 `json:"LastLocalStreamCreatedTimestamp" xml:"LastLocalStreamCreatedTimestamp,xdefault"`,
    export last_remote_stream_created_timestamp: atomic::Int64 `json:"LastRemoteStreamCreatedTimestamp" xml:"LastRemoteStreamCreatedTimestamp,xdefault"`,
    export last_message_sent_timestamp: atomic::Int64 `json:"LastMessageSentTimestamp" xml:"LastMessageSentTimestamp,xdefault"`,
    export last_message_received_timestamp: atomic::Int64 `json:"LastMessageReceivedTimestamp" xml:"LastMessageReceivedTimestamp,xdefault"`,
}

// EphemeralSocketMetrics are metrics that change rapidly and are tracked
// outside of channelz.
export struct EphemeralSocketMetrics {
    export local_flow_control_window: int64 `json:"LocalFlowControlWindow" xml:"LocalFlowControlWindow,xdefault"`,
    export remote_flow_control_window: int64 `json:"RemoteFlowControlWindow" xml:"RemoteFlowControlWindow,xdefault"`,
}

// SocketType represents the type of socket.
export type SocketType = string

// SocketType can be one of these.
export const SOCKET_TYPE_NORMAL = "NormalSocket"
export const SOCKET_TYPE_LISTEN = "ListenSocket"

// Socket represents a socket within channelz which includes socket
// metrics and data related to socket activity and provides methods
// for managing and interacting with sockets.
export struct Socket {
    export Entity,
    export socket_type: SocketType `json:"SocketType" xml:"SocketType,xdefault"`,
    export id: int64 `json:"ID" xml:"ID,xdefault"`,
    export parent: Entity `json:"Parent" xml:"Parent,xdefault"`,
    cm: &ChannelMap,
    export socket_metrics: SocketMetrics `json:"SocketMetrics" xml:"SocketMetrics,xdefault"`,
    export ephemeral_metrics: () -> &EphemeralSocketMetrics `json:"EphemeralMetrics" xml:"EphemeralMetrics,xdefault"`,
    export ref_name: string `json:"RefName" xml:"RefName,xdefault"`,
    export local_addr: net::Addr `json:"LocalAddr" xml:"LocalAddr,xdefault"`,
    export remote_addr: net::Addr `json:"RemoteAddr" xml:"RemoteAddr,xdefault"`,
    export remote_name: string `json:"RemoteName" xml:"RemoteName,xdefault"`,
    export socket_options: &SocketOptionData `json:"SocketOptions" xml:"SocketOptions,xdefault"`,
    export security: credentials::ChannelzSecurityValue `json:"Security" xml:"Security,xdefault"`,
}

// String returns a string representation of the Socket, including its parent
// entity, socket type, and ID.
export function (ls: &Socket).string() -> string {
    return fmt::sprintf("%s %s #%d", ls.parent, ls.socket_type, ls.id)
}

function (ls: &Socket).id_1() -> int64 {
    return ls.id
}

function (ls: &Socket).add_child(id: int64, e: Entry) {
    logger.errorf("cannot add a child (id = %d) of type %T to a listen socket", id, e)
}

function (ls: &Socket).delete_child(id: int64) {
    logger.errorf("cannot delete a child (id = %d) from a listen socket", id)
}

function (ls: &Socket).trigger_delete() {
    ls.cm.delete_entry(ls.id)
    assert_as<Entry>(ls.parent).delete_child(ls.id)
}

function (ls: &Socket).delete_self_if_ready() {
    logger.errorf("cannot call deleteSelfIfReady on a listen socket")
}

function (ls: &Socket).get_parent_id() -> int64 {
    return ls.parent.id_1()
}
