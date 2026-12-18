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

// Package tlsconfigstore offloads operations to S2Av2.

module tlsconfigstore

import crypto.tls
import crypto.x509
import encoding.pem
import errors
import fmt
import "github.com/google/s2a-go/internal/tokenmanager"
import "github.com/google/s2a-go/internal/v2/certverifier"
import "github.com/google/s2a-go/internal/v2/remotesigner"
import "github.com/google/s2a-go/stream"
import "google.golang.org/grpc/codes"
import "google.golang.org/grpc/grpclog"
import "github.com/google/s2a-go/internal/proto/common_go_proto" as commonpbv1
import "github.com/google/s2a-go/internal/proto/v2/common_go_proto" as commonpb
import "github.com/google/s2a-go/internal/proto/v2/s2a_go_proto" as s2av2pb

// HTTP/2
const H2 = "h2"

// GetTLSConfigurationForClient returns a tls.Config instance for use by a client application.
export function get_tls_configuration_for_client(server_hostname: string, s2_a_stream: stream::S2AStream, token_manager: tokenmanager::AccessTokenManager, local_identity: &commonpbv1::Identity, verification_mode: s2av2pb::ValidatePeerCertificateChainReq_VerificationMode, server_authorization_policy: [byte]) -> (&tls::Config, Error) {
    let auth_mechanisms = get_auth_mechanisms(token_manager, ([&commonpbv1::Identity]) { local_identity })
    if grpclog::v(1) {
        grpclog::infof("Sending request to S2Av2 for client TLS config.")
    }
    {
        let mutable err = s2_a_stream.send(&s2av2pb::SessionReq { local_identity: local_identity, authentication_mechanisms: auth_mechanisms, req_oneof: &s2av2pb::SessionReq_GetTlsConfigurationReq { get_tls_configuration_req: &s2av2pb::GetTlsConfigurationReq { connection_side: commonpb::CONNECTION_SIDE_CONNECTION_SIDE_CLIENT } } })
        if err != nil {
            grpclog::infof("Failed to send request to S2Av2 for client TLS config")
            return (nil, err)
        }
    }
    let (resp, mutable err_1) = s2_a_stream.recv()
    if err_1 != nil {
        grpclog::infof("Failed to receive client TLS config response from S2Av2.")
        return (nil, err_1)
    }
    if (resp.get_status() != nil) and (resp.get_status().code != (codes::OK as uint32)) {
        return (nil, fmt::errorf("failed to get TLS configuration from S2A: %d, %v", resp.get_status().code, resp.get_status().details))
    }
    let tls_config = resp.get_get_tls_configuration_resp().get_client_tls_configuration()
    let mutable cert: tls::Certificate = tls::Certificate {}
    for (i, v) in tls_config.certificate_chain {
        let (block, _) = pem::decode((v as [byte]))
        if block == nil {
            return (nil, errors::new("certificate in CertificateChain obtained from S2Av2 is empty"))
        }
        let (x509_cert, mutable err_2) = x509::parse_certificate(block.bytes)
        if err_2 != nil {
            return (nil, err_2)
        }
        cert.certificate = cert.certificate.appending(x509_cert.raw)
        if i == 0 {
            cert.leaf = x509_cert
        }
    }
    if tls_config.certificate_chain.length() > 0 {
        cert.private_key = remotesigner::new(cert.leaf, s2_a_stream)
        if cert.private_key == nil {
            return (nil, errors::new("failed to retrieve Private Key from Remote Signer Library"))
        }
    }
    let (min_version, max_version, _tmp) = get_tls_min_max_versions_client(tls_config)
    err_1 = _tmp
    if err_1 != nil {
        return (nil, err_1)
    }
    let mutable config = &tls::Config { verify_peer_certificate: certverifier::verify_server_certificate_chain(server_hostname, verification_mode, s2_a_stream, server_authorization_policy), server_name: server_hostname, insecure_skip_verify: true, client_session_cache: nil, session_tickets_disabled: true, min_version: min_version, max_version: max_version, next_protos: ([string]) { H2 } }
    if tls_config.certificate_chain.length() > 0 {
        config.certificates = ([tls::Certificate]) { cert }
    }
    return (config, nil)
}

// GetTLSConfigurationForServer returns a tls.Config instance for use by a server application.
export function get_tls_configuration_for_server(s2_a_stream: stream::S2AStream, token_manager: tokenmanager::AccessTokenManager, local_identities: [&commonpbv1::Identity], verification_mode: s2av2pb::ValidatePeerCertificateChainReq_VerificationMode) -> (&tls::Config, Error) {
    return (&tls::Config { get_config_for_client: client_config(token_manager, local_identities, verification_mode, s2_a_stream) }, nil)
}

// ClientConfig builds a TLS config for a server to establish a secure
// connection with a client, based on SNI communicated during ClientHello.
// Ensures that server presents the correct certificate to establish a TLS
// connection.
export function client_config(token_manager: tokenmanager::AccessTokenManager, local_identities: [&commonpbv1::Identity], verification_mode: s2av2pb::ValidatePeerCertificateChainReq_VerificationMode, s2_a_stream: stream::S2AStream) -> (chi: &tls::ClientHelloInfo) -> (&tls::Config, Error) {
    return function(chi: &tls::ClientHelloInfo) -> (&tls::Config, Error) {
        let (tls_config, mutable err) = get_server_config_from_s2_av2(token_manager, local_identities, chi.server_name, s2_a_stream)
        if err != nil {
            return (nil, err)
        }
        let mutable cert: tls::Certificate = tls::Certificate {}
        for (i, v) in tls_config.certificate_chain {
            let (block, _) = pem::decode((v as [byte]))
            if block == nil {
                return (nil, errors::new("certificate in CertificateChain obtained from S2Av2 is empty"))
            }
            let (x509_cert, mutable err_1) = x509::parse_certificate(block.bytes)
            if err_1 != nil {
                return (nil, err_1)
            }
            cert.certificate = cert.certificate.appending(x509_cert.raw)
            if i == 0 {
                cert.leaf = x509_cert
            }
        }
        cert.private_key = remotesigner::new(cert.leaf, s2_a_stream)
        if cert.private_key == nil {
            return (nil, errors::new("failed to retrieve Private Key from Remote Signer Library"))
        }
        let (min_version, max_version, _tmp) = get_tls_min_max_versions_server(tls_config)
        err = _tmp
        if err != nil {
            return (nil, err)
        }
        let client_auth = get_tls_client_auth_type(tls_config)
        let mutable cipher_suites: [uint16] = nil
        cipher_suites = get_cipher_suites(tls_config.ciphersuites)
        return (&tls::Config { certificates: ([tls::Certificate]) { cert }, verify_peer_certificate: certverifier::verify_client_certificate_chain(verification_mode, s2_a_stream), client_auth: client_auth, cipher_suites: cipher_suites, session_tickets_disabled: true, min_version: min_version, max_version: max_version, next_protos: ([string]) { H2 } }, nil)
    }
}

function get_cipher_suites(tls_config_cipher_suites: [commonpb::Ciphersuite]) -> [uint16] {
    let mutable tls_go_cipher_suites: [uint16] = nil
    for v in tls_config_cipher_suites {
        let s = get_tls_cipher_suite(v)
        if s != 0xffff {
            tls_go_cipher_suites = tls_go_cipher_suites.appending(s)
        }
    }
    return tls_go_cipher_suites
}

function get_tls_cipher_suite(tls_cipher_suite: commonpb::Ciphersuite) -> uint16 {
    when tls_cipher_suite is {
        commonpb::CIPHERSUITE_CIPHERSUITE_ECDHE_ECDSA_WITH_AES128_GCM_SHA256 => {
            return tls::TLS_ECDHE_ECDSA_WITH_AES_128_GCM_SHA256
        }
        commonpb::CIPHERSUITE_CIPHERSUITE_ECDHE_ECDSA_WITH_AES256_GCM_SHA384 => {
            return tls::TLS_ECDHE_ECDSA_WITH_AES_256_GCM_SHA384
        }
        commonpb::CIPHERSUITE_CIPHERSUITE_ECDHE_ECDSA_WITH_CHACHA20_POLY1305_SHA256 => {
            return tls::TLS_ECDHE_ECDSA_WITH_CHACHA20_POLY1305_SHA256
        }
        commonpb::CIPHERSUITE_CIPHERSUITE_ECDHE_RSA_WITH_AES128_GCM_SHA256 => {
            return tls::TLS_ECDHE_RSA_WITH_AES_128_GCM_SHA256
        }
        commonpb::CIPHERSUITE_CIPHERSUITE_ECDHE_RSA_WITH_AES256_GCM_SHA384 => {
            return tls::TLS_ECDHE_RSA_WITH_AES_256_GCM_SHA384
        }
        commonpb::CIPHERSUITE_CIPHERSUITE_ECDHE_RSA_WITH_CHACHA20_POLY1305_SHA256 => {
            return tls::TLS_ECDHE_RSA_WITH_CHACHA20_POLY1305_SHA256
        }
        _ => {
            return 0xffff
        }
    }
}

function get_server_config_from_s2_av2(token_manager: tokenmanager::AccessTokenManager, local_identities: [&commonpbv1::Identity], sni: string, s2_a_stream: stream::S2AStream) -> (&s2av2pb::GetTlsConfigurationResp_ServerTlsConfiguration, Error) {
    let auth_mechanisms = get_auth_mechanisms(token_manager, local_identities)
    let mutable loc_id: &commonpbv1::Identity = nil
    if local_identities != nil {
        loc_id = local_identities[0]
    }
    {
        let err = s2_a_stream.send(&s2av2pb::SessionReq { local_identity: loc_id, authentication_mechanisms: auth_mechanisms, req_oneof: &s2av2pb::SessionReq_GetTlsConfigurationReq { get_tls_configuration_req: &s2av2pb::GetTlsConfigurationReq { connection_side: commonpb::CONNECTION_SIDE_CONNECTION_SIDE_SERVER, sni: sni } } })
        if err != nil {
            return (nil, err)
        }
    }
    let (resp, err_1) = s2_a_stream.recv()
    if err_1 != nil {
        return (nil, err_1)
    }
    if (resp.get_status() != nil) and (resp.get_status().code != (codes::OK as uint32)) {
        return (nil, fmt::errorf("failed to get TLS configuration from S2A: %d, %v", resp.get_status().code, resp.get_status().details))
    }
    return (resp.get_get_tls_configuration_resp().get_server_tls_configuration(), nil)
}

function get_tls_client_auth_type(tls_config: &s2av2pb::GetTlsConfigurationResp_ServerTlsConfiguration) -> tls::ClientAuthType {
    let mutable client_auth: tls::ClientAuthType = 0
    {
        let x = tls_config.request_client_certificate
        when x is {
            s2av2pb::GET_TLS_CONFIGURATION_RESP_SERVER_TLS_CONFIGURATION_DONT_REQUEST_CLIENT_CERTIFICATE => {
                client_auth = tls::NO_CLIENT_CERT
            }
            s2av2pb::GET_TLS_CONFIGURATION_RESP_SERVER_TLS_CONFIGURATION_REQUEST_CLIENT_CERTIFICATE_BUT_DONT_VERIFY => {
                client_auth = tls::REQUEST_CLIENT_CERT
            }
            s2av2pb::GET_TLS_CONFIGURATION_RESP_SERVER_TLS_CONFIGURATION_REQUEST_CLIENT_CERTIFICATE_AND_VERIFY => {
                client_auth = tls::REQUIRE_ANY_CLIENT_CERT
            }
            s2av2pb::GET_TLS_CONFIGURATION_RESP_SERVER_TLS_CONFIGURATION_REQUEST_AND_REQUIRE_CLIENT_CERTIFICATE_BUT_DONT_VERIFY => {
                client_auth = tls::REQUIRE_ANY_CLIENT_CERT
            }
            s2av2pb::GET_TLS_CONFIGURATION_RESP_SERVER_TLS_CONFIGURATION_REQUEST_AND_REQUIRE_CLIENT_CERTIFICATE_AND_VERIFY => {
                client_auth = tls::REQUIRE_ANY_CLIENT_CERT
            }
            _ => {
                client_auth = tls::REQUIRE_ANY_CLIENT_CERT
            }
        }
    }
    return client_auth
}

function get_auth_mechanisms(token_manager: tokenmanager::AccessTokenManager, local_identities: [&commonpbv1::Identity]) -> [&s2av2pb::AuthenticationMechanism] {
    if token_manager == nil {
        return nil
    }
    if local_identities.length() == 0 {
        let (token, err) = token_manager.default_token()
        if err != nil {
            grpclog::infof("Unable to get token for empty local identity: %v", err)
            return nil
        }
        return ([&s2av2pb::AuthenticationMechanism]) { &s2av2pb::AuthenticationMechanism { mechanism_oneof: &s2av2pb::AuthenticationMechanism_Token { token: token } } }
    }
    let mutable auth_mechanisms: [&s2av2pb::AuthenticationMechanism] = nil
    for local_identity in local_identities {
        if local_identity == nil {
            let (token_1, err_1) = token_manager.default_token()
            if err_1 != nil {
                grpclog::infof("Unable to get default token for local identity %v: %v", local_identity, err_1)
                continue
            }
            auth_mechanisms = auth_mechanisms.appending(&s2av2pb::AuthenticationMechanism { identity: local_identity, mechanism_oneof: &s2av2pb::AuthenticationMechanism_Token { token: token_1 } })
        } else {
            let (token_2, err_2) = token_manager.token(local_identity)
            if err_2 != nil {
                grpclog::infof("Unable to get token for local identity %v: %v", local_identity, err_2)
                continue
            }
            auth_mechanisms = auth_mechanisms.appending(&s2av2pb::AuthenticationMechanism { identity: local_identity, mechanism_oneof: &s2av2pb::AuthenticationMechanism_Token { token: token_2 } })
        }
    }
    return auth_mechanisms
}

// TODO(rmehta19): refactor switch statements into a helper function.
function get_tls_min_max_versions_client(tls_config: &s2av2pb::GetTlsConfigurationResp_ClientTlsConfiguration) -> (uint16, uint16, Error) {
    let mutable min_version: uint16 = 0
    let mutable max_version: uint16 = 0
    {
        let x = tls_config.min_tls_version
        when x is {
            commonpb::TLS_VERSION_TLS_VERSION1_0 => {
                min_version = tls::VERSION_TLS10
            }
            commonpb::TLS_VERSION_TLS_VERSION1_1 => {
                min_version = tls::VERSION_TLS11
            }
            commonpb::TLS_VERSION_TLS_VERSION1_2 => {
                min_version = tls::VERSION_TLS12
            }
            commonpb::TLS_VERSION_TLS_VERSION1_3 => {
                min_version = tls::VERSION_TLS13
            }
            _ => {
                return (min_version, max_version, fmt::errorf("S2Av2 provided invalid MinTlsVersion: %v", x))
            }
        }
    }
    {
        let x_1 = tls_config.max_tls_version
        when x_1 is {
            commonpb::TLS_VERSION_TLS_VERSION1_0 => {
                max_version = tls::VERSION_TLS10
            }
            commonpb::TLS_VERSION_TLS_VERSION1_1 => {
                max_version = tls::VERSION_TLS11
            }
            commonpb::TLS_VERSION_TLS_VERSION1_2 => {
                max_version = tls::VERSION_TLS12
            }
            commonpb::TLS_VERSION_TLS_VERSION1_3 => {
                max_version = tls::VERSION_TLS13
            }
            _ => {
                return (min_version, max_version, fmt::errorf("S2Av2 provided invalid MaxTlsVersion: %v", x_1))
            }
        }
    }
    if min_version > max_version {
        return (min_version, max_version, errors::new("S2Av2 provided minVersion > maxVersion"))
    }
    return (min_version, max_version, nil)
}

function get_tls_min_max_versions_server(tls_config: &s2av2pb::GetTlsConfigurationResp_ServerTlsConfiguration) -> (uint16, uint16, Error) {
    let mutable min_version: uint16 = 0
    let mutable max_version: uint16 = 0
    {
        let x = tls_config.min_tls_version
        when x is {
            commonpb::TLS_VERSION_TLS_VERSION1_0 => {
                min_version = tls::VERSION_TLS10
            }
            commonpb::TLS_VERSION_TLS_VERSION1_1 => {
                min_version = tls::VERSION_TLS11
            }
            commonpb::TLS_VERSION_TLS_VERSION1_2 => {
                min_version = tls::VERSION_TLS12
            }
            commonpb::TLS_VERSION_TLS_VERSION1_3 => {
                min_version = tls::VERSION_TLS13
            }
            _ => {
                return (min_version, max_version, fmt::errorf("S2Av2 provided invalid MinTlsVersion: %v", x))
            }
        }
    }
    {
        let x_1 = tls_config.max_tls_version
        when x_1 is {
            commonpb::TLS_VERSION_TLS_VERSION1_0 => {
                max_version = tls::VERSION_TLS10
            }
            commonpb::TLS_VERSION_TLS_VERSION1_1 => {
                max_version = tls::VERSION_TLS11
            }
            commonpb::TLS_VERSION_TLS_VERSION1_2 => {
                max_version = tls::VERSION_TLS12
            }
            commonpb::TLS_VERSION_TLS_VERSION1_3 => {
                max_version = tls::VERSION_TLS13
            }
            _ => {
                return (min_version, max_version, fmt::errorf("S2Av2 provided invalid MaxTlsVersion: %v", x_1))
            }
        }
    }
    if min_version > max_version {
        return (min_version, max_version, errors::new("S2Av2 provided minVersion > maxVersion"))
    }
    return (min_version, max_version, nil)
}
