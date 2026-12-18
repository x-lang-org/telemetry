/*
 *
 * Copyright 2022 Google LLC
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

// Package v2 provides the S2Av2 transport credentials used by a gRPC
// application.

module v2

import context
import crypto.tls
import errors
import net
import os
import time
import "github.com/golang/protobuf/proto"
import "github.com/google/s2a-go/fallback"
import "github.com/google/s2a-go/internal/handshaker/service"
import "github.com/google/s2a-go/internal/tokenmanager"
import "github.com/google/s2a-go/internal/v2/tlsconfigstore"
import "github.com/google/s2a-go/retry"
import "github.com/google/s2a-go/stream"
import "google.golang.org/grpc"
import "google.golang.org/grpc/credentials"
import "google.golang.org/grpc/grpclog"
import "github.com/google/s2a-go/internal/proto/common_go_proto" as commonpbv1
import "github.com/google/s2a-go/internal/proto/v2/s2a_go_proto" as s2av2pb

const S2A_SECURITY_PROTOCOL = "tls"
const DEFAULT_S2_A_TIMEOUT = 6 * time::SECOND

// An environment variable, which sets the timeout enforced on the connection to the S2A service for handshake.
const S2A_TIMEOUT_ENV = "S2A_TIMEOUT"

struct S2av2TransportCreds {
    info_field: &credentials::ProtocolInfo,
    is_client: boolean,
    server_name: string,
    s2av2_address: string,
    transport_creds: credentials::TransportCredentials,
    token_manager: &tokenmanager::AccessTokenManager,
    local_identity: &commonpbv1::Identity,
    local_identities: [&commonpbv1::Identity],
    verification_mode: s2av2pb::ValidatePeerCertificateChainReq_VerificationMode,
    fallback_client_handshake: fallback::ClientHandshake,
    get_s2_a_stream: (ctx: context::Context, s2av2_address: string) -> (stream::S2AStream, Error),
    server_authorization_policy: [byte],
}

// NewClientCreds returns a client-side transport credentials object that uses
// the S2Av2 to establish a secure connection with a server.
export function new_client_creds(s2av2_address: string, transport_creds: credentials::TransportCredentials, local_identity: &commonpbv1::Identity, verification_mode: s2av2pb::ValidatePeerCertificateChainReq_VerificationMode, fallback_client_handshake_func: fallback::ClientHandshake, get_s2_a_stream: (ctx: context::Context, s2av2_address: string) -> (stream::S2AStream, Error), server_authorization_policy: [byte]) -> (credentials::TransportCredentials, Error) {
    let (access_token_manager, err) = tokenmanager::new_single_token_access_token_manager()
    let mutable creds = &S2av2TransportCreds { info_field: &credentials::ProtocolInfo { security_protocol: S2A_SECURITY_PROTOCOL }, is_client: true, server_name: "", s2av2_address: s2av2_address, transport_creds: transport_creds, local_identity: local_identity, verification_mode: verification_mode, fallback_client_handshake: fallback_client_handshake_func, get_s2_a_stream: get_s2_a_stream, server_authorization_policy: server_authorization_policy }
    if err != nil {
        creds.token_manager = nil
    } else {
        creds.token_manager = &access_token_manager
    }
    if grpclog::v(1) {
        grpclog::info("Created client S2Av2 transport credentials.")
    }
    return (creds, nil)
}

// NewServerCreds returns a server-side transport credentials object that uses
// the S2Av2 to establish a secure connection with a client.
export function new_server_creds(s2av2_address: string, transport_creds: credentials::TransportCredentials, local_identities: [&commonpbv1::Identity], verification_mode: s2av2pb::ValidatePeerCertificateChainReq_VerificationMode, get_s2_a_stream: (ctx: context::Context, s2av2_address: string) -> (stream::S2AStream, Error)) -> (credentials::TransportCredentials, Error) {
    let (access_token_manager, err) = tokenmanager::new_single_token_access_token_manager()
    let mutable creds = &S2av2TransportCreds { info_field: &credentials::ProtocolInfo { security_protocol: S2A_SECURITY_PROTOCOL }, is_client: false, s2av2_address: s2av2_address, transport_creds: transport_creds, local_identities: local_identities, verification_mode: verification_mode, get_s2_a_stream: get_s2_a_stream }
    if err != nil {
        creds.token_manager = nil
    } else {
        creds.token_manager = &access_token_manager
    }
    if grpclog::v(1) {
        grpclog::info("Created server S2Av2 transport credentials.")
    }
    return (creds, nil)
}

// ClientHandshake performs a client-side mTLS handshake using the S2Av2.
export function (c: &S2av2TransportCreds).client_handshake(ctx: context::Context, server_authority: string, raw_conn: net::Conn) -> (net::Conn, credentials::AuthInfo, Error) {
    if not c.is_client {
        return (nil, nil, errors::new("client handshake called using server transport credentials"))
    }
    let server_name = remove_server_name_port(server_authority)
    let (timeout_ctx, cancel) = context::with_timeout(ctx, get_s2_a_timeout())
    defer cancel()
    let mutable s2_a_stream: stream::S2AStream = nil
    let mutable err: Error = nil
    retry::run(timeout_ctx, function() -> Error {
        (s2_a_stream, err) = create_stream(timeout_ctx, c.s2av2_address, c.transport_creds, c.get_s2_a_stream)
        return err
    })
    if err != nil {
        grpclog::infof("Failed to connect to S2Av2: %v", err)
        if c.fallback_client_handshake != nil {
            return c.fallback_client_handshake(ctx, server_authority, raw_conn, err)
        }
        return (nil, nil, err)
    }
    defer s2_a_stream.close_send()
    if grpclog::v(1) {
        grpclog::infof("Connected to S2Av2.")
    }
    let mutable config: &tls::Config = nil
    let mutable token_manager: tokenmanager::AccessTokenManager = nil
    if c.token_manager == nil {
        token_manager = nil
    } else {
        token_manager = *c.token_manager
    }
    let mutable sn = server_name
    if c.server_name != "" {
        sn = c.server_name
    }
    retry::run(timeout_ctx, function() -> Error {
        (config, err) = tlsconfigstore::get_tls_configuration_for_client(sn, s2_a_stream, token_manager, c.local_identity, c.verification_mode, c.server_authorization_policy)
        return err
    })
    if err != nil {
        grpclog::info("Failed to get client TLS config from S2Av2: %v", err)
        if c.fallback_client_handshake != nil {
            return c.fallback_client_handshake(ctx, server_authority, raw_conn, err)
        }
        return (nil, nil, err)
    }
    if grpclog::v(1) {
        grpclog::infof("Got client TLS config from S2Av2.")
    }
    let creds = credentials::new_tls(config)
    let mutable conn: net::Conn = nil
    let mutable auth_info: credentials::AuthInfo = nil
    retry::run(timeout_ctx, function() -> Error {
        (conn, auth_info, err) = creds.client_handshake(timeout_ctx, server_name, raw_conn)
        return err
    })
    if err != nil {
        grpclog::infof("Failed to do client handshake using S2Av2: %v", err)
        if c.fallback_client_handshake != nil {
            return c.fallback_client_handshake(ctx, server_authority, raw_conn, err)
        }
        return (nil, nil, err)
    }
    grpclog::infof("Successfully done client handshake using S2Av2 to: %s", server_name)
    return (conn, auth_info, err)
}

// ServerHandshake performs a server-side mTLS handshake using the S2Av2.
export function (c: &S2av2TransportCreds).server_handshake(raw_conn: net::Conn) -> (net::Conn, credentials::AuthInfo, Error) {
    if c.is_client {
        return (nil, nil, errors::new("server handshake called using client transport credentials"))
    }
    let (ctx, cancel) = context::with_timeout(context::background(), get_s2_a_timeout())
    defer cancel()
    let mutable s2_a_stream: stream::S2AStream = nil
    let mutable err: Error = nil
    retry::run(ctx, function() -> Error {
        (s2_a_stream, err) = create_stream(ctx, c.s2av2_address, c.transport_creds, c.get_s2_a_stream)
        return err
    })
    if err != nil {
        grpclog::infof("Failed to connect to S2Av2: %v", err)
        return (nil, nil, err)
    }
    defer s2_a_stream.close_send()
    if grpclog::v(1) {
        grpclog::infof("Connected to S2Av2.")
    }
    let mutable token_manager: tokenmanager::AccessTokenManager = nil
    if c.token_manager == nil {
        token_manager = nil
    } else {
        token_manager = *c.token_manager
    }
    let mutable config: &tls::Config = nil
    retry::run(ctx, function() -> Error {
        (config, err) = tlsconfigstore::get_tls_configuration_for_server(s2_a_stream, token_manager, c.local_identities, c.verification_mode)
        return err
    })
    if err != nil {
        grpclog::infof("Failed to get server TLS config from S2Av2: %v", err)
        return (nil, nil, err)
    }
    if grpclog::v(1) {
        grpclog::infof("Got server TLS config from S2Av2.")
    }
    let creds = credentials::new_tls(config)
    let mutable conn: net::Conn = nil
    let mutable auth_info: credentials::AuthInfo = nil
    retry::run(ctx, function() -> Error {
        (conn, auth_info, err) = creds.server_handshake(raw_conn)
        return err
    })
    if err != nil {
        grpclog::infof("Failed to do server handshake using S2Av2: %v", err)
        return (nil, nil, err)
    }
    return (conn, auth_info, err)
}

// Info returns protocol info of s2av2TransportCreds.
export function (c: &S2av2TransportCreds).info() -> credentials::ProtocolInfo {
    return *c.info_field
}

// Clone makes a deep copy of s2av2TransportCreds.
export function (c: &S2av2TransportCreds).clone() -> credentials::TransportCredentials {
    let info = *c.info_field
    let server_name = c.server_name
    let fallback_client_handshake = c.fallback_client_handshake
    let s2av2_address = c.s2av2_address
    let mutable token_manager: tokenmanager::AccessTokenManager = nil
    if c.token_manager == nil {
        token_manager = nil
    } else {
        token_manager = *c.token_manager
    }
    let verification_mode = c.verification_mode
    let mutable local_identity: &commonpbv1::Identity = nil
    if c.local_identity != nil {
        local_identity = assert_as<&commonpbv1::Identity>(proto::clone(c.local_identity))
    }
    let mutable local_identities: [&commonpbv1::Identity] = nil
    if c.local_identities != nil {
        local_identities = ([&commonpbv1::Identity])::with_length(c.local_identities.length())
        for (i, local_identity_1) in c.local_identities {
            local_identities[i] = assert_as<&commonpbv1::Identity>(proto::clone(local_identity_1))
        }
    }
    let mutable creds = &S2av2TransportCreds { info_field: &info, is_client: c.is_client, server_name: server_name, fallback_client_handshake: fallback_client_handshake, s2av2_address: s2av2_address, local_identity: local_identity, local_identities: local_identities, verification_mode: verification_mode }
    if c.token_manager == nil {
        creds.token_manager = nil
    } else {
        creds.token_manager = &token_manager
    }
    return creds
}

// NewClientTLSConfig returns a tls.Config instance that uses S2Av2 to establish a TLS connection as
// a client. The tls.Config MUST only be used to establish a single TLS connection.
export function new_client_tls_config(ctx: context::Context, s2av2_address: string, transport_creds: credentials::TransportCredentials, token_manager: tokenmanager::AccessTokenManager, verification_mode: s2av2pb::ValidatePeerCertificateChainReq_VerificationMode, server_name: string, server_authorization_policy: [byte]) -> (&tls::Config, Error) {
    let (s2_a_stream, err) = create_stream(ctx, s2av2_address, transport_creds, nil)
    if err != nil {
        grpclog::infof("Failed to connect to S2Av2: %v", err)
        return (nil, err)
    }
    return tlsconfigstore::get_tls_configuration_for_client(remove_server_name_port(server_name), s2_a_stream, token_manager, nil, verification_mode, server_authorization_policy)
}

// OverrideServerName sets the ServerName in the s2av2TransportCreds protocol
// info. The ServerName MUST be a hostname.
export function (mutable c: &S2av2TransportCreds).override_server_name(server_name_override: string) -> Error {
    let server_name = remove_server_name_port(server_name_override)
    c.info_field.server_name = server_name
    c.server_name = server_name
    return nil
}

// Remove the trailing port from server name.
function remove_server_name_port(server_name: string) -> string {
    let (mutable name, _, err) = net::split_host_port(server_name)
    if err != nil {
        name = server_name
    }
    return name
}

struct S2AGrpcStream {
    stream: s2av2pb::S2AService_SetUpSessionClient,
}

export function (x: S2AGrpcStream).send(m: &s2av2pb::SessionReq) -> Error {
    return x.stream.send(m)
}

export function (x: S2AGrpcStream).recv() -> (&s2av2pb::SessionResp, Error) {
    return x.stream.recv()
}

export function (x: S2AGrpcStream).close_send() -> Error {
    return x.stream.close_send()
}

function create_stream(ctx: context::Context, s2av2_address: string, transport_creds: credentials::TransportCredentials, get_s2_a_stream: (ctx: context::Context, s2av2_address: string) -> (stream::S2AStream, Error)) -> (stream::S2AStream, Error) {
    if get_s2_a_stream != nil {
        return get_s2_a_stream(ctx, s2av2_address)
    }
    let (conn, mutable err) = service::dial(ctx, s2av2_address, transport_creds)
    if err != nil {
        return (nil, err)
    }
    let client = s2av2pb::new_s2_a_service_client(conn)
    let (g_rpc_stream, _tmp) = client.set_up_session(ctx, ([grpc::CallOption])::with_length(0)...)
    err = _tmp
    if err != nil {
        return (nil, err)
    }
    return (&S2AGrpcStream { stream: g_rpc_stream }, nil)
}

// GetS2ATimeout returns the timeout enforced on the connection to the S2A service for handshake.
export function get_s2_a_timeout() -> time::Duration {
    let (timeout, err) = time::parse_duration(os::getenv(S2A_TIMEOUT_ENV))
    if err != nil {
        return DEFAULT_S2_A_TIMEOUT
    }
    return timeout
}
