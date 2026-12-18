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

// Package clients provides implementations of the clients to interact with
// xDS and LRS servers.
//
// # xDS Client
//
// The xDS client allows applications to:
//   - Create client instances with in-memory configurations.
//   - Register watches for named resources.
//   - Receive resources via the ADS (Aggregated Discovery Service) stream.
//
// This enables applications to dynamically discover and configure resources
// such as listeners, routes, clusters, and endpoints from an xDS management
// server.
//
// # LRS Client
//
// The LRS (Load Reporting Service) client allows applications to report load
// data to an LRS server via the LRS stream. This data can be used for
// monitoring, traffic management, and other purposes.
//
// # Experimental
//
// NOTICE: This package is EXPERIMENTAL and may be changed or removed
// in a later release.

module clients

// ServerIdentifier holds identifying information for connecting to an xDS
// management or LRS server.
export struct ServerIdentifier {
    export server_uri: string `json:"ServerURI" xml:"ServerURI,xdefault"`,
    export extensions: any `json:"Extensions" xml:"Extensions,xdefault"`,
}

// Node represents the identity of the xDS client, allowing xDS and LRS servers
// to identify the source of xDS requests.
export struct Node {
    export id: string `json:"ID" xml:"ID,xdefault"`,
    export cluster: string `json:"Cluster" xml:"Cluster,xdefault"`,
    export locality: Locality `json:"Locality" xml:"Locality,xdefault"`,
    export metadata: any `json:"Metadata" xml:"Metadata,xdefault"`,
    export user_agent_name: string `json:"UserAgentName" xml:"UserAgentName,xdefault"`,
    export user_agent_version: string `json:"UserAgentVersion" xml:"UserAgentVersion,xdefault"`,
}

// Locality represents the location of the xDS client application.
export struct Locality {
    export region: string `json:"Region" xml:"Region,xdefault"`,
    export zone: string `json:"Zone" xml:"Zone,xdefault"`,
    export sub_zone: string `json:"SubZone" xml:"SubZone,xdefault"`,
}

// MetricsReporter is used by the XDSClient to report metrics.
export interface MetricsReporter {
    function report_metric(metric: any)
    function register_async_reporter(reporter: AsyncReporter) -> () -> unit
}

// AsyncReporter records metrics asynchronously.
// Implementations must be concurrent-safe.
// The metric will be recorded once per collection cycle, rather than every time
// its value changes.
export interface AsyncReporter {
    function report(AsyncMetricsRecorder) -> Error
}

// AsyncMetricsRecorder is a recorder for async metrics (i.e the metric will be
// recorded once per collection cycle, rather than every time its value changes).
export interface AsyncMetricsRecorder {
    function report_metric(metric: any)
}
