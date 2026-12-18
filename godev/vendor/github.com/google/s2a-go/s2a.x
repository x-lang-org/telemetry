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

// Package s2a provides the S2A transport credentials used by a gRPC
// application.

module s2a

import context
import crypto.tls
import errors
import fmt
import net
import sync
import time
import "github.com/golang/protobuf/proto"
import "github.com/google/s2a-go/fallback"
import "github.com/google/s2a-go/internal/handshaker"
import "github.com/google/s2a-go/internal/handshaker/service"
import "github.com/google/s2a-go/internal/tokenmanager"
import "github.com/google/s2a-go/internal/v2"
import "github.com/google/s2a-go/retry"
import "google.golang.org/grpc/credentials"
import "google.golang.org/grpc/grpclog"
import "github.com/google/s2a-go/internal/proto/common_go_proto" as commonpb
import "github.com/google/s2a-go/internal/proto/v2/s2a_go_proto" as s2av2pb

const S2A_SECURITY_PROTOCOL = "tls"
// defaultTimeout specifies the default server handshake timeout.
const DEFAULT_TIMEOUT = 30.0 * time::SECOND

// s2aTransportCreds are the transport credentials required for establishing
// a secure connection using the S2A. They implement the
// credentials.TransportCredentials interface.
struct S2aTransportCreds {
    info_field: &credentials::ProtocolInfo,
    min_tls_version: commonpb::TLSVersion,
    max_tls_version: commonpb::TLSVersion,
    tls_ciphersuites: [commonpb::Ciphersuite],
    local_identity: &commonpb::Identity,
    local_identities: [&commonpb::Identity],
    target_identities: [&commonpb::Identity],
    is_client: boolean,
    s2a_addr: string,
    ensure_process_session_tickets: &sync::WaitGroup,
}

// NewClientCreds returns a client-side transport credentials object that uses
// the S2A to establish a secure connection with a server.
export function new_client_creds(opts: &ClientOptions) -> (credentials::TransportCredentials, Error) {
    if opts == nil {
        return (nil, errors::new("nil client options"))
    }
    let mutable target_identities: [&commonpb::Identity] = nil
    for target_identity in opts.target_identities {
        let (proto_target_identity, err) = to_proto_identity(target_identity)
        if err != nil {
            return (nil, err)
        }
        target_identities = target_identities.appending(proto_target_identity)
    }
    let (local_identity, err_1) = to_proto_identity(opts.local_identity)
    if err_1 != nil {
        return (nil, err_1)
    }
    if opts.enable_legacy_mode {
        return (&S2aTransportCreds { info_field: &credentials::ProtocolInfo { security_protocol: S2A_SECURITY_PROTOCOL }, min_tls_version: commonpb::TLS_VERSION_TLS1_3, max_tls_version: commonpb::TLS_VERSION_TLS1_3, tls_ciphersuites: ([commonpb::Ciphersuite]) { commonpb::CIPHERSUITE_AES128_GCM_SHA256, commonpb::CIPHERSUITE_AES256_GCM_SHA384, commonpb::CIPHERSUITE_CHACHA20_POLY1305_SHA256 }, local_identity: local_identity, target_identities: target_identities, is_client: true, s2a_addr: opts.s2_a_address, ensure_process_session_tickets: opts.ensure_process_session_tickets }, nil)
    }
    let verification_mode = get_verification_mode(opts.verification_mode)
    let mutable fallback_func: fallback::ClientHandshake = nil
    if (opts.fallback_opts != nil) and (opts.fallback_opts.fallback_client_handshake_func != nil) {
        fallback_func = opts.fallback_opts.fallback_client_handshake_func
    }
    return v2::new_client_creds(opts.s2_a_address, opts.transport_creds, local_identity, verification_mode, fallback_func, opts.get_s2_a_stream, opts.server_authorization_policy)
}

// NewServerCreds returns a server-side transport credentials object that uses
// the S2A to establish a secure connection with a client.
export function new_server_creds(opts: &ServerOptions) -> (credentials::TransportCredentials, Error) {
    if opts == nil {
        return (nil, errors::new("nil server options"))
    }
    let mutable local_identities: [&commonpb::Identity] = nil
    for local_identity in opts.local_identities {
        let (proto_local_identity, err) = to_proto_identity(local_identity)
        if err != nil {
            return (nil, err)
        }
        local_identities = local_identities.appending(proto_local_identity)
    }
    if opts.enable_legacy_mode {
        return (&S2aTransportCreds { info_field: &credentials::ProtocolInfo { security_protocol: S2A_SECURITY_PROTOCOL }, min_tls_version: commonpb::TLS_VERSION_TLS1_3, max_tls_version: commonpb::TLS_VERSION_TLS1_3, tls_ciphersuites: ([commonpb::Ciphersuite]) { commonpb::CIPHERSUITE_AES128_GCM_SHA256, commonpb::CIPHERSUITE_AES256_GCM_SHA384, commonpb::CIPHERSUITE_CHACHA20_POLY1305_SHA256 }, local_identities: local_identities, is_client: false, s2a_addr: opts.s2_a_address }, nil)
    }
    let verification_mode = get_verification_mode(opts.verification_mode)
    return v2::new_server_creds(opts.s2_a_address, opts.transport_creds, local_identities, verification_mode, opts.get_s2_a_stream)
}

// ClientHandshake initiates a client-side TLS handshake using the S2A.
export function (c: &S2aTransportCreds).client_handshake(mutable ctx: context::Context, server_authority: string, raw_conn: net::Conn) -> (net::Conn, credentials::AuthInfo, Error) {
    if not c.is_client {
        return (nil, nil, errors::new("client handshake called using server transport credentials"))
    }
    let mutable cancel: context::CancelFunc = nil
    (ctx, cancel) = context::with_cancel(ctx)
    defer cancel()
    let (hs_conn, mutable err) = service::dial(ctx, c.s2a_addr, nil)
    if err != nil {
        grpclog::infof("Failed to connect to S2A: %v", err)
        return (nil, nil, err)
    }
    let opts = &handshaker::ClientHandshakerOptions { min_tls_version: c.min_tls_version, max_tls_version: c.max_tls_version, tls_ciphersuites: c.tls_ciphersuites, target_identities: c.target_identities, local_identity: c.local_identity, target_name: server_authority, ensure_process_session_tickets: c.ensure_process_session_tickets }
    let (chs, _tmp) = handshaker::new_client_handshaker(ctx, hs_conn, raw_conn, c.s2a_addr, opts)
    err = _tmp
    if err != nil {
        grpclog::infof("Call to handshaker.NewClientHandshaker failed: %v", err)
        return (nil, nil, err)
    }
    defer function() {
        if err != nil {
            {
                let close_err = chs.close()
                if close_err != nil {
                    grpclog::infof("Close failed unexpectedly: %v", err)
                    err = fmt::errorf("%v: close unexpectedly failed: %v", err, close_err)
                }
            }
        }
    }()
    let (sec_conn, auth_info, _tmp_1) = chs.client_handshake(context::background())
    err = _tmp_1
    if err != nil {
        grpclog::infof("Handshake failed: %v", err)
        return (nil, nil, err)
    }
    return (sec_conn, auth_info, nil)
}

// ServerHandshake initiates a server-side TLS handshake using the S2A.
export function (c: &S2aTransportCreds).server_handshake(raw_conn: net::Conn) -> (net::Conn, credentials::AuthInfo, Error) {
    if c.is_client {
        return (nil, nil, errors::new("server handshake called using client transport credentials"))
    }
    let (ctx, cancel) = context::with_timeout(context::background(), DEFAULT_TIMEOUT)
    defer cancel()
    let (hs_conn, mutable err) = service::dial(ctx, c.s2a_addr, nil)
    if err != nil {
        grpclog::infof("Failed to connect to S2A: %v", err)
        return (nil, nil, err)
    }
    let opts = &handshaker::ServerHandshakerOptions { min_tls_version: c.min_tls_version, max_tls_version: c.max_tls_version, tls_ciphersuites: c.tls_ciphersuites, local_identities: c.local_identities }
    let (shs, _tmp) = handshaker::new_server_handshaker(ctx, hs_conn, raw_conn, c.s2a_addr, opts)
    err = _tmp
    if err != nil {
        grpclog::infof("Call to handshaker.NewServerHandshaker failed: %v", err)
        return (nil, nil, err)
    }
    defer function() {
        if err != nil {
            {
                let close_err = shs.close()
                if close_err != nil {
                    grpclog::infof("Close failed unexpectedly: %v", err)
                    err = fmt::errorf("%v: close unexpectedly failed: %v", err, close_err)
                }
            }
        }
    }()
    let (sec_conn, auth_info, _tmp_1) = shs.server_handshake(context::background())
    err = _tmp_1
    if err != nil {
        grpclog::infof("Handshake failed: %v", err)
        return (nil, nil, err)
    }
    return (sec_conn, auth_info, nil)
}

export function (c: &S2aTransportCreds).info() -> credentials::ProtocolInfo {
    return *c.info_field
}

export function (c: &S2aTransportCreds).clone() -> credentials::TransportCredentials {
    let info = *c.info_field
    let mutable local_identity: &commonpb::Identity = nil
    if c.local_identity != nil {
        local_identity = assert_as<&commonpb::Identity>(proto::clone(c.local_identity))
    }
    let mutable local_identities: [&commonpb::Identity] = nil
    if c.local_identities != nil {
        local_identities = ([&commonpb::Identity])::with_length(c.local_identities.length())
        for (i, local_identity_1) in c.local_identities {
            local_identities[i] = assert_as<&commonpb::Identity>(proto::clone(local_identity_1))
        }
    }
    let mutable target_identities: [&commonpb::Identity] = nil
    if c.target_identities != nil {
        target_identities = ([&commonpb::Identity])::with_length(c.target_identities.length())
        for (i_1, target_identity) in c.target_identities {
            target_identities[i_1] = assert_as<&commonpb::Identity>(proto::clone(target_identity))
        }
    }
    return &S2aTransportCreds { info_field: &info, min_tls_version: c.min_tls_version, max_tls_version: c.max_tls_version, tls_ciphersuites: c.tls_ciphersuites, local_identity: local_identity, local_identities: local_identities, target_identities: target_identities, is_client: c.is_client, s2a_addr: c.s2a_addr }
}

export function (mutable c: &S2aTransportCreds).override_server_name(server_name_override: string) -> Error {
    c.info_field.server_name = server_name_override
    return nil
}

// TLSClientConfigOptions specifies parameters for creating client TLS config.
export struct TLSClientConfigOptions {
    export server_name: string `json:"ServerName" xml:"ServerName,xdefault"`,
}

// TLSClientConfigFactory defines the interface for a client TLS config factory.
export interface TLSClientConfigFactory {
    function build(ctx: context::Context, opts: &TLSClientConfigOptions) -> (&tls::Config, Error)
}

// NewTLSClientConfigFactory returns an instance of s2aTLSClientConfigFactory.
export function new_tls_client_config_factory(opts: &ClientOptions) -> (TLSClientConfigFactory, Error) {
    if opts == nil {
        return (nil, fmt::errorf("opts must be non-nil"))
    }
    if opts.enable_legacy_mode {
        return (nil, fmt::errorf("NewTLSClientConfigFactory only supports S2Av2"))
    }
    let (token_manager, err) = tokenmanager::new_single_token_access_token_manager()
    if err != nil {
        grpclog::infof("Access token manager not initialized: %v", err)
        return (&S2aTLSClientConfigFactory { s2av2_address: opts.s2_a_address, transport_creds: opts.transport_creds, token_manager: nil, verification_mode: get_verification_mode(opts.verification_mode), server_authorization_policy: opts.server_authorization_policy }, nil)
    }
    return (&S2aTLSClientConfigFactory { s2av2_address: opts.s2_a_address, transport_creds: opts.transport_creds, token_manager: token_manager, verification_mode: get_verification_mode(opts.verification_mode), server_authorization_policy: opts.server_authorization_policy }, nil)
}

struct S2aTLSClientConfigFactory {
    s2av2_address: string,
    transport_creds: credentials::TransportCredentials,
    token_manager: tokenmanager::AccessTokenManager,
    verification_mode: s2av2pb::ValidatePeerCertificateChainReq_VerificationMode,
    server_authorization_policy: [byte],
}

export function (f: &S2aTLSClientConfigFactory).build(ctx: context::Context, opts: &TLSClientConfigOptions) -> (&tls::Config, Error) {
    let mutable server_name = ""
    if (opts != nil) and (opts.server_name != "") {
        server_name = opts.server_name
    }
    return v2::new_client_tls_config(ctx, f.s2av2_address, f.transport_creds, f.token_manager, f.verification_mode, server_name, f.server_authorization_policy)
}

function get_verification_mode(verification_mode: VerificationModeType) -> s2av2pb::ValidatePeerCertificateChainReq_VerificationMode {
    when verification_mode is {
        CONNECT_TO_GOOGLE => {
            return s2av2pb::VALIDATE_PEER_CERTIFICATE_CHAIN_REQ_CONNECT_TO_GOOGLE
        }
        SPIFFE => {
            return s2av2pb::VALIDATE_PEER_CERTIFICATE_CHAIN_REQ_SPIFFE
        }
        _ => {
            return s2av2pb::VALIDATE_PEER_CERTIFICATE_CHAIN_REQ_UNSPECIFIED
        }
    }
}

// NewS2ADialTLSContextFunc returns a dialer which establishes an MTLS connection using S2A.
// Example use with http.RoundTripper:
//
//		dialTLSContext := s2a.NewS2aDialTLSContextFunc(&s2a.ClientOptions{
//			S2AAddress:         s2aAddress, // required
//		})
//	 	transport := http.DefaultTransport
//	 	transport.DialTLSContext = dialTLSContext
export function new_s2_a_dial_tls_context_func(opts: &ClientOptions) -> (ctx: context::Context, network: string, addr: string) -> (net::Conn, Error) {
    return function(ctx: context::Context, network: string, addr: string) -> (net::Conn, Error) {
        let fallback_1 = function(err: Error) -> (net::Conn, Error) {
            if (opts.fallback_opts != nil) and (opts.fallback_opts.fallback_dialer != nil) and (opts.fallback_opts.fallback_dialer.dialer != nil) and (opts.fallback_opts.fallback_dialer.server_addr != "") {
                let fb_dialer = opts.fallback_opts.fallback_dialer
                grpclog::infof("fall back to dial: %s", fb_dialer.server_addr)
                let (fb_conn, fb_err) = fb_dialer.dialer.dial_context(ctx, network, fb_dialer.server_addr)
                if fb_err != nil {
                    return (nil, fmt::errorf("error fallback to %s: %v; S2A error: %w", fb_dialer.server_addr, fb_err, err))
                }
                return (fb_conn, nil)
            }
            return (nil, err)
        }
        let (factory, mutable err_1) = new_tls_client_config_factory(opts)
        if err_1 != nil {
            grpclog::infof("error creating S2A client config factory: %v", err_1)
            return fallback_1(err_1)
        }
        let (mutable server_name, _, _tmp) = net::split_host_port(addr)
        err_1 = _tmp
        if err_1 != nil {
            server_name = addr
        }
        let (timeout_ctx, cancel) = context::with_timeout(ctx, v2::get_s2_a_timeout())
        defer cancel()
        let mutable s2a_tls_config: &tls::Config = nil
        retry::run(timeout_ctx, function() -> Error {
            (s2a_tls_config, err_1) = factory.build(timeout_ctx, &TLSClientConfigOptions { server_name: server_name })
            return err_1
        })
        if err_1 != nil {
            grpclog::infof("error building S2A TLS config: %v", err_1)
            return fallback_1(err_1)
        }
        let s2a_dialer = &tls::Dialer { config: s2a_tls_config }
        let mutable c: net::Conn = nil
        retry::run(timeout_ctx, function() -> Error {
            (c, err_1) = s2a_dialer.dial_context(timeout_ctx, network, addr)
            return err_1
        })
        if err_1 != nil {
            grpclog::infof("error dialing with S2A to %s: %v", addr, err_1)
            return fallback_1(err_1)
        }
        grpclog::infof("success dialing MTLS to %s with S2A", addr)
        return (c, nil)
    }
}
