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

module gracefulswitch

import encoding.json
import fmt
import "google.golang.org/grpc/balancer"
import "google.golang.org/grpc/serviceconfig"

struct LbConfig {
    export serviceconfig::LoadBalancingConfig,
    child_builder: balancer::Builder,
    child_config: serviceconfig::LoadBalancingConfig,
}

// ChildName returns the name of the child balancer of the gracefulswitch
// Balancer.
export function child_name(l: serviceconfig::LoadBalancingConfig) -> string {
    return assert_as<&LbConfig>(l).child_builder.name()
}

// ParseConfig parses a child config list and returns a LB config for the
// gracefulswitch Balancer.
//
// cfg is expected to be a json.RawMessage containing a JSON array of LB policy
// names + configs as the format of the "loadBalancingConfig" field in
// ServiceConfig.  It returns a type that should be passed to
// UpdateClientConnState in the BalancerConfig field.
export function parse_config(cfg: json::RawMessage) -> (serviceconfig::LoadBalancingConfig, Error) {
    let lb_cfg: [{string: json::RawMessage}] = nil
    {
        let err = json::unmarshal(cfg, &lb_cfg)
        if err != nil {
            return (nil, err)
        }
    }
    for (i, e) in lb_cfg {
        if e.length() != 1 {
            return (nil, fmt::errorf("expected a JSON struct with one entry; received entry %v at index %d", e, i))
        }
        let mutable name: string = ""
        let mutable json_cfg: json::RawMessage = nil
        for (name_1, json_cfg_1) in e {
            (name, json_cfg) = (name_1, json_cfg_1)
        }
        let builder = balancer::get(name)
        if builder == nil {
            continue
        }
        let (parser, ok) = try_as<balancer::ConfigParser>(builder)
        if not ok {
            return (&LbConfig { child_builder: builder }, nil)
        }
        let (cfg_1, err_1) = parser.parse_config(json_cfg)
        if err_1 != nil {
            return (nil, fmt::errorf("error parsing config for policy %q: %v", name, err_1))
        }
        return (&LbConfig { child_builder: builder, child_config: cfg_1 }, nil)
    }
    return (nil, fmt::errorf("no supported policies found in config: %v", (cfg as string)))
}
