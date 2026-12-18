// Copyright 2020 Google LLC.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// cba.go (certificate-based access) contains utils for implementing Device Certificate
// Authentication according to https://google.aip.dev/auth/4114 and Default Credentials
// for Google Cloud Virtual Environments according to https://google.aip.dev/auth/4115.
//
// The overall logic for DCA is as follows:
//  1. If both endpoint override and client certificate are specified, use them as is.
//  2. If user does not specify client certificate, we will attempt to use default
//     client certificate.
//  3. If user does not specify endpoint override, we will use defaultMtlsEndpoint if
//     client certificate is available and defaultEndpoint otherwise.
//
// Implications of the above logic:
//  1. If the user specifies a non-mTLS endpoint override but client certificate is
//     available, we will pass along the cert anyway and let the server decide what to do.
//  2. If the user specifies an mTLS endpoint override but client certificate is not
//     available, we will not fail-fast, but let backend throw error when connecting.
//
// If running within Google's cloud environment, and client certificate is not specified
// and not available through DCA, we will try mTLS with credentials held by
// the Secure Session Agent, which is part of Google's cloud infrastructure.
//
// We would like to avoid introducing client-side logic that parses whether the
// endpoint override is an mTLS url, since the url pattern may change at anytime.
//
// This package is not intended for use by end developers. Use the
// google.golang.org/api/option package to configure API clients.

// Package internal supports the options and transport packages.

module internal

import context
import crypto.tls
import net
import net.url
import os
import strings
import "github.com/google/s2a-go"
import "github.com/google/s2a-go/fallback"
import "google.golang.org/api/internal/cert"
import "google.golang.org/grpc/credentials"

const M_TLS_MODE_ALWAYS = "always"
const M_TLS_MODE_NEVER = "never"
const M_TLS_MODE_AUTO = "auto"
// Experimental: if true, the code will try MTLS with S2A as the default for transport security. Default value is false.
const GOOGLE_API_USE_S2_A_ENV = "EXPERIMENTAL_GOOGLE_API_USE_S2A"

// getClientCertificateSourceAndEndpoint is a convenience function that invokes
// getClientCertificateSource and getEndpoint sequentially and returns the client
// cert source and endpoint as a tuple.
function get_client_certificate_source_and_endpoint(settings: &DialSettings) -> (cert::Source, string, Error) {
    let (client_cert_source, mutable err) = get_client_certificate_source(settings)
    if err != nil {
        return (nil, "", err)
    }
    let (endpoint, _tmp) = get_endpoint(settings, client_cert_source)
    err = _tmp
    if err != nil {
        return (nil, "", err)
    }
    return (client_cert_source, endpoint, nil)
}

struct TransportConfig {
    client_cert_source: cert::Source,
    endpoint: string,
    s2a_address: string,
    s2a_mtls_endpoint: string,
}

function get_transport_config(settings: &DialSettings) -> (&TransportConfig, Error) {
    let (client_cert_source, endpoint, err) = get_client_certificate_source_and_endpoint(settings)
    if err != nil {
        return (&TransportConfig { client_cert_source: nil, endpoint: "", s2a_address: "", s2a_mtls_endpoint: "" }, err)
    }
    let default_transport_config = TransportConfig { client_cert_source: client_cert_source, endpoint: endpoint, s2a_address: "", s2a_mtls_endpoint: "" }
    if not should_use_s2_a(client_cert_source, settings) {
        return (&default_transport_config, nil)
    }
    let mutable s2a_mtls_endpoint = settings.default_mtls_endpoint
    if settings.endpoint != "" {
        s2a_mtls_endpoint = endpoint
    }
    let s2a_address = get_s2_a_address()
    if s2a_address == "" {
        return (&default_transport_config, nil)
    }
    return (&TransportConfig { client_cert_source: client_cert_source, endpoint: endpoint, s2a_address: s2a_address, s2a_mtls_endpoint: s2a_mtls_endpoint }, nil)
}

// getClientCertificateSource returns a default client certificate source, if
// not provided by the user.
//
// A nil default source can be returned if the source does not exist. Any exceptions
// encountered while initializing the default source will be reported as client
// error (ex. corrupt metadata file).
//
// Important Note: For now, the environment variable GOOGLE_API_USE_CLIENT_CERTIFICATE
// must be set to "true" to allow certificate to be used (including user provided
// certificates). For details, see AIP-4114.
function get_client_certificate_source(settings: &DialSettings) -> (cert::Source, Error) {
    if not is_client_certificate_enabled() {
        return (nil, nil)
    } else if settings.client_cert_source != nil {
        return (settings.client_cert_source, nil)
    } else {
        return cert::default_source()
    }
}

function is_client_certificate_enabled() -> boolean {
    let use_client_cert = os::getenv("GOOGLE_API_USE_CLIENT_CERTIFICATE")
    return strings::to_lower(use_client_cert) == "true"
}

// getEndpoint returns the endpoint for the service, taking into account the
// user-provided endpoint override "settings.Endpoint".
//
// If no endpoint override is specified, we will either return the default endpoint or
// the default mTLS endpoint if a client certificate is available.
//
// You can override the default endpoint choice (mtls vs. regular) by setting the
// GOOGLE_API_USE_MTLS_ENDPOINT environment variable.
//
// If the endpoint override is an address (host:port) rather than full base
// URL (ex. https://...), then the user-provided address will be merged into
// the default endpoint. For example, WithEndpoint("myhost:8000") and
// WithDefaultEndpoint("https://foo.com/bar/baz") will return "https://myhost:8080/bar/baz"
function get_endpoint(settings: &DialSettings, client_cert_source: cert::Source) -> (string, Error) {
    if settings.endpoint == "" {
        let mtls_mode = get_mtls_mode()
        if (mtls_mode == M_TLS_MODE_ALWAYS) or ((client_cert_source != nil) and (mtls_mode == M_TLS_MODE_AUTO)) {
            return (settings.default_mtls_endpoint, nil)
        }
        return (settings.default_endpoint, nil)
    }
    if strings::contains(settings.endpoint, "://") {
        return (settings.endpoint, nil)
    }
    if settings.default_endpoint == "" {
        return (settings.endpoint, nil)
    }
    return merge_endpoints(settings.default_endpoint, settings.endpoint)
}

function get_mtls_mode() -> string {
    let mutable mode = os::getenv("GOOGLE_API_USE_MTLS_ENDPOINT")
    if mode == "" {
        mode = os::getenv("GOOGLE_API_USE_MTLS")
    }
    if mode == "" {
        return M_TLS_MODE_AUTO
    }
    return strings::to_lower(mode)
}

function merge_endpoints(base_url: string, new_host: string) -> (string, Error) {
    let (u, err) = url::parse(fix_scheme(base_url))
    if err != nil {
        return ("", err)
    }
    return (strings::replace(base_url, u.host, new_host, 1), nil)
}

function fix_scheme(base_url: string) -> string {
    if not strings::contains(base_url, "://") {
        return "https://" + base_url
    }
    return base_url
}

// GetGRPCTransportConfigAndEndpoint returns an instance of credentials.TransportCredentials, and the
// corresponding endpoint to use for GRPC client.
export function get_grpc_transport_config_and_endpoint(settings: &DialSettings) -> (credentials::TransportCredentials, string, Error) {
    let (config, mutable err) = get_transport_config(settings)
    if err != nil {
        return (nil, "", err)
    }
    let default_transport_creds = credentials::new_tls(&tls::Config { get_client_certificate: config.client_cert_source })
    if config.s2a_address == "" {
        return (default_transport_creds, config.endpoint, nil)
    }
    let mutable fallback_opts: &s2a::FallbackOptions = nil
    {
        let (fallback_handshake, mutable err_1) = fallback::default_fallback_client_handshake_func(config.endpoint)
        if err_1 == nil {
            fallback_opts = &s2a::FallbackOptions { fallback_client_handshake_func: fallback_handshake }
        }
    }
    let (s2a_transport_creds, _tmp) = s2a::new_client_creds(&s2a::ClientOptions { s2_a_address: config.s2a_address, fallback_opts: fallback_opts })
    err = _tmp
    if err != nil {
        return (default_transport_creds, config.endpoint, nil)
    }
    return (s2a_transport_creds, config.s2a_mtls_endpoint, nil)
}

// GetHTTPTransportConfigAndEndpoint returns a client certificate source, a function for dialing MTLS with S2A,
// and the endpoint to use for HTTP client.
export function get_http_transport_config_and_endpoint(settings: &DialSettings) -> (cert::Source, (context::Context, string, string) -> (net::Conn, Error), string, Error) {
    let (config, err) = get_transport_config(settings)
    if err != nil {
        return (nil, nil, "", err)
    }
    if config.s2a_address == "" {
        return (config.client_cert_source, nil, config.endpoint, nil)
    }
    let mutable fallback_opts: &s2a::FallbackOptions = nil
    {
        let (fallback_url, err_1) = url::parse(config.endpoint)
        if err_1 == nil {
            {
                let (fallback_dialer, fallback_server_addr, err_2) = fallback::default_fallback_dialer_and_address(fallback_url.hostname())
                if err_2 == nil {
                    fallback_opts = &s2a::FallbackOptions { fallback_dialer: &s2a::FallbackDialer { dialer: fallback_dialer, server_addr: fallback_server_addr } }
                }
            }
        }
    }
    let dial_tls_context_func = s2a::new_s2_a_dial_tls_context_func(&s2a::ClientOptions { s2_a_address: config.s2a_address, fallback_opts: fallback_opts })
    return (nil, dial_tls_context_func, config.s2a_mtls_endpoint, nil)
}

function should_use_s2_a(client_cert_source: cert::Source, settings: &DialSettings) -> boolean {
    if client_cert_source != nil {
        return false
    }
    if not is_google_s2_a_enabled() {
        return false
    }
    if (settings.default_mtls_endpoint == "") and (settings.endpoint == "") {
        return false
    }
    if not mtls_endpoint_enabled_for_s2_a() {
        return false
    }
    if settings.http_client != nil {
        return false
    }
    return true
}

// mtlsEndpointEnabledForS2A checks if the endpoint is indeed MTLS-enabled, so that we can use S2A for MTLS connection.
let mtls_endpoint_enabled_for_s2_a = function() -> boolean {
    return true
}

function is_google_s2_a_enabled() -> boolean {
    return strings::to_lower(os::getenv(GOOGLE_API_USE_S2_A_ENV)) == "true"
}
