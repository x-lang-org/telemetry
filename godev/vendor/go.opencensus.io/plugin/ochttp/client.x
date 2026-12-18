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

import net.http
import net.http.httptrace
import "go.opencensus.io/trace"
import "go.opencensus.io/trace/propagation"

// Transport is an http.RoundTripper that instruments all outgoing requests with
// OpenCensus stats and tracing.
//
// The zero value is intended to be a useful default, but for
// now it's recommended that you explicitly set Propagation, since the default
// for this may change.
export struct Transport {
    export base_field: http::RoundTripper `json:"Base" xml:"Base,xdefault"`,
    export propagation: propagation::HTTPFormat `json:"Propagation" xml:"Propagation,xdefault"`,
    export start_options: trace::StartOptions `json:"StartOptions" xml:"StartOptions,xdefault"`,
    export get_start_options: (&http::Request) -> trace::StartOptions `json:"GetStartOptions" xml:"GetStartOptions,xdefault"`,
    export format_span_name: (&http::Request) -> string `json:"FormatSpanName" xml:"FormatSpanName,xdefault"`,
    export new_client_trace: (&http::Request, &trace::Span) -> &httptrace::ClientTrace `json:"NewClientTrace" xml:"NewClientTrace,xdefault"`,
}

// RoundTrip implements http.RoundTripper, delegating to Base and recording stats and traces for the request.
export function (t: &Transport).round_trip(req: &http::Request) -> (&http::Response, Error) {
    let mutable rt = t.base()
    if is_health_endpoint(req.url.path) {
        return rt.round_trip(req)
    }
    let mutable format = t.propagation
    if format == nil {
        format = default_format
    }
    let mutable span_name_formatter = t.format_span_name
    if span_name_formatter == nil {
        span_name_formatter = span_name_from_url
    }
    let mutable start_opts = t.start_options
    if t.get_start_options != nil {
        start_opts = t.get_start_options(req)
    }
    rt = &TraceTransport { base: rt, format: format, start_options: trace::StartOptions { sampler: start_opts.sampler, span_kind: trace::SPAN_KIND_CLIENT }, format_span_name: span_name_formatter, new_client_trace: t.new_client_trace }
    rt = StatsTransport { base: rt }
    return rt.round_trip(req)
}

function (t: &Transport).base() -> http::RoundTripper {
    if t.base_field != nil {
        return t.base_field
    }
    return http::default_transport
}

// CancelRequest cancels an in-flight request by closing its connection.
export function (t: &Transport).cancel_request(req: &http::Request) {
    interface Canceler {
        function cancel_request(&http::Request)
    }
    {
        let (cr, ok) = try_as<Canceler>(t.base())
        if ok {
            cr.cancel_request(req)
        }
    }
}
