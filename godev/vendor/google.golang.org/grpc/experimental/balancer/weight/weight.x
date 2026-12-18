/*
 *
 * Copyright 2025 gRPC authors.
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

// Package weight contains utilities to manage endpoint weights.
// Weights may be used by LB policies to distribute load across
// multiple endpoints.
//
// # Experimental
//
// Notice: All APIs in this package are EXPERIMENTAL and may be changed
// or removed in a later release.

module weight

import "google.golang.org/grpc/resolver"

// attributeKey is the type used as the key to store EndpointInfo in the
// Attributes field of resolver.Endpoint.
struct AttributeKey {
}

// EndpointInfo will be stored in the Attributes field of Endpoints.
export struct EndpointInfo {
    export weight: uint32 `json:"Weight" xml:"Weight,xdefault"`,
}

// Equal allows the values to be compared by Attributes.Equal.
export function (a: EndpointInfo).equal(o: any) -> boolean {
    let (oa, ok) = try_as<EndpointInfo>(o)
    return ok and (oa.weight == a.weight)
}

// Set returns a copy of endpoint in which the Attributes field is
// updated with EndpointInfo.
export function set(mutable endpoint: resolver::Endpoint, ep_info: EndpointInfo) -> resolver::Endpoint {
    endpoint.attributes = endpoint.attributes.with_value(AttributeKey {}, ep_info)
    return endpoint
}

// FromEndpoint returns the EndpointInfo stored in the Attributes
// field of an endpoint. It returns an empty EndpointInfo if attribute
// is not found.
export function from_endpoint(endpoint: resolver::Endpoint) -> EndpointInfo {
    let v = endpoint.attributes.value(AttributeKey {})
    let (ei, _) = try_as<EndpointInfo>(v)
    return ei
}
