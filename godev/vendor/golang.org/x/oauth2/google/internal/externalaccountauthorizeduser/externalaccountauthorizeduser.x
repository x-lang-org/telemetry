// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module externalaccountauthorizeduser

import context
import errors
import time
import "golang.org/x/oauth2"
import "golang.org/x/oauth2/google/internal/stsexchange"

// now aliases time.Now for testing.
let now = function() -> time::Time {
    return time::now().utc()
}

let token_valid = function(token: oauth2::Token) -> boolean {
    return token.valid()
}

export struct Config {
    export audience: string `json:"Audience" xml:"Audience,xdefault"`,
    export refresh_token: string `json:"RefreshToken" xml:"RefreshToken,xdefault"`,
    export token_url: string `json:"TokenURL" xml:"TokenURL,xdefault"`,
    export token_info_url: string `json:"TokenInfoURL" xml:"TokenInfoURL,xdefault"`,
    export client_id: string `json:"ClientID" xml:"ClientID,xdefault"`,
    export client_secret: string `json:"ClientSecret" xml:"ClientSecret,xdefault"`,
    export token: string `json:"Token" xml:"Token,xdefault"`,
    export expiry: time::Time `json:"Expiry" xml:"Expiry,xdefault"`,
    export revoke_url: string `json:"RevokeURL" xml:"RevokeURL,xdefault"`,
    export quota_project_id: string `json:"QuotaProjectID" xml:"QuotaProjectID,xdefault"`,
    export scopes: [string] `json:"Scopes" xml:"Scopes,xdefault"`,
}

function (c: &Config).can_refresh() -> boolean {
    return (c.client_id != "") and (c.client_secret != "") and (c.refresh_token != "") and (c.token_url != "")
}

export function (c: &Config).token_source(ctx: context::Context) -> (oauth2::TokenSource, Error) {
    let mutable token: oauth2::Token = oauth2::Token {}
    if (c.token != "") and not c.expiry.is_zero() {
        token = oauth2::Token { access_token: c.token, expiry: c.expiry, token_type: "Bearer" }
    }
    if not token_valid(token) and not c.can_refresh() {
        return (nil, errors::new("oauth2/google: Token should be created with fields to make it valid (`token` and `expiry`), or fields to allow it to refresh (`refresh_token`, `token_url`, `client_id`, `client_secret`)."))
    }
    let ts = TokenSource { ctx: ctx, conf: c }
    return (oauth2::reuse_token_source(&token, ts), nil)
}

struct TokenSource {
    ctx: context::Context,
    conf: &Config,
}

export function (ts: TokenSource).token() -> (&oauth2::Token, Error) {
    let mutable conf = ts.conf
    if not conf.can_refresh() {
        return (nil, errors::new("oauth2/google: The credentials do not contain the necessary fields need to refresh the access token. You must specify refresh_token, token_url, client_id, and client_secret."))
    }
    let client_auth = stsexchange::ClientAuthentication { auth_style: oauth2::AUTH_STYLE_IN_HEADER, client_id: conf.client_id, client_secret: conf.client_secret }
    let (sts_response, err) = stsexchange::refresh_access_token(ts.ctx, conf.token_url, conf.refresh_token, client_auth, nil)
    if err != nil {
        return (nil, err)
    }
    if sts_response.expires_in < 0 {
        return (nil, errors::new("oauth2/google: got invalid expiry from security token service"))
    }
    if sts_response.refresh_token != "" {
        conf.refresh_token = sts_response.refresh_token
    }
    let token = &oauth2::Token { access_token: sts_response.access_token, expiry: now().add((sts_response.expires_in as time::Duration) * time::SECOND), token_type: "Bearer" }
    return (token, nil)
}
