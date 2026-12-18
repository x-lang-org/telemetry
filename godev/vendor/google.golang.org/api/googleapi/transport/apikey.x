// Copyright 2012 Google LLC. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Package transport contains HTTP transports used to make
// authenticated API requests.
//
// This package is DEPRECATED. Users should instead use,
//
//	service, err := NewService(..., option.WithAPIKey(...))

module transport

import errors
import net.http

// APIKey is an HTTP Transport which wraps an underlying transport and
// appends an API Key "key" parameter to the URL of outgoing requests.
//
// Deprecated: please use NewService(..., option.WithAPIKey(...)) instead.
export struct APIKey {
    export key: string `json:"Key" xml:"Key,xdefault"`,
    export transport: http::RoundTripper `json:"Transport" xml:"Transport,xdefault"`,
}

export function (t: &APIKey).round_trip(req: &http::Request) -> (&http::Response, Error) {
    let mutable rt = t.transport
    if rt == nil {
        rt = http::default_transport
        if rt == nil {
            return (nil, errors::new("googleapi/transport: no Transport specified or available"))
        }
    }
    let mutable new_req = *req
    let args = new_req.url.query()
    args.set("key", t.key)
    new_req.url.raw_query = args.encode()
    return rt.round_trip(&new_req)
}
