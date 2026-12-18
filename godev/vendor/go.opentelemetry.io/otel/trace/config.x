// Copyright The OpenTelemetry Authors
// SPDX-License-Identifier: Apache-2.0

module trace

import slices
import time
import "go.opentelemetry.io/otel/attribute"

// TracerConfig is a group of options for a Tracer.
export struct TracerConfig {
    instrumentation_version_field: string,
    schema_url_field: string,
    attrs: attribute::Set,
}

// InstrumentationVersion returns the version of the library providing instrumentation.
export function (t: &TracerConfig).instrumentation_version() -> string {
    return t.instrumentation_version_field
}

// InstrumentationAttributes returns the attributes associated with the library
// providing instrumentation.
export function (t: &TracerConfig).instrumentation_attributes() -> attribute::Set {
    return t.attrs
}

// SchemaURL returns the Schema URL of the telemetry emitted by the Tracer.
export function (t: &TracerConfig).schema_url() -> string {
    return t.schema_url_field
}

interface ExperimentalOption {
    function experimental()
}

// NewTracerConfig applies all the options to a returned TracerConfig.
export function new_tracer_config(options: [TracerOption]...) -> TracerConfig {
    let mutable config: TracerConfig = TracerConfig {}
    for option in options {
        {
            let (_, ok) = try_as<ExperimentalOption>(option)
            if ok {
                continue
            }
        }
        config = option.apply(config)
    }
    return config
}

// TracerOption applies an option to a TracerConfig.
export interface TracerOption {
    private function apply(TracerConfig) -> TracerConfig
}

type TracerOptionFunc = (TracerConfig) -> TracerConfig

function (fn: TracerOptionFunc).apply(cfg: TracerConfig) -> TracerConfig {
    return fn(cfg)
}

// SpanConfig is a group of options for a Span.
export struct SpanConfig {
    attributes_field: [attribute::KeyValue],
    timestamp_field: time::Time,
    links_field: [Link],
    new_root_field: boolean,
    span_kind_field: SpanKind,
    stack_trace_field: boolean,
}

// Attributes describe the associated qualities of a Span.
export function (cfg: &SpanConfig).attributes() -> [attribute::KeyValue] {
    return cfg.attributes_field
}

// Timestamp is a time in a Span life-cycle.
export function (cfg: &SpanConfig).timestamp() -> time::Time {
    return cfg.timestamp_field
}

// StackTrace reports whether stack trace capturing is enabled.
export function (cfg: &SpanConfig).stack_trace() -> boolean {
    return cfg.stack_trace_field
}

// Links are the associations a Span has with other Spans.
export function (cfg: &SpanConfig).links() -> [Link] {
    return cfg.links_field
}

// NewRoot identifies a Span as the root Span for a new trace. This is
// commonly used when an existing trace crosses trust boundaries and the
// remote parent span context should be ignored for security.
export function (cfg: &SpanConfig).new_root() -> boolean {
    return cfg.new_root_field
}

// SpanKind is the role a Span has in a trace.
export function (cfg: &SpanConfig).span_kind() -> SpanKind {
    return cfg.span_kind_field
}

// NewSpanStartConfig applies all the options to a returned SpanConfig.
// No validation is performed on the returned SpanConfig (e.g. no uniqueness
// checking or bounding of data), it is left to the SDK to perform this
// action.
export function new_span_start_config(options: [SpanStartOption]...) -> SpanConfig {
    let mutable c: SpanConfig = SpanConfig {}
    for option in options {
        {
            let (_, ok) = try_as<ExperimentalOption>(option)
            if ok {
                continue
            }
        }
        c = option.apply_span_start(c)
    }
    return c
}

// NewSpanEndConfig applies all the options to a returned SpanConfig.
// No validation is performed on the returned SpanConfig (e.g. no uniqueness
// checking or bounding of data), it is left to the SDK to perform this
// action.
export function new_span_end_config(options: [SpanEndOption]...) -> SpanConfig {
    let mutable c: SpanConfig = SpanConfig {}
    for option in options {
        {
            let (_, ok) = try_as<ExperimentalOption>(option)
            if ok {
                continue
            }
        }
        c = option.apply_span_end(c)
    }
    return c
}

// SpanStartOption applies an option to a SpanConfig. These options are applicable
// only when the span is created.
export interface SpanStartOption {
    private function apply_span_start(SpanConfig) -> SpanConfig
}

type SpanOptionFunc = (SpanConfig) -> SpanConfig

function (fn: SpanOptionFunc).apply_span_start(cfg: SpanConfig) -> SpanConfig {
    return fn(cfg)
}

// SpanEndOption applies an option to a SpanConfig. These options are
// applicable only when the span is ended.
export interface SpanEndOption {
    private function apply_span_end(SpanConfig) -> SpanConfig
}

// EventConfig is a group of options for an Event.
export struct EventConfig {
    attributes_field: [attribute::KeyValue],
    timestamp_field: time::Time,
    stack_trace_field: boolean,
}

// Attributes describe the associated qualities of an Event.
export function (cfg: &EventConfig).attributes() -> [attribute::KeyValue] {
    return cfg.attributes_field
}

// Timestamp is a time in an Event life-cycle.
export function (cfg: &EventConfig).timestamp() -> time::Time {
    return cfg.timestamp_field
}

// StackTrace reports whether stack trace capturing is enabled.
export function (cfg: &EventConfig).stack_trace() -> boolean {
    return cfg.stack_trace_field
}

// NewEventConfig applies all the EventOptions to a returned EventConfig. If no
// timestamp option is passed, the returned EventConfig will have a Timestamp
// set to the call time, otherwise no validation is performed on the returned
// EventConfig.
export function new_event_config(options: [EventOption]...) -> EventConfig {
    let mutable c: EventConfig = EventConfig {}
    for option in options {
        {
            let (_, ok) = try_as<ExperimentalOption>(option)
            if ok {
                continue
            }
        }
        c = option.apply_event(c)
    }
    if c.timestamp_field.is_zero() {
        c.timestamp_field = time::now()
    }
    return c
}

// EventOption applies span event options to an EventConfig.
export interface EventOption {
    private function apply_event(EventConfig) -> EventConfig
}

// SpanOption are options that can be used at both the beginning and end of a span.
export interface SpanOption extends SpanStartOption, SpanEndOption {}

// SpanStartEventOption are options that can be used at the start of a span, or with an event.
export interface SpanStartEventOption extends SpanStartOption, EventOption {}

// SpanEndEventOption are options that can be used at the end of a span, or with an event.
export interface SpanEndEventOption extends SpanEndOption, EventOption {}

type AttributeOption = [attribute::KeyValue]

function (o: AttributeOption).apply_span(mutable c: SpanConfig) -> SpanConfig {
    c.attributes_field = c.attributes_field.extend((o as [attribute::KeyValue]))
    return c
}

function (o: AttributeOption).apply_span_start(c: SpanConfig) -> SpanConfig {
    return o.apply_span(c)
}

function (o: AttributeOption).apply_event(mutable c: EventConfig) -> EventConfig {
    c.attributes_field = c.attributes_field.extend((o as [attribute::KeyValue]))
    return c
}

let _: SpanStartEventOption = AttributeOption::with_length(0)

// WithAttributes adds the attributes related to a span life-cycle event.
// These attributes are used to describe the work a Span represents when this
// option is provided to a Span's start event. Otherwise, these
// attributes provide additional information about the event being recorded
// (e.g. error, state change, processing progress, system event).
//
// If multiple of these options are passed the attributes of each successive
// option will extend the attributes instead of overwriting. There is no
// guarantee of uniqueness in the resulting attributes.
export function with_attributes(attributes: [attribute::KeyValue]...) -> SpanStartEventOption {
    return (attributes as AttributeOption)
}

// SpanEventOption are options that can be used with an event or a span.
export interface SpanEventOption extends SpanOption, EventOption {}

type TimestampOption = time::Time

function (o: TimestampOption).apply_span(mutable c: SpanConfig) -> SpanConfig {
    c.timestamp_field = (o as time::Time)
    return c
}

function (o: TimestampOption).apply_span_start(c: SpanConfig) -> SpanConfig {
    return o.apply_span(c)
}

function (o: TimestampOption).apply_span_end(c: SpanConfig) -> SpanConfig {
    return o.apply_span(c)
}

function (o: TimestampOption).apply_event(mutable c: EventConfig) -> EventConfig {
    c.timestamp_field = (o as time::Time)
    return c
}

let _: SpanEventOption = TimestampOption {}

// WithTimestamp sets the time of a Span or Event life-cycle moment (e.g.
// started, stopped, errored).
export function with_timestamp(t: time::Time) -> SpanEventOption {
    return (t as TimestampOption)
}

type StackTraceOption = boolean

function (o: StackTraceOption).apply_event(mutable c: EventConfig) -> EventConfig {
    c.stack_trace_field = (o as boolean)
    return c
}

function (o: StackTraceOption).apply_span(mutable c: SpanConfig) -> SpanConfig {
    c.stack_trace_field = (o as boolean)
    return c
}

function (o: StackTraceOption).apply_span_end(c: SpanConfig) -> SpanConfig {
    return o.apply_span(c)
}

// WithStackTrace sets the flag to capture the error with stack trace (e.g. true, false).
export function with_stack_trace(b: boolean) -> SpanEndEventOption {
    return (b as StackTraceOption)
}

// WithLinks adds links to a Span. The links are added to the existing Span
// links, i.e. this does not overwrite. Links with invalid span context are ignored.
export function with_links(links: [Link]...) -> SpanStartOption {
    return (function(mutable cfg: SpanConfig) -> SpanConfig {
        cfg.links_field = cfg.links_field.extend(links)
        return cfg
    } as SpanOptionFunc)
}

// WithNewRoot specifies that the Span should be treated as a root Span. Any
// existing parent span context will be ignored when defining the Span's trace
// identifiers.
export function with_new_root() -> SpanStartOption {
    return (function(mutable cfg: SpanConfig) -> SpanConfig {
        cfg.new_root_field = true
        return cfg
    } as SpanOptionFunc)
}

// WithSpanKind sets the SpanKind of a Span.
export function with_span_kind(kind: SpanKind) -> SpanStartOption {
    return (function(mutable cfg: SpanConfig) -> SpanConfig {
        cfg.span_kind_field = kind
        return cfg
    } as SpanOptionFunc)
}

// WithInstrumentationVersion sets the instrumentation version.
export function with_instrumentation_version(version: string) -> TracerOption {
    return (function(mutable cfg: TracerConfig) -> TracerConfig {
        cfg.instrumentation_version_field = version
        return cfg
    } as TracerOptionFunc)
}

// mergeSets returns the union of keys between a and b. Any duplicate keys will
// use the value associated with b.
function merge_sets(a: attribute::Set, b: attribute::Set) -> attribute::Set {
    let iter = attribute::new_merge_iterator(&b, &a)
    let mutable merged = ([attribute::KeyValue])::with_capacity(a.len() + b.len())
    while iter.next() {
        merged = merged.appending(iter.attribute())
    }
    return attribute::new_set(merged...)
}

// WithInstrumentationAttributes adds the instrumentation attributes.
//
// This is equivalent to calling [WithInstrumentationAttributeSet] with an
// [attribute.Set] created from a clone of the passed attributes.
// [WithInstrumentationAttributeSet] is recommended for more control.
//
// If multiple [WithInstrumentationAttributes] or [WithInstrumentationAttributeSet]
// options are passed, the attributes will be merged together in the order
// they are passed. Attributes with duplicate keys will use the last value passed.
export function with_instrumentation_attributes(attr: [attribute::KeyValue]...) -> TracerOption {
    let set = attribute::new_set(slices::clone(attr)...)
    return with_instrumentation_attribute_set(set)
}

// WithInstrumentationAttributeSet adds the instrumentation attributes.
//
// If multiple [WithInstrumentationAttributes] or [WithInstrumentationAttributeSet]
// options are passed, the attributes will be merged together in the order
// they are passed. Attributes with duplicate keys will use the last value passed.
export function with_instrumentation_attribute_set(set: attribute::Set) -> TracerOption {
    if set.len() == 0 {
        return (function(config: TracerConfig) -> TracerConfig {
            return config
        } as TracerOptionFunc)
    }
    return (function(mutable config_1: TracerConfig) -> TracerConfig {
        if config_1.attrs.len() == 0 {
            config_1.attrs = set
        } else {
            config_1.attrs = merge_sets(config_1.attrs, set)
        }
        return config_1
    } as TracerOptionFunc)
}

// WithSchemaURL sets the schema URL for the Tracer.
export function with_schema_url(schema_url: string) -> TracerOption {
    return (function(mutable cfg: TracerConfig) -> TracerConfig {
        cfg.schema_url_field = schema_url
        return cfg
    } as TracerOptionFunc)
}
