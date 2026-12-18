// Copyright 2018, OpenCensus Authors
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

module ochttp

import context
import net.http
import "go.opencensus.io/tag"

// SetRoute sets the http_server_route tag to the given value.
// It's useful when an HTTP framework does not support the http.Handler interface
// and using WithRouteTag is not an option, but provides a way to hook into the request flow.
export function set_route(ctx: context::Context, route: string) {
    {
        let (mutable a, ok) = try_as<&AddedTags>(ctx.value(AddedTagsKey {}))
        if ok {
            a.t = a.t.appending(tag::upsert(key_server_route, route))
        }
    }
}

// WithRouteTag returns an http.Handler that records stats with the
// http_server_route tag set to the given value.
export function with_route_tag(handler: http::Handler, route: string) -> http::Handler {
    return (function(w: http::ResponseWriter, mutable r: &http::Request) -> [tag::Mutator] {
        let add_route = ([tag::Mutator]) { tag::upsert(key_server_route, route) }
        let (ctx, _) = tag::new(r.context(), add_route...)
        r = r.with_context(ctx)
        handler.serve_http(w, r)
        return add_route
    } as TaggedHandlerFunc)
}

// taggedHandlerFunc is a http.Handler that returns tags describing the
// processing of the request. These tags will be recorded along with the
// measures in this package at the end of the request.
type TaggedHandlerFunc = (w: http::ResponseWriter, r: &http::Request) -> [tag::Mutator]

export function (h: TaggedHandlerFunc).serve_http(w: http::ResponseWriter, r: &http::Request) {
    let tags = h(w, r)
    {
        let (mutable a, ok) = try_as<&AddedTags>(r.context().value(AddedTagsKey {}))
        if ok {
            a.t = a.t.extend(tags)
        }
    }
}

struct AddedTagsKey {
}

struct AddedTags {
    t: [tag::Mutator],
}
