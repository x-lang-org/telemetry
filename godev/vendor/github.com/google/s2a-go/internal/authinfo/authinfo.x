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

// Package authinfo provides authentication and authorization information that
// results from the TLS handshake.

module authinfo

import errors
import "github.com/google/s2a-go/internal/proto/common_go_proto" as commonpb
import "github.com/google/s2a-go/internal/proto/s2a_context_go_proto" as contextpb
import "github.com/google/s2a-go/internal/proto/s2a_go_proto" as grpcpb
import "google.golang.org/grpc/credentials"

let _: credentials::AuthInfo = (nil as (&S2AAuthInfo))

const S2A_AUTH_TYPE = "s2a"

// S2AAuthInfo exposes authentication and authorization information from the
// S2A session result to the gRPC stack.
export struct S2AAuthInfo {
    s2a_context: &contextpb::S2AContext,
    common_auth_info: credentials::CommonAuthInfo,
}

// NewS2AAuthInfo returns a new S2AAuthInfo object from the S2A session result.
export function new_s2_a_auth_info(result: &grpcpb::SessionResult) -> (credentials::AuthInfo, Error) {
    return new_s2_a_auth_info_1(result)
}

function new_s2_a_auth_info_1(result: &grpcpb::SessionResult) -> (&S2AAuthInfo, Error) {
    if result == nil {
        return (nil, errors::new("NewS2aAuthInfo given nil session result"))
    }
    return (&S2AAuthInfo { s2a_context: &contextpb::S2AContext { application_protocol: result.get_application_protocol(), tls_version: result.get_state().get_tls_version(), ciphersuite: result.get_state().get_tls_ciphersuite(), peer_identity: result.get_peer_identity(), local_identity: result.get_local_identity(), peer_cert_fingerprint: result.get_peer_cert_fingerprint(), local_cert_fingerprint: result.get_local_cert_fingerprint(), is_handshake_resumed: result.get_state().get_is_handshake_resumed() }, common_auth_info: credentials::CommonAuthInfo { security_level: credentials::PRIVACY_AND_INTEGRITY } }, nil)
}

// AuthType returns the authentication type.
export function (s: &S2AAuthInfo).auth_type() -> string {
    return S2A_AUTH_TYPE
}

// ApplicationProtocol returns the application protocol, e.g. "grpc".
export function (s: &S2AAuthInfo).application_protocol() -> string {
    return s.s2a_context.get_application_protocol()
}

// TLSVersion returns the TLS version negotiated during the handshake.
export function (s: &S2AAuthInfo).tls_version() -> commonpb::TLSVersion {
    return s.s2a_context.get_tls_version()
}

// Ciphersuite returns the ciphersuite negotiated during the handshake.
export function (s: &S2AAuthInfo).ciphersuite() -> commonpb::Ciphersuite {
    return s.s2a_context.get_ciphersuite()
}

// PeerIdentity returns the authenticated identity of the peer.
export function (s: &S2AAuthInfo).peer_identity() -> &commonpb::Identity {
    return s.s2a_context.get_peer_identity()
}

// LocalIdentity returns the local identity of the application used during
// session setup.
export function (s: &S2AAuthInfo).local_identity() -> &commonpb::Identity {
    return s.s2a_context.get_local_identity()
}

// PeerCertFingerprint returns the SHA256 hash of the peer certificate used in
// the S2A handshake.
export function (s: &S2AAuthInfo).peer_cert_fingerprint() -> [byte] {
    return s.s2a_context.get_peer_cert_fingerprint()
}

// LocalCertFingerprint returns the SHA256 hash of the local certificate used
// in the S2A handshake.
export function (s: &S2AAuthInfo).local_cert_fingerprint() -> [byte] {
    return s.s2a_context.get_local_cert_fingerprint()
}

// IsHandshakeResumed returns true if a cached session was used to resume
// the handshake.
export function (s: &S2AAuthInfo).is_handshake_resumed() -> boolean {
    return s.s2a_context.get_is_handshake_resumed()
}

// SecurityLevel returns the security level of the connection.
export function (s: &S2AAuthInfo).security_level() -> credentials::SecurityLevel {
    return s.common_auth_info.security_level
}
