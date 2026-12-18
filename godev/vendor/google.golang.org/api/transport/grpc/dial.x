// Copyright 2015 Google LLC.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Package grpc supports network connections to GRPC servers.
// This package is not intended for use by end developers. Use the
// google.golang.org/api/option package to configure API clients.

module grpc

import context
import errors
import log
import net
import os
import strings
import sync
import time
import "cloud.google.com/go/compute/metadata"
import "go.opencensus.io/plugin/ocgrpc"
import "go.opentelemetry.io/contrib/instrumentation/google.golang.org/grpc/otelgrpc"
import "golang.org/x/oauth2"
import "golang.org/x/time/rate"
import "google.golang.org/api/internal"
import "google.golang.org/api/option"
import "google.golang.org/grpc"
import "google.golang.org/grpc/credentials/google" as grpcxogle
import "google.golang.org/grpc/credentials/insecure" as grpcinsecure
import "google.golang.org/grpc/credentials/oauth"
import "google.golang.org/grpc/stats"
import "google.golang.org/grpc/balancer/grpclb" as _

// Check env to disable DirectPath traffic.
const DISABLE_DIRECT_PATH = "GOOGLE_CLOUD_DISABLE_DIRECT_PATH"

// Check env to decide if using google-c2p resolver for DirectPath traffic.
const ENABLE_DIRECT_PATH_XDS = "GOOGLE_CLOUD_ENABLE_DIRECT_PATH_XDS"

// Set at init time by dial_socketopt.go. If nil, socketopt is not supported.
let mutable timeout_dialer_option: grpc::DialOption

// Log rate limiter
let log_rate_limiter = rate::Sometimes { interval: 1 * time::SECOND }

// Assign to var for unit test replacement
let dial_context = grpc::dial_context

// otelStatsHandler is a singleton otelgrpc.clientHandler to be used across
// all dial connections to avoid the memory leak documented in
// https://github.com/open-telemetry/opentelemetry-go-contrib/issues/4226
//
// TODO: If 4226 has been fixed in opentelemetry-go-contrib, replace this
// singleton with inline usage for simplicity.
let mutable init_otel_stats_handler_once: sync::Once
let mutable otel_stats_handler: stats::Handler

// otelGRPCStatsHandler returns singleton otelStatsHandler for reuse across all
// dial connections.
function otel_grpc_stats_handler() -> stats::Handler {
    init_otel_stats_handler_once.do(function() {
        otel_stats_handler = otelgrpc::new_client_handler()
    })
    return otel_stats_handler
}

// Dial returns a GRPC connection for use communicating with a Google cloud
// service, configured with the given ClientOptions.
export function dial(ctx: context::Context, opts: [option::ClientOption]...) -> (&grpc::ClientConn, Error) {
    let (o, err) = process_and_validate_opts(opts)
    if err != nil {
        return (nil, err)
    }
    if o.grpc_conn_pool != nil {
        return (o.grpc_conn_pool.conn(), nil)
    }
    return dial_1(ctx, false, o)
}

// DialInsecure returns an insecure GRPC connection for use communicating
// with fake or mock Google cloud service implementations, such as emulators.
// The connection is configured with the given ClientOptions.
export function dial_insecure(ctx: context::Context, opts: [option::ClientOption]...) -> (&grpc::ClientConn, Error) {
    let (o, err) = process_and_validate_opts(opts)
    if err != nil {
        return (nil, err)
    }
    return dial_1(ctx, true, o)
}

// DialPool returns a pool of GRPC connections for the given service.
// This differs from the connection pooling implementation used by Dial, which uses a custom GRPC load balancer.
// DialPool should be used instead of Dial when a pool is used by default or a different custom GRPC load balancer is needed.
// The context and options are shared between each Conn in the pool.
// The pool size is configured using the WithGRPCConnectionPool option.
//
// This API is subject to change as we further refine requirements. It will go away if gRPC stubs accept an interface instead of the concrete ClientConn type. See https://github.com/grpc/grpc-go/issues/1287.
export function dial_pool(ctx: context::Context, opts: [option::ClientOption]...) -> (ConnPool, Error) {
    let (mutable o, err) = process_and_validate_opts(opts)
    if err != nil {
        return (nil, err)
    }
    if o.grpc_conn_pool != nil {
        return (o.grpc_conn_pool, nil)
    }
    let mutable pool_size = o.grpc_conn_pool_size
    if o.grpc_conn != nil {
        pool_size = 1
    }
    o.grpc_conn_pool_size = 0
    if (pool_size == 0) or (pool_size == 1) {
        let (conn, err_1) = dial_1(ctx, false, o)
        if err_1 != nil {
            return (nil, err_1)
        }
        return (&SingleConnPool { ClientConn: conn }, nil)
    }
    let mutable pool = &RoundRobinConnPool {}
    {
        let mutable i = 0
        while i < pool_size {
            let (conn_1, err_2) = dial_1(ctx, false, o)
            if err_2 != nil {
                defer pool.close()
                return (nil, err_2)
            }
            pool.conns = pool.conns.appending(conn_1)
            i += 1
        }
    }
    return (pool, nil)
}

function dial_1(ctx: context::Context, insecure: boolean, o: &internal::DialSettings) -> (&grpc::ClientConn, Error) {
    if o.http_client != nil {
        return (nil, errors::new("unsupported HTTP client specified"))
    }
    if o.grpc_conn != nil {
        return (o.grpc_conn, nil)
    }
    let (mutable transport_creds, mutable endpoint, err) = internal::get_grpc_transport_config_and_endpoint(o)
    if err != nil {
        return (nil, err)
    }
    if insecure {
        transport_creds = grpcinsecure::new_credentials()
    }
    let mutable grpc_opts = ([grpc::DialOption]) { grpc::with_transport_credentials(transport_creds) }
    if not o.no_auth and not insecure {
        if o.api_key != "" {
            grpc_opts = grpc_opts.appending(grpc::with_per_rpc_credentials(GrpcAPIKey { api_key: o.api_key, request_reason: o.request_reason }))
        } else {
            let (creds, err_1) = internal::creds(ctx, o)
            if err_1 != nil {
                return (nil, err_1)
            }
            grpc_opts = grpc_opts.appending(grpc::with_per_rpc_credentials(GrpcTokenSource { TokenSource: oauth::TokenSource { TokenSource: creds.token_source }, quota_project: internal::get_quota_project(creds, o.quota_project), request_reason: o.request_reason }))
            log_rate_limiter.do(function() {
                log_direct_path_misconfig(endpoint, creds.token_source, o)
            })
            if is_direct_path_enabled(endpoint, o) and is_token_source_direct_path_compatible(creds.token_source, o) and metadata::on_gce() {
                grpc_opts = ([grpc::DialOption]) { grpc::with_credentials_bundle(grpcxogle::new_default_credentials_with_options(grpcxogle::DefaultCredentialsOptions { per_rpc_creds: oauth::TokenSource { TokenSource: creds.token_source } })) }
                if timeout_dialer_option != nil {
                    grpc_opts = grpc_opts.appending(timeout_dialer_option)
                }
                if is_direct_path_xds_used(o) {
                    {
                        let (addr, _, err_2) = net::split_host_port(endpoint)
                        if err_2 == nil {
                            endpoint = "google-c2p:///" + addr
                        } else {
                            endpoint = "google-c2p:///" + endpoint
                        }
                    }
                } else {
                    if not strings::has_prefix(endpoint, "dns:///") {
                        endpoint = "dns:///" + endpoint
                    }
                    grpc_opts = grpc_opts.appending_all([grpc::with_disable_service_config(), grpc::with_default_service_config("{\"loadBalancingConfig\":[{\"grpclb\":{\"childPolicy\":[{\"pick_first\":{}}]}}]}")])
                }
            }
        }
    }
    grpc_opts = add_oc_stats_handler(grpc_opts, o)
    grpc_opts = add_open_telemetry_stats_handler(grpc_opts, o)
    grpc_opts = grpc_opts.extend(o.grpc_dial_opts)
    if o.user_agent != "" {
        grpc_opts = grpc_opts.appending(grpc::with_user_agent(o.user_agent))
    }
    return dial_context(ctx, endpoint, grpc_opts...)
}

function add_oc_stats_handler(opts: [grpc::DialOption], settings: &internal::DialSettings) -> [grpc::DialOption] {
    if settings.telemetry_disabled {
        return opts
    }
    return opts.appending(grpc::with_stats_handler(&ocgrpc::ClientHandler {}))
}

function add_open_telemetry_stats_handler(opts: [grpc::DialOption], settings: &internal::DialSettings) -> [grpc::DialOption] {
    if settings.telemetry_disabled {
        return opts
    }
    return opts.appending(grpc::with_stats_handler(otel_grpc_stats_handler()))
}

// grpcTokenSource supplies PerRPCCredentials from an oauth.TokenSource.
struct GrpcTokenSource {
    export oauth::TokenSource,
    quota_project: string,
    request_reason: string,
}

// GetRequestMetadata gets the request metadata as a map from a grpcTokenSource.
export function (ts: GrpcTokenSource).get_request_metadata(ctx: context::Context, uri: [string]...) -> ({string: string}, Error) {
    let (mutable metadata_1, err) = ts.TokenSource.get_request_metadata(ctx, uri...)
    if err != nil {
        return (nil, err)
    }
    if ts.quota_project != "" {
        metadata_1["X-goog-user-project"] = ts.quota_project
    }
    if ts.request_reason != "" {
        metadata_1["X-goog-request-reason"] = ts.request_reason
    }
    return (metadata_1, nil)
}

// grpcAPIKey supplies PerRPCCredentials from an API Key.
struct GrpcAPIKey {
    api_key: string,
    request_reason: string,
}

// GetRequestMetadata gets the request metadata as a map from a grpcAPIKey.
export function (ts: GrpcAPIKey).get_request_metadata(ctx: context::Context, uri: [string]...) -> ({string: string}, Error) {
    let mutable metadata_1 = ({string: string}) { "X-goog-api-key": ts.api_key }
    if ts.request_reason != "" {
        metadata_1["X-goog-request-reason"] = ts.request_reason
    }
    return (metadata_1, nil)
}

// RequireTransportSecurity indicates whether the credentials requires transport security.
export function (ts: GrpcAPIKey).require_transport_security() -> boolean {
    return true
}

function is_direct_path_enabled(endpoint: string, o: &internal::DialSettings) -> boolean {
    if not o.enable_direct_path {
        return false
    }
    if not check_direct_path_end_point(endpoint) {
        return false
    }
    if strings::equal_fold(os::getenv(DISABLE_DIRECT_PATH), "true") {
        return false
    }
    return true
}

function is_direct_path_xds_used(o: &internal::DialSettings) -> boolean {
    if strings::equal_fold(os::getenv(ENABLE_DIRECT_PATH_XDS), "true") {
        return true
    }
    if o.enable_direct_path_xds {
        return true
    }
    return false
}

function is_token_source_direct_path_compatible(ts: oauth2::TokenSource, o: &internal::DialSettings) -> boolean {
    if ts == nil {
        return false
    }
    let (tok, err) = ts.token()
    if err != nil {
        return false
    }
    if tok == nil {
        return false
    }
    if o.allow_non_default_service_account {
        return true
    }
    {
        let (source, _) = try_as<string>(tok.extra("oauth2.google.tokenSource"))
        if source != "compute-metadata" {
            return false
        }
    }
    {
        let (acct, _) = try_as<string>(tok.extra("oauth2.google.serviceAccount"))
        if acct != "default" {
            return false
        }
    }
    return true
}

function check_direct_path_end_point(endpoint: string) -> boolean {
    if strings::contains(endpoint, "://") and not strings::has_prefix(endpoint, "dns:///") {
        return false
    }
    if endpoint == "" {
        return false
    }
    return true
}

function log_direct_path_misconfig(endpoint: string, ts: oauth2::TokenSource, o: &internal::DialSettings) {
    if is_direct_path_xds_used(o) {
        if not is_direct_path_enabled(endpoint, o) {
            log::println("WARNING: DirectPath is misconfigured. Please set the EnableDirectPath option along with the EnableDirectPathXds option.")
        } else {
            if not is_token_source_direct_path_compatible(ts, o) {
                log::println("WARNING: DirectPath is misconfigured. Please make sure the token source is fetched from GCE metadata server and the default service account is used.")
            }
            if not metadata::on_gce() {
                log::println("WARNING: DirectPath is misconfigured. DirectPath is only available in a GCE environment.")
            }
        }
    }
}

function process_and_validate_opts(opts: [option::ClientOption]) -> (&internal::DialSettings, Error) {
    let o: internal::DialSettings = internal::DialSettings {}
    for opt in opts {
        opt.apply(&o)
    }
    {
        let err = o.validate()
        if err != nil {
            return (nil, err)
        }
    }
    return (&o, nil)
}

struct ConnPoolOption {
    export ConnPool,
}

// WithConnPool returns a ClientOption that specifies the ConnPool
// connection to use as the basis of communications.
//
// This is only to be used by Google client libraries internally, for example
// when creating a longrunning API client that shares the same connection pool
// as a service client.
export function with_conn_pool(p: ConnPool) -> option::ClientOption {
    return ConnPoolOption { ConnPool: p }
}

export function (o: ConnPoolOption).apply(mutable s: &internal::DialSettings) {
    s.grpc_conn_pool = o.ConnPool
}
