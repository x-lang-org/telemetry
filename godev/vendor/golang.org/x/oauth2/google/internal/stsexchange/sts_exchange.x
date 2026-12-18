// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module stsexchange

import context
import encoding.json
import fmt
import io
import net.http
import net.url
import strconv
import strings
import "golang.org/x/oauth2"

function default_header() -> http::Header {
    let header = http::Header::new()
    header.add("Content-Type", "application/x-www-form-urlencoded")
    return header
}

// ExchangeToken performs an oauth2 token exchange with the provided endpoint.
// The first 4 fields are all mandatory.  headers can be used to pass additional
// headers beyond the bare minimum required by the token exchange.  options can
// be used to pass additional JSON-structured options to the remote server.
export function exchange_token(ctx: context::Context, endpoint: string, request: &TokenExchangeRequest, authentication: ClientAuthentication, headers: http::Header, options: {string: any}) -> (&Response, Error) {
    let data = url::Values::new()
    data.set("audience", request.audience)
    data.set("grant_type", "urn:ietf:params:oauth:grant-type:token-exchange")
    data.set("requested_token_type", "urn:ietf:params:oauth:token-type:access_token")
    data.set("subject_token_type", request.subject_token_type)
    data.set("subject_token", request.subject_token)
    data.set("scope", strings::join(request.scope, " "))
    if options != nil {
        let (opts, err) = json::marshal(options)
        if err != nil {
            return (nil, fmt::errorf("oauth2/google: failed to marshal additional options: %v", err))
        }
        data.set("options", (opts as string))
    }
    return make_request(ctx, endpoint, data, authentication, headers)
}

export function refresh_access_token(ctx: context::Context, endpoint: string, refresh_token: string, authentication: ClientAuthentication, headers: http::Header) -> (&Response, Error) {
    let data = url::Values::new()
    data.set("grant_type", "refresh_token")
    data.set("refresh_token", refresh_token)
    return make_request(ctx, endpoint, data, authentication, headers)
}

function make_request(ctx: context::Context, endpoint: string, data: url::Values, authentication: ClientAuthentication, mutable headers: http::Header) -> (&Response, Error) {
    if headers == nil {
        headers = default_header()
    }
    let client = oauth2::new_client(ctx, nil)
    authentication.inject_authentication(data, headers)
    let encoded_data = data.encode()
    let (mutable req, mutable err) = http::new_request("POST", endpoint, strings::new_reader(encoded_data))
    if err != nil {
        return (nil, fmt::errorf("oauth2/google: failed to properly build http request: %v", err))
    }
    req = req.with_context(ctx)
    for (key, list) in headers {
        for val in list {
            req.header.add(key, val)
        }
    }
    req.header.add("Content-Length", strconv::itoa(encoded_data.length()))
    let (resp, _tmp) = client.do(req)
    err = _tmp
    if err != nil {
        return (nil, fmt::errorf("oauth2/google: invalid response from Secure Token Server: %v", err))
    }
    defer resp.body.close()
    let (body, _tmp_1) = io::read_all(io::limit_reader(resp.body, 1 << 20))
    err = _tmp_1
    if err != nil {
        return (nil, err)
    }
    {
        let c = resp.status_code
        if (c < 200) or (c > 299) {
            return (nil, fmt::errorf("oauth2/google: status code %d: %s", c, body))
        }
    }
    let sts_resp: Response = Response {}
    err = json::unmarshal(body, &sts_resp)
    if err != nil {
        return (nil, fmt::errorf("oauth2/google: failed to unmarshal response body from Secure Token Server: %v", err))
    }
    return (&sts_resp, nil)
}

// TokenExchangeRequest contains fields necessary to make an oauth2 token exchange.
export struct TokenExchangeRequest {
    export acting_party: struct { export actor_token: string `json:"ActorToken" xml:"ActorToken,xdefault"`, export actor_token_type: string `json:"ActorTokenType" xml:"ActorTokenType,xdefault"` } `json:"ActingParty" xml:"ActingParty,xdefault"`,
    export grant_type: string `json:"GrantType" xml:"GrantType,xdefault"`,
    export resource: string `json:"Resource" xml:"Resource,xdefault"`,
    export audience: string `json:"Audience" xml:"Audience,xdefault"`,
    export scope: [string] `json:"Scope" xml:"Scope,xdefault"`,
    export requested_token_type: string `json:"RequestedTokenType" xml:"RequestedTokenType,xdefault"`,
    export subject_token: string `json:"SubjectToken" xml:"SubjectToken,xdefault"`,
    export subject_token_type: string `json:"SubjectTokenType" xml:"SubjectTokenType,xdefault"`,
}

// Response is used to decode the remote server response during an oauth2 token exchange.
export struct Response {
    export access_token: string `json:"access_token" xml:"AccessToken,xdefault"`,
    export issued_token_type: string `json:"issued_token_type" xml:"IssuedTokenType,xdefault"`,
    export token_type: string `json:"token_type" xml:"TokenType,xdefault"`,
    export expires_in: integer `json:"expires_in" xml:"ExpiresIn,xdefault"`,
    export scope: string `json:"scope" xml:"Scope,xdefault"`,
    export refresh_token: string `json:"refresh_token" xml:"RefreshToken,xdefault"`,
}
