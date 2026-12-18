// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module internal

import context
import net.http

// HTTPClient is the context key to use with [context.WithValue]
// to associate an [*http.Client] value with a context.
export let mutable http_client: ContextKey

// ContextKey is just an empty struct. It exists so HTTPClient can be
// an immutable public variable with a unique type. It's immutable
// because nobody else can create a ContextKey, being unexported.
export struct ContextKey {
}

export function context_client(ctx: context::Context) -> &http::Client {
    if ctx != nil {
        {
            let (hc, ok) = try_as<&http::Client>(ctx.value(http_client))
            if ok {
                return hc
            }
        }
    }
    return http::default_client
}
