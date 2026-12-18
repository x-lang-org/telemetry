/*
 *
 * Copyright 2023 Google LLC
 *
 * Licensed under the Apache License, Version 2.0 (the "License");
 * you may not use this file except in compliance with the License.
 * You may obtain a copy of the License at
 *
 *     https://www.apache.org/licenses/LICENSE-2.0
 *
 * Unless required by applicable law or agreed to in writing, software
 * distributed under the License is distributed on an "AS IS" BASIS,
 * WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
 * See the License for the specific language governing permissions and
 * limitations under the License.
 *
 */

// Package fallback provides default implementations of fallback options when S2A fails.

module fallback

import context
import crypto.tls
import fmt
import net
import "google.golang.org/grpc/credentials"
import "google.golang.org/grpc/grpclog"

const ALPN_PROTO_STR_H2 = "h2"
const ALPN_PROTO_STR_HTTP = "http/1.1"
const DEFAULT_HTTPS_PORT = "443"

// FallbackTLSConfigGRPC is a tls.Config used by the DefaultFallbackClientHandshakeFunc function.
// It supports GRPC use case, thus the alpn is set to 'h2'.
export let mutable fallback_tls_config_grpc = tls::Config { min_version: tls::VERSION_TLS13, client_session_cache: nil, next_protos: ([string]) { ALPN_PROTO_STR_H2 } }

// FallbackTLSConfigHTTP is a tls.Config used by the DefaultFallbackDialerAndAddress func.
// It supports the HTTP use case and the alpn is set to both 'http/1.1' and 'h2'.
export let mutable fallback_tls_config_http = tls::Config { min_version: tls::VERSION_TLS13, client_session_cache: nil, next_protos: ([string]) { ALPN_PROTO_STR_H2, ALPN_PROTO_STR_HTTP } }

// ClientHandshake establishes a TLS connection and returns it, plus its auth info.
// Inputs:
//
//	targetServer: the server attempted with S2A.
//	conn: the tcp connection to the server at address targetServer that was passed into S2A's ClientHandshake func.
//	            If fallback is successful, the `conn` should be closed.
//	err: the error encountered when performing the client-side TLS handshake with S2A.
export type ClientHandshake = (ctx: context::Context, target_server: string, conn: net::Conn, err: Error) -> (net::Conn, credentials::AuthInfo, Error)

// DefaultFallbackClientHandshakeFunc returns a ClientHandshake function,
// which establishes a TLS connection to the provided fallbackAddr, returns the new connection and its auth info.
// Example use:
//
//	transportCreds, _ = s2a.NewClientCreds(&s2a.ClientOptions{
//		S2AAddress: s2aAddress,
//		FallbackOpts: &s2a.FallbackOptions{ // optional
//			FallbackClientHandshakeFunc: fallback.DefaultFallbackClientHandshakeFunc(fallbackAddr),
//		},
//	})
//
// The fallback server's certificate must be verifiable using OS root store.
// The fallbackAddr is expected to be a network address, e.g. example.com:port. If port is not specified,
// it uses default port 443.
// In the returned function's TLS config, ClientSessionCache is explicitly set to nil to disable TLS resumption,
// and min TLS version is set to 1.3.
export function default_fallback_client_handshake_func(fallback_addr: string) -> (ClientHandshake, Error) {
    let fallback_dialer = tls::Dialer { config: &fallback_tls_config_grpc }
    return default_fallback_client_handshake_func_internal(fallback_addr, fallback_dialer.dial_context)
}

function default_fallback_client_handshake_func_internal(fallback_addr: string, dial_context_func: (context::Context, string, string) -> (net::Conn, Error)) -> (ClientHandshake, Error) {
    let (fallback_server_addr, err) = process_fallback_addr(fallback_addr)
    if err != nil {
        if grpclog::v(1) {
            grpclog::infof("error processing fallback address [%s]: %v", fallback_addr, err)
        }
        return (nil, err)
    }
    return (function(ctx: context::Context, target_server: string, conn: net::Conn, s2a_err: Error) -> (net::Conn, credentials::AuthInfo, Error) {
        let (fb_conn, fb_err) = dial_context_func(ctx, "tcp", fallback_server_addr)
        if fb_err != nil {
            grpclog::infof("dialing to fallback server %s failed: %v", fallback_server_addr, fb_err)
            return (nil, nil, fmt::errorf("dialing to fallback server %s failed: %v; S2A client handshake with %s error: %w", fallback_server_addr, fb_err, target_server, s2a_err))
        }
        let (tc, success) = try_as<&tls::Conn>(fb_conn)
        if not success {
            grpclog::infof("the connection with fallback server is expected to be tls but isn't")
            return (nil, nil, fmt::errorf("the connection with fallback server is expected to be tls but isn't; S2A client handshake with %s error: %w", target_server, s2a_err))
        }
        let tls_info = credentials::TLSInfo { state: tc.connection_state(), CommonAuthInfo: credentials::CommonAuthInfo { security_level: credentials::PRIVACY_AND_INTEGRITY } }
        if grpclog::v(1) {
            grpclog::infof("ConnectionState.NegotiatedProtocol: %v", tc.connection_state().negotiated_protocol)
            grpclog::infof("ConnectionState.HandshakeComplete: %v", tc.connection_state().handshake_complete)
            grpclog::infof("ConnectionState.ServerName: %v", tc.connection_state().server_name)
        }
        conn.close()
        return (fb_conn, tls_info, nil)
    }, nil)
}

// DefaultFallbackDialerAndAddress returns a TLS dialer and the network address to dial.
// Example use:
//
//	    fallbackDialer, fallbackServerAddr := fallback.DefaultFallbackDialerAndAddress(fallbackAddr)
//		dialTLSContext := s2a.NewS2aDialTLSContextFunc(&s2a.ClientOptions{
//			S2AAddress:         s2aAddress, // required
//			FallbackOpts: &s2a.FallbackOptions{
//				FallbackDialer: &s2a.FallbackDialer{
//					Dialer:     fallbackDialer,
//					ServerAddr: fallbackServerAddr,
//				},
//			},
//	})
//
// The fallback server's certificate should be verifiable using OS root store.
// The fallbackAddr is expected to be a network address, e.g. example.com:port. If port is not specified,
// it uses default port 443.
// In the returned function's TLS config, ClientSessionCache is explicitly set to nil to disable TLS resumption,
// and min TLS version is set to 1.3.
export function default_fallback_dialer_and_address(fallback_addr: string) -> (&tls::Dialer, string, Error) {
    let (fallback_server_addr, err) = process_fallback_addr(fallback_addr)
    if err != nil {
        if grpclog::v(1) {
            grpclog::infof("error processing fallback address [%s]: %v", fallback_addr, err)
        }
        return (nil, "", err)
    }
    return (&tls::Dialer { config: &fallback_tls_config_http }, fallback_server_addr, nil)
}

function process_fallback_addr(fallback_addr: string) -> (string, Error) {
    let mutable fallback_server_addr: string = ""
    let mutable err: Error = nil
    if fallback_addr == "" {
        return ("", fmt::errorf("empty fallback address"))
    }
    (_, _, err) = net::split_host_port(fallback_addr)
    if err != nil {
        fallback_server_addr = net::join_host_port(fallback_addr, DEFAULT_HTTPS_PORT)
    } else {
        fallback_server_addr = fallback_addr
    }
    return (fallback_server_addr, nil)
}
