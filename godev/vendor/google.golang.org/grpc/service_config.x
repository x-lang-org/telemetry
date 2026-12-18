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

import encoding.json
import errors
import fmt
import reflect
import time
import "google.golang.org/grpc/balancer"
import "google.golang.org/grpc/balancer/pickfirst"
import "google.golang.org/grpc/codes"
import "google.golang.org/grpc/internal"
import "google.golang.org/grpc/internal/balancer/gracefulswitch"
import "google.golang.org/grpc/internal/serviceconfig" as internalserviceconfig
import "google.golang.org/grpc/serviceconfig"

const MAX_INT = ((~(0 as uint) >> 1) as integer)

// MethodConfig defines the configuration recommended by the service providers for a
// particular method.
//
// Deprecated: Users should not use this struct. Service config should be received
// through name resolver, as specified here
// https://github.com/grpc/grpc/blob/master/doc/service_config.md
export alias MethodConfig = internalserviceconfig::MethodConfig

// ServiceConfig is provided by the service provider and contains parameters for how
// clients that connect to the service should behave.
//
// Deprecated: Users should not use this struct. Service config should be received
// through name resolver, as specified here
// https://github.com/grpc/grpc/blob/master/doc/service_config.md
export struct ServiceConfig {
    export serviceconfig::Config,
    lb_config: serviceconfig::LoadBalancingConfig,
    export methods: {string: MethodConfig} `json:"Methods" xml:"Methods,xdefault"`,
    retry_throttling: &RetryThrottlingPolicy,
    health_check_config: &HealthCheckConfig,
    raw_json_string: string,
}

// healthCheckConfig defines the go-native version of the LB channel health check config.
struct HealthCheckConfig {
    export service_name: string `json:"ServiceName" xml:"ServiceName,xdefault"`,
}

struct JsonRetryPolicy {
    export max_attempts: integer `json:"MaxAttempts" xml:"MaxAttempts,xdefault"`,
    export initial_backoff: internalserviceconfig::Duration `json:"InitialBackoff" xml:"InitialBackoff,xdefault"`,
    export max_backoff: internalserviceconfig::Duration `json:"MaxBackoff" xml:"MaxBackoff,xdefault"`,
    export backoff_multiplier: float `json:"BackoffMultiplier" xml:"BackoffMultiplier,xdefault"`,
    export retryable_status_codes: [codes::Code] `json:"RetryableStatusCodes" xml:"RetryableStatusCodes,xdefault"`,
}

// retryThrottlingPolicy defines the go-native version of the retry throttling
// policy defined by the service config here:
// https://github.com/grpc/proposal/blob/master/A6-client-retries.md#integration-with-service-config
struct RetryThrottlingPolicy {
    export max_tokens: float `json:"MaxTokens" xml:"MaxTokens,xdefault"`,
    export token_ratio: float `json:"TokenRatio" xml:"TokenRatio,xdefault"`,
}

struct JsonName {
    export service: string `json:"Service" xml:"Service,xdefault"`,
    export method: string `json:"Method" xml:"Method,xdefault"`,
}

let err_duplicated_name = errors::new("duplicated name")
let err_empty_service_non_empty_method = errors::new("cannot combine empty 'service' and non-empty 'method'")

function (j: JsonName).generate_path() -> (string, Error) {
    if j.service == "" {
        if j.method != "" {
            return ("", err_empty_service_non_empty_method)
        }
        return ("", nil)
    }
    let mutable res = "/" + j.service + "/"
    if j.method != "" {
        res += j.method
    }
    return (res, nil)
}

// TODO(lyuxuan): delete this struct after cleaning up old service config implementation.
struct JsonMC {
    export name: &[JsonName] `json:"Name" xml:"Name,xdefault"`,
    export wait_for_ready: &boolean `json:"WaitForReady" xml:"WaitForReady,xdefault"`,
    export timeout: &internalserviceconfig::Duration `json:"Timeout" xml:"Timeout,xdefault"`,
    export max_request_message_bytes: &int64 `json:"MaxRequestMessageBytes" xml:"MaxRequestMessageBytes,xdefault"`,
    export max_response_message_bytes: &int64 `json:"MaxResponseMessageBytes" xml:"MaxResponseMessageBytes,xdefault"`,
    export retry_policy: &JsonRetryPolicy `json:"RetryPolicy" xml:"RetryPolicy,xdefault"`,
}

// TODO(lyuxuan): delete this struct after cleaning up old service config implementation.
struct JsonSC {
    export load_balancing_policy: &string `json:"LoadBalancingPolicy" xml:"LoadBalancingPolicy,xdefault"`,
    export load_balancing_config: &json::RawMessage `json:"LoadBalancingConfig" xml:"LoadBalancingConfig,xdefault"`,
    export method_config: &[JsonMC] `json:"MethodConfig" xml:"MethodConfig,xdefault"`,
    export retry_throttling: &RetryThrottlingPolicy `json:"RetryThrottling" xml:"RetryThrottling,xdefault"`,
    export health_check_config: &HealthCheckConfig `json:"HealthCheckConfig" xml:"HealthCheckConfig,xdefault"`,
}

function init() {
    internal::parse_service_config = function(js: string) -> &serviceconfig::ParseResult {
        return parse_service_config(js, DEFAULT_MAX_CALL_ATTEMPTS)
    }
}

function parse_service_config(js: string, max_attempts: integer) -> &serviceconfig::ParseResult {
    if js.length() == 0 {
        return &serviceconfig::ParseResult { err: fmt::errorf("no JSON service config provided") }
    }
    let rsc: JsonSC = JsonSC {}
    let mutable err = json::unmarshal((js as [byte]), &rsc)
    if err != nil {
        logger.warningf("grpc: unmarshalling service config %s: %v", js, err)
        return &serviceconfig::ParseResult { err: err }
    }
    let mutable sc = ServiceConfig { methods: ({string: MethodConfig})::new(), retry_throttling: rsc.retry_throttling, health_check_config: rsc.health_check_config, raw_json_string: js }
    let mutable c = rsc.load_balancing_config
    if c == nil {
        let mutable name = pickfirst::NAME
        if rsc.load_balancing_policy != nil {
            name = *rsc.load_balancing_policy
        }
        if balancer::get(name) == nil {
            name = pickfirst::NAME
        }
        let cfg = ([{string: any}]) { ({string: any}) { name: struct {} {} } }
        let (str_cfg, mutable err_1) = json::marshal(cfg)
        if err_1 != nil {
            return &serviceconfig::ParseResult { err: fmt::errorf("unexpected error marshaling simple LB config: %w", err_1) }
        }
        let r = (str_cfg as json::RawMessage)
        c = &r
    }
    let (cfg_1, _tmp) = gracefulswitch::parse_config(*c)
    err = _tmp
    if err != nil {
        return &serviceconfig::ParseResult { err: err }
    }
    sc.lb_config = cfg_1
    if rsc.method_config == nil {
        return &serviceconfig::ParseResult { config: &sc }
    }
    let mutable paths = ({string: struct {}})::new()
    for m in *rsc.method_config {
        if m.name == nil {
            continue
        }
        let mutable mc = MethodConfig { wait_for_ready: m.wait_for_ready, timeout: (m.timeout as (&time::Duration)) }
        {
            (mc.retry_policy, err) = convert_retry_policy(m.retry_policy, max_attempts)
            if err != nil {
                logger.warningf("grpc: unmarshalling service config %s: %v", js, err)
                return &serviceconfig::ParseResult { err: err }
            }
        }
        if m.max_request_message_bytes != nil {
            if *m.max_request_message_bytes > (MAX_INT as int64) {
                mc.max_req_size = new_int(MAX_INT)
            } else {
                mc.max_req_size = new_int(((*m.max_request_message_bytes) as integer))
            }
        }
        if m.max_response_message_bytes != nil {
            if *m.max_response_message_bytes > (MAX_INT as int64) {
                mc.max_resp_size = new_int(MAX_INT)
            } else {
                mc.max_resp_size = new_int(((*m.max_response_message_bytes) as integer))
            }
        }
        for (i, n) in *m.name {
            let (path, mutable err_2) = n.generate_path()
            if err_2 != nil {
                logger.warningf("grpc: error unmarshalling service config %s due to methodConfig[%d]: %v", js, i, err_2)
                return &serviceconfig::ParseResult { err: err_2 }
            }
            {
                let (_, ok) = paths[path]
                if ok {
                    err_2 = err_duplicated_name
                    logger.warningf("grpc: error unmarshalling service config %s due to methodConfig[%d]: %v", js, i, err_2)
                    return &serviceconfig::ParseResult { err: err_2 }
                }
            }
            paths[path] = struct {} {}
            sc.methods[path] = mc
        }
    }
    if sc.retry_throttling != nil {
        {
            let mt = sc.retry_throttling.max_tokens
            if (mt <= 0) or (mt > 1000) {
                return &serviceconfig::ParseResult { err: fmt::errorf("invalid retry throttling config: maxTokens (%v) out of range (0, 1000]", mt) }
            }
        }
        {
            let tr = sc.retry_throttling.token_ratio
            if tr <= 0 {
                return &serviceconfig::ParseResult { err: fmt::errorf("invalid retry throttling config: tokenRatio (%v) may not be negative", tr) }
            }
        }
    }
    return &serviceconfig::ParseResult { config: &sc }
}

function is_valid_retry_policy(jrp: &JsonRetryPolicy) -> boolean {
    return (jrp.max_attempts > 1) and (jrp.initial_backoff > 0) and (jrp.max_backoff > 0) and (jrp.backoff_multiplier > 0) and (jrp.retryable_status_codes.length() > 0)
}

function convert_retry_policy(jrp: &JsonRetryPolicy, mutable max_attempts: integer) -> (&internalserviceconfig::RetryPolicy, Error) {
    if jrp == nil {
        return (nil, nil)
    }
    if not is_valid_retry_policy(jrp) {
        return (nil, fmt::errorf("invalid retry policy (%+v): ", jrp))
    }
    if jrp.max_attempts < max_attempts {
        max_attempts = jrp.max_attempts
    }
    let mutable rp = &internalserviceconfig::RetryPolicy { max_attempts: max_attempts, initial_backoff: (jrp.initial_backoff as time::Duration), max_backoff: (jrp.max_backoff as time::Duration), backoff_multiplier: jrp.backoff_multiplier, retryable_status_codes: ({codes::Code: boolean})::new() }
    for code_1 in jrp.retryable_status_codes {
        rp.retryable_status_codes[code_1] = true
    }
    return (rp, nil)
}

function min_pointers(a: &integer, b: &integer) -> &integer {
    if *a < *b {
        return a
    }
    return b
}

function get_max_size(mc_max: &integer, dopt_max: &integer, default_val: integer) -> &integer {
    if (mc_max == nil) and (dopt_max == nil) {
        return &default_val
    }
    if (mc_max != nil) and (dopt_max != nil) {
        return min_pointers(mc_max, dopt_max)
    }
    if mc_max != nil {
        return mc_max
    }
    return dopt_max
}

function new_int(b: integer) -> &integer {
    return &b
}

function init() {
    internal::equal_service_config_for_testing = equal_service_config
}

// equalServiceConfig compares two configs. The rawJSONString field is ignored,
// because they may diff in white spaces.
//
// If any of them is NOT *ServiceConfig, return false.
function equal_service_config(a: serviceconfig::Config, b: serviceconfig::Config) -> boolean {
    if (a == nil) and (b == nil) {
        return true
    }
    let (mutable aa, mutable ok) = try_as<&ServiceConfig>(a)
    if not ok {
        return false
    }
    let (mutable bb, _tmp) = try_as<&ServiceConfig>(b)
    ok = _tmp
    if not ok {
        return false
    }
    let aa_raw = aa.raw_json_string
    aa.raw_json_string = ""
    let bb_raw = bb.raw_json_string
    bb.raw_json_string = ""
    defer function() {
        aa.raw_json_string = aa_raw
        bb.raw_json_string = bb_raw
    }()
    return reflect::deep_equal(aa, bb)
}
