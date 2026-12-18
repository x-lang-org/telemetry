/*
 *
 * Copyright 2015 gRPC authors.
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

// Package oauth implements gRPC credentials using OAuth.

module oauth

import context
import fmt
import net.url
import os
import sync
import "golang.org/x/oauth2"
import "golang.org/x/oauth2/google"
import "golang.org/x/oauth2/jwt"
import "google.golang.org/grpc/credentials"

// TokenSource supplies PerRPCCredentials from an oauth2.TokenSource.
export struct TokenSource {
    export oauth2::TokenSource,
}

// GetRequestMetadata gets the request metadata as a map from a TokenSource.
export function (ts: TokenSource).get_request_metadata(ctx: context::Context, _: [string]...) -> ({string: string}, Error) {
    let (token, mutable err) = ts.token()
    if err != nil {
        return (nil, err)
    }
    let (ri, _) = credentials::request_info_from_context(ctx)
    {
        err = credentials::check_security_level(ri.auth_info, credentials::PRIVACY_AND_INTEGRITY)
        if err != nil {
            return (nil, fmt::errorf("unable to transfer TokenSource PerRPCCredentials: %v", err))
        }
    }
    return (({string: string}) { "authorization": token.type() + " " + token.access_token }, nil)
}

// RequireTransportSecurity indicates whether the credentials requires transport security.
export function (ts: TokenSource).require_transport_security() -> boolean {
    return true
}

// removeServiceNameFromJWTURI removes RPC service name from URI.
function remove_service_name_from_jwturi(uri: string) -> (string, Error) {
    let (mutable parsed, err) = url::parse(uri)
    if err != nil {
        return ("", err)
    }
    parsed.path = "/"
    return (parsed.string(), nil)
}

struct JwtAccess {
    json_key: [byte],
}

// NewJWTAccessFromFile creates PerRPCCredentials from the given keyFile.
export function new_jwt_access_from_file(key_file: string) -> (credentials::PerRPCCredentials, Error) {
    let (json_key, err) = os::read_file(key_file)
    if err != nil {
        return (nil, fmt::errorf("credentials: failed to read the service account key file: %v", err))
    }
    return new_jwt_access_from_key(json_key)
}

// NewJWTAccessFromKey creates PerRPCCredentials from the given jsonKey.
export function new_jwt_access_from_key(json_key: [byte]) -> (credentials::PerRPCCredentials, Error) {
    return (JwtAccess { json_key: json_key }, nil)
}

export function (j: JwtAccess).get_request_metadata(ctx: context::Context, uri: [string]...) -> ({string: string}, Error) {
    let (aud, mutable err) = remove_service_name_from_jwturi(uri[0])
    if err != nil {
        return (nil, err)
    }
    let (ts, _tmp) = google::jwt_access_token_source_from_json(j.json_key, aud)
    err = _tmp
    if err != nil {
        return (nil, err)
    }
    let (token, _tmp_1) = ts.token()
    err = _tmp_1
    if err != nil {
        return (nil, err)
    }
    let (ri, _) = credentials::request_info_from_context(ctx)
    {
        err = credentials::check_security_level(ri.auth_info, credentials::PRIVACY_AND_INTEGRITY)
        if err != nil {
            return (nil, fmt::errorf("unable to transfer jwtAccess PerRPCCredentials: %v", err))
        }
    }
    return (({string: string}) { "authorization": token.type() + " " + token.access_token }, nil)
}

export function (j: JwtAccess).require_transport_security() -> boolean {
    return true
}

// oauthAccess supplies PerRPCCredentials from a given token.
struct OauthAccess {
    token: oauth2::Token,
}

// NewOauthAccess constructs the PerRPCCredentials using a given token.
//
// Deprecated: use oauth.TokenSource instead.
export function new_oauth_access(token: &oauth2::Token) -> credentials::PerRPCCredentials {
    return OauthAccess { token: *token }
}

export function (oa: OauthAccess).get_request_metadata(ctx: context::Context, _: [string]...) -> ({string: string}, Error) {
    let (ri, _) = credentials::request_info_from_context(ctx)
    {
        let err = credentials::check_security_level(ri.auth_info, credentials::PRIVACY_AND_INTEGRITY)
        if err != nil {
            return (nil, fmt::errorf("unable to transfer oauthAccess PerRPCCredentials: %v", err))
        }
    }
    return (({string: string}) { "authorization": oa.token.type() + " " + oa.token.access_token }, nil)
}

export function (oa: OauthAccess).require_transport_security() -> boolean {
    return true
}

// NewComputeEngine constructs the PerRPCCredentials that fetches access tokens from
// Google Compute Engine (GCE)'s metadata server. It is only valid to use this
// if your program is running on a GCE instance.
// TODO(dsymonds): Deprecate and remove this.
export function new_compute_engine() -> credentials::PerRPCCredentials {
    return TokenSource { TokenSource: google::compute_token_source("") }
}

// serviceAccount represents PerRPCCredentials via JWT signing key.
struct ServiceAccount {
    mu: sync::Mutex,
    config: &jwt::Config,
    t: &oauth2::Token,
}

export function (mutable s: &ServiceAccount).get_request_metadata(ctx: context::Context, _: [string]...) -> ({string: string}, Error) {
    s.mu.lock()
    defer s.mu.unlock()
    if not s.t.valid() {
        let mutable err: Error = nil
        (s.t, err) = s.config.token_source(ctx).token()
        if err != nil {
            return (nil, err)
        }
    }
    let (ri, _) = credentials::request_info_from_context(ctx)
    {
        let mutable err_1 = credentials::check_security_level(ri.auth_info, credentials::PRIVACY_AND_INTEGRITY)
        if err_1 != nil {
            return (nil, fmt::errorf("unable to transfer serviceAccount PerRPCCredentials: %v", err_1))
        }
    }
    return (({string: string}) { "authorization": s.t.type() + " " + s.t.access_token }, nil)
}

export function (s: &ServiceAccount).require_transport_security() -> boolean {
    return true
}

// NewServiceAccountFromKey constructs the PerRPCCredentials using the JSON key slice
// from a Google Developers service account.
export function new_service_account_from_key(json_key: [byte], scope: [string]...) -> (credentials::PerRPCCredentials, Error) {
    let (config, err) = google::jwt_config_from_json(json_key, scope...)
    if err != nil {
        return (nil, err)
    }
    return (&ServiceAccount { config: config }, nil)
}

// NewServiceAccountFromFile constructs the PerRPCCredentials using the JSON key file
// of a Google Developers service account.
export function new_service_account_from_file(key_file: string, scope: [string]...) -> (credentials::PerRPCCredentials, Error) {
    let (json_key, err) = os::read_file(key_file)
    if err != nil {
        return (nil, fmt::errorf("credentials: failed to read the service account key file: %v", err))
    }
    return new_service_account_from_key(json_key, scope...)
}

// NewApplicationDefault returns "Application Default Credentials". For more
// detail, see https://developers.google.com/accounts/docs/application-default-credentials.
export function new_application_default(ctx: context::Context, scope: [string]...) -> (credentials::PerRPCCredentials, Error) {
    let (creds, err) = google::find_default_credentials(ctx, scope...)
    if err != nil {
        return (nil, err)
    }
    if creds.json == nil {
        return (TokenSource { TokenSource: creds.token_source }, nil)
    }
    if scope.length() != 0 {
        return (TokenSource { TokenSource: creds.token_source }, nil)
    }
    {
        let (_, err_1) = google::jwt_config_from_json(creds.json)
        if err_1 != nil {
            return (TokenSource { TokenSource: creds.token_source }, nil)
        }
    }
    return new_jwt_access_from_key(creds.json)
}
