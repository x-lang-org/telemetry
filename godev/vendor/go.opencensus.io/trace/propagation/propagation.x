// Copyright 2017, OpenCensus Authors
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

// Package propagation implements the binary trace context format.

module propagation

import net.http
import "go.opencensus.io/trace"

// Binary returns the binary format representation of a SpanContext.
//
// If sc is the zero value, Binary returns nil.
export function binary(sc: trace::SpanContext) -> [byte] {
    if sc == (trace::SpanContext {}) {
        return nil
    }
    let mutable b: [byte; 29] = ([byte; 29])::zero()
    b[2..<18].copy_from(sc.trace_id[..])
    b[18] = 1
    b[19..<27].copy_from(sc.span_id[..])
    b[27] = 2
    b[28] = (sc.trace_options as uint8)
    return b[..]
}

// FromBinary returns the SpanContext represented by b.
//
// If b has an unsupported version ID or contains no TraceID, FromBinary
// returns with ok==false.
export function from_binary(mutable b: [byte]) -> (trace::SpanContext, boolean) {
    let mutable sc: trace::SpanContext = trace::SpanContext {}
    _ = sc
    if (b.length() == 0) or (b[0] != 0) {
        return (trace::SpanContext {}, false)
    }
    b = b[1..]
    if (b.length() >= 17) and (b[0] == 0) {
        sc.trace_id[..].copy_from(b[1..<17])
        b = b[17..]
    } else {
        return (trace::SpanContext {}, false)
    }
    if (b.length() >= 9) and (b[0] == 1) {
        sc.span_id[..].copy_from(b[1..<9])
        b = b[9..]
    }
    if (b.length() >= 2) and (b[0] == 2) {
        sc.trace_options = (b[1] as trace::TraceOptions)
    }
    return (sc, true)
}

// HTTPFormat implementations propagate span contexts
// in HTTP requests.
//
// SpanContextFromRequest extracts a span context from incoming
// requests.
//
// SpanContextToRequest modifies the given request to include the given
// span context.
export interface HTTPFormat {
    function span_context_from_request(req: &http::Request) -> (trace::SpanContext, boolean)
    function span_context_to_request(sc: trace::SpanContext, req: &http::Request)
}
