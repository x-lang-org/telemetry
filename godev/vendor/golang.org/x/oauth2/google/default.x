// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module google

import context
import encoding.json
import fmt
import net.http
import os
import path.filepath
import runtime
import sync
import time
import "cloud.google.com/go/compute/metadata"
import "golang.org/x/oauth2"
import "golang.org/x/oauth2/authhandler"

const ADC_SETUP_URL = "https://cloud.google.com/docs/authentication/external/set-up-adc"
const DEFAULT_UNIVERSE_DOMAIN = "googleapis.com"

// Credentials holds Google credentials, including "Application Default Credentials".
// For more details, see:
// https://developers.google.com/accounts/docs/application-default-credentials
// Credentials from external accounts (workload identity federation) are used to
// identify a particular application from an on-prem or non-Google Cloud platform
// including Amazon Web Services (AWS), Microsoft Azure or any identity provider
// that supports OpenID Connect (OIDC).
export struct Credentials {
    export project_id: string `json:"ProjectID" xml:"ProjectID,xdefault"`,
    export token_source: oauth2::TokenSource `json:"TokenSource" xml:"TokenSource,xdefault"`,
    export json: [byte] `json:"JSON" xml:"JSON,xdefault"`,
    export universe_domain_provider: () -> (string, Error) `json:"UniverseDomainProvider" xml:"UniverseDomainProvider,xdefault"`,
    ud_mu: sync::Mutex,
    universe_domain_field: string,
}

// UniverseDomain returns the default service domain for a given Cloud universe.
//
// The default value is "googleapis.com".
//
// Deprecated: Use instead (*Credentials).GetUniverseDomain(), which supports
// obtaining the universe domain when authenticating via the GCE metadata server.
// Unlike GetUniverseDomain, this method, UniverseDomain, will always return the
// default value when authenticating via the GCE metadata server.
// See also [The attached service account](https://cloud.google.com/docs/authentication/application-default-credentials#attached-sa).
export function (c: &Credentials).universe_domain() -> string {
    if c.universe_domain_field == "" {
        return DEFAULT_UNIVERSE_DOMAIN
    }
    return c.universe_domain_field
}

// GetUniverseDomain returns the default service domain for a given Cloud
// universe. If present, UniverseDomainProvider will be invoked and its return
// value will be cached.
//
// The default value is "googleapis.com".
export function (mutable c: &Credentials).get_universe_domain() -> (string, Error) {
    c.ud_mu.lock()
    defer c.ud_mu.unlock()
    if (c.universe_domain_field == "") and (c.universe_domain_provider != nil) {
        let (ud, err) = c.universe_domain_provider()
        if err != nil {
            return ("", err)
        }
        c.universe_domain_field = ud
    }
    if c.universe_domain_field == "" {
        c.universe_domain_field = DEFAULT_UNIVERSE_DOMAIN
    }
    return (c.universe_domain_field, nil)
}

// DefaultCredentials is the old name of Credentials.
//
// Deprecated: use Credentials instead.
export alias DefaultCredentials = Credentials

// CredentialsParams holds user supplied parameters that are used together
// with a credentials file for building a Credentials object.
export struct CredentialsParams {
    export scopes: [string] `json:"Scopes" xml:"Scopes,xdefault"`,
    export subject: string `json:"Subject" xml:"Subject,xdefault"`,
    export auth_handler: authhandler::AuthorizationHandler `json:"AuthHandler" xml:"AuthHandler,xdefault"`,
    export state: string `json:"State" xml:"State,xdefault"`,
    export pkce: &authhandler::PKCEParams `json:"PKCE" xml:"PKCE,xdefault"`,
    export token_url: string `json:"TokenURL" xml:"TokenURL,xdefault"`,
    export early_token_refresh: time::Duration `json:"EarlyTokenRefresh" xml:"EarlyTokenRefresh,xdefault"`,
    export universe_domain: string `json:"UniverseDomain" xml:"UniverseDomain,xdefault"`,
}

function (params: CredentialsParams).deep_copy() -> CredentialsParams {
    let mutable params_copy = params
    params_copy.scopes = ([string])::with_length(params.scopes.length())
    params_copy.scopes.copy_from(params.scopes)
    return params_copy
}

// CredentialsType specifies the type of JSON credentials being provided
// to a loading function.
export type CredentialsType = string

// ServiceAccount represents a service account file type.
export const SERVICE_ACCOUNT: CredentialsType = "service_account"
// AuthorizedUser represents a user credentials file type.
export const AUTHORIZED_USER: CredentialsType = "authorized_user"
// ExternalAccount represents an external account file type.
//
// IMPORTANT:
// This credential type does not validate the credential configuration. A security
// risk occurs when a credential configuration configured with malicious urls
// is used.
// You should validate credential configurations provided by untrusted sources.
// See [Security requirements when using credential configurations from an external
// source] https://cloud.google.com/docs/authentication/external/externally-sourced-credentials
// for more details.
export const EXTERNAL_ACCOUNT: CredentialsType = "external_account"
// ExternalAccountAuthorizedUser represents an external account authorized user file type.
export const EXTERNAL_ACCOUNT_AUTHORIZED_USER: CredentialsType = "external_account_authorized_user"
// ImpersonatedServiceAccount represents an impersonated service account file type.
//
// IMPORTANT:
// This credential type does not validate the credential configuration. A security
// risk occurs when a credential configuration configured with malicious urls
// is used.
// You should validate credential configurations provided by untrusted sources.
// See [Security requirements when using credential configurations from an external
// source] https://cloud.google.com/docs/authentication/external/externally-sourced-credentials
// for more details.
export const IMPERSONATED_SERVICE_ACCOUNT: CredentialsType = "impersonated_service_account"
// GDCHServiceAccount represents a GDCH service account credentials.
export const GDCH_SERVICE_ACCOUNT: CredentialsType = "gdch_service_account"

// DefaultClient returns an HTTP Client that uses the
// DefaultTokenSource to obtain authentication credentials.
export function default_client(ctx: context::Context, scope: [string]...) -> (&http::Client, Error) {
    let (ts, err) = default_token_source(ctx, scope...)
    if err != nil {
        return (nil, err)
    }
    return (oauth2::new_client(ctx, ts), nil)
}

// DefaultTokenSource returns the token source for
// "Application Default Credentials".
// It is a shortcut for FindDefaultCredentials(ctx, scope).TokenSource.
export function default_token_source(ctx: context::Context, scope: [string]...) -> (oauth2::TokenSource, Error) {
    let (creds, err) = find_default_credentials(ctx, scope...)
    if err != nil {
        return (nil, err)
    }
    return (creds.token_source, nil)
}

// FindDefaultCredentialsWithParams searches for "Application Default Credentials".
//
// It looks for credentials in the following places,
// preferring the first location found:
//
//  1. A JSON file whose path is specified by the
//     GOOGLE_APPLICATION_CREDENTIALS environment variable.
//     For workload identity federation, refer to
//     https://cloud.google.com/iam/docs/how-to#using-workload-identity-federation on
//     how to generate the JSON configuration file for on-prem/non-Google cloud
//     platforms.
//  2. A JSON file in a location known to the gcloud command-line tool.
//     On Windows, this is %APPDATA%/gcloud/application_default_credentials.json.
//     On other systems, $HOME/.config/gcloud/application_default_credentials.json.
//  3. On Google Compute Engine, Google App Engine standard second generation runtimes
//     (>= Go 1.11), and Google App Engine flexible environment, it fetches
//     credentials from the metadata server.
export function find_default_credentials_with_params(ctx: context::Context, mutable params: CredentialsParams) -> (&Credentials, Error) {
    params = params.deep_copy()
    const ENV_VAR = "GOOGLE_APPLICATION_CREDENTIALS"
    {
        let filename = os::getenv(ENV_VAR)
        if filename != "" {
            let (creds, err) = read_credentials_file(ctx, filename, params)
            if err != nil {
                return (nil, fmt::errorf("google: error getting credentials using %v environment variable: %v", ENV_VAR, err))
            }
            return (creds, nil)
        }
    }
    let filename_1 = well_known_file()
    {
        let (b, err_1) = os::read_file(filename_1)
        if err_1 == nil {
            return credentials_from_json_with_params(ctx, b, params)
        }
    }
    if metadata::on_gce() {
        let (id, _) = metadata::project_id()
        let universe_domain_provider = function() -> (string, Error) {
            let (universe_domain, err_2) = metadata::get("universe/universe-domain")
            if err_2 != nil {
                {
                    let (_, ok) = try_as<metadata::NotDefinedError>(err_2)
                    if ok {
                        return (DEFAULT_UNIVERSE_DOMAIN, nil)
                    } else {
                        return ("", err_2)
                    }
                }
            }
            return (universe_domain, nil)
        }
        return (&Credentials { project_id: id, token_source: compute_token_source_1("", params.early_token_refresh, params.scopes...), universe_domain_provider: universe_domain_provider, universe_domain_field: params.universe_domain }, nil)
    }
    return (nil, fmt::errorf("google: could not find default credentials. See %v for more information", ADC_SETUP_URL))
}

// FindDefaultCredentials invokes FindDefaultCredentialsWithParams with the specified scopes.
export function find_default_credentials(ctx: context::Context, scopes: [string]...) -> (&Credentials, Error) {
    let mutable params: CredentialsParams = CredentialsParams {}
    params.scopes = scopes
    return find_default_credentials_with_params(ctx, params)
}

// CredentialsFromJSONWithType invokes CredentialsFromJSONWithTypeAndParams with the specified scopes.
//
// Important: If you accept a credential configuration (credential JSON/File/Stream) from an
// external source for authentication to Google Cloud Platform, you must validate it before
// providing it to any Google API or library. Providing an unvalidated credential configuration to
// Google APIs can compromise the security of your systems and data. For more information, refer to
// [Validate credential configurations from external sources](https://cloud.google.com/docs/authentication/external/externally-sourced-credentials).
export function credentials_from_json_with_type(ctx: context::Context, json_data: [byte], cred_type: CredentialsType, scopes: [string]...) -> (&Credentials, Error) {
    let mutable params: CredentialsParams = CredentialsParams {}
    params.scopes = scopes
    return credentials_from_json_with_type_and_params(ctx, json_data, cred_type, params)
}

// CredentialsFromJSONWithTypeAndParams obtains Google credentials from a JSON value and
// validates that the credentials match the specified type.
//
// Important: If you accept a credential configuration (credential JSON/File/Stream) from an
// external source for authentication to Google Cloud Platform, you must validate it before
// providing it to any Google API or library. Providing an unvalidated credential configuration to
// Google APIs can compromise the security of your systems and data. For more information, refer to
// [Validate credential configurations from external sources](https://cloud.google.com/docs/authentication/external/externally-sourced-credentials).
export function credentials_from_json_with_type_and_params(ctx: context::Context, json_data: [byte], cred_type: CredentialsType, params: CredentialsParams) -> (&Credentials, Error) {
    let f: struct { export type: string `json:"type" xml:"Type,xdefault"` } = struct { export type: string `json:"type" xml:"Type,xdefault"` } {}
    {
        let err = json::unmarshal(json_data, &f)
        if err != nil {
            return (nil, err)
        }
    }
    if (f.type as CredentialsType) != cred_type {
        return (nil, fmt::errorf("google: expected credential type %q, found %q", cred_type, f.type))
    }
    return credentials_from_json_with_params(ctx, json_data, params)
}

// CredentialsFromJSONWithParams obtains Google credentials from a JSON value. The JSON can
// represent either a Google Developers Console client_credentials.json file (as in ConfigFromJSON),
// a Google Developers service account key file, a gcloud user credentials file (a.k.a. refresh
// token JSON), or the JSON configuration file for workload identity federation in non-Google cloud
// platforms (see https://cloud.google.com/iam/docs/how-to#using-workload-identity-federation).
//
// Deprecated: This function is deprecated because of a potential security risk.
// It does not validate the credential configuration. The security risk occurs
// when a credential configuration is accepted from a source that is not
// under your control and used without validation on your side.
//
// If you know that you will be loading credential configurations of a
// specific type, it is recommended to use a credential-type-specific
// CredentialsFromJSONWithTypeAndParams method. This will ensure that an unexpected
// credential type with potential for malicious intent is not loaded
// unintentionally. You might still have to do validation for certain
// credential types. Please follow the recommendation for that method. For
// example, if you want to load only service accounts, you can use
//
//	creds, err := google.CredentialsFromJSONWithTypeAndParams(ctx, jsonData, google.ServiceAccount, params)
//
// If you are loading your credential configuration from an untrusted source
// and have not mitigated the risks (e.g. by validating the configuration
// yourself), make these changes as soon as possible to prevent security
// risks to your environment.
//
// Regardless of the method used, it is always your responsibility to
// validate configurations received from external sources.
//
// For more details see:
// https://cloud.google.com/docs/authentication/external/externally-sourced-credentials
export function credentials_from_json_with_params(ctx: context::Context, json_data: [byte], mutable params: CredentialsParams) -> (&Credentials, Error) {
    params = params.deep_copy()
    let (config, _) = config_from_json(json_data, params.scopes...)
    if config != nil {
        return (&Credentials { project_id: "", token_source: authhandler::token_source_with_pkce(ctx, config, params.state, params.auth_handler, params.pkce), json: json_data }, nil)
    }
    let f: CredentialsFile = CredentialsFile {}
    {
        let err = json::unmarshal(json_data, &f)
        if err != nil {
            return (nil, err)
        }
    }
    let mutable universe_domain = f.universe_domain
    if params.universe_domain != "" {
        universe_domain = params.universe_domain
    }
    if f.type == USER_CREDENTIALS_KEY {
        universe_domain = DEFAULT_UNIVERSE_DOMAIN
    }
    let (mutable ts, err_1) = f.token_source_1(ctx, params)
    if err_1 != nil {
        return (nil, err_1)
    }
    ts = new_err_wrapping_token_source(ts)
    return (&Credentials { project_id: f.project_id, token_source: ts, json: json_data, universe_domain_field: universe_domain }, nil)
}

// CredentialsFromJSON invokes CredentialsFromJSONWithParams with the specified scopes.
//
// Deprecated: This function is deprecated because of a potential security risk.
// It does not validate the credential configuration. The security risk occurs
// when a credential configuration is accepted from a source that is not
// under your control and used without validation on your side.
//
// If you know that you will be loading credential configurations of a
// specific type, it is recommended to use a credential-type-specific
// CredentialsFromJSONWithType method. This will ensure that an unexpected
// credential type with potential for malicious intent is not loaded
// unintentionally. You might still have to do validation for certain
// credential types. Please follow the recommendation for that method. For
// example, if you want to load only service accounts, you can use
//
//	creds, err := google.CredentialsFromJSONWithType(ctx, jsonData, google.ServiceAccount, scopes...)
//
// If you are loading your credential configuration from an untrusted source
// and have not mitigated the risks (e.g. by validating the configuration
// yourself), make these changes as soon as possible to prevent security
// risks to your environment.
//
// Regardless of the method used, it is always your responsibility to
// validate configurations received from external sources.
//
// For more details see:
// https://cloud.google.com/docs/authentication/external/externally-sourced-credentials
export function credentials_from_json(ctx: context::Context, json_data: [byte], scopes: [string]...) -> (&Credentials, Error) {
    let mutable params: CredentialsParams = CredentialsParams {}
    params.scopes = scopes
    return credentials_from_json_with_params(ctx, json_data, params)
}

function well_known_file() -> string {
    const F = "application_default_credentials.json"
    if runtime::GOOS == "windows" {
        return filepath::join(os::getenv("APPDATA"), "gcloud", F)
    }
    return filepath::join(guess_unix_home_dir(), ".config", "gcloud", F)
}

function read_credentials_file(ctx: context::Context, filename: string, params: CredentialsParams) -> (&Credentials, Error) {
    let (b, err) = os::read_file(filename)
    if err != nil {
        return (nil, err)
    }
    return credentials_from_json_with_params(ctx, b, params)
}
