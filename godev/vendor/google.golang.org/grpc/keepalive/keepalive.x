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

// Package keepalive defines configurable parameters for point-to-point
// healthcheck.

module keepalive

import time

// ClientParameters is used to set keepalive parameters on the client-side.
// These configure how the client will actively probe to notice when a
// connection is broken and send pings so intermediaries will be aware of the
// liveness of the connection. Make sure these parameters are set in
// coordination with the keepalive policy on the server, as incompatible
// settings can result in closing of connection.
export struct ClientParameters {
    export time: time::Duration `json:"Time" xml:"Time,xdefault"`,
    export timeout: time::Duration `json:"Timeout" xml:"Timeout,xdefault"`,
    export permit_without_stream: boolean `json:"PermitWithoutStream" xml:"PermitWithoutStream,xdefault"`,
}

// ServerParameters is used to set keepalive and max-age parameters on the
// server-side.
export struct ServerParameters {
    export max_connection_idle: time::Duration `json:"MaxConnectionIdle" xml:"MaxConnectionIdle,xdefault"`,
    export max_connection_age: time::Duration `json:"MaxConnectionAge" xml:"MaxConnectionAge,xdefault"`,
    export max_connection_age_grace: time::Duration `json:"MaxConnectionAgeGrace" xml:"MaxConnectionAgeGrace,xdefault"`,
    export time: time::Duration `json:"Time" xml:"Time,xdefault"`,
    export timeout: time::Duration `json:"Timeout" xml:"Timeout,xdefault"`,
}

// EnforcementPolicy is used to set keepalive enforcement policy on the
// server-side. Server will close connection with a client that violates this
// policy.
export struct EnforcementPolicy {
    export min_time: time::Duration `json:"MinTime" xml:"MinTime,xdefault"`,
    export permit_without_stream: boolean `json:"PermitWithoutStream" xml:"PermitWithoutStream,xdefault"`,
}
