// Copyright 2020 Google LLC.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Package internaloption contains options used internally by Google client code.

module internaloption

import "golang.org/x/oauth2/google"
import "google.golang.org/api/internal"
import "google.golang.org/api/option"

type DefaultEndpointOption = string

export function (o: DefaultEndpointOption).apply(mutable settings: &internal::DialSettings) {
    settings.default_endpoint = (o as string)
}

// WithDefaultEndpoint is an option that indicates the default endpoint.
//
// It should only be used internally by generated clients.
//
// This is similar to WithEndpoint, but allows us to determine whether the user has overridden the default endpoint.
//
// Deprecated: WithDefaultEndpoint does not support setting the universe domain.
// Use WithDefaultEndpointTemplate and WithDefaultUniverseDomain to compose the
// default endpoint instead.
export function with_default_endpoint(url: string) -> option::ClientOption {
    return (url as DefaultEndpointOption)
}

type DefaultEndpointTemplateOption = string

export function (o: DefaultEndpointTemplateOption).apply(mutable settings: &internal::DialSettings) {
    settings.default_endpoint_template = (o as string)
}

// WithDefaultEndpointTemplate provides a template for creating the endpoint
// using a universe domain. See also WithDefaultUniverseDomain and
// option.WithUniverseDomain.
//
// It should only be used internally by generated clients.
export function with_default_endpoint_template(url: string) -> option::ClientOption {
    return (url as DefaultEndpointTemplateOption)
}

type DefaultMTLSEndpointOption = string

export function (o: DefaultMTLSEndpointOption).apply(mutable settings: &internal::DialSettings) {
    settings.default_mtls_endpoint = (o as string)
}

// WithDefaultMTLSEndpoint is an option that indicates the default mTLS endpoint.
//
// It should only be used internally by generated clients.
export function with_default_mtls_endpoint(url: string) -> option::ClientOption {
    return (url as DefaultMTLSEndpointOption)
}

// SkipDialSettingsValidation bypasses validation on ClientOptions.
//
// It should only be used internally.
export function skip_dial_settings_validation() -> option::ClientOption {
    return SkipDialSettingsValidation {}
}

struct SkipDialSettingsValidation {
}

export function (s: SkipDialSettingsValidation).apply(mutable settings: &internal::DialSettings) {
    settings.skip_validation = true
}

// EnableDirectPath returns a ClientOption that overrides the default
// attempt to use DirectPath.
//
// It should only be used internally by generated clients.
// This is an EXPERIMENTAL API and may be changed or removed in the future.
export function enable_direct_path(dp: boolean) -> option::ClientOption {
    return (dp as EnableDirectPath)
}

type EnableDirectPath = boolean

export function (e: EnableDirectPath).apply(mutable o: &internal::DialSettings) {
    o.enable_direct_path = (e as boolean)
}

// EnableDirectPathXds returns a ClientOption that overrides the default
// DirectPath type. It is only valid when DirectPath is enabled.
//
// It should only be used internally by generated clients.
// This is an EXPERIMENTAL API and may be changed or removed in the future.
export function enable_direct_path_xds() -> option::ClientOption {
    return (true as EnableDirectPathXds)
}

type EnableDirectPathXds = boolean

export function (x: EnableDirectPathXds).apply(mutable o: &internal::DialSettings) {
    o.enable_direct_path_xds = (x as boolean)
}

// AllowNonDefaultServiceAccount returns a ClientOption that overrides the default
// requirement for using the default service account for DirectPath.
//
// It should only be used internally by generated clients.
// This is an EXPERIMENTAL API and may be changed or removed in the future.
export function allow_non_default_service_account(nd: boolean) -> option::ClientOption {
    return (nd as AllowNonDefaultServiceAccount)
}

type AllowNonDefaultServiceAccount = boolean

export function (a: AllowNonDefaultServiceAccount).apply(mutable o: &internal::DialSettings) {
    o.allow_non_default_service_account = (a as boolean)
}

// WithDefaultAudience returns a ClientOption that specifies a default audience
// to be used as the audience field ("aud") for the JWT token authentication.
//
// It should only be used internally by generated clients.
export function with_default_audience(audience: string) -> option::ClientOption {
    return (audience as WithDefaultAudience)
}

type WithDefaultAudience = string

export function (w: WithDefaultAudience).apply(mutable o: &internal::DialSettings) {
    o.default_audience = (w as string)
}

// WithDefaultScopes returns a ClientOption that overrides the default OAuth2
// scopes to be used for a service.
//
// It should only be used internally by generated clients.
export function with_default_scopes(scope: [string]...) -> option::ClientOption {
    return (scope as WithDefaultScopes)
}

type WithDefaultScopes = [string]

export function (w: WithDefaultScopes).apply(mutable o: &internal::DialSettings) {
    o.default_scopes = ([string])::with_length(w.length())
    o.default_scopes.copy_from(w)
}

// WithDefaultUniverseDomain returns a ClientOption that sets the default universe domain.
//
// It should only be used internally by generated clients.
//
// This is similar to the public WithUniverse, but allows us to determine whether the user has
// overridden the default universe.
export function with_default_universe_domain(ud: string) -> option::ClientOption {
    return (ud as WithDefaultUniverseDomain)
}

type WithDefaultUniverseDomain = string

export function (w: WithDefaultUniverseDomain).apply(mutable o: &internal::DialSettings) {
    o.default_universe_domain = (w as string)
}

// EnableJwtWithScope returns a ClientOption that specifies if scope can be used
// with self-signed JWT.
export function enable_jwt_with_scope() -> option::ClientOption {
    return (true as EnableJwtWithScope)
}

type EnableJwtWithScope = boolean

export function (w: EnableJwtWithScope).apply(mutable o: &internal::DialSettings) {
    o.enable_jwt_with_scope = (w as boolean)
}

// WithCredentials returns a client option to specify credentials which will be used to authenticate API calls.
// This credential takes precedence over all other credential options.
export function with_credentials(creds: &google::Credentials) -> option::ClientOption {
    return (creds as (&WithCreds))
}

type WithCreds = google::Credentials

export function (w: &WithCreds).apply(mutable o: &internal::DialSettings) {
    o.internal_credentials = (w as (&google::Credentials))
}

// EnableNewAuthLibrary returns a ClientOption that specifies if libraries in this
// module to delegate auth to our new library. This option will be removed in
// the future once all clients have been moved to the new auth layer.
export function enable_new_auth_library() -> option::ClientOption {
    return (true as EnableNewAuthLibrary)
}

type EnableNewAuthLibrary = boolean

export function (w: EnableNewAuthLibrary).apply(mutable o: &internal::DialSettings) {
    o.enable_new_auth_library = (w as boolean)
}

// EmbeddableAdapter is a no-op option.ClientOption that allow libraries to
// create their own client options by embedding this type into their own
// client-specific option wrapper. See example for usage.
export struct EmbeddableAdapter {
}

export function (self_recv: &EmbeddableAdapter).apply(_: &internal::DialSettings) {
}
