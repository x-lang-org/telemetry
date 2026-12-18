// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module oauth2

import errors
import log
import net.http
import sync

// Transport is an [http.RoundTripper] that makes OAuth 2.0 HTTP requests,
// wrapping a base [http.RoundTripper] and adding an Authorization header
// with a token from the supplied [TokenSource].
//
// Transport is a low-level mechanism. Most code will use the
// higher-level [Config.Client] method instead.
export struct Transport {
    export source: TokenSource `json:"Source" xml:"Source,xdefault"`,
    export base_field: http::RoundTripper `json:"Base" xml:"Base,xdefault"`,
}

// RoundTrip authorizes and authenticates the request with an
// access token from Transport's Source.
export function (t: &Transport).round_trip(req: &http::Request) -> (&http::Response, Error) {
    let mutable req_body_closed = false
    if req.body != nil {
        defer function() {
            if not req_body_closed {
                req.body.close()
            }
        }()
    }
    if t.source == nil {
        return (nil, errors::new("oauth2: Transport's Source is nil"))
    }
    let (token, err) = t.source.token()
    if err != nil {
        return (nil, err)
    }
    let req2 = req.clone(req.context())
    token.set_auth_header(req2)
    req_body_closed = true
    return t.base().round_trip(req2)
}

let mutable cancel_once: sync::Once

// CancelRequest does nothing. It used to be a legacy cancellation mechanism
// but now only logs on first use to warn that it's deprecated.
//
// Deprecated: use contexts for cancellation instead.
export function (t: &Transport).cancel_request(req: &http::Request) {
    cancel_once.do(function() {
        log::printf("deprecated: golang.org/x/oauth2: Transport.CancelRequest no longer does anything; use contexts")
    })
}

function (t: &Transport).base() -> http::RoundTripper {
    if t.base_field != nil {
        return t.base_field
    }
    return http::default_transport
}
