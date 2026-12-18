// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module google

import context
import encoding.json
import errors
import fmt
import net.url
import strings
import time
import "cloud.google.com/go/compute/metadata"
import "golang.org/x/oauth2"
import "golang.org/x/oauth2/google/externalaccount"
import "golang.org/x/oauth2/google/internal/externalaccountauthorizeduser"
import "golang.org/x/oauth2/google/internal/impersonate"
import "golang.org/x/oauth2/jwt"

// Endpoint is Google's OAuth 2.0 default endpoint.
export let endpoint = oauth2::Endpoint { auth_url: "https://accounts.google.com/o/oauth2/auth", token_url: "https://oauth2.googleapis.com/token", device_auth_url: "https://oauth2.googleapis.com/device/code", auth_style: oauth2::AUTH_STYLE_IN_PARAMS }

// MTLSTokenURL is Google's OAuth 2.0 default mTLS endpoint.
export const MTLS_TOKEN_URL = "https://oauth2.mtls.googleapis.com/token"

// JWTTokenURL is Google's OAuth 2.0 token URL to use with the JWT flow.
export const JWT_TOKEN_URL = "https://oauth2.googleapis.com/token"

// ConfigFromJSON uses a Google Developers Console client_credentials.json
// file to construct a config.
// client_credentials.json can be downloaded from
// https://console.developers.google.com, under "Credentials". Download the Web
// application credentials in the JSON format and provide the contents of the
// file as jsonKey.
export function config_from_json(json_key: [byte], scope: [string]...) -> (&oauth2::Config, Error) {
    struct Cred {
        export client_id: string `json:"client_id" xml:"ClientID,xdefault"`,
        export client_secret: string `json:"client_secret" xml:"ClientSecret,xdefault"`,
        export redirect_ur_is: [string] `json:"redirect_uris" xml:"RedirectURIs,xdefault"`,
        export auth_uri: string `json:"auth_uri" xml:"AuthURI,xdefault"`,
        export token_uri: string `json:"token_uri" xml:"TokenURI,xdefault"`,
    }
    let j: struct { export web: &Cred `json:"web" xml:"Web,xdefault"`, export installed: &Cred `json:"installed" xml:"Installed,xdefault"` } = struct { export web: &Cred `json:"web" xml:"Web,xdefault"`, export installed: &Cred `json:"installed" xml:"Installed,xdefault"` } {}
    {
        let err = json::unmarshal(json_key, &j)
        if err != nil {
            return (nil, err)
        }
    }
    let mutable c: &Cred = nil
    when {
        (j.web != nil) => {
            c = j.web
        }
        (j.installed != nil) => {
            c = j.installed
        }
        _ => {
            return (nil, fmt::errorf("oauth2/google: no credentials found"))
        }
    }
    if c.redirect_ur_is.length() < 1 {
        return (nil, errors::new("oauth2/google: missing redirect URL in the client_credentials.json"))
    }
    return (&oauth2::Config { client_id: c.client_id, client_secret: c.client_secret, redirect_url: c.redirect_ur_is[0], scopes: scope, endpoint: oauth2::Endpoint { auth_url: c.auth_uri, token_url: c.token_uri } }, nil)
}

// JWTConfigFromJSON uses a Google Developers service account JSON key file to read
// the credentials that authorize and authenticate the requests.
// Create a service account on "Credentials" for your project at
// https://console.developers.google.com to download a JSON key file.
export function jwt_config_from_json(json_key: [byte], mutable scope: [string]...) -> (&jwt::Config, Error) {
    let f: CredentialsFile = CredentialsFile {}
    {
        let err = json::unmarshal(json_key, &f)
        if err != nil {
            return (nil, err)
        }
    }
    if f.type != SERVICE_ACCOUNT_KEY {
        return (nil, fmt::errorf("google: read JWT from JSON credentials: 'type' field is %q (expected %q)", f.type, SERVICE_ACCOUNT_KEY))
    }
    scope = (nil as [string]).extend(scope)
    return (f.jwt_config(scope, ""), nil)
}

// JSON key file types.
const SERVICE_ACCOUNT_KEY = "service_account"
const USER_CREDENTIALS_KEY = "authorized_user"
const EXTERNAL_ACCOUNT_KEY = "external_account"
const EXTERNAL_ACCOUNT_AUTHORIZED_USER_KEY = "external_account_authorized_user"
const IMPERSONATED_SERVICE_ACCOUNT_1 = "impersonated_service_account"
const GDCH_SERVICE_ACCOUNT_KEY = "gdch_service_account"

// credentialsFile is the unmarshalled representation of a credentials file.
struct CredentialsFile {
    export type: string `json:"type" xml:"Type,xdefault"`,
    export client_email: string `json:"client_email" xml:"ClientEmail,xdefault"`,
    export private_key_id: string `json:"private_key_id" xml:"PrivateKeyID,xdefault"`,
    export private_key: string `json:"private_key" xml:"PrivateKey,xdefault"`,
    export auth_url: string `json:"auth_uri" xml:"AuthURL,xdefault"`,
    export token_url: string `json:"token_uri" xml:"TokenURL,xdefault"`,
    export project_id: string `json:"project_id" xml:"ProjectID,xdefault"`,
    export universe_domain: string `json:"universe_domain" xml:"UniverseDomain,xdefault"`,
    export client_secret: string `json:"client_secret" xml:"ClientSecret,xdefault"`,
    export client_id: string `json:"client_id" xml:"ClientID,xdefault"`,
    export refresh_token: string `json:"refresh_token" xml:"RefreshToken,xdefault"`,
    export audience: string `json:"audience" xml:"Audience,xdefault"`,
    export subject_token_type: string `json:"subject_token_type" xml:"SubjectTokenType,xdefault"`,
    export token_url_external: string `json:"token_url" xml:"TokenURLExternal,xdefault"`,
    export token_info_url: string `json:"token_info_url" xml:"TokenInfoURL,xdefault"`,
    export service_account_impersonation_url: string `json:"service_account_impersonation_url" xml:"ServiceAccountImpersonationURL,xdefault"`,
    export service_account_impersonation: ServiceAccountImpersonationInfo `json:"service_account_impersonation" xml:"ServiceAccountImpersonation,xdefault"`,
    export delegates: [string] `json:"delegates" xml:"Delegates,xdefault"`,
    export credential_source: externalaccount::CredentialSource `json:"credential_source" xml:"CredentialSource,xdefault"`,
    export quota_project_id: string `json:"quota_project_id" xml:"QuotaProjectID,xdefault"`,
    export workforce_pool_user_project: string `json:"workforce_pool_user_project" xml:"WorkforcePoolUserProject,xdefault"`,
    export revoke_url: string `json:"revoke_url" xml:"RevokeURL,xdefault"`,
    export source_credentials: &CredentialsFile `json:"source_credentials" xml:"SourceCredentials,xdefault"`,
}

struct ServiceAccountImpersonationInfo {
    export token_lifetime_seconds: integer `json:"token_lifetime_seconds" xml:"TokenLifetimeSeconds,xdefault"`,
}

function (f: &CredentialsFile).jwt_config(scopes: [string], subject: string) -> &jwt::Config {
    let mutable cfg = &jwt::Config { email: f.client_email, private_key: (f.private_key as [byte]), private_key_id: f.private_key_id, scopes: scopes, token_url: f.token_url, subject: subject, audience: f.audience }
    if cfg.token_url == "" {
        cfg.token_url = JWT_TOKEN_URL
    }
    return cfg
}

function (f: &CredentialsFile).token_source_1(ctx: context::Context, params: CredentialsParams) -> (oauth2::TokenSource, Error) {
    when f.type is {
        SERVICE_ACCOUNT_KEY | GDCH_SERVICE_ACCOUNT_KEY => {
            let mutable cfg = f.jwt_config(params.scopes, params.subject)
            return (cfg.token_source(ctx), nil)
        }
        USER_CREDENTIALS_KEY => {
            let mutable cfg_1 = &oauth2::Config { client_id: f.client_id, client_secret: f.client_secret, scopes: params.scopes, endpoint: oauth2::Endpoint { auth_url: f.auth_url, token_url: f.token_url, auth_style: oauth2::AUTH_STYLE_IN_PARAMS } }
            if cfg_1.endpoint.auth_url == "" {
                cfg_1.endpoint.auth_url = endpoint.auth_url
            }
            if cfg_1.endpoint.token_url == "" {
                if params.token_url != "" {
                    cfg_1.endpoint.token_url = params.token_url
                } else {
                    cfg_1.endpoint.token_url = endpoint.token_url
                }
            }
            let tok = &oauth2::Token { refresh_token: f.refresh_token }
            return (cfg_1.token_source(ctx, tok), nil)
        }
        EXTERNAL_ACCOUNT_KEY => {
            let mutable cfg_2 = &externalaccount::Config { audience: f.audience, subject_token_type: f.subject_token_type, token_url_field: f.token_url_external, token_info_url: f.token_info_url, service_account_impersonation_url: f.service_account_impersonation_url, service_account_impersonation_lifetime_seconds: f.service_account_impersonation.token_lifetime_seconds, client_secret: f.client_secret, client_id: f.client_id, credential_source: &f.credential_source, quota_project_id: f.quota_project_id, scopes: params.scopes, workforce_pool_user_project: f.workforce_pool_user_project }
            return externalaccount::new_token_source(ctx, *cfg_2)
        }
        EXTERNAL_ACCOUNT_AUTHORIZED_USER_KEY => {
            let mutable cfg_3 = &externalaccountauthorizeduser::Config { audience: f.audience, refresh_token: f.refresh_token, token_url: f.token_url_external, token_info_url: f.token_info_url, client_id: f.client_id, client_secret: f.client_secret, revoke_url: f.revoke_url, quota_project_id: f.quota_project_id, scopes: params.scopes }
            return cfg_3.token_source(ctx)
        }
        IMPERSONATED_SERVICE_ACCOUNT_1 => {
            if (f.service_account_impersonation_url == "") or (f.source_credentials == nil) {
                return (nil, errors::new("missing 'source_credentials' field or 'service_account_impersonation_url' in credentials"))
            }
            let (ts, err) = f.source_credentials.token_source_1(ctx, params)
            if err != nil {
                return (nil, err)
            }
            let imp = impersonate::ImpersonateTokenSource { ctx: ctx, url: f.service_account_impersonation_url, scopes: params.scopes, ts: ts, delegates: f.delegates }
            return (oauth2::reuse_token_source(nil, imp), nil)
        }
        "" => {
            return (nil, errors::new("missing 'type' field in credentials"))
        }
        _ => {
            return (nil, fmt::errorf("unknown credential type: %q", f.type))
        }
    }
}

// ComputeTokenSource returns a token source that fetches access tokens
// from Google Compute Engine (GCE)'s metadata server. It's only valid to use
// this token source if your program is running on a GCE instance.
// If no account is specified, "default" is used.
// If no scopes are specified, a set of default scopes are automatically granted.
// Further information about retrieving access tokens from the GCE metadata
// server can be found at https://cloud.google.com/compute/docs/authentication.
export function compute_token_source(account: string, scope: [string]...) -> oauth2::TokenSource {
    let early_expiry_secs = 225 * time::SECOND
    return compute_token_source_1(account, early_expiry_secs, scope...)
}

function compute_token_source_1(account: string, early_expiry: time::Duration, scope: [string]...) -> oauth2::TokenSource {
    return oauth2::reuse_token_source_with_expiry(nil, ComputeSource { account: account, scopes: scope }, early_expiry)
}

struct ComputeSource {
    account: string,
    scopes: [string],
}

export function (cs: ComputeSource).token() -> (&oauth2::Token, Error) {
    if not metadata::on_gce() {
        return (nil, errors::new("oauth2/google: can't get a token from the metadata service; not running on GCE"))
    }
    let mutable acct = cs.account
    if acct == "" {
        acct = "default"
    }
    let mutable token_uri = "instance/service-accounts/" + acct + "/token"
    if cs.scopes.length() > 0 {
        let v = url::Values::new()
        v.set("scopes", strings::join(cs.scopes, ","))
        token_uri = token_uri + "?" + v.encode()
    }
    let (token_json, mutable err) = metadata::get(token_uri)
    if err != nil {
        return (nil, err)
    }
    let res: oauth2::Token = oauth2::Token {}
    err = json::new_decoder(strings::new_reader(token_json)).decode(&res)
    if err != nil {
        return (nil, fmt::errorf("oauth2/google: invalid token JSON from metadata: %v", err))
    }
    if (res.expires_in == 0) or (res.access_token == "") {
        return (nil, fmt::errorf("oauth2/google: incomplete token received from metadata"))
    }
    let tok = &oauth2::Token { access_token: res.access_token, token_type: res.token_type, expiry: time::now().add((res.expires_in as time::Duration) * time::SECOND) }
    return (tok.with_extra(({string: any}) { "oauth2.google.tokenSource": "compute-metadata", "oauth2.google.serviceAccount": acct }), nil)
}
