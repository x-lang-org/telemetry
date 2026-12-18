/*
 *
 * Copyright 2021 Google LLC
 *
 * Licensed under the Apache License, Version 2.0 (the "License");
 * you may not use this file except in compliance with the License.
 * You may obtain a copy of the License at
 *
 *     https://www.apache.org/licenses/LICENSE-2.0
 *
 * Unless required by applicable law or agreed to in writing, software
 * distributed under the License is distributed on an "AS IS" BASIS,
 * WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
 * See the License for the specific language governing permissions and
 * limitations under the License.
 *
 */

// Package handshaker communicates with the S2A handshaker service.

module handshaker

import context
import errors
import fmt
import io
import net
import sync
import "github.com/google/s2a-go/internal/authinfo"
import "github.com/google/s2a-go/internal/proto/common_go_proto" as commonpb
import "github.com/google/s2a-go/internal/proto/s2a_go_proto" as s2apb
import "github.com/google/s2a-go/internal/record"
import "github.com/google/s2a-go/internal/tokenmanager"
import "google.golang.org/grpc" as grpc
import "google.golang.org/grpc/codes"
import "google.golang.org/grpc/credentials"
import "google.golang.org/grpc/grpclog"

// appProtocol contains the application protocol accepted by the handshaker.
let app_protocol = "grpc"
// frameLimit is the maximum size of a frame in bytes.
let frame_limit = 1024 * 64
// peerNotRespondingError is the error thrown when the peer doesn't respond.
let err_peer_not_responding = errors::new("peer is not responding and re-connection should be attempted")

// Handshaker defines a handshaker interface.
export interface Handshaker {
    function client_handshake(ctx: context::Context) -> (net::Conn, credentials::AuthInfo, Error)
    function server_handshake(ctx: context::Context) -> (net::Conn, credentials::AuthInfo, Error)
    function close() -> Error
}

// ClientHandshakerOptions contains the options needed to configure the S2A
// handshaker service on the client-side.
export struct ClientHandshakerOptions {
    export min_tls_version: commonpb::TLSVersion `json:"MinTLSVersion" xml:"MinTLSVersion,xdefault"`,
    export max_tls_version: commonpb::TLSVersion `json:"MaxTLSVersion" xml:"MaxTLSVersion,xdefault"`,
    export tls_ciphersuites: [commonpb::Ciphersuite] `json:"TLSCiphersuites" xml:"TLSCiphersuites,xdefault"`,
    export target_identities: [&commonpb::Identity] `json:"TargetIdentities" xml:"TargetIdentities,xdefault"`,
    export local_identity: &commonpb::Identity `json:"LocalIdentity" xml:"LocalIdentity,xdefault"`,
    export target_name: string `json:"TargetName" xml:"TargetName,xdefault"`,
    export ensure_process_session_tickets: &sync::WaitGroup `json:"EnsureProcessSessionTickets" xml:"EnsureProcessSessionTickets,xdefault"`,
}

// ServerHandshakerOptions contains the options needed to configure the S2A
// handshaker service on the server-side.
export struct ServerHandshakerOptions {
    export min_tls_version: commonpb::TLSVersion `json:"MinTLSVersion" xml:"MinTLSVersion,xdefault"`,
    export max_tls_version: commonpb::TLSVersion `json:"MaxTLSVersion" xml:"MaxTLSVersion,xdefault"`,
    export tls_ciphersuites: [commonpb::Ciphersuite] `json:"TLSCiphersuites" xml:"TLSCiphersuites,xdefault"`,
    export local_identities: [&commonpb::Identity] `json:"LocalIdentities" xml:"LocalIdentities,xdefault"`,
}

// s2aHandshaker performs a TLS handshake using the S2A handshaker service.
struct S2aHandshaker {
    stream: s2apb::S2AService_SetUpSessionClient,
    conn: net::Conn,
    client_opts: &ClientHandshakerOptions,
    server_opts: &ServerHandshakerOptions,
    is_client: boolean,
    hs_addr: string,
    token_manager: tokenmanager::AccessTokenManager,
    local_identities: [&commonpb::Identity],
}

// NewClientHandshaker creates an s2aHandshaker instance that performs a
// client-side TLS handshake using the S2A handshaker service.
export function new_client_handshaker(ctx: context::Context, conn: &grpc::ClientConn, c: net::Conn, hs_addr: string, opts: &ClientHandshakerOptions) -> (Handshaker, Error) {
    let (stream, mutable err) = s2apb::new_s2_a_service_client(conn).set_up_session(ctx, grpc::wait_for_ready(true))
    if err != nil {
        return (nil, err)
    }
    let (token_manager, _tmp) = tokenmanager::new_single_token_access_token_manager()
    err = _tmp
    if err != nil {
        grpclog::infof("failed to create single token access token manager: %v", err)
    }
    return (new_client_handshaker_1(stream, c, hs_addr, opts, token_manager), nil)
}

function new_client_handshaker_1(stream: s2apb::S2AService_SetUpSessionClient, c: net::Conn, hs_addr: string, opts: &ClientHandshakerOptions, token_manager: tokenmanager::AccessTokenManager) -> &S2aHandshaker {
    let mutable local_identities: [&commonpb::Identity] = nil
    if opts != nil {
        local_identities = ([&commonpb::Identity]) { opts.local_identity }
    }
    return &S2aHandshaker { stream: stream, conn: c, client_opts: opts, is_client: true, hs_addr: hs_addr, token_manager: token_manager, local_identities: local_identities }
}

// NewServerHandshaker creates an s2aHandshaker instance that performs a
// server-side TLS handshake using the S2A handshaker service.
export function new_server_handshaker(ctx: context::Context, conn: &grpc::ClientConn, c: net::Conn, hs_addr: string, opts: &ServerHandshakerOptions) -> (Handshaker, Error) {
    let (stream, mutable err) = s2apb::new_s2_a_service_client(conn).set_up_session(ctx, grpc::wait_for_ready(true))
    if err != nil {
        return (nil, err)
    }
    let (token_manager, _tmp) = tokenmanager::new_single_token_access_token_manager()
    err = _tmp
    if err != nil {
        grpclog::infof("failed to create single token access token manager: %v", err)
    }
    return (new_server_handshaker_1(stream, c, hs_addr, opts, token_manager), nil)
}

function new_server_handshaker_1(stream: s2apb::S2AService_SetUpSessionClient, c: net::Conn, hs_addr: string, opts: &ServerHandshakerOptions, token_manager: tokenmanager::AccessTokenManager) -> &S2aHandshaker {
    let mutable local_identities: [&commonpb::Identity] = nil
    if opts != nil {
        local_identities = opts.local_identities
    }
    return &S2aHandshaker { stream: stream, conn: c, server_opts: opts, is_client: false, hs_addr: hs_addr, token_manager: token_manager, local_identities: local_identities }
}

// ClientHandshake performs a client-side TLS handshake using the S2A handshaker
// service. When complete, returns a TLS connection.
export function (h: &S2aHandshaker).client_handshake(_: context::Context) -> (net::Conn, credentials::AuthInfo, Error) {
    if not h.is_client {
        return (nil, nil, errors::new("only handshakers created using NewClientHandshaker can perform a client-side handshake"))
    }
    let (mutable hostname, _, mutable err) = net::split_host_port(h.client_opts.target_name)
    if err != nil {
        hostname = h.client_opts.target_name
    }
    let req = &s2apb::SessionReq { req_oneof: &s2apb::SessionReq_ClientStart { client_start: &s2apb::ClientSessionStartReq { application_protocols: ([string]) { app_protocol }, min_tls_version: h.client_opts.min_tls_version, max_tls_version: h.client_opts.max_tls_version, tls_ciphersuites: h.client_opts.tls_ciphersuites, target_identities: h.client_opts.target_identities, local_identity: h.client_opts.local_identity, target_name: hostname } }, auth_mechanisms: h.get_auth_mechanisms() }
    let (conn, result, _tmp) = h.set_up_session(req)
    err = _tmp
    if err != nil {
        return (nil, nil, err)
    }
    let (auth_info, _tmp_1) = authinfo::new_s2_a_auth_info(result)
    err = _tmp_1
    if err != nil {
        return (nil, nil, err)
    }
    return (conn, auth_info, nil)
}

// ServerHandshake performs a server-side TLS handshake using the S2A handshaker
// service. When complete, returns a TLS connection.
export function (h: &S2aHandshaker).server_handshake(_: context::Context) -> (net::Conn, credentials::AuthInfo, Error) {
    if h.is_client {
        return (nil, nil, errors::new("only handshakers created using NewServerHandshaker can perform a server-side handshake"))
    }
    let p = ([byte])::with_length(frame_limit)
    let (n, mutable err) = h.conn.read(p)
    if err != nil {
        return (nil, nil, err)
    }
    let req = &s2apb::SessionReq { req_oneof: &s2apb::SessionReq_ServerStart { server_start: &s2apb::ServerSessionStartReq { application_protocols: ([string]) { app_protocol }, min_tls_version: h.server_opts.min_tls_version, max_tls_version: h.server_opts.max_tls_version, tls_ciphersuites: h.server_opts.tls_ciphersuites, local_identities: h.server_opts.local_identities, in_bytes: p[..<n] } }, auth_mechanisms: h.get_auth_mechanisms() }
    let (conn, result, _tmp) = h.set_up_session(req)
    err = _tmp
    if err != nil {
        return (nil, nil, err)
    }
    let (auth_info, _tmp_1) = authinfo::new_s2_a_auth_info(result)
    err = _tmp_1
    if err != nil {
        return (nil, nil, err)
    }
    return (conn, auth_info, nil)
}

// setUpSession proxies messages between the peer and the S2A handshaker
// service.
function (h: &S2aHandshaker).set_up_session(req: &s2apb::SessionReq) -> (net::Conn, &s2apb::SessionResult, Error) {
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
            return (nil, nil, errors::new("handshaker service consumed bytes value is out-of-bounds"))
        }
        extra = req.get_server_start().get_in_bytes()[resp.get_bytes_consumed()..]
    }
    let (result, _tmp, _tmp_1) = h.process_until_done(resp, extra)
    extra = _tmp
    err = _tmp_1
    if err != nil {
        return (nil, nil, err)
    }
    if result.get_local_identity() == nil {
        return (nil, nil, errors::new("local identity must be populated in session result"))
    }
    let (new_conn, _tmp_2) = record::new_conn(&record::ConnParameters { net_conn: h.conn, ciphersuite: result.get_state().get_tls_ciphersuite(), tls_version: result.get_state().get_tls_version(), in_traffic_secret: result.get_state().get_in_key(), out_traffic_secret: result.get_state().get_out_key(), unused_buf: extra, in_sequence: result.get_state().get_in_sequence(), out_sequence: result.get_state().get_out_sequence(), hs_addr: h.hs_addr, connection_id: result.get_state().get_connection_id(), local_identity: result.get_local_identity(), ensure_process_session_tickets: h.ensure_process_session_tickets() })
    err = _tmp_2
    if err != nil {
        return (nil, nil, err)
    }
    return (new_conn, result, nil)
}

function (h: &S2aHandshaker).ensure_process_session_tickets() -> &sync::WaitGroup {
    if h.client_opts == nil {
        return nil
    }
    return h.client_opts.ensure_process_session_tickets
}

// accessHandshakerService sends the session request to the S2A handshaker
// service and returns the session response.
function (h: &S2aHandshaker).access_handshaker_service(req: &s2apb::SessionReq) -> (&s2apb::SessionResp, Error) {
    {
        let err = h.stream.send(req)
        if err != nil {
            return (nil, err)
        }
    }
    let (resp, err_1) = h.stream.recv()
    if err_1 != nil {
        return (nil, err_1)
    }
    return (resp, nil)
}

// processUntilDone continues proxying messages between the peer and the S2A
// handshaker service until the handshaker service returns the SessionResult at
// the end of the handshake or an error occurs.
function (mutable h: &S2aHandshaker).process_until_done(mutable resp: &s2apb::SessionResp, mutable unused_bytes: [byte]) -> (&s2apb::SessionResult, [byte], Error) {
    loop {
        if resp.out_frames.length() > 0 {
            {
                let (_, mutable err) = h.conn.write(resp.out_frames)
                if err != nil {
                    return (nil, nil, err)
                }
            }
        }
        if resp.result != nil {
            return (resp.result, unused_bytes, nil)
        }
        let buf = ([byte])::with_length(frame_limit)
        let (n, mutable err_1) = h.conn.read(buf)
        if (err_1 != nil) and (err_1 != io::eof) {
            return (nil, nil, err_1)
        }
        if (resp.out_frames.length() == 0) and (n == 0) {
            return (nil, nil, err_peer_not_responding)
        }
        let p = unused_bytes.extend(buf[..<n])
        (resp, err_1) = h.access_handshaker_service(&s2apb::SessionReq { req_oneof: &s2apb::SessionReq_Next { next: &s2apb::SessionNextReq { in_bytes: p } }, auth_mechanisms: h.get_auth_mechanisms() })
        if err_1 != nil {
            return (nil, nil, err_1)
        }
        if resp.get_local_identity() != nil {
            h.local_identities = ([&commonpb::Identity]) { resp.get_local_identity() }
        }
        if resp.get_bytes_consumed() > (p.length() as uint32) {
            return (nil, nil, errors::new("handshaker service consumed bytes value is out-of-bounds"))
        }
        unused_bytes = p[resp.get_bytes_consumed()..]
    }
}

// Close shuts down the handshaker and the stream to the S2A handshaker service
// when the handshake is complete. It should be called when the caller obtains
// the secure connection at the end of the handshake.
export function (h: &S2aHandshaker).close() -> Error {
    return h.stream.close_send()
}

function (h: &S2aHandshaker).get_auth_mechanisms() -> [&s2apb::AuthenticationMechanism] {
    if h.token_manager == nil {
        return nil
    }
    if h.local_identities.length() == 0 {
        let (token, err) = h.token_manager.default_token()
        if err != nil {
            grpclog::infof("unable to get token for empty local identity: %v", err)
            return nil
        }
        return ([&s2apb::AuthenticationMechanism]) { &s2apb::AuthenticationMechanism { mechanism_oneof: &s2apb::AuthenticationMechanism_Token { token: token } } }
    }
    let mutable auth_mechanisms: [&s2apb::AuthenticationMechanism] = nil
    for local_identity in h.local_identities {
        let (token_1, err_1) = h.token_manager.token(local_identity)
        if err_1 != nil {
            grpclog::infof("unable to get token for local identity %v: %v", local_identity, err_1)
            continue
        }
        let auth_mechanism = &s2apb::AuthenticationMechanism { identity: local_identity, mechanism_oneof: &s2apb::AuthenticationMechanism_Token { token: token_1 } }
        auth_mechanisms = auth_mechanisms.appending(auth_mechanism)
    }
    return auth_mechanisms
}
