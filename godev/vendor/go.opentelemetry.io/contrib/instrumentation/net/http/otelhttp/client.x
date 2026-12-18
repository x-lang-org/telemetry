// Copyright The OpenTelemetry Authors
//
// Licensed under the Apache License, Version 2.0 (the "License");
// you may not use this file except in compliance with the License.
// You may obtain a copy of the License at
//
//     http://www.apache.org/licenses/LICENSE-2.0
//
// Unless required by applicable law or agreed to in writing, software
// distributed under the License is distributed on an "AS IS" BASIS,
// WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
// See the License for the specific language governing permissions and
// limitations under the License.

module otelhttp

import context
import io
import net.http
import net.url
import strings

// DefaultClient is the default Client and is used by Get, Head, Post and PostForm.
// Please be careful of intitialization order - for example, if you change
// the global propagator, the DefaultClient might still be using the old one.
export let default_client = &http::Client { transport: new_transport(http::default_transport) }

// Get is a convenient replacement for http.Get that adds a span around the request.
export function get(ctx: context::Context, target_url: string) -> (&http::Response, Error) {
    let mutable err: Error = nil
    _ = err
    let (req, _tmp) = http::new_request_with_context(ctx, "GET", target_url, nil)
    err = _tmp
    if err != nil {
        return (nil, err)
    }
    return default_client.do(req)
}

// Head is a convenient replacement for http.Head that adds a span around the request.
export function head(ctx: context::Context, target_url: string) -> (&http::Response, Error) {
    let mutable err: Error = nil
    _ = err
    let (req, _tmp) = http::new_request_with_context(ctx, "HEAD", target_url, nil)
    err = _tmp
    if err != nil {
        return (nil, err)
    }
    return default_client.do(req)
}

// Post is a convenient replacement for http.Post that adds a span around the request.
export function post(ctx: context::Context, target_url: string, content_type: string, body: io::Reader) -> (&http::Response, Error) {
    let mutable err: Error = nil
    _ = err
    let (req, _tmp) = http::new_request_with_context(ctx, "POST", target_url, body)
    err = _tmp
    if err != nil {
        return (nil, err)
    }
    req.header.set("Content-Type", content_type)
    return default_client.do(req)
}

// PostForm is a convenient replacement for http.PostForm that adds a span around the request.
export function post_form(ctx: context::Context, target_url: string, data: url::Values) -> (&http::Response, Error) {
    return post(ctx, target_url, "application/x-www-form-urlencoded", strings::new_reader(data.encode()))
}
