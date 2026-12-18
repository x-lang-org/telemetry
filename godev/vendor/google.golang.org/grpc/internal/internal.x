/*
 * Copyright 2016 gRPC authors.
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

// Package internal contains gRPC-internal code, to avoid polluting
// the godoc of the top-level grpc package.  It must not import any grpc
// symbols to avoid circular dependencies.

module internal

import context
import time
import "google.golang.org/grpc/connectivity"
import "google.golang.org/grpc/serviceconfig"

// HealthCheckFunc is used to provide client-side LB channel health checking
export let mutable health_check_func: HealthChecker
// RegisterClientHealthCheckListener is used to provide a listener for
// updates from the client-side health checking service. It returns a
// function that can be called to stop the health producer.
export let mutable register_client_health_check_listener: any
// BalancerUnregister is exported by package balancer to unregister a balancer.
export let mutable balancer_unregister: (name: string) -> unit
// KeepaliveMinPingTime is the minimum ping interval.  This must be 10s by
// default, but tests may wish to set it lower for convenience.
export let keepalive_min_ping_time = 10 * time::SECOND
// KeepaliveMinServerPingTime is the minimum ping interval for servers.
// This must be 1s by default, but tests may wish to set it lower for
// convenience.
export let keepalive_min_server_ping_time = time::SECOND
// ParseServiceConfig parses a JSON representation of the service config.
export let mutable parse_service_config: any
// EqualServiceConfigForTesting is for testing service config generation and
// parsing. Both a and b should be returned by ParseServiceConfig.
// This function compares the config without rawJSON stripped, in case the
// there's difference in white space.
export let mutable equal_service_config_for_testing: (a: serviceconfig::Config, b: serviceconfig::Config) -> boolean
// GetCertificateProviderBuilder returns the registered builder for the
// given name. This is set by package certprovider for use from xDS
// bootstrap code while parsing certificate provider configs in the
// bootstrap file.
export let mutable get_certificate_provider_builder: any
// GetXDSHandshakeInfoForTesting returns a pointer to the xds.HandshakeInfo
// stored in the passed in attributes. This is set by
// credentials/xds/xds.go.
export let mutable get_xds_handshake_info_for_testing: any
// GetServerCredentials returns the transport credentials configured on a
// gRPC server. An xDS-enabled server needs to know what type of credentials
// is configured on the underlying gRPC server. This is set by server.go.
export let mutable get_server_credentials: any
// MetricsRecorderForServer returns the MetricsRecorderList derived from a
// server's stats handlers.
export let mutable metrics_recorder_for_server: any
// CanonicalString returns the canonical string of the code defined here:
// https://github.com/grpc/grpc/blob/master/doc/statuscodes.md.
//
// This is used in the 1.0 release of gcp/observability, and thus must not be
// deleted or changed.
export let mutable canonical_string: any
// IsRegisteredMethod returns whether the passed in method is registered as
// a method on the server.
export let mutable is_registered_method: any
// ServerFromContext returns the server from the context.
export let mutable server_from_context: any
// AddGlobalServerOptions adds an array of ServerOption that will be
// effective globally for newly created servers. The priority will be: 1.
// user-provided; 2. this method; 3. default values.
//
// This is used in the 1.0 release of gcp/observability, and thus must not be
// deleted or changed.
export let mutable add_global_server_options: any
// ClearGlobalServerOptions clears the array of extra ServerOption. This
// method is useful in testing and benchmarking.
//
// This is used in the 1.0 release of gcp/observability, and thus must not be
// deleted or changed.
export let mutable clear_global_server_options: () -> unit
// AddGlobalDialOptions adds an array of DialOption that will be effective
// globally for newly created client channels. The priority will be: 1.
// user-provided; 2. this method; 3. default values.
//
// This is used in the 1.0 release of gcp/observability, and thus must not be
// deleted or changed.
export let mutable add_global_dial_options: any
// DisableGlobalDialOptions returns a DialOption that prevents the
// ClientConn from applying the global DialOptions (set via
// AddGlobalDialOptions).
//
// This is used in the 1.0 release of gcp/observability, and thus must not be
// deleted or changed.
export let mutable disable_global_dial_options: any
// ClearGlobalDialOptions clears the array of extra DialOption. This
// method is useful in testing and benchmarking.
//
// This is used in the 1.0 release of gcp/observability, and thus must not be
// deleted or changed.
export let mutable clear_global_dial_options: () -> unit
// AddGlobalPerTargetDialOptions adds a PerTargetDialOption that will be
// configured for newly created ClientConns.
export let mutable add_global_per_target_dial_options: any
// ClearGlobalPerTargetDialOptions clears the slice of global late apply
// dial options.
export let mutable clear_global_per_target_dial_options: () -> unit
// JoinDialOptions combines the dial options passed as arguments into a
// single dial option.
export let mutable join_dial_options: any
// JoinServerOptions combines the server options passed as arguments into a
// single server option.
export let mutable join_server_options: any
// WithBinaryLogger returns a DialOption that specifies the binary logger
// for a ClientConn.
//
// This is used in the 1.0 release of gcp/observability, and thus must not be
// deleted or changed.
export let mutable with_binary_logger: any
// BinaryLogger returns a ServerOption that can set the binary logger for a
// server.
//
// This is used in the 1.0 release of gcp/observability, and thus must not be
// deleted or changed.
export let mutable binary_logger: any
// SubscribeToConnectivityStateChanges adds a grpcsync.Subscriber to a
// provided grpc.ClientConn.
export let mutable subscribe_to_connectivity_state_changes: any
// NewXDSResolverWithConfigForTesting creates a new xds resolver builder using
// the provided xds bootstrap config instead of the global configuration from
// the supported environment variables.  The resolver.Builder is meant to be
// used in conjunction with the grpc.WithResolvers DialOption.
//
// Testing Only
//
// This function should ONLY be used for testing and may not work with some
// other features, including the CSDS service.
export let mutable new_xds_resolver_with_config_for_testing: any
// NewXDSResolverWithPoolForTesting creates a new xDS resolver builder
// using the provided xDS pool instead of creating a new one using the
// bootstrap configuration specified by the supported environment variables.
// The resolver.Builder is meant to be used in conjunction with the
// grpc.WithResolvers DialOption. The resolver.Builder does not take
// ownership of the provided xDS client and it is the responsibility of the
// caller to close the client when no longer required.
//
// Testing Only
//
// This function should ONLY be used for testing and may not work with some
// other features, including the CSDS service.
export let mutable new_xds_resolver_with_pool_for_testing: any
// NewXDSResolverWithClientForTesting creates a new xDS resolver builder
// using the provided xDS client instead of creating a new one using the
// bootstrap configuration specified by the supported environment variables.
// The resolver.Builder is meant to be used in conjunction with the
// grpc.WithResolvers DialOption. The resolver.Builder does not take
// ownership of the provided xDS client and it is the responsibility of the
// caller to close the client when no longer required.
//
// Testing Only
//
// This function should ONLY be used for testing and may not work with some
// other features, including the CSDS service.
export let mutable new_xds_resolver_with_client_for_testing: any
// ORCAAllowAnyMinReportingInterval is for examples/orca use ONLY.
export let mutable orca_allow_any_min_reporting_interval: any
// GRPCResolverSchemeExtraMetadata determines when gRPC will add extra
// metadata to RPCs.
export let grpc_resolver_scheme_extra_metadata = "xds"
// EnterIdleModeForTesting gets the ClientConn to enter IDLE mode.
export let mutable enter_idle_mode_for_testing: any
// ExitIdleModeForTesting gets the ClientConn to exit IDLE mode.
export let mutable exit_idle_mode_for_testing: any
// ChannelzTurnOffForTesting disables the Channelz service for testing
// purposes.
export let mutable channelz_turn_off_for_testing: () -> unit
// TriggerXDSResourceNotFoundForTesting causes the provided xDS Client to
// invoke resource-not-found error for the given resource type and name.
export let mutable trigger_xds_resource_not_found_for_testing: any
// FromOutgoingContextRaw returns the un-merged, intermediary contents of
// metadata.rawMD.
export let mutable from_outgoing_context_raw: any
// UserSetDefaultScheme is set to true if the user has overridden the
// default resolver scheme.
export let user_set_default_scheme = false
// SnapshotMetricRegistryForTesting snapshots the global data of the metric
// registry. Returns a cleanup function that sets the metric registry to its
// original state. Only called in testing functions.
export let mutable snapshot_metric_registry_for_testing: () -> () -> unit
// SetBufferPoolingThresholdForTesting updates the buffer pooling threshold, for
// testing purposes.
export let mutable set_buffer_pooling_threshold_for_testing: any
// TimeAfterFunc is used to create timers. During tests the function is
// replaced to track allocated timers and fail the test if a timer isn't
// cancelled.
export let time_after_func = function(d: time::Duration, f: () -> unit) -> Timer {
    return time::after_func(d, f)
}
// NewStreamWaitingForResolver is a test hook that is triggered when a
// new stream blocks while waiting for name resolution. This can be
// used in tests to synchronize resolver updates and avoid race conditions.
// When set, the function will be called before the stream enters
// the blocking state.
export let new_stream_waiting_for_resolver = function() {
}
// AddressToTelemetryLabels is an xDS-provided function to extract telemetry
// labels from a resolver.Address. Callers must assert its type before calling.
export let mutable address_to_telemetry_labels: any
// AsyncReporterCleanupDelegate is initialized to a pass-through function by
// default (production behavior), allowing tests to swap it with an
// implementation which tracks registration of async reporter and its
// corresponding cleanup.
export let async_reporter_cleanup_delegate = function(cleanup: () -> unit) -> () -> unit {
    return cleanup
}
// XDSFilterWrapperOption returns a ServerOption that sets the internal
// stream wrapper used for server-side xDS HTTP filters.
export let mutable xds_filter_wrapper_option: any

// HealthChecker defines the signature of the client-side LB channel health
// checking function.
//
// The implementation is expected to create a health checking RPC stream by
// calling newStream(), watch for the health status of serviceName, and report
// its health back by calling setConnectivityState().
//
// The health checking protocol is defined at:
// https://github.com/grpc/grpc/blob/master/doc/health-checking.md
export type HealthChecker = (ctx: context::Context, new_stream: (string) -> (any, Error), set_connectivity_state: (connectivity::State, Error) -> unit, service_name: string) -> Error

// CredsBundleModeFallback switches GoogleDefaultCreds to fallback mode.
export const CREDS_BUNDLE_MODE_FALLBACK = "fallback"
// CredsBundleModeBalancer switches GoogleDefaultCreds to grpclb balancer
// mode.
export const CREDS_BUNDLE_MODE_BALANCER = "balancer"
// CredsBundleModeBackendFromBalancer switches GoogleDefaultCreds to mode
// that supports backend returned by grpclb balancer.
export const CREDS_BUNDLE_MODE_BACKEND_FROM_BALANCER = "backend-from-balancer"

// RLSLoadBalancingPolicyName is the name of the RLS LB policy.
//
// It currently has an experimental suffix which would be removed once
// end-to-end testing of the policy is completed.
export const RLS_LOAD_BALANCING_POLICY_NAME = "rls_experimental"

// EnforceSubConnEmbedding is used to enforce proper SubConn implementation
// embedding.
export interface EnforceSubConnEmbedding {
    private function enforce_sub_conn_embedding()
}

// EnforceClientConnEmbedding is used to enforce proper ClientConn implementation
// embedding.
export interface EnforceClientConnEmbedding {
    private function enforce_client_conn_embedding()
}

// Timer is an interface to allow injecting different time.Timer implementations
// during tests.
export interface Timer {
    function stop() -> boolean
}

// EnforceMetricsRecorderEmbedding is used to enforce proper MetricsRecorder
// implementation embedding.
export interface EnforceMetricsRecorderEmbedding {
    private function enforce_metrics_recorder_embedding()
}
