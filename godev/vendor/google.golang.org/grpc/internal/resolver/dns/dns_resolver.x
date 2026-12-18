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

// Package dns implements a dns resolver to be installed as the default resolver
// in grpc.

module dns

import context
import encoding.json
import fmt
import math.rand.v2 as rand
import net
import net.netip
import os
import strconv
import strings
import sync
import time
import "google.golang.org/grpc/balancer/grpclb/state" as grpclbstate
import "google.golang.org/grpc/grpclog"
import "google.golang.org/grpc/internal/backoff"
import "google.golang.org/grpc/internal/envconfig"
import "google.golang.org/grpc/internal/resolver/dns/internal"
import "google.golang.org/grpc/resolver"
import "google.golang.org/grpc/serviceconfig"

// EnableSRVLookups controls whether the DNS resolver attempts to fetch gRPCLB
// addresses from SRV records.  Must not be changed after init time.
export let enable_srv_lookups = false
// MinResolutionInterval is the minimum interval at which re-resolutions are
// allowed. This helps to prevent excessive re-resolution.
export let min_resolution_interval = 30 * time::SECOND
// ResolvingTimeout specifies the maximum duration for a DNS resolution request.
// If the timeout expires before a response is received, the request will be canceled.
//
// It is recommended to set this value at application startup. Avoid modifying this variable
// after initialization as it's not thread-safe for concurrent modification.
export let resolving_timeout = 30 * time::SECOND
let logger = grpclog::component("dns")

function init() {
    resolver::register(new_builder())
    internal::time_after_func = time::after
    internal::time_now_func = time::now
    internal::time_until_func = time::until
    internal::new_net_resolver = new_net_resolver
    internal::address_dialer = address_dialer
}

const DEFAULT_PORT = "443"
const DEFAULT_DNS_SVR_PORT = "53"
const GOLANG = "GO"
// txtPrefix is the prefix string to be prepended to the host name for txt
// record lookup.
const TXT_PREFIX = "_grpc_config."
// In DNS, service config is encoded in a TXT record via the mechanism
// described in RFC-1464 using the attribute name grpc_config.
const TXT_ATTRIBUTE = "grpc_config="

let address_dialer = function(address: string) -> (context::Context, string, string) -> (net::Conn, Error) {
    return function(ctx: context::Context, network: string, _: string) -> (net::Conn, Error) {
        let dialer: net::Dialer = net::Dialer {}
        return dialer.dial_context(ctx, network, address)
    }
}

let new_net_resolver = function(authority: string) -> (internal::NetResolver, Error) {
    if authority == "" {
        return (net::default_resolver, nil)
    }
    let (host, port, err) = parse_target(authority, DEFAULT_DNS_SVR_PORT)
    if err != nil {
        return (nil, err)
    }
    let authority_with_port = net::join_host_port(host, port)
    return (&net::Resolver { prefer_go: true, dial: internal::address_dialer(authority_with_port) }, nil)
}

// NewBuilder creates a dnsBuilder which is used to factory DNS resolvers.
export function new_builder() -> resolver::Builder {
    return &DnsBuilder {}
}

struct DnsBuilder {
}

// Build creates and starts a DNS resolver that watches the name resolution of
// the target.
export function (b: &DnsBuilder).build(target: resolver::Target, cc: resolver::ClientConn, opts: resolver::BuildOptions) -> (resolver::Resolver, Error) {
    let (host, port, mutable err) = parse_target(target.endpoint(), DEFAULT_PORT)
    if err != nil {
        return (nil, err)
    }
    {
        let (ip_addr, mutable err_1) = format_ip(host)
        if err_1 == nil {
            let addr = ([resolver::Address]) { resolver::Address { addr: ip_addr + ":" + port } }
            cc.update_state(resolver::State { addresses: addr, endpoints: ([resolver::Endpoint]) { resolver::Endpoint { addresses: addr } } })
            return (DeadResolver {}, nil)
        }
    }
    let (ctx, cancel) = context::with_cancel(context::background())
    let mutable d = &DnsResolver { host: host, port: port, ctx: ctx, cancel: cancel, cc: cc, rn: Channel<struct {}>::new(1), enable_service_config: envconfig::enable_txt_service_config and not opts.disable_service_config }
    (d.resolver, err) = internal::new_net_resolver(target.url.host)
    if err != nil {
        return (nil, err)
    }
    d.wg.add(1)
    concurrently { d.watcher() }
    return (d, nil)
}

// Scheme returns the naming scheme of this resolver builder, which is "dns".
export function (b: &DnsBuilder).scheme() -> string {
    return "dns"
}

// deadResolver is a resolver that does nothing.
struct DeadResolver {
}

export function (self_recv: DeadResolver).resolve_now(_: resolver::ResolveNowOptions) {
}

export function (self_recv: DeadResolver).close() {
}

// dnsResolver watches for the name resolution update for a non-IP target.
struct DnsResolver {
    host: string,
    port: string,
    resolver: internal::NetResolver,
    ctx: context::Context,
    cancel: context::CancelFunc,
    cc: resolver::ClientConn,
    rn: Channel<struct {}>,
    wg: sync::WaitGroup,
    enable_service_config: boolean,
}

// ResolveNow invoke an immediate resolution of the target that this
// dnsResolver watches.
export function (mutable d: &DnsResolver).resolve_now(_: resolver::ResolveNowOptions) {
    wait race {
        d.rn.send(struct {} {}) => {
        }
        _ => {
        }
    }
}

// Close closes the dnsResolver.
export function (d: &DnsResolver).close() {
    d.cancel()
    d.wg.wait()
}

function (d: &DnsResolver).watcher() {
    defer d.wg.done()
    let mutable backoff_index = 1
    loop {
        let (state, mutable err) = d.lookup()
        if err != nil {
            d.cc.report_error(err)
        } else {
            err = d.cc.update_state(*state)
        }
        let mutable next_resolution_time: time::Time = time::Time {}
        if err == nil {
            backoff_index = 1
            next_resolution_time = internal::time_now_func().add(min_resolution_interval)
            wait race {
                d.ctx.done().receive() => {
                    return
                }
                d.rn.receive() => {
                }
            }
        } else {
            next_resolution_time = internal::time_now_func().add(backoff::default_exponential.backoff(backoff_index))
            backoff_index += 1
        }
        wait race {
            d.ctx.done().receive() => {
                return
            }
            internal::time_after_func(internal::time_until_func(next_resolution_time)).receive() => {
            }
        }
    }
}

function (d: &DnsResolver).lookup_srv(ctx: context::Context) -> ([resolver::Address], Error) {
    if not enable_srv_lookups or (d.host == "metadata.google.internal.") {
        return (nil, nil)
    }
    let mutable new_addrs: [resolver::Address] = nil
    let (_, srvs, mutable err) = d.resolver.lookup_srv(ctx, "grpclb", "tcp", d.host)
    if err != nil {
        err = handle_dns_error(err, "SRV")
        return (nil, err)
    }
    for s in srvs {
        let (lb_addrs, mutable err_1) = d.resolver.lookup_host(ctx, s.target)
        if err_1 != nil {
            err_1 = handle_dns_error(err_1, "A")
            if err_1 == nil {
                continue
            }
            return (nil, err_1)
        }
        for a in lb_addrs {
            let (ip, mutable err_2) = format_ip(a)
            if err_2 != nil {
                return (nil, fmt::errorf("dns: error parsing A record IP address %v: %v", a, err_2))
            }
            let addr = ip + ":" + strconv::itoa((s.port as integer))
            new_addrs = new_addrs.appending(resolver::Address { addr: addr, server_name: s.target })
        }
    }
    return (new_addrs, nil)
}

function handle_dns_error(mutable err: Error, lookup_type: string) -> Error {
    let (dns_err, ok) = try_as<&net::DNSError>(err)
    if ok and not dns_err.is_timeout and not dns_err.is_temporary {
        return nil
    }
    if err != nil {
        err = fmt::errorf("dns: %v record lookup error: %v", lookup_type, err)
        logger.info(err)
    }
    return err
}

function (d: &DnsResolver).lookup_txt(ctx: context::Context) -> &serviceconfig::ParseResult {
    let (ss, mutable err) = d.resolver.lookup_txt(ctx, TXT_PREFIX + d.host)
    if err != nil {
        if envconfig::txt_err_ignore {
            return nil
        }
        {
            err = handle_dns_error(err, "TXT")
            if err != nil {
                return &serviceconfig::ParseResult { err: err }
            }
        }
        return nil
    }
    let mutable res: string = ""
    for s in ss {
        res += s
    }
    if not strings::has_prefix(res, TXT_ATTRIBUTE) {
        logger.warningf("dns: TXT record %v missing %v attribute", res, TXT_ATTRIBUTE)
        return nil
    }
    let sc = canarying_sc(strings::trim_prefix(res, TXT_ATTRIBUTE))
    return d.cc.parse_service_config(sc)
}

function (d: &DnsResolver).lookup_host(ctx: context::Context) -> ([resolver::Address], Error) {
    let (addrs, mutable err) = d.resolver.lookup_host(ctx, d.host)
    if err != nil {
        err = handle_dns_error(err, "A")
        return (nil, err)
    }
    let mutable new_addrs = ([resolver::Address])::with_capacity(addrs.length())
    for a in addrs {
        let (ip, mutable err_1) = format_ip(a)
        if err_1 != nil {
            return (nil, fmt::errorf("dns: error parsing A record IP address %v: %v", a, err_1))
        }
        let addr = ip + ":" + d.port
        new_addrs = new_addrs.appending(resolver::Address { addr: addr })
    }
    return (new_addrs, nil)
}

function (d: &DnsResolver).lookup() -> (&resolver::State, Error) {
    let (ctx, cancel) = context::with_timeout(d.ctx, resolving_timeout)
    defer cancel()
    let (srv, srv_err) = d.lookup_srv(ctx)
    let (addrs, host_err) = d.lookup_host(ctx)
    if (host_err != nil) and ((srv_err != nil) or (srv.length() == 0)) {
        return (nil, host_err)
    }
    let mutable eps = ([resolver::Endpoint])::with_capacity(addrs.length())
    for addr in addrs {
        eps = eps.appending(resolver::Endpoint { addresses: ([resolver::Address]) { addr } })
    }
    let mutable state = resolver::State { addresses: addrs, endpoints: eps }
    if srv.length() > 0 {
        state = grpclbstate::set(state, &grpclbstate::State { balancer_addresses: srv })
    }
    if d.enable_service_config {
        state.service_config = d.lookup_txt(ctx)
    }
    return (&state, nil)
}

// formatIP returns an error if addr is not a valid textual representation of
// an IP address. If addr is an IPv4 address, return the addr and error = nil.
// If addr is an IPv6 address, return the addr enclosed in square brackets and
// error = nil.
function format_ip(addr: string) -> (string, Error) {
    let (ip, err) = netip::parse_addr(addr)
    if err != nil {
        return ("", err)
    }
    if ip.is4() {
        return (addr, nil)
    }
    return ("[" + addr + "]", nil)
}

// parseTarget takes the user input target string and default port, returns
// formatted host and port info. If target doesn't specify a port, set the port
// to be the defaultPort. If target is in IPv6 format and host-name is enclosed
// in square brackets, brackets are stripped when setting the host.
// examples:
// target: "www.google.com" defaultPort: "443" returns host: "www.google.com", port: "443"
// target: "ipv4-host:80" defaultPort: "443" returns host: "ipv4-host", port: "80"
// target: "[ipv6-host]" defaultPort: "443" returns host: "ipv6-host", port: "443"
// target: ":80" defaultPort: "443" returns host: "localhost", port: "80"
function parse_target(target: string, default_port: string) -> (string, string, Error) {
    let mutable host: string = ""
    _ = host
    let mutable port: string = ""
    _ = port
    let mutable err: Error = nil
    _ = err
    if target == "" {
        return ("", "", internal::err_missing_addr)
    }
    {
        let (_, mutable err_1) = netip::parse_addr(target)
        if err_1 == nil {
            return (target, default_port, nil)
        }
    }
    {
        (host, port, err) = net::split_host_port(target)
        if err == nil {
            if port == "" {
                return ("", "", internal::err_ends_with_colon)
            }
            if host == "" {
                host = "localhost"
            }
            return (host, port, nil)
        }
    }
    {
        (host, port, err) = net::split_host_port(target + ":" + default_port)
        if err == nil {
            return (host, port, nil)
        }
    }
    return ("", "", fmt::errorf("invalid target address %v, error info: %v", target, err))
}

struct RawChoice {
    export client_language: &[string] `json:"clientLanguage,omitempty" xml:"ClientLanguage,xdefault"`,
    export percentage: &integer `json:"percentage,omitempty" xml:"Percentage,xdefault"`,
    export client_host_name: &[string] `json:"clientHostName,omitempty" xml:"ClientHostName,xdefault"`,
    export service_config: &json::RawMessage `json:"serviceConfig,omitempty" xml:"ServiceConfig,xdefault"`,
}

function contains_string(a: &[string], b: string) -> boolean {
    if a == nil {
        return true
    }
    for c in *a {
        if c == b {
            return true
        }
    }
    return false
}

function chosen_by_percentage(a: &integer) -> boolean {
    if a == nil {
        return true
    }
    return (rand::int_n(100) + 1) <= *a
}

function canarying_sc(js: string) -> string {
    if js == "" {
        return ""
    }
    let rcs: [RawChoice] = nil
    let mutable err = json::unmarshal((js as [byte]), &rcs)
    if err != nil {
        logger.warningf("dns: error parsing service config json: %v", err)
        return ""
    }
    let (cli_hostname, _tmp) = os::hostname()
    err = _tmp
    if err != nil {
        logger.warningf("dns: error getting client hostname: %v", err)
        return ""
    }
    let mutable sc: string = ""
    for c in rcs {
        if not contains_string(c.client_language, GOLANG) or not chosen_by_percentage(c.percentage) or not contains_string(c.client_host_name, cli_hostname) or (c.service_config == nil) {
            continue
        }
        sc = ((*c.service_config) as string)
        break
    }
    return sc
}
