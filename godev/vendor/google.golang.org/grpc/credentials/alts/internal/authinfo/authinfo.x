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

// Package authinfo provide authentication information returned by handshakers.

module authinfo

import "google.golang.org/grpc/credentials"
import "google.golang.org/grpc/credentials/alts/internal/proto/grpc_gcp" as altspb

let _: credentials::AuthInfo = (nil as (&AltsAuthInfo))

// altsAuthInfo exposes security information from the ALTS handshake to the
// application. altsAuthInfo is immutable and implements credentials.AuthInfo.
struct AltsAuthInfo {
    p: &altspb::AltsContext,
    export credentials::CommonAuthInfo,
}

// New returns a new altsAuthInfo object given handshaker results.
export function new(result: &altspb::HandshakerResult) -> credentials::AuthInfo {
    return new_auth_info(result)
}

function new_auth_info(result: &altspb::HandshakerResult) -> &AltsAuthInfo {
    return &AltsAuthInfo { p: &altspb::AltsContext { application_protocol: result.get_application_protocol(), record_protocol: result.get_record_protocol(), security_level: altspb::SECURITY_LEVEL_INTEGRITY_AND_PRIVACY, peer_service_account: result.get_peer_identity().get_service_account(), local_service_account: result.get_local_identity().get_service_account(), peer_rpc_versions: result.get_peer_rpc_versions(), peer_attributes: result.get_peer_identity().get_attributes() }, CommonAuthInfo: credentials::CommonAuthInfo { security_level: credentials::PRIVACY_AND_INTEGRITY } }
}

// AuthType identifies the context as providing ALTS authentication information.
export function (s: &AltsAuthInfo).auth_type() -> string {
    return "alts"
}

// ApplicationProtocol returns the context's application protocol.
export function (s: &AltsAuthInfo).application_protocol() -> string {
    return s.p.get_application_protocol()
}

// RecordProtocol returns the context's record protocol.
export function (s: &AltsAuthInfo).record_protocol() -> string {
    return s.p.get_record_protocol()
}

// SecurityLevel returns the context's security level.
export function (s: &AltsAuthInfo).security_level() -> altspb::SecurityLevel {
    return s.p.get_security_level()
}

// PeerServiceAccount returns the context's peer service account.
export function (s: &AltsAuthInfo).peer_service_account() -> string {
    return s.p.get_peer_service_account()
}

// LocalServiceAccount returns the context's local service account.
export function (s: &AltsAuthInfo).local_service_account() -> string {
    return s.p.get_local_service_account()
}

// PeerRPCVersions returns the context's peer RPC versions.
export function (s: &AltsAuthInfo).peer_rpc_versions() -> &altspb::RpcProtocolVersions {
    return s.p.get_peer_rpc_versions()
}

// PeerAttributes returns the context's peer attributes.
export function (s: &AltsAuthInfo).peer_attributes() -> {string: string} {
    return s.p.get_peer_attributes()
}
