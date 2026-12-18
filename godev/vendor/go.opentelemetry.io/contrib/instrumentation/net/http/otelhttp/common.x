// Copyright The OpenTelemetry Authors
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

module otelhttp

import net.http
import "go.opentelemetry.io/otel/attribute"
import "go.opentelemetry.io/otel/trace"

// Attribute keys that can be added to a span.
export const READ_BYTES_KEY = ("http.read_bytes" as attribute::Key)
export const READ_ERROR_KEY = ("http.read_error" as attribute::Key)
export const WROTE_BYTES_KEY = ("http.wrote_bytes" as attribute::Key)
export const WRITE_ERROR_KEY = ("http.write_error" as attribute::Key)

// Server HTTP metrics.
export const REQUEST_COUNT = "http.server.request_count"
export const REQUEST_CONTENT_LENGTH = "http.server.request_content_length"
export const RESPONSE_CONTENT_LENGTH = "http.server.response_content_length"
export const SERVER_LATENCY = "http.server.duration"

// Filter is a predicate used to determine whether a given http.request should
// be traced. A Filter must return true if the request should be traced.
export type Filter = (&http::Request) -> boolean

function new_tracer(tp: trace::TracerProvider) -> trace::Tracer {
    return tp.tracer(SCOPE_NAME, trace::with_instrumentation_version(version()))
}
