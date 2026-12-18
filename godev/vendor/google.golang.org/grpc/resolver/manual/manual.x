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

// Package manual defines a resolver that can be used to manually send resolved
// addresses to ClientConn.

module manual

import sync
import "google.golang.org/grpc/resolver"

// NewBuilderWithScheme creates a new manual resolver builder with the given
// scheme. Every instance of the manual resolver may only ever be used with a
// single grpc.ClientConn. Otherwise, bad things will happen.
export function new_builder_with_scheme(scheme: string) -> &Resolver {
    return &Resolver { build_callback: function(_: resolver::Target, _: resolver::ClientConn, _: resolver::BuildOptions) {
    }, update_state_callback: function(_: Error) {
    }, resolve_now_callback: function(_: resolver::ResolveNowOptions) {
    }, close_callback: function() {
    }, scheme_field: scheme }
}

// Resolver is also a resolver builder.
// It's build() function always returns itself.
export struct Resolver {
    export build_callback: (resolver::Target, resolver::ClientConn, resolver::BuildOptions) -> unit `json:"BuildCallback" xml:"BuildCallback,xdefault"`,
    export update_state_callback: (err: Error) -> unit `json:"UpdateStateCallback" xml:"UpdateStateCallback,xdefault"`,
    export resolve_now_callback: (resolver::ResolveNowOptions) -> unit `json:"ResolveNowCallback" xml:"ResolveNowCallback,xdefault"`,
    export close_callback: () -> unit `json:"CloseCallback" xml:"CloseCallback,xdefault"`,
    scheme_field: string,
    mu: sync::Mutex,
    cc_field: resolver::ClientConn,
    last_seen_state: &resolver::State,
}

// InitialState adds initial state to the resolver so that UpdateState doesn't
// need to be explicitly called after Dial.
export function (mutable r: &Resolver).initial_state(s: resolver::State) {
    r.last_seen_state = &s
}

// Build returns itself for Resolver, because it's both a builder and a resolver.
export function (mutable r: &Resolver).build(target: resolver::Target, cc: resolver::ClientConn, opts: resolver::BuildOptions) -> (resolver::Resolver, Error) {
    r.mu.lock()
    defer r.mu.unlock()
    r.build_callback(target, cc, opts)
    r.cc_field = cc
    if r.last_seen_state != nil {
        let err = r.cc_field.update_state(*r.last_seen_state)
        concurrently { r.update_state_callback(err) }
    }
    return (r, nil)
}

// Scheme returns the manual resolver's scheme.
export function (r: &Resolver).scheme() -> string {
    return r.scheme_field
}

// ResolveNow is a noop for Resolver.
export function (r: &Resolver).resolve_now(o: resolver::ResolveNowOptions) {
    r.resolve_now_callback(o)
}

// Close is a noop for Resolver.
export function (r: &Resolver).close() {
    r.close_callback()
}

// UpdateState calls UpdateState(s) on the channel.  If the resolver has not
// been Built before, this instead sets the initial state of the resolver, like
// InitialState.
export function (mutable r: &Resolver).update_state(s: resolver::State) {
    r.mu.lock()
    defer r.mu.unlock()
    r.last_seen_state = &s
    if r.cc_field == nil {
        return
    }
    let err = r.cc_field.update_state(s)
    r.update_state_callback(err)
}

// CC returns r's ClientConn when r was last Built.  Panics if the resolver has
// not been Built before.
export function (r: &Resolver).cc() -> resolver::ClientConn {
    r.mu.lock()
    defer r.mu.unlock()
    if r.cc_field == nil {
        panic("Manual resolver instance has not yet been built.")
    }
    return r.cc_field
}
