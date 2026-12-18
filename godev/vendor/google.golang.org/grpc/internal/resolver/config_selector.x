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

// Package resolver provides internal resolver-related functionality.

module resolver

import context
import sync
import "google.golang.org/grpc/internal/serviceconfig"
import "google.golang.org/grpc/resolver"

// ConfigSelector controls what configuration to use for every RPC.
export interface ConfigSelector {
    function select_config(RPCInfo) -> (&RPCConfig, Error)
}

// RPCInfo contains RPC information needed by a ConfigSelector.
export struct RPCInfo {
    export context: context::Context `json:"Context" xml:"Context,xdefault"`,
    export method: string `json:"Method" xml:"Method,xdefault"`,
    export authority: string `json:"Authority" xml:"Authority,xdefault"`,
}

// RPCConfig describes the configuration to use for each RPC.
export struct RPCConfig {
    export context: context::Context `json:"Context" xml:"Context,xdefault"`,
    export method_config: serviceconfig::MethodConfig `json:"MethodConfig" xml:"MethodConfig,xdefault"`,
    export on_committed: () -> unit `json:"OnCommitted" xml:"OnCommitted,xdefault"`,
    export interceptor: any `json:"Interceptor" xml:"Interceptor,xdefault"`,
}

type CsKeyType = string

const CS_KEY = ("grpc.internal.resolver.configSelector" as CsKeyType)

// SetConfigSelector sets the config selector in state and returns the new
// state.
export function set_config_selector(mutable state: resolver::State, cs: ConfigSelector) -> resolver::State {
    state.attributes = state.attributes.with_value(CS_KEY, cs)
    return state
}

// GetConfigSelector retrieves the config selector from state, if present, and
// returns it or nil if absent.
export function get_config_selector(state: resolver::State) -> ConfigSelector {
    let (cs, _) = try_as<ConfigSelector>(state.attributes.value(CS_KEY))
    return cs
}

// SafeConfigSelector allows for safe switching of ConfigSelector
// implementations such that previous values are guaranteed to not be in use
// when UpdateConfigSelector returns.
export struct SafeConfigSelector {
    mu: sync::RWMutex,
    cs: ConfigSelector,
}

// UpdateConfigSelector swaps to the provided ConfigSelector and blocks until
// all uses of the previous ConfigSelector have completed.
export function (mutable scs: &SafeConfigSelector).update_config_selector(cs: ConfigSelector) {
    scs.mu.lock()
    defer scs.mu.unlock()
    scs.cs = cs
}

// SelectConfig defers to the current ConfigSelector in scs.
export function (scs: &SafeConfigSelector).select_config(r: RPCInfo) -> (&RPCConfig, Error) {
    scs.mu.r_lock()
    defer scs.mu.r_unlock()
    return scs.cs.select_config(r)
}
