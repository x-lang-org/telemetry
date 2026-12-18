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

import io
import net.http
import net.http.httptrace
import "go.opencensus.io/plugin/ochttp/propagation/b3"
import "go.opencensus.io/trace"
import "go.opencensus.io/trace/propagation"

let default_format: propagation::HTTPFormat = &b3::HTTPFormat {}

// Attributes recorded on the span for the requests.
// Only trace exporters will need them.
export const HOST_ATTRIBUTE = "http.host"
export const METHOD_ATTRIBUTE = "http.method"
export const PATH_ATTRIBUTE = "http.path"
export const URL_ATTRIBUTE = "http.url"
export const USER_AGENT_ATTRIBUTE = "http.user_agent"
export const STATUS_CODE_ATTRIBUTE = "http.status_code"

struct TraceTransport {
    base: http::RoundTripper,
    start_options: trace::StartOptions,
    format: propagation::HTTPFormat,
    format_span_name: (&http::Request) -> string,
    new_client_trace: (&http::Request, &trace::Span) -> &httptrace::ClientTrace,
}

// RoundTrip creates a trace.Span and inserts it into the outgoing request's headers.
// The created span can follow a parent span, if a parent is presented in
// the request's context.
export function (t: &TraceTransport).round_trip(mutable req: &http::Request) -> (&http::Response, Error) {
    let name = t.format_span_name(req)
    let (ctx, span) = trace::start_span(req.context(), name, trace::with_sampler(t.start_options.sampler), trace::with_span_kind(trace::SPAN_KIND_CLIENT))
    if t.new_client_trace != nil {
        req = req.with_context(httptrace::with_client_trace(ctx, t.new_client_trace(req, span)))
    } else {
        req = req.with_context(ctx)
    }
    if t.format != nil {
        let mutable header = http::Header::new()
        for (k, v) in req.header {
            header[k] = v
        }
        req.header = header
        t.format.span_context_to_request(span.span_context(), req)
    }
    span.add_attributes(request_attrs(req)...)
    let (mutable resp, err) = t.base.round_trip(req)
    if err != nil {
        span.set_status(trace::Status { code: trace::STATUS_CODE_UNKNOWN, message: err.error() })
        span.end()
        return (resp, err)
    }
    span.add_attributes(response_attrs(resp)...)
    span.set_status(trace_status(resp.status_code, resp.status))
    let bt = &BodyTracker { rc: resp.body, span: span }
    resp.body = wrapped_body(bt, resp.body)
    return (resp, err)
}

// bodyTracker wraps a response.Body and invokes
// trace.EndSpan on encountering io.EOF on reading
// the body of the original response.
struct BodyTracker {
    rc: io::ReadCloser,
    span: &trace::Span,
}

let _: io::ReadCloser = (nil as (&BodyTracker))

export function (bt: &BodyTracker).read(b: [byte]) -> (integer, Error) {
    let (n, err) = bt.rc.read(b)
    when err is {
        nil => {
            return (n, nil)
        }
        io::eof => {
            bt.span.end()
        }
        _ => {
            bt.span.set_status(trace::Status { code: 2, message: err.error() })
        }
    }
    return (n, err)
}

export function (bt: &BodyTracker).close() -> Error {
    bt.span.end()
    return bt.rc.close()
}

// CancelRequest cancels an in-flight request by closing its connection.
export function (t: &TraceTransport).cancel_request(req: &http::Request) {
    interface Canceler {
        function cancel_request(&http::Request)
    }
    {
        let (cr, ok) = try_as<Canceler>(t.base)
        if ok {
            cr.cancel_request(req)
        }
    }
}

function span_name_from_url(req: &http::Request) -> string {
    return req.url.path
}

function request_attrs(r: &http::Request) -> [trace::Attribute] {
    let user_agent = r.user_agent()
    let mutable attrs = ([trace::Attribute])::with_capacity(5)
    attrs = attrs.appending_all([trace::string_attribute(PATH_ATTRIBUTE, r.url.path), trace::string_attribute(URL_ATTRIBUTE, r.url.string()), trace::string_attribute(HOST_ATTRIBUTE, r.host), trace::string_attribute(METHOD_ATTRIBUTE, r.method)])
    if user_agent != "" {
        attrs = attrs.appending(trace::string_attribute(USER_AGENT_ATTRIBUTE, user_agent))
    }
    return attrs
}

function response_attrs(resp: &http::Response) -> [trace::Attribute] {
    return ([trace::Attribute]) { trace::int64_attribute(STATUS_CODE_ATTRIBUTE, (resp.status_code as int64)) }
}

// TraceStatus is a utility to convert the HTTP status code to a trace.Status that
// represents the outcome as closely as possible.
export function trace_status(http_status_code: integer, status_line: string) -> trace::Status {
    let mutable code: int32 = 0
    if (http_status_code < 200) or (http_status_code >= 400) {
        code = trace::STATUS_CODE_UNKNOWN
    }
    when http_status_code is {
        499 => {
            code = trace::STATUS_CODE_CANCELLED
        }
        http::STATUS_BAD_REQUEST => {
            code = trace::STATUS_CODE_INVALID_ARGUMENT
        }
        http::STATUS_UNPROCESSABLE_ENTITY => {
            code = trace::STATUS_CODE_INVALID_ARGUMENT
        }
        http::STATUS_GATEWAY_TIMEOUT => {
            code = trace::STATUS_CODE_DEADLINE_EXCEEDED
        }
        http::STATUS_NOT_FOUND => {
            code = trace::STATUS_CODE_NOT_FOUND
        }
        http::STATUS_FORBIDDEN => {
            code = trace::STATUS_CODE_PERMISSION_DENIED
        }
        http::STATUS_UNAUTHORIZED => {
            code = trace::STATUS_CODE_UNAUTHENTICATED
        }
        http::STATUS_TOO_MANY_REQUESTS => {
            code = trace::STATUS_CODE_RESOURCE_EXHAUSTED
        }
        http::STATUS_NOT_IMPLEMENTED => {
            code = trace::STATUS_CODE_UNIMPLEMENTED
        }
        http::STATUS_SERVICE_UNAVAILABLE => {
            code = trace::STATUS_CODE_UNAVAILABLE
        }
        http::STATUS_OK => {
            code = trace::STATUS_CODE_OK
        }
        http::STATUS_CONFLICT => {
            code = trace::STATUS_CODE_ALREADY_EXISTS
        }
    }
    return trace::Status { code: code, message: code_to_str[code] }
}

let code_to_str = ({int32: string}) { trace::STATUS_CODE_OK: "OK", trace::STATUS_CODE_CANCELLED: "CANCELLED", trace::STATUS_CODE_UNKNOWN: "UNKNOWN", trace::STATUS_CODE_INVALID_ARGUMENT: "INVALID_ARGUMENT", trace::STATUS_CODE_DEADLINE_EXCEEDED: "DEADLINE_EXCEEDED", trace::STATUS_CODE_NOT_FOUND: "NOT_FOUND", trace::STATUS_CODE_ALREADY_EXISTS: "ALREADY_EXISTS", trace::STATUS_CODE_PERMISSION_DENIED: "PERMISSION_DENIED", trace::STATUS_CODE_RESOURCE_EXHAUSTED: "RESOURCE_EXHAUSTED", trace::STATUS_CODE_FAILED_PRECONDITION: "FAILED_PRECONDITION", trace::STATUS_CODE_ABORTED: "ABORTED", trace::STATUS_CODE_OUT_OF_RANGE: "OUT_OF_RANGE", trace::STATUS_CODE_UNIMPLEMENTED: "UNIMPLEMENTED", trace::STATUS_CODE_INTERNAL: "INTERNAL", trace::STATUS_CODE_UNAVAILABLE: "UNAVAILABLE", trace::STATUS_CODE_DATA_LOSS: "DATA_LOSS", trace::STATUS_CODE_UNAUTHENTICATED: "UNAUTHENTICATED" }

function is_health_endpoint(path_1: string) -> boolean {
    if (path_1 == "/healthz") or (path_1 == "/_ah/health") {
        return true
    }
    return false
}
