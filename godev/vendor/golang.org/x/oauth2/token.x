// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module oauth2

import context
import fmt
import net.http
import net.url
import strconv
import strings
import time
import "golang.org/x/oauth2/internal"

// defaultExpiryDelta determines how earlier a token should be considered
// expired than its actual expiration time. It is used to avoid late
// expirations due to client-server time mismatches.
const DEFAULT_EXPIRY_DELTA = 10 * time::SECOND

// Token represents the credentials used to authorize
// the requests to access protected resources on the OAuth 2.0
// provider's backend.
//
// Most users of this package should not access fields of Token
// directly. They're exported mostly for use by related packages
// implementing derivative OAuth2 flows.
export struct Token {
    export access_token: string `json:"access_token" xml:"AccessToken,xdefault"`,
    export token_type: string `json:"token_type,omitempty" xml:"TokenType,xdefault"`,
    export refresh_token: string `json:"refresh_token,omitempty" xml:"RefreshToken,xdefault"`,
    export expiry: time::Time `json:"expiry,omitempty" xml:"Expiry,xdefault"`,
    export expires_in: int64 `json:"expires_in,omitempty" xml:"ExpiresIn,xdefault"`,
    raw: any,
    expiry_delta: time::Duration,
}

// Type returns t.TokenType if non-empty, else "Bearer".
export function (t: &Token).type() -> string {
    if strings::equal_fold(t.token_type, "bearer") {
        return "Bearer"
    }
    if strings::equal_fold(t.token_type, "mac") {
        return "MAC"
    }
    if strings::equal_fold(t.token_type, "basic") {
        return "Basic"
    }
    if t.token_type != "" {
        return t.token_type
    }
    return "Bearer"
}

// SetAuthHeader sets the Authorization header to r using the access
// token in t.
//
// This method is unnecessary when using [Transport] or an HTTP Client
// returned by this package.
export function (t: &Token).set_auth_header(r: &http::Request) {
    r.header.set("Authorization", t.type() + " " + t.access_token)
}

// WithExtra returns a new [Token] that's a clone of t, but using the
// provided raw extra map. This is only intended for use by packages
// implementing derivative OAuth2 flows.
export function (t: &Token).with_extra(extra: any) -> &Token {
    let mutable t2 = &Token {}
    *t2 = *t
    t2.raw = extra
    return t2
}

// Extra returns an extra field.
// Extra fields are key-value pairs returned by the server as
// part of the token retrieval response.
export function (t: &Token).extra(key: string) -> any {
    {
        let (raw, ok) = try_as<{string: any}>(t.raw)
        if ok {
            return raw[key]
        }
    }
    let (vals, ok_1) = try_as<url::Values>(t.raw)
    if not ok_1 {
        return nil
    }
    let v = vals.get(key)
    {
        let s = strings::trim_space(v)
        when strings::count(s, ".") is {
            0 => {
                {
                    let (i, err) = strconv::parse_int(s, 10, 64)
                    if err == nil {
                        return i
                    }
                }
            }
            1 => {
                {
                    let (f, err_1) = strconv::parse_float(s, 64)
                    if err_1 == nil {
                        return f
                    }
                }
            }
        }
    }
    return v
}

// timeNow is time.Now but pulled out as a variable for tests.
let time_now = time::now

// expired reports whether the token is expired.
// t must be non-nil.
function (t: &Token).expired() -> boolean {
    if t.expiry.is_zero() {
        return false
    }
    let mutable expiry_delta = DEFAULT_EXPIRY_DELTA
    if t.expiry_delta != 0 {
        expiry_delta = t.expiry_delta
    }
    return t.expiry.round(0).add(-expiry_delta).before(time_now())
}

// Valid reports whether t is non-nil, has an AccessToken, and is not expired.
export function (t: &Token).valid() -> boolean {
    return (t != nil) and (t.access_token != "") and not t.expired()
}

// tokenFromInternal maps an *internal.Token struct into
// a *Token struct.
function token_from_internal(t: &internal::Token) -> &Token {
    if t == nil {
        return nil
    }
    return &Token { access_token: t.access_token, token_type: t.token_type, refresh_token: t.refresh_token, expiry: t.expiry, expires_in: t.expires_in, raw: t.raw }
}

// retrieveToken takes a *Config and uses that to retrieve an *internal.Token.
// This token is then mapped from *internal.Token into an *oauth2.Token which is returned along
// with an error.
function retrieve_token(ctx: context::Context, c: &Config, v: url::Values) -> (&Token, Error) {
    let (tk, err) = internal::retrieve_token(ctx, c.client_id, c.client_secret, c.endpoint.token_url, v, (c.endpoint.auth_style as internal::AuthStyle), c.auth_style_cache.get())
    if err != nil {
        {
            let (r_err, ok) = try_as<&internal::RetrieveError>(err)
            if ok {
                return (nil, (r_err as (&RetrieveError)))
            }
        }
        return (nil, err)
    }
    return (token_from_internal(tk), nil)
}

// RetrieveError is the error returned when the token endpoint returns a
// non-2XX HTTP status code or populates RFC 6749's 'error' parameter.
// https://datatracker.ietf.org/doc/html/rfc6749#section-5.2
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
