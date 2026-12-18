/*
 *
 * Copyright 2017 gRPC authors.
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

// Package passthrough implements a pass-through resolver. It sends the target
// name without scheme back to gRPC as resolved address.

module passthrough

import errors
import "google.golang.org/grpc/resolver"

const SCHEME = "passthrough"

struct PassthroughBuilder {
}

export function (self_recv: &PassthroughBuilder).build(target: resolver::Target, cc: resolver::ClientConn, opts: resolver::BuildOptions) -> (resolver::Resolver, Error) {
    if (target.endpoint() == "") and (opts.dialer == nil) {
        return (nil, errors::new("passthrough: received empty target in Build()"))
    }
    let r = &PassthroughResolver { target: target, cc: cc }
    r.start()
    return (r, nil)
}

export function (self_recv: &PassthroughBuilder).scheme() -> string {
    return SCHEME
}

struct PassthroughResolver {
    target: resolver::Target,
    cc: resolver::ClientConn,
}

function (r: &PassthroughResolver).start() {
    r.cc.update_state(resolver::State { addresses: ([resolver::Address]) { resolver::Address { addr: r.target.endpoint() } } })
}

export function (self_recv: &PassthroughResolver).resolve_now(_: resolver::ResolveNowOptions) {
}

export function (self_recv: &PassthroughResolver).close() {
}

function init() {
    resolver::register(&PassthroughBuilder {})
}
