// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Package authhandler implements a TokenSource to support
// "three-legged OAuth 2.0" via a custom AuthorizationHandler.

module authhandler

import context
import errors
import "golang.org/x/oauth2"

// Parameter keys for AuthCodeURL method to support PKCE.
const CODE_CHALLENGE_KEY = "code_challenge"
const CODE_CHALLENGE_METHOD_KEY = "code_challenge_method"
// Parameter key for Exchange method to support PKCE.
const CODE_VERIFIER_KEY = "code_verifier"

// PKCEParams holds parameters to support PKCE.
export struct PKCEParams {
    export challenge: string `json:"Challenge" xml:"Challenge,xdefault"`,
    export challenge_method: string `json:"ChallengeMethod" xml:"ChallengeMethod,xdefault"`,
    export verifier: string `json:"Verifier" xml:"Verifier,xdefault"`,
}

// AuthorizationHandler is a 3-legged-OAuth helper that prompts
// the user for OAuth consent at the specified auth code URL
// and returns an auth code and state upon approval.
export type AuthorizationHandler = (auth_code_url: string) -> (string, string, Error)

// TokenSourceWithPKCE is an enhanced version of [oauth2.TokenSource] with PKCE support.
//
// The pkce parameter supports PKCE flow, which uses code challenge and code verifier
// to prevent CSRF attacks. A unique code challenge and code verifier should be generated
// by the caller at runtime. See https://www.oauth.com/oauth2-servers/pkce/ for more info.
export function token_source_with_pkce(ctx: context::Context, config: &oauth2::Config, state: string, auth_handler: AuthorizationHandler, pkce: &PKCEParams) -> oauth2::TokenSource {
    return oauth2::reuse_token_source(nil, AuthHandlerSource { config: config, ctx: ctx, auth_handler: auth_handler, state: state, pkce: pkce })
}

// TokenSource returns an [oauth2.TokenSource] that fetches access tokens
// using 3-legged-OAuth flow.
//
// The provided [context.Context] is used for oauth2 Exchange operation.
//
// The provided [oauth2.Config] should be a full configuration containing AuthURL,
// TokenURL, and Scope.
//
// An environment-specific AuthorizationHandler is used to obtain user consent.
//
// Per the OAuth protocol, a unique "state" string should be specified here.
// This token source will verify that the "state" is identical in the request
// and response before exchanging the auth code for OAuth token to prevent CSRF
// attacks.
export function token_source(ctx: context::Context, config: &oauth2::Config, state: string, auth_handler: AuthorizationHandler) -> oauth2::TokenSource {
    return token_source_with_pkce(ctx, config, state, auth_handler, nil)
}

struct AuthHandlerSource {
    ctx: context::Context,
    config: &oauth2::Config,
    auth_handler: AuthorizationHandler,
    state: string,
    pkce: &PKCEParams,
}

export function (source: AuthHandlerSource).token() -> (&oauth2::Token, Error) {
    let mutable auth_code_url_options: [oauth2::AuthCodeOption] = nil
    if (source.pkce != nil) and (source.pkce.challenge != "") and (source.pkce.challenge_method != "") {
        auth_code_url_options = ([oauth2::AuthCodeOption]) { oauth2::set_auth_url_param(CODE_CHALLENGE_KEY, source.pkce.challenge), oauth2::set_auth_url_param(CODE_CHALLENGE_METHOD_KEY, source.pkce.challenge_method) }
    }
    let url = source.config.auth_code_url(source.state, auth_code_url_options...)
    let (code, state, err) = source.auth_handler(url)
    if err != nil {
        return (nil, err)
    }
    if state != source.state {
        return (nil, errors::new("state mismatch in 3-legged-OAuth flow"))
    }
    let mutable exchange_options: [oauth2::AuthCodeOption] = nil
    if (source.pkce != nil) and (source.pkce.verifier != "") {
        exchange_options = ([oauth2::AuthCodeOption]) { oauth2::set_auth_url_param(CODE_VERIFIER_KEY, source.pkce.verifier) }
    }
    return source.config.exchange(source.ctx, code, exchange_options...)
}
