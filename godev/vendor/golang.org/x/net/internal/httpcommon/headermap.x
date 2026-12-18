// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module httpcommon

import net.textproto
import sync

let mutable common_build_once: sync::Once
let mutable common_lower_header: {string: string}
let mutable common_canon_header: {string: string}

function build_common_header_maps_once() {
    common_build_once.do(build_common_header_maps)
}

function build_common_header_maps() {
    let common = ([string]) { "accept", "accept-charset", "accept-encoding", "accept-language", "accept-ranges", "age", "access-control-allow-credentials", "access-control-allow-headers", "access-control-allow-methods", "access-control-allow-origin", "access-control-expose-headers", "access-control-max-age", "access-control-request-headers", "access-control-request-method", "allow", "authorization", "cache-control", "content-disposition", "content-encoding", "content-language", "content-length", "content-location", "content-range", "content-type", "cookie", "date", "etag", "expect", "expires", "from", "host", "if-match", "if-modified-since", "if-none-match", "if-unmodified-since", "last-modified", "link", "location", "max-forwards", "origin", "proxy-authenticate", "proxy-authorization", "range", "referer", "refresh", "retry-after", "server", "set-cookie", "strict-transport-security", "trailer", "transfer-encoding", "user-agent", "vary", "via", "www-authenticate", "x-forwarded-for", "x-forwarded-proto" }
    common_lower_header = ({string: string})::with_capacity(common.length())
    common_canon_header = ({string: string})::with_capacity(common.length())
    for v in common {
        let chk = textproto::canonical_mime_header_key(v)
        common_lower_header[chk] = v
        common_canon_header[v] = chk
    }
}

// LowerHeader returns the lowercase form of a header name,
// used on the wire for HTTP/2 and HTTP/3 requests.
export function lower_header(v: string) -> (string, boolean) {
    build_common_header_maps_once()
    {
        let (s, ok) = common_lower_header[v]
        if ok {
            return (s, true)
        }
    }
    return ascii_to_lower(v)
}

// CanonicalHeader canonicalizes a header name. (For example, "host" becomes "Host".)
export function canonical_header(v: string) -> string {
    build_common_header_maps_once()
    {
        let (s, ok) = common_canon_header[v]
        if ok {
            return s
        }
    }
    return textproto::canonical_mime_header_key(v)
}

// CachedCanonicalHeader returns the canonical form of a well-known header name.
export function cached_canonical_header(v: string) -> (string, boolean) {
    build_common_header_maps_once()
    let (s, ok) = common_canon_header[v]
    return (s, ok)
}
