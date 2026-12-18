// Copyright 2017, OpenCensus Authors
//
// Licensed under the Apache License, Version 2.0 (the "License");
// you may not use this file except in compliance with the License.
// You may obtain a copy of the License at
//
//     http://www.apache.org/licenses/LICENSE-2.0
//
// Unless required by applicable law or agreed to in writing, software
// distributed under the License is distributed on an "AS IS" BASIS,
// WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
// See the License for the specific language governing permissions and
// limitations under the License.
//

module ocgrpc

import "go.opencensus.io/stats"
import "go.opencensus.io/stats/view"
import "go.opencensus.io/tag"

// The following variables are measures are recorded by ClientHandler:
export let client_sent_messages_per_rpc = stats::int64_val("grpc.io/client/sent_messages_per_rpc", "Number of messages sent in the RPC (always 1 for non-streaming RPCs).", stats::UNIT_DIMENSIONLESS)
export let client_sent_bytes_per_rpc = stats::int64_val("grpc.io/client/sent_bytes_per_rpc", "Total bytes sent across all request messages per RPC.", stats::UNIT_BYTES)
export let client_received_messages_per_rpc = stats::int64_val("grpc.io/client/received_messages_per_rpc", "Number of response messages received per RPC (always 1 for non-streaming RPCs).", stats::UNIT_DIMENSIONLESS)
export let client_received_bytes_per_rpc = stats::int64_val("grpc.io/client/received_bytes_per_rpc", "Total bytes received across all response messages per RPC.", stats::UNIT_BYTES)
export let client_roundtrip_latency = stats::float64_val("grpc.io/client/roundtrip_latency", "Time between first byte of request sent to last byte of response received, or terminal error.", stats::UNIT_MILLISECONDS)
export let client_started_rp_cs = stats::int64_val("grpc.io/client/started_rpcs", "Number of started client RPCs.", stats::UNIT_DIMENSIONLESS)
export let client_server_latency = stats::float64_val("grpc.io/client/server_latency", "Propagated from the server and should have the same value as \"grpc.io/server/latency\".", stats::UNIT_MILLISECONDS)

// Predefined views may be registered to collect data for the above measures.
// As always, you may also define your own custom views over measures collected by this
// package. These are declared as a convenience only; none are registered by
// default.
export let client_sent_bytes_per_rpc_view = &view::View { measure: client_sent_bytes_per_rpc, name: "grpc.io/client/sent_bytes_per_rpc", description: "Distribution of bytes sent per RPC, by method.", tag_keys: ([tag::Key]) { key_client_method }, aggregation: default_bytes_distribution }
export let client_received_bytes_per_rpc_view = &view::View { measure: client_received_bytes_per_rpc, name: "grpc.io/client/received_bytes_per_rpc", description: "Distribution of bytes received per RPC, by method.", tag_keys: ([tag::Key]) { key_client_method }, aggregation: default_bytes_distribution }
export let client_roundtrip_latency_view = &view::View { measure: client_roundtrip_latency, name: "grpc.io/client/roundtrip_latency", description: "Distribution of round-trip latency, by method.", tag_keys: ([tag::Key]) { key_client_method }, aggregation: default_milliseconds_distribution }
// Purposely reuses the count from `ClientRoundtripLatency`, tagging
// with method and status to result in ClientCompletedRpcs.
export let client_completed_rp_cs_view = &view::View { measure: client_roundtrip_latency, name: "grpc.io/client/completed_rpcs", description: "Count of RPCs by method and status.", tag_keys: ([tag::Key]) { key_client_method, key_client_status }, aggregation: view::count() }
export let client_started_rp_cs_view = &view::View { measure: client_started_rp_cs, name: "grpc.io/client/started_rpcs", description: "Number of started client RPCs.", tag_keys: ([tag::Key]) { key_client_method }, aggregation: view::count() }
export let client_sent_messages_per_rpc_view = &view::View { measure: client_sent_messages_per_rpc, name: "grpc.io/client/sent_messages_per_rpc", description: "Distribution of sent messages count per RPC, by method.", tag_keys: ([tag::Key]) { key_client_method }, aggregation: default_message_count_distribution }
export let client_received_messages_per_rpc_view = &view::View { measure: client_received_messages_per_rpc, name: "grpc.io/client/received_messages_per_rpc", description: "Distribution of received messages count per RPC, by method.", tag_keys: ([tag::Key]) { key_client_method }, aggregation: default_message_count_distribution }
export let client_server_latency_view = &view::View { measure: client_server_latency, name: "grpc.io/client/server_latency", description: "Distribution of server latency as viewed by client, by method.", tag_keys: ([tag::Key]) { key_client_method }, aggregation: default_milliseconds_distribution }

// DefaultClientViews are the default client views provided by this package.
export let default_client_views = ([&view::View]) { client_sent_bytes_per_rpc_view, client_received_bytes_per_rpc_view, client_roundtrip_latency_view, client_completed_rp_cs_view }
