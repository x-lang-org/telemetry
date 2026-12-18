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

module otelhttp

import context
import io
import net.http
import net.http.httptrace
import "go.opentelemetry.io/contrib/instrumentation/net/http/otelhttp/internal/semconvutil"
import "go.opentelemetry.io/otel"
import "go.opentelemetry.io/otel/codes"
import "go.opentelemetry.io/otel/propagation"
import "go.opentelemetry.io/otel/trace"

// Transport implements the http.RoundTripper interface and wraps
// outbound HTTP(S) requests with a span.
export struct Transport {
    rt: http::RoundTripper,
    tracer: trace::Tracer,
    propagators: propagation::TextMapPropagator,
    span_start_options: [trace::SpanStartOption],
    filters: [Filter],
    span_name_formatter: (string, &http::Request) -> string,
    client_trace: (context::Context) -> &httptrace::ClientTrace,
}

let _: http::RoundTripper = &Transport {}

// NewTransport wraps the provided http.RoundTripper with one that
// starts a span and injects the span context into the outbound request headers.
//
// If the provided http.RoundTripper is nil, http.DefaultTransport will be used
// as the base http.RoundTripper.
export function new_transport(mutable base: http::RoundTripper, opts: [Option]...) -> &Transport {
    if base == nil {
        base = http::default_transport
    }
    let t = Transport { rt: base }
    let default_opts = ([Option]) { with_span_options(trace::with_span_kind(trace::SPAN_KIND_CLIENT)), with_span_name_formatter(default_transport_formatter) }
    let c = new_config(default_opts.extend(opts)...)
    t.apply_config(c)
    return &t
}

function (mutable t: &Transport).apply_config(c: &Config) {
    t.tracer = c.tracer
    t.propagators = c.propagators
    t.span_start_options = c.span_start_options
    t.filters = c.filters
    t.span_name_formatter = c.span_name_formatter
    t.client_trace = c.client_trace
}

function default_transport_formatter(_: string, r: &http::Request) -> string {
    return "HTTP " + r.method
}

// RoundTrip creates a Span and propagates its context via the provided request's headers
// before handing the request to the configured base RoundTripper. The created span will
// end when the response body is closed or when a read from the body returns io.EOF.
export function (t: &Transport).round_trip(mutable r: &http::Request) -> (&http::Response, Error) {
    for f in t.filters {
        if not f(r) {
            return t.rt.round_trip(r)
        }
    }
    let mutable tracer = t.tracer
    if tracer == nil {
        {
            let span = trace::span_from_context(r.context())
            if span.span_context().is_valid() {
                tracer = new_tracer(span.tracer_provider())
            } else {
                tracer = new_tracer(otel::get_tracer_provider())
            }
        }
    }
    let opts = ([trace::SpanStartOption])::with_length(0).extend(t.span_start_options)
    let (mutable ctx, span_1) = tracer.start(r.context(), t.span_name_formatter("", r), opts...)
    if t.client_trace != nil {
        ctx = httptrace::with_client_trace(ctx, t.client_trace(ctx))
    }
    r = r.clone(ctx)
    span_1.set_attributes(semconvutil::http_client_request(r)...)
    t.propagators.inject(ctx, (r.header as propagation::HeaderCarrier))
    let (mutable res, err) = t.rt.round_trip(r)
    if err != nil {
        span_1.record_error(err)
        span_1.set_status(codes::ERROR, err.error())
        span_1.end()
        return (res, err)
    }
    span_1.set_attributes(semconvutil::http_client_response(res)...)
    span_1.set_status(semconvutil::http_client_status(res.status_code))
    res.body = new_wrapped_body(span_1, res.body)
    return (res, err)
}

// newWrappedBody returns a new and appropriately scoped *wrappedBody as an
// io.ReadCloser. If the passed body implements io.Writer, the returned value
// will implement io.ReadWriteCloser.
function new_wrapped_body(span: trace::Span, body: io::ReadCloser) -> io::ReadCloser {
    {
        let (_, ok) = try_as<io::ReadWriteCloser>(body)
        if ok {
            return &WrappedBody { span: span, body: body }
        }
    }
    return struct { export io::ReadCloser } { ReadCloser: &WrappedBody { span: span, body: body } }
}

// wrappedBody is the response body type returned by the transport
// instrumentation to complete a span. Errors encountered when using the
// response body are recorded in span tracking the response.
//
// The span tracking the response is ended when this body is closed.
//
// If the response body implements the io.Writer interface (i.e. for
// successful protocol switches), the wrapped body also will.
struct WrappedBody {
    span: trace::Span,
    body: io::ReadCloser,
}

let _: io::ReadWriteCloser = &WrappedBody {}

export function (wb: &WrappedBody).write(p: [byte]) -> (integer, Error) {
    let (n, err) = assert_as<io::Writer>(wb.body).write(p)
    if err != nil {
        wb.span.record_error(err)
        wb.span.set_status(codes::ERROR, err.error())
    }
    return (n, err)
}

export function (wb: &WrappedBody).read(b: [byte]) -> (integer, Error) {
    let (n, err) = wb.body.read(b)
    when err is {
        nil => {
        }
        io::eof => {
            wb.span.end()
        }
        _ => {
            wb.span.record_error(err)
            wb.span.set_status(codes::ERROR, err.error())
        }
    }
    return (n, err)
}

export function (wb: &WrappedBody).close() -> Error {
    wb.span.end()
    if wb.body != nil {
        return wb.body.close()
    }
    return nil
}
