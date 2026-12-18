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

import crypto.tls
import net.http
import net.http.httptrace
import strings
import "go.opencensus.io/trace"

struct SpanAnnotator {
    sp: &trace::Span,
}

// NewSpanAnnotator returns a httptrace.ClientTrace which annotates
// all emitted httptrace events on the provided Span.
// Deprecated: Use NewSpanAnnotatingClientTrace instead
export function new_span_annotator(r: &http::Request, s: &trace::Span) -> &httptrace::ClientTrace {
    return new_span_annotating_client_trace(r, s)
}

// NewSpanAnnotatingClientTrace returns a httptrace.ClientTrace which annotates
// all emitted httptrace events on the provided Span.
export function new_span_annotating_client_trace(_: &http::Request, s: &trace::Span) -> &httptrace::ClientTrace {
    let sa = SpanAnnotator { sp: s }
    return &httptrace::ClientTrace { get_conn: sa.get_conn, got_conn: sa.got_conn, put_idle_conn: sa.put_idle_conn, got_first_response_byte: sa.got_first_response_byte, got100_continue: sa.got100_continue, dns_start: sa.dns_start, dns_done: sa.dns_done, connect_start: sa.connect_start, connect_done: sa.connect_done, tls_handshake_start: sa.tls_handshake_start, tls_handshake_done: sa.tls_handshake_done, wrote_headers: sa.wrote_headers, wait100_continue: sa.wait100_continue, wrote_request: sa.wrote_request }
}

function (s: SpanAnnotator).get_conn(host_port: string) {
    let attrs = ([trace::Attribute]) { trace::string_attribute("httptrace.get_connection.host_port", host_port) }
    s.sp.annotate(attrs, "GetConn")
}

function (s: SpanAnnotator).got_conn(info: httptrace::GotConnInfo) {
    let mutable attrs = ([trace::Attribute]) { trace::bool_attribute("httptrace.got_connection.reused", info.reused), trace::bool_attribute("httptrace.got_connection.was_idle", info.was_idle) }
    if info.was_idle {
        attrs = attrs.appending(trace::string_attribute("httptrace.got_connection.idle_time", info.idle_time.string()))
    }
    s.sp.annotate(attrs, "GotConn")
}

// PutIdleConn implements a httptrace.ClientTrace hook
function (s: SpanAnnotator).put_idle_conn(err: Error) {
    let mutable attrs: [trace::Attribute] = nil
    if err != nil {
        attrs = attrs.appending(trace::string_attribute("httptrace.put_idle_connection.error", err.error()))
    }
    s.sp.annotate(attrs, "PutIdleConn")
}

function (s: SpanAnnotator).got_first_response_byte() {
    s.sp.annotate(nil, "GotFirstResponseByte")
}

function (s: SpanAnnotator).got100_continue() {
    s.sp.annotate(nil, "Got100Continue")
}

function (s: SpanAnnotator).dns_start(info: httptrace::DNSStartInfo) {
    let attrs = ([trace::Attribute]) { trace::string_attribute("httptrace.dns_start.host", info.host) }
    s.sp.annotate(attrs, "DNSStart")
}

function (s: SpanAnnotator).dns_done(info: httptrace::DNSDoneInfo) {
    let mutable addrs: [string] = nil
    for addr in info.addrs {
        addrs = addrs.appending(addr.string())
    }
    let mutable attrs = ([trace::Attribute]) { trace::string_attribute("httptrace.dns_done.addrs", strings::join(addrs, " , ")) }
    if info.err != nil {
        attrs = attrs.appending(trace::string_attribute("httptrace.dns_done.error", info.err.error()))
    }
    s.sp.annotate(attrs, "DNSDone")
}

function (s: SpanAnnotator).connect_start(network: string, addr: string) {
    let attrs = ([trace::Attribute]) { trace::string_attribute("httptrace.connect_start.network", network), trace::string_attribute("httptrace.connect_start.addr", addr) }
    s.sp.annotate(attrs, "ConnectStart")
}

function (s: SpanAnnotator).connect_done(network: string, addr: string, err: Error) {
    let mutable attrs = ([trace::Attribute]) { trace::string_attribute("httptrace.connect_done.network", network), trace::string_attribute("httptrace.connect_done.addr", addr) }
    if err != nil {
        attrs = attrs.appending(trace::string_attribute("httptrace.connect_done.error", err.error()))
    }
    s.sp.annotate(attrs, "ConnectDone")
}

function (s: SpanAnnotator).tls_handshake_start() {
    s.sp.annotate(nil, "TLSHandshakeStart")
}

function (s: SpanAnnotator).tls_handshake_done(_: tls::ConnectionState, err: Error) {
    let mutable attrs: [trace::Attribute] = nil
    if err != nil {
        attrs = attrs.appending(trace::string_attribute("httptrace.tls_handshake_done.error", err.error()))
    }
    s.sp.annotate(attrs, "TLSHandshakeDone")
}

function (s: SpanAnnotator).wrote_headers() {
    s.sp.annotate(nil, "WroteHeaders")
}

function (s: SpanAnnotator).wait100_continue() {
    s.sp.annotate(nil, "Wait100Continue")
}

function (s: SpanAnnotator).wrote_request(info: httptrace::WroteRequestInfo) {
    let mutable attrs: [trace::Attribute] = nil
    if info.err != nil {
        attrs = attrs.appending(trace::string_attribute("httptrace.wrote_request.error", info.err.error()))
    }
    s.sp.annotate(attrs, "WroteRequest")
}
