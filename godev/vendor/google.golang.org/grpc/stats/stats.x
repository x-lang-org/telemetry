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

// Package stats is for collecting and reporting various network and RPC stats.
// This package is for monitoring purpose only. All fields are read-only.
// All APIs are experimental.

module stats

import context
import net
import time
import "google.golang.org/grpc/metadata"

// RPCStats contains stats information about RPCs.
export interface RPCStats {
    private function is_rpc_stats()
    function is_client() -> boolean
}

// Begin contains stats for the start of an RPC attempt.
//
//   - Server-side: Triggered after `InHeader`, as headers are processed
//     before the RPC lifecycle begins.
//   - Client-side: The first stats event recorded.
//
// FailFast is only valid if this Begin is from client side.
export struct Begin {
    export client: boolean `json:"Client" xml:"Client,xdefault"`,
    export begin_time: time::Time `json:"BeginTime" xml:"BeginTime,xdefault"`,
    export fail_fast: boolean `json:"FailFast" xml:"FailFast,xdefault"`,
    export is_client_stream: boolean `json:"IsClientStream" xml:"IsClientStream,xdefault"`,
    export is_server_stream: boolean `json:"IsServerStream" xml:"IsServerStream,xdefault"`,
    export is_transparent_retry_attempt: boolean `json:"IsTransparentRetryAttempt" xml:"IsTransparentRetryAttempt,xdefault"`,
}

// IsClient indicates if the stats information is from client side.
export function (s: &Begin).is_client() -> boolean {
    return s.client
}

function (s: &Begin).is_rpc_stats() {
}

// DelayedPickComplete indicates that the RPC is unblocked following a delay in
// selecting a connection for the call.
export struct DelayedPickComplete {
}

// IsClient indicates DelayedPickComplete is available on the client.
export function (self_recv: &DelayedPickComplete).is_client() -> boolean {
    return true
}

function (self_recv: &DelayedPickComplete).is_rpc_stats() {
}

// PickerUpdated indicates that the RPC is unblocked following a delay in
// selecting a connection for the call.
//
// Deprecated: will be removed in a future release; use DelayedPickComplete
// instead.
export alias PickerUpdated = DelayedPickComplete

// InPayload contains stats about an incoming payload.
export struct InPayload {
    export client: boolean `json:"Client" xml:"Client,xdefault"`,
    export payload: any `json:"Payload" xml:"Payload,xdefault"`,
    export length: integer `json:"Length" xml:"Length,xdefault"`,
    export compressed_length: integer `json:"CompressedLength" xml:"CompressedLength,xdefault"`,
    export wire_length: integer `json:"WireLength" xml:"WireLength,xdefault"`,
    export recv_time: time::Time `json:"RecvTime" xml:"RecvTime,xdefault"`,
}

// IsClient indicates if the stats information is from client side.
export function (s: &InPayload).is_client() -> boolean {
    return s.client
}

function (s: &InPayload).is_rpc_stats() {
}

// InHeader contains stats about header reception.
//
// - Server-side: The first stats event after the RPC request is received.
export struct InHeader {
    export client: boolean `json:"Client" xml:"Client,xdefault"`,
    export wire_length: integer `json:"WireLength" xml:"WireLength,xdefault"`,
    export compression: string `json:"Compression" xml:"Compression,xdefault"`,
    export header: metadata::MD `json:"Header" xml:"Header,xdefault"`,
    export full_method: string `json:"FullMethod" xml:"FullMethod,xdefault"`,
    export remote_addr: net::Addr `json:"RemoteAddr" xml:"RemoteAddr,xdefault"`,
    export local_addr: net::Addr `json:"LocalAddr" xml:"LocalAddr,xdefault"`,
}

// IsClient indicates if the stats information is from client side.
export function (s: &InHeader).is_client() -> boolean {
    return s.client
}

function (s: &InHeader).is_rpc_stats() {
}

// InTrailer contains stats about trailer reception.
export struct InTrailer {
    export client: boolean `json:"Client" xml:"Client,xdefault"`,
    export wire_length: integer `json:"WireLength" xml:"WireLength,xdefault"`,
    export trailer: metadata::MD `json:"Trailer" xml:"Trailer,xdefault"`,
}

// IsClient indicates if the stats information is from client side.
export function (s: &InTrailer).is_client() -> boolean {
    return s.client
}

function (s: &InTrailer).is_rpc_stats() {
}

// OutPayload contains stats about an outgoing payload.
export struct OutPayload {
    export client: boolean `json:"Client" xml:"Client,xdefault"`,
    export payload: any `json:"Payload" xml:"Payload,xdefault"`,
    export length: integer `json:"Length" xml:"Length,xdefault"`,
    export compressed_length: integer `json:"CompressedLength" xml:"CompressedLength,xdefault"`,
    export wire_length: integer `json:"WireLength" xml:"WireLength,xdefault"`,
    export sent_time: time::Time `json:"SentTime" xml:"SentTime,xdefault"`,
}

// IsClient indicates if this stats information is from client side.
export function (s: &OutPayload).is_client() -> boolean {
    return s.client
}

function (s: &OutPayload).is_rpc_stats() {
}

// OutHeader contains stats about header transmission.
//
//   - Client-side: Only occurs after 'Begin', as headers are always the first
//     thing sent on a stream.
export struct OutHeader {
    export client: boolean `json:"Client" xml:"Client,xdefault"`,
    export compression: string `json:"Compression" xml:"Compression,xdefault"`,
    export header: metadata::MD `json:"Header" xml:"Header,xdefault"`,
    export authority: string `json:"Authority" xml:"Authority,xdefault"`,
    export full_method: string `json:"FullMethod" xml:"FullMethod,xdefault"`,
    export remote_addr: net::Addr `json:"RemoteAddr" xml:"RemoteAddr,xdefault"`,
    export local_addr: net::Addr `json:"LocalAddr" xml:"LocalAddr,xdefault"`,
}

// IsClient indicates if this stats information is from client side.
export function (s: &OutHeader).is_client() -> boolean {
    return s.client
}

function (s: &OutHeader).is_rpc_stats() {
}

// OutTrailer contains stats about trailer transmission.
export struct OutTrailer {
    export client: boolean `json:"Client" xml:"Client,xdefault"`,
    export wire_length: integer `json:"WireLength" xml:"WireLength,xdefault"`,
    export trailer: metadata::MD `json:"Trailer" xml:"Trailer,xdefault"`,
}

// IsClient indicates if this stats information is from client side.
export function (s: &OutTrailer).is_client() -> boolean {
    return s.client
}

function (s: &OutTrailer).is_rpc_stats() {
}

// End contains stats about RPC completion.
export struct End {
    export client: boolean `json:"Client" xml:"Client,xdefault"`,
    export begin_time: time::Time `json:"BeginTime" xml:"BeginTime,xdefault"`,
    export end_time: time::Time `json:"EndTime" xml:"EndTime,xdefault"`,
    export trailer: metadata::MD `json:"Trailer" xml:"Trailer,xdefault"`,
    export error: Error `json:"Error" xml:"Error,xdefault"`,
}

// IsClient indicates if this is from client side.
export function (s: &End).is_client() -> boolean {
    return s.client
}

function (s: &End).is_rpc_stats() {
}

// ConnStats contains stats information about connections.
export interface ConnStats {
    private function is_conn_stats()
    function is_client() -> boolean
}

// ConnBegin contains stats about connection establishment.
export struct ConnBegin {
    export client: boolean `json:"Client" xml:"Client,xdefault"`,
}

// IsClient indicates if this is from client side.
export function (s: &ConnBegin).is_client() -> boolean {
    return s.client
}

function (s: &ConnBegin).is_conn_stats() {
}

// ConnEnd contains stats about connection termination.
export struct ConnEnd {
    export client: boolean `json:"Client" xml:"Client,xdefault"`,
}

// IsClient indicates if this is from client side.
export function (s: &ConnEnd).is_client() -> boolean {
    return s.client
}

function (s: &ConnEnd).is_conn_stats() {
}

// SetTags attaches stats tagging data to the context, which will be sent in
// the outgoing RPC with the header grpc-tags-bin.  Subsequent calls to
// SetTags will overwrite the values from earlier calls.
//
// Deprecated: set the `grpc-tags-bin` header in the metadata instead.
export function set_tags(ctx: context::Context, b: [byte]) -> context::Context {
    return metadata::append_to_outgoing_context(ctx, "grpc-tags-bin", (b as string))
}

// Tags returns the tags from the context for the inbound RPC.
//
// Deprecated: obtain the `grpc-tags-bin` header from metadata instead.
export function tags(ctx: context::Context) -> [byte] {
    let trace_values = metadata::value_from_incoming_context(ctx, "grpc-tags-bin")
    if trace_values.length() == 0 {
        return nil
    }
    return (trace_values[trace_values.length() - 1] as [byte])
}

// SetTrace attaches stats tagging data to the context, which will be sent in
// the outgoing RPC with the header grpc-trace-bin.  Subsequent calls to
// SetTrace will overwrite the values from earlier calls.
//
// Deprecated: set the `grpc-trace-bin` header in the metadata instead.
export function set_trace(ctx: context::Context, b: [byte]) -> context::Context {
    return metadata::append_to_outgoing_context(ctx, "grpc-trace-bin", (b as string))
}

// Trace returns the trace from the context for the inbound RPC.
//
// Deprecated: obtain the `grpc-trace-bin` header from metadata instead.
export function trace(ctx: context::Context) -> [byte] {
    let trace_values = metadata::value_from_incoming_context(ctx, "grpc-trace-bin")
    if trace_values.length() == 0 {
        return nil
    }
    return (trace_values[trace_values.length() - 1] as [byte])
}
