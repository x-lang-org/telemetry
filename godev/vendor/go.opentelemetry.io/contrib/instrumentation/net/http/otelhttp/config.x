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
import net.http
import net.http.httptrace
import "go.opentelemetry.io/otel"
import "go.opentelemetry.io/otel/metric"
import "go.opentelemetry.io/otel/propagation"
import "go.opentelemetry.io/otel/trace"

// ScopeName is the instrumentation scope name.
export const SCOPE_NAME = "go.opentelemetry.io/contrib/instrumentation/net/http/otelhttp"

// config represents the configuration options available for the http.Handler
// and http.Transport types.
struct Config {
    export server_name: string `json:"ServerName" xml:"ServerName,xdefault"`,
    export tracer: trace::Tracer `json:"Tracer" xml:"Tracer,xdefault"`,
    export meter: metric::Meter `json:"Meter" xml:"Meter,xdefault"`,
    export propagators: propagation::TextMapPropagator `json:"Propagators" xml:"Propagators,xdefault"`,
    export span_start_options: [trace::SpanStartOption] `json:"SpanStartOptions" xml:"SpanStartOptions,xdefault"`,
    export public_endpoint: boolean `json:"PublicEndpoint" xml:"PublicEndpoint,xdefault"`,
    export public_endpoint_fn: (&http::Request) -> boolean `json:"PublicEndpointFn" xml:"PublicEndpointFn,xdefault"`,
    export read_event: boolean `json:"ReadEvent" xml:"ReadEvent,xdefault"`,
    export write_event: boolean `json:"WriteEvent" xml:"WriteEvent,xdefault"`,
    export filters: [Filter] `json:"Filters" xml:"Filters,xdefault"`,
    export span_name_formatter: (string, &http::Request) -> string `json:"SpanNameFormatter" xml:"SpanNameFormatter,xdefault"`,
    export client_trace: (context::Context) -> &httptrace::ClientTrace `json:"ClientTrace" xml:"ClientTrace,xdefault"`,
    export tracer_provider: trace::TracerProvider `json:"TracerProvider" xml:"TracerProvider,xdefault"`,
    export meter_provider: metric::MeterProvider `json:"MeterProvider" xml:"MeterProvider,xdefault"`,
}

// Option interface used for setting optional config properties.
export interface Option {
    private function apply(&Config)
}

type OptionFunc = (&Config) -> unit

function (o: OptionFunc).apply(c: &Config) {
    o(c)
}

// newConfig creates a new config struct and applies opts to it.
function new_config(opts: [Option]...) -> &Config {
    let mutable c = &Config { propagators: otel::get_text_map_propagator(), meter_provider: otel::get_meter_provider() }
    for opt in opts {
        opt.apply(c)
    }
    if c.tracer_provider != nil {
        c.tracer = new_tracer(c.tracer_provider)
    }
    c.meter = c.meter_provider.meter(SCOPE_NAME, metric::with_instrumentation_version(version()))
    return c
}

// WithTracerProvider specifies a tracer provider to use for creating a tracer.
// If none is specified, the global provider is used.
export function with_tracer_provider(provider: trace::TracerProvider) -> Option {
    return (function(mutable cfg: &Config) {
        if provider != nil {
            cfg.tracer_provider = provider
        }
    } as OptionFunc)
}

// WithMeterProvider specifies a meter provider to use for creating a meter.
// If none is specified, the global provider is used.
export function with_meter_provider(provider: metric::MeterProvider) -> Option {
    return (function(mutable cfg: &Config) {
        if provider != nil {
            cfg.meter_provider = provider
        }
    } as OptionFunc)
}

// WithPublicEndpoint configures the Handler to link the span with an incoming
// span context. If this option is not provided, then the association is a child
// association instead of a link.
export function with_public_endpoint() -> Option {
    return (function(mutable c: &Config) {
        c.public_endpoint = true
    } as OptionFunc)
}

// WithPublicEndpointFn runs with every request, and allows conditionnally
// configuring the Handler to link the span with an incoming span context. If
// this option is not provided or returns false, then the association is a
// child association instead of a link.
// Note: WithPublicEndpoint takes precedence over WithPublicEndpointFn.
export function with_public_endpoint_fn(fn: (&http::Request) -> boolean) -> Option {
    return (function(mutable c: &Config) {
        c.public_endpoint_fn = fn
    } as OptionFunc)
}

// WithPropagators configures specific propagators. If this
// option isn't specified, then the global TextMapPropagator is used.
export function with_propagators(ps: propagation::TextMapPropagator) -> Option {
    return (function(mutable c: &Config) {
        if ps != nil {
            c.propagators = ps
        }
    } as OptionFunc)
}

// WithSpanOptions configures an additional set of
// trace.SpanOptions, which are applied to each new span.
export function with_span_options(opts: [trace::SpanStartOption]...) -> Option {
    return (function(mutable c: &Config) {
        c.span_start_options = c.span_start_options.extend(opts)
    } as OptionFunc)
}

// WithFilter adds a filter to the list of filters used by the handler.
// If any filter indicates to exclude a request then the request will not be
// traced. All filters must allow a request to be traced for a Span to be created.
// If no filters are provided then all requests are traced.
// Filters will be invoked for each processed request, it is advised to make them
// simple and fast.
export function with_filter(f: Filter) -> Option {
    return (function(mutable c: &Config) {
        c.filters = c.filters.appending(f)
    } as OptionFunc)
}

type Event = integer

// Different types of events that can be recorded, see WithMessageEvents.
export const READ_EVENTS: Event = 0
export const WRITE_EVENTS: Event = 1

// WithMessageEvents configures the Handler to record the specified events
// (span.AddEvent) on spans. By default only summary attributes are added at the
// end of the request.
//
// Valid events are:
//   - ReadEvents: Record the number of bytes read after every http.Request.Body.Read
//     using the ReadBytesKey
//   - WriteEvents: Record the number of bytes written after every http.ResponeWriter.Write
//     using the WriteBytesKey
export function with_message_events(events: [Event]...) -> Option {
    return (function(mutable c: &Config) {
        for e in events {
            when e is {
                READ_EVENTS => {
                    c.read_event = true
                }
                WRITE_EVENTS => {
                    c.write_event = true
                }
            }
        }
    } as OptionFunc)
}

// WithSpanNameFormatter takes a function that will be called on every
// request and the returned string will become the Span Name.
export function with_span_name_formatter(f: (operation: string, r: &http::Request) -> string) -> Option {
    return (function(mutable c: &Config) {
        c.span_name_formatter = f
    } as OptionFunc)
}

// WithClientTrace takes a function that returns client trace instance that will be
// applied to the requests sent through the otelhttp Transport.
export function with_client_trace(f: (context::Context) -> &httptrace::ClientTrace) -> Option {
    return (function(mutable c: &Config) {
        c.client_trace = f
    } as OptionFunc)
}

// WithServerName returns an Option that sets the name of the (virtual) server
// handling requests.
export function with_server_name(server: string) -> Option {
    return (function(mutable c: &Config) {
        c.server_name = server
    } as OptionFunc)
}
