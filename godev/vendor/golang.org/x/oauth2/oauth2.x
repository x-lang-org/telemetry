// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Package oauth2 provides support for making
// OAuth2 authorized and authenticated HTTP requests,
// as specified in RFC 6749.
// It can additionally grant authorization with Bearer JWT.

module oauth2

import context
import errors
import net.http
import net.url
import strings
import sync
import time
import "golang.org/x/oauth2/internal"

// NoContext is the default context you should supply if not using
// your own [context.Context].
//
// Deprecated: Use [context.Background] or [context.TODO] instead.
export let no_context = context::todo()

// RegisterBrokenAuthHeaderProvider previously did something. It is now a no-op.
//
// Deprecated: this function no longer does anything. Caller code that
// wants to avoid potential extra HTTP requests made during
// auto-probing of the provider's auth style should set
// Endpoint.AuthStyle.
export function register_broken_auth_header_provider(token_url: string) {
}

// Config describes a typical 3-legged OAuth2 flow, with both the
// client application information and the server's endpoint URLs.
// For the client credentials 2-legged OAuth2 flow, see the
// [golang.org/x/oauth2/clientcredentials] package.
export struct Config {
    export client_id: string `json:"ClientID" xml:"ClientID,xdefault"`,
    export client_secret: string `json:"ClientSecret" xml:"ClientSecret,xdefault"`,
    export endpoint: Endpoint `json:"Endpoint" xml:"Endpoint,xdefault"`,
    export redirect_url: string `json:"RedirectURL" xml:"RedirectURL,xdefault"`,
    export scopes: [string] `json:"Scopes" xml:"Scopes,xdefault"`,
    auth_style_cache: internal::LazyAuthStyleCache,
}

// A TokenSource is anything that can return a token.
export interface TokenSource {
    function token() -> (&Token, Error)
}

// Endpoint represents an OAuth 2.0 provider's authorization and token
// endpoint URLs.
export struct Endpoint {
    export auth_url: string `json:"AuthURL" xml:"AuthURL,xdefault"`,
    export device_auth_url: string `json:"DeviceAuthURL" xml:"DeviceAuthURL,xdefault"`,
    export token_url: string `json:"TokenURL" xml:"TokenURL,xdefault"`,
    export auth_style: AuthStyle `json:"AuthStyle" xml:"AuthStyle,xdefault"`,
}

// AuthStyle represents how requests for tokens are authenticated
// to the server.
export type AuthStyle = integer

// AuthStyleAutoDetect means to auto-detect which authentication
// style the provider wants by trying both ways and caching
// the successful way for the future.
export const AUTH_STYLE_AUTO_DETECT: AuthStyle = 0
// AuthStyleInParams sends the "client_id" and "client_secret"
// in the POST body as application/x-www-form-urlencoded parameters.
export const AUTH_STYLE_IN_PARAMS: AuthStyle = 1
// AuthStyleInHeader sends the client_id and client_secret
// using HTTP Basic Authorization. This is an optional style
// described in the OAuth2 RFC 6749 section 2.3.1.
export const AUTH_STYLE_IN_HEADER: AuthStyle = 2

// AccessTypeOnline and AccessTypeOffline are options passed
// to the Options.AuthCodeURL method. They modify the
// "access_type" field that gets sent in the URL returned by
// AuthCodeURL.
//
// Online is the default if neither is specified. If your
// application needs to refresh access tokens when the user
// is not present at the browser, then use offline. This will
// result in your application obtaining a refresh token the
// first time your application exchanges an authorization
// code for a user.
export let access_type_online: AuthCodeOption = set_auth_url_param("access_type", "online")
export let access_type_offline: AuthCodeOption = set_auth_url_param("access_type", "offline")
// ApprovalForce forces the users to view the consent dialog
// and confirm the permissions request at the URL returned
// from AuthCodeURL, even if they've already done so.
export let approval_force: AuthCodeOption = set_auth_url_param("prompt", "consent")

// An AuthCodeOption is passed to Config.AuthCodeURL.
export interface AuthCodeOption {
    private function set_value(url::Values)
}

struct SetParam {
    k: string,
    v: string,
}

function (p: SetParam).set_value(m: url::Values) {
    m.set(p.k, p.v)
}

// SetAuthURLParam builds an [AuthCodeOption] which passes key/value parameters
// to a provider's authorization endpoint.
export function set_auth_url_param(key: string, value: string) -> AuthCodeOption {
    return SetParam { k: key, v: value }
}

// AuthCodeURL returns a URL to OAuth 2.0 provider's consent page
// that asks for permissions for the required scopes explicitly.
//
// State is an opaque value used by the client to maintain state between the
// request and callback. The authorization server includes this value when
// redirecting the user agent back to the client.
//
// Opts may include [AccessTypeOnline] or [AccessTypeOffline], as well
// as [ApprovalForce].
//
// To protect against CSRF attacks, opts should include a PKCE challenge
// (S256ChallengeOption). Not all servers support PKCE. An alternative is to
// generate a random state parameter and verify it after exchange.
// See https://datatracker.ietf.org/doc/html/rfc6749#section-10.12 (predating
// PKCE), https://www.oauth.com/oauth2-servers/pkce/ and
// https://www.ietf.org/archive/id/draft-ietf-oauth-v2-1-09.html#name-cross-site-request-forgery (describing both approaches)
export function (c: &Config).auth_code_url(state: string, opts: [AuthCodeOption]...) -> string {
    let buf: strings::Builder = strings::Builder {}
    buf.write_string(c.endpoint.auth_url)
    let v = url::Values { "response_type": ([string]) { "code" }, "client_id": ([string]) { c.client_id } }
    if c.redirect_url != "" {
        v.set("redirect_uri", c.redirect_url)
    }
    if c.scopes.length() > 0 {
        v.set("scope", strings::join(c.scopes, " "))
    }
    if state != "" {
        v.set("state", state)
    }
    for opt in opts {
        opt.set_value(v)
    }
    if strings::contains(c.endpoint.auth_url, "?") {
        buf.write_byte('&')
    } else {
        buf.write_byte('?')
    }
    buf.write_string(v.encode())
    return buf.string()
}

// PasswordCredentialsToken converts a resource owner username and password
// pair into a token.
//
// Per the RFC, this grant type should only be used "when there is a high
// degree of trust between the resource owner and the client (e.g., the client
// is part of the device operating system or a highly privileged application),
// and when other authorization grant types are not available."
// See https://tools.ietf.org/html/rfc6749#section-4.3 for more info.
//
// The provided context optionally controls which HTTP client is used. See the [HTTPClient] variable.
export function (c: &Config).password_credentials_token(ctx: context::Context, username: string, password: string) -> (&Token, Error) {
    let v = url::Values { "grant_type": ([string]) { "password" }, "username": ([string]) { username }, "password": ([string]) { password } }
    if c.scopes.length() > 0 {
        v.set("scope", strings::join(c.scopes, " "))
    }
    return retrieve_token(ctx, c, v)
}

// Exchange converts an authorization code into a token.
//
// It is used after a resource provider redirects the user back
// to the Redirect URI (the URL obtained from AuthCodeURL).
//
// The provided context optionally controls which HTTP client is used. See the [HTTPClient] variable.
//
// The code will be in the [http.Request.FormValue]("code"). Before
// calling Exchange, be sure to validate [http.Request.FormValue]("state") if you are
// using it to protect against CSRF attacks.
//
// If using PKCE to protect against CSRF attacks, opts should include a
// VerifierOption.
export function (c: &Config).exchange(ctx: context::Context, code: string, opts: [AuthCodeOption]...) -> (&Token, Error) {
    let v = url::Values { "grant_type": ([string]) { "authorization_code" }, "code": ([string]) { code } }
    if c.redirect_url != "" {
        v.set("redirect_uri", c.redirect_url)
    }
    for opt in opts {
        opt.set_value(v)
    }
    return retrieve_token(ctx, c, v)
}

// Client returns an HTTP client using the provided token.
// The token will auto-refresh as necessary. The underlying
// HTTP transport will be obtained using the provided context.
// The returned client and its Transport should not be modified.
export function (c: &Config).client(ctx: context::Context, t: &Token) -> &http::Client {
    return new_client(ctx, c.token_source(ctx, t))
}

// TokenSource returns a [TokenSource] that returns t until t expires,
// automatically refreshing it as necessary using the provided context.
//
// Most users will use [Config.Client] instead.
export function (c: &Config).token_source(ctx: context::Context, t: &Token) -> TokenSource {
    let mutable tkr = &TokenRefresher { ctx: ctx, conf: c }
    if t != nil {
        tkr.refresh_token = t.refresh_token
    }
    return &ReuseTokenSource { t: t, new: tkr }
}

// tokenRefresher is a TokenSource that makes "grant_type=refresh_token"
// HTTP requests to renew a token using a RefreshToken.
struct TokenRefresher {
    ctx: context::Context,
    conf: &Config,
    refresh_token: string,
}

// WARNING: Token is not safe for concurrent access, as it
// updates the tokenRefresher's refreshToken field.
// Within this package, it is used by reuseTokenSource which
// synchronizes calls to this method with its own mutex.
export function (mutable tf: &TokenRefresher).token() -> (&Token, Error) {
    if tf.refresh_token == "" {
        return (nil, errors::new("oauth2: token expired and refresh token is not set"))
    }
    let (tk, err) = retrieve_token(tf.ctx, tf.conf, url::Values { "grant_type": ([string]) { "refresh_token" }, "refresh_token": ([string]) { tf.refresh_token } })
    if err != nil {
        return (nil, err)
    }
    if tf.refresh_token != tk.refresh_token {
        tf.refresh_token = tk.refresh_token
    }
    return (tk, nil)
}

// reuseTokenSource is a TokenSource that holds a single token in memory
// and validates its expiry before each call to retrieve it with
// Token. If it's expired, it will be auto-refreshed using the
// new TokenSource.
struct ReuseTokenSource {
    new: TokenSource,
    mu: sync::Mutex,
    t: &Token,
    expiry_delta: time::Duration,
}

// Token returns the current token if it's still valid, else will
// refresh the current token and return the new one.
export function (mutable s: &ReuseTokenSource).token() -> (&Token, Error) {
    s.mu.lock()
    defer s.mu.unlock()
    if s.t.valid() {
        return (s.t, nil)
    }
    let (mutable t, err) = s.new.token()
    if err != nil {
        return (nil, err)
    }
    t.expiry_delta = s.expiry_delta
    s.t = t
    return (t, nil)
}

// StaticTokenSource returns a [TokenSource] that always returns the same token.
// Because the provided token t is never refreshed, StaticTokenSource is only
// useful for tokens that never expire.
export function static_token_source(t: &Token) -> TokenSource {
    return StaticTokenSource { t: t }
}

// staticTokenSource is a TokenSource that always returns the same Token.
struct StaticTokenSource {
    t: &Token,
}

export function (s: StaticTokenSource).token() -> (&Token, Error) {
    return (s.t, nil)
}

// HTTPClient is the context key to use with [context.WithValue]
// to associate a [*http.Client] value with a context.
export let mutable http_client: internal::ContextKey

// NewClient creates an [*http.Client] from a [context.Context] and [TokenSource].
// The returned client is not valid beyond the lifetime of the context.
//
// Note that if a custom [*http.Client] is provided via the [context.Context] it
// is used only for token acquisition and is not used to configure the
// [*http.Client] returned from NewClient.
//
// As a special case, if src is nil, a non-OAuth2 client is returned
// using the provided context. This exists to support related OAuth2
// packages.
export function new_client(ctx: context::Context, src: TokenSource) -> &http::Client {
    if src == nil {
        return internal::context_client(ctx)
    }
    let cc = internal::context_client(ctx)
    return &http::Client { transport: &Transport { base_field: cc.transport, source: reuse_token_source(nil, src) }, check_redirect: cc.check_redirect, jar: cc.jar, timeout: cc.timeout }
}

// ReuseTokenSource returns a [TokenSource] which repeatedly returns the
// same token as long as it's valid, starting with t.
// When its cached token is invalid, a new token is obtained from src.
//
// ReuseTokenSource is typically used to reuse tokens from a cache
// (such as a file on disk) between runs of a program, rather than
// obtaining new tokens unnecessarily.
//
// The initial token t may be nil, in which case the [TokenSource] is
// wrapped in a caching version if it isn't one already. This also
// means it's always safe to wrap ReuseTokenSource around any other
// [TokenSource] without adverse effects.
export function reuse_token_source(t: &Token, mutable src: TokenSource) -> TokenSource {
    {
        let (rt, ok) = try_as<&ReuseTokenSource>(src)
        if ok {
            if t == nil {
                return rt
            }
            src = rt.new
        }
    }
    return &ReuseTokenSource { t: t, new: src }
}

// ReuseTokenSourceWithExpiry returns a [TokenSource] that acts in the same manner as the
// [TokenSource] returned by [ReuseTokenSource], except the expiry buffer is
// configurable. The expiration time of a token is calculated as
// t.Expiry.Add(-earlyExpiry).
export function reuse_token_source_with_expiry(mutable t: &Token, mutable src: TokenSource, early_expiry: time::Duration) -> TokenSource {
    {
        let (mutable rt, ok) = try_as<&ReuseTokenSource>(src)
        if ok {
            if t == nil {
                rt.expiry_delta = early_expiry
                return rt
            }
            src = rt.new
        }
    }
    if t != nil {
        t.expiry_delta = early_expiry
    }
    return &ReuseTokenSource { t: t, new: src, expiry_delta: early_expiry }
}
