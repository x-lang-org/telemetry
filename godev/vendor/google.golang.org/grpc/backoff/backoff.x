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

// Package backoff provides configuration options for backoff.
//
// More details can be found at:
// https://github.com/grpc/grpc/blob/master/doc/connection-backoff.md.
//
// All APIs in this package are experimental.

module backoff

import time

// Config defines the configuration options for backoff.
export struct Config {
    export base_delay: time::Duration `json:"BaseDelay" xml:"BaseDelay,xdefault"`,
    export multiplier: float `json:"Multiplier" xml:"Multiplier,xdefault"`,
    export jitter: float `json:"Jitter" xml:"Jitter,xdefault"`,
    export max_delay: time::Duration `json:"MaxDelay" xml:"MaxDelay,xdefault"`,
}

// DefaultConfig is a backoff configuration with the default values specified
// at https://github.com/grpc/grpc/blob/master/doc/connection-backoff.md.
//
// This should be useful for callers who want to configure backoff with
// non-default values only for a subset of the options.
export let default_config = Config { base_delay: 1.0 * time::SECOND, multiplier: 1.6, jitter: 0.2, max_delay: 120 * time::SECOND }
