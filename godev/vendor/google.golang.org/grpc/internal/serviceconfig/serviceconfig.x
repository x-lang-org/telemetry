/*
 *
 * Copyright 2020 gRPC authors.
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

// Package serviceconfig contains utility functions to parse service config.

module serviceconfig

import encoding.json
import fmt
import time
import "google.golang.org/grpc/balancer"
import "google.golang.org/grpc/codes"
import "google.golang.org/grpc/grpclog"
import "google.golang.org/grpc/serviceconfig" as externalserviceconfig

let logger = grpclog::component("core")

// BalancerConfig wraps the name and config associated with one load balancing
// policy. It corresponds to a single entry of the loadBalancingConfig field
// from ServiceConfig.
//
// It implements the json.Unmarshaler interface.
//
// https://github.com/grpc/grpc-proto/blob/54713b1e8bc6ed2d4f25fb4dff527842150b91b2/grpc/service_config/service_config.proto#L247
export struct BalancerConfig {
    export name: string `json:"Name" xml:"Name,xdefault"`,
    export config: externalserviceconfig::LoadBalancingConfig `json:"Config" xml:"Config,xdefault"`,
}

type IntermediateBalancerConfig = [{string: json::RawMessage}]

// MarshalJSON implements the json.Marshaler interface.
//
// It marshals the balancer and config into a length-1 slice
// ([]map[string]config).
export function (bc: &BalancerConfig).marshal_json() -> ([byte], Error) {
    if bc.config == nil {
        return ((fmt::sprintf("[{%q: %v}]", bc.name, "{}") as [byte]), nil)
    }
    let (c, err) = json::marshal(bc.config)
    if err != nil {
        return (nil, err)
    }
    return ((fmt::sprintf("[{%q: %s}]", bc.name, c) as [byte]), nil)
}

// UnmarshalJSON implements the json.Unmarshaler interface.
//
// ServiceConfig contains a list of loadBalancingConfigs, each with a name and
// config. This method iterates through that list in order, and stops at the
// first policy that is supported.
//   - If the config for the first supported policy is invalid, the whole service
//     config is invalid.
//   - If the list doesn't contain any supported policy, the whole service config
//     is invalid.
export function (mutable bc: &BalancerConfig).unmarshal_json(b: [byte]) -> Error {
    let ir: IntermediateBalancerConfig = nil
    let err = json::unmarshal(b, &ir)
    if err != nil {
        return err
    }
    let mutable names: [string] = nil
    for (i, lbcfg) in ir {
        if lbcfg.length() != 1 {
            return fmt::errorf("invalid loadBalancingConfig: entry %v does not contain exactly 1 policy/config pair: %q", i, lbcfg)
        }
        let mutable name: string = ""
        let mutable json_cfg: json::RawMessage = nil
        for (name_1, json_cfg_1) in lbcfg {
            (name, json_cfg) = (name_1, json_cfg_1)
        }
        names = names.appending(name)
        let builder = balancer::get(name)
        if builder == nil {
            continue
        }
        bc.name = name
        let (parser, ok) = try_as<balancer::ConfigParser>(builder)
        if not ok {
            if (json_cfg as string) != "{}" {
                logger.warningf("non-empty balancer configuration %q, but balancer does not implement ParseConfig", (json_cfg as string))
            }
            return nil
        }
        let (cfg, err_1) = parser.parse_config(json_cfg)
        if err_1 != nil {
            return fmt::errorf("error parsing loadBalancingConfig for policy %q: %v", name, err_1)
        }
        bc.config = cfg
        return nil
    }
    return fmt::errorf("invalid loadBalancingConfig: no supported policies found in %v", names)
}

// MethodConfig defines the configuration recommended by the service providers for a
// particular method.
export struct MethodConfig {
    export wait_for_ready: &boolean `json:"WaitForReady" xml:"WaitForReady,xdefault"`,
    export timeout: &time::Duration `json:"Timeout" xml:"Timeout,xdefault"`,
    export max_req_size: &integer `json:"MaxReqSize" xml:"MaxReqSize,xdefault"`,
    export max_resp_size: &integer `json:"MaxRespSize" xml:"MaxRespSize,xdefault"`,
    export retry_policy: &RetryPolicy `json:"RetryPolicy" xml:"RetryPolicy,xdefault"`,
}

// RetryPolicy defines the go-native version of the retry policy defined by the
// service config here:
// https://github.com/grpc/proposal/blob/master/A6-client-retries.md#integration-with-service-config
export struct RetryPolicy {
    export max_attempts: integer `json:"MaxAttempts" xml:"MaxAttempts,xdefault"`,
    export initial_backoff: time::Duration `json:"InitialBackoff" xml:"InitialBackoff,xdefault"`,
    export max_backoff: time::Duration `json:"MaxBackoff" xml:"MaxBackoff,xdefault"`,
    export backoff_multiplier: float `json:"BackoffMultiplier" xml:"BackoffMultiplier,xdefault"`,
    export retryable_status_codes: {codes::Code: boolean} `json:"RetryableStatusCodes" xml:"RetryableStatusCodes,xdefault"`,
}
