// Copyright The OpenTelemetry Authors
// SPDX-License-Identifier: Apache-2.0

module trace

import encoding.json

// FlagsSampled is a bitmask with the sampled bit set. A SpanContext
// with the sampling bit set means the span is sampled.
export const FLAGS_SAMPLED = (0x01 as TraceFlags)
// FlagsRandom is a bitmask with the random trace ID flag set. When
// set, it signals that the trace ID was generated randomly with at
// least 56 bits of randomness (W3C Trace Context Level 2).
export const FLAGS_RANDOM = (0x02 as TraceFlags)
const ERR_INVALID_HEX_ID: ErrorConst = "trace-id and span-id can only contain [0-9a-f] characters, all lowercase"
const ERR_INVALID_TRACE_ID_LENGTH: ErrorConst = "hex encoded trace-id must have length equals to 32"
const ERR_NIL_TRACE_ID: ErrorConst = "trace-id can't be all zero"
const ERR_INVALID_SPAN_ID_LENGTH: ErrorConst = "hex encoded span-id must have length equals to 16"
const ERR_NIL_SPAN_ID: ErrorConst = "span-id can't be all zero"

type ErrorConst = string

export function (e: ErrorConst).error() -> string {
    return (e as string)
}

// TraceID is a unique identity of a trace.
// nolint:revive // revive complains about stutter of `trace.TraceID`.
export type TraceID = [byte; 16]

let mutable nil_trace_id: TraceID
let _: json::Marshaler = nil_trace_id

// IsValid reports whether the trace TraceID is valid. A valid trace ID does
// not consist of zeros only.
export function (t: TraceID).is_valid() -> boolean {
    return t != nil_trace_id
}

// MarshalJSON implements a custom marshal function to encode TraceID
// as a hex string.
export function (t: TraceID).marshal_json() -> ([byte], Error) {
    let b = ([byte; 32 + 2]) { 0: '"', 33: '"' }
    let h = t.hex_bytes()
    b[1..].copy_from(h[..])
    return (b[..], nil)
}

// String returns the hex string representation form of a TraceID.
export function (t: TraceID).string() -> string {
    let h = t.hex_bytes()
    return (h[..] as string)
}

// hexBytes returns the hex string representation form of a TraceID.
function (t: TraceID).hex_bytes() -> [byte; 32] {
    return ([byte; 32]) { HEX_LU[t[0x0] >> 4], HEX_LU[t[0x0] & 0xf], HEX_LU[t[0x1] >> 4], HEX_LU[t[0x1] & 0xf], HEX_LU[t[0x2] >> 4], HEX_LU[t[0x2] & 0xf], HEX_LU[t[0x3] >> 4], HEX_LU[t[0x3] & 0xf], HEX_LU[t[0x4] >> 4], HEX_LU[t[0x4] & 0xf], HEX_LU[t[0x5] >> 4], HEX_LU[t[0x5] & 0xf], HEX_LU[t[0x6] >> 4], HEX_LU[t[0x6] & 0xf], HEX_LU[t[0x7] >> 4], HEX_LU[t[0x7] & 0xf], HEX_LU[t[0x8] >> 4], HEX_LU[t[0x8] & 0xf], HEX_LU[t[0x9] >> 4], HEX_LU[t[0x9] & 0xf], HEX_LU[t[0xa] >> 4], HEX_LU[t[0xa] & 0xf], HEX_LU[t[0xb] >> 4], HEX_LU[t[0xb] & 0xf], HEX_LU[t[0xc] >> 4], HEX_LU[t[0xc] & 0xf], HEX_LU[t[0xd] >> 4], HEX_LU[t[0xd] & 0xf], HEX_LU[t[0xe] >> 4], HEX_LU[t[0xe] & 0xf], HEX_LU[t[0xf] >> 4], HEX_LU[t[0xf] & 0xf] }
}

// SpanID is a unique identity of a span in a trace.
export type SpanID = [byte; 8]

let mutable nil_span_id: SpanID
let _: json::Marshaler = nil_span_id

// IsValid reports whether the SpanID is valid. A valid SpanID does not consist
// of zeros only.
export function (s: SpanID).is_valid() -> boolean {
    return s != nil_span_id
}

// MarshalJSON implements a custom marshal function to encode SpanID
// as a hex string.
export function (s: SpanID).marshal_json() -> ([byte], Error) {
    let b = ([byte; 16 + 2]) { 0: '"', 17: '"' }
    let h = s.hex_bytes()
    b[1..].copy_from(h[..])
    return (b[..], nil)
}

// String returns the hex string representation form of a SpanID.
export function (s: SpanID).string() -> string {
    let b = s.hex_bytes()
    return (b[..] as string)
}

function (s: SpanID).hex_bytes() -> [byte; 16] {
    return ([byte; 16]) { HEX_LU[s[0] >> 4], HEX_LU[s[0] & 0xf], HEX_LU[s[1] >> 4], HEX_LU[s[1] & 0xf], HEX_LU[s[2] >> 4], HEX_LU[s[2] & 0xf], HEX_LU[s[3] >> 4], HEX_LU[s[3] & 0xf], HEX_LU[s[4] >> 4], HEX_LU[s[4] & 0xf], HEX_LU[s[5] >> 4], HEX_LU[s[5] & 0xf], HEX_LU[s[6] >> 4], HEX_LU[s[6] & 0xf], HEX_LU[s[7] >> 4], HEX_LU[s[7] & 0xf] }
}

// TraceIDFromHex returns a TraceID from a hex string if it is compliant with
// the W3C trace-context specification.  See more at
// https://www.w3.org/TR/trace-context/#trace-id
// nolint:revive // revive complains about stutter of `trace.TraceIDFromHex`.
export function trace_id_from_hex(h: string) -> (TraceID, Error) {
    if h.length() != 32 {
        return (([byte; 16])::zero(), ERR_INVALID_TRACE_ID_LENGTH)
    }
    let mutable b: [byte; 16] = ([byte; 16])::zero()
    let mutable invalid_mark = (0 as byte)
    {
        let mutable i = 0
        while i < h.length() {
            b[i / 2] = (HEX_REV[h[i]] << 4) | HEX_REV[h[i + 1]]
            b[(i / 2) + 1] = (HEX_REV[h[i + 2]] << 4) | HEX_REV[h[i + 3]]
            invalid_mark |= HEX_REV[h[i]] | HEX_REV[h[i + 1]] | HEX_REV[h[i + 2]] | HEX_REV[h[i + 3]]
            i += 4
        }
    }
    if (invalid_mark & 0xf0) != 0 {
        return (([byte; 16])::zero(), ERR_INVALID_HEX_ID)
    }
    if invalid_mark == 0 {
        return (([byte; 16])::zero(), ERR_NIL_TRACE_ID)
    }
    return (b, nil)
}

// SpanIDFromHex returns a SpanID from a hex string if it is compliant
// with the w3c trace-context specification.
// See more at https://www.w3.org/TR/trace-context/#parent-id
export function span_id_from_hex(h: string) -> (SpanID, Error) {
    if h.length() != 16 {
        return (([byte; 8])::zero(), ERR_INVALID_SPAN_ID_LENGTH)
    }
    let mutable b: [byte; 8] = ([byte; 8])::zero()
    let mutable invalid_mark = (0 as byte)
    {
        let mutable i = 0
        while i < h.length() {
            b[i / 2] = (HEX_REV[h[i]] << 4) | HEX_REV[h[i + 1]]
            b[(i / 2) + 1] = (HEX_REV[h[i + 2]] << 4) | HEX_REV[h[i + 3]]
            invalid_mark |= HEX_REV[h[i]] | HEX_REV[h[i + 1]] | HEX_REV[h[i + 2]] | HEX_REV[h[i + 3]]
            i += 4
        }
    }
    if (invalid_mark & 0xf0) != 0 {
        return (([byte; 8])::zero(), ERR_INVALID_HEX_ID)
    }
    if invalid_mark == 0 {
        return (([byte; 8])::zero(), ERR_NIL_SPAN_ID)
    }
    return (b, nil)
}

// TraceFlags contains flags that can be set on a SpanContext.
export type TraceFlags = byte

// IsSampled reports whether the sampling bit is set in the TraceFlags.
export function (tf: TraceFlags).is_sampled() -> boolean {
    return (tf & FLAGS_SAMPLED) == FLAGS_SAMPLED
}

// WithSampled sets the sampling bit in a new copy of the TraceFlags.
export function (tf: TraceFlags).with_sampled(sampled: boolean) -> TraceFlags {
    if sampled {
        return tf | FLAGS_SAMPLED
    }
    return tf & ~(FLAGS_SAMPLED as TraceFlags)
}

// IsRandom reports whether the random bit is set in the TraceFlags.
export function (tf: TraceFlags).is_random() -> boolean {
    return (tf & FLAGS_RANDOM) == FLAGS_RANDOM
}

// WithRandom sets the random bit in a new copy of the TraceFlags.
export function (tf: TraceFlags).with_random(random: boolean) -> TraceFlags {
    if random {
        return tf | FLAGS_RANDOM
    }
    return tf & ~(FLAGS_RANDOM as TraceFlags)
}

// MarshalJSON implements a custom marshal function to encode TraceFlags
// as a hex string.
export function (tf: TraceFlags).marshal_json() -> ([byte], Error) {
    let b = ([byte; 2 + 2]) { 0: '"', 3: '"' }
    let h = tf.hex_bytes()
    b[1..].copy_from(h[..])
    return (b[..], nil)
}

// String returns the hex string representation form of TraceFlags.
export function (tf: TraceFlags).string() -> string {
    let h = tf.hex_bytes()
    return (h[..] as string)
}

function (tf: TraceFlags).hex_bytes() -> [byte; 2] {
    return ([byte; 2]) { HEX_LU[tf >> 4], HEX_LU[tf & 0xf] }
}

// SpanContextConfig contains mutable fields usable for constructing
// an immutable SpanContext.
export struct SpanContextConfig {
    export trace_id: TraceID `json:"TraceID" xml:"TraceID,xdefault"`,
    export span_id: SpanID `json:"SpanID" xml:"SpanID,xdefault"`,
    export trace_flags: TraceFlags `json:"TraceFlags" xml:"TraceFlags,xdefault"`,
    export trace_state: TraceState `json:"TraceState" xml:"TraceState,xdefault"`,
    export remote: boolean `json:"Remote" xml:"Remote,xdefault"`,
}

// NewSpanContext constructs a SpanContext using values from the provided
// SpanContextConfig.
export function new_span_context(config: SpanContextConfig) -> SpanContext {
    return SpanContext { trace_id_field: config.trace_id, span_id_field: config.span_id, trace_flags_field: config.trace_flags, trace_state_field: config.trace_state, remote: config.remote }
}

// SpanContext contains identifying trace information about a Span.
export struct SpanContext {
    trace_id_field: TraceID,
    span_id_field: SpanID,
    trace_flags_field: TraceFlags,
    trace_state_field: TraceState,
    remote: boolean,
}

let _: json::Marshaler = SpanContext {}

// IsValid reports whether the SpanContext is valid. A valid span context has a
// valid TraceID and SpanID.
export function (sc: SpanContext).is_valid() -> boolean {
    return sc.has_trace_id() and sc.has_span_id()
}

// IsRemote reports whether the SpanContext represents a remotely-created Span.
export function (sc: SpanContext).is_remote() -> boolean {
    return sc.remote
}

// WithRemote returns a copy of sc with the Remote property set to remote.
export function (sc: SpanContext).with_remote(remote: boolean) -> SpanContext {
    return SpanContext { trace_id_field: sc.trace_id_field, span_id_field: sc.span_id_field, trace_flags_field: sc.trace_flags_field, trace_state_field: sc.trace_state_field, remote: remote }
}

// TraceID returns the TraceID from the SpanContext.
export function (sc: SpanContext).trace_id() -> TraceID {
    return sc.trace_id_field
}

// HasTraceID reports whether the SpanContext has a valid TraceID.
export function (sc: SpanContext).has_trace_id() -> boolean {
    return sc.trace_id_field.is_valid()
}

// WithTraceID returns a new SpanContext with the TraceID replaced.
export function (sc: SpanContext).with_trace_id(trace_id: TraceID) -> SpanContext {
    return SpanContext { trace_id_field: trace_id, span_id_field: sc.span_id_field, trace_flags_field: sc.trace_flags_field, trace_state_field: sc.trace_state_field, remote: sc.remote }
}

// SpanID returns the SpanID from the SpanContext.
export function (sc: SpanContext).span_id() -> SpanID {
    return sc.span_id_field
}

// HasSpanID reports whether the SpanContext has a valid SpanID.
export function (sc: SpanContext).has_span_id() -> boolean {
    return sc.span_id_field.is_valid()
}

// WithSpanID returns a new SpanContext with the SpanID replaced.
export function (sc: SpanContext).with_span_id(span_id: SpanID) -> SpanContext {
    return SpanContext { trace_id_field: sc.trace_id_field, span_id_field: span_id, trace_flags_field: sc.trace_flags_field, trace_state_field: sc.trace_state_field, remote: sc.remote }
}

// TraceFlags returns the flags from the SpanContext.
export function (sc: SpanContext).trace_flags() -> TraceFlags {
    return sc.trace_flags_field
}

// IsSampled reports whether the sampling bit is set in the SpanContext's TraceFlags.
export function (sc: SpanContext).is_sampled() -> boolean {
    return sc.trace_flags_field.is_sampled()
}

// IsRandom reports whether the random bit is set in the SpanContext's TraceFlags.
export function (sc: SpanContext).is_random() -> boolean {
    return sc.trace_flags_field.is_random()
}

// WithTraceFlags returns a new SpanContext with the TraceFlags replaced.
export function (sc: SpanContext).with_trace_flags(flags: TraceFlags) -> SpanContext {
    return SpanContext { trace_id_field: sc.trace_id_field, span_id_field: sc.span_id_field, trace_flags_field: flags, trace_state_field: sc.trace_state_field, remote: sc.remote }
}

// TraceState returns the TraceState from the SpanContext.
export function (sc: SpanContext).trace_state() -> TraceState {
    return sc.trace_state_field
}

// WithTraceState returns a new SpanContext with the TraceState replaced.
export function (sc: SpanContext).with_trace_state(state: TraceState) -> SpanContext {
    return SpanContext { trace_id_field: sc.trace_id_field, span_id_field: sc.span_id_field, trace_flags_field: sc.trace_flags_field, trace_state_field: state, remote: sc.remote }
}

// Equal reports whether two SpanContext values are equal.
export function (sc: SpanContext).equal(other: SpanContext) -> boolean {
    return (sc.trace_id_field == other.trace_id_field) and (sc.span_id_field == other.span_id_field) and (sc.trace_flags_field == other.trace_flags_field) and (sc.trace_state_field.string() == other.trace_state_field.string()) and (sc.remote == other.remote)
}

// MarshalJSON implements a custom marshal function to encode a SpanContext.
export function (sc: SpanContext).marshal_json() -> ([byte], Error) {
    return json::marshal(SpanContextConfig { trace_id: sc.trace_id_field, span_id: sc.span_id_field, trace_flags: sc.trace_flags_field, trace_state: sc.trace_state_field, remote: sc.remote })
}
