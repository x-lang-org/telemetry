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
import crypto.tls
import errors
import sync
import "github.com/google/s2a-go/fallback"
import "github.com/google/s2a-go/stream"
import "google.golang.org/grpc/credentials"
import "github.com/google/s2a-go/internal/proto/common_go_proto" as s2apb

// Identity is the interface for S2A identities.
export interface Identity {
    function name() -> string
}

struct SpiffeID {
    spiffe_id: string,
}

export function (s: &SpiffeID).name() -> string {
    return s.spiffe_id
}

// NewSpiffeID creates a SPIFFE ID from id.
export function new_spiffe_id(id: string) -> Identity {
    return &SpiffeID { spiffe_id: id }
}

struct Hostname {
    hostname: string,
}

export function (h: &Hostname).name() -> string {
    return h.hostname
}

// NewHostname creates a hostname from name.
export function new_hostname(name: string) -> Identity {
    return &Hostname { hostname: name }
}

struct Uid {
    uid: string,
}

export function (h: &Uid).name() -> string {
    return h.uid
}

// NewUID creates a UID from name.
export function new_uid(name: string) -> Identity {
    return &Uid { uid: name }
}

// VerificationModeType specifies the mode that S2A must use to verify the peer
// certificate chain.
export type VerificationModeType = integer

// Three types of verification modes.
export const UNSPECIFIED = 0
export const CONNECT_TO_GOOGLE = 1
export const SPIFFE = 2

// ClientOptions contains the client-side options used to establish a secure
// channel using the S2A handshaker service.
export struct ClientOptions {
    export target_identities: [Identity] `json:"TargetIdentities" xml:"TargetIdentities,xdefault"`,
    export local_identity: Identity `json:"LocalIdentity" xml:"LocalIdentity,xdefault"`,
    export s2_a_address: string `json:"S2AAddress" xml:"S2AAddress,xdefault"`,
    export transport_creds: credentials::TransportCredentials `json:"TransportCreds" xml:"TransportCreds,xdefault"`,
    export ensure_process_session_tickets: &sync::WaitGroup `json:"EnsureProcessSessionTickets" xml:"EnsureProcessSessionTickets,xdefault"`,
    export enable_legacy_mode: boolean `json:"EnableLegacyMode" xml:"EnableLegacyMode,xdefault"`,
    export verification_mode: VerificationModeType `json:"VerificationMode" xml:"VerificationMode,xdefault"`,
    export fallback_opts: &FallbackOptions `json:"FallbackOpts" xml:"FallbackOpts,xdefault"`,
    get_s2_a_stream: (ctx: context::Context, s2av2_address: string) -> (stream::S2AStream, Error),
    server_authorization_policy: [byte],
}

// FallbackOptions prescribes the fallback logic that should be taken if the application fails to connect with S2A.
export struct FallbackOptions {
    export fallback_client_handshake_func: fallback::ClientHandshake `json:"FallbackClientHandshakeFunc" xml:"FallbackClientHandshakeFunc,xdefault"`,
    export fallback_dialer: &FallbackDialer `json:"FallbackDialer" xml:"FallbackDialer,xdefault"`,
}

// FallbackDialer contains a fallback tls.Dialer and a server address to connect to.
export struct FallbackDialer {
    export dialer: &tls::Dialer `json:"Dialer" xml:"Dialer,xdefault"`,
    export server_addr: string `json:"ServerAddr" xml:"ServerAddr,xdefault"`,
}

// DefaultClientOptions returns the default client options.
export function default_client_options(s2a_address: string) -> &ClientOptions {
    return &ClientOptions { s2_a_address: s2a_address, verification_mode: CONNECT_TO_GOOGLE }
}

// ServerOptions contains the server-side options used to establish a secure
// channel using the S2A handshaker service.
export struct ServerOptions {
    export local_identities: [Identity] `json:"LocalIdentities" xml:"LocalIdentities,xdefault"`,
    export s2_a_address: string `json:"S2AAddress" xml:"S2AAddress,xdefault"`,
    export transport_creds: credentials::TransportCredentials `json:"TransportCreds" xml:"TransportCreds,xdefault"`,
    export enable_legacy_mode: boolean `json:"EnableLegacyMode" xml:"EnableLegacyMode,xdefault"`,
    export verification_mode: VerificationModeType `json:"VerificationMode" xml:"VerificationMode,xdefault"`,
    get_s2_a_stream: (ctx: context::Context, s2av2_address: string) -> (stream::S2AStream, Error),
}

// DefaultServerOptions returns the default server options.
export function default_server_options(s2a_address: string) -> &ServerOptions {
    return &ServerOptions { s2_a_address: s2a_address, verification_mode: CONNECT_TO_GOOGLE }
}

function to_proto_identity(identity: Identity) -> (&s2apb::Identity, Error) {
    if identity == nil {
        return (nil, nil)
    }
    when identity is {
        &SpiffeID as id => {
            return (&s2apb::Identity { identity_oneof: &s2apb::Identity_SpiffeId { spiffe_id: id.name() } }, nil)
        }
        &Hostname as id => {
            return (&s2apb::Identity { identity_oneof: &s2apb::Identity_Hostname { hostname: id.name() } }, nil)
        }
        &Uid as id => {
            return (&s2apb::Identity { identity_oneof: &s2apb::Identity_Uid { uid: id.name() } }, nil)
        }
        _ => {
            return (nil, errors::new("unrecognized identity type"))
        }
    }
}
