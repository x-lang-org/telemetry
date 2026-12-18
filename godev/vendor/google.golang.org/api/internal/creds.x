// Copyright 2017 Google LLC.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module internal

import context
import crypto.tls
import encoding.json
import errors
import fmt
import net
import net.http
import os
import time
import "golang.org/x/oauth2"
import "google.golang.org/api/internal/impersonate"
import "golang.org/x/oauth2/google"

const QUOTA_PROJECT_ENV_VAR = "GOOGLE_CLOUD_QUOTA_PROJECT"

// Creds returns credential information obtained from DialSettings, or if none, then
// it returns default credential information.
export function creds(ctx: context::Context, ds: &DialSettings) -> (&google::Credentials, Error) {
    let (creds_1, err) = base_creds(ctx, ds)
    if err != nil {
        return (nil, err)
    }
    if ds.impersonation_config != nil {
        return impersonate_credentials(ctx, creds_1, ds)
    }
    return (creds_1, nil)
}

function base_creds(ctx: context::Context, ds: &DialSettings) -> (&google::Credentials, Error) {
    if ds.internal_credentials != nil {
        return (ds.internal_credentials, nil)
    }
    if ds.credentials != nil {
        return (ds.credentials, nil)
    }
    if ds.credentials_json != nil {
        return credentials_from_json(ctx, ds.credentials_json, ds)
    }
    if ds.credentials_file != "" {
        let (data, err) = os::read_file(ds.credentials_file)
        if err != nil {
            return (nil, fmt::errorf("cannot read credentials file: %v", err))
        }
        return credentials_from_json(ctx, data, ds)
    }
    if ds.token_source != nil {
        return (&google::Credentials { token_source: ds.token_source }, nil)
    }
    let (cred, err_1) = google::find_default_credentials(ctx, ds.get_scopes()...)
    if err_1 != nil {
        return (nil, err_1)
    }
    if cred.json.length() > 0 {
        return credentials_from_json(ctx, cred.json, ds)
    }
    return (cred, nil)
}

// JSON key file type.
const SERVICE_ACCOUNT_KEY = "service_account"

// credentialsFromJSON returns a google.Credentials from the JSON data
//
// - A self-signed JWT flow will be executed if the following conditions are
// met:
//
//	(1) At least one of the following is true:
//	    (a) Scope for self-signed JWT flow is enabled
//	    (b) Audiences are explicitly provided by users
//	(2) No service account impersontation
//
// - Otherwise, executes standard OAuth 2.0 flow
// More details: google.aip.dev/auth/4111
function credentials_from_json(mutable ctx: context::Context, data: [byte], ds: &DialSettings) -> (&google::Credentials, Error) {
    let mutable params: google::CredentialsParams = google::CredentialsParams {}
    params.scopes = ds.get_scopes()
    let (client_cert_source, oauth2_endpoint, mutable err) = get_client_certificate_source_and_endpoint(oauth2_dial_settings(ds))
    if err != nil {
        return (nil, err)
    }
    params.token_url = oauth2_endpoint
    if client_cert_source != nil {
        let tls_config = &tls::Config { get_client_certificate: client_cert_source }
        ctx = context::with_value(ctx, oauth2::http_client, custom_http_client(tls_config))
    }
    let (mutable cred, _tmp) = google::credentials_from_json_with_params(ctx, data, params)
    err = _tmp
    if err != nil {
        return (nil, err)
    }
    let (is_jwt_flow, _tmp_1) = is_self_signed_jwt_flow(data, ds)
    err = _tmp_1
    if err != nil {
        return (nil, err)
    }
    if is_jwt_flow {
        let (ts, mutable err_1) = self_signed_jwt_token_source(data, ds)
        if err_1 != nil {
            return (nil, err_1)
        }
        cred.token_source = ts
    }
    return (cred, err)
}

function is_self_signed_jwt_flow(data: [byte], ds: &DialSettings) -> (boolean, Error) {
    if (ds.enable_jwt_with_scope or ds.has_custom_audience()) and (ds.impersonation_config == nil) {
        let f: struct { export type: string `json:"type" xml:"Type,xdefault"` } = struct { export type: string `json:"type" xml:"Type,xdefault"` } {}
        {
            let err = json::unmarshal(data, &f)
            if err != nil {
                return (false, err)
            }
        }
        return (f.type == SERVICE_ACCOUNT_KEY, nil)
    }
    return (false, nil)
}

function self_signed_jwt_token_source(data: [byte], ds: &DialSettings) -> (oauth2::TokenSource, Error) {
    if (ds.get_scopes().length() > 0) and not ds.has_custom_audience() {
        return google::jwt_access_token_source_with_scope(data, ds.get_scopes()...)
    } else if ds.get_audience() != "" {
        return google::jwt_access_token_source_from_json(data, ds.get_audience())
    } else {
        return (nil, errors::new("neither scopes or audience are available for the self-signed JWT"))
    }
}

// GetQuotaProject retrieves quota project with precedence being: client option,
// environment variable, creds file.
export function get_quota_project(creds_1: &google::Credentials, client_opt: string) -> string {
    if client_opt != "" {
        return client_opt
    }
    {
        let env = os::getenv(QUOTA_PROJECT_ENV_VAR)
        if env != "" {
            return env
        }
    }
    if creds_1 == nil {
        return ""
    }
    let v: struct { export quota_project: string `json:"quota_project_id" xml:"QuotaProject,xdefault"` } = struct { export quota_project: string `json:"quota_project_id" xml:"QuotaProject,xdefault"` } {}
    {
        let err = json::unmarshal(creds_1.json, &v)
        if err != nil {
            return ""
        }
    }
    return v.quota_project
}

function impersonate_credentials(ctx: context::Context, creds_1: &google::Credentials, mutable ds: &DialSettings) -> (&google::Credentials, Error) {
    if ds.impersonation_config.scopes.length() == 0 {
        ds.impersonation_config.scopes = ds.get_scopes()
    }
    let (ts, err) = impersonate::token_source(ctx, creds_1.token_source, ds.impersonation_config)
    if err != nil {
        return (nil, err)
    }
    return (&google::Credentials { token_source: ts, project_id: creds_1.project_id }, nil)
}

// oauth2DialSettings returns the settings to be used by the OAuth2 transport, which is separate from the API transport.
function oauth2_dial_settings(ds: &DialSettings) -> &DialSettings {
    let mutable ods: DialSettings = DialSettings {}
    ods.default_endpoint = google::endpoint.token_url
    ods.default_mtls_endpoint = google::MTLS_TOKEN_URL
    ods.client_cert_source = ds.client_cert_source
    return &ods
}

// customHTTPClient constructs an HTTPClient using the provided tlsConfig, to support mTLS.
function custom_http_client(tls_config: &tls::Config) -> &http::Client {
    let mutable trans = base_transport()
    trans.tls_client_config = tls_config
    return &http::Client { transport: trans }
}

function base_transport() -> &http::Transport {
    return &http::Transport { proxy: http::proxy_from_environment, dial_context: (&net::Dialer { timeout: 30 * time::SECOND, keep_alive: 30 * time::SECOND, dual_stack: true }).dial_context, max_idle_conns: 100, max_idle_conns_per_host: 100, idle_conn_timeout: 90 * time::SECOND, tls_handshake_timeout: 10 * time::SECOND, expect_continue_timeout: 1 * time::SECOND }
}
