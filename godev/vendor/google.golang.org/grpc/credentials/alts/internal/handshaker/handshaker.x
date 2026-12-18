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

// Package handshaker provides ALTS handshaking functionality for GCP.

module handshaker

import context
import errors
import fmt
import io
import net
import time
import "golang.org/x/sync/semaphore"
import "google.golang.org/grpc" as grpc
import "google.golang.org/grpc/codes"
import "google.golang.org/grpc/credentials"
import "google.golang.org/grpc/credentials/alts/internal" as core
import "google.golang.org/grpc/credentials/alts/internal/authinfo"
import "google.golang.org/grpc/credentials/alts/internal/conn"
import "google.golang.org/grpc/credentials/alts/internal/proto/grpc_gcp" as altsgrpc
import "google.golang.org/grpc/credentials/alts/internal/proto/grpc_gcp" as altspb
import "google.golang.org/grpc/internal/envconfig"

// The maximum byte size of receive frames.
const FRAME_LIMIT = 64 * 1024
const REKEY_RECORD_PROTOCOL_NAME = "ALTSRP_GCM_AES128_REKEY"

let hs_protocol = altspb::HANDSHAKE_PROTOCOL_ALTS
let app_protocols = ([string]) { "grpc" }
let record_protocols = ([string]) { REKEY_RECORD_PROTOCOL_NAME }
let key_length = ({string: integer}) { REKEY_RECORD_PROTOCOL_NAME: 44 }
let alts_record_funcs = ({string: conn::ALTSRecordFunc}) { REKEY_RECORD_PROTOCOL_NAME: function(s: core::Side, key_data: [byte]) -> (conn::ALTSRecordCrypto, Error) {
    return conn::new_aes128_gcm_rekey(s, key_data)
} }
// control number of concurrent created (but not closed) handshakes.
let mutable client_handshakes = semaphore::new_weighted((envconfig::alts_max_concurrent_handshakes as int64))
let mutable server_handshakes = semaphore::new_weighted((envconfig::alts_max_concurrent_handshakes as int64))
// errOutOfBound occurs when the handshake service returns a consumed
// bytes value larger than the buffer that was passed to it originally.
let err_out_of_bound = errors::new("handshaker service consumed bytes value is out-of-bound")

function init() {
    for (protocol, f) in alts_record_funcs {
        {
            let err = conn::register_protocol(protocol, f)
            if err != nil {
                panic(err)
            }
        }
    }
}

// ClientHandshakerOptions contains the client handshaker options that can
// provided by the caller.
export struct ClientHandshakerOptions {
    export client_identity: &altspb::Identity `json:"ClientIdentity" xml:"ClientIdentity,xdefault"`,
    export target_name: string `json:"TargetName" xml:"TargetName,xdefault"`,
    export target_service_accounts: [string] `json:"TargetServiceAccounts" xml:"TargetServiceAccounts,xdefault"`,
    export rpc_versions: &altspb::RpcProtocolVersions `json:"RPCVersions" xml:"RPCVersions,xdefault"`,
    export bound_access_token: string `json:"BoundAccessToken" xml:"BoundAccessToken,xdefault"`,
}

// ServerHandshakerOptions contains the server handshaker options that can
// provided by the caller.
export struct ServerHandshakerOptions {
    export rpc_versions: &altspb::RpcProtocolVersions `json:"RPCVersions" xml:"RPCVersions,xdefault"`,
}

// DefaultClientHandshakerOptions returns the default client handshaker options.
export function default_client_handshaker_options() -> &ClientHandshakerOptions {
    return &ClientHandshakerOptions {}
}

// DefaultServerHandshakerOptions returns the default client handshaker options.
export function default_server_handshaker_options() -> &ServerHandshakerOptions {
    return &ServerHandshakerOptions {}
}

// altsHandshaker is used to complete an ALTS handshake between client and
// server. This handshaker talks to the ALTS handshaker service in the metadata
// server.
struct AltsHandshaker {
    stream: altsgrpc::HandshakerService_DoHandshakeClient,
    conn: net::Conn,
    client_conn: &grpc::ClientConn,
    client_opts: &ClientHandshakerOptions,
    server_opts: &ServerHandshakerOptions,
    side: core::Side,
}

// NewClientHandshaker creates a core.Handshaker that performs a client-side
// ALTS handshake by acting as a proxy between the peer and the ALTS handshaker
// service in the metadata server.
export function new_client_handshaker(_: context::Context, conn_1: &grpc::ClientConn, c: net::Conn, opts: &ClientHandshakerOptions) -> (core::Handshaker, Error) {
    return (&AltsHandshaker { stream: nil, conn: c, client_conn: conn_1, client_opts: opts, side: core::CLIENT_SIDE }, nil)
}

// NewServerHandshaker creates a core.Handshaker that performs a server-side
// ALTS handshake by acting as a proxy between the peer and the ALTS handshaker
// service in the metadata server.
export function new_server_handshaker(_: context::Context, conn_1: &grpc::ClientConn, c: net::Conn, opts: &ServerHandshakerOptions) -> (core::Handshaker, Error) {
    return (&AltsHandshaker { stream: nil, conn: c, client_conn: conn_1, server_opts: opts, side: core::SERVER_SIDE }, nil)
}

// ClientHandshake starts and completes a client ALTS handshake for GCP. Once
// done, ClientHandshake returns a secure connection.
export function (mutable h: &AltsHandshaker).client_handshake(ctx: context::Context) -> (net::Conn, credentials::AuthInfo, Error) {
    {
        let err = client_handshakes.acquire(ctx, 1)
        if err != nil {
            return (nil, nil, err)
        }
    }
    defer client_handshakes.release(1)
    if h.side != core::CLIENT_SIDE {
        return (nil, nil, errors::new("only handshakers created using NewClientHandshaker can perform a client handshaker"))
    }
    if h.stream == nil {
        let (stream, err_1) = altsgrpc::new_handshaker_service_client(h.client_conn).do_handshake(ctx)
        if err_1 != nil {
            return (nil, nil, fmt::errorf("failed to establish stream to ALTS handshaker service: %v", err_1))
        }
        h.stream = stream
    }
    let mutable target_identities = ([&altspb::Identity])::with_capacity(h.client_opts.target_service_accounts.length())
    for account in h.client_opts.target_service_accounts {
        target_identities = target_identities.appending(&altspb::Identity { identity_oneof: &altspb::Identity_ServiceAccount { service_account: account } })
    }
    let req = &altspb::HandshakerReq { req_oneof: &altspb::HandshakerReq_ClientStart { client_start: &altspb::StartClientHandshakeReq { handshake_security_protocol: hs_protocol, application_protocols: app_protocols, record_protocols: record_protocols, target_identities: target_identities, local_identity: h.client_opts.client_identity, target_name: h.client_opts.target_name, rpc_versions: h.client_opts.rpc_versions } } }
    if h.client_opts.bound_access_token != "" {
        req.get_client_start().access_token = h.client_opts.bound_access_token
    }
    let (conn_1, result, err_2) = h.do_handshake(req)
    if err_2 != nil {
        return (nil, nil, err_2)
    }
    let auth_info = authinfo::new(result)
    return (conn_1, auth_info, nil)
}

// ServerHandshake starts and completes a server ALTS handshake for GCP. Once
// done, ServerHandshake returns a secure connection.
export function (mutable h: &AltsHandshaker).server_handshake(ctx: context::Context) -> (net::Conn, credentials::AuthInfo, Error) {
    {
        let mutable err = server_handshakes.acquire(ctx, 1)
        if err != nil {
            return (nil, nil, err)
        }
    }
    defer server_handshakes.release(1)
    if h.side != core::SERVER_SIDE {
        return (nil, nil, errors::new("only handshakers created using NewServerHandshaker can perform a server handshaker"))
    }
    if h.stream == nil {
        let (stream, mutable err_1) = altsgrpc::new_handshaker_service_client(h.client_conn).do_handshake(ctx)
        if err_1 != nil {
            return (nil, nil, fmt::errorf("failed to establish stream to ALTS handshaker service: %v", err_1))
        }
        h.stream = stream
    }
    let p = ([byte])::with_length(FRAME_LIMIT)
    let (n, mutable err_2) = h.conn.read(p)
    if err_2 != nil {
        return (nil, nil, err_2)
    }
    let mutable params = ({int32: &altspb::ServerHandshakeParameters})::new()
    params[(altspb::HANDSHAKE_PROTOCOL_ALTS as int32)] = &altspb::ServerHandshakeParameters { record_protocols: record_protocols }
    let req = &altspb::HandshakerReq { req_oneof: &altspb::HandshakerReq_ServerStart { server_start: &altspb::StartServerHandshakeReq { application_protocols: app_protocols, handshake_parameters: params, in_bytes: p[..<n], rpc_versions: h.server_opts.rpc_versions } } }
    let (conn_1, result, _tmp) = h.do_handshake(req)
    err_2 = _tmp
    if err_2 != nil {
        return (nil, nil, err_2)
    }
    let auth_info = authinfo::new(result)
    return (conn_1, auth_info, nil)
}

function (h: &AltsHandshaker).do_handshake(req: &altspb::HandshakerReq) -> (net::Conn, &altspb::HandshakerResult, Error) {
    let (resp, mutable err) = h.access_handshaker_service(req)
    if err != nil {
        return (nil, nil, err)
    }
    if resp.get_status() != nil {
        {
            let (got, want) = (resp.get_status().code, (codes::OK as uint32))
            if got != want {
                return (nil, nil, fmt::errorf("%v", resp.get_status().details))
            }
        }
    }
    let mutable extra: [byte] = nil
    if req.get_server_start() != nil {
        if resp.get_bytes_consumed() > (req.get_server_start().get_in_bytes().length() as uint32) {
            return (nil, nil, err_out_of_bound)
        }
        extra = req.get_server_start().get_in_bytes()[resp.get_bytes_consumed()..]
    }
    let (result, _tmp, _tmp_1) = h.process_until_done(resp, extra)
    extra = _tmp
    err = _tmp_1
    if err != nil {
        return (nil, nil, err)
    }
    let (key_len, ok) = key_length[result.record_protocol]
    if not ok {
        return (nil, nil, fmt::errorf("unknown resulted record protocol %v", result.record_protocol))
    }
    let mutable max_frame_size = (envconfig::alts_max_frame_size as integer)
    {
        let peer_max = (result.get_max_frame_size() as integer)
        if peer_max > 0 {
            max_frame_size = min(peer_max, max_frame_size)
        }
    }
    let (sc, _tmp_2) = conn::new_conn_with_max_frame_size(h.conn, h.side, result.get_record_protocol(), result.key_data[..<key_len], extra, max_frame_size)
    err = _tmp_2
    if err != nil {
        return (nil, nil, err)
    }
    return (sc, result, nil)
}

function (h: &AltsHandshaker).access_handshaker_service(req: &altspb::HandshakerReq) -> (&altspb::HandshakerResp, Error) {
    {
        let err = h.stream.send(req)
        if err != nil {
            return (nil, fmt::errorf("failed to send ALTS handshaker request: %w", err))
        }
    }
    let (resp, err_1) = h.stream.recv()
    if err_1 != nil {
        return (nil, fmt::errorf("failed to receive ALTS handshaker response: %w", err_1))
    }
    return (resp, nil)
}

// processUntilDone processes the handshake until the handshaker service returns
// the results. Handshaker service takes care of frame parsing, so we read
// whatever received from the network and send it to the handshaker service.
function (h: &AltsHandshaker).process_until_done(mutable resp: &altspb::HandshakerResp, mutable extra: [byte]) -> (&altspb::HandshakerResult, [byte], Error) {
    let mutable last_write_time: time::Time = time::Time {}
    let buf = ([byte])::with_length(FRAME_LIMIT)
    loop {
        if resp.out_frames.length() > 0 {
            last_write_time = time::now()
            {
                let (_, mutable err) = h.conn.write(resp.out_frames)
                if err != nil {
                    return (nil, nil, err)
                }
            }
        }
        if resp.result != nil {
            return (resp.result, extra, nil)
        }
        let (n, mutable err_1) = h.conn.read(buf)
        if (err_1 != nil) and (err_1 != io::eof) {
            return (nil, nil, err_1)
        }
        if (resp.out_frames.length() == 0) and (n == 0) {
            return (nil, nil, core::peer_not_responding_error)
        }
        let p = extra.extend(buf[..<n])
        let time_elapsed = time::since(last_write_time)
        let time_elapsed_ms = (time_elapsed.milliseconds() as uint32)
        (resp, err_1) = h.access_handshaker_service(&altspb::HandshakerReq { req_oneof: &altspb::HandshakerReq_Next { next: &altspb::NextHandshakeMessageReq { in_bytes: p, network_latency_ms: time_elapsed_ms } } })
        if err_1 != nil {
            return (nil, nil, err_1)
        }
        if resp.get_bytes_consumed() > (p.length() as uint32) {
            return (nil, nil, err_out_of_bound)
        }
        extra = p[resp.get_bytes_consumed()..]
    }
}

// Close terminates the Handshaker. It should be called when the caller obtains
// the secure connection.
export function (h: &AltsHandshaker).close() {
    if h.stream != nil {
        h.stream.close_send()
    }
}

// ResetConcurrentHandshakeSemaphoreForTesting resets the handshake semaphores
// to allow numberOfAllowedHandshakes concurrent handshakes each.
export function reset_concurrent_handshake_semaphore_for_testing(number_of_allowed_handshakes: int64) {
    client_handshakes = semaphore::new_weighted(number_of_allowed_handshakes)
    server_handshakes = semaphore::new_weighted(number_of_allowed_handshakes)
}
