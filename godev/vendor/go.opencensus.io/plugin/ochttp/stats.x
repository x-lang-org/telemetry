// Copyright 2018, OpenCensus Authors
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

module ochttp

import "go.opencensus.io/stats"
import "go.opencensus.io/stats/view"
import "go.opencensus.io/tag"

// Deprecated: client HTTP measures.
// Deprecated: Use a Count aggregation over one of the other client measures to achieve the same effect.
export let client_request_count = stats::int64_val("opencensus.io/http/client/request_count", "Number of HTTP requests started", stats::UNIT_DIMENSIONLESS)
// Deprecated: Use ClientSentBytes.
export let client_request_bytes = stats::int64_val("opencensus.io/http/client/request_bytes", "HTTP request body size if set as ContentLength (uncompressed)", stats::UNIT_BYTES)
// Deprecated: Use ClientReceivedBytes.
export let client_response_bytes = stats::int64_val("opencensus.io/http/client/response_bytes", "HTTP response body size (uncompressed)", stats::UNIT_BYTES)
// Deprecated: Use ClientRoundtripLatency.
export let client_latency = stats::float64_val("opencensus.io/http/client/latency", "End-to-end latency", stats::UNIT_MILLISECONDS)

// The following client HTTP measures are supported for use in custom views.
export let client_sent_bytes = stats::int64_val("opencensus.io/http/client/sent_bytes", "Total bytes sent in request body (not including headers)", stats::UNIT_BYTES)
export let client_received_bytes = stats::int64_val("opencensus.io/http/client/received_bytes", "Total bytes received in response bodies (not including headers but including error responses with bodies)", stats::UNIT_BYTES)
export let client_roundtrip_latency = stats::float64_val("opencensus.io/http/client/roundtrip_latency", "Time between first byte of request headers sent to last byte of response received, or terminal error", stats::UNIT_MILLISECONDS)

// The following server HTTP measures are supported for use in custom views:
export let server_request_count = stats::int64_val("opencensus.io/http/server/request_count", "Number of HTTP requests started", stats::UNIT_DIMENSIONLESS)
export let server_request_bytes = stats::int64_val("opencensus.io/http/server/request_bytes", "HTTP request body size if set as ContentLength (uncompressed)", stats::UNIT_BYTES)
export let server_response_bytes = stats::int64_val("opencensus.io/http/server/response_bytes", "HTTP response body size (uncompressed)", stats::UNIT_BYTES)
export let server_latency = stats::float64_val("opencensus.io/http/server/latency", "End-to-end latency", stats::UNIT_MILLISECONDS)

// The following tags are applied to stats recorded by this package. Host, Path
// and Method are applied to all measures. StatusCode is not applied to
// ClientRequestCount or ServerRequestCount, since it is recorded before the status is known.
// Host is the value of the HTTP Host header.
//
// The value of this tag can be controlled by the HTTP client, so you need
// to watch out for potentially generating high-cardinality labels in your
// metrics backend if you use this tag in views.
export let host = tag::must_new_key("http.host")
// StatusCode is the numeric HTTP response status code,
// or "error" if a transport error occurred and no status code was read.
export let status_code = tag::must_new_key("http.status")
// Path is the URL path (not including query string) in the request.
//
// The value of this tag can be controlled by the HTTP client, so you need
// to watch out for potentially generating high-cardinality labels in your
// metrics backend if you use this tag in views.
export let path = tag::must_new_key("http.path")
// Method is the HTTP method of the request, capitalized (GET, POST, etc.).
export let method = tag::must_new_key("http.method")
// KeyServerRoute is a low cardinality string representing the logical
// handler of the request. This is usually the pattern registered on the a
// ServeMux (or similar string).
export let key_server_route = tag::must_new_key("http_server_route")

// Client tag keys.
// KeyClientMethod is the HTTP method, capitalized (i.e. GET, POST, PUT, DELETE, etc.).
export let key_client_method = tag::must_new_key("http_client_method")
// KeyClientPath is the URL path (not including query string).
export let key_client_path = tag::must_new_key("http_client_path")
// KeyClientStatus is the HTTP status code as an integer (e.g. 200, 404, 500.), or "error" if no response status line was received.
export let key_client_status = tag::must_new_key("http_client_status")
// KeyClientHost is the value of the request Host header.
export let key_client_host = tag::must_new_key("http_client_host")

// Default distributions used by views in this package.
export let default_size_distribution = view::distribution(1024, 2048, 4096, 16384, 65536, 262144, 1048576, 4194304, 16777216, 67108864, 268435456, 1073741824, 4294967296)
export let default_latency_distribution = view::distribution(1, 2, 3, 4, 5, 6, 8, 10, 13, 16, 20, 25, 30, 40, 50, 65, 80, 100, 130, 160, 200, 250, 300, 400, 500, 650, 800, 1000, 2000, 5000, 10000, 20000, 50000, 100000)

// Package ochttp provides some convenience views for client measures.
// You still need to register these views for data to actually be collected.
export let client_sent_bytes_distribution = &view::View { name: "opencensus.io/http/client/sent_bytes", measure: client_sent_bytes, aggregation: default_size_distribution, description: "Total bytes sent in request body (not including headers), by HTTP method and response status", tag_keys: ([tag::Key]) { key_client_method, key_client_status } }
export let client_received_bytes_distribution = &view::View { name: "opencensus.io/http/client/received_bytes", measure: client_received_bytes, aggregation: default_size_distribution, description: "Total bytes received in response bodies (not including headers but including error responses with bodies), by HTTP method and response status", tag_keys: ([tag::Key]) { key_client_method, key_client_status } }
export let client_roundtrip_latency_distribution = &view::View { name: "opencensus.io/http/client/roundtrip_latency", measure: client_roundtrip_latency, aggregation: default_latency_distribution, description: "End-to-end latency, by HTTP method and response status", tag_keys: ([tag::Key]) { key_client_method, key_client_status } }
export let client_completed_count = &view::View { name: "opencensus.io/http/client/completed_count", measure: client_roundtrip_latency, aggregation: view::count(), description: "Count of completed requests, by HTTP method and response status", tag_keys: ([tag::Key]) { key_client_method, key_client_status } }

// Deprecated: Old client Views.
// Deprecated: No direct replacement, but see ClientCompletedCount.
export let client_request_count_view = &view::View { name: "opencensus.io/http/client/request_count", description: "Count of HTTP requests started", measure: client_request_count, aggregation: view::count() }
// Deprecated: Use ClientSentBytesDistribution.
export let client_request_bytes_view = &view::View { name: "opencensus.io/http/client/request_bytes", description: "Size distribution of HTTP request body", measure: client_sent_bytes, aggregation: default_size_distribution }
// Deprecated: Use ClientReceivedBytesDistribution instead.
export let client_response_bytes_view = &view::View { name: "opencensus.io/http/client/response_bytes", description: "Size distribution of HTTP response body", measure: client_received_bytes, aggregation: default_size_distribution }
// Deprecated: Use ClientRoundtripLatencyDistribution instead.
export let client_latency_view = &view::View { name: "opencensus.io/http/client/latency", description: "Latency distribution of HTTP requests", measure: client_roundtrip_latency, aggregation: default_latency_distribution }
// Deprecated: Use ClientCompletedCount instead.
export let client_request_count_by_method = &view::View { name: "opencensus.io/http/client/request_count_by_method", description: "Client request count by HTTP method", tag_keys: ([tag::Key]) { method }, measure: client_sent_bytes, aggregation: view::count() }
// Deprecated: Use ClientCompletedCount instead.
export let client_response_count_by_status_code = &view::View { name: "opencensus.io/http/client/response_count_by_status_code", description: "Client response count by status code", tag_keys: ([tag::Key]) { status_code }, measure: client_roundtrip_latency, aggregation: view::count() }

// Package ochttp provides some convenience views for server measures.
// You still need to register these views for data to actually be collected.
export let server_request_count_view = &view::View { name: "opencensus.io/http/server/request_count", description: "Count of HTTP requests started", measure: server_request_count, aggregation: view::count() }
export let server_request_bytes_view = &view::View { name: "opencensus.io/http/server/request_bytes", description: "Size distribution of HTTP request body", measure: server_request_bytes, aggregation: default_size_distribution }
export let server_response_bytes_view = &view::View { name: "opencensus.io/http/server/response_bytes", description: "Size distribution of HTTP response body", measure: server_response_bytes, aggregation: default_size_distribution }
export let server_latency_view = &view::View { name: "opencensus.io/http/server/latency", description: "Latency distribution of HTTP requests", measure: server_latency, aggregation: default_latency_distribution }
export let server_request_count_by_method = &view::View { name: "opencensus.io/http/server/request_count_by_method", description: "Server request count by HTTP method", tag_keys: ([tag::Key]) { method }, measure: server_request_count, aggregation: view::count() }
export let server_response_count_by_status_code = &view::View { name: "opencensus.io/http/server/response_count_by_status_code", description: "Server response count by status code", tag_keys: ([tag::Key]) { status_code }, measure: server_latency, aggregation: view::count() }

// DefaultClientViews are the default client views provided by this package.
// Deprecated: No replacement. Register the views you would like individually.
export let default_client_views = ([&view::View]) { client_request_count_view, client_request_bytes_view, client_response_bytes_view, client_latency_view, client_request_count_by_method, client_response_count_by_status_code }

// DefaultServerViews are the default server views provided by this package.
// Deprecated: No replacement. Register the views you would like individually.
export let default_server_views = ([&view::View]) { server_request_count_view, server_request_bytes_view, server_response_bytes_view, server_latency_view, server_request_count_by_method, server_response_count_by_status_code }
