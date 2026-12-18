// Copyright 2018 Google LLC.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

//x:build go1.8

// Package propagation implements X-Cloud-Trace-Context header propagation used
// by Google Cloud products.

module propagation

import encoding.binary
import encoding.hex
import fmt
import net.http
import strconv
import strings
import "go.opencensus.io/trace"
import "go.opencensus.io/trace/propagation"

const HTTP_HEADER_MAX_SIZE = 200
const HTTP_HEADER = "X-Cloud-Trace-Context"

let _: propagation::HTTPFormat = (nil as (&HTTPFormat))

// HTTPFormat implements propagation.HTTPFormat to propagate
// traces in HTTP headers for Google Cloud Platform and Stackdriver Trace.
export struct HTTPFormat {
}

// SpanContextFromRequest extracts a Stackdriver Trace span context from incoming requests.
export function (f: &HTTPFormat).span_context_from_request(req: &http::Request) -> (trace::SpanContext, boolean) {
    let mutable sc: trace::SpanContext = trace::SpanContext {}
    _ = sc
    let mutable h = req.header.get(HTTP_HEADER)
    if (h == "") or (h.length() > HTTP_HEADER_MAX_SIZE) {
        return (trace::SpanContext {}, false)
    }
    let slash = strings::index(h, "/")
    if slash == -1 {
        return (trace::SpanContext {}, false)
    }
    let (tid, _tmp) = (h[..<slash], h[slash + 1..])
    h = _tmp
    let (buf, mutable err) = hex::decode_string(tid)
    if err != nil {
        return (trace::SpanContext {}, false)
    }
    sc.trace_id[..].copy_from(buf)
    let mutable spanstr = h
    let semicolon = strings::index(h, ";")
    if semicolon != -1 {
        (spanstr, h) = (h[..<semicolon], h[semicolon + 1..])
    }
    let (sid, _tmp_1) = strconv::parse_uint(spanstr, 10, 64)
    err = _tmp_1
    if err != nil {
        return (trace::SpanContext {}, false)
    }
    binary::big_endian.put_uint64(sc.span_id[..], sid)
    if not strings::has_prefix(h, "o=") {
        return (sc, true)
    }
    let (o, _tmp_2) = strconv::parse_uint(h[2..], 10, 64)
    err = _tmp_2
    if err != nil {
        return (trace::SpanContext {}, false)
    }
    sc.trace_options = (o as trace::TraceOptions)
    return (sc, true)
}

// SpanContextToRequest modifies the given request to include a Stackdriver Trace header.
export function (f: &HTTPFormat).span_context_to_request(sc: trace::SpanContext, req: &http::Request) {
    let sid = binary::big_endian.uint64(sc.span_id[..])
    let header = fmt::sprintf("%s/%d;o=%d", hex::encode_to_string(sc.trace_id[..]), sid, (sc.trace_options as int64))
    req.header.set(HTTP_HEADER, header)
}
