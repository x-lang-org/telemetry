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

// The following variables are measures are recorded by ServerHandler:
export let server_received_messages_per_rpc = stats::int64_val("grpc.io/server/received_messages_per_rpc", "Number of messages received in each RPC. Has value 1 for non-streaming RPCs.", stats::UNIT_DIMENSIONLESS)
export let server_received_bytes_per_rpc = stats::int64_val("grpc.io/server/received_bytes_per_rpc", "Total bytes received across all messages per RPC.", stats::UNIT_BYTES)
export let server_sent_messages_per_rpc = stats::int64_val("grpc.io/server/sent_messages_per_rpc", "Number of messages sent in each RPC. Has value 1 for non-streaming RPCs.", stats::UNIT_DIMENSIONLESS)
export let server_sent_bytes_per_rpc = stats::int64_val("grpc.io/server/sent_bytes_per_rpc", "Total bytes sent in across all response messages per RPC.", stats::UNIT_BYTES)
export let server_started_rp_cs = stats::int64_val("grpc.io/server/started_rpcs", "Number of started server RPCs.", stats::UNIT_DIMENSIONLESS)
export let server_latency = stats::float64_val("grpc.io/server/server_latency", "Time between first byte of request received to last byte of response sent, or terminal error.", stats::UNIT_MILLISECONDS)

// Predefined views may be registered to collect data for the above measures.
// As always, you may also define your own custom views over measures collected by this
// package. These are declared as a convenience only; none are registered by
// default.
export let server_received_bytes_per_rpc_view = &view::View { name: "grpc.io/server/received_bytes_per_rpc", description: "Distribution of received bytes per RPC, by method.", measure: server_received_bytes_per_rpc, tag_keys: ([tag::Key]) { key_server_method }, aggregation: default_bytes_distribution }
export let server_sent_bytes_per_rpc_view = &view::View { name: "grpc.io/server/sent_bytes_per_rpc", description: "Distribution of total sent bytes per RPC, by method.", measure: server_sent_bytes_per_rpc, tag_keys: ([tag::Key]) { key_server_method }, aggregation: default_bytes_distribution }
export let server_latency_view = &view::View { name: "grpc.io/server/server_latency", description: "Distribution of server latency in milliseconds, by method.", tag_keys: ([tag::Key]) { key_server_method }, measure: server_latency, aggregation: default_milliseconds_distribution }
// Purposely reuses the count from `ServerLatency`, tagging
// with method and status to result in ServerCompletedRpcs.
export let server_completed_rp_cs_view = &view::View { name: "grpc.io/server/completed_rpcs", description: "Count of RPCs by method and status.", tag_keys: ([tag::Key]) { key_server_method, key_server_status }, measure: server_latency, aggregation: view::count() }
export let server_started_rp_cs_view = &view::View { measure: server_started_rp_cs, name: "grpc.io/server/started_rpcs", description: "Number of started server RPCs.", tag_keys: ([tag::Key]) { key_server_method }, aggregation: view::count() }
export let server_received_messages_per_rpc_view = &view::View { name: "grpc.io/server/received_messages_per_rpc", description: "Distribution of messages received count per RPC, by method.", tag_keys: ([tag::Key]) { key_server_method }, measure: server_received_messages_per_rpc, aggregation: default_message_count_distribution }
export let server_sent_messages_per_rpc_view = &view::View { name: "grpc.io/server/sent_messages_per_rpc", description: "Distribution of messages sent count per RPC, by method.", tag_keys: ([tag::Key]) { key_server_method }, measure: server_sent_messages_per_rpc, aggregation: default_message_count_distribution }

// DefaultServerViews are the default server views provided by this package.
export let default_server_views = ([&view::View]) { server_received_bytes_per_rpc_view, server_sent_bytes_per_rpc_view, server_latency_view, server_completed_rp_cs_view }
