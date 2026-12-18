// Copyright 2024 Google LLC
//
// Licensed under the Apache License, Version 2.0 (the "License");
// you may not use this file except in compliance with the License.
// You may obtain a copy of the License at
//
//      http://www.apache.org/licenses/LICENSE-2.0
//
// Unless required by applicable law or agreed to in writing, software
// distributed under the License is distributed on an "AS IS" BASIS,
// WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
// See the License for the specific language governing permissions and
// limitations under the License.

module metadata

import bytes
import context
import encoding.json
import fmt
import log.slog
import net.http
import strings

// The handler returned if logging is not enabled.
struct NoOpHandler {
}

export function (h: NoOpHandler).enabled(_: context::Context, _: slog::Level) -> boolean {
    return false
}

export function (h: NoOpHandler).handle(_: context::Context, _: slog::Record) -> Error {
    return nil
}

export function (h: NoOpHandler).with_attrs(_: [slog::Attr]) -> slog::Handler {
    return h
}

export function (h: NoOpHandler).with_group(_: string) -> slog::Handler {
    return h
}

// httpRequest returns a lazily evaluated [slog.LogValuer] for a
// [http.Request] and the associated body.
function http_request(req: &http::Request, body: [byte]) -> slog::LogValuer {
    return &Request { req: req, payload: body }
}

struct Request {
    req: &http::Request,
    payload: [byte],
}

export function (r: &Request).log_value() -> slog::Value {
    if (r == nil) or (r.req == nil) {
        return slog::Value {}
    }
    let mutable group_value_attrs: [slog::Attr] = nil
    group_value_attrs = group_value_attrs.appending(slog::string_val("method", r.req.method))
    group_value_attrs = group_value_attrs.appending(slog::string_val("url", r.req.url.string()))
    let mutable header_attr: [slog::Attr] = nil
    for (k, val) in r.req.header {
        header_attr = header_attr.appending(slog::string_val(k, strings::join(val, ",")))
    }
    if header_attr.length() > 0 {
        group_value_attrs = group_value_attrs.appending(slog::any_val("headers", header_attr))
    }
    if r.payload.length() > 0 {
        {
            let (attr, ok) = process_payload(r.payload)
            if ok {
                group_value_attrs = group_value_attrs.appending(attr)
            }
        }
    }
    return slog::group_value(group_value_attrs...)
}

// httpResponse returns a lazily evaluated [slog.LogValuer] for a
// [http.Response] and the associated body.
function http_response(resp: &http::Response, body: [byte]) -> slog::LogValuer {
    return &Response { resp: resp, payload: body }
}

struct Response {
    resp: &http::Response,
    payload: [byte],
}

export function (r: &Response).log_value() -> slog::Value {
    if r == nil {
        return slog::Value {}
    }
    let mutable group_value_attrs: [slog::Attr] = nil
    group_value_attrs = group_value_attrs.appending(slog::string_val("status", fmt::sprint(r.resp.status_code)))
    let mutable header_attr: [slog::Attr] = nil
    for (k, val) in r.resp.header {
        header_attr = header_attr.appending(slog::string_val(k, strings::join(val, ",")))
    }
    if header_attr.length() > 0 {
        group_value_attrs = group_value_attrs.appending(slog::any_val("headers", header_attr))
    }
    if r.payload.length() > 0 {
        {
            let (attr, ok) = process_payload(r.payload)
            if ok {
                group_value_attrs = group_value_attrs.appending(attr)
            }
        }
    }
    return slog::group_value(group_value_attrs...)
}

function process_payload(payload: [byte]) -> (slog::Attr, boolean) {
    let peek_char = payload[0]
    if peek_char == '{' {
        let m: {string: any} = nil
        {
            let err = json::unmarshal(payload, &m)
            if err == nil {
                return (slog::any_val("payload", m), true)
            }
        }
    } else if peek_char == '[' {
        let m_1: [any] = nil
        {
            let err_1 = json::unmarshal(payload, &m_1)
            if err_1 == nil {
                return (slog::any_val("payload", m_1), true)
            }
        }
    } else {
        let buf = &bytes::Buffer {}
        {
            let err_2 = json::compact(buf, payload)
            if err_2 != nil {
                buf.write(payload)
            }
        }
        return (slog::string_val("payload", buf.string()), true)
    }
    return (slog::Attr {}, false)
}
