/*
 *
 * Copyright 2018 gRPC authors.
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

// Package alts implements the ALTS credential support by gRPC library, which
// encapsulates all the state needed by a client to authenticate with a server
// using ALTS and make various assertions, e.g., about the client's identity,
// role, or whether it is authorized to make a particular call.
// This package is experimental.

module alts

import context
import errors
import fmt
import net
import sync
import time
import "google.golang.org/grpc/credentials"
import "google.golang.org/grpc/credentials/alts/internal" as core
import "google.golang.org/grpc/credentials/alts/internal/handshaker"
import "google.golang.org/grpc/credentials/alts/internal/handshaker/service"
import "google.golang.org/grpc/credentials/alts/internal/proto/grpc_gcp" as altspb
import "google.golang.org/grpc/grpclog"
import "google.golang.org/grpc/internal/googlecloud"

// hypervisorHandshakerServiceAddress represents the default ALTS gRPC
// handshaker service address in the hypervisor.
const HYPERVISOR_HANDSHAKER_SERVICE_ADDRESS = "dns:///metadata.google.internal.:8080"
// defaultTimeout specifies the server handshake timeout.
const DEFAULT_TIMEOUT = 30.0 * time::SECOND
// The following constants specify the minimum and maximum acceptable
// protocol versions.
const PROTOCOL_VERSION_MAX_MAJOR = 2
const PROTOCOL_VERSION_MAX_MINOR = 1
const PROTOCOL_VERSION_MIN_MAJOR = 2
const PROTOCOL_VERSION_MIN_MINOR = 1

let mutable vm_on_gcp: boolean
let mutable once: sync::Once
let max_rpc_version = &altspb::RpcProtocolVersions_Version { major: PROTOCOL_VERSION_MAX_MAJOR, minor: PROTOCOL_VERSION_MAX_MINOR }
let min_rpc_version = &altspb::RpcProtocolVersions_Version { major: PROTOCOL_VERSION_MIN_MAJOR, minor: PROTOCOL_VERSION_MIN_MINOR }
// ErrUntrustedPlatform is returned from ClientHandshake and
// ServerHandshake is running on a platform where the trustworthiness of
// the handshaker service is not guaranteed.
export let err_untrusted_platform = errors::new("ALTS: untrusted platform. ALTS is only supported on GCP")
let logger = grpclog::component("alts")

// AuthInfo exposes security information from the ALTS handshake to the
// application. This interface is to be implemented by ALTS. Users should not
// need a brand new implementation of this interface. For situations like
// testing, any new implementation should embed this interface. This allows
// ALTS to add new methods to this interface.
export interface AuthInfo {
    function application_protocol() -> string
    function record_protocol() -> string
    function security_level() -> altspb::SecurityLevel
    function peer_service_account() -> string
    function local_service_account() -> string
    function peer_rpc_versions() -> &altspb::RpcProtocolVersions
}

// ClientOptions contains the client-side options of an ALTS channel. These
// options will be passed to the underlying ALTS handshaker.
export struct ClientOptions {
    export target_service_accounts: [string] `json:"TargetServiceAccounts" xml:"TargetServiceAccounts,xdefault"`,
    export handshaker_service_address: string `json:"HandshakerServiceAddress" xml:"HandshakerServiceAddress,xdefault"`,
}

// DefaultClientOptions creates a new ClientOptions object with the default
// values.
export function default_client_options() -> &ClientOptions {
    return &ClientOptions { handshaker_service_address: HYPERVISOR_HANDSHAKER_SERVICE_ADDRESS }
}

// ServerOptions contains the server-side options of an ALTS channel. These
// options will be passed to the underlying ALTS handshaker.
export struct ServerOptions {
    export handshaker_service_address: string `json:"HandshakerServiceAddress" xml:"HandshakerServiceAddress,xdefault"`,
}

// DefaultServerOptions creates a new ServerOptions object with the default
// values.
export function default_server_options() -> &ServerOptions {
    return &ServerOptions { handshaker_service_address: HYPERVISOR_HANDSHAKER_SERVICE_ADDRESS }
}

// altsTC is the credentials required for authenticating a connection using ALTS.
// It implements credentials.TransportCredentials interface.
struct AltsTC {
    info_field: &credentials::ProtocolInfo,
    side: core::Side,
    accounts: [string],
    hs_address: string,
    bound_access_token: string,
}

// NewClientCreds constructs a client-side ALTS TransportCredentials object.
export function new_client_creds(opts: &ClientOptions) -> credentials::TransportCredentials {
    return new_alts(core::CLIENT_SIDE, opts.target_service_accounts, opts.handshaker_service_address)
}

// NewServerCreds constructs a server-side ALTS TransportCredentials object.
export function new_server_creds(opts: &ServerOptions) -> credentials::TransportCredentials {
    return new_alts(core::SERVER_SIDE, nil, opts.handshaker_service_address)
}

function new_alts(side: core::Side, accounts: [string], mutable hs_address: string) -> credentials::TransportCredentials {
    once.do(function() {
        vm_on_gcp = googlecloud::on_gce()
    })
    if hs_address == "" {
        hs_address = HYPERVISOR_HANDSHAKER_SERVICE_ADDRESS
    }
    return &AltsTC { info_field: &credentials::ProtocolInfo { security_protocol: "alts", security_version: "1.0" }, side: side, accounts: accounts, hs_address: hs_address }
}

// ClientHandshake implements the client side handshake protocol.
export function (g: &AltsTC).client_handshake(mutable ctx: context::Context, addr: string, raw_conn: net::Conn) -> (net::Conn, credentials::AuthInfo, Error) {
    let mutable result_0: net::Conn = nil
    let mutable __1: credentials::AuthInfo = nil
    let mutable err: Error = nil
    function() {
        if not vm_on_gcp {
            (result_0, __1, err) = (nil, nil, err_untrusted_platform)
            return
        }
        let (hs_conn, _tmp) = service::dial(g.hs_address)
        err = _tmp
        if err != nil {
            (result_0, __1, err) = (nil, nil, err)
            return
        }
        let mutable cancel: context::CancelFunc = nil
        (ctx, cancel) = context::with_cancel(ctx)
        defer cancel()
        let mutable opts = handshaker::default_client_handshaker_options()
        opts.target_name = addr
        opts.target_service_accounts = g.accounts
        opts.rpc_versions = &altspb::RpcProtocolVersions { max_rpc_version: max_rpc_version, min_rpc_version: min_rpc_version }
        opts.bound_access_token = g.bound_access_token
        let (chs, _tmp_1) = handshaker::new_client_handshaker(ctx, hs_conn, raw_conn, opts)
        err = _tmp_1
        if err != nil {
            (result_0, __1, err) = (nil, nil, err)
            return
        }
        defer chs.close()
        let (sec_conn, auth_info, _tmp_2) = chs.client_handshake(ctx)
        err = _tmp_2
        if err != nil {
            (result_0, __1, err) = (nil, nil, err)
            return
        }
        let (alts_auth_info, ok) = try_as<AuthInfo>(auth_info)
        if not ok {
            (result_0, __1, err) = (nil, nil, errors::new("client-side auth info is not of type alts.AuthInfo"))
            return
        }
        let (match, _) = check_rpc_versions(opts.rpc_versions, alts_auth_info.peer_rpc_versions())
        if not match {
            (result_0, __1, err) = (nil, nil, fmt::errorf("server-side RPC versions are not compatible with this client, local versions: %v, peer versions: %v", opts.rpc_versions, alts_auth_info.peer_rpc_versions()))
            return
        }
        (result_0, __1, err) = (sec_conn, auth_info, nil)
        return
    }()
    return (result_0, __1, err)
}

// ServerHandshake implements the server side ALTS handshaker.
export function (g: &AltsTC).server_handshake(raw_conn: net::Conn) -> (net::Conn, credentials::AuthInfo, Error) {
    let mutable result_0: net::Conn = nil
    let mutable __1: credentials::AuthInfo = nil
    let mutable err: Error = nil
    function() {
        if not vm_on_gcp {
            (result_0, __1, err) = (nil, nil, err_untrusted_platform)
            return
        }
        let (hs_conn, _tmp) = service::dial(g.hs_address)
        err = _tmp
        if err != nil {
            (result_0, __1, err) = (nil, nil, err)
            return
        }
        let (ctx, cancel) = context::with_timeout(context::background(), DEFAULT_TIMEOUT)
        defer cancel()
        let mutable opts = handshaker::default_server_handshaker_options()
        opts.rpc_versions = &altspb::RpcProtocolVersions { max_rpc_version: max_rpc_version, min_rpc_version: min_rpc_version }
        let (shs, _tmp_1) = handshaker::new_server_handshaker(ctx, hs_conn, raw_conn, opts)
        err = _tmp_1
        if err != nil {
            (result_0, __1, err) = (nil, nil, err)
            return
        }
        let (sec_conn, auth_info, _tmp_2) = shs.server_handshake(ctx)
        err = _tmp_2
        if err != nil {
            (result_0, __1, err) = (nil, nil, err)
            return
        }
        defer shs.close()
        let (alts_auth_info, ok) = try_as<AuthInfo>(auth_info)
        if not ok {
            (result_0, __1, err) = (nil, nil, errors::new("server-side auth info is not of type alts.AuthInfo"))
            return
        }
        let (match, _) = check_rpc_versions(opts.rpc_versions, alts_auth_info.peer_rpc_versions())
        if not match {
            (result_0, __1, err) = (nil, nil, fmt::errorf("client-side RPC versions is not compatible with this server, local versions: %v, peer versions: %v", opts.rpc_versions, alts_auth_info.peer_rpc_versions()))
            return
        }
        (result_0, __1, err) = (sec_conn, auth_info, nil)
        return
    }()
    return (result_0, __1, err)
}

export function (g: &AltsTC).info() -> credentials::ProtocolInfo {
    return *g.info_field
}

export function (g: &AltsTC).clone() -> credentials::TransportCredentials {
    let info = *g.info_field
    let mutable accounts: [string] = nil
    if g.accounts != nil {
        accounts = ([string])::with_length(g.accounts.length())
        accounts.copy_from(g.accounts)
    }
    return &AltsTC { info_field: &info, side: g.side, hs_address: g.hs_address, accounts: accounts, bound_access_token: g.bound_access_token }
}

export function (mutable g: &AltsTC).override_server_name(server_name_override: string) -> Error {
    g.info_field.server_name = server_name_override
    return nil
}

// compareRPCVersion returns 0 if v1 == v2, 1 if v1 > v2 and -1 if v1 < v2.
function compare_rpc_versions(v1: &altspb::RpcProtocolVersions_Version, v2: &altspb::RpcProtocolVersions_Version) -> integer {
    when {
        (v1.get_major() > v2.get_major()) | ((v1.get_major() == v2.get_major()) and (v1.get_minor() > v2.get_minor())) => {
            return 1
        }
        (v1.get_major() < v2.get_major()) | ((v1.get_major() == v2.get_major()) and (v1.get_minor() < v2.get_minor())) => {
            return -1
        }
    }
    return 0
}

// checkRPCVersions performs a version check between local and peer rpc protocol
// versions. This function returns true if the check passes which means both
// parties agreed on a common rpc protocol to use, and false otherwise. The
// function also returns the highest common RPC protocol version both parties
// agreed on.
function check_rpc_versions(local: &altspb::RpcProtocolVersions, peer: &altspb::RpcProtocolVersions) -> (boolean, &altspb::RpcProtocolVersions_Version) {
    if (local == nil) or (peer == nil) {
        logger.error("invalid checkRPCVersions argument, either local or peer is nil.")
        return (false, nil)
    }
    let mutable max_common_version = local.get_max_rpc_version()
    if compare_rpc_versions(local.get_max_rpc_version(), peer.get_max_rpc_version()) > 0 {
        max_common_version = peer.get_max_rpc_version()
    }
    let mutable min_common_version = peer.get_min_rpc_version()
    if compare_rpc_versions(local.get_min_rpc_version(), peer.get_min_rpc_version()) > 0 {
        min_common_version = local.get_min_rpc_version()
    }
    if compare_rpc_versions(max_common_version, min_common_version) < 0 {
        return (false, nil)
    }
    return (true, max_common_version)
}
