// Copyright The OpenTelemetry Authors
// SPDX-License-Identifier: Apache-2.0

module telemetry

import bytes as bytes_pkg
import encoding.hex
import encoding.json
import errors
import fmt
import io
import math
import time

// A Span represents a single operation performed by a single component of the
// system.
export struct Span {
    export trace_id: TraceID `json:"traceId,omitempty" xml:"TraceID,xdefault"`,
    export span_id: SpanID `json:"spanId,omitempty" xml:"SpanID,xdefault"`,
    export trace_state: string `json:"traceState,omitempty" xml:"TraceState,xdefault"`,
    export parent_span_id: SpanID `json:"parentSpanId,omitempty" xml:"ParentSpanID,xdefault"`,
    export flags: uint32 `json:"flags,omitempty" xml:"Flags,xdefault"`,
    export name: string `json:"name" xml:"Name,xdefault"`,
    export kind: SpanKind `json:"kind,omitempty" xml:"Kind,xdefault"`,
    export start_time: time::Time `json:"startTimeUnixNano,omitempty" xml:"StartTime,xdefault"`,
    export end_time: time::Time `json:"endTimeUnixNano,omitempty" xml:"EndTime,xdefault"`,
    export attrs: [Attr] `json:"attributes,omitempty" xml:"Attrs,xdefault"`,
    export dropped_attrs: uint32 `json:"droppedAttributesCount,omitempty" xml:"DroppedAttrs,xdefault"`,
    export events: [&SpanEvent] `json:"events,omitempty" xml:"Events,xdefault"`,
    export dropped_events: uint32 `json:"droppedEventsCount,omitempty" xml:"DroppedEvents,xdefault"`,
    export links: [&SpanLink] `json:"links,omitempty" xml:"Links,xdefault"`,
    export dropped_links: uint32 `json:"droppedLinksCount,omitempty" xml:"DroppedLinks,xdefault"`,
    export status: &Status `json:"status,omitempty" xml:"Status,xdefault"`,
}

// MarshalJSON encodes s into OTLP formatted JSON.
export function (s: Span).marshal_json() -> ([byte], Error) {
    let mutable start_t = s.start_time.unix_nano()
    if s.start_time.is_zero() or (start_t < 0) {
        start_t = 0
    }
    let mutable end_t = s.end_time.unix_nano()
    if s.end_time.is_zero() or (end_t < 0) {
        end_t = 0
    }
    let mutable parent_span_id: string = ""
    if not s.parent_span_id.is_empty() {
        let b = ([byte])::with_length(hex::encoded_len(SPAN_ID_SIZE))
        hex::encode(b, s.parent_span_id[..])
        parent_span_id = (b as string)
    }
    type Alias = Span
    return json::marshal(struct { export Alias, export parent_span_id: string `json:"parentSpanId,omitempty" xml:"ParentSpanID,xdefault"`, export start_time: uint64 `json:"startTimeUnixNano,omitempty" xml:"StartTime,xdefault"`, export end_time: uint64 `json:"endTimeUnixNano,omitempty" xml:"EndTime,xdefault"` } { Alias: (s as Alias), parent_span_id: parent_span_id, start_time: (start_t as uint64), end_time: (end_t as uint64) })
}

// UnmarshalJSON decodes the OTLP formatted JSON contained in data into s.
export function (mutable s: &Span).unmarshal_json(data: [byte]) -> Error {
    let decoder = json::new_decoder(bytes_pkg::new_reader(data))
    let (t, mutable err) = decoder.token()
    if err != nil {
        return err
    }
    if t != ('{' as json::Delim) {
        return errors::new("invalid Span type")
    }
    while decoder.more() {
        let (key_iface, mutable err_1) = decoder.token()
        if err_1 != nil {
            if errors::is(err_1, io::eof) {
                return nil
            }
            return err_1
        }
        let (key, ok) = try_as<string>(key_iface)
        if not ok {
            return fmt::errorf("invalid Span field: %#v", key_iface)
        }
        when key is {
            "traceId" | "trace_id" => {
                err_1 = decoder.decode(&s.trace_id)
            }
            "spanId" | "span_id" => {
                err_1 = decoder.decode(&s.span_id)
            }
            "traceState" | "trace_state" => {
                err_1 = decoder.decode(&s.trace_state)
            }
            "parentSpanId" | "parent_span_id" => {
                err_1 = decoder.decode(&s.parent_span_id)
            }
            "flags" => {
                err_1 = decoder.decode(&s.flags)
            }
            "name" => {
                err_1 = decoder.decode(&s.name)
            }
            "kind" => {
                err_1 = decoder.decode(&s.kind)
            }
            "startTimeUnixNano" | "start_time_unix_nano" => {
                let val: ProtoUint64 = 0
                err_1 = decoder.decode(&val)
                let v = (min(val.uint64(), math::MAX_INT64) as int64)
                s.start_time = time::unix(0, v)
            }
            "endTimeUnixNano" | "end_time_unix_nano" => {
                let val_1: ProtoUint64 = 0
                err_1 = decoder.decode(&val_1)
                let v_1 = (min(val_1.uint64(), math::MAX_INT64) as int64)
                s.end_time = time::unix(0, v_1)
            }
            "attributes" => {
                err_1 = decoder.decode(&s.attrs)
            }
            "droppedAttributesCount" | "dropped_attributes_count" => {
                err_1 = decoder.decode(&s.dropped_attrs)
            }
            "events" => {
                err_1 = decoder.decode(&s.events)
            }
            "droppedEventsCount" | "dropped_events_count" => {
                err_1 = decoder.decode(&s.dropped_events)
            }
            "links" => {
                err_1 = decoder.decode(&s.links)
            }
            "droppedLinksCount" | "dropped_links_count" => {
                err_1 = decoder.decode(&s.dropped_links)
            }
            "status" => {
                err_1 = decoder.decode(&s.status)
            }
            _ => {
            }
        }
        if err_1 != nil {
            return err_1
        }
    }
    return nil
}

// SpanFlags represents constants used to interpret the
// Span.flags field, which is protobuf 'fixed32' type and is to
// be used as bit-fields. Each non-zero value defined in this enum is
// a bit-mask.  To extract the bit-field, for example, use an
// expression like:
//
//	(span.flags & SPAN_FLAGS_TRACE_FLAGS_MASK)
//
// See https://www.w3.org/TR/trace-context-2/#trace-flags for the flag definitions.
//
// Note that Span flags were introduced in version 1.1 of the
// OpenTelemetry protocol.  Older Span producers do not set this
// field, consequently consumers should not rely on the absence of a
// particular flag bit to indicate the presence of a particular feature.
export type SpanFlags = int32

// SpanFlagsTraceFlagsMask is a mask for trace-flags.
//
// Bits 0-7 are used for trace flags.
export const SPAN_FLAGS_TRACE_FLAGS_MASK: SpanFlags = 255
// SpanFlagsContextHasIsRemoteMask is a mask for HAS_IS_REMOTE status.
//
// Bits 8 and 9 are used to indicate that the parent span or link span is
// remote. Bit 8 (`HAS_IS_REMOTE`) indicates whether the value is known.
export const SPAN_FLAGS_CONTEXT_HAS_IS_REMOTE_MASK: SpanFlags = 256
// SpanFlagsContextIsRemoteMask is a mask for IS_REMOTE status.
//
// Bits 8 and 9 are used to indicate that the parent span or link span is
// remote. Bit 9 (`IS_REMOTE`) indicates whether the span or link is
// remote.
export const SPAN_FLAGS_CONTEXT_IS_REMOTE_MASK: SpanFlags = 512

// SpanKind is the type of span. Can be used to specify additional relationships between spans
// in addition to a parent/child relationship.
export type SpanKind = int32

// SpanKindInternal indicates that the span represents an internal
// operation within an application, as opposed to an operation happening at
// the boundaries.
export const SPAN_KIND_INTERNAL: SpanKind = 1
// SpanKindServer indicates that the span covers server-side handling of an
// RPC or other remote network request.
export const SPAN_KIND_SERVER: SpanKind = 2
// SpanKindClient indicates that the span describes a request to some
// remote service.
export const SPAN_KIND_CLIENT: SpanKind = 3
// SpanKindProducer indicates that the span describes a producer sending a
// message to a broker. Unlike SpanKindClient and SpanKindServer, there is
// often no direct critical path latency relationship between producer and
// consumer spans. A SpanKindProducer span ends when the message was
// accepted by the broker while the logical processing of the message might
// span a much longer time.
export const SPAN_KIND_PRODUCER: SpanKind = 4
// SpanKindConsumer indicates that the span describes a consumer receiving
// a message from a broker. Like SpanKindProducer, there is often no direct
// critical path latency relationship between producer and consumer spans.
export const SPAN_KIND_CONSUMER: SpanKind = 5

// SpanEvent is a time-stamped annotation of the span, consisting of
// user-supplied text description and key-value pairs.
export struct SpanEvent {
    export time: time::Time `json:"timeUnixNano,omitempty" xml:"Time,xdefault"`,
    export name: string `json:"name,omitempty" xml:"Name,xdefault"`,
    export attrs: [Attr] `json:"attributes,omitempty" xml:"Attrs,xdefault"`,
    export dropped_attrs: uint32 `json:"droppedAttributesCount,omitempty" xml:"DroppedAttrs,xdefault"`,
}

// MarshalJSON encodes e into OTLP formatted JSON.
export function (se: SpanEvent).marshal_json() -> ([byte], Error) {
    let mutable t = se.time.unix_nano()
    if se.time.is_zero() or (t < 0) {
        t = 0
    }
    type Alias = SpanEvent
    return json::marshal(struct { export Alias, export time: uint64 `json:"timeUnixNano,omitempty" xml:"Time,xdefault"` } { Alias: (se as Alias), time: (t as uint64) })
}

// UnmarshalJSON decodes the OTLP formatted JSON contained in data into se.
export function (mutable se: &SpanEvent).unmarshal_json(data: [byte]) -> Error {
    let decoder = json::new_decoder(bytes_pkg::new_reader(data))
    let (t, mutable err) = decoder.token()
    if err != nil {
        return err
    }
    if t != ('{' as json::Delim) {
        return errors::new("invalid SpanEvent type")
    }
    while decoder.more() {
        let (key_iface, mutable err_1) = decoder.token()
        if err_1 != nil {
            if errors::is(err_1, io::eof) {
                return nil
            }
            return err_1
        }
        let (key, ok) = try_as<string>(key_iface)
        if not ok {
            return fmt::errorf("invalid SpanEvent field: %#v", key_iface)
        }
        when key is {
            "timeUnixNano" | "time_unix_nano" => {
                let val: ProtoUint64 = 0
                err_1 = decoder.decode(&val)
                let v = (min(val.uint64(), math::MAX_INT64) as int64)
                se.time = time::unix(0, v)
            }
            "name" => {
                err_1 = decoder.decode(&se.name)
            }
            "attributes" => {
                err_1 = decoder.decode(&se.attrs)
            }
            "droppedAttributesCount" | "dropped_attributes_count" => {
                err_1 = decoder.decode(&se.dropped_attrs)
            }
            _ => {
            }
        }
        if err_1 != nil {
            return err_1
        }
    }
    return nil
}

// SpanLink is a reference from the current span to another span in the same
// trace or in a different trace. For example, this can be used in batching
// operations, where a single batch handler processes multiple requests from
// different traces or when the handler receives a request from a different
// project.
export struct SpanLink {
    export trace_id: TraceID `json:"traceId,omitempty" xml:"TraceID,xdefault"`,
    export span_id: SpanID `json:"spanId,omitempty" xml:"SpanID,xdefault"`,
    export trace_state: string `json:"traceState,omitempty" xml:"TraceState,xdefault"`,
    export attrs: [Attr] `json:"attributes,omitempty" xml:"Attrs,xdefault"`,
    export dropped_attrs: uint32 `json:"droppedAttributesCount,omitempty" xml:"DroppedAttrs,xdefault"`,
    export flags: uint32 `json:"flags,omitempty" xml:"Flags,xdefault"`,
}

// UnmarshalJSON decodes the OTLP formatted JSON contained in data into sl.
export function (sl: &SpanLink).unmarshal_json(data: [byte]) -> Error {
    let decoder = json::new_decoder(bytes_pkg::new_reader(data))
    let (t, mutable err) = decoder.token()
    if err != nil {
        return err
    }
    if t != ('{' as json::Delim) {
        return errors::new("invalid SpanLink type")
    }
    while decoder.more() {
        let (key_iface, mutable err_1) = decoder.token()
        if err_1 != nil {
            if errors::is(err_1, io::eof) {
                return nil
            }
            return err_1
        }
        let (key, ok) = try_as<string>(key_iface)
        if not ok {
            return fmt::errorf("invalid SpanLink field: %#v", key_iface)
        }
        when key is {
            "traceId" | "trace_id" => {
                err_1 = decoder.decode(&sl.trace_id)
            }
            "spanId" | "span_id" => {
                err_1 = decoder.decode(&sl.span_id)
            }
            "traceState" | "trace_state" => {
                err_1 = decoder.decode(&sl.trace_state)
            }
            "attributes" => {
                err_1 = decoder.decode(&sl.attrs)
            }
            "droppedAttributesCount" | "dropped_attributes_count" => {
                err_1 = decoder.decode(&sl.dropped_attrs)
            }
            "flags" => {
                err_1 = decoder.decode(&sl.flags)
            }
            _ => {
            }
        }
        if err_1 != nil {
            return err_1
        }
    }
    return nil
}
