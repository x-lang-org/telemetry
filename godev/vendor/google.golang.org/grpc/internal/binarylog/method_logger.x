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

module binarylog

import context
import net
import strings
import sync.atomic
import time
import "google.golang.org/grpc/binarylog/grpc_binarylog_v1" as binlogpb
import "google.golang.org/grpc/metadata"
import "google.golang.org/grpc/status"
import "google.golang.org/protobuf/proto"
import "google.golang.org/protobuf/types/known/durationpb"
import "google.golang.org/protobuf/types/known/timestamppb"

struct CallIDGenerator {
    id: uint64,
}

function (g: &CallIDGenerator).next() -> uint64 {
    let id = atomic::add_uint64(&g.id, 1)
    return id
}

// reset is for testing only, and doesn't need to be thread safe.
function (mutable g: &CallIDGenerator).reset() {
    g.id = 0
}

let mutable id_gen: CallIDGenerator

// MethodLogger is the sub-logger for each method.
//
// This is used in the 1.0 release of gcp/observability, and thus must not be
// deleted or changed.
export interface MethodLogger {
    function log(context::Context, LogEntryConfig)
}

// TruncatingMethodLogger is a method logger that truncates headers and messages
// based on configured fields.
export struct TruncatingMethodLogger {
    header_max_len: uint64,
    message_max_len: uint64,
    call_id: uint64,
    id_within_call_gen: &CallIDGenerator,
    sink: Sink,
}

// NewTruncatingMethodLogger returns a new truncating method logger.
//
// This is used in the 1.0 release of gcp/observability, and thus must not be
// deleted or changed.
export function new_truncating_method_logger(h: uint64, m: uint64) -> &TruncatingMethodLogger {
    return &TruncatingMethodLogger { header_max_len: h, message_max_len: m, call_id: id_gen.next(), id_within_call_gen: &CallIDGenerator {}, sink: default_sink }
}

// Build is an internal only method for building the proto message out of the
// input event. It's made public to enable other library to reuse as much logic
// in TruncatingMethodLogger as possible.
export function (ml: &TruncatingMethodLogger).build(c: LogEntryConfig) -> &binlogpb::GrpcLogEntry {
    let mutable m = c.to_proto()
    let timestamp = timestamppb::now()
    m.timestamp = timestamp
    m.call_id = ml.call_id
    m.sequence_id_within_call = ml.id_within_call_gen.next()
    when m.payload is {
        &binlogpb::GrpcLogEntry_ClientHeader as pay => {
            m.payload_truncated = ml.truncate_metadata(pay.client_header.get_metadata())
        }
        &binlogpb::GrpcLogEntry_ServerHeader as pay => {
            m.payload_truncated = ml.truncate_metadata(pay.server_header.get_metadata())
        }
        &binlogpb::GrpcLogEntry_Message as pay => {
            m.payload_truncated = ml.truncate_message(pay.message)
        }
    }
    return m
}

// Log creates a proto binary log entry, and logs it to the sink.
export function (ml: &TruncatingMethodLogger).log(_: context::Context, c: LogEntryConfig) {
    ml.sink.write(ml.build(c))
}

function (ml: &TruncatingMethodLogger).truncate_metadata(mutable md_pb: &binlogpb::Metadata) -> boolean {
    let mutable truncated: boolean = false
    _ = truncated
    if ml.header_max_len == MAX_U_INT {
        return false
    }
    let mutable bytes_limit = ml.header_max_len
    let mutable index: integer = 0
    while index < md_pb.entry.length() {
        let entry = md_pb.entry[index]
        if entry.key == "grpc-trace-bin" {
            index += 1
            continue
        }
        let current_entry_len = (entry.get_key().length() as uint64) + (entry.get_value().length() as uint64)
        if current_entry_len > bytes_limit {
            break
        }
        bytes_limit -= current_entry_len
        index += 1
    }
    truncated = index < md_pb.entry.length()
    md_pb.entry = md_pb.entry[..<index]
    return truncated
}

function (ml: &TruncatingMethodLogger).truncate_message(mutable msg_pb: &binlogpb::Message) -> boolean {
    if ml.message_max_len == MAX_U_INT {
        return false
    }
    if ml.message_max_len >= (msg_pb.data.length() as uint64) {
        return false
    }
    msg_pb.data = msg_pb.data[..<ml.message_max_len]
    return true
}

// LogEntryConfig represents the configuration for binary log entry.
//
// This is used in the 1.0 release of gcp/observability, and thus must not be
// deleted or changed.
export interface LogEntryConfig {
    private function to_proto() -> &binlogpb::GrpcLogEntry
}

// ClientHeader configs the binary log entry to be a ClientHeader entry.
export struct ClientHeader {
    export on_client_side: boolean `json:"OnClientSide" xml:"OnClientSide,xdefault"`,
    export header: metadata::MD `json:"Header" xml:"Header,xdefault"`,
    export method_name: string `json:"MethodName" xml:"MethodName,xdefault"`,
    export authority: string `json:"Authority" xml:"Authority,xdefault"`,
    export timeout: time::Duration `json:"Timeout" xml:"Timeout,xdefault"`,
    export peer_addr: net::Addr `json:"PeerAddr" xml:"PeerAddr,xdefault"`,
}

function (c: &ClientHeader).to_proto() -> &binlogpb::GrpcLogEntry {
    let mutable client_header = &binlogpb::ClientHeader { metadata: md_to_metadata_proto(c.header), method_name: c.method_name, authority: c.authority }
    if c.timeout > 0 {
        client_header.timeout = durationpb::new(c.timeout)
    }
    let mutable ret = &binlogpb::GrpcLogEntry { type: binlogpb::GRPC_LOG_ENTRY_EVENT_TYPE_CLIENT_HEADER, payload: &binlogpb::GrpcLogEntry_ClientHeader { client_header: client_header } }
    if c.on_client_side {
        ret.logger = binlogpb::GRPC_LOG_ENTRY_LOGGER_CLIENT
    } else {
        ret.logger = binlogpb::GRPC_LOG_ENTRY_LOGGER_SERVER
    }
    if c.peer_addr != nil {
        ret.peer = addr_to_proto(c.peer_addr)
    }
    return ret
}

// ServerHeader configs the binary log entry to be a ServerHeader entry.
export struct ServerHeader {
    export on_client_side: boolean `json:"OnClientSide" xml:"OnClientSide,xdefault"`,
    export header: metadata::MD `json:"Header" xml:"Header,xdefault"`,
    export peer_addr: net::Addr `json:"PeerAddr" xml:"PeerAddr,xdefault"`,
}

function (c: &ServerHeader).to_proto() -> &binlogpb::GrpcLogEntry {
    let mutable ret = &binlogpb::GrpcLogEntry { type: binlogpb::GRPC_LOG_ENTRY_EVENT_TYPE_SERVER_HEADER, payload: &binlogpb::GrpcLogEntry_ServerHeader { server_header: &binlogpb::ServerHeader { metadata: md_to_metadata_proto(c.header) } } }
    if c.on_client_side {
        ret.logger = binlogpb::GRPC_LOG_ENTRY_LOGGER_CLIENT
    } else {
        ret.logger = binlogpb::GRPC_LOG_ENTRY_LOGGER_SERVER
    }
    if c.peer_addr != nil {
        ret.peer = addr_to_proto(c.peer_addr)
    }
    return ret
}

// ClientMessage configs the binary log entry to be a ClientMessage entry.
export struct ClientMessage {
    export on_client_side: boolean `json:"OnClientSide" xml:"OnClientSide,xdefault"`,
    export message: any `json:"Message" xml:"Message,xdefault"`,
}

function (c: &ClientMessage).to_proto() -> &binlogpb::GrpcLogEntry {
    let mutable data: [byte] = nil
    let mutable err: Error = nil
    {
        let (m, ok) = try_as<proto::Message>(c.message)
        if ok {
            (data, err) = proto::marshal(m)
            if err != nil {
                grpclog_logger.infof("binarylogging: failed to marshal proto message: %v", err)
            }
        } else {
            {
                let (b, ok_1) = try_as<[byte]>(c.message)
                if ok_1 {
                    data = b
                } else {
                    grpclog_logger.infof("binarylogging: message to log is neither proto.message nor []byte")
                }
            }
        }
    }
    let mutable ret = &binlogpb::GrpcLogEntry { type: binlogpb::GRPC_LOG_ENTRY_EVENT_TYPE_CLIENT_MESSAGE, payload: &binlogpb::GrpcLogEntry_Message { message: &binlogpb::Message { length: (data.length() as uint32), data: data } } }
    if c.on_client_side {
        ret.logger = binlogpb::GRPC_LOG_ENTRY_LOGGER_CLIENT
    } else {
        ret.logger = binlogpb::GRPC_LOG_ENTRY_LOGGER_SERVER
    }
    return ret
}

// ServerMessage configs the binary log entry to be a ServerMessage entry.
export struct ServerMessage {
    export on_client_side: boolean `json:"OnClientSide" xml:"OnClientSide,xdefault"`,
    export message: any `json:"Message" xml:"Message,xdefault"`,
}

function (c: &ServerMessage).to_proto() -> &binlogpb::GrpcLogEntry {
    let mutable data: [byte] = nil
    let mutable err: Error = nil
    {
        let (m, ok) = try_as<proto::Message>(c.message)
        if ok {
            (data, err) = proto::marshal(m)
            if err != nil {
                grpclog_logger.infof("binarylogging: failed to marshal proto message: %v", err)
            }
        } else {
            {
                let (b, ok_1) = try_as<[byte]>(c.message)
                if ok_1 {
                    data = b
                } else {
                    grpclog_logger.infof("binarylogging: message to log is neither proto.message nor []byte")
                }
            }
        }
    }
    let mutable ret = &binlogpb::GrpcLogEntry { type: binlogpb::GRPC_LOG_ENTRY_EVENT_TYPE_SERVER_MESSAGE, payload: &binlogpb::GrpcLogEntry_Message { message: &binlogpb::Message { length: (data.length() as uint32), data: data } } }
    if c.on_client_side {
        ret.logger = binlogpb::GRPC_LOG_ENTRY_LOGGER_CLIENT
    } else {
        ret.logger = binlogpb::GRPC_LOG_ENTRY_LOGGER_SERVER
    }
    return ret
}

// ClientHalfClose configs the binary log entry to be a ClientHalfClose entry.
export struct ClientHalfClose {
    export on_client_side: boolean `json:"OnClientSide" xml:"OnClientSide,xdefault"`,
}

function (c: &ClientHalfClose).to_proto() -> &binlogpb::GrpcLogEntry {
    let mutable ret = &binlogpb::GrpcLogEntry { type: binlogpb::GRPC_LOG_ENTRY_EVENT_TYPE_CLIENT_HALF_CLOSE, payload: nil }
    if c.on_client_side {
        ret.logger = binlogpb::GRPC_LOG_ENTRY_LOGGER_CLIENT
    } else {
        ret.logger = binlogpb::GRPC_LOG_ENTRY_LOGGER_SERVER
    }
    return ret
}

// ServerTrailer configs the binary log entry to be a ServerTrailer entry.
export struct ServerTrailer {
    export on_client_side: boolean `json:"OnClientSide" xml:"OnClientSide,xdefault"`,
    export trailer: metadata::MD `json:"Trailer" xml:"Trailer,xdefault"`,
    export err: Error `json:"Err" xml:"Err,xdefault"`,
    export peer_addr: net::Addr `json:"PeerAddr" xml:"PeerAddr,xdefault"`,
}

function (c: &ServerTrailer).to_proto() -> &binlogpb::GrpcLogEntry {
    let (st, ok) = status::from_error(c.err)
    if not ok {
        grpclog_logger.info("binarylogging: error in trailer is not a status error")
    }
    let mutable details_bytes: [byte] = nil
    let mutable err: Error = nil
    let st_proto = st.proto()
    if (st_proto != nil) and (st_proto.details.length() != 0) {
        (details_bytes, err) = proto::marshal(st_proto)
        if err != nil {
            grpclog_logger.infof("binarylogging: failed to marshal status proto: %v", err)
        }
    }
    let mutable ret = &binlogpb::GrpcLogEntry { type: binlogpb::GRPC_LOG_ENTRY_EVENT_TYPE_SERVER_TRAILER, payload: &binlogpb::GrpcLogEntry_Trailer { trailer: &binlogpb::Trailer { metadata: md_to_metadata_proto(c.trailer), status_code: (st.code() as uint32), status_message: st.message(), status_details: details_bytes } } }
    if c.on_client_side {
        ret.logger = binlogpb::GRPC_LOG_ENTRY_LOGGER_CLIENT
    } else {
        ret.logger = binlogpb::GRPC_LOG_ENTRY_LOGGER_SERVER
    }
    if c.peer_addr != nil {
        ret.peer = addr_to_proto(c.peer_addr)
    }
    return ret
}

// Cancel configs the binary log entry to be a Cancel entry.
export struct Cancel {
    export on_client_side: boolean `json:"OnClientSide" xml:"OnClientSide,xdefault"`,
}

function (c: &Cancel).to_proto() -> &binlogpb::GrpcLogEntry {
    let mutable ret = &binlogpb::GrpcLogEntry { type: binlogpb::GRPC_LOG_ENTRY_EVENT_TYPE_CANCEL, payload: nil }
    if c.on_client_side {
        ret.logger = binlogpb::GRPC_LOG_ENTRY_LOGGER_CLIENT
    } else {
        ret.logger = binlogpb::GRPC_LOG_ENTRY_LOGGER_SERVER
    }
    return ret
}

// metadataKeyOmit returns whether the metadata entry with this key should be
// omitted.
function metadata_key_omit(key: string) -> boolean {
    when key is {
        "lb-token" | ":path" | ":authority" | "content-encoding" | "content-type" | "user-agent" | "te" | "authorization" => {
            return true
        }
        "grpc-trace-bin" => {
            return false
        }
    }
    return strings::has_prefix(key, "grpc-")
}

function md_to_metadata_proto(md: metadata::MD) -> &binlogpb::Metadata {
    let mutable ret = &binlogpb::Metadata {}
    for (k, vv) in md {
        if metadata_key_omit(k) {
            continue
        }
        for v in vv {
            ret.entry = ret.entry.appending(&binlogpb::MetadataEntry { key: k, value: (v as [byte]) })
        }
    }
    return ret
}

function addr_to_proto(addr: net::Addr) -> &binlogpb::Address {
    let mutable ret = &binlogpb::Address {}
    when addr is {
        &net::TCPAddr as a => {
            if a.ip.to4() != nil {
                ret.type = binlogpb::ADDRESS_TYPE_IPV4
            } else if a.ip.to16() != nil {
                ret.type = binlogpb::ADDRESS_TYPE_IPV6
            } else {
                ret.type = binlogpb::ADDRESS_TYPE_UNKNOWN
                break
            }
            ret.address = a.ip.string()
            ret.ip_port = (a.port as uint32)
        }
        &net::UnixAddr as a => {
            ret.type = binlogpb::ADDRESS_TYPE_UNIX
            ret.address = a.string()
        }
        _ => {
            ret.type = binlogpb::ADDRESS_TYPE_UNKNOWN
        }
    }
    return ret
}
