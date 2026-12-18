// Copyright 2017 Google LLC.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Package internal supports the options and transport packages.

module internal

import crypto.tls
import errors
import net.http
import os
import strconv
import "golang.org/x/oauth2"
import "golang.org/x/oauth2/google"
import "google.golang.org/api/internal/impersonate"
import "google.golang.org/grpc"

const NEW_AUTH_LIB_EN_VAR = "GOOGLE_API_GO_EXPERIMENTAL_USE_NEW_AUTH_LIB"

// DialSettings holds information needed to establish a connection with a
// Google API service.
export struct DialSettings {
    export endpoint: string `json:"Endpoint" xml:"Endpoint,xdefault"`,
    export default_endpoint: string `json:"DefaultEndpoint" xml:"DefaultEndpoint,xdefault"`,
    export default_endpoint_template: string `json:"DefaultEndpointTemplate" xml:"DefaultEndpointTemplate,xdefault"`,
    export default_mtls_endpoint: string `json:"DefaultMTLSEndpoint" xml:"DefaultMTLSEndpoint,xdefault"`,
    export scopes: [string] `json:"Scopes" xml:"Scopes,xdefault"`,
    export default_scopes: [string] `json:"DefaultScopes" xml:"DefaultScopes,xdefault"`,
    export enable_jwt_with_scope: boolean `json:"EnableJwtWithScope" xml:"EnableJwtWithScope,xdefault"`,
    export token_source: oauth2::TokenSource `json:"TokenSource" xml:"TokenSource,xdefault"`,
    export credentials: &google::Credentials `json:"Credentials" xml:"Credentials,xdefault"`,
    export credentials_file: string `json:"CredentialsFile" xml:"CredentialsFile,xdefault"`,
    export credentials_json: [byte] `json:"CredentialsJSON" xml:"CredentialsJSON,xdefault"`,
    export internal_credentials: &google::Credentials `json:"InternalCredentials" xml:"InternalCredentials,xdefault"`,
    export user_agent: string `json:"UserAgent" xml:"UserAgent,xdefault"`,
    export api_key: string `json:"APIKey" xml:"APIKey,xdefault"`,
    export audiences: [string] `json:"Audiences" xml:"Audiences,xdefault"`,
    export default_audience: string `json:"DefaultAudience" xml:"DefaultAudience,xdefault"`,
    export http_client: &http::Client `json:"HTTPClient" xml:"HTTPClient,xdefault"`,
    export grpc_dial_opts: [grpc::DialOption] `json:"GRPCDialOpts" xml:"GRPCDialOpts,xdefault"`,
    export grpc_conn: &grpc::ClientConn `json:"GRPCConn" xml:"GRPCConn,xdefault"`,
    export grpc_conn_pool: ConnPool `json:"GRPCConnPool" xml:"GRPCConnPool,xdefault"`,
    export grpc_conn_pool_size: integer `json:"GRPCConnPoolSize" xml:"GRPCConnPoolSize,xdefault"`,
    export no_auth: boolean `json:"NoAuth" xml:"NoAuth,xdefault"`,
    export telemetry_disabled: boolean `json:"TelemetryDisabled" xml:"TelemetryDisabled,xdefault"`,
    export client_cert_source: (&tls::CertificateRequestInfo) -> (&tls::Certificate, Error) `json:"ClientCertSource" xml:"ClientCertSource,xdefault"`,
    export custom_claims: {string: any} `json:"CustomClaims" xml:"CustomClaims,xdefault"`,
    export skip_validation: boolean `json:"SkipValidation" xml:"SkipValidation,xdefault"`,
    export impersonation_config: &impersonate::Config `json:"ImpersonationConfig" xml:"ImpersonationConfig,xdefault"`,
    export enable_direct_path: boolean `json:"EnableDirectPath" xml:"EnableDirectPath,xdefault"`,
    export enable_direct_path_xds: boolean `json:"EnableDirectPathXds" xml:"EnableDirectPathXds,xdefault"`,
    export enable_new_auth_library: boolean `json:"EnableNewAuthLibrary" xml:"EnableNewAuthLibrary,xdefault"`,
    export allow_non_default_service_account: boolean `json:"AllowNonDefaultServiceAccount" xml:"AllowNonDefaultServiceAccount,xdefault"`,
    export universe_domain: string `json:"UniverseDomain" xml:"UniverseDomain,xdefault"`,
    export default_universe_domain: string `json:"DefaultUniverseDomain" xml:"DefaultUniverseDomain,xdefault"`,
    export quota_project: string `json:"QuotaProject" xml:"QuotaProject,xdefault"`,
    export request_reason: string `json:"RequestReason" xml:"RequestReason,xdefault"`,
}

// GetScopes returns the user-provided scopes, if set, or else falls back to the
// default scopes.
export function (ds: &DialSettings).get_scopes() -> [string] {
    if ds.scopes.length() > 0 {
        return ds.scopes
    }
    return ds.default_scopes
}

// GetAudience returns the user-provided audience, if set, or else falls back to the default audience.
export function (ds: &DialSettings).get_audience() -> string {
    if ds.has_custom_audience() {
        return ds.audiences[0]
    }
    return ds.default_audience
}

// HasCustomAudience returns true if a custom audience is provided by users.
export function (ds: &DialSettings).has_custom_audience() -> boolean {
    return ds.audiences.length() > 0
}

export function (ds: &DialSettings).is_new_auth_library_enabled() -> boolean {
    if ds.enable_new_auth_library {
        return true
    }
    {
        let (b, err) = strconv::parse_bool(os::getenv(NEW_AUTH_LIB_EN_VAR))
        if err == nil {
            return b
        }
    }
    return false
}

// Validate reports an error if ds is invalid.
export function (ds: &DialSettings).validate() -> Error {
    if ds.skip_validation {
        return nil
    }
    let has_creds = (ds.api_key != "") or (ds.token_source != nil) or (ds.credentials_file != "") or (ds.credentials != nil)
    if ds.no_auth and has_creds {
        return errors::new("options.WithoutAuthentication is incompatible with any option that provides credentials")
    }
    let mutable n_creds = 0
    if ds.credentials != nil {
        n_creds += 1
    }
    if ds.credentials_json != nil {
        n_creds += 1
    }
    if ds.credentials_file != "" {
        n_creds += 1
    }
    if ds.api_key != "" {
        n_creds += 1
    }
    if ds.token_source != nil {
        n_creds += 1
    }
    if (ds.scopes.length() > 0) and (ds.audiences.length() > 0) {
        return errors::new("WithScopes is incompatible with WithAudience")
    }
    if (n_creds > 1) and not ((n_creds == 2) and (ds.token_source != nil) and (ds.credentials_file != "")) {
        return errors::new("multiple credential options provided")
    }
    if (ds.grpc_conn != nil) and (ds.grpc_conn_pool != nil) {
        return errors::new("WithGRPCConn is incompatible with WithConnPool")
    }
    if (ds.http_client != nil) and (ds.grpc_conn_pool != nil) {
        return errors::new("WithHTTPClient is incompatible with WithConnPool")
    }
    if (ds.http_client != nil) and (ds.grpc_conn != nil) {
        return errors::new("WithHTTPClient is incompatible with WithGRPCConn")
    }
    if (ds.http_client != nil) and (ds.grpc_dial_opts != nil) {
        return errors::new("WithHTTPClient is incompatible with gRPC dial options")
    }
    if (ds.http_client != nil) and (ds.quota_project != "") {
        return errors::new("WithHTTPClient is incompatible with QuotaProject")
    }
    if (ds.http_client != nil) and (ds.request_reason != "") {
        return errors::new("WithHTTPClient is incompatible with RequestReason")
    }
    if (ds.http_client != nil) and (ds.client_cert_source != nil) {
        return errors::new("WithHTTPClient is incompatible with WithClientCertSource")
    }
    if (ds.client_cert_source != nil) and ((ds.grpc_conn != nil) or (ds.grpc_conn_pool != nil) or (ds.grpc_conn_pool_size != 0) or (ds.grpc_dial_opts != nil)) {
        return errors::new("WithClientCertSource is currently only supported for HTTP. gRPC settings are incompatible")
    }
    if (ds.impersonation_config != nil) and (ds.impersonation_config.scopes.length() == 0) and (ds.scopes.length() == 0) {
        return errors::new("WithImpersonatedCredentials requires scopes being provided")
    }
    return nil
}
