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

// Package envconfig contains grpc settings configured by environment variables.

module envconfig

import os
import strconv
import strings

// EnableTXTServiceConfig is set if the DNS resolver should perform TXT
// lookups for service config ("GRPC_ENABLE_TXT_SERVICE_CONFIG" is not
// "false").
export let enable_txt_service_config = bool_from_env("GRPC_ENABLE_TXT_SERVICE_CONFIG", true)
// TXTErrIgnore is set if TXT errors should be ignored
// ("GRPC_GO_IGNORE_TXT_ERRORS" is not "false").
export let txt_err_ignore = bool_from_env("GRPC_GO_IGNORE_TXT_ERRORS", true)
// RingHashCap indicates the maximum ring size which defaults to 4096
// entries but may be overridden by setting the environment variable
// "GRPC_RING_HASH_CAP".  This does not override the default bounds
// checking which NACKs configs specifying ring sizes > 8*1024*1024 (~8M).
export let ring_hash_cap = uint64_from_env("GRPC_RING_HASH_CAP", 4096, 1, 8 * 1024 * 1024)
// ALTSMaxConcurrentHandshakes is the maximum number of concurrent ALTS
// handshakes that can be performed.
export let alts_max_concurrent_handshakes = uint64_from_env("GRPC_ALTS_MAX_CONCURRENT_HANDSHAKES", 100, 1, 100)
// EnforceALPNEnabled is set if TLS connections to servers with ALPN disabled
// should be rejected. The HTTP/2 protocol requires ALPN to be enabled, this
// option is present for backward compatibility. This option may be overridden
// by setting the environment variable "GRPC_ENFORCE_ALPN_ENABLED" to "true"
// or "false".
export let enforce_alpn_enabled = bool_from_env("GRPC_ENFORCE_ALPN_ENABLED", true)
// XDSEndpointHashKeyBackwardCompat controls the parsing of the endpoint hash
// key from EDS LbEndpoint metadata. Endpoint hash keys can be disabled by
// setting "GRPC_XDS_ENDPOINT_HASH_KEY_BACKWARD_COMPAT" to "true". A future
// release will remove this environment variable, enabling the new behavior
// unconditionally.
export let xds_endpoint_hash_key_backward_compat = bool_from_env("GRPC_XDS_ENDPOINT_HASH_KEY_BACKWARD_COMPAT", false)
// LabelServerGoroutines controls setting [runtime/pprof.Labels] on the
// goroutines spawned by [grpc.Server] type.
// For now, this is limited to the goroutines spawned to handle incoming
// requests on the server.
// Set "GRPC_GO_SERVER_GOROUTINE_LABELS" to "grpc.method=true" to
// enable this grpc.method label, or "all" to enable all valid labels.
// This variable is a bit-field.
export let label_server_goroutines = goroutine_labels_from_env("GRPC_GO_SERVER_GOROUTINE_LABELS", 0)
// RingHashSetRequestHashKey is set if the ring hash balancer can get the
// request hash header by setting the "requestHashHeader" field, according
// to gRFC A76. It can be disabled by setting the environment variable
// "GRPC_EXPERIMENTAL_RING_HASH_SET_REQUEST_HASH_KEY" to "false".
export let ring_hash_set_request_hash_key = bool_from_env("GRPC_EXPERIMENTAL_RING_HASH_SET_REQUEST_HASH_KEY", true)
// ALTSHandshakerKeepaliveParams is set if we should add the
// KeepaliveParams when dial the ALTS handshaker service.
export let alts_handshaker_keepalive_params = bool_from_env("GRPC_EXPERIMENTAL_ALTS_HANDSHAKER_KEEPALIVE_PARAMS", false)
// EnableDefaultPortForProxyTarget controls whether the resolver adds a default port 443
// to a target address that lacks one. This flag only has an effect when all of
// the following conditions are met:
//   - A connect proxy is being used.
//   - Target resolution is disabled.
//   - The DNS resolver is being used.
export let enable_default_port_for_proxy_target = bool_from_env("GRPC_EXPERIMENTAL_ENABLE_DEFAULT_PORT_FOR_PROXY_TARGET", true)
// CaseSensitiveBalancerRegistries is set if the balancer registry should be
// case-sensitive. This is enabled by default, but can be disabled by setting
// the env variable "GRPC_GO_EXPERIMENTAL_CASE_SENSITIVE_BALANCER_REGISTRIES"
// to "false".
//
// This env varible will be removed in release v1.82.0.
export let case_sensitive_balancer_registries = bool_from_env("GRPC_GO_EXPERIMENTAL_CASE_SENSITIVE_BALANCER_REGISTRIES", true)
// XDSAuthorityRewrite indicates whether xDS authority rewriting is enabled.
// This feature is defined in gRFC A81 and is enabled by setting the
// environment variable GRPC_EXPERIMENTAL_XDS_AUTHORITY_REWRITE to "true".
export let xds_authority_rewrite = bool_from_env("GRPC_EXPERIMENTAL_XDS_AUTHORITY_REWRITE", false)
// PickFirstWeightedShuffling indicates whether weighted endpoint shuffling
// is enabled in the pick_first LB policy, as defined in gRFC A113. This
// feature can be disabled by setting the environment variable
// GRPC_EXPERIMENTAL_PF_WEIGHTED_SHUFFLING to "false".
export let pick_first_weighted_shuffling = bool_from_env("GRPC_EXPERIMENTAL_PF_WEIGHTED_SHUFFLING", true)
// XDSRecoverPanicInResourceParsing indicates whether the xdsclient should
// recover from panics while parsing xDS resources.
//
// This feature can be disabled (e.g. for fuzz testing) by setting the
// environment variable "GRPC_GO_EXPERIMENTAL_XDS_RESOURCE_PANIC_RECOVERY"
// to "false".
export let xds_recover_panic_in_resource_parsing = bool_from_env("GRPC_GO_EXPERIMENTAL_XDS_RESOURCE_PANIC_RECOVERY", true)
// EnablePriorityLBChildPolicyCache controls whether the priority balancer
// should cache child balancers that are removed from the LB policy config,
// for a period of 15 minutes. This is disabled by default, but can be
// enabled by setting the env variable
// GRPC_EXPERIMENTAL_ENABLE_PRIORITY_LB_CHILD_POLICY_CACHE to true.
export let enable_priority_lb_child_policy_cache = bool_from_env("GRPC_EXPERIMENTAL_ENABLE_PRIORITY_LB_CHILD_POLICY_CACHE", false)
// Enable8KBDefaultHeaderListSize indicates that default maximum header list
// size is restricted to 8KB. This is disabled by default, but can be enabled
// by setting the environment variable
// "GRPC_GO_EXPERIMENTAL_ENABLE_8KB_DEFAULT_HEADER_LIST_SIZE" to "true".
// When disabled, the default maximum header list size of 16MB is used.
//
// When enabled, RPCs with a total size of headers exceeding 8KB will fail
// unless explicitly configured otherwise by the user.
//
// TODO: In release v1.82.0, env var will be enabled by default.
export let enable8_kb_default_header_list_size = bool_from_env("GRPC_GO_EXPERIMENTAL_ENABLE_8KB_DEFAULT_HEADER_LIST_SIZE", false)
// EnableHTTPFramerReadBufferPooling enables the use of the
// readyreader.Reader interface to perform non-memory-pinning reads,
// provided the underlying net.Conn supports it. This reduces memory usage
// when subchannels are idle.
//
// This environment variable serves as an escape hatch to disable the
// feature if unforeseen issues arise, and it will be removed in a future
// release.
export let enable_http_framer_read_buffer_pooling = bool_from_env("GRPC_GO_EXPERIMENTAL_HTTP_FRAMER_READ_BUFFER_POOLING", true)
// ControlBufferThrottleLimit is the maximum number of control frames that can
// be queued in the control buffer before throttling is applied. The value
// must be between 1 and 100,000, and is set to 10,000 by default.
//
// This environment variable serves as an escape hatch to increase the
// throttling limit if unforeseen issues arise, and it will be removed in a
// future release.
//
// TODO: Remove this env var once v1.86.0 is released.
export let control_buffer_throttle_limit = uint64_from_env("GRPC_GO_EXPERIMENTAL_CONTROL_BUFFER_THROTTLE_LIMIT", 10000, 1, 100000)
// ALTSMaxFrameSize is the maximum frame size for ALTS in bytes.
// This can be overridden by setting the environment variable
// "GRPC_GO_EXPERIMENTAL_ALTS_MAX_FRAME_SIZE" (min: 4096, max: 512*1024, capped at
// 512KiB to match altsWriteBufferMaxSize in
// credentials/alts/internal/conn/record.go).
export let alts_max_frame_size = uint64_from_env("GRPC_GO_EXPERIMENTAL_ALTS_MAX_FRAME_SIZE", 4096, 4096, 512 * 1024)
// EnableReceiveBufferCompaction enables the compaction of data buffers
// to reduce the number of buffers in the receive buffer.
//
// This environment variable serves as an escape hatch to disable the
// feature if unforeseen issues arise, and it will be removed in a future
// release.
//
// TODO: Remove this env var once v1.85.0 is released.
export let enable_receive_buffer_compaction = bool_from_env("GRPC_GO_EXPERIMENTAL_ENABLE_RECEIVE_BUFFER_COMPACTION", true)

function bool_from_env(env_var: string, def: boolean) -> boolean {
    if def {
        return not strings::equal_fold(os::getenv(env_var), "false")
    }
    return strings::equal_fold(os::getenv(env_var), "true")
}

function uint64_from_env(env_var: string, def: uint64, min_1: uint64, max_1: uint64) -> uint64 {
    let (v, err) = strconv::parse_uint(os::getenv(env_var), 10, 64)
    if err != nil {
        return def
    }
    if v < min_1 {
        return min_1
    }
    if v > max_1 {
        return max_1
    }
    return v
}

// GoroutineLabels is a bitfield indicating which goroutine labels are enabled.
export type GoroutineLabels = uint16

function goroutine_labels_from_env(env_var: string, def: GoroutineLabels) -> GoroutineLabels {
    let mutable val = def
    let v = os::getenv(env_var)
    if strings::equal_fold(v, "all") {
        return ALL_GOROUTINE_LABELS
    } else if strings::equal_fold(v, "none") {
        return 0
    }
    for s in strings::split_seq(v, ",") {
        s = strings::trim_space(s)
        if s.length() == 0 {
            continue
        }
        let (mutable pre, mutable post, ok) = strings::cut(s, "=")
        if not ok {
            continue
        }
        post = strings::trim_space(post)
        pre = strings::trim_space(pre)
        let mutable bit_designator = (0 as GoroutineLabels)
        when {
            strings::equal_fold(pre, "grpc.method") => {
                bit_designator = GOROUTINE_LABEL_SERVER_METHOD
            }
            _ => {
                continue
            }
        }
        if strings::equal_fold(post, "true") {
            val |= bit_designator
        } else if strings::equal_fold(post, "false") {
            val &= ~(bit_designator as GoroutineLabels)
        }
    }
    return val
}

// GoroutineLabelServerMethod sets the grpc.method label on new
// server-side gRPC streams.
export const GOROUTINE_LABEL_SERVER_METHOD: GoroutineLabels = 1 << 0

// AllGoroutineLabels is an or'd together bitfield of all valid GoroutineLabels
// constant values (above).
export const ALL_GOROUTINE_LABELS = GOROUTINE_LABEL_SERVER_METHOD
