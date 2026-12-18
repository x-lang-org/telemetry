// Code created by gotmpl. DO NOT MODIFY.
// source: internal/shared/semconvutil/httpconv.go.tmpl

// Copyright The OpenTelemetry Authors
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

module semconvutil

import fmt
import net.http
import strings
import "go.opentelemetry.io/otel/attribute"
import "go.opentelemetry.io/otel/codes"
import "go.opentelemetry.io/otel/semconv/v1.17.0" as semconv

// HTTPClientResponse returns trace attributes for an HTTP response received by a
// client from a server. It will return the following attributes if the related
// values are defined in resp: "http.status.code",
// "http.response_content_length".
//
// This does not add all OpenTelemetry required attributes for an HTTP event,
// it assumes ClientRequest was used to create the span with a complete set of
// attributes. If a complete set of attributes can be generated using the
// request contained in resp. For example:
//
//	append(HTTPClientResponse(resp), ClientRequest(resp.Request)...)
export function http_client_response(resp: &http::Response) -> [attribute::KeyValue] {
    return hc.client_response(resp)
}

// HTTPClientRequest returns trace attributes for an HTTP request made by a client.
// The following attributes are always returned: "http.url", "http.flavor",
// "http.method", "net.peer.name". The following attributes are returned if the
// related values are defined in req: "net.peer.port", "http.user_agent",
// "http.request_content_length", "enduser.id".
export function http_client_request(req: &http::Request) -> [attribute::KeyValue] {
    return hc.client_request(req)
}

// HTTPClientStatus returns a span status code and message for an HTTP status code
// value received by a client.
export function http_client_status(code: integer) -> (codes::Code, string) {
    return hc.client_status(code)
}

// HTTPServerRequest returns trace attributes for an HTTP request received by a
// server.
//
// The server must be the primary server name if it is known. For example this
// would be the ServerName directive
// (https://httpd.apache.org/docs/2.4/mod/core.html#servername) for an Apache
// server, and the server_name directive
// (http://nginx.org/en/docs/http/ngx_http_core_module.html#server_name) for an
// nginx server. More generically, the primary server name would be the host
// header value that matches the default virtual host of an HTTP server. It
// should include the host identifier and if a port is used to route to the
// server that port identifier should be included as an appropriate port
// suffix.
//
// If the primary server name is not known, server should be an empty string.
// The req Host will be used to determine the server instead.
//
// The following attributes are always returned: "http.method", "http.scheme",
// "http.flavor", "http.target", "net.host.name". The following attributes are
// returned if they related values are defined in req: "net.host.port",
// "net.sock.peer.addr", "net.sock.peer.port", "http.user_agent", "enduser.id",
// "http.client_ip".
export function http_server_request(server: string, req: &http::Request) -> [attribute::KeyValue] {
    return hc.server_request(server, req)
}

// HTTPServerRequestMetrics returns metric attributes for an HTTP request received by a
// server.
//
// The server must be the primary server name if it is known. For example this
// would be the ServerName directive
// (https://httpd.apache.org/docs/2.4/mod/core.html#servername) for an Apache
// server, and the server_name directive
// (http://nginx.org/en/docs/http/ngx_http_core_module.html#server_name) for an
// nginx server. More generically, the primary server name would be the host
// header value that matches the default virtual host of an HTTP server. It
// should include the host identifier and if a port is used to route to the
// server that port identifier should be included as an appropriate port
// suffix.
//
// If the primary server name is not known, server should be an empty string.
// The req Host will be used to determine the server instead.
//
// The following attributes are always returned: "http.method", "http.scheme",
// "http.flavor", "net.host.name". The following attributes are
// returned if they related values are defined in req: "net.host.port".
export function http_server_request_metrics(server: string, req: &http::Request) -> [attribute::KeyValue] {
    return hc.server_request_metrics(server, req)
}

// HTTPServerStatus returns a span status code and message for an HTTP status code
// value returned by a server. Status codes in the 400-499 range are not
// returned as errors.
export function http_server_status(code: integer) -> (codes::Code, string) {
    return hc.server_status(code)
}

// HTTPRequestHeader returns the contents of h as attributes.
//
// Instrumentation should require an explicit configuration of which headers to
// captured and then prune what they pass here. Including all headers can be a
// security risk - explicit configuration helps avoid leaking sensitive
// information.
//
// The User-Agent header is already captured in the http.user_agent attribute
// from ClientRequest and ServerRequest. Instrumentation may provide an option
// to capture that header here even though it is not recommended. Otherwise,
// instrumentation should filter that out of what is passed.
export function http_request_header(h: http::Header) -> [attribute::KeyValue] {
    return hc.request_header(h)
}

// HTTPResponseHeader returns the contents of h as attributes.
//
// Instrumentation should require an explicit configuration of which headers to
// captured and then prune what they pass here. Including all headers can be a
// security risk - explicit configuration helps avoid leaking sensitive
// information.
//
// The User-Agent header is already captured in the http.user_agent attribute
// from ClientRequest and ServerRequest. Instrumentation may provide an option
// to capture that header here even though it is not recommended. Otherwise,
// instrumentation should filter that out of what is passed.
export function http_response_header(h: http::Header) -> [attribute::KeyValue] {
    return hc.response_header(h)
}

// httpConv are the HTTP semantic convention attributes defined for a version
// of the OpenTelemetry specification.
struct HttpConv {
    export net_conv: &NetConv `json:"NetConv" xml:"NetConv,xdefault"`,
    export enduser_id_key: attribute::Key `json:"EnduserIDKey" xml:"EnduserIDKey,xdefault"`,
    export http_client_ip_key: attribute::Key `json:"HTTPClientIPKey" xml:"HTTPClientIPKey,xdefault"`,
    export http_flavor_key: attribute::Key `json:"HTTPFlavorKey" xml:"HTTPFlavorKey,xdefault"`,
    export http_method_key: attribute::Key `json:"HTTPMethodKey" xml:"HTTPMethodKey,xdefault"`,
    export http_request_content_length_key: attribute::Key `json:"HTTPRequestContentLengthKey" xml:"HTTPRequestContentLengthKey,xdefault"`,
    export http_response_content_length_key: attribute::Key `json:"HTTPResponseContentLengthKey" xml:"HTTPResponseContentLengthKey,xdefault"`,
    export http_route_key: attribute::Key `json:"HTTPRouteKey" xml:"HTTPRouteKey,xdefault"`,
    export http_scheme_http: attribute::KeyValue `json:"HTTPSchemeHTTP" xml:"HTTPSchemeHTTP,xdefault"`,
    export http_scheme_https: attribute::KeyValue `json:"HTTPSchemeHTTPS" xml:"HTTPSchemeHTTPS,xdefault"`,
    export http_status_code_key: attribute::Key `json:"HTTPStatusCodeKey" xml:"HTTPStatusCodeKey,xdefault"`,
    export http_target_key: attribute::Key `json:"HTTPTargetKey" xml:"HTTPTargetKey,xdefault"`,
    export httpurl_key: attribute::Key `json:"HTTPURLKey" xml:"HTTPURLKey,xdefault"`,
    export http_user_agent_key: attribute::Key `json:"HTTPUserAgentKey" xml:"HTTPUserAgentKey,xdefault"`,
}

let hc = &HttpConv { net_conv: nc, enduser_id_key: semconv::ENDUSER_ID_KEY, http_client_ip_key: semconv::HTTP_CLIENT_IP_KEY, http_flavor_key: semconv::HTTP_FLAVOR_KEY, http_method_key: semconv::HTTP_METHOD_KEY, http_request_content_length_key: semconv::HTTP_REQUEST_CONTENT_LENGTH_KEY, http_response_content_length_key: semconv::HTTP_RESPONSE_CONTENT_LENGTH_KEY, http_route_key: semconv::HTTP_ROUTE_KEY, http_scheme_http: semconv::http_scheme_http, http_scheme_https: semconv::http_scheme_https, http_status_code_key: semconv::HTTP_STATUS_CODE_KEY, http_target_key: semconv::HTTP_TARGET_KEY, httpurl_key: semconv::HTTPURL_KEY, http_user_agent_key: semconv::HTTP_USER_AGENT_KEY }

// ClientResponse returns attributes for an HTTP response received by a client
// from a server. The following attributes are returned if the related values
// are defined in resp: "http.status.code", "http.response_content_length".
//
// This does not add all OpenTelemetry required attributes for an HTTP event,
// it assumes ClientRequest was used to create the span with a complete set of
// attributes. If a complete set of attributes can be generated using the
// request contained in resp. For example:
//
//	append(ClientResponse(resp), ClientRequest(resp.Request)...)
export function (c: &HttpConv).client_response(resp: &http::Response) -> [attribute::KeyValue] {
    let mutable n: integer = 0
    if resp.status_code > 0 {
        n += 1
    }
    if resp.content_length > 0 {
        n += 1
    }
    let mutable attrs = ([attribute::KeyValue])::with_capacity(n)
    if resp.status_code > 0 {
        attrs = attrs.appending(c.http_status_code_key.int(resp.status_code))
    }
    if resp.content_length > 0 {
        attrs = attrs.appending(c.http_response_content_length_key.int((resp.content_length as integer)))
    }
    return attrs
}

// ClientRequest returns attributes for an HTTP request made by a client. The
// following attributes are always returned: "http.url", "http.flavor",
// "http.method", "net.peer.name". The following attributes are returned if the
// related values are defined in req: "net.peer.port", "http.user_agent",
// "http.request_content_length", "enduser.id".
export function (c: &HttpConv).client_request(mutable req: &http::Request) -> [attribute::KeyValue] {
    let mutable n = 3
    let mutable h: string = ""
    if req.url != nil {
        h = req.url.host
    }
    let (peer, p) = first_host_port(h, req.header.get("Host"))
    let port = required_http_port((req.url != nil) and (req.url.scheme == "https"), p)
    if port > 0 {
        n += 1
    }
    let useragent = req.user_agent()
    if useragent != "" {
        n += 1
    }
    if req.content_length > 0 {
        n += 1
    }
    let (user_id, _, has_user_id) = req.basic_auth()
    if has_user_id {
        n += 1
    }
    let mutable attrs = ([attribute::KeyValue])::with_capacity(n)
    attrs = attrs.appending(c.method(req.method))
    attrs = attrs.appending(c.flavor(req.proto))
    let mutable u: string = ""
    if req.url != nil {
        let userinfo = req.url.user
        req.url.user = nil
        u = req.url.string()
        req.url.user = userinfo
    }
    attrs = attrs.appending(c.httpurl_key.string(u))
    attrs = attrs.appending(c.net_conv.peer_name(peer))
    if port > 0 {
        attrs = attrs.appending(c.net_conv.peer_port(port))
    }
    if useragent != "" {
        attrs = attrs.appending(c.http_user_agent_key.string(useragent))
    }
    {
        let l = req.content_length
        if l > 0 {
            attrs = attrs.appending(c.http_request_content_length_key.int64(l))
        }
    }
    if has_user_id {
        attrs = attrs.appending(c.enduser_id_key.string(user_id))
    }
    return attrs
}

// ServerRequest returns attributes for an HTTP request received by a server.
//
// The server must be the primary server name if it is known. For example this
// would be the ServerName directive
// (https://httpd.apache.org/docs/2.4/mod/core.html#servername) for an Apache
// server, and the server_name directive
// (http://nginx.org/en/docs/http/ngx_http_core_module.html#server_name) for an
// nginx server. More generically, the primary server name would be the host
// header value that matches the default virtual host of an HTTP server. It
// should include the host identifier and if a port is used to route to the
// server that port identifier should be included as an appropriate port
// suffix.
//
// If the primary server name is not known, server should be an empty string.
// The req Host will be used to determine the server instead.
//
// The following attributes are always returned: "http.method", "http.scheme",
// "http.flavor", "http.target", "net.host.name". The following attributes are
// returned if they related values are defined in req: "net.host.port",
// "net.sock.peer.addr", "net.sock.peer.port", "http.user_agent", "enduser.id",
// "http.client_ip".
export function (c: &HttpConv).server_request(server: string, req: &http::Request) -> [attribute::KeyValue] {
    let mutable n = 4
    let mutable host: string = ""
    let mutable p: integer = 0
    if server == "" {
        (host, p) = split_host_port(req.host)
    } else {
        (host, p) = split_host_port(server)
        if p < 0 {
            (_, p) = split_host_port(req.host)
        }
    }
    let host_port = required_http_port(req.tls != nil, p)
    if host_port > 0 {
        n += 1
    }
    let (peer, peer_port) = split_host_port(req.remote_addr)
    if peer != "" {
        n += 1
        if peer_port > 0 {
            n += 1
        }
    }
    let useragent = req.user_agent()
    if useragent != "" {
        n += 1
    }
    let (user_id, _, has_user_id) = req.basic_auth()
    if has_user_id {
        n += 1
    }
    let client_ip = server_client_ip(req.header.get("X-Forwarded-For"))
    if client_ip != "" {
        n += 1
    }
    let mutable attrs = ([attribute::KeyValue])::with_capacity(n)
    attrs = attrs.appending(c.method(req.method))
    attrs = attrs.appending(c.scheme(req.tls != nil))
    attrs = attrs.appending(c.flavor(req.proto))
    attrs = attrs.appending(c.net_conv.host_name(host))
    if host_port > 0 {
        attrs = attrs.appending(c.net_conv.host_port(host_port))
    }
    if peer != "" {
        attrs = attrs.appending(c.net_conv.sock_peer_addr(peer))
        if peer_port > 0 {
            attrs = attrs.appending(c.net_conv.sock_peer_port(peer_port))
        }
    }
    if useragent != "" {
        attrs = attrs.appending(c.http_user_agent_key.string(useragent))
    }
    if has_user_id {
        attrs = attrs.appending(c.enduser_id_key.string(user_id))
    }
    if client_ip != "" {
        attrs = attrs.appending(c.http_client_ip_key.string(client_ip))
    }
    return attrs
}

// ServerRequestMetrics returns metric attributes for an HTTP request received
// by a server.
//
// The server must be the primary server name if it is known. For example this
// would be the ServerName directive
// (https://httpd.apache.org/docs/2.4/mod/core.html#servername) for an Apache
// server, and the server_name directive
// (http://nginx.org/en/docs/http/ngx_http_core_module.html#server_name) for an
// nginx server. More generically, the primary server name would be the host
// header value that matches the default virtual host of an HTTP server. It
// should include the host identifier and if a port is used to route to the
// server that port identifier should be included as an appropriate port
// suffix.
//
// If the primary server name is not known, server should be an empty string.
// The req Host will be used to determine the server instead.
//
// The following attributes are always returned: "http.method", "http.scheme",
// "http.flavor", "net.host.name". The following attributes are
// returned if they related values are defined in req: "net.host.port".
export function (c: &HttpConv).server_request_metrics(server: string, req: &http::Request) -> [attribute::KeyValue] {
    let mutable n = 4
    let mutable host: string = ""
    let mutable p: integer = 0
    if server == "" {
        (host, p) = split_host_port(req.host)
    } else {
        (host, p) = split_host_port(server)
        if p < 0 {
            (_, p) = split_host_port(req.host)
        }
    }
    let host_port = required_http_port(req.tls != nil, p)
    if host_port > 0 {
        n += 1
    }
    let mutable attrs = ([attribute::KeyValue])::with_capacity(n)
    attrs = attrs.appending(c.method_metric(req.method))
    attrs = attrs.appending(c.scheme(req.tls != nil))
    attrs = attrs.appending(c.flavor(req.proto))
    attrs = attrs.appending(c.net_conv.host_name(host))
    if host_port > 0 {
        attrs = attrs.appending(c.net_conv.host_port(host_port))
    }
    return attrs
}

function (c: &HttpConv).method(method: string) -> attribute::KeyValue {
    if method == "" {
        return c.http_method_key.string(http::METHOD_GET)
    }
    return c.http_method_key.string(method)
}

function (c: &HttpConv).method_metric(mutable method: string) -> attribute::KeyValue {
    method = strings::to_upper(method)
    when method is {
        http::METHOD_CONNECT | http::METHOD_DELETE | http::METHOD_GET | http::METHOD_HEAD | http::METHOD_OPTIONS | http::METHOD_PATCH | http::METHOD_POST | http::METHOD_PUT | http::METHOD_TRACE => {
        }
        _ => {
            method = "_OTHER"
        }
    }
    return c.http_method_key.string(method)
}

function (c: &HttpConv).scheme(https: boolean) -> attribute::KeyValue {
    if https {
        return c.http_scheme_https
    }
    return c.http_scheme_http
}

function (c: &HttpConv).flavor(proto: string) -> attribute::KeyValue {
    when proto is {
        "HTTP/1.0" => {
            return c.http_flavor_key.string("1.0")
        }
        "HTTP/1.1" => {
            return c.http_flavor_key.string("1.1")
        }
        "HTTP/2" => {
            return c.http_flavor_key.string("2.0")
        }
        "HTTP/3" => {
            return c.http_flavor_key.string("3.0")
        }
        _ => {
            return c.http_flavor_key.string(proto)
        }
    }
}

function server_client_ip(mutable x_forwarded_for: string) -> string {
    {
        let idx = strings::index(x_forwarded_for, ",")
        if idx >= 0 {
            x_forwarded_for = x_forwarded_for[..<idx]
        }
    }
    return x_forwarded_for
}

function required_http_port(https: boolean, port: integer) -> integer {
    if https {
        if (port > 0) and (port != 443) {
            return port
        }
    } else {
        if (port > 0) and (port != 80) {
            return port
        }
    }
    return -1
}

// Return the request host and port from the first non-empty source.
function first_host_port(source: [string]...) -> (string, integer) {
    let mutable host: string = ""
    _ = host
    let mutable port: integer = 0
    _ = port
    for hostport in source {
        (host, port) = split_host_port(hostport)
        if (host != "") or (port > 0) {
            break
        }
    }
    return (host, port)
}

// RequestHeader returns the contents of h as OpenTelemetry attributes.
export function (c: &HttpConv).request_header(h: http::Header) -> [attribute::KeyValue] {
    return c.header("http.request.header", h)
}

// ResponseHeader returns the contents of h as OpenTelemetry attributes.
export function (c: &HttpConv).response_header(h: http::Header) -> [attribute::KeyValue] {
    return c.header("http.response.header", h)
}

function (c: &HttpConv).header(prefix: string, h: http::Header) -> [attribute::KeyValue] {
    let key = function(mutable k: string) -> attribute::Key {
        k = strings::to_lower(k)
        k = strings::replace_all(k, "-", "_")
        k = fmt::sprintf("%s.%s", prefix, k)
        return (k as attribute::Key)
    }
    let mutable attrs = ([attribute::KeyValue])::with_capacity(h.length())
    for (k_1, v) in h {
        attrs = attrs.appending(key(k_1).string_slice(v))
    }
    return attrs
}

// ClientStatus returns a span status code and message for an HTTP status code
// value received by a client.
export function (c: &HttpConv).client_status(code: integer) -> (codes::Code, string) {
    if (code < 100) or (code >= 600) {
        return (codes::ERROR, fmt::sprintf("Invalid HTTP status code %d", code))
    }
    if code >= 400 {
        return (codes::ERROR, "")
    }
    return (codes::UNSET, "")
}

// ServerStatus returns a span status code and message for an HTTP status code
// value returned by a server. Status codes in the 400-499 range are not
// returned as errors.
export function (c: &HttpConv).server_status(code: integer) -> (codes::Code, string) {
    if (code < 100) or (code >= 600) {
        return (codes::ERROR, fmt::sprintf("Invalid HTTP status code %d", code))
    }
    if code >= 500 {
        return (codes::ERROR, "")
    }
    return (codes::UNSET, "")
}
