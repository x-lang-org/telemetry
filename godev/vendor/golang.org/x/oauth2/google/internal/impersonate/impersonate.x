// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module impersonate

import bytes
import context
import encoding.json
import fmt
import io
import net.http
import time
import "golang.org/x/oauth2"

// generateAccesstokenReq is used for service account impersonation
struct GenerateAccessTokenReq {
    export delegates: [string] `json:"delegates,omitempty" xml:"Delegates,xdefault"`,
    export lifetime: string `json:"lifetime,omitempty" xml:"Lifetime,xdefault"`,
    export scope: [string] `json:"scope,omitempty" xml:"Scope,xdefault"`,
}

struct ImpersonateTokenResponse {
    export access_token: string `json:"accessToken" xml:"AccessToken,xdefault"`,
    export expire_time: string `json:"expireTime" xml:"ExpireTime,xdefault"`,
}

// ImpersonateTokenSource uses a source credential, stored in Ts, to request an access token to the provided URL.
// Scopes can be defined when the access token is requested.
export struct ImpersonateTokenSource {
    export ctx: context::Context `json:"Ctx" xml:"Ctx,xdefault"`,
    export ts: oauth2::TokenSource `json:"Ts" xml:"Ts,xdefault"`,
    export url: string `json:"URL" xml:"URL,xdefault"`,
    export scopes: [string] `json:"Scopes" xml:"Scopes,xdefault"`,
    export delegates: [string] `json:"Delegates" xml:"Delegates,xdefault"`,
    export token_lifetime_seconds: integer `json:"TokenLifetimeSeconds" xml:"TokenLifetimeSeconds,xdefault"`,
}

// Token performs the exchange to get a temporary service account token to allow access to GCP.
export function (its: ImpersonateTokenSource).token() -> (&oauth2::Token, Error) {
    let mutable lifetime_string = "3600s"
    if its.token_lifetime_seconds != 0 {
        lifetime_string = fmt::sprintf("%ds", its.token_lifetime_seconds)
    }
    let req_body = GenerateAccessTokenReq { lifetime: lifetime_string, scope: its.scopes, delegates: its.delegates }
    let (b, mutable err) = json::marshal(req_body)
    if err != nil {
        return (nil, fmt::errorf("oauth2/google: unable to marshal request: %v", err))
    }
    let client = oauth2::new_client(its.ctx, its.ts)
    let (mutable req, _tmp) = http::new_request("POST", its.url, bytes::new_reader(b))
    err = _tmp
    if err != nil {
        return (nil, fmt::errorf("oauth2/google: unable to create impersonation request: %v", err))
    }
    req = req.with_context(its.ctx)
    req.header.set("Content-Type", "application/json")
    let (resp, _tmp_1) = client.do(req)
    err = _tmp_1
    if err != nil {
        return (nil, fmt::errorf("oauth2/google: unable to generate access token: %v", err))
    }
    defer resp.body.close()
    let (body, _tmp_2) = io::read_all(io::limit_reader(resp.body, 1 << 20))
    err = _tmp_2
    if err != nil {
        return (nil, fmt::errorf("oauth2/google: unable to read body: %v", err))
    }
    {
        let c = resp.status_code
        if (c < 200) or (c > 299) {
            return (nil, fmt::errorf("oauth2/google: status code %d: %s", c, body))
        }
    }
    let access_token_resp: ImpersonateTokenResponse = ImpersonateTokenResponse {}
    {
        let mutable err_1 = json::unmarshal(body, &access_token_resp)
        if err_1 != nil {
            return (nil, fmt::errorf("oauth2/google: unable to parse response: %v", err_1))
        }
    }
    let (expiry, _tmp_3) = time::parse(time::RFC3339, access_token_resp.expire_time)
    err = _tmp_3
    if err != nil {
        return (nil, fmt::errorf("oauth2/google: unable to parse expiry: %v", err))
    }
    return (&oauth2::Token { access_token: access_token_resp.access_token, expiry: expiry, token_type: "Bearer" }, nil)
}
