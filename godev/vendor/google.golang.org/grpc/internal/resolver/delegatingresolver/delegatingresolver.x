/*
 *
 * Copyright 2024 gRPC authors.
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

// Package delegatingresolver implements a resolver capable of resolving both
// target URIs and proxy addresses.

module delegatingresolver

import fmt
import net
import net.http
import net.url
import sync
import "google.golang.org/grpc/grpclog"
import "google.golang.org/grpc/internal/envconfig"
import "google.golang.org/grpc/internal/proxyattributes"
import "google.golang.org/grpc/internal/transport"
import "google.golang.org/grpc/internal/transport/networktype"
import "google.golang.org/grpc/resolver"
import "google.golang.org/grpc/serviceconfig"

let logger = grpclog::component("delegating-resolver")
// HTTPSProxyFromEnvironment will be overwritten in the tests
export let https_proxy_from_environment = http::proxy_from_environment

const DEFAULT_PORT = "443"

// delegatingResolver manages both target URI and proxy address resolution by
// delegating these tasks to separate child resolvers. Essentially, it acts as
// an intermediary between the gRPC ClientConn and the child resolvers.
//
// It implements the [resolver.Resolver] interface.
struct DelegatingResolver {
    target: resolver::Target,
    cc: resolver::ClientConn,
    proxy_url: &url::URL,
    mu: sync::Mutex,
    target_resolver_state: &resolver::State,
    proxy_addrs: [resolver::Address],
    child_mu: sync::Mutex,
    target_resolver: resolver::Resolver,
    proxy_resolver: resolver::Resolver,
}

// nopResolver is a resolver that does nothing.
struct NopResolver {
}

export function (self_recv: NopResolver).resolve_now(_: resolver::ResolveNowOptions) {
}

export function (self_recv: NopResolver).close() {
}

// proxyURLForTarget determines the proxy URL for the given address based on the
// environment. It can return the following:
//   - nil URL, nil error: No proxy is configured or the address is excluded
//     using the `NO_PROXY` environment variable or if req.URL.Host is
//     "localhost" (with or without // a port number)
//   - nil URL, non-nil error: An error occurred while retrieving the proxy URL.
//   - non-nil URL, nil error: A proxy is configured, and the proxy URL was
//     retrieved successfully without any errors.
function proxy_url_for_target(address: string) -> (&url::URL, Error) {
    let req = &http::Request { url: &url::URL { scheme: "https", host: address } }
    return https_proxy_from_environment(req)
}

// New creates a new delegating resolver that can create up to two child
// resolvers:
//   - one to resolve the proxy address specified using the supported
//     environment variables. This uses the registered resolver for the "dns"
//     scheme. It is lazily built when a target resolver update contains at least
//     one TCP address.
//   - one to resolve the target URI using the resolver specified by the scheme
//     in the target URI or specified by the user using the WithResolvers dial
//     option. As a special case, if the target URI's scheme is "dns" and a
//     proxy is specified using the supported environment variables, the target
//     URI's path portion is used as the resolved address unless target
//     resolution is enabled using the dial option.
export function new(target: resolver::Target, cc: resolver::ClientConn, opts: resolver::BuildOptions, target_resolver_builder: resolver::Builder, target_resolution_enabled: boolean) -> (resolver::Resolver, Error) {
    let mutable r = &DelegatingResolver { target: target, cc: cc, proxy_resolver: NopResolver {}, target_resolver: NopResolver {} }
    let mutable addr = target.endpoint()
    let mutable err: Error = nil
    if (target.url.scheme == "dns") and not target_resolution_enabled and envconfig::enable_default_port_for_proxy_target {
        (addr, err) = parse_target(addr)
        if err != nil {
            return (nil, fmt::errorf("delegating_resolver: invalid target address %q: %v", target.endpoint(), err))
        }
    }
    (r.proxy_url, err) = proxy_url_for_target(addr)
    if err != nil {
        return (nil, fmt::errorf("delegating_resolver: failed to determine proxy URL for target %q: %v", target, err))
    }
    if r.proxy_url == nil {
        return target_resolver_builder.build(target, cc, opts)
    }
    if logger.v(2) {
        logger.infof("Proxy URL detected : %s", r.proxy_url)
    }
    r.child_mu.lock()
    defer r.child_mu.unlock()
    if (target.url.scheme == "dns") and not target_resolution_enabled {
        r.target_resolver_state = &resolver::State { addresses: ([resolver::Address]) { resolver::Address { addr: addr } }, endpoints: ([resolver::Endpoint]) { resolver::Endpoint { addresses: ([resolver::Address]) { resolver::Address { addr: addr } } } } }
        r.update_target_resolver_state(*r.target_resolver_state)
        return (r, nil)
    }
    let wcc = &WrappingClientConn { state_listener: r.update_target_resolver_state, parent: r }
    {
        (r.target_resolver, err) = target_resolver_builder.build(target, wcc, opts)
        if err != nil {
            return (nil, fmt::errorf("delegating_resolver: unable to build the resolver for target %s: %v", target, err))
        }
    }
    return (r, nil)
}

// proxyURIResolver creates a resolver for resolving proxy URIs using the "dns"
// scheme. It adjusts the proxyURL to conform to the "dns:///" format and builds
// a resolver with a wrappingClientConn to capture resolved addresses.
function (r: &DelegatingResolver).proxy_uri_resolver(opts: resolver::BuildOptions) -> (resolver::Resolver, Error) {
    let proxy_builder = resolver::get("dns")
    if proxy_builder == nil {
        panic("delegating_resolver: resolver for proxy not found for scheme dns")
    }
    let mutable url_1 = *r.proxy_url
    url_1.scheme = "dns"
    url_1.path = "/" + r.proxy_url.host
    url_1.host = ""
    let proxy_target = resolver::Target { url: url_1 }
    let wcc = &WrappingClientConn { state_listener: r.update_proxy_resolver_state, parent: r }
    return proxy_builder.build(proxy_target, wcc, opts)
}

export function (r: &DelegatingResolver).resolve_now(o: resolver::ResolveNowOptions) {
    r.child_mu.lock()
    defer r.child_mu.unlock()
    r.target_resolver.resolve_now(o)
    r.proxy_resolver.resolve_now(o)
}

export function (mutable r: &DelegatingResolver).close() {
    r.child_mu.lock()
    defer r.child_mu.unlock()
    r.target_resolver.close()
    r.target_resolver = nil
    r.proxy_resolver.close()
    r.proxy_resolver = nil
}

function needs_proxy_resolver(state: &resolver::State) -> boolean {
    for addr in state.addresses {
        if not skip_proxy(addr) {
            return true
        }
    }
    for endpoint in state.endpoints {
        for addr_1 in endpoint.addresses {
            if not skip_proxy(addr_1) {
                return true
            }
        }
    }
    return false
}

// parseTarget takes a target string and ensures it is a valid "host:port" target.
//
// It does the following:
//  1. If the target already has a port (e.g., "host:port", "[ipv6]:port"),
//     it is returned as is.
//  2. If the host part is empty (e.g., ":80"), it defaults to "localhost",
//     returning "localhost:80".
//  3. If the target is missing a port (e.g., "host", "ipv6"), the defaultPort
//     is added.
//
// An error is returned for empty targets or targets with a trailing colon
// but no port (e.g., "host:").
function parse_target(target: string) -> (string, Error) {
    if target == "" {
        return ("", fmt::errorf("missing address"))
    }
    let (mutable host, port, err) = net::split_host_port(target)
    if err != nil {
        return (net::join_host_port(target, DEFAULT_PORT), nil)
    }
    if port == "" {
        return ("", fmt::errorf("missing port after port-separator colon"))
    }
    if host == "" {
        host = "localhost"
    }
    return (net::join_host_port(host, port), nil)
}

function skip_proxy(address: resolver::Address) -> boolean {
    let (mutable network_type, ok) = networktype::get(address)
    if not ok {
        (network_type, _) = transport::parse_dial_target(address.addr)
    }
    if network_type != "tcp" {
        return true
    }
    let req = &http::Request { url: &url::URL { scheme: "https", host: address.addr } }
    let (url_1, err) = https_proxy_from_environment(req)
    if (err != nil) or (url_1 == nil) {
        return true
    }
    return false
}

// updateClientConnStateLocked constructs a combined list of addresses by
// pairing each proxy address with every target address of type TCP. For each
// pair, it creates a new [resolver.Address] using the proxy address and
// attaches the corresponding target address and user info as attributes. Target
// addresses that are not of type TCP are appended to the list as-is. The
// function returns nil if either resolver has not yet provided an update, and
// returns the result of ClientConn.UpdateState once both resolvers have
// provided at least one update.
function (r: &DelegatingResolver).update_client_conn_state_locked() -> Error {
    if (r.target_resolver_state == nil) or (r.proxy_addrs == nil) {
        return nil
    }
    let mutable proxy_addr: resolver::Address = resolver::Address {}
    if r.proxy_addrs.length() == 1 {
        proxy_addr = r.proxy_addrs[0]
    } else {
        proxy_addr = resolver::Address { addr: r.proxy_url.host }
    }
    let mutable addresses: [resolver::Address] = nil
    for target_addr in (*r.target_resolver_state).addresses {
        if skip_proxy(target_addr) {
            addresses = addresses.appending(target_addr)
            continue
        }
        addresses = addresses.appending(proxyattributes::set(proxy_addr, proxyattributes::Options { user: r.proxy_url.user, connect_addr: target_addr.addr }))
    }
    let mutable endpoints: [resolver::Endpoint] = nil
    for endpt in (*r.target_resolver_state).endpoints {
        let mutable addrs: [resolver::Address] = nil
        for target_addr_1 in endpt.addresses {
            if skip_proxy(target_addr_1) {
                addrs = addrs.appending(target_addr_1)
                continue
            }
            for proxy_addr_1 in r.proxy_addrs {
                addrs = addrs.appending(proxyattributes::set(proxy_addr_1, proxyattributes::Options { user: r.proxy_url.user, connect_addr: target_addr_1.addr }))
            }
        }
        endpoints = endpoints.appending(resolver::Endpoint { addresses: addrs })
    }
    let mutable cur_state = *r.target_resolver_state
    cur_state.addresses = addresses
    cur_state.endpoints = endpoints
    return r.cc.update_state(cur_state)
}

// updateProxyResolverState updates the proxy resolver state by storing proxy
// addresses and endpoints, marking the resolver as ready, and triggering a
// state update if both proxy and target resolvers are ready. If the ClientConn
// returns a non-nil error, it calls `ResolveNow()` on the target resolver.  It
// is a StateListener function of wrappingClientConn passed to the proxy
// resolver.
function (mutable r: &DelegatingResolver).update_proxy_resolver_state(state: resolver::State) -> Error {
    r.mu.lock()
    defer r.mu.unlock()
    if logger.v(2) {
        logger.infof("Addresses received from proxy resolver: %s", state.addresses)
    }
    if state.endpoints.length() > 0 {
        r.proxy_addrs = ([resolver::Address])::with_capacity(state.endpoints.length())
        for endpoint in state.endpoints {
            r.proxy_addrs = r.proxy_addrs.extend(endpoint.addresses)
        }
    } else if state.addresses != nil {
        r.proxy_addrs = state.addresses
    } else {
        r.proxy_addrs = ([resolver::Address])::with_length(0)
    }
    let err = r.update_client_conn_state_locked()
    if err != nil {
        concurrently { function() {
            r.child_mu.lock()
            defer r.child_mu.unlock()
            if r.target_resolver != nil {
                r.target_resolver.resolve_now(resolver::ResolveNowOptions {})
            }
        }() }
    }
    return err
}

// updateTargetResolverState is the StateListener function provided to the
// target resolver via wrappingClientConn. It updates the resolver state and
// marks the target resolver as ready. If the update includes at least one TCP
// address and the proxy resolver has not yet been constructed, it initializes
// the proxy resolver. A combined state update is triggered once both resolvers
// are ready. If all addresses are non-TCP, it proceeds without waiting for the
// proxy resolver. If ClientConn.UpdateState returns a non-nil error,
// ResolveNow() is called on the proxy resolver.
function (mutable r: &DelegatingResolver).update_target_resolver_state(state: resolver::State) -> Error {
    r.mu.lock()
    defer r.mu.unlock()
    if logger.v(2) {
        logger.infof("Addresses received from target resolver: %v", state.addresses)
    }
    r.target_resolver_state = &state
    if not needs_proxy_resolver(r.target_resolver_state) {
        return r.cc.update_state(*r.target_resolver_state)
    }
    if r.proxy_addrs.length() == 0 {
        concurrently { function() {
            r.child_mu.lock()
            defer r.child_mu.unlock()
            {
                let (_, ok) = try_as<NopResolver>(r.proxy_resolver)
                if not ok {
                    return
                }
            }
            let (proxy_resolver, err) = r.proxy_uri_resolver(resolver::BuildOptions {})
            if err != nil {
                r.cc.report_error(fmt::errorf("delegating_resolver: unable to build the proxy resolver: %v", err))
                return
            }
            r.proxy_resolver = proxy_resolver
        }() }
    }
    let err_1 = r.update_client_conn_state_locked()
    if err_1 != nil {
        concurrently { function() {
            r.child_mu.lock()
            defer r.child_mu.unlock()
            if r.proxy_resolver != nil {
                r.proxy_resolver.resolve_now(resolver::ResolveNowOptions {})
            }
        }() }
    }
    return nil
}

// wrappingClientConn serves as an intermediary between the parent ClientConn
// and the child resolvers created here. It implements the resolver.ClientConn
// interface and is passed in that capacity to the child resolvers.
struct WrappingClientConn {
    state_listener: (state: resolver::State) -> Error,
    parent: &DelegatingResolver,
}

// UpdateState receives resolver state updates and forwards them to the
// appropriate listener function (either for the proxy or target resolver).
export function (wcc: &WrappingClientConn).update_state(state: resolver::State) -> Error {
    return wcc.state_listener(state)
}

// ReportError intercepts errors from the child resolvers and passes them to
// ClientConn.
export function (wcc: &WrappingClientConn).report_error(err: Error) {
    wcc.parent.cc.report_error(err)
}

// NewAddress intercepts the new resolved address from the child resolvers and
// passes them to ClientConn.
export function (wcc: &WrappingClientConn).new_address(addrs: [resolver::Address]) {
    wcc.update_state(resolver::State { addresses: addrs })
}

// ParseServiceConfig parses the provided service config and returns an object
// that provides the parsed config.
export function (wcc: &WrappingClientConn).parse_service_config(service_config_json: string) -> &serviceconfig::ParseResult {
    return wcc.parent.cc.parse_service_config(service_config_json)
}
