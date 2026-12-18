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

// Package b3 contains a propagation.HTTPFormat implementation
// for B3 propagation. See https://github.com/openzipkin/b3-propagation
// for more details.

module b3

import encoding.hex
import net.http
import "go.opencensus.io/trace"
import "go.opencensus.io/trace/propagation"

// B3 headers that OpenCensus understands.
export const TRACE_ID_HEADER = "X-B3-TraceId"
export const SPAN_ID_HEADER = "X-B3-SpanId"
export const SAMPLED_HEADER = "X-B3-Sampled"

// HTTPFormat implements propagation.HTTPFormat to propagate
// traces in HTTP headers in B3 propagation format.
// HTTPFormat skips the X-B3-ParentId and X-B3-Flags headers
// because there are additional fields not represented in the
// OpenCensus span context. Spans created from the incoming
// header will be the direct children of the client-side span.
// Similarly, receiver of the outgoing spans should use client-side
// span created by OpenCensus as the parent.
export struct HTTPFormat {
}

let _: propagation::HTTPFormat = (nil as (&HTTPFormat))

// SpanContextFromRequest extracts a B3 span context from incoming requests.
export function (f: &HTTPFormat).span_context_from_request(req: &http::Request) -> (trace::SpanContext, boolean) {
    let mutable ok: boolean = false
    _ = ok
    let (tid, _tmp) = parse_trace_id(req.header.get(TRACE_ID_HEADER))
    ok = _tmp
    if not ok {
        return (trace::SpanContext {}, false)
    }
    let (sid, _tmp_1) = parse_span_id(req.header.get(SPAN_ID_HEADER))
    ok = _tmp_1
    if not ok {
        return (trace::SpanContext {}, false)
    }
    let (sampled, _) = parse_sampled(req.header.get(SAMPLED_HEADER))
    return (trace::SpanContext { trace_id: tid, span_id: sid, trace_options: sampled }, true)
}

// ParseTraceID parses the value of the X-B3-TraceId header.
export function parse_trace_id(tid: string) -> (trace::TraceID, boolean) {
    if tid == "" {
        return (trace::TraceID {}, false)
    }
    let (b, err) = hex::decode_string(tid)
    if (err != nil) or (b.length() > 16) {
        return (trace::TraceID {}, false)
    }
    let trace_id: trace::TraceID = trace::TraceID::zero()
    if b.length() <= 8 {
        let start = 8 + (8 - b.length())
        trace_id[start..].copy_from(b)
    } else {
        let start_1 = 16 - b.length()
        trace_id[start_1..].copy_from(b)
    }
    return (trace_id, true)
}

// ParseSpanID parses the value of the X-B3-SpanId or X-B3-ParentSpanId headers.
export function parse_span_id(sid: string) -> (trace::SpanID, boolean) {
    let mutable span_id: trace::SpanID = trace::SpanID::zero()
    _ = span_id
    if sid == "" {
        return (trace::SpanID {}, false)
    }
    let (b, err) = hex::decode_string(sid)
    if (err != nil) or (b.length() > 8) {
        return (trace::SpanID {}, false)
    }
    let start = 8 - b.length()
    span_id[start..].copy_from(b)
    return (span_id, true)
}

// ParseSampled parses the value of the X-B3-Sampled header.
export function parse_sampled(sampled: string) -> (trace::TraceOptions, boolean) {
    when sampled is {
        "true" | "1" => {
            return ((1 as trace::TraceOptions), true)
        }
        _ => {
            return ((0 as trace::TraceOptions), false)
        }
    }
}

// SpanContextToRequest modifies the given request to include B3 headers.
export function (f: &HTTPFormat).span_context_to_request(sc: trace::SpanContext, req: &http::Request) {
    req.header.set(TRACE_ID_HEADER, hex::encode_to_string(sc.trace_id[..]))
    req.header.set(SPAN_ID_HEADER, hex::encode_to_string(sc.span_id[..]))
    let mutable sampled: string = ""
    if sc.is_sampled() {
        sampled = "1"
    } else {
        sampled = "0"
    }
    req.header.set(SAMPLED_HEADER, sampled)
}
