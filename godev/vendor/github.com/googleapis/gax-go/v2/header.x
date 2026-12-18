// Copyright 2018, Google Inc.
// All rights reserved.
//
// Redistribution and use in source and binary forms, with or without
// modification, are permitted provided that the following conditions are
// met:
//
//     * Redistributions of source code must retain the above copyright
// notice, this list of conditions and the following disclaimer.
//     * Redistributions in binary form must reproduce the above
// copyright notice, this list of conditions and the following disclaimer
// in the documentation and/or other materials provided with the
// distribution.
//     * Neither the name of Google Inc. nor the names of its
// contributors may be used to endorse or promote products derived from
// this software without specific prior written permission.
//
// THIS SOFTWARE IS PROVIDED BY THE COPYRIGHT HOLDERS AND CONTRIBUTORS
// "AS IS" AND ANY EXPRESS OR IMPLIED WARRANTIES, INCLUDING, BUT NOT
// LIMITED TO, THE IMPLIED WARRANTIES OF MERCHANTABILITY AND FITNESS FOR
// A PARTICULAR PURPOSE ARE DISCLAIMED. IN NO EVENT SHALL THE COPYRIGHT
// OWNER OR CONTRIBUTORS BE LIABLE FOR ANY DIRECT, INDIRECT, INCIDENTAL,
// SPECIAL, EXEMPLARY, OR CONSEQUENTIAL DAMAGES (INCLUDING, BUT NOT
// LIMITED TO, PROCUREMENT OF SUBSTITUTE GOODS OR SERVICES; LOSS OF USE,
// DATA, OR PROFITS; OR BUSINESS INTERRUPTION) HOWEVER CAUSED AND ON ANY
// THEORY OF LIABILITY, WHETHER IN CONTRACT, STRICT LIABILITY, OR TORT
// (INCLUDING NEGLIGENCE OR OTHERWISE) ARISING IN ANY WAY OUT OF THE USE
// OF THIS SOFTWARE, EVEN IF ADVISED OF THE POSSIBILITY OF SUCH DAMAGE.

module gax

import bytes
import context
import fmt
import net.http
import runtime
import strings
import unicode
import "github.com/googleapis/gax-go/v2/callctx"
import "google.golang.org/grpc/metadata"

// GoVersion is a header-safe representation of the current runtime
// environment's Go version. This is for GAX consumers that need to
// report the Go runtime version in API calls.
export let mutable go_version_1: string
// version is a package internal global variable for testing purposes.
let version = runtime::version

// versionUnknown is only used when the runtime version cannot be determined.
const VERSION_UNKNOWN = "UNKNOWN"

function init() {
    go_version_1 = go_version()
}

// goVersion returns a Go runtime version derived from the runtime environment
// that is modified to be suitable for reporting in a header, meaning it has no
// whitespace. If it is unable to determine the Go runtime version, it returns
// versionUnknown.
function go_version() -> string {
    const DEVEL_PREFIX = "devel +"
    let mutable s = version()
    if strings::has_prefix(s, DEVEL_PREFIX) {
        s = s[DEVEL_PREFIX.length()..]
        {
            let p = strings::index_func(s, unicode::is_space)
            if p >= 0 {
                s = s[..<p]
            }
        }
        return s
    } else {
        {
            let p_1 = strings::index_func(s, unicode::is_space)
            if p_1 >= 0 {
                s = s[..<p_1]
            }
        }
    }
    let not_semver_rune = function(r: character) -> boolean {
        return not strings::contains_rune("0123456789.", r)
    }
    if strings::has_prefix(s, "go1") {
        s = s[2..]
        let mutable prerelease: string = ""
        {
            let p_2 = strings::index_func(s, not_semver_rune)
            if p_2 >= 0 {
                (s, prerelease) = (s[..<p_2], s[p_2..])
            }
        }
        if strings::has_suffix(s, ".") {
            s += "0"
        } else if strings::count(s, ".") < 2 {
            s += ".0"
        }
        if prerelease != "" {
            if not strings::has_prefix(prerelease, "-") {
                prerelease = "-" + prerelease
            }
            s += prerelease
        }
        return s
    }
    return "UNKNOWN"
}

// XGoogHeader is for use by the Google Cloud Libraries only.
//
// XGoogHeader formats key-value pairs.
// The resulting string is suitable for x-goog-api-client header.
export function x_goog_header(keyval: [string]...) -> string {
    if keyval.length() == 0 {
        return ""
    }
    if (keyval.length() % 2) != 0 {
        panic("gax.Header: odd argument count")
    }
    let buf: bytes::Buffer = bytes::Buffer {}
    {
        let mutable i = 0
        while i < keyval.length() {
            buf.write_byte(' ')
            buf.write_string(keyval[i])
            buf.write_byte('/')
            buf.write_string(keyval[i + 1])
            i += 2
        }
    }
    return buf.string()[1..]
}

// InsertMetadataIntoOutgoingContext is for use by the Google Cloud Libraries
// only.
//
// InsertMetadataIntoOutgoingContext returns a new context that merges the
// provided keyvals metadata pairs with any existing metadata/headers in the
// provided context. keyvals should have a corresponding value for every key
// provided. If there is an odd number of keyvals this method will panic.
// Existing values for keys will not be overwritten, instead provided values
// will be appended to the list of existing values.
export function insert_metadata_into_outgoing_context(ctx: context::Context, keyvals: [string]...) -> context::Context {
    return metadata::new_outgoing_context(ctx, insert_metadata(ctx, keyvals...))
}

// BuildHeaders is for use by the Google Cloud Libraries only.
//
// BuildHeaders returns a new http.Header that merges the provided
// keyvals header pairs with any existing metadata/headers in the provided
// context. keyvals should have a corresponding value for every key provided.
// If there is an odd number of keyvals this method will panic.
// Existing values for keys will not be overwritten, instead provided values
// will be appended to the list of existing values.
export function build_headers(ctx: context::Context, keyvals: [string]...) -> http::Header {
    return (insert_metadata(ctx, keyvals...) as http::Header)
}

function insert_metadata(ctx: context::Context, keyvals: [string]...) -> metadata::MD {
    if (keyvals.length() % 2) != 0 {
        panic(fmt::sprintf("gax: an even number of key value pairs must be provided, got %d", keyvals.length()))
    }
    let (mutable out, ok) = metadata::from_outgoing_context(ctx)
    if not ok {
        out = (({string: [string]})::new() as metadata::MD)
    }
    let headers = callctx::headers_from_context(ctx)
    for (k, v) in headers {
        out[k] = out[k].extend(v)
    }
    {
        let mutable i = 0
        while i < keyvals.length() {
            out[keyvals[i]] = out[keyvals[i]].appending(keyvals[i + 1])
            i = i + 2
        }
    }
    return out
}
