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

// Package serviceconfig defines types and methods for operating on gRPC
// service configs.
//
// # Experimental
//
// Notice: This package is EXPERIMENTAL and may be changed or removed in a
// later release.

module serviceconfig

// Config represents an opaque data structure holding a service config.
export interface Config {
    private function is_service_config()
}

// LoadBalancingConfig represents an opaque data structure holding a load
// balancing config.
export interface LoadBalancingConfig {
    private function is_load_balancing_config()
}

// ParseResult contains a service config or an error.  Exactly one must be
// non-nil.
export struct ParseResult {
    export config: Config `json:"Config" xml:"Config,xdefault"`,
    export err: Error `json:"Err" xml:"Err,xdefault"`,
}
