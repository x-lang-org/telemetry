/*
 *
 * Copyright 2014 gRPC authors.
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

// Package credentials implements various credentials supported by gRPC library,
// which encapsulate all the state needed by a client to authenticate with a
// server and make various assertions, e.g., about the client's identity, role,
// or whether it is authorized to make a particular call.

module credentials

import context
import errors
import fmt
import net
import "google.golang.org/grpc/attributes"
import "google.golang.org/grpc/internal/credentials" as icredentials
import "google.golang.org/protobuf/proto"

// PerRPCCredentials defines the common interface for the credentials which need to
// attach security information to every RPC (e.g., oauth2).
export interface PerRPCCredentials {
    function get_request_metadata(ctx: context::Context, uri: [string]...) -> ({string: string}, Error)
    function require_transport_security() -> boolean
}

// SecurityLevel defines the protection level on an established connection.
//
// This API is experimental.
export type SecurityLevel = integer

// InvalidSecurityLevel indicates an invalid security level.
// The zero SecurityLevel value is invalid for backward compatibility.
export const INVALID_SECURITY_LEVEL: SecurityLevel = 0
// NoSecurity indicates a connection is insecure.
export const NO_SECURITY: SecurityLevel = 1
// IntegrityOnly indicates a connection only provides integrity protection.
export const INTEGRITY_ONLY: SecurityLevel = 2
// PrivacyAndIntegrity indicates a connection provides both privacy and integrity protection.
export const PRIVACY_AND_INTEGRITY: SecurityLevel = 3

// String returns SecurityLevel in a string format.
export function (s: SecurityLevel).string() -> string {
    when s is {
        NO_SECURITY => {
            return "NoSecurity"
        }
        INTEGRITY_ONLY => {
            return "IntegrityOnly"
        }
        PRIVACY_AND_INTEGRITY => {
            return "PrivacyAndIntegrity"
        }
    }
    return fmt::sprintf("invalid SecurityLevel: %v", (s as integer))
}

// CommonAuthInfo contains authenticated information common to AuthInfo implementations.
// It should be embedded in a struct implementing AuthInfo to provide additional information
// about the credentials.
//
// This API is experimental.
export struct CommonAuthInfo {
    export security_level: SecurityLevel `json:"SecurityLevel" xml:"SecurityLevel,xdefault"`,
}

// GetCommonAuthInfo returns the pointer to CommonAuthInfo struct.
export function (c: CommonAuthInfo).get_common_auth_info() -> CommonAuthInfo {
    return c
}

// ProtocolInfo provides static information regarding transport credentials.
export struct ProtocolInfo {
    export protocol_version: string `json:"ProtocolVersion" xml:"ProtocolVersion,xdefault"`,
    export security_protocol: string `json:"SecurityProtocol" xml:"SecurityProtocol,xdefault"`,
    export security_version: string `json:"SecurityVersion" xml:"SecurityVersion,xdefault"`,
    export server_name: string `json:"ServerName" xml:"ServerName,xdefault"`,
}

// AuthInfo defines the common interface for the auth information the users are interested in.
// A struct that implements AuthInfo should embed CommonAuthInfo by including additional
// information about the credentials in it.
export interface AuthInfo {
    function auth_type() -> string
}

// AuthorityValidator validates the authority used to override the `:authority`
// header. This is an optional interface that implementations of AuthInfo can
// implement if they support per-RPC authority overrides. It is invoked when the
// application attempts to override the HTTP/2 `:authority` header using the
// CallAuthority call option.
export interface AuthorityValidator {
    function validate_authority(authority: string) -> Error
}

// ErrConnDispatched indicates that rawConn has been dispatched out of gRPC
// and the caller should not close rawConn.
export let err_conn_dispatched = errors::new("credentials: rawConn is dispatched out of gRPC")

// TransportCredentials defines the common interface for all the live gRPC wire
// protocols and supported transport security protocols (e.g., TLS, SSL).
export interface TransportCredentials {
    function client_handshake(context::Context, string, net::Conn) -> (net::Conn, AuthInfo, Error)
    function server_handshake(net::Conn) -> (net::Conn, AuthInfo, Error)
    function info() -> ProtocolInfo
    function clone() -> TransportCredentials
    function override_server_name(string) -> Error
}

// Bundle is a combination of TransportCredentials and PerRPCCredentials.
//
// It also contains a mode switching method, so it can be used as a combination
// of different credential policies.
//
// Bundle cannot be used together with individual TransportCredentials.
// PerRPCCredentials from Bundle will be appended to other PerRPCCredentials.
//
// This API is experimental.
export interface Bundle {
    function transport_credentials() -> TransportCredentials
    function per_rpc_credentials() -> PerRPCCredentials
    function new_with_mode(mode: string) -> (Bundle, Error)
}

// RequestInfo contains request data attached to the context passed to GetRequestMetadata calls.
//
// This API is experimental.
export struct RequestInfo {
    export method: string `json:"Method" xml:"Method,xdefault"`,
    export auth_info: AuthInfo `json:"AuthInfo" xml:"AuthInfo,xdefault"`,
}

// requestInfoKey is a struct to be used as the key to store RequestInfo in a
// context.
struct RequestInfoKey {
}

// RequestInfoFromContext extracts the RequestInfo from the context if it exists.
//
// This API is experimental.
export function request_info_from_context(ctx: context::Context) -> (RequestInfo, boolean) {
    let mutable ri: RequestInfo = RequestInfo {}
    _ = ri
    let mutable ok: boolean = false
    _ = ok
    (ri, ok) = assert_as<RequestInfo>(ctx.value(RequestInfoKey {}))
    return (ri, ok)
}

// NewContextWithRequestInfo creates a new context from ctx and attaches ri to it.
//
// This RequestInfo will be accessible via RequestInfoFromContext.
//
// Intended to be used from tests for PerRPCCredentials implementations (that
// often need to check connection's SecurityLevel). Should not be used from
// non-test code: the gRPC client already prepares a context with the correct
// RequestInfo attached when calling PerRPCCredentials.GetRequestMetadata.
//
// This API is experimental.
export function new_context_with_request_info(ctx: context::Context, ri: RequestInfo) -> context::Context {
    return context::with_value(ctx, RequestInfoKey {}, ri)
}

// ClientHandshakeInfo holds data to be passed to ClientHandshake. This makes
// it possible to pass arbitrary data to the handshaker from gRPC, resolver,
// balancer etc. Individual credential implementations control the actual
// format of the data that they are willing to receive.
//
// This API is experimental.
export struct ClientHandshakeInfo {
    export attributes: &attributes::Attributes `json:"Attributes" xml:"Attributes,xdefault"`,
}

// ClientHandshakeInfoFromContext returns the ClientHandshakeInfo struct stored
// in ctx.
//
// This API is experimental.
export function client_handshake_info_from_context(ctx: context::Context) -> ClientHandshakeInfo {
    let (chi, _) = try_as<ClientHandshakeInfo>(icredentials::client_handshake_info_from_context(ctx))
    return chi
}

// CheckSecurityLevel checks if a connection's security level is greater than or equal to the specified one.
// It returns success if 1) the condition is satisfied or 2) AuthInfo struct does not implement GetCommonAuthInfo() method
// or 3) CommonAuthInfo.SecurityLevel has an invalid zero value. For 2) and 3), it is for the purpose of backward-compatibility.
//
// This API is experimental.
export function check_security_level(ai: AuthInfo, level: SecurityLevel) -> Error {
    interface InternalInfo {
        function get_common_auth_info() -> CommonAuthInfo
    }
    if ai == nil {
        return errors::new("AuthInfo is nil")
    }
    {
        let (ci, ok) = try_as<InternalInfo>(ai)
        if ok {
            if ci.get_common_auth_info().security_level == INVALID_SECURITY_LEVEL {
                return nil
            }
            if ci.get_common_auth_info().security_level < level {
                return fmt::errorf("requires SecurityLevel %v; connection has %v", level, ci.get_common_auth_info().security_level)
            }
        }
    }
    return nil
}

// ChannelzSecurityInfo defines the interface that security protocols should implement
// in order to provide security info to channelz.
//
// This API is experimental.
export interface ChannelzSecurityInfo {
    function get_security_value() -> ChannelzSecurityValue
}

// ChannelzSecurityValue defines the interface that GetSecurityValue() return value
// should satisfy. This interface should only be satisfied by *TLSChannelzSecurityValue
// and *OtherChannelzSecurityValue.
//
// This API is experimental.
export interface ChannelzSecurityValue {
    private function is_channelz_security_value()
}

// OtherChannelzSecurityValue defines the struct that non-TLS protocol should return
// from GetSecurityValue(), which contains protocol specific security info. Note
// the Value field will be sent to users of channelz requesting channel info, and
// thus sensitive info should better be avoided.
//
// This API is experimental.
export struct OtherChannelzSecurityValue {
    export ChannelzSecurityValue,
    export name: string `json:"Name" xml:"Name,xdefault"`,
    export value: proto::Message `json:"Value" xml:"Value,xdefault"`,
}
