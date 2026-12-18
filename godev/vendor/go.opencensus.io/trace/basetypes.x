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

import fmt
import time

export type TraceID = [byte; 16]
// SpanID is an 8-byte identifier for a single span.
export type SpanID = [byte; 8]

export function (t: TraceID).string() -> string {
    return fmt::sprintf("%02x", t[..])
}

export function (s: SpanID).string() -> string {
    return fmt::sprintf("%02x", s[..])
}

// Annotation represents a text annotation with a set of attributes and a timestamp.
export struct Annotation {
    export time: time::Time `json:"Time" xml:"Time,xdefault"`,
    export message: string `json:"Message" xml:"Message,xdefault"`,
    export attributes: {string: any} `json:"Attributes" xml:"Attributes,xdefault"`,
}

// Attribute represents a key-value pair on a span, link or annotation.
// Construct with one of: BoolAttribute, Int64Attribute, or StringAttribute.
export struct Attribute {
    key_field: string,
    value_field: any,
}

// Key returns the attribute's key
export function (a: &Attribute).key() -> string {
    return a.key_field
}

// Value returns the attribute's value
export function (a: &Attribute).value() -> any {
    return a.value_field
}

// BoolAttribute returns a bool-valued attribute.
export function bool_attribute(key: string, value: boolean) -> Attribute {
    return Attribute { key_field: key, value_field: value }
}

// Int64Attribute returns an int64-valued attribute.
export function int64_attribute(key: string, value: int64) -> Attribute {
    return Attribute { key_field: key, value_field: value }
}

// Float64Attribute returns a float64-valued attribute.
export function float64_attribute(key: string, value: float) -> Attribute {
    return Attribute { key_field: key, value_field: value }
}

// StringAttribute returns a string-valued attribute.
export function string_attribute(key: string, value: string) -> Attribute {
    return Attribute { key_field: key, value_field: value }
}

// LinkType specifies the relationship between the span that had the link
// added, and the linked span.
export type LinkType = int32

// LinkType values.
export const LINK_TYPE_UNSPECIFIED: LinkType = 0
export const LINK_TYPE_CHILD: LinkType = 1
export const LINK_TYPE_PARENT: LinkType = 2

// Link represents a reference from one span to another span.
export struct Link {
    export trace_id: TraceID `json:"TraceID" xml:"TraceID,xdefault"`,
    export span_id: SpanID `json:"SpanID" xml:"SpanID,xdefault"`,
    export type: LinkType `json:"Type" xml:"Type,xdefault"`,
    export attributes: {string: any} `json:"Attributes" xml:"Attributes,xdefault"`,
}

// MessageEventType specifies the type of message event.
export type MessageEventType = int32

// MessageEventType values.
export const MESSAGE_EVENT_TYPE_UNSPECIFIED: MessageEventType = 0
export const MESSAGE_EVENT_TYPE_SENT: MessageEventType = 1
export const MESSAGE_EVENT_TYPE_RECV: MessageEventType = 2

// MessageEvent represents an event describing a message sent or received on the network.
export struct MessageEvent {
    export time: time::Time `json:"Time" xml:"Time,xdefault"`,
    export event_type: MessageEventType `json:"EventType" xml:"EventType,xdefault"`,
    export message_id: int64 `json:"MessageID" xml:"MessageID,xdefault"`,
    export uncompressed_byte_size: int64 `json:"UncompressedByteSize" xml:"UncompressedByteSize,xdefault"`,
    export compressed_byte_size: int64 `json:"CompressedByteSize" xml:"CompressedByteSize,xdefault"`,
}

// Status is the status of a Span.
export struct Status {
    export code: int32 `json:"Code" xml:"Code,xdefault"`,
    export message: string `json:"Message" xml:"Message,xdefault"`,
}
