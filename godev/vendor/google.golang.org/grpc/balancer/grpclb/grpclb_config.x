/*
 *
 * Copyright 2019 gRPC authors.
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

module grpclb

import encoding.json
import "google.golang.org/grpc/balancer/pickfirst"
import "google.golang.org/grpc/balancer/roundrobin"
import "google.golang.org/grpc/serviceconfig"

const ROUND_ROBIN_NAME = roundrobin::NAME
const PICK_FIRST_NAME = pickfirst::NAME

struct GrpclbServiceConfig {
    export serviceconfig::LoadBalancingConfig,
    export child_policy: &[{string: json::RawMessage}] `json:"ChildPolicy" xml:"ChildPolicy,xdefault"`,
    export service_name: string `json:"ServiceName" xml:"ServiceName,xdefault"`,
}

export function (b: &LbBuilder).parse_config(lb_config: json::RawMessage) -> (serviceconfig::LoadBalancingConfig, Error) {
    let ret = &GrpclbServiceConfig {}
    {
        let err = json::unmarshal(lb_config, ret)
        if err != nil {
            return (nil, err)
        }
    }
    return (ret, nil)
}

function child_is_pick_first(sc: &GrpclbServiceConfig) -> boolean {
    if sc == nil {
        return false
    }
    let child_configs = sc.child_policy
    if child_configs == nil {
        return false
    }
    for child_c in *child_configs {
        {
            let (_, ok) = child_c[ROUND_ROBIN_NAME]
            if ok {
                return false
            }
        }
        {
            let (_, ok_1) = child_c[PICK_FIRST_NAME]
            if ok_1 {
                return true
            }
        }
    }
    return false
}
