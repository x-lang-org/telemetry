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

// Package resolver defines APIs for name resolution in gRPC.
// All APIs in this package are experimental.

module resolver

import context
import errors
import fmt
import net
import net.url
import strings
import "google.golang.org/grpc/attributes"
import "google.golang.org/grpc/credentials"
import "google.golang.org/grpc/experimental/stats"
import "google.golang.org/grpc/internal"
import "google.golang.org/grpc/serviceconfig"

// m is a map from scheme to resolver builder.
let mutable m = ({string: Builder})::new()
// defaultScheme is the default scheme to use.
let mutable default_scheme = "passthrough"

// Register registers the resolver builder to the resolver map. b.Scheme will
// be used as the scheme registered with this builder. The registry is case
// sensitive, and schemes should not contain any uppercase characters.
//
// NOTE: this function must only be called during initialization time (i.e. in
// an init() function), and is not thread-safe. If multiple Resolvers are
// registered with the same name, the one registered last will take effect.
export function register(b: Builder) {
    m[b.scheme()] = b
}

// Get returns the resolver builder registered with the given scheme.
//
// If no builder is register with the scheme, nil will be returned.
export function get(scheme: string) -> Builder {
    {
        let (b, ok) = m[scheme]
        if ok {
            return b
        }
    }
    return nil
}

// SetDefaultScheme sets the default scheme that will be used. The default
// scheme is initially set to "passthrough".
//
// NOTE: this function must only be called during initialization time (i.e. in
// an init() function), and is not thread-safe. The scheme set last overrides
// previously set values.
export function set_default_scheme(scheme: string) {
    default_scheme = scheme
    internal::user_set_default_scheme = true
}

// GetDefaultScheme gets the default scheme that will be used by grpc.Dial.  If
// SetDefaultScheme is never called, the default scheme used by grpc.NewClient is "dns" instead.
export function get_default_scheme() -> string {
    return default_scheme
}

// Address represents a server the client connects to.
//
// # Experimental
//
// Notice: This type is EXPERIMENTAL and may be changed or removed in a
// later release.
export struct Address {
    export addr: string `json:"Addr" xml:"Addr,xdefault"`,
    export server_name: string `json:"ServerName" xml:"ServerName,xdefault"`,
    export attributes: &attributes::Attributes `json:"Attributes" xml:"Attributes,xdefault"`,
    export balancer_attributes: &attributes::Attributes `json:"BalancerAttributes" xml:"BalancerAttributes,xdefault"`,
    export metadata: any `json:"Metadata" xml:"Metadata,xdefault"`,
}

// Equal returns whether a and o are identical.  Metadata is compared directly,
// not with any recursive introspection.
//
// This method compares all fields of the address. When used to tell apart
// addresses during subchannel creation or connection establishment, it might be
// more appropriate for the caller to implement custom equality logic.
export function (a: Address).equal(o: Address) -> boolean {
    return (a.addr == o.addr) and (a.server_name == o.server_name) and a.attributes.equal(o.attributes) and a.balancer_attributes.equal(o.balancer_attributes) and (a.metadata == o.metadata)
}

// String returns JSON formatted string representation of the address.
export function (a: Address).string() -> string {
    let sb: strings::Builder = strings::Builder {}
    sb.write_string(fmt::sprintf("{Addr: %q, ", a.addr))
    sb.write_string(fmt::sprintf("ServerName: %q, ", a.server_name))
    if a.attributes != nil {
        sb.write_string(fmt::sprintf("Attributes: %v, ", a.attributes.string()))
    }
    if a.balancer_attributes != nil {
        sb.write_string(fmt::sprintf("BalancerAttributes: %v", a.balancer_attributes.string()))
    }
    sb.write_string("}")
    return sb.string()
}

// BuildOptions includes additional information for the builder to create
// the resolver.
export struct BuildOptions {
    export disable_service_config: boolean `json:"DisableServiceConfig" xml:"DisableServiceConfig,xdefault"`,
    export dial_creds: credentials::TransportCredentials `json:"DialCreds" xml:"DialCreds,xdefault"`,
    export creds_bundle: credentials::Bundle `json:"CredsBundle" xml:"CredsBundle,xdefault"`,
    export dialer: (context::Context, string) -> (net::Conn, Error) `json:"Dialer" xml:"Dialer,xdefault"`,
    export authority: string `json:"Authority" xml:"Authority,xdefault"`,
    export metrics_recorder: stats::MetricsRecorder `json:"MetricsRecorder" xml:"MetricsRecorder,xdefault"`,
}

// An Endpoint is one network endpoint, or server, which may have multiple
// addresses with which it can be accessed.
// TODO(i/8773) : make resolver.Endpoint and resolver.Address immutable
export struct Endpoint {
    export addresses: [Address] `json:"Addresses" xml:"Addresses,xdefault"`,
    export attributes: &attributes::Attributes `json:"Attributes" xml:"Attributes,xdefault"`,
}

// State contains the current Resolver state relevant to the ClientConn.
export struct State {
    export addresses: [Address] `json:"Addresses" xml:"Addresses,xdefault"`,
    export endpoints: [Endpoint] `json:"Endpoints" xml:"Endpoints,xdefault"`,
    export service_config: &serviceconfig::ParseResult `json:"ServiceConfig" xml:"ServiceConfig,xdefault"`,
    export attributes: &attributes::Attributes `json:"Attributes" xml:"Attributes,xdefault"`,
}

// ClientConn contains the callbacks for resolver to notify any updates
// to the gRPC ClientConn.
//
// This interface is to be implemented by gRPC. Users should not need a
// brand new implementation of this interface. For the situations like
// testing, the new implementation should embed this interface. This allows
// gRPC to add new methods to this interface.
export interface ClientConn {
    function update_state(State) -> Error
    function report_error(Error)
    function new_address(addresses: [Address])
    function parse_service_config(service_config_json: string) -> &serviceconfig::ParseResult
}

// Target represents a target for gRPC, as specified in:
// https://github.com/grpc/grpc/blob/master/doc/naming.md.
// It is parsed from the target string that gets passed into Dial or DialContext
// by the user. And gRPC passes it to the resolver and the balancer.
//
// If the target follows the naming spec, and the parsed scheme is registered
// with gRPC, we will parse the target string according to the spec. If the
// target does not contain a scheme or if the parsed scheme is not registered
// (i.e. no corresponding resolver available to resolve the endpoint), we will
// apply the default scheme, and will attempt to reparse it.
export struct Target {
    export url: url::URL `json:"URL" xml:"URL,xdefault"`,
}

// Endpoint retrieves endpoint without leading "/" from either `URL.Path`
// or `URL.Opaque`. The latter is used when the former is empty.
export function (t: Target).endpoint() -> string {
    let mutable endpoint = t.url.path
    if endpoint == "" {
        endpoint = t.url.opaque
    }
    return strings::trim_prefix(endpoint, "/")
}

// String returns the canonical string representation of Target.
export function (t: Target).string() -> string {
    return t.url.scheme + "://" + t.url.host + "/" + t.endpoint()
}

// Builder creates a resolver that will be used to watch name resolution updates.
export interface Builder {
    function build(target: Target, cc: ClientConn, opts: BuildOptions) -> (Resolver, Error)
    function scheme() -> string
}

// ResolveNowOptions includes additional information for ResolveNow.
export struct ResolveNowOptions {
}

// Resolver watches for the updates on the specified target.
// Updates include address updates and service config updates.
export interface Resolver {
    function resolve_now(ResolveNowOptions)
    function close()
}

// AuthorityOverrider is implemented by Builders that wish to override the
// default authority for the ClientConn.
// By default, the authority used is target.Endpoint().
export interface AuthorityOverrider {
    function override_authority(Target) -> string
}

// ValidateEndpoints validates endpoints from a petiole policy's perspective.
// Petiole policies should call this before calling into their children. See
// [gRPC A61](https://github.com/grpc/proposal/blob/master/A61-IPv4-IPv6-dualstack-backends.md)
// for details.
export function validate_endpoints(endpoints: [Endpoint]) -> Error {
    if endpoints.length() == 0 {
        return errors::new("endpoints list is empty")
    }
    for endpoint in endpoints {
        for _ in endpoint.addresses {
            return nil
        }
    }
    return errors::new("endpoints list contains no addresses")
}
