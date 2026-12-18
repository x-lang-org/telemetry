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

module grpc

import context
import strings
import sync
import "google.golang.org/grpc/internal/channelz"
import "google.golang.org/grpc/internal/grpcsync"
import "google.golang.org/grpc/internal/pretty"
import "google.golang.org/grpc/internal/resolver/delegatingresolver"
import "google.golang.org/grpc/resolver"
import "google.golang.org/grpc/serviceconfig"

// ccResolverWrapper is a wrapper on top of cc for resolvers.
// It implements resolver.ClientConn interface.
struct CcResolverWrapper {
    cc: &ClientConn,
    ignore_service_config: boolean,
    serializer: &grpcsync::CallbackSerializer,
    serializer_cancel: context::CancelFunc,
    resolver: resolver::Resolver,
    mu: sync::Mutex,
    cur_state: resolver::State,
    closed: boolean,
}

// newCCResolverWrapper initializes the ccResolverWrapper.  It can only be used
// after calling start, which builds the resolver.
function new_cc_resolver_wrapper(cc: &ClientConn) -> &CcResolverWrapper {
    let (ctx, cancel) = context::with_cancel(cc.ctx)
    return &CcResolverWrapper { cc: cc, ignore_service_config: cc.dopts.disable_service_config, serializer: grpcsync::new_callback_serializer(ctx), serializer_cancel: cancel }
}

// start builds the name resolver using the resolver.Builder in cc and returns
// any error encountered.  It must always be the first operation performed on
// any newly created ccResolverWrapper, except that close may be called instead.
function (mutable ccr: &CcResolverWrapper).start() -> Error {
    let mutable err_ch = Channel<Error>::new()
    ccr.serializer.try_schedule(function(ctx: context::Context) {
        if ctx.err() != nil {
            err_ch.send(ctx.err())
            return
        }
        let opts = resolver::BuildOptions { disable_service_config: ccr.cc.dopts.disable_service_config, dial_creds: ccr.cc.dopts.copts.transport_credentials, creds_bundle: ccr.cc.dopts.copts.creds_bundle, dialer: ccr.cc.dopts.copts.dialer, authority: ccr.cc.authority, metrics_recorder: ccr.cc.metrics_recorder_list }
        let mutable err: Error = nil
        if (ccr.cc.dopts.copts.dialer != nil) or not ccr.cc.dopts.use_proxy {
            (ccr.resolver, err) = ccr.cc.resolver_builder.build(ccr.cc.parsed_target, ccr, opts)
        } else {
            (ccr.resolver, err) = delegatingresolver::new(ccr.cc.parsed_target, ccr, opts, ccr.cc.resolver_builder, ccr.cc.dopts.enable_local_dns_resolution)
        }
        err_ch.send(err)
    })
    return err_ch.receive()
}

function (ccr: &CcResolverWrapper).resolve_now_1(o: resolver::ResolveNowOptions) {
    ccr.serializer.try_schedule(function(ctx: context::Context) {
        if (ctx.err() != nil) or (ccr.resolver == nil) {
            return
        }
        ccr.resolver.resolve_now(o)
    })
}

// close initiates async shutdown of the wrapper.  To determine the wrapper has
// finished shutting down, the channel should block on ccr.serializer.Done()
// without cc.mu held.
function (mutable ccr: &CcResolverWrapper).close_1() {
    channelz::info(logger, ccr.cc.channelz, "Closing the name resolver")
    ccr.mu.lock()
    ccr.closed = true
    ccr.mu.unlock()
    ccr.serializer.try_schedule(function(_: context::Context) {
        if ccr.resolver == nil {
            return
        }
        ccr.resolver.close()
        ccr.resolver = nil
    })
    ccr.serializer_cancel()
}

// UpdateState is called by resolver implementations to report new state to gRPC
// which includes addresses and service config.
export function (mutable ccr: &CcResolverWrapper).update_state(mutable s: resolver::State) -> Error {
    ccr.cc.mu.lock()
    ccr.mu.lock()
    if ccr.closed {
        ccr.mu.unlock()
        ccr.cc.mu.unlock()
        return nil
    }
    if s.endpoints == nil {
        s.endpoints = addresses_to_endpoints(s.addresses)
    }
    ccr.add_channelz_trace_event(s)
    ccr.cur_state = s
    ccr.mu.unlock()
    return ccr.cc.update_resolver_state_and_unlock(s, nil)
}

// ReportError is called by resolver implementations to report errors
// encountered during name resolution to gRPC.
export function (ccr: &CcResolverWrapper).report_error(err: Error) {
    ccr.cc.mu.lock()
    ccr.mu.lock()
    if ccr.closed {
        ccr.mu.unlock()
        ccr.cc.mu.unlock()
        return
    }
    ccr.mu.unlock()
    channelz::warningf(logger, ccr.cc.channelz, "ccResolverWrapper: reporting error to cc: %v", err)
    ccr.cc.update_resolver_state_and_unlock(resolver::State {}, err)
}

// NewAddress is called by the resolver implementation to send addresses to
// gRPC.
export function (mutable ccr: &CcResolverWrapper).new_address(addrs: [resolver::Address]) {
    ccr.cc.mu.lock()
    ccr.mu.lock()
    if ccr.closed {
        ccr.mu.unlock()
        ccr.cc.mu.unlock()
        return
    }
    let s = resolver::State { addresses: addrs, service_config: ccr.cur_state.service_config, endpoints: addresses_to_endpoints(addrs) }
    ccr.add_channelz_trace_event(s)
    ccr.cur_state = s
    ccr.mu.unlock()
    ccr.cc.update_resolver_state_and_unlock(s, nil)
}

// ParseServiceConfig is called by resolver implementations to parse a JSON
// representation of the service config.
export function (ccr: &CcResolverWrapper).parse_service_config(sc_json: string) -> &serviceconfig::ParseResult {
    return parse_service_config(sc_json, ccr.cc.dopts.max_call_attempts)
}

// addChannelzTraceEvent adds a channelz trace event containing the new
// state received from resolver implementations.
function (ccr: &CcResolverWrapper).add_channelz_trace_event(s: resolver::State) {
    if not logger.v(2) and not channelz::is_on() {
        return
    }
    let mutable updates: [string] = nil
    let mutable old_sc: &ServiceConfig = nil
    let mutable new_sc: &ServiceConfig = nil
    let mutable old_ok: boolean = false
    let mutable new_ok: boolean = false
    if ccr.cur_state.service_config != nil {
        (old_sc, old_ok) = assert_as<&ServiceConfig>(ccr.cur_state.service_config.config)
    }
    if s.service_config != nil {
        (new_sc, new_ok) = assert_as<&ServiceConfig>(s.service_config.config)
    }
    if (old_ok != new_ok) or (old_ok and new_ok and (old_sc.raw_json_string != new_sc.raw_json_string)) {
        updates = updates.appending("service config updated")
    }
    if (ccr.cur_state.addresses.length() > 0) and (s.addresses.length() == 0) {
        updates = updates.appending("resolver returned an empty address list")
    } else if (ccr.cur_state.addresses.length() == 0) and (s.addresses.length() > 0) {
        updates = updates.appending("resolver returned new addresses")
    }
    channelz::infof(logger, ccr.cc.channelz, "Resolver state updated: %s (%v)", pretty::to_json(s), strings::join(updates, "; "))
}

function addresses_to_endpoints(addrs: [resolver::Address]) -> [resolver::Endpoint] {
    let mutable endpoints = ([resolver::Endpoint])::with_capacity(addrs.length())
    for a in addrs {
        let mutable ep = resolver::Endpoint { addresses: ([resolver::Address]) { a }, attributes: a.balancer_attributes }
        ep.addresses[0].balancer_attributes = nil
        endpoints = endpoints.appending(ep)
    }
    return endpoints
}
