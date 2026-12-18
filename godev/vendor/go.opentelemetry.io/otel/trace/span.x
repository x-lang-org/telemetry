// Copyright The OpenTelemetry Authors
// SPDX-License-Identifier: Apache-2.0

module trace

import context
import "go.opentelemetry.io/otel/attribute"
import "go.opentelemetry.io/otel/codes"
import "go.opentelemetry.io/otel/trace/embedded"

// Span is the individual component of a trace. It represents a single named
// and timed operation of a workflow that is traced. A Tracer is used to
// create a Span and it is then up to the operation the Span represents to
// properly end the Span when the operation itself ends.
//
// Warning: Methods may be added to this interface in minor releases. See
// package documentation on API implementation for information on how to set
// default behavior for unimplemented methods.
export interface Span extends embedded::Span {
    function end(options: [SpanEndOption]...)
    function add_event(name: string, options: [EventOption]...)
    function add_link(link: Link)
    function is_recording() -> boolean
    function record_error(err: Error, options: [EventOption]...)
    function span_context() -> SpanContext
    function set_status(code: codes::Code, description: string)
    function set_name(name: string)
    function set_attributes(kv: [attribute::KeyValue]...)
    function tracer_provider() -> TracerProvider
}

// Link is the relationship between two Spans. The relationship can be within
// the same Trace or across different Traces.
//
// For example, a Link is used in the following situations:
//
//  1. Batch Processing: A batch of operations may contain operations
//     associated with one or more traces/spans. Since there can only be one
//     parent SpanContext, a Link is used to keep reference to the
//     SpanContext of all operations in the batch.
//  2. Public Endpoint: A SpanContext for an in incoming client request on a
//     public endpoint should be considered untrusted. In such a case, a new
//     trace with its own identity and sampling decision needs to be created,
//     but this new trace needs to be related to the original trace in some
//     form. A Link is used to keep reference to the original SpanContext and
//     track the relationship.
export struct Link {
    export span_context: SpanContext `json:"SpanContext" xml:"SpanContext,xdefault"`,
    export attributes: [attribute::KeyValue] `json:"Attributes" xml:"Attributes,xdefault"`,
}

// LinkFromContext returns a link encapsulating the SpanContext in the provided
// ctx.
export function link_from_context(ctx: context::Context, attrs: [attribute::KeyValue]...) -> Link {
    return Link { span_context: span_context_from_context(ctx), attributes: attrs }
}

// SpanKind is the role a Span plays in a Trace.
export type SpanKind = integer

// As a convenience, these match the proto definition, see
// https://github.com/open-telemetry/opentelemetry-proto/blob/30d237e1ff3ab7aa50e0922b5bebdd93505090af/opentelemetry/proto/trace/v1/trace.proto#L101-L129
//
// The unspecified value is not a valid `SpanKind`. Use `ValidateSpanKind()`
// to coerce a span kind to a valid value.
// SpanKindUnspecified is an unspecified SpanKind and is not a valid
// SpanKind. SpanKindUnspecified should be replaced with SpanKindInternal
// if it is received.
export const SPAN_KIND_UNSPECIFIED: SpanKind = 0
// SpanKindInternal is a SpanKind for a Span that represents an internal
// operation within an application.
export const SPAN_KIND_INTERNAL: SpanKind = 1
// SpanKindServer is a SpanKind for a Span that represents the operation
// of handling a request from a client.
export const SPAN_KIND_SERVER: SpanKind = 2
// SpanKindClient is a SpanKind for a Span that represents the operation
// of client making a request to a server.
export const SPAN_KIND_CLIENT: SpanKind = 3
// SpanKindProducer is a SpanKind for a Span that represents the operation
// of a producer sending a message to a message broker. Unlike
// SpanKindClient and SpanKindServer, there is often no direct
// relationship between this kind of Span and a SpanKindConsumer kind. A
// SpanKindProducer Span will end once the message is accepted by the
// message broker which might not overlap with the processing of that
// message.
export const SPAN_KIND_PRODUCER: SpanKind = 4
// SpanKindConsumer is a SpanKind for a Span that represents the operation
// of a consumer receiving a message from a message broker. Like
// SpanKindProducer Spans, there is often no direct relationship between
// this Span and the Span that produced the message.
export const SPAN_KIND_CONSUMER: SpanKind = 5

// ValidateSpanKind returns a valid span kind value.  This will coerce
// invalid values into the default value, SpanKindInternal.
export function validate_span_kind(span_kind_1: SpanKind) -> SpanKind {
    when span_kind_1 is {
        SPAN_KIND_INTERNAL | SPAN_KIND_SERVER | SPAN_KIND_CLIENT | SPAN_KIND_PRODUCER | SPAN_KIND_CONSUMER => {
            return span_kind_1
        }
        _ => {
            return SPAN_KIND_INTERNAL
        }
    }
}

// String returns the specified name of the SpanKind in lower-case.
export function (sk: SpanKind).string() -> string {
    when sk is {
        SPAN_KIND_INTERNAL => {
            return "internal"
        }
        SPAN_KIND_SERVER => {
            return "server"
        }
        SPAN_KIND_CLIENT => {
            return "client"
        }
        SPAN_KIND_PRODUCER => {
            return "producer"
        }
        SPAN_KIND_CONSUMER => {
            return "consumer"
        }
        _ => {
            return "unspecified"
        }
    }
}
