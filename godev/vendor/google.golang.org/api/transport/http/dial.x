// Copyright 2015 Google LLC.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Package http supports network connections to HTTP servers.
// This package is not intended for use by end developers. Use the
// google.golang.org/api/option package to configure API clients.

module http

import context
import crypto.tls
import errors
import net
import net.http
import time
import "go.opencensus.io/plugin/ochttp"
import "go.opentelemetry.io/contrib/instrumentation/net/http/otelhttp"
import "golang.org/x/net/http2"
import "golang.org/x/oauth2"
import "google.golang.org/api/googleapi/transport"
import "google.golang.org/api/internal"
import "google.golang.org/api/internal/cert"
import "google.golang.org/api/option"
import "google.golang.org/api/transport/http/internal/propagation"

// NewClient returns an HTTP client for use communicating with a Google cloud
// service, configured with the given ClientOptions. It also returns the endpoint
// for the service as specified in the options.
export function new_client(ctx: context::Context, opts: [option::ClientOption]...) -> (&http::Client, string, Error) {
    let (settings, mutable err) = new_settings(opts)
    if err != nil {
        return (nil, "", err)
    }
    let (client_cert_source, dial_tls_context, endpoint, _tmp) = internal::get_http_transport_config_and_endpoint(settings)
    err = _tmp
    if err != nil {
        return (nil, "", err)
    }
    if settings.http_client != nil {
        return (settings.http_client, endpoint, nil)
    }
    let (trans, _tmp_1) = new_transport_1(ctx, default_base_transport(ctx, client_cert_source, dial_tls_context), settings)
    err = _tmp_1
    if err != nil {
        return (nil, "", err)
    }
    return (&http::Client { transport: trans }, endpoint, nil)
}

// NewTransport creates an http.RoundTripper for use communicating with a Google
// cloud service, configured with the given ClientOptions. Its RoundTrip method delegates to base.
export function new_transport(ctx: context::Context, base: http::RoundTripper, opts: [option::ClientOption]...) -> (http::RoundTripper, Error) {
    let (settings, err) = new_settings(opts)
    if err != nil {
        return (nil, err)
    }
    if settings.http_client != nil {
        return (nil, errors::new("transport/http: WithHTTPClient passed to NewTransport"))
    }
    return new_transport_1(ctx, base, settings)
}

function new_transport_1(ctx: context::Context, base: http::RoundTripper, settings: &internal::DialSettings) -> (http::RoundTripper, Error) {
    let mutable param_transport = &ParameterTransport { base: base, user_agent: settings.user_agent, request_reason: settings.request_reason }
    let mutable trans: http::RoundTripper = param_transport
    trans = add_open_telemetry_transport(trans, settings)
    trans = add_oc_transport(trans, settings)
    when {
        settings.no_auth => {
        }
        (settings.api_key != "") => {
            param_transport.quota_project = internal::get_quota_project(nil, settings.quota_project)
            trans = &transport::APIKey { transport: trans, key: settings.api_key }
        }
        _ => {
            let (creds, err) = internal::creds(ctx, settings)
            if err != nil {
                return (nil, err)
            }
            param_transport.quota_project = internal::get_quota_project(creds, settings.quota_project)
            let mutable ts = creds.token_source
            if (settings.impersonation_config == nil) and (settings.token_source != nil) {
                ts = settings.token_source
            }
            trans = &oauth2::Transport { base_field: trans, source: ts }
        }
    }
    return (trans, nil)
}

function new_settings(opts: [option::ClientOption]) -> (&internal::DialSettings, Error) {
    let o: internal::DialSettings = internal::DialSettings {}
    for opt in opts {
        opt.apply(&o)
    }
    {
        let err = o.validate()
        if err != nil {
            return (nil, err)
        }
    }
    if o.grpc_conn != nil {
        return (nil, errors::new("unsupported gRPC connection specified"))
    }
    return (&o, nil)
}

struct ParameterTransport {
    user_agent: string,
    quota_project: string,
    request_reason: string,
    base: http::RoundTripper,
}

export function (t: &ParameterTransport).round_trip(req: &http::Request) -> (&http::Response, Error) {
    let rt = t.base
    if rt == nil {
        return (nil, errors::new("transport: no Transport specified"))
    }
    let mutable new_req = *req
    new_req.header = http::Header::new()
    for (k, vv) in req.header {
        new_req.header[k] = vv
    }
    if t.user_agent != "" {
        new_req.header.set("User-Agent", t.user_agent)
    }
    if t.quota_project != "" {
        new_req.header.set("X-Goog-User-Project", t.quota_project)
    }
    if t.request_reason != "" {
        new_req.header.set("X-Goog-Request-Reason", t.request_reason)
    }
    return rt.round_trip(&new_req)
}

// defaultBaseTransport returns the base HTTP transport. It uses a default
// transport, taking most defaults from http.DefaultTransport.
// If TLSCertificate is available, set TLSClientConfig as well.
function default_base_transport(ctx: context::Context, client_cert_source: cert::Source, dial_tls_context: (context::Context, string, string) -> (net::Conn, Error)) -> http::RoundTripper {
    let mutable trans = cloned_transport(http::default_transport)
    if trans == nil {
        trans = fallback_base_transport()
    }
    trans.max_idle_conns_per_host = 100
    if client_cert_source != nil {
        trans.tls_client_config = &tls::Config { get_client_certificate: client_cert_source }
    }
    if dial_tls_context != nil {
        trans.dial_tls_context = dial_tls_context
    }
    configure_http2(trans)
    return trans
}

// configureHTTP2 configures the ReadIdleTimeout HTTP/2 option for the
// transport. This allows broken idle connections to be pruned more quickly,
// preventing the client from attempting to re-use connections that will no
// longer work.
function configure_http2(trans: &http::Transport) {
    let (mutable http2_trans, err) = http2::configure_transports(trans)
    if err == nil {
        http2_trans.read_idle_timeout = time::SECOND * 31
    }
}

// fallbackBaseTransport is used in <go1.13 as well as in the rare case if
// http.DefaultTransport has been reassigned something that's not a
// *http.Transport.
function fallback_base_transport() -> &http::Transport {
    return &http::Transport { proxy: http::proxy_from_environment, dial_context: (&net::Dialer { timeout: 30 * time::SECOND, keep_alive: 30 * time::SECOND, dual_stack: true }).dial_context, max_idle_conns: 100, max_idle_conns_per_host: 100, idle_conn_timeout: 90 * time::SECOND, tls_handshake_timeout: 10 * time::SECOND, expect_continue_timeout: 1 * time::SECOND }
}

function add_open_telemetry_transport(trans: http::RoundTripper, settings: &internal::DialSettings) -> http::RoundTripper {
    if settings.telemetry_disabled {
        return trans
    }
    return otelhttp::new_transport(trans)
}

function add_oc_transport(trans: http::RoundTripper, settings: &internal::DialSettings) -> http::RoundTripper {
    if settings.telemetry_disabled {
        return trans
    }
    return &ochttp::Transport { base_field: trans, propagation: &propagation::HTTPFormat {} }
}

// clonedTransport returns the given RoundTripper as a cloned *http.Transport.
// It returns nil if the RoundTripper can't be cloned or coerced to
// *http.Transport.
function cloned_transport(rt: http::RoundTripper) -> &http::Transport {
    let (t, ok) = try_as<&http::Transport>(rt)
    if not ok {
        return nil
    }
    return t.clone()
}
