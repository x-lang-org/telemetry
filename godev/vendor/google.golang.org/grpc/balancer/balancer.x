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

// Package balancer defines APIs for load balancing in gRPC.
// All APIs in this package are experimental.

module balancer

import context
import encoding.json
import errors
import net
import strings
import "google.golang.org/grpc/channelz"
import "google.golang.org/grpc/connectivity"
import "google.golang.org/grpc/credentials"
import "google.golang.org/grpc/experimental/stats" as estats
import "google.golang.org/grpc/grpclog"
import "google.golang.org/grpc/internal"
import "google.golang.org/grpc/internal/envconfig"
import "google.golang.org/grpc/metadata"
import "google.golang.org/grpc/resolver"
import "google.golang.org/grpc/serviceconfig"

// m is a map from name to balancer builder.
let mutable m = ({string: Builder})::new()
let logger = grpclog::component("balancer")

// Register registers the balancer builder to the balancer map. b.Name
// will be used as the name registered with this builder. If the Builder
// implements ConfigParser, ParseConfig will be called when new service
// configs are received by the resolver, and the result will be provided to the
// Balancer in UpdateClientConnState.
//
// NOTE: this function must only be called during initialization time (i.e. in
// an init() function), and is not thread-safe. If multiple Balancers are
// registered with the same name, the one registered last will take effect.
export function register(b: Builder) {
    let mutable name = b.name()
    if not envconfig::case_sensitive_balancer_registries {
        name = strings::to_lower(name)
        if name != b.name() {
            logger.warningf("Balancer registered with name %q. grpc-go has switched to case sensitive balancer registries. GRPC_GO_EXPERIMENTAL_CASE_SENSITIVE_BALANCER_REGISTRIES env variable will be removed in release v1.82.0", b.name())
        }
    }
    m[name] = b
}

// unregisterForTesting deletes the balancer with the given name from the
// balancer map.
//
// This function is not thread-safe.
function unregister_for_testing(name: string) {
    m.remove(name)
}

function init() {
    internal::balancer_unregister = unregister_for_testing
}

// Get returns the resolver builder registered with the given name.
// Note that the compare is done in a case-sensitive fashion.
// If no builder is register with the name, nil will be returned.
export function get(mutable name: string) -> Builder {
    if not envconfig::case_sensitive_balancer_registries {
        let lower_name = strings::to_lower(name)
        if lower_name != name {
            logger.warningf("Balancer retrieved for name %q. grpc-go has switched to case sensitive balancer registries. GRPC_GO_EXPERIMENTAL_CASE_SENSITIVE_BALANCER_REGISTRIES env variable will be removed in release v1.82.0", name)
        }
        name = lower_name
    }
    {
        let (b, ok) = m[name]
        if ok {
            return b
        }
    }
    return nil
}

// NewSubConnOptions contains options to create new SubConn.
export struct NewSubConnOptions {
    export creds_bundle: credentials::Bundle `json:"CredsBundle" xml:"CredsBundle,xdefault"`,
    export health_check_enabled: boolean `json:"HealthCheckEnabled" xml:"HealthCheckEnabled,xdefault"`,
    export state_listener: (SubConnState) -> unit `json:"StateListener" xml:"StateListener,xdefault"`,
}

// State contains the balancer's state relevant to the gRPC ClientConn.
export struct State {
    export connectivity_state: connectivity::State `json:"ConnectivityState" xml:"ConnectivityState,xdefault"`,
    export picker: Picker `json:"Picker" xml:"Picker,xdefault"`,
}

// ClientConn represents a gRPC ClientConn.
//
// This interface is to be implemented by gRPC. Users should not need a
// brand new implementation of this interface. For the situations like
// testing, the new implementation should embed this interface. This allows
// gRPC to add new methods to this interface.
//
// NOTICE: This interface is intended to be implemented by gRPC, or intercepted
// by custom load balancing polices.  Users should not need their own complete
// implementation of this interface -- they should always delegate to a
// ClientConn passed to Builder.Build() by embedding it in their
// implementations. An embedded ClientConn must never be nil, or runtime panics
// will occur.
export interface ClientConn extends internal::EnforceClientConnEmbedding {
    function new_sub_conn([resolver::Address], NewSubConnOptions) -> (SubConn, Error)
    function remove_sub_conn(SubConn)
    function update_addresses(SubConn, [resolver::Address])
    function update_state(State)
    function resolve_now(resolver::ResolveNowOptions)
    function target() -> string
    function metrics_recorder() -> estats::MetricsRecorder
}

// BuildOptions contains additional information for Build.
export struct BuildOptions {
    export dial_creds: credentials::TransportCredentials `json:"DialCreds" xml:"DialCreds,xdefault"`,
    export creds_bundle: credentials::Bundle `json:"CredsBundle" xml:"CredsBundle,xdefault"`,
    export dialer: (context::Context, string) -> (net::Conn, Error) `json:"Dialer" xml:"Dialer,xdefault"`,
    export authority: string `json:"Authority" xml:"Authority,xdefault"`,
    export channelz_parent: channelz::Identifier `json:"ChannelzParent" xml:"ChannelzParent,xdefault"`,
    export custom_user_agent: string `json:"CustomUserAgent" xml:"CustomUserAgent,xdefault"`,
    export target: resolver::Target `json:"Target" xml:"Target,xdefault"`,
}

// Builder creates a balancer.
export interface Builder {
    function build(cc: ClientConn, opts: BuildOptions) -> Balancer
    function name() -> string
}

// ConfigParser parses load balancer configs.
export interface ConfigParser {
    function parse_config(load_balancing_config_json: json::RawMessage) -> (serviceconfig::LoadBalancingConfig, Error)
}

// PickInfo contains additional information for the Pick operation.
export struct PickInfo {
    export full_method_name: string `json:"FullMethodName" xml:"FullMethodName,xdefault"`,
    export ctx: context::Context `json:"Ctx" xml:"Ctx,xdefault"`,
}

// DoneInfo contains additional information for done.
export struct DoneInfo {
    export err: Error `json:"Err" xml:"Err,xdefault"`,
    export trailer: metadata::MD `json:"Trailer" xml:"Trailer,xdefault"`,
    export bytes_sent: boolean `json:"BytesSent" xml:"BytesSent,xdefault"`,
    export bytes_received: boolean `json:"BytesReceived" xml:"BytesReceived,xdefault"`,
    export server_load: any `json:"ServerLoad" xml:"ServerLoad,xdefault"`,
}

// ErrNoSubConnAvailable indicates no SubConn is available for pick().
// gRPC will block the RPC until a new picker is available via UpdateState().
export let err_no_sub_conn_available = errors::new("no SubConn is available")
// ErrTransientFailure indicates all SubConns are in TransientFailure.
// WaitForReady RPCs will block, non-WaitForReady RPCs will fail.
//
// Deprecated: return an appropriate error based on the last resolution or
// connection attempt instead.  The behavior is the same for any non-gRPC
// status error.
export let err_transient_failure = errors::new("all SubConns are in TransientFailure")

// PickResult contains information related to a connection chosen for an RPC.
export struct PickResult {
    export sub_conn: SubConn `json:"SubConn" xml:"SubConn,xdefault"`,
    export done: (DoneInfo) -> unit `json:"Done" xml:"Done,xdefault"`,
    export metadata: metadata::MD `json:"Metadata" xml:"Metadata,xdefault"`,
}

// TransientFailureError returns e.  It exists for backward compatibility and
// will be deleted soon.
//
// Deprecated: no longer necessary, picker errors are treated this way by
// default.
export function transient_failure_error(e: Error) -> Error {
    return e
}

// Picker is used by gRPC to pick a SubConn to send an RPC.
// Balancer is expected to generate a new picker from its snapshot every time its
// internal state has changed.
//
// The pickers used by gRPC can be updated by ClientConn.UpdateState().
export interface Picker {
    function pick(info: PickInfo) -> (PickResult, Error)
}

// Balancer takes input from gRPC, manages SubConns, and collects and aggregates
// the connectivity states.
//
// It also generates and updates the Picker used by gRPC to pick SubConns for RPCs.
//
// UpdateClientConnState, ResolverError, UpdateSubConnState, and Close are
// guaranteed to be called synchronously from the same goroutine.  There's no
// guarantee on picker.Pick, it may be called anytime.
export interface Balancer {
    function update_client_conn_state(ClientConnState) -> Error
    function resolver_error(Error)
    function update_sub_conn_state(SubConn, SubConnState)
    function close()
    function exit_idle()
}

// ExitIdler is an optional interface for balancers to implement.  If
// implemented, ExitIdle will be called when ClientConn.Connect is called, if
// the ClientConn is idle.  If unimplemented, ClientConn.Connect will cause
// all SubConns to connect.
//
// Deprecated: All balancers must implement this interface. This interface will
// be removed in a future release.
export interface ExitIdler {
    function exit_idle()
}

// ClientConnState describes the state of a ClientConn relevant to the
// balancer.
export struct ClientConnState {
    export resolver_state: resolver::State `json:"ResolverState" xml:"ResolverState,xdefault"`,
    export balancer_config: serviceconfig::LoadBalancingConfig `json:"BalancerConfig" xml:"BalancerConfig,xdefault"`,
}

// ErrBadResolverState may be returned by UpdateClientConnState to indicate a
// problem with the provided name resolver data.
export let err_bad_resolver_state = errors::new("bad resolver state")
