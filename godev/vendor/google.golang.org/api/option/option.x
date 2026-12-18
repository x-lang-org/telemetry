// Copyright 2017 Google LLC.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Package option contains options for Google API clients.

module option

import crypto.tls
import net.http
import "golang.org/x/oauth2"
import "golang.org/x/oauth2/google"
import "google.golang.org/api/internal"
import "google.golang.org/api/internal/impersonate"
import "google.golang.org/grpc"

// A ClientOption is an option for a Google API client.
export interface ClientOption {
    function apply(&internal::DialSettings)
}

// WithTokenSource returns a ClientOption that specifies an OAuth2 token
// source to be used as the basis for authentication.
export function with_token_source(s: oauth2::TokenSource) -> ClientOption {
    return WithTokenSource { ts: s }
}

struct WithTokenSource {
    ts: oauth2::TokenSource,
}

export function (w: WithTokenSource).apply(mutable o: &internal::DialSettings) {
    o.token_source = w.ts
}

type WithCredFile = string

export function (w: WithCredFile).apply(mutable o: &internal::DialSettings) {
    o.credentials_file = (w as string)
}

// WithCredentialsFile returns a ClientOption that authenticates
// API calls with the given service account or refresh token JSON
// credentials file.
export function with_credentials_file(filename: string) -> ClientOption {
    return (filename as WithCredFile)
}

// WithServiceAccountFile returns a ClientOption that uses a Google service
// account credentials file to authenticate.
//
// Deprecated: Use WithCredentialsFile instead.
export function with_service_account_file(filename: string) -> ClientOption {
    return with_credentials_file(filename)
}

// WithCredentialsJSON returns a ClientOption that authenticates
// API calls with the given service account or refresh token JSON
// credentials.
export function with_credentials_json(p: [byte]) -> ClientOption {
    return (p as WithCredentialsJSON)
}

type WithCredentialsJSON = [byte]

export function (w: WithCredentialsJSON).apply(mutable o: &internal::DialSettings) {
    o.credentials_json = ([byte])::with_length(w.length())
    o.credentials_json.copy_from(w)
}

// WithEndpoint returns a ClientOption that overrides the default endpoint
// to be used for a service.
export function with_endpoint(url: string) -> ClientOption {
    return (url as WithEndpoint)
}

type WithEndpoint = string

export function (w: WithEndpoint).apply(mutable o: &internal::DialSettings) {
    o.endpoint = (w as string)
}

// WithScopes returns a ClientOption that overrides the default OAuth2 scopes
// to be used for a service.
//
// If both WithScopes and WithTokenSource are used, scope settings from the
// token source will be used instead.
export function with_scopes(scope: [string]...) -> ClientOption {
    return (scope as WithScopes)
}

type WithScopes = [string]

export function (w: WithScopes).apply(mutable o: &internal::DialSettings) {
    o.scopes = ([string])::with_length(w.length())
    o.scopes.copy_from(w)
}

// WithUserAgent returns a ClientOption that sets the User-Agent. This option
// is incompatible with the [WithHTTPClient] option. If you wish to provide a
// custom client you will need to add this header via RoundTripper middleware.
export function with_user_agent(ua: string) -> ClientOption {
    return (ua as WithUA)
}

type WithUA = string

export function (w: WithUA).apply(mutable o: &internal::DialSettings) {
    o.user_agent = (w as string)
}

// WithHTTPClient returns a ClientOption that specifies the HTTP client to use
// as the basis of communications. This option may only be used with services
// that support HTTP as their communication transport. When used, the
// WithHTTPClient option takes precedent over all other supplied options.
export function with_http_client(client: &http::Client) -> ClientOption {
    return WithHTTPClient { client: client }
}

struct WithHTTPClient {
    client: &http::Client,
}

export function (w: WithHTTPClient).apply(mutable o: &internal::DialSettings) {
    o.http_client = w.client
}

// WithGRPCConn returns a ClientOption that specifies the gRPC client
// connection to use as the basis of communications. This option may only be
// used with services that support gRPC as their communication transport. When
// used, the WithGRPCConn option takes precedent over all other supplied
// options.
export function with_grpc_conn(conn: &grpc::ClientConn) -> ClientOption {
    return WithGRPCConn { conn: conn }
}

struct WithGRPCConn {
    conn: &grpc::ClientConn,
}

export function (w: WithGRPCConn).apply(mutable o: &internal::DialSettings) {
    o.grpc_conn = w.conn
}

// WithGRPCDialOption returns a ClientOption that appends a new grpc.DialOption
// to an underlying gRPC dial. It does not work with WithGRPCConn.
export function with_grpc_dial_option(opt: grpc::DialOption) -> ClientOption {
    return WithGRPCDialOption { opt: opt }
}

struct WithGRPCDialOption {
    opt: grpc::DialOption,
}

export function (w: WithGRPCDialOption).apply(mutable o: &internal::DialSettings) {
    o.grpc_dial_opts = o.grpc_dial_opts.appending(w.opt)
}

// WithGRPCConnectionPool returns a ClientOption that creates a pool of gRPC
// connections that requests will be balanced between.
export function with_grpc_connection_pool(size: integer) -> ClientOption {
    return (size as WithGRPCConnectionPool)
}

type WithGRPCConnectionPool = integer

export function (w: WithGRPCConnectionPool).apply(mutable o: &internal::DialSettings) {
    o.grpc_conn_pool_size = (w as integer)
}

// WithAPIKey returns a ClientOption that specifies an API key to be used
// as the basis for authentication.
//
// API Keys can only be used for JSON-over-HTTP APIs, including those under
// the import path google.golang.org/api/....
export function with_api_key(api_key: string) -> ClientOption {
    return (api_key as WithAPIKey)
}

type WithAPIKey = string

export function (w: WithAPIKey).apply(mutable o: &internal::DialSettings) {
    o.api_key = (w as string)
}

// WithAudiences returns a ClientOption that specifies an audience to be used
// as the audience field ("aud") for the JWT token authentication.
export function with_audiences(audience: [string]...) -> ClientOption {
    return (audience as WithAudiences)
}

type WithAudiences = [string]

export function (w: WithAudiences).apply(mutable o: &internal::DialSettings) {
    o.audiences = ([string])::with_length(w.length())
    o.audiences.copy_from(w)
}

// WithoutAuthentication returns a ClientOption that specifies that no
// authentication should be used. It is suitable only for testing and for
// accessing public resources, like public Google Cloud Storage buckets.
// It is an error to provide both WithoutAuthentication and any of WithAPIKey,
// WithTokenSource, WithCredentialsFile or WithServiceAccountFile.
export function without_authentication() -> ClientOption {
    return WithoutAuthentication {}
}

struct WithoutAuthentication {
}

export function (w: WithoutAuthentication).apply(mutable o: &internal::DialSettings) {
    o.no_auth = true
}

// WithQuotaProject returns a ClientOption that specifies the project used
// for quota and billing purposes.
//
// For more information please read:
// https://cloud.google.com/apis/docs/system-parameters
export function with_quota_project(quota_project: string) -> ClientOption {
    return (quota_project as WithQuotaProject)
}

type WithQuotaProject = string

export function (w: WithQuotaProject).apply(mutable o: &internal::DialSettings) {
    o.quota_project = (w as string)
}

// WithRequestReason returns a ClientOption that specifies a reason for
// making the request, which is intended to be recorded in audit logging.
// An example reason would be a support-case ticket number.
//
// For more information please read:
// https://cloud.google.com/apis/docs/system-parameters
export function with_request_reason(request_reason: string) -> ClientOption {
    return (request_reason as WithRequestReason)
}

type WithRequestReason = string

export function (w: WithRequestReason).apply(mutable o: &internal::DialSettings) {
    o.request_reason = (w as string)
}

// WithTelemetryDisabled returns a ClientOption that disables default telemetry (OpenCensus)
// settings on gRPC and HTTP clients.
// An example reason would be to bind custom telemetry that overrides the defaults.
export function with_telemetry_disabled() -> ClientOption {
    return WithTelemetryDisabled {}
}

struct WithTelemetryDisabled {
}

export function (w: WithTelemetryDisabled).apply(mutable o: &internal::DialSettings) {
    o.telemetry_disabled = true
}

// ClientCertSource is a function that returns a TLS client certificate to be used
// when opening TLS connections.
//
// It follows the same semantics as crypto/tls.Config.GetClientCertificate.
//
// This is an EXPERIMENTAL API and may be changed or removed in the future.
export alias ClientCertSource = (&tls::CertificateRequestInfo) -> (&tls::Certificate, Error)

// WithClientCertSource returns a ClientOption that specifies a
// callback function for obtaining a TLS client certificate.
//
// This option is used for supporting mTLS authentication, where the
// server validates the client certifcate when establishing a connection.
//
// The callback function will be invoked whenever the server requests a
// certificate from the client. Implementations of the callback function
// should try to ensure that a valid certificate can be repeatedly returned
// on demand for the entire life cycle of the transport client. If a nil
// Certificate is returned (i.e. no Certificate can be obtained), an error
// should be returned.
//
// This is an EXPERIMENTAL API and may be changed or removed in the future.
export function with_client_cert_source(s: ClientCertSource) -> ClientOption {
    return WithClientCertSource { s: s }
}

struct WithClientCertSource {
    s: ClientCertSource,
}

export function (w: WithClientCertSource).apply(mutable o: &internal::DialSettings) {
    o.client_cert_source = w.s
}

// ImpersonateCredentials returns a ClientOption that will impersonate the
// target service account.
//
// In order to impersonate the target service account
// the base service account must have the Service Account Token Creator role,
// roles/iam.serviceAccountTokenCreator, on the target service account.
// See https://cloud.google.com/iam/docs/understanding-service-accounts.
//
// Optionally, delegates can be used during impersonation if the base service
// account lacks the token creator role on the target. When using delegates,
// each service account must be granted roles/iam.serviceAccountTokenCreator
// on the next service account in the chain.
//
// For example, if a base service account of SA1 is trying to impersonate target
// service account SA2 while using delegate service accounts DSA1 and DSA2,
// the following must be true:
//
//  1. Base service account SA1 has roles/iam.serviceAccountTokenCreator on
//     DSA1.
//  2. DSA1 has roles/iam.serviceAccountTokenCreator on DSA2.
//  3. DSA2 has roles/iam.serviceAccountTokenCreator on target SA2.
//
// The resulting impersonated credential will either have the default scopes of
// the client being instantiating or the scopes from WithScopes if provided.
// Scopes are required for creating impersonated credentials, so if this option
// is used while not using a NewClient/NewService function, WithScopes must also
// be explicitly passed in as well.
//
// If the base credential is an authorized user and not a service account, or if
// the option WithQuotaProject is set, the target service account must have a
// role that grants the serviceusage.services.use permission such as
// roles/serviceusage.serviceUsageConsumer.
//
// This is an EXPERIMENTAL API and may be changed or removed in the future.
//
// Deprecated: This option has been replaced by `impersonate` package:
// `google.golang.org/api/impersonate`. Please use the `impersonate` package
// instead with the WithTokenSource option.
export function impersonate_credentials(target: string, delegates: [string]...) -> ClientOption {
    return ImpersonateServiceAccount { target: target, delegates: delegates }
}

struct ImpersonateServiceAccount {
    target: string,
    delegates: [string],
}

export function (i: ImpersonateServiceAccount).apply(mutable o: &internal::DialSettings) {
    o.impersonation_config = &impersonate::Config { target: i.target }
    o.impersonation_config.delegates = ([string])::with_length(i.delegates.length())
    o.impersonation_config.delegates.copy_from(i.delegates)
}

type WithCreds = google::Credentials

export function (w: &WithCreds).apply(mutable o: &internal::DialSettings) {
    o.credentials = (w as (&google::Credentials))
}

// WithCredentials returns a ClientOption that authenticates API calls.
export function with_credentials(creds: &google::Credentials) -> ClientOption {
    return (creds as (&WithCreds))
}

// WithUniverseDomain returns a ClientOption that sets the universe domain.
//
// This is an EXPERIMENTAL API and may be changed or removed in the future.
export function with_universe_domain(ud: string) -> ClientOption {
    return (ud as WithUniverseDomain)
}

type WithUniverseDomain = string

export function (w: WithUniverseDomain).apply(mutable o: &internal::DialSettings) {
    o.universe_domain = (w as string)
}
