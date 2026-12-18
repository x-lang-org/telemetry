// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module google

import crypto.rsa
import fmt
import strings
import time
import "golang.org/x/oauth2"
import "golang.org/x/oauth2/internal"
import "golang.org/x/oauth2/jws"

// JWTAccessTokenSourceFromJSON uses a Google Developers service account JSON
// key file to read the credentials that authorize and authenticate the
// requests, and returns a TokenSource that does not use any OAuth2 flow but
// instead creates a JWT and sends that as the access token.
// The audience is typically a URL that specifies the scope of the credentials.
//
// Note that this is not a standard OAuth flow, but rather an
// optimization supported by a few Google services.
// Unless you know otherwise, you should use JWTConfigFromJSON instead.
export function jwt_access_token_source_from_json(json_key: [byte], audience: string) -> (oauth2::TokenSource, Error) {
    return new_jwt_source(json_key, audience, nil)
}

// JWTAccessTokenSourceWithScope uses a Google Developers service account JSON
// key file to read the credentials that authorize and authenticate the
// requests, and returns a TokenSource that does not use any OAuth2 flow but
// instead creates a JWT and sends that as the access token.
// The scope is typically a list of URLs that specifies the scope of the
// credentials.
//
// Note that this is not a standard OAuth flow, but rather an
// optimization supported by a few Google services.
// Unless you know otherwise, you should use JWTConfigFromJSON instead.
export function jwt_access_token_source_with_scope(json_key: [byte], scope: [string]...) -> (oauth2::TokenSource, Error) {
    return new_jwt_source(json_key, "", scope)
}

function new_jwt_source(json_key: [byte], audience: string, scopes: [string]) -> (oauth2::TokenSource, Error) {
    if (scopes.length() == 0) and (audience == "") {
        return (nil, fmt::errorf("google: missing scope/audience for JWT access token"))
    }
    let (cfg, mutable err) = jwt_config_from_json(json_key)
    if err != nil {
        return (nil, fmt::errorf("google: could not parse JSON key: %v", err))
    }
    let (pk, _tmp) = internal::parse_key(cfg.private_key)
    err = _tmp
    if err != nil {
        return (nil, fmt::errorf("google: could not parse key: %v", err))
    }
    let ts = &JwtAccessTokenSource { email: cfg.email, audience: audience, scopes: scopes, pk: pk, pk_id: cfg.private_key_id }
    let (tok, _tmp_1) = ts.token()
    err = _tmp_1
    if err != nil {
        return (nil, err)
    }
    let rts = new_err_wrapping_token_source(oauth2::reuse_token_source(tok, ts))
    return (rts, nil)
}

struct JwtAccessTokenSource {
    email: string,
    audience: string,
    scopes: [string],
    pk: &rsa::PrivateKey,
    pk_id: string,
}

export function (ts: &JwtAccessTokenSource).token() -> (&oauth2::Token, Error) {
    let iat = time::now()
    let exp = iat.add(time::HOUR)
    let scope = strings::join(ts.scopes, " ")
    let cs = &jws::ClaimSet { iss: ts.email, sub: ts.email, aud: ts.audience, scope: scope, iat: iat.unix(), exp: exp.unix() }
    let hdr = &jws::Header { algorithm: "RS256", typ: "JWT", key_id: (ts.pk_id as string) }
    let (msg, err) = jws::encode(hdr, cs, ts.pk)
    if err != nil {
        return (nil, fmt::errorf("google: could not encode JWT: %v", err))
    }
    return (&oauth2::Token { access_token: msg, token_type: "Bearer", expiry: exp }, nil)
}
