// Copyright 2017, OpenCensus Authors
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
import crypto.rand as crand
import encoding.binary
import fmt
import math.rand
import sync
import sync.atomic
import time
import "go.opencensus.io/internal"
import "go.opencensus.io/trace/tracestate"

struct Tracer_1 {
}

let _: Tracer = &Tracer_1 {}

// Span represents a span of a trace.  It has an associated SpanContext, and
// stores data accumulated while the span is active.
//
// Ideally users should interact with Spans by calling the functions in this
// package that take a Context parameter.
struct Span_1 {
    data: &SpanData,
    mu: sync::Mutex,
    span_context_field: SpanContext,
    lru_attributes: &LruMap,
    annotations: &EvictedQueue,
    message_events: &EvictedQueue,
    links: &EvictedQueue,
    private &SpanStore,
    end_once: sync::Once,
    execution_tracer_task_end: () -> unit,
}

// IsRecordingEvents returns true if events are being recorded for this span.
// Use this check to avoid computing expensive annotations when they will never
// be used.
export function (s: &Span_1).is_recording_events() -> boolean {
    if s == nil {
        return false
    }
    return s.data != nil
}

// TraceOptions contains options associated with a trace span.
export type TraceOptions = uint32

// IsSampled returns true if the span will be exported.
export function (sc: SpanContext).is_sampled() -> boolean {
    return sc.trace_options.is_sampled()
}

// setIsSampled sets the TraceOptions bit that determines whether the span will be exported.
function (mutable sc: &SpanContext).set_is_sampled(sampled: boolean) {
    if sampled {
        sc.trace_options |= 1
    } else {
        sc.trace_options &= ~(1 as TraceOptions)
    }
}

// IsSampled returns true if the span will be exported.
export function (t: TraceOptions).is_sampled() -> boolean {
    return (t & 1) == 1
}

// SpanContext contains the state that must propagate across process boundaries.
//
// SpanContext is not an implementation of context.Context.
// TODO: add reference to external Census docs for SpanContext.
export struct SpanContext {
    export trace_id: TraceID `json:"TraceID" xml:"TraceID,xdefault"`,
    export span_id: SpanID `json:"SpanID" xml:"SpanID,xdefault"`,
    export trace_options: TraceOptions `json:"TraceOptions" xml:"TraceOptions,xdefault"`,
    export tracestate: &tracestate::Tracestate `json:"Tracestate" xml:"Tracestate,xdefault"`,
}

struct ContextKey {
}

// FromContext returns the Span stored in a context, or nil if there isn't one.
export function (t: &Tracer_1).from_context(ctx: context::Context) -> &Span {
    let (s, _) = try_as<&Span>(ctx.value(ContextKey {}))
    return s
}

// NewContext returns a new context with the given Span attached.
export function (t: &Tracer_1).new_context(parent: context::Context, s: &Span) -> context::Context {
    return context::with_value(parent, ContextKey {}, s)
}

// All available span kinds. Span kind must be either one of these values.
export const SPAN_KIND_UNSPECIFIED = 0
export const SPAN_KIND_SERVER = 1
export const SPAN_KIND_CLIENT = 2

// StartOptions contains options concerning how a span is started.
export struct StartOptions {
    export sampler: Sampler `json:"Sampler" xml:"Sampler,xdefault"`,
    export span_kind: integer `json:"SpanKind" xml:"SpanKind,xdefault"`,
}

// StartOption apply changes to StartOptions.
export type StartOption = (&StartOptions) -> unit

// WithSpanKind makes new spans to be created with the given kind.
export function with_span_kind(span_kind: integer) -> StartOption {
    return function(mutable o: &StartOptions) {
        o.span_kind = span_kind
    }
}

// WithSampler makes new spans to be be created with a custom sampler.
// Otherwise, the global sampler is used.
export function with_sampler(sampler: Sampler) -> StartOption {
    return function(mutable o: &StartOptions) {
        o.sampler = sampler
    }
}

// StartSpan starts a new child span of the current span in the context. If
// there is no span in the context, creates a new trace and span.
//
// Returned context contains the newly created span. You can use it to
// propagate the returned span in process.
export function (t: &Tracer_1).start_span(mutable ctx: context::Context, name: string, o: [StartOption]...) -> (context::Context, &Span) {
    let opts: StartOptions = StartOptions {}
    let mutable parent: SpanContext = SpanContext {}
    {
        let p = t.from_context(ctx)
        if p != nil {
            {
                let (ps, ok) = try_as<&Span_1>(p.internal_field)
                if ok {
                    ps.add_child()
                }
            }
            parent = p.span_context()
        }
    }
    for op in o {
        op(&opts)
    }
    let mutable span = start_span_internal(name, parent != SpanContext {}, parent, false, opts)
    let (_tmp, end) = start_execution_tracer_task(ctx, name)
    ctx = _tmp
    span.execution_tracer_task_end = end
    let ext_span = new_span(span)
    return (t.new_context(ctx, ext_span), ext_span)
}

// StartSpanWithRemoteParent starts a new child span of the span from the given parent.
//
// If the incoming context contains a parent, it ignores. StartSpanWithRemoteParent is
// preferred for cases where the parent is propagated via an incoming request.
//
// Returned context contains the newly created span. You can use it to
// propagate the returned span in process.
export function (t: &Tracer_1).start_span_with_remote_parent(mutable ctx: context::Context, name: string, parent: SpanContext, o: [StartOption]...) -> (context::Context, &Span) {
    let opts: StartOptions = StartOptions {}
    for op in o {
        op(&opts)
    }
    let mutable span = start_span_internal(name, parent != SpanContext {}, parent, true, opts)
    let (_tmp, end) = start_execution_tracer_task(ctx, name)
    ctx = _tmp
    span.execution_tracer_task_end = end
    let ext_span = new_span(span)
    return (t.new_context(ctx, ext_span), ext_span)
}

function start_span_internal(name: string, has_parent: boolean, parent: SpanContext, remote_parent: boolean, o: StartOptions) -> &Span_1 {
    let mutable s = &Span_1 {}
    s.span_context_field = parent
    let cfg = assert_as<&Config>(config.load())
    {
        let (gen, ok) = try_as<&DefaultIDGenerator>(cfg.id_generator)
        if ok {
            gen.init()
        }
    }
    if not has_parent {
        s.span_context_field.trace_id = cfg.id_generator.new_trace_id()
    }
    s.span_context_field.span_id = cfg.id_generator.new_span_id()
    let mutable sampler = cfg.default_sampler
    if not has_parent or remote_parent or (o.sampler != nil) {
        if o.sampler != nil {
            sampler = o.sampler
        }
        s.span_context_field.set_is_sampled(sampler(SamplingParameters { parent_context: parent, trace_id: s.span_context_field.trace_id, span_id: s.span_context_field.span_id, name: name, has_remote_parent: remote_parent }).sample)
    }
    if not internal::local_span_store_enabled and not s.span_context_field.is_sampled() {
        return s
    }
    s.data = &SpanData { SpanContext: s.span_context_field, start_time: time::now(), span_kind: o.span_kind, name: name, has_remote_parent: remote_parent }
    s.lru_attributes = new_lru_map(cfg.max_attributes_per_span)
    s.annotations = new_evicted_queue(cfg.max_annotation_events_per_span)
    s.message_events = new_evicted_queue(cfg.max_message_events_per_span)
    s.links = new_evicted_queue(cfg.max_links_per_span)
    if has_parent {
        s.data.parent_span_id = parent.span_id
    }
    if internal::local_span_store_enabled {
        let mutable ss: &SpanStore = nil
        ss = span_store_for_name_create_if_new(name)
        if ss != nil {
            s.SpanStore = ss
            ss.add(s)
        }
    }
    return s
}

// End ends the span.
export function (s: &Span_1).end() {
    if s == nil {
        return
    }
    if s.execution_tracer_task_end != nil {
        s.execution_tracer_task_end()
    }
    if not s.is_recording_events() {
        return
    }
    s.end_once.do(function() {
        let (exp, _) = try_as<ExportersMap>(exporters.load())
        let must_export = s.span_context_field.is_sampled() and (exp.length() > 0)
        if (s.SpanStore != nil) or must_export {
            let mutable sd = s.make_span_data()
            sd.end_time = internal::monotonic_end_time(sd.start_time)
            if s.SpanStore != nil {
                s.SpanStore.finished(s, sd)
            }
            if must_export {
                for (e, _) in exp {
                    e.export_span(sd)
                }
            }
        }
    })
}

// makeSpanData produces a SpanData representing the current state of the Span.
// It requires that s.data is non-nil.
function (s: &Span_1).make_span_data() -> &SpanData {
    let mutable sd: SpanData = SpanData {}
    s.mu.lock()
    sd = *s.data
    if s.lru_attributes.len() > 0 {
        sd.attributes = s.lru_attributes_to_attribute_map()
        sd.dropped_attribute_count = s.lru_attributes.dropped_count
    }
    if s.annotations.queue.length() > 0 {
        sd.annotations = s.interface_array_to_annotation_array()
        sd.dropped_annotation_count = s.annotations.dropped_count
    }
    if s.message_events.queue.length() > 0 {
        sd.message_events = s.interface_array_to_message_event_array()
        sd.dropped_message_event_count = s.message_events.dropped_count
    }
    if s.links.queue.length() > 0 {
        sd.links = s.interface_array_to_links_array()
        sd.dropped_link_count = s.links.dropped_count
    }
    s.mu.unlock()
    return &sd
}

// SpanContext returns the SpanContext of the span.
export function (s: &Span_1).span_context() -> SpanContext {
    if s == nil {
        return SpanContext {}
    }
    return s.span_context_field
}

// SetName sets the name of the span, if it is recording events.
export function (mutable s: &Span_1).set_name(name: string) {
    if not s.is_recording_events() {
        return
    }
    s.mu.lock()
    s.data.name = name
    s.mu.unlock()
}

// SetStatus sets the status of the span, if it is recording events.
export function (mutable s: &Span_1).set_status(status: Status) {
    if not s.is_recording_events() {
        return
    }
    s.mu.lock()
    s.data.Status = status
    s.mu.unlock()
}

function (s: &Span_1).interface_array_to_links_array() -> [Link] {
    let mutable links_arr = ([Link])::with_capacity(s.links.queue.length())
    for value in s.links.queue {
        links_arr = links_arr.appending(assert_as<Link>(value))
    }
    return links_arr
}

function (s: &Span_1).interface_array_to_message_event_array() -> [MessageEvent] {
    let mutable message_event_arr = ([MessageEvent])::with_capacity(s.message_events.queue.length())
    for value in s.message_events.queue {
        message_event_arr = message_event_arr.appending(assert_as<MessageEvent>(value))
    }
    return message_event_arr
}

function (s: &Span_1).interface_array_to_annotation_array() -> [Annotation] {
    let mutable annotation_arr = ([Annotation])::with_capacity(s.annotations.queue.length())
    for value in s.annotations.queue {
        annotation_arr = annotation_arr.appending(assert_as<Annotation>(value))
    }
    return annotation_arr
}

function (s: &Span_1).lru_attributes_to_attribute_map() -> {string: any} {
    let mutable attributes = ({string: any})::with_capacity(s.lru_attributes.len())
    for key in s.lru_attributes.keys() {
        let (value, ok) = s.lru_attributes.get(key)
        if ok {
            let key_str = assert_as<string>(key)
            attributes[key_str] = value
        }
    }
    return attributes
}

function (s: &Span_1).copy_to_capped_attributes(attributes: [Attribute]) {
    for a in attributes {
        s.lru_attributes.add(a.key_field, a.value_field)
    }
}

function (mutable s: &Span_1).add_child() {
    if not s.is_recording_events() {
        return
    }
    s.mu.lock()
    s.data.child_span_count += 1
    s.mu.unlock()
}

// AddAttributes sets attributes in the span.
//
// Existing attributes whose keys appear in the attributes parameter are overwritten.
export function (s: &Span_1).add_attributes(attributes: [Attribute]...) {
    if not s.is_recording_events() {
        return
    }
    s.mu.lock()
    s.copy_to_capped_attributes(attributes)
    s.mu.unlock()
}

function (s: &Span_1).print_string_internal(attributes: [Attribute], str: string) {
    let now = time::now()
    let mutable am: {string: any} = nil
    if attributes.length() != 0 {
        am = ({string: any})::with_capacity(attributes.length())
        for attr in attributes {
            am[attr.key_field] = attr.value_field
        }
    }
    s.mu.lock()
    s.annotations.add(Annotation { time: now, message: str, attributes: am })
    s.mu.unlock()
}

// Annotate adds an annotation with attributes.
// Attributes can be nil.
export function (s: &Span_1).annotate(attributes: [Attribute], str: string) {
    if not s.is_recording_events() {
        return
    }
    s.print_string_internal(attributes, str)
}

// Annotatef adds an annotation with attributes.
export function (s: &Span_1).annotatef(attributes: [Attribute], format: string, a: [any]...) {
    if not s.is_recording_events() {
        return
    }
    s.print_string_internal(attributes, fmt::sprintf(format, a...))
}

// AddMessageSendEvent adds a message send event to the span.
//
// messageID is an identifier for the message, which is recommended to be
// unique in this span and the same between the send event and the receive
// event (this allows to identify a message between the sender and receiver).
// For example, this could be a sequence id.
export function (s: &Span_1).add_message_send_event(message_id: int64, uncompressed_byte_size: int64, compressed_byte_size: int64) {
    if not s.is_recording_events() {
        return
    }
    let now = time::now()
    s.mu.lock()
    s.message_events.add(MessageEvent { time: now, event_type: MESSAGE_EVENT_TYPE_SENT, message_id: message_id, uncompressed_byte_size: uncompressed_byte_size, compressed_byte_size: compressed_byte_size })
    s.mu.unlock()
}

// AddMessageReceiveEvent adds a message receive event to the span.
//
// messageID is an identifier for the message, which is recommended to be
// unique in this span and the same between the send event and the receive
// event (this allows to identify a message between the sender and receiver).
// For example, this could be a sequence id.
export function (s: &Span_1).add_message_receive_event(message_id: int64, uncompressed_byte_size: int64, compressed_byte_size: int64) {
    if not s.is_recording_events() {
        return
    }
    let now = time::now()
    s.mu.lock()
    s.message_events.add(MessageEvent { time: now, event_type: MESSAGE_EVENT_TYPE_RECV, message_id: message_id, uncompressed_byte_size: uncompressed_byte_size, compressed_byte_size: compressed_byte_size })
    s.mu.unlock()
}

// AddLink adds a link to the span.
export function (s: &Span_1).add_link(l: Link) {
    if not s.is_recording_events() {
        return
    }
    s.mu.lock()
    s.links.add(l)
    s.mu.unlock()
}

export function (s: &Span_1).string() -> string {
    if s == nil {
        return "<nil>"
    }
    if s.data == nil {
        return fmt::sprintf("span %s", s.span_context_field.span_id)
    }
    s.mu.lock()
    let str = fmt::sprintf("span %s %q", s.span_context_field.span_id, s.data.name)
    s.mu.unlock()
    return str
}

let mutable config: atomic::Value

function init() {
    config.store(&Config { default_sampler: probability_sampler(DEFAULT_SAMPLING_PROBABILITY), id_generator: &DefaultIDGenerator {}, max_attributes_per_span: DEFAULT_MAX_ATTRIBUTES_PER_SPAN, max_annotation_events_per_span: DEFAULT_MAX_ANNOTATION_EVENTS_PER_SPAN, max_message_events_per_span: DEFAULT_MAX_MESSAGE_EVENTS_PER_SPAN, max_links_per_span: DEFAULT_MAX_LINKS_PER_SPAN })
}

struct DefaultIDGenerator {
    export sync::Mutex,
    next_span_id: uint64,
    span_id_inc: uint64,
    trace_id_add: [uint64; 2],
    trace_id_rand: &rand::Rand,
    init_once: sync::Once,
}

// init initializes the generator on the first call to avoid consuming entropy
// unnecessarily.
function (mutable gen: &DefaultIDGenerator).init() {
    gen.init_once.do(function() {
        let rng_seed: int64 = 0
        for p in ([any]) { &rng_seed, &gen.trace_id_add, &gen.next_span_id, &gen.span_id_inc } {
            binary::read(crand::reader, binary::little_endian, p)
        }
        gen.trace_id_rand = rand::new(rand::new_source(rng_seed))
        gen.span_id_inc |= 1
    })
}

// NewSpanID returns a non-zero span ID from a randomly-chosen sequence.
export function (gen: &DefaultIDGenerator).new_span_id() -> [byte; 8] {
    let mutable id: uint64 = 0
    while id == 0 {
        id = atomic::add_uint64(&gen.next_span_id, gen.span_id_inc)
    }
    let sid: [byte; 8] = ([byte; 8])::zero()
    binary::little_endian.put_uint64(sid[..], id)
    return sid
}

// NewTraceID returns a non-zero trace ID from a randomly-chosen sequence.
// mu should be held while this function is called.
export function (gen: &DefaultIDGenerator).new_trace_id() -> [byte; 16] {
    let tid: [byte; 16] = ([byte; 16])::zero()
    gen.lock()
    binary::little_endian.put_uint64(tid[0..<8], gen.trace_id_rand.uint64() + gen.trace_id_add[0])
    binary::little_endian.put_uint64(tid[8..<16], gen.trace_id_rand.uint64() + gen.trace_id_add[1])
    gen.unlock()
    return tid
}
