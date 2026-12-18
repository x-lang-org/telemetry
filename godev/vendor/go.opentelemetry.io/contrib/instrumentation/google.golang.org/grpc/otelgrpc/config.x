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

module otelgrpc

import "go.opentelemetry.io/otel"
import "go.opentelemetry.io/otel/attribute"
import "go.opentelemetry.io/otel/metric"
import "go.opentelemetry.io/otel/propagation"
import "go.opentelemetry.io/otel/semconv/v1.17.0" as semconv
import "go.opentelemetry.io/otel/trace"

// ScopeName is the instrumentation scope name.
export const SCOPE_NAME = "go.opentelemetry.io/contrib/instrumentation/google.golang.org/grpc/otelgrpc"
// GRPCStatusCodeKey is convention for numeric status code of a gRPC request.
export const GRPC_STATUS_CODE_KEY = ("rpc.grpc.status_code" as attribute::Key)

// Filter is a predicate used to determine whether a given request in
// interceptor info should be traced. A Filter must return true if
// the request should be traced.
export type Filter = (&InterceptorInfo) -> boolean

// config is a group of options for this instrumentation.
struct Config {
    export filter: Filter `json:"Filter" xml:"Filter,xdefault"`,
    export propagators: propagation::TextMapPropagator `json:"Propagators" xml:"Propagators,xdefault"`,
    export tracer_provider: trace::TracerProvider `json:"TracerProvider" xml:"TracerProvider,xdefault"`,
    export meter_provider: metric::MeterProvider `json:"MeterProvider" xml:"MeterProvider,xdefault"`,
    export span_start_options: [trace::SpanStartOption] `json:"SpanStartOptions" xml:"SpanStartOptions,xdefault"`,
    export received_event: boolean `json:"ReceivedEvent" xml:"ReceivedEvent,xdefault"`,
    export sent_event: boolean `json:"SentEvent" xml:"SentEvent,xdefault"`,
    tracer: trace::Tracer,
    meter: metric::Meter,
    rpc_duration: metric::Float64Histogram,
    rpc_request_size: metric::Int64Histogram,
    rpc_response_size: metric::Int64Histogram,
    rpc_requests_per_rpc: metric::Int64Histogram,
    rpc_responses_per_rpc: metric::Int64Histogram,
}

// Option applies an option value for a config.
export interface Option {
    private function apply(&Config)
}

// newConfig returns a config configured with all the passed Options.
function new_config(opts: [Option], role: string) -> &Config {
    let mutable c = &Config { propagators: otel::get_text_map_propagator(), tracer_provider: otel::get_tracer_provider(), meter_provider: otel::get_meter_provider() }
    for o in opts {
        o.apply(c)
    }
    c.tracer = c.tracer_provider.tracer(SCOPE_NAME, trace::with_instrumentation_version(sem_version()))
    c.meter = c.meter_provider.meter(SCOPE_NAME, metric::with_instrumentation_version(version()), metric::with_schema_url(semconv::SCHEMA_URL))
    let mutable err: Error = nil
    (c.rpc_duration, err) = c.meter.float64_histogram("rpc." + role + ".duration", metric::with_description("Measures the duration of inbound RPC."), metric::with_unit("ms"))
    if err != nil {
        otel::handle(err)
    }
    (c.rpc_request_size, err) = c.meter.int64_histogram("rpc." + role + ".request.size", metric::with_description("Measures size of RPC request messages (uncompressed)."), metric::with_unit("By"))
    if err != nil {
        otel::handle(err)
    }
    (c.rpc_response_size, err) = c.meter.int64_histogram("rpc." + role + ".response.size", metric::with_description("Measures size of RPC response messages (uncompressed)."), metric::with_unit("By"))
    if err != nil {
        otel::handle(err)
    }
    (c.rpc_requests_per_rpc, err) = c.meter.int64_histogram("rpc." + role + ".requests_per_rpc", metric::with_description("Measures the number of messages received per RPC. Should be 1 for all non-streaming RPCs."), metric::with_unit("{count}"))
    if err != nil {
        otel::handle(err)
    }
    (c.rpc_responses_per_rpc, err) = c.meter.int64_histogram("rpc." + role + ".responses_per_rpc", metric::with_description("Measures the number of messages received per RPC. Should be 1 for all non-streaming RPCs."), metric::with_unit("{count}"))
    if err != nil {
        otel::handle(err)
    }
    return c
}

struct PropagatorsOption {
    p: propagation::TextMapPropagator,
}

function (o: PropagatorsOption).apply(mutable c: &Config) {
    if o.p != nil {
        c.propagators = o.p
    }
}

// WithPropagators returns an Option to use the Propagators when extracting
// and injecting trace context from requests.
export function with_propagators(p: propagation::TextMapPropagator) -> Option {
    return PropagatorsOption { p: p }
}

struct TracerProviderOption {
    tp: trace::TracerProvider,
}

function (o: TracerProviderOption).apply(mutable c: &Config) {
    if o.tp != nil {
        c.tracer_provider = o.tp
    }
}

// WithInterceptorFilter returns an Option to use the request filter.
//
// Deprecated: Use stats handlers instead.
export function with_interceptor_filter(f: Filter) -> Option {
    return InterceptorFilterOption { f: f }
}

struct InterceptorFilterOption {
    f: Filter,
}

function (o: InterceptorFilterOption).apply(mutable c: &Config) {
    if o.f != nil {
        c.filter = o.f
    }
}

// WithTracerProvider returns an Option to use the TracerProvider when
// creating a Tracer.
export function with_tracer_provider(tp: trace::TracerProvider) -> Option {
    return TracerProviderOption { tp: tp }
}

struct MeterProviderOption {
    mp: metric::MeterProvider,
}

function (o: MeterProviderOption).apply(mutable c: &Config) {
    if o.mp != nil {
        c.meter_provider = o.mp
    }
}

// WithMeterProvider returns an Option to use the MeterProvider when
// creating a Meter. If this option is not provide the global MeterProvider will be used.
export function with_meter_provider(mp: metric::MeterProvider) -> Option {
    return MeterProviderOption { mp: mp }
}

// Event type that can be recorded, see WithMessageEvents.
export type Event = integer

// Different types of events that can be recorded, see WithMessageEvents.
export const RECEIVED_EVENTS: Event = 0
export const SENT_EVENTS: Event = 1

struct MessageEventsProviderOption {
    events: [Event],
}

function (m: MessageEventsProviderOption).apply(mutable c: &Config) {
    for e in m.events {
        when e is {
            RECEIVED_EVENTS => {
                c.received_event = true
            }
            SENT_EVENTS => {
                c.sent_event = true
            }
        }
    }
}

// WithMessageEvents configures the Handler to record the specified events
// (span.AddEvent) on spans. By default only summary attributes are added at the
// end of the request.
//
// Valid events are:
//   - ReceivedEvents: Record the number of bytes read after every gRPC read operation.
//   - SentEvents: Record the number of bytes written after every gRPC write operation.
export function with_message_events(events: [Event]...) -> Option {
    return MessageEventsProviderOption { events: events }
}

struct SpanStartOption {
    opts: [trace::SpanStartOption],
}

function (o: SpanStartOption).apply(mutable c: &Config) {
    c.span_start_options = c.span_start_options.extend(o.opts)
}

// WithSpanOptions configures an additional set of
// trace.SpanOptions, which are applied to each new span.
export function with_span_options(opts: [trace::SpanStartOption]...) -> Option {
    return SpanStartOption { opts: opts }
}
