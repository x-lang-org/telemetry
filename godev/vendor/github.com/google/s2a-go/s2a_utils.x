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

module s2a

import context
import errors
import "github.com/google/s2a-go/internal/proto/common_go_proto" as commonpb
import "google.golang.org/grpc/credentials"
import "google.golang.org/grpc/peer"

// AuthInfo exposes security information from the S2A to the application.
export interface AuthInfo {
    function auth_type() -> string
    function application_protocol() -> string
    function tls_version() -> commonpb::TLSVersion
    function ciphersuite() -> commonpb::Ciphersuite
    function peer_identity() -> &commonpb::Identity
    function local_identity() -> &commonpb::Identity
    function peer_cert_fingerprint() -> [byte]
    function local_cert_fingerprint() -> [byte]
    function is_handshake_resumed() -> boolean
    function security_level() -> credentials::SecurityLevel
}

// AuthInfoFromPeer extracts the authinfo.S2AAuthInfo object from the given
// peer, if it exists. This API should be used by gRPC clients after
// obtaining a peer object using the grpc.Peer() CallOption.
export function auth_info_from_peer(p: &peer::Peer) -> (AuthInfo, Error) {
    let (s2a_auth_info, ok) = try_as<AuthInfo>(p.auth_info)
    if not ok {
        return (nil, errors::new("no S2AAuthInfo found in Peer"))
    }
    return (s2a_auth_info, nil)
}

// AuthInfoFromContext extracts the authinfo.S2AAuthInfo object from the given
// context, if it exists. This API should be used by gRPC server RPC handlers
// to get information about the peer. On the client-side, use the grpc.Peer()
// CallOption and the AuthInfoFromPeer function.
export function auth_info_from_context(ctx: context::Context) -> (AuthInfo, Error) {
    let (p, ok) = peer::from_context(ctx)
    if not ok {
        return (nil, errors::new("no Peer found in Context"))
    }
    return auth_info_from_peer(p)
}
