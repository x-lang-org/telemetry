// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module gensupport

import net.url
import "google.golang.org/api/googleapi"

// URLParams is a simplified replacement for url.Values
// that safely builds up URL parameters for encoding.
export type URLParams = {string: [string]}

// Get returns the first value for the given key, or "".
export function (u: URLParams).get(key: string) -> string {
    let vs = u[key]
    if vs.length() == 0 {
        return ""
    }
    return vs[0]
}

// Set sets the key to value.
// It replaces any existing values.
export function (mutable u: URLParams).set(key: string, value: string) {
    u[key] = ([string]) { value }
}

// SetMulti sets the key to an array of values.
// It replaces any existing values.
// Note that values must not be modified after calling SetMulti
// so the caller is responsible for making a copy if necessary.
export function (mutable u: URLParams).set_multi(key: string, values: [string]) {
    u[key] = values
}

// Encode encodes the values into “URL encoded” form
// ("bar=baz&foo=quux") sorted by key.
export function (u: URLParams).encode() -> string {
    return (u as url::Values).encode()
}

// SetOptions sets the URL params and any additional `CallOption` or
// `MultiCallOption` passed in.
export function set_options(u: URLParams, opts: [googleapi::CallOption]...) {
    for o in opts {
        let (m, ok) = try_as<googleapi::MultiCallOption>(o)
        if ok {
            u.set_multi(m.get_multi())
            continue
        }
        u.set(o.get())
    }
}
