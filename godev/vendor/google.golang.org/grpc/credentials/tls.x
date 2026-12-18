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

module credentials

import context
import crypto.tls
import crypto.x509
import fmt
import net
import net.url
import os
import "google.golang.org/grpc/grpclog"
import "google.golang.org/grpc/internal/credentials" as credinternal
import "google.golang.org/grpc/internal/envconfig"

const ALPN_FAILURE_HELP_MESSAGE = "If you upgraded from a grpc-go version earlier than 1.67, your TLS connections may have stopped working due to ALPN enforcement. For more details, see: https://github.com/grpc/grpc-go/issues/434"

let logger = grpclog::component("credentials")

// TLSInfo contains the auth information for a TLS authenticated connection.
// It implements the AuthInfo interface.
export struct TLSInfo {
    export state: tls::ConnectionState `json:"State" xml:"State,xdefault"`,
    export CommonAuthInfo,
    export spiffeid: &url::URL `json:"SPIFFEID" xml:"SPIFFEID,xdefault"`,
}

// AuthType returns the type of TLSInfo as a string.
export function (t: TLSInfo).auth_type() -> string {
    return "tls"
}

// ValidateAuthority validates the provided authority being used to override the
// :authority header by verifying it against the peer certificate. It returns a
// non-nil error if the validation fails.
export function (t: TLSInfo).validate_authority(authority: string) -> Error {
    let (mutable host, _, err) = net::split_host_port(authority)
    if err != nil {
        host = authority
    }
    if t.state.peer_certificates.length() == 0 {
        return fmt::errorf("credentials: no peer certificates found to verify authority %q", host)
    }
    return t.state.peer_certificates[0].verify_hostname(host)
}

// cipherSuiteLookup returns the string version of a TLS cipher suite ID.
function cipher_suite_lookup(cipher_suite_id: uint16) -> string {
    for s in tls::cipher_suites() {
        if s.id == cipher_suite_id {
            return s.name
        }
    }
    for s_1 in tls::insecure_cipher_suites() {
        if s_1.id == cipher_suite_id {
            return s_1.name
        }
    }
    return fmt::sprintf("unknown ID: %v", cipher_suite_id)
}

// GetSecurityValue returns security info requested by channelz.
export function (t: TLSInfo).get_security_value() -> ChannelzSecurityValue {
    let mutable v = &TLSChannelzSecurityValue { standard_name: cipher_suite_lookup(t.state.cipher_suite) }
    if t.state.peer_certificates.length() > 0 {
        v.remote_certificate = t.state.peer_certificates[0].raw
    }
    return v
}

// tlsCreds is the credentials required for authenticating a connection using TLS.
struct TlsCreds {
    config: &tls::Config,
}

export function (c: TlsCreds).info() -> ProtocolInfo {
    return ProtocolInfo { security_protocol: "tls", security_version: "1.2", server_name: c.config.server_name }
}

export function (c: &TlsCreds).client_handshake(ctx: context::Context, authority: string, raw_conn: net::Conn) -> (net::Conn, AuthInfo, Error) {
    let mutable err: Error = nil
    _ = err
    let mutable cfg = credinternal::clone_tls_config(c.config)
    let (mutable server_name, _, _tmp) = net::split_host_port(authority)
    err = _tmp
    if err != nil {
        server_name = authority
    }
    cfg.server_name = server_name
    let conn = tls::client(raw_conn, cfg)
    let mutable err_channel = Channel<Error>::new(1)
    concurrently { function() {
        err_channel.send(conn.handshake())
        close(err_channel)
    }() }
    wait race {
        let mutable err_1 = err_channel.receive() => {
            if err_1 != nil {
                conn.close()
                return (nil, nil, err_1)
            }
        }
        ctx.done().receive() => {
            conn.close()
            return (nil, nil, ctx.err())
        }
    }
    let np = conn.connection_state().negotiated_protocol
    if np == "" {
        if envconfig::enforce_alpn_enabled {
            conn.close()
            return (nil, nil, fmt::errorf("credentials: cannot check peer: missing selected ALPN property. %s", ALPN_FAILURE_HELP_MESSAGE))
        }
        logger.warningf("Allowing TLS connection to server %q with ALPN disabled. TLS connections to servers with ALPN disabled will be disallowed in future grpc-go releases", cfg.server_name)
    }
    let mutable tls_info = TLSInfo { state: conn.connection_state(), CommonAuthInfo: CommonAuthInfo { security_level: PRIVACY_AND_INTEGRITY } }
    let id = credinternal::spiffeid_from_state(conn.connection_state())
    if id != nil {
        tls_info.spiffeid = id
    }
    return (credinternal::wrap_syscall_conn(raw_conn, conn), tls_info, nil)
}

export function (c: &TlsCreds).server_handshake(raw_conn: net::Conn) -> (net::Conn, AuthInfo, Error) {
    let conn = tls::server(raw_conn, c.config)
    {
        let err = conn.handshake()
        if err != nil {
            conn.close()
            return (nil, nil, err)
        }
    }
    let cs = conn.connection_state()
    if cs.negotiated_protocol == "" {
        if envconfig::enforce_alpn_enabled {
            conn.close()
            return (nil, nil, fmt::errorf("credentials: cannot check peer: missing selected ALPN property. %s", ALPN_FAILURE_HELP_MESSAGE))
        } else if logger.v(2) {
            logger.info("Allowing TLS connection from client with ALPN disabled. TLS connections with ALPN disabled will be disallowed in future grpc-go releases")
        }
    }
    let mutable tls_info = TLSInfo { state: cs, CommonAuthInfo: CommonAuthInfo { security_level: PRIVACY_AND_INTEGRITY } }
    let id = credinternal::spiffeid_from_state(conn.connection_state())
    if id != nil {
        tls_info.spiffeid = id
    }
    return (credinternal::wrap_syscall_conn(raw_conn, conn), tls_info, nil)
}

export function (c: &TlsCreds).clone() -> TransportCredentials {
    return new_tls(c.config)
}

export function (mutable c: &TlsCreds).override_server_name(server_name_override: string) -> Error {
    c.config.server_name = server_name_override
    return nil
}

// The following cipher suites are forbidden for use with HTTP/2 by
// https://datatracker.ietf.org/doc/html/rfc7540#appendix-A
let tls12_forbidden_cipher_suites = ({uint16: struct {}}) { tls::TLS_RSA_WITH_AES_128_CBC_SHA: struct {} {}, tls::TLS_RSA_WITH_AES_256_CBC_SHA: struct {} {}, tls::TLS_RSA_WITH_AES_128_GCM_SHA256: struct {} {}, tls::TLS_RSA_WITH_AES_256_GCM_SHA384: struct {} {}, tls::TLS_ECDHE_ECDSA_WITH_AES_128_CBC_SHA: struct {} {}, tls::TLS_ECDHE_ECDSA_WITH_AES_256_CBC_SHA: struct {} {}, tls::TLS_ECDHE_RSA_WITH_AES_128_CBC_SHA: struct {} {}, tls::TLS_ECDHE_RSA_WITH_AES_256_CBC_SHA: struct {} {} }

// NewTLS uses c to construct a TransportCredentials based on TLS.
export function new_tls(c: &tls::Config) -> TransportCredentials {
    let mutable config = apply_defaults(c)
    if config.get_config_for_client != nil {
        let old_fn = config.get_config_for_client
        config.get_config_for_client = function(hello: &tls::ClientHelloInfo) -> (&tls::Config, Error) {
            let (cfg_for_client, err) = old_fn(hello)
            if (err != nil) or (cfg_for_client == nil) {
                return (cfg_for_client, err)
            }
            return (apply_defaults(cfg_for_client), nil)
        }
    }
    return &TlsCreds { config: config }
}

function apply_defaults(c: &tls::Config) -> &tls::Config {
    let mutable config = credinternal::clone_tls_config(c)
    config.next_protos = credinternal::append_h2_to_next_protos(config.next_protos)
    if (config.min_version == 0) and ((config.max_version == 0) or (config.max_version >= tls::VERSION_TLS12)) {
        config.min_version = tls::VERSION_TLS12
    }
    if config.cipher_suites == nil {
        for cs in tls::cipher_suites() {
            {
                let (_, ok) = tls12_forbidden_cipher_suites[cs.id]
                if not ok {
                    config.cipher_suites = config.cipher_suites.appending(cs.id)
                }
            }
        }
    }
    return config
}

// NewClientTLSFromCert constructs TLS credentials from the provided root
// certificate authority certificate(s) to validate server connections. If
// certificates to establish the identity of the client need to be included in
// the credentials (eg: for mTLS), use NewTLS instead, where a complete
// tls.Config can be specified.
//
// serverNameOverride is for testing only. If set to a non empty string, it will
// override the virtual host name of authority (e.g. :authority header field) in
// requests.  Users should use grpc.WithAuthority passed to grpc.NewClient to
// override the authority of the client instead.
export function new_client_tls_from_cert(cp: &x509::CertPool, server_name_override: string) -> TransportCredentials {
    return new_tls(&tls::Config { server_name: server_name_override, root_c_as: cp })
}

// NewClientTLSFromFile constructs TLS credentials from the provided root
// certificate authority certificate file(s) to validate server connections. If
// certificates to establish the identity of the client need to be included in
// the credentials (eg: for mTLS), use NewTLS instead, where a complete
// tls.Config can be specified.
//
// serverNameOverride is for testing only. If set to a non empty string, it will
// override the virtual host name of authority (e.g. :authority header field) in
// requests.  Users should use grpc.WithAuthority passed to grpc.NewClient to
// override the authority of the client instead.
export function new_client_tls_from_file(cert_file: string, server_name_override: string) -> (TransportCredentials, Error) {
    let (b, err) = os::read_file(cert_file)
    if err != nil {
        return (nil, err)
    }
    let cp = x509::new_cert_pool()
    if not cp.append_certs_from_pem(b) {
        return (nil, fmt::errorf("credentials: failed to append certificates"))
    }
    return (new_tls(&tls::Config { server_name: server_name_override, root_c_as: cp }), nil)
}

// NewServerTLSFromCert constructs TLS credentials from the input certificate for server.
export function new_server_tls_from_cert(cert: &tls::Certificate) -> TransportCredentials {
    return new_tls(&tls::Config { certificates: ([tls::Certificate]) { *cert } })
}

// NewServerTLSFromFile constructs TLS credentials from the input certificate file and key
// file for server.
export function new_server_tls_from_file(cert_file: string, key_file: string) -> (TransportCredentials, Error) {
    let (cert, err) = tls::load_x509_key_pair(cert_file, key_file)
    if err != nil {
        return (nil, err)
    }
    return (new_tls(&tls::Config { certificates: ([tls::Certificate]) { cert } }), nil)
}

// TLSChannelzSecurityValue defines the struct that TLS protocol should return
// from GetSecurityValue(), containing security info like cipher and certificate used.
//
// # Experimental
//
// Notice: This type is EXPERIMENTAL and may be changed or removed in a
// later release.
export struct TLSChannelzSecurityValue {
    export ChannelzSecurityValue,
    export standard_name: string `json:"StandardName" xml:"StandardName,xdefault"`,
    export local_certificate: [byte] `json:"LocalCertificate" xml:"LocalCertificate,xdefault"`,
    export remote_certificate: [byte] `json:"RemoteCertificate" xml:"RemoteCertificate,xdefault"`,
}
