// Copyright The OpenTelemetry Authors
// SPDX-License-Identifier: Apache-2.0

module telemetry

import encoding.hex
import errors
import fmt

const TRACE_ID_SIZE = 16
const SPAN_ID_SIZE = 8

// TraceID is a custom data type that is used for all trace IDs.
export type TraceID = [byte; TRACE_ID_SIZE]

// String returns the hex string representation form of a TraceID.
export function (tid: TraceID).string() -> string {
    return hex::encode_to_string(tid[..])
}

// IsEmpty returns false if id contains at least one non-zero byte.
export function (tid: TraceID).is_empty() -> boolean {
    return tid == ([byte; TRACE_ID_SIZE])::zero()
}

// MarshalJSON converts the trace ID into a hex string enclosed in quotes.
export function (tid: TraceID).marshal_json() -> ([byte], Error) {
    if tid.is_empty() {
        return (("\"\"" as [byte]), nil)
    }
    return marshal_json(tid[..])
}

// UnmarshalJSON inflates the trace ID from hex string, possibly enclosed in
// quotes.
export function (tid: &TraceID).unmarshal_json(data: [byte]) -> Error {
    *tid = ([byte; TRACE_ID_SIZE])::zero()
    return unmarshal_json(tid[..], data)
}

// SpanID is a custom data type that is used for all span IDs.
export type SpanID = [byte; SPAN_ID_SIZE]

// String returns the hex string representation form of a SpanID.
export function (sid: SpanID).string() -> string {
    return hex::encode_to_string(sid[..])
}

// IsEmpty returns true if the span ID contains at least one non-zero byte.
export function (sid: SpanID).is_empty() -> boolean {
    return sid == ([byte; SPAN_ID_SIZE])::zero()
}

// MarshalJSON converts span ID into a hex string enclosed in quotes.
export function (sid: SpanID).marshal_json() -> ([byte], Error) {
    if sid.is_empty() {
        return (("\"\"" as [byte]), nil)
    }
    return marshal_json(sid[..])
}

// UnmarshalJSON decodes span ID from hex string, possibly enclosed in quotes.
export function (sid: &SpanID).unmarshal_json(data: [byte]) -> Error {
    *sid = ([byte; SPAN_ID_SIZE])::zero()
    return unmarshal_json(sid[..], data)
}

// marshalJSON converts id into a hex string enclosed in quotes.
function marshal_json(id: [byte]) -> ([byte], Error) {
    let hex_len = hex::encoded_len(id.length()) + 2
    let mutable b = ([byte])::with_length(hex_len)
    hex::encode(b[1..<hex_len - 1], id)
    (b[0], b[hex_len - 1]) = ('"', '"')
    return (b, nil)
}

// unmarshalJSON inflates trace id from hex string, possibly enclosed in quotes.
function unmarshal_json(dst: [byte], mutable src: [byte]) -> Error {
    {
        let l = src.length()
        if (l >= 2) and (src[0] == '"') and (src[l - 1] == '"') {
            src = src[1..<l - 1]
        }
    }
    let n_len = src.length()
    if n_len == 0 {
        return nil
    }
    if dst.length() != hex::decoded_len(n_len) {
        return errors::new("invalid length for ID")
    }
    let (_, err) = hex::decode(dst, src)
    if err != nil {
        return fmt::errorf("cannot unmarshal ID from string '%s': %w", (src as string), err)
    }
    return nil
}
