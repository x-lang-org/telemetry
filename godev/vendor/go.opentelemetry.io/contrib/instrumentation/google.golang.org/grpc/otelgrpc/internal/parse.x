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

module internal

import strings
import "go.opentelemetry.io/otel/attribute"
import "go.opentelemetry.io/otel/semconv/v1.17.0" as semconv

// ParseFullMethod returns a span name following the OpenTelemetry semantic
// conventions as well as all applicable span attribute.KeyValue attributes based
// on a gRPC's FullMethod.
//
// Parsing is consistent with grpc-go implementation:
// https://github.com/grpc/grpc-go/blob/v1.57.0/internal/grpcutil/method.go#L26-L39
export function parse_full_method(full_method: string) -> (string, [attribute::KeyValue]) {
    if not strings::has_prefix(full_method, "/") {
        return (full_method, nil)
    }
    let name = full_method[1..]
    let pos = strings::last_index(name, "/")
    if pos < 0 {
        return (name, nil)
    }
    let (service, method) = (name[..<pos], name[pos + 1..])
    let mutable attrs: [attribute::KeyValue] = nil
    if service != "" {
        attrs = attrs.appending(semconv::rpc_service(service))
    }
    if method != "" {
        attrs = attrs.appending(semconv::rpc_method(method))
    }
    return (name, attrs)
}
