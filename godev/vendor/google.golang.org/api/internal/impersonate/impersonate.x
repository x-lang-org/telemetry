// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Package impersonate is used to impersonate Google Credentials.

module impersonate

import bytes
import context
import encoding.json
import fmt
import io
import net.http
import time
import "golang.org/x/oauth2"

// Config for generating impersonated credentials.
export struct Config {
    export target: string `json:"Target" xml:"Target,xdefault"`,
    export scopes: [string] `json:"Scopes" xml:"Scopes,xdefault"`,
    export delegates: [string] `json:"Delegates" xml:"Delegates,xdefault"`,
}

// TokenSource returns an impersonated TokenSource configured with the provided
// config using ts as the base credential provider for making requests.
export function token_source(ctx: context::Context, ts: oauth2::TokenSource, config: &Config) -> (oauth2::TokenSource, Error) {
    if config.scopes.length() == 0 {
        return (nil, fmt::errorf("impersonate: scopes must be provided"))
    }
    let mutable its = ImpersonatedTokenSource { ctx: ctx, ts: ts, name: format_iam_service_account_name(config.target), lifetime: "3600s" }
    its.delegates = ([string])::with_length(config.delegates.length())
    for (i, v) in config.delegates {
        its.delegates[i] = format_iam_service_account_name(v)
    }
    its.scopes = ([string])::with_length(config.scopes.length())
    its.scopes.copy_from(config.scopes)
    return (oauth2::reuse_token_source(nil, its), nil)
}

function format_iam_service_account_name(name: string) -> string {
    return fmt::sprintf("projects/-/serviceAccounts/%s", name)
}

struct GenerateAccessTokenReq {
    export delegates: [string] `json:"delegates,omitempty" xml:"Delegates,xdefault"`,
    export lifetime: string `json:"lifetime,omitempty" xml:"Lifetime,xdefault"`,
    export scope: [string] `json:"scope,omitempty" xml:"Scope,xdefault"`,
}

struct GenerateAccessTokenResp {
    export access_token: string `json:"accessToken" xml:"AccessToken,xdefault"`,
    export expire_time: string `json:"expireTime" xml:"ExpireTime,xdefault"`,
}

struct ImpersonatedTokenSource {
    ctx: context::Context,
    ts: oauth2::TokenSource,
    name: string,
    lifetime: string,
    scopes: [string],
    delegates: [string],
}

// Token returns an impersonated Token.
export function (i: ImpersonatedTokenSource).token() -> (&oauth2::Token, Error) {
    let hc = oauth2::new_client(i.ctx, i.ts)
    let req_body = GenerateAccessTokenReq { delegates: i.delegates, lifetime: i.lifetime, scope: i.scopes }
    let (b, mutable err) = json::marshal(req_body)
    if err != nil {
        return (nil, fmt::errorf("impersonate: unable to marshal request: %v", err))
    }
    let url = fmt::sprintf("https://iamcredentials.googleapis.com/v1/%s:generateAccessToken", i.name)
    let (mutable req, _tmp) = http::new_request("POST", url, bytes::new_reader(b))
    err = _tmp
    if err != nil {
        return (nil, fmt::errorf("impersonate: unable to create request: %v", err))
    }
    req = req.with_context(i.ctx)
    req.header.set("Content-Type", "application/json")
    let (resp, _tmp_1) = hc.do(req)
    err = _tmp_1
    if err != nil {
        return (nil, fmt::errorf("impersonate: unable to generate access token: %v", err))
    }
    defer resp.body.close()
    let (body, _tmp_2) = io::read_all(io::limit_reader(resp.body, 1 << 20))
    err = _tmp_2
    if err != nil {
        return (nil, fmt::errorf("impersonate: unable to read body: %v", err))
    }
    {
        let c = resp.status_code
        if (c < 200) or (c > 299) {
            return (nil, fmt::errorf("impersonate: status code %d: %s", c, body))
        }
    }
    let access_token_resp: GenerateAccessTokenResp = GenerateAccessTokenResp {}
    {
        let mutable err_1 = json::unmarshal(body, &access_token_resp)
        if err_1 != nil {
            return (nil, fmt::errorf("impersonate: unable to parse response: %v", err_1))
        }
    }
    let (expiry, _tmp_3) = time::parse(time::RFC3339, access_token_resp.expire_time)
    err = _tmp_3
    if err != nil {
        return (nil, fmt::errorf("impersonate: unable to parse expiry: %v", err))
    }
    return (&oauth2::Token { access_token: access_token_resp.access_token, expiry: expiry }, nil)
}
