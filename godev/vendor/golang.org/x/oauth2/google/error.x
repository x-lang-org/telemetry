// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module google

import errors
import "golang.org/x/oauth2"

// AuthenticationError indicates there was an error in the authentication flow.
//
// Use (*AuthenticationError).Temporary to check if the error can be retried.
export struct AuthenticationError {
    err: &oauth2::RetrieveError,
}

function new_authentication_error(err: Error) -> Error {
    let re = &oauth2::RetrieveError {}
    if not errors::as(err, &re) {
        return err
    }
    return &AuthenticationError { err: re }
}

// Temporary indicates that the network error has one of the following status codes and may be retried: 500, 503, 408, or 429.
export function (e: &AuthenticationError).temporary() -> boolean {
    if e.err.response == nil {
        return false
    }
    let sc = e.err.response.status_code
    return (sc == 500) or (sc == 503) or (sc == 408) or (sc == 429)
}

export function (e: &AuthenticationError).error() -> string {
    return e.err.error()
}

export function (e: &AuthenticationError).unwrap() -> Error {
    return e.err
}

struct ErrWrappingTokenSource {
    src: oauth2::TokenSource,
}

function new_err_wrapping_token_source(ts: oauth2::TokenSource) -> oauth2::TokenSource {
    return &ErrWrappingTokenSource { src: ts }
}

// Token returns the current token if it's still valid, else will
// refresh the current token (using r.Context for HTTP client
// information) and return the new one.
export function (s: &ErrWrappingTokenSource).token() -> (&oauth2::Token, Error) {
    let (t, err) = s.src.token()
    if err != nil {
        return (nil, new_authentication_error(err))
    }
    return (t, nil)
}
