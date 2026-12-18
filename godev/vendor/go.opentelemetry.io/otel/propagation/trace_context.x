// Copyright The OpenTelemetry Authors
// SPDX-License-Identifier: Apache-2.0

module propagation

import context
import encoding.hex
import fmt
import strings
import "go.opentelemetry.io/otel/trace"

const SUPPORTED_VERSION = 0
const MAX_VERSION = 254
const TRACEPARENT_HEADER = "traceparent"
const TRACESTATE_HEADER = "tracestate"
const DELIMITER = "-"

// TraceContext is a propagator that supports the W3C Trace Context format
// (https://www.w3.org/TR/trace-context/)
//
// This propagator will propagate the traceparent and tracestate headers to
// guarantee traces are not broken. It is up to the users of this propagator
// to choose if they want to participate in a trace by modifying the
// traceparent header and relevant parts of the tracestate header containing
// their proprietary information.
export struct TraceContext {
}

let _: TextMapPropagator = TraceContext {}
let version_part = fmt::sprintf("%.2X", SUPPORTED_VERSION)

// Inject injects the trace context from ctx into carrier.
export function (self_recv: TraceContext).inject(ctx: context::Context, carrier: TextMapCarrier) {
    let sc = trace::span_context_from_context(ctx)
    if not sc.is_valid() {
        return
    }
    {
        let ts = sc.trace_state().string()
        if ts != "" {
            carrier.set(TRACESTATE_HEADER, ts)
        }
    }
    let flags = sc.trace_flags() & (trace::FLAGS_SAMPLED | trace::FLAGS_RANDOM)
    let sb: strings::Builder = strings::Builder {}
    sb.grow(2 + 32 + 16 + 2 + 3)
    (_, _) = sb.write_string(version_part)
    let trace_id = sc.trace_id()
    let span_id = sc.span_id()
    let flag_byte = ([byte; 1]) { (flags as byte) }
    let buf: [byte; 32] = ([byte; 32])::zero()
    for src in ([[byte]]) { trace_id[..], span_id[..], flag_byte[..] } {
        _ = sb.write_byte(DELIMITER[0])
        let n = hex::encode(buf[..], src)
        (_, _) = sb.write(buf[..<n])
    }
    carrier.set(TRACEPARENT_HEADER, sb.string())
}

// Extract reads tracecontext from the carrier into a returned Context.
//
// The returned Context will be a copy of ctx and contain the extracted
// tracecontext as the remote SpanContext. If the extracted tracecontext is
// invalid, the passed ctx will be returned directly instead.
export function (tc: TraceContext).extract(ctx: context::Context, carrier: TextMapCarrier) -> context::Context {
    let sc = tc.extract_1(carrier)
    if not sc.is_valid() {
        return ctx
    }
    return trace::context_with_remote_span_context(ctx, sc)
}

function (self_recv: TraceContext).extract_1(carrier: TextMapCarrier) -> trace::SpanContext {
    let h = carrier.get(TRACEPARENT_HEADER)
    if h == "" {
        return trace::SpanContext {}
    }
    let ver: [byte; 1] = ([byte; 1])::zero()
    if not extract_part(ver[..], &h, 2) {
        return trace::SpanContext {}
    }
    let version = (ver[0] as integer)
    if version > MAX_VERSION {
        return trace::SpanContext {}
    }
    let mutable scc: trace::SpanContextConfig = trace::SpanContextConfig {}
    if not extract_part(scc.trace_id[..], &h, 32) {
        return trace::SpanContext {}
    }
    if not extract_part(scc.span_id[..], &h, 16) {
        return trace::SpanContext {}
    }
    let opts: [byte; 1] = ([byte; 1])::zero()
    if not extract_part(opts[..], &h, 2) {
        return trace::SpanContext {}
    }
    if (version == 0) and ((h != "") or (opts[0] > 3)) {
        return trace::SpanContext {}
    }
    scc.trace_flags = (opts[0] as trace::TraceFlags) & (trace::FLAGS_SAMPLED | trace::FLAGS_RANDOM)
    (scc.trace_state, _) = trace::parse_trace_state(carrier.get(TRACESTATE_HEADER))
    scc.remote = true
    let sc = trace::new_span_context(scc)
    if not sc.is_valid() {
        return trace::SpanContext {}
    }
    return sc
}

// upperHex detect hex is upper case Unicode characters.
function upper_hex(v: string) -> boolean {
    for c in v {
        if (c >= 'A') and (c <= 'F') {
            return true
        }
    }
    return false
}

function extract_part(dst: [byte], h: &string, n: integer) -> boolean {
    let (part, left, _) = strings::cut(*h, DELIMITER)
    *h = left
    if (part.length() != n) or upper_hex(part) {
        return false
    }
    {
        let (p, err) = hex::decode(dst, (part as [byte]))
        if (err != nil) or (p != (n / 2)) {
            return false
        }
    }
    return true
}

// Fields returns the keys who's values are set with Inject.
export function (self_recv: TraceContext).fields() -> [string] {
    return ([string]) { TRACEPARENT_HEADER, TRACESTATE_HEADER }
}
