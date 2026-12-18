/*
 *
 * Copyright 2014 gRPC authors.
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

// Package peer defines various peer information associated with RPCs and
// corresponding utils.

module peer

import context
import fmt
import net
import strings
import "google.golang.org/grpc/credentials"

// Peer contains the information of the peer for an RPC, such as the address
// and authentication information.
export struct Peer {
    export addr: net::Addr `json:"Addr" xml:"Addr,xdefault"`,
    export local_addr: net::Addr `json:"LocalAddr" xml:"LocalAddr,xdefault"`,
    export auth_info: credentials::AuthInfo `json:"AuthInfo" xml:"AuthInfo,xdefault"`,
}

// String ensures the Peer types implements the Stringer interface in order to
// allow to print a context with a peerKey value effectively.
export function (p: &Peer).string() -> string {
    if p == nil {
        return "Peer<nil>"
    }
    let sb = &strings::Builder {}
    sb.write_string("Peer{")
    if p.addr != nil {
        fmt::fprintf(sb, "Addr: '%s', ", p.addr.string())
    } else {
        fmt::fprintf(sb, "Addr: <nil>, ")
    }
    if p.local_addr != nil {
        fmt::fprintf(sb, "LocalAddr: '%s', ", p.local_addr.string())
    } else {
        fmt::fprintf(sb, "LocalAddr: <nil>, ")
    }
    if p.auth_info != nil {
        fmt::fprintf(sb, "AuthInfo: '%s'", p.auth_info.auth_type())
    } else {
        fmt::fprintf(sb, "AuthInfo: <nil>")
    }
    sb.write_string("}")
    return sb.string()
}

struct PeerKey {
}

// NewContext creates a new context with peer information attached.
export function new_context(ctx: context::Context, p: &Peer) -> context::Context {
    return context::with_value(ctx, PeerKey {}, p)
}

// FromContext returns the peer information in ctx if it exists.
export function from_context(ctx: context::Context) -> (&Peer, boolean) {
    let mutable p: &Peer = nil
    _ = p
    let mutable ok: boolean = false
    _ = ok
    (p, ok) = assert_as<&Peer>(ctx.value(PeerKey {}))
    return (p, ok)
}
