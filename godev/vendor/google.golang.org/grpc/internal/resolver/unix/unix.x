/*
 *
 * Copyright 2020 gRPC authors.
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

// Package unix implements a resolver for unix targets.

module unix

import fmt
import "google.golang.org/grpc/internal/transport/networktype"
import "google.golang.org/grpc/resolver"

const UNIX_SCHEME = "unix"

const UNIX_ABSTRACT_SCHEME = "unix-abstract"

struct Builder {
    scheme_field: string,
}

export function (b: &Builder).build(target: resolver::Target, cc: resolver::ClientConn, _: resolver::BuildOptions) -> (resolver::Resolver, Error) {
    if target.url.host != "" {
        return (nil, fmt::errorf("invalid (non-empty) authority: %v", target.url.host))
    }
    let mutable endpoint = target.url.path
    if endpoint == "" {
        endpoint = target.url.opaque
    }
    let mutable addr = resolver::Address { addr: endpoint }
    if b.scheme_field == UNIX_ABSTRACT_SCHEME {
        addr.addr = "@" + addr.addr
    }
    cc.update_state(resolver::State { addresses: ([resolver::Address]) { networktype::set(addr, "unix") } })
    return (&NopResolver {}, nil)
}

export function (b: &Builder).scheme() -> string {
    return b.scheme_field
}

export function (b: &Builder).override_authority(_: resolver::Target) -> string {
    return "localhost"
}

struct NopResolver {
}

export function (self_recv: &NopResolver).resolve_now(_: resolver::ResolveNowOptions) {
}

export function (self_recv: &NopResolver).close() {
}

function init() {
    resolver::register(&Builder { scheme_field: UNIX_SCHEME })
    resolver::register(&Builder { scheme_field: UNIX_ABSTRACT_SCHEME })
}
