/*
 * Copyright 2021 gRPC authors.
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
 */

// Package xds contains functions, structs, and utilities for working with
// handshake cluster names, as well as shared components used by xds balancers
// and resolvers. It is separated from the top-level /internal package to
// avoid circular dependencies.

module xds

import fmt
import "google.golang.org/grpc/attributes"
import "google.golang.org/grpc/internal"
import "google.golang.org/grpc/internal/xds/clients"
import "google.golang.org/grpc/resolver"

// handshakeClusterNameKey is the type used as the key to store cluster name in
// the Attributes field of resolver.Address.
struct HandshakeClusterNameKey {
}

// SetXDSHandshakeClusterName returns a copy of addr in which the Attributes field
// is updated with the cluster name.
export function set_xds_handshake_cluster_name(mutable addr: resolver::Address, cluster_name: string) -> resolver::Address {
    addr.attributes = addr.attributes.with_value(HandshakeClusterNameKey {}, cluster_name)
    return addr
}

// GetXDSHandshakeClusterName returns cluster name stored in attr.
export function get_xds_handshake_cluster_name(attr: &attributes::Attributes) -> (string, boolean) {
    let v = attr.value(HandshakeClusterNameKey {})
    let (name, ok) = try_as<string>(v)
    return (name, ok)
}

// addressToTelemetryLabels prepares a telemetry label map from resolver
// address attributes.
function address_to_telemetry_labels(addr: resolver::Address) -> {string: string} {
    let (cluster, _) = get_xds_handshake_cluster_name(addr.attributes)
    let locality = locality_string(get_locality_id(addr))
    return ({string: string}) { "grpc.lb.locality": locality, "grpc.lb.backend_service": cluster }
}

// LocalityString generates a string representation of clients.Locality in the
// format specified in gRFC A76.
export function locality_string(l: clients::Locality) -> string {
    return fmt::sprintf("{region=%q, zone=%q, sub_zone=%q}", l.region, l.zone, l.sub_zone)
}

// IsLocalityEqual allows the values to be compared by Attributes.Equal.
export function is_locality_equal(l: clients::Locality, o: any) -> boolean {
    let (ol, ok) = try_as<clients::Locality>(o)
    if not ok {
        return false
    }
    return (l.region == ol.region) and (l.zone == ol.zone) and (l.sub_zone == ol.sub_zone)
}

// LocalityFromString converts a string representation of clients.locality as
// specified in gRFC A76, into a LocalityID struct.
export function locality_from_string(s: string) -> (clients::Locality, Error) {
    let mutable ret: clients::Locality = clients::Locality {}
    _ = ret
    let (_, err) = fmt::sscanf(s, "{region=%q, zone=%q, sub_zone=%q}", &ret.region, &ret.zone, &ret.sub_zone)
    if err != nil {
        return (clients::Locality {}, fmt::errorf("%s is not a well formatted locality ID, error: %v", s, err))
    }
    return (ret, nil)
}

type LocalityKeyType = string

const LOCALITY_KEY = ("grpc.xds.internal.address.locality" as LocalityKeyType)

// GetLocalityID returns the locality ID of addr.
export function get_locality_id(addr: resolver::Address) -> clients::Locality {
    let (path, _) = try_as<clients::Locality>(addr.balancer_attributes.value(LOCALITY_KEY))
    return path
}

// SetLocalityID sets locality ID in addr to l.
export function set_locality_id(mutable addr: resolver::Address, l: clients::Locality) -> resolver::Address {
    addr.balancer_attributes = addr.balancer_attributes.with_value(LOCALITY_KEY, l)
    return addr
}

// SetLocalityIDInEndpoint sets locality ID in endpoint to l.
export function set_locality_id_in_endpoint(mutable endpoint: resolver::Endpoint, l: clients::Locality) -> resolver::Endpoint {
    endpoint.attributes = endpoint.attributes.with_value(LOCALITY_KEY, l)
    return endpoint
}

// LocalityIDFromEndpoint returns the locality ID of ep.
export function locality_id_from_endpoint(ep: resolver::Endpoint) -> clients::Locality {
    let (path, _) = try_as<clients::Locality>(ep.attributes.value(LOCALITY_KEY))
    return path
}

// UnknownCSMLabels are TelemetryLabels emitted from CDS if CSM Telemetry Label
// data is not present in the CDS Resource.
export let unknown_csm_labels = ({string: string}) { "csm.service_name": "unknown", "csm.service_namespace_name": "unknown" }

function init() {
    internal::address_to_telemetry_labels = address_to_telemetry_labels
}
