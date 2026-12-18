// Copyright 2020, OpenCensus Authors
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

module trace

import context

// DefaultTracer is the tracer used when package-level exported functions are invoked.
export let default_tracer: Tracer = &Tracer_1 {}

// Tracer can start spans and access context functions.
export interface Tracer {
    function start_span(ctx: context::Context, name: string, o: [StartOption]...) -> (context::Context, &Span)
    function start_span_with_remote_parent(ctx: context::Context, name: string, parent: SpanContext, o: [StartOption]...) -> (context::Context, &Span)
    function from_context(ctx: context::Context) -> &Span
    function new_context(parent: context::Context, s: &Span) -> context::Context
}

// StartSpan starts a new child span of the current span in the context. If
// there is no span in the context, creates a new trace and span.
//
// Returned context contains the newly created span. You can use it to
// propagate the returned span in process.
export function start_span(ctx: context::Context, name: string, o: [StartOption]...) -> (context::Context, &Span) {
    return default_tracer.start_span(ctx, name, o...)
}

// StartSpanWithRemoteParent starts a new child span of the span from the given parent.
//
// If the incoming context contains a parent, it ignores. StartSpanWithRemoteParent is
// preferred for cases where the parent is propagated via an incoming request.
//
// Returned context contains the newly created span. You can use it to
// propagate the returned span in process.
export function start_span_with_remote_parent(ctx: context::Context, name: string, parent: SpanContext, o: [StartOption]...) -> (context::Context, &Span) {
    return default_tracer.start_span_with_remote_parent(ctx, name, parent, o...)
}

// FromContext returns the Span stored in a context, or a Span that is not
// recording events if there isn't one.
export function from_context(ctx: context::Context) -> &Span {
    return default_tracer.from_context(ctx)
}

// NewContext returns a new context with the given Span attached.
export function new_context(parent: context::Context, s: &Span) -> context::Context {
    return default_tracer.new_context(parent, s)
}

// SpanInterface represents a span of a trace.  It has an associated SpanContext, and
// stores data accumulated while the span is active.
//
// Ideally users should interact with Spans by calling the functions in this
// package that take a Context parameter.
export interface SpanInterface {
    function is_recording_events() -> boolean
    function end()
    function span_context() -> SpanContext
    function set_name(name: string)
    function set_status(status: Status)
    function add_attributes(attributes: [Attribute]...)
    function annotate(attributes: [Attribute], str: string)
    function annotatef(attributes: [Attribute], format: string, a: [any]...)
    function add_message_send_event(message_id: int64, uncompressed_byte_size: int64, compressed_byte_size: int64)
    function add_message_receive_event(message_id: int64, uncompressed_byte_size: int64, compressed_byte_size: int64)
    function add_link(l: Link)
    function string() -> string
}

// NewSpan is a convenience function for creating a *Span out of a *span
export function new_span(s: SpanInterface) -> &Span {
    return &Span { internal_field: s }
}

// Span is a struct wrapper around the SpanInt interface, which allows correctly handling
// nil spans, while also allowing the SpanInterface implementation to be swapped out.
export struct Span {
    internal_field: SpanInterface,
}

// Internal returns the underlying implementation of the Span
export function (s: &Span).internal() -> SpanInterface {
    return s.internal_field
}

// IsRecordingEvents returns true if events are being recorded for this span.
// Use this check to avoid computing expensive annotations when they will never
// be used.
export function (s: &Span).is_recording_events() -> boolean {
    if s == nil {
        return false
    }
    return s.internal_field.is_recording_events()
}

// End ends the span.
export function (s: &Span).end() {
    if s == nil {
        return
    }
    s.internal_field.end()
}

// SpanContext returns the SpanContext of the span.
export function (s: &Span).span_context() -> SpanContext {
    if s == nil {
        return SpanContext {}
    }
    return s.internal_field.span_context()
}

// SetName sets the name of the span, if it is recording events.
export function (s: &Span).set_name(name: string) {
    if not s.is_recording_events() {
        return
    }
    s.internal_field.set_name(name)
}

// SetStatus sets the status of the span, if it is recording events.
export function (s: &Span).set_status(status: Status) {
    if not s.is_recording_events() {
        return
    }
    s.internal_field.set_status(status)
}

// AddAttributes sets attributes in the span.
//
// Existing attributes whose keys appear in the attributes parameter are overwritten.
export function (s: &Span).add_attributes(attributes: [Attribute]...) {
    if not s.is_recording_events() {
        return
    }
    s.internal_field.add_attributes(attributes...)
}

// Annotate adds an annotation with attributes.
// Attributes can be nil.
export function (s: &Span).annotate(attributes: [Attribute], str: string) {
    if not s.is_recording_events() {
        return
    }
    s.internal_field.annotate(attributes, str)
}

// Annotatef adds an annotation with attributes.
export function (s: &Span).annotatef(attributes: [Attribute], format: string, a: [any]...) {
    if not s.is_recording_events() {
        return
    }
    s.internal_field.annotatef(attributes, format, a...)
}

// AddMessageSendEvent adds a message send event to the span.
//
// messageID is an identifier for the message, which is recommended to be
// unique in this span and the same between the send event and the receive
// event (this allows to identify a message between the sender and receiver).
// For example, this could be a sequence id.
export function (s: &Span).add_message_send_event(message_id: int64, uncompressed_byte_size: int64, compressed_byte_size: int64) {
    if not s.is_recording_events() {
        return
    }
    s.internal_field.add_message_send_event(message_id, uncompressed_byte_size, compressed_byte_size)
}

// AddMessageReceiveEvent adds a message receive event to the span.
//
// messageID is an identifier for the message, which is recommended to be
// unique in this span and the same between the send event and the receive
// event (this allows to identify a message between the sender and receiver).
// For example, this could be a sequence id.
export function (s: &Span).add_message_receive_event(message_id: int64, uncompressed_byte_size: int64, compressed_byte_size: int64) {
    if not s.is_recording_events() {
        return
    }
    s.internal_field.add_message_receive_event(message_id, uncompressed_byte_size, compressed_byte_size)
}

// AddLink adds a link to the span.
export function (s: &Span).add_link(l: Link) {
    if not s.is_recording_events() {
        return
    }
    s.internal_field.add_link(l)
}

// String prints a string representation of a span.
export function (s: &Span).string() -> string {
    if s == nil {
        return "<nil>"
    }
    return s.internal_field.string()
}
