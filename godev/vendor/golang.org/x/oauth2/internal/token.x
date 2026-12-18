// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module internal

import context
import encoding.json
import errors
import fmt
import io
import math
import mime
import net.http
import net.url
import strconv
import strings
import sync
import sync.atomic
import time

// Token represents the credentials used to authorize
// the requests to access protected resources on the OAuth 2.0
// provider's backend.
//
// This type is a mirror of [golang.org/x/oauth2.Token] and exists to break
// an otherwise-circular dependency. Other internal packages
// should convert this Token into an [golang.org/x/oauth2.Token] before use.
export struct Token {
    export access_token: string `json:"AccessToken" xml:"AccessToken,xdefault"`,
    export token_type: string `json:"TokenType" xml:"TokenType,xdefault"`,
    export refresh_token: string `json:"RefreshToken" xml:"RefreshToken,xdefault"`,
    export expiry: time::Time `json:"Expiry" xml:"Expiry,xdefault"`,
    export expires_in: int64 `json:"expires_in,omitempty" xml:"ExpiresIn,xdefault"`,
    export raw: any `json:"Raw" xml:"Raw,xdefault"`,
}

// tokenJSON is the struct representing the HTTP response from OAuth2
// providers returning a token or error in JSON form.
// https://datatracker.ietf.org/doc/html/rfc6749#section-5.1
struct TokenJSON {
    export access_token: string `json:"access_token" xml:"AccessToken,xdefault"`,
    export token_type: string `json:"token_type" xml:"TokenType,xdefault"`,
    export refresh_token: string `json:"refresh_token" xml:"RefreshToken,xdefault"`,
    export expires_in: ExpirationTime `json:"expires_in" xml:"ExpiresIn,xdefault"`,
    export error_code: string `json:"error" xml:"ErrorCode,xdefault"`,
    export error_description: string `json:"error_description" xml:"ErrorDescription,xdefault"`,
    export error_uri: string `json:"error_uri" xml:"ErrorURI,xdefault"`,
}

function (e: &TokenJSON).expiry() -> time::Time {
    {
        let v = e.expires_in
        if v != 0 {
            return time::now().add((v as time::Duration) * time::SECOND)
        }
    }
    return time::Time {}
}

type ExpirationTime = int32

export function (e: &ExpirationTime).unmarshal_json(b: [byte]) -> Error {
    if (b.length() == 0) or ((b as string) == "null") {
        return nil
    }
    let n: json::Number = ""
    let mutable err = json::unmarshal(b, &n)
    if err != nil {
        return err
    }
    let (mutable i, _tmp) = n.int64()
    err = _tmp
    if err != nil {
        return err
    }
    if i > math::MAX_INT32 {
        i = math::MAX_INT32
    }
    *e = (i as ExpirationTime)
    return nil
}

// AuthStyle is a copy of the golang.org/x/oauth2 package's AuthStyle type.
export type AuthStyle = integer

export const AUTH_STYLE_UNKNOWN: AuthStyle = 0
export const AUTH_STYLE_IN_PARAMS: AuthStyle = 1
export const AUTH_STYLE_IN_HEADER: AuthStyle = 2

// LazyAuthStyleCache is a backwards compatibility compromise to let Configs
// have a lazily-initialized AuthStyleCache.
//
// The two users of this, oauth2.Config and oauth2/clientcredentials.Config,
// both would ideally just embed an unexported AuthStyleCache but because both
// were historically allowed to be copied by value we can't retroactively add an
// uncopyable Mutex to them.
//
// We could use an atomic.Pointer, but that was added recently enough (in Go
// 1.18) that we'd break Go 1.17 users where the tests as of 2023-08-03
// still pass. By using an atomic.Value, it supports both Go 1.17 and
// copying by value, even if that's not ideal.
export struct LazyAuthStyleCache {
    v: atomic::Value,
}

export function (lc: &LazyAuthStyleCache).get() -> &AuthStyleCache {
    {
        let (mutable c, ok) = try_as<&AuthStyleCache>(lc.v.load())
        if ok {
            return c
        }
    }
    let mutable c_1 = &AuthStyleCache {}
    if not lc.v.compare_and_swap(nil, c_1) {
        c_1 = assert_as<&AuthStyleCache>(lc.v.load())
    }
    return c_1
}

struct AuthStyleCacheKey {
    url: string,
    client_id: string,
}

// AuthStyleCache is the set of tokenURLs we've successfully used via
// RetrieveToken and which style auth we ended up using.
// It's called a cache, but it doesn't (yet?) shrink. It's expected that
// the set of OAuth2 servers a program contacts over time is fixed and
// small.
export struct AuthStyleCache {
    mu: sync::Mutex,
    m: {AuthStyleCacheKey: AuthStyle},
}

// lookupAuthStyle reports which auth style we last used with tokenURL
// when calling RetrieveToken and whether we have ever done so.
function (c: &AuthStyleCache).lookup_auth_style(token_url: string, client_id: string) -> (AuthStyle, boolean) {
    let mutable style: AuthStyle = 0
    let mutable ok: boolean = false
    function() {
        c.mu.lock()
        defer c.mu.unlock()
        (style, ok) = c.m[AuthStyleCacheKey { url: token_url, client_id: client_id }]
        return
    }()
    return (style, ok)
}

// setAuthStyle adds an entry to authStyleCache, documented above.
function (mutable c: &AuthStyleCache).set_auth_style(token_url: string, client_id: string, v: AuthStyle) {
    c.mu.lock()
    defer c.mu.unlock()
    if c.m == nil {
        c.m = ({AuthStyleCacheKey: AuthStyle})::new()
    }
    c.m[AuthStyleCacheKey { url: token_url, client_id: client_id }] = v
}

// newTokenRequest returns a new *http.Request to retrieve a new token
// from tokenURL using the provided clientID, clientSecret, and POST
// body parameters.
//
// inParams is whether the clientID & clientSecret should be encoded
// as the POST body. An 'inParams' value of true means to send it in
// the POST body (along with any values in v); false means to send it
// in the Authorization header.
function new_token_request(token_url: string, client_id: string, client_secret: string, mutable v: url::Values, auth_style: AuthStyle) -> (&http::Request, Error) {
    if auth_style == AUTH_STYLE_IN_PARAMS {
        v = clone_url_values(v)
        if client_id != "" {
            v.set("client_id", client_id)
        }
        if client_secret != "" {
            v.set("client_secret", client_secret)
        }
    }
    let (req, err) = http::new_request("POST", token_url, strings::new_reader(v.encode()))
    if err != nil {
        return (nil, err)
    }
    req.header.set("Content-Type", "application/x-www-form-urlencoded")
    if auth_style == AUTH_STYLE_IN_HEADER {
        req.set_basic_auth(url::query_escape(client_id), url::query_escape(client_secret))
    }
    return (req, nil)
}

function clone_url_values(v: url::Values) -> url::Values {
    let mutable v2 = url::Values::with_capacity(v.length())
    for (k, vv) in v {
        v2[k] = (nil as [string]).extend(vv)
    }
    return v2
}

export function retrieve_token(ctx: context::Context, client_id: string, client_secret: string, token_url: string, v: url::Values, mutable auth_style: AuthStyle, style_cache: &AuthStyleCache) -> (&Token, Error) {
    let mutable needs_auth_style_probe = auth_style == AUTH_STYLE_UNKNOWN
    if needs_auth_style_probe {
        {
            let (style, ok) = style_cache.lookup_auth_style(token_url, client_id)
            if ok {
                auth_style = style
                needs_auth_style_probe = false
            } else {
                auth_style = AUTH_STYLE_IN_HEADER
            }
        }
    }
    let (mutable req, mutable err) = new_token_request(token_url, client_id, client_secret, v, auth_style)
    if err != nil {
        return (nil, err)
    }
    let (mutable token, _tmp) = do_token_round_trip(ctx, req)
    err = _tmp
    if (err != nil) and needs_auth_style_probe {
        auth_style = AUTH_STYLE_IN_PARAMS
        (req, _) = new_token_request(token_url, client_id, client_secret, v, auth_style)
        (token, err) = do_token_round_trip(ctx, req)
    }
    if needs_auth_style_probe and (err == nil) {
        style_cache.set_auth_style(token_url, client_id, auth_style)
    }
    if (token != nil) and (token.refresh_token == "") {
        token.refresh_token = v.get("refresh_token")
    }
    return (token, err)
}

function do_token_round_trip(ctx: context::Context, req: &http::Request) -> (&Token, Error) {
    let (r, mutable err) = context_client(ctx).do(req.with_context(ctx))
    if err != nil {
        return (nil, err)
    }
    let (body, _tmp) = io::read_all(io::limit_reader(r.body, 1 << 20))
    err = _tmp
    r.body.close()
    if err != nil {
        return (nil, fmt::errorf("oauth2: cannot fetch token: %v", err))
    }
    let failure_status = (r.status_code < 200) or (r.status_code > 299)
    let mutable retrieve_error = &RetrieveError { response: r, body: body }
    let mutable token: &Token = nil
    let (content, _, _) = mime::parse_media_type(r.header.get("Content-Type"))
    when content is {
        "application/x-www-form-urlencoded" | "text/plain" => {
            let (vals, mutable err_1) = url::parse_query((body as string))
            if err_1 != nil {
                if failure_status {
                    return (nil, retrieve_error)
                }
                return (nil, fmt::errorf("oauth2: cannot parse response: %v", err_1))
            }
            retrieve_error.error_code = vals.get("error")
            retrieve_error.error_description = vals.get("error_description")
            retrieve_error.error_uri = vals.get("error_uri")
            token = &Token { access_token: vals.get("access_token"), token_type: vals.get("token_type"), refresh_token: vals.get("refresh_token"), raw: vals }
            let e = vals.get("expires_in")
            let (expires, _) = strconv::atoi(e)
            if expires != 0 {
                token.expiry = time::now().add((expires as time::Duration) * time::SECOND)
            }
        }
        _ => {
            let tj: TokenJSON = TokenJSON {}
            {
                err = json::unmarshal(body, &tj)
                if err != nil {
                    if failure_status {
                        return (nil, retrieve_error)
                    }
                    return (nil, fmt::errorf("oauth2: cannot parse json: %v", err))
                }
            }
            retrieve_error.error_code = tj.error_code
            retrieve_error.error_description = tj.error_description
            retrieve_error.error_uri = tj.error_uri
            token = &Token { access_token: tj.access_token, token_type: tj.token_type, refresh_token: tj.refresh_token, expiry: tj.expiry(), expires_in: (tj.expires_in as int64), raw: ({string: any})::new() }
            json::unmarshal(body, &token.raw)
        }
    }
    if failure_status or (retrieve_error.error_code != "") {
        return (nil, retrieve_error)
    }
    if token.access_token == "" {
        return (nil, errors::new("oauth2: server response missing access_token"))
    }
    return (token, nil)
}

// mirrors oauth2.RetrieveError
export struct RetrieveError {
    export response: &http::Response `json:"Response" xml:"Response,xdefault"`,
    export body: [byte] `json:"Body" xml:"Body,xdefault"`,
    export error_code: string `json:"ErrorCode" xml:"ErrorCode,xdefault"`,
    export error_description: string `json:"ErrorDescription" xml:"ErrorDescription,xdefault"`,
    export error_uri: string `json:"ErrorURI" xml:"ErrorURI,xdefault"`,
}

export function (r: &RetrieveError).error() -> string {
    if r.error_code != "" {
        let mutable s = fmt::sprintf("oauth2: %q", r.error_code)
        if r.error_description != "" {
            s += fmt::sprintf(" %q", r.error_description)
        }
        if r.error_uri != "" {
            s += fmt::sprintf(" %q", r.error_uri)
        }
        return s
    }
    return fmt::sprintf("oauth2: cannot fetch token: %v\nResponse: %s", r.response.status, r.body)
}
