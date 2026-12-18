// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Package jwt implements the OAuth 2.0 JSON Web Token flow, commonly
// known as "two-legged OAuth 2.0".
//
// See: https://tools.ietf.org/html/draft-ietf-oauth-jwt-bearer-12

module jwt

import context
import encoding.json
import fmt
import io
import net.http
import net.url
import strings
import time
import "golang.org/x/oauth2"
import "golang.org/x/oauth2/internal"
import "golang.org/x/oauth2/jws"

let default_grant_type = "urn:ietf:params:oauth:grant-type:jwt-bearer"
let default_header = &jws::Header { algorithm: "RS256", typ: "JWT" }

// Config is the configuration for using JWT to fetch tokens,
// commonly known as "two-legged OAuth 2.0".
export struct Config {
    export email: string `json:"Email" xml:"Email,xdefault"`,
    export private_key: [byte] `json:"PrivateKey" xml:"PrivateKey,xdefault"`,
    export private_key_id: string `json:"PrivateKeyID" xml:"PrivateKeyID,xdefault"`,
    export subject: string `json:"Subject" xml:"Subject,xdefault"`,
    export scopes: [string] `json:"Scopes" xml:"Scopes,xdefault"`,
    export token_url: string `json:"TokenURL" xml:"TokenURL,xdefault"`,
    export expires: time::Duration `json:"Expires" xml:"Expires,xdefault"`,
    export audience: string `json:"Audience" xml:"Audience,xdefault"`,
    export private_claims: {string: any} `json:"PrivateClaims" xml:"PrivateClaims,xdefault"`,
    export use_id_token: boolean `json:"UseIDToken" xml:"UseIDToken,xdefault"`,
}

// TokenSource returns a JWT TokenSource using the configuration
// in c and the HTTP client from the provided context.
export function (c: &Config).token_source(ctx: context::Context) -> oauth2::TokenSource {
    return oauth2::reuse_token_source(nil, JwtSource { ctx: ctx, conf: c })
}

// Client returns an HTTP client wrapping the context's
// HTTP transport and adding Authorization headers with tokens
// obtained from c.
//
// The returned client and its Transport should not be modified.
export function (c: &Config).client(ctx: context::Context) -> &http::Client {
    return oauth2::new_client(ctx, c.token_source(ctx))
}

// jwtSource is a source that always does a signed JWT request for a token.
// It should typically be wrapped with a reuseTokenSource.
struct JwtSource {
    ctx: context::Context,
    conf: &Config,
}

export function (js: JwtSource).token() -> (&oauth2::Token, Error) {
    let (pk, mutable err) = internal::parse_key(js.conf.private_key)
    if err != nil {
        return (nil, err)
    }
    let hc = oauth2::new_client(js.ctx, nil)
    let mutable claim_set = &jws::ClaimSet { iss: js.conf.email, scope: strings::join(js.conf.scopes, " "), aud: js.conf.token_url, private_claims: js.conf.private_claims }
    {
        let subject = js.conf.subject
        if subject != "" {
            claim_set.sub = subject
            claim_set.prn = subject
        }
    }
    {
        let t = js.conf.expires
        if t > 0 {
            claim_set.exp = time::now().add(t).unix()
        }
    }
    {
        let aud = js.conf.audience
        if aud != "" {
            claim_set.aud = aud
        }
    }
    let mutable h = *default_header
    h.key_id = js.conf.private_key_id
    let (payload, _tmp) = jws::encode(&h, claim_set, pk)
    err = _tmp
    if err != nil {
        return (nil, err)
    }
    let v = url::Values::new()
    v.set("grant_type", default_grant_type)
    v.set("assertion", payload)
    let (resp, _tmp_1) = hc.post_form(js.conf.token_url, v)
    err = _tmp_1
    if err != nil {
        return (nil, fmt::errorf("oauth2: cannot fetch token: %v", err))
    }
    defer resp.body.close()
    let (body, _tmp_2) = io::read_all(io::limit_reader(resp.body, 1 << 20))
    err = _tmp_2
    if err != nil {
        return (nil, fmt::errorf("oauth2: cannot fetch token: %v", err))
    }
    {
        let c = resp.status_code
        if (c < 200) or (c > 299) {
            return (nil, &oauth2::RetrieveError { response: resp, body: body })
        }
    }
    let token_res: struct { export oauth2::Token, export id_token: string `json:"id_token" xml:"IDToken,xdefault"` } = struct { export oauth2::Token, export id_token: string `json:"id_token" xml:"IDToken,xdefault"` } {}
    {
        let mutable err_1 = json::unmarshal(body, &token_res)
        if err_1 != nil {
            return (nil, fmt::errorf("oauth2: cannot fetch token: %v", err_1))
        }
    }
    let mutable token = &oauth2::Token { access_token: token_res.access_token, token_type: token_res.token_type }
    let raw = ({string: any})::new()
    json::unmarshal(body, &raw)
    token = token.with_extra(raw)
    {
        let secs = token_res.expires_in
        if secs > 0 {
            token.expiry = time::now().add((secs as time::Duration) * time::SECOND)
        }
    }
    {
        let v_1 = token_res.id_token
        if v_1 != "" {
            let (mutable claim_set_1, mutable err_2) = jws::decode(v_1)
            if err_2 != nil {
                return (nil, fmt::errorf("oauth2: error decoding JWT token: %v", err_2))
            }
            token.expiry = time::unix(claim_set_1.exp, 0)
        }
    }
    if js.conf.use_id_token {
        if token_res.id_token == "" {
            return (nil, fmt::errorf("oauth2: response doesn't have JWT token"))
        }
        token.access_token = token_res.id_token
    }
    return (token, nil)
}
