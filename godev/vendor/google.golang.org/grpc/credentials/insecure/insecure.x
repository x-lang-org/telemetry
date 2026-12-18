/*
 *
 * Copyright 2020 gRPC authors.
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

// Package insecure provides an implementation of the
// credentials.TransportCredentials interface which disables transport security.

module insecure

import context
import net
import "google.golang.org/grpc/credentials"

// NewCredentials returns a credentials which disables transport security.
//
// Note that using this credentials with per-RPC credentials which require
// transport security is incompatible and will cause RPCs to fail.
export function new_credentials() -> credentials::TransportCredentials {
    return InsecureTC {}
}

// insecureTC implements the insecure transport credentials. The handshake
// methods simply return the passed in net.Conn and set the security level to
// NoSecurity.
struct InsecureTC {
}

export function (self_recv: InsecureTC).client_handshake(_: context::Context, _: string, conn: net::Conn) -> (net::Conn, credentials::AuthInfo, Error) {
    return (conn, Info { CommonAuthInfo: credentials::CommonAuthInfo { security_level: credentials::NO_SECURITY } }, nil)
}

export function (self_recv: InsecureTC).server_handshake(conn: net::Conn) -> (net::Conn, credentials::AuthInfo, Error) {
    return (conn, Info { CommonAuthInfo: credentials::CommonAuthInfo { security_level: credentials::NO_SECURITY } }, nil)
}

export function (self_recv: InsecureTC).info() -> credentials::ProtocolInfo {
    return credentials::ProtocolInfo { security_protocol: "insecure" }
}

export function (self_recv: InsecureTC).clone() -> credentials::TransportCredentials {
    return InsecureTC {}
}

export function (self_recv: InsecureTC).override_server_name(_: string) -> Error {
    return nil
}

// info contains the auth information for an insecure connection.
// It implements the AuthInfo interface.
struct Info {
    export credentials::CommonAuthInfo,
}

// AuthType returns the type of info as a string.
export function (self_recv: Info).auth_type() -> string {
    return "insecure"
}

// ValidateAuthority allows any value to be overridden for the :authority
// header.
export function (self_recv: Info).validate_authority(_: string) -> Error {
    return nil
}

// insecureBundle implements an insecure bundle.
// An insecure bundle provides a thin wrapper around insecureTC to support
// the credentials.Bundle interface.
struct InsecureBundle {
}

// NewBundle returns a bundle with disabled transport security and no per rpc credential.
export function new_bundle() -> credentials::Bundle {
    return InsecureBundle {}
}

// NewWithMode returns a new insecure Bundle. The mode is ignored.
export function (self_recv: InsecureBundle).new_with_mode(_: string) -> (credentials::Bundle, Error) {
    return (InsecureBundle {}, nil)
}

// PerRPCCredentials returns an nil implementation as insecure
// bundle does not support a per rpc credential.
export function (self_recv: InsecureBundle).per_rpc_credentials() -> credentials::PerRPCCredentials {
    return nil
}

// TransportCredentials returns the underlying insecure transport credential.
export function (self_recv: InsecureBundle).transport_credentials() -> credentials::TransportCredentials {
    return new_credentials()
}
