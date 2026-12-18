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

import sync
import time
import "go.opencensus.io/internal"

const MAX_BUCKET_SIZE = 100000
const DEFAULT_BUCKET_SIZE = 10

let mutable ssmu: sync::RWMutex
let mutable span_stores = ({string: &SpanStore})::new()

// This exists purely to avoid exposing internal methods used by z-Pages externally.
struct InternalOnly {
}

function init() {
    internal::trace = &InternalOnly {}
}

// ReportActiveSpans returns the active spans for the given name.
export function (i: InternalOnly).report_active_spans(name: string) -> [&SpanData] {
    let s = span_store_for_name(name)
    if s == nil {
        return nil
    }
    let mutable out: [&SpanData] = nil
    s.mu.lock()
    defer s.mu.unlock()
    for (active_span, _) in s.active {
        {
            let (s_1, ok) = try_as<&Span_1>(active_span)
            if ok {
                out = out.appending(s_1.make_span_data())
            }
        }
    }
    return out
}

// ReportSpansByError returns a sample of error spans.
//
// If code is nonzero, only spans with that status code are returned.
export function (i: InternalOnly).report_spans_by_error(name: string, code: int32) -> [&SpanData] {
    let s = span_store_for_name(name)
    if s == nil {
        return nil
    }
    let mutable out: [&SpanData] = nil
    s.mu.lock()
    defer s.mu.unlock()
    if code != 0 {
        {
            let (b, ok) = s.errors[code]
            if ok {
                for sd in b.buffer {
                    if sd == nil {
                        break
                    }
                    out = out.appending(sd)
                }
            }
        }
    } else {
        for (_, b_1) in s.errors {
            for sd_1 in b_1.buffer {
                if sd_1 == nil {
                    break
                }
                out = out.appending(sd_1)
            }
        }
    }
    return out
}

// ConfigureBucketSizes sets the number of spans to keep per latency and error
// bucket for different span names.
export function (i: InternalOnly).configure_bucket_sizes(bcs: [internal::BucketConfiguration]) {
    for bc in bcs {
        let mutable latency_bucket_size = bc.max_requests_succeeded
        if latency_bucket_size < 0 {
            latency_bucket_size = 0
        }
        if latency_bucket_size > MAX_BUCKET_SIZE {
            latency_bucket_size = MAX_BUCKET_SIZE
        }
        let mutable error_bucket_size = bc.max_requests_errors
        if error_bucket_size < 0 {
            error_bucket_size = 0
        }
        if error_bucket_size > MAX_BUCKET_SIZE {
            error_bucket_size = MAX_BUCKET_SIZE
        }
        span_store_set_size(bc.name, latency_bucket_size, error_bucket_size)
    }
}

// ReportSpansPerMethod returns a summary of what spans are being stored for each span name.
export function (i: InternalOnly).report_spans_per_method() -> {string: internal::PerMethodSummary} {
    let mutable out = ({string: internal::PerMethodSummary})::new()
    ssmu.r_lock()
    defer ssmu.r_unlock()
    for (name, s) in span_stores {
        s.mu.lock()
        let mutable p = internal::PerMethodSummary { active: s.active.length() }
        for (code, b) in s.errors {
            p.error_buckets = p.error_buckets.appending(internal::ErrorBucketSummary { error_code: code, size: b.size() })
        }
        for (i_1, b_1) in s.latency {
            let (min_1, max_1) = latency_bucket_bounds(i_1)
            p.latency_buckets = p.latency_buckets.appending(internal::LatencyBucketSummary { min_latency: min_1, max_latency: max_1, size: b_1.size() })
        }
        s.mu.unlock()
        out[name] = p
    }
    return out
}

// ReportSpansByLatency returns a sample of successful spans.
//
// minLatency is the minimum latency of spans to be returned.
// maxLatency, if nonzero, is the maximum latency of spans to be returned.
export function (i: InternalOnly).report_spans_by_latency(name: string, min_latency: time::Duration, max_latency: time::Duration) -> [&SpanData] {
    let s = span_store_for_name(name)
    if s == nil {
        return nil
    }
    let mutable out: [&SpanData] = nil
    s.mu.lock()
    defer s.mu.unlock()
    for (i_1, b) in s.latency {
        let (min_1, max_1) = latency_bucket_bounds(i_1)
        if ((i_1 + 1) != s.latency.length()) and (max_1 <= min_latency) {
            continue
        }
        if (max_latency != 0) and (max_latency < min_1) {
            continue
        }
        for sd in b.buffer {
            if sd == nil {
                break
            }
            if (min_latency != 0) or (max_latency != 0) {
                let d = sd.end_time.sub(sd.start_time)
                if d < min_latency {
                    continue
                }
                if (max_latency != 0) and (d > max_latency) {
                    continue
                }
            }
            out = out.appending(sd)
        }
    }
    return out
}

// spanStore keeps track of spans stored for a particular span name.
//
// It contains all active spans; a sample of spans for failed requests,
// categorized by error code; and a sample of spans for successful requests,
// bucketed by latency.
struct SpanStore {
    mu: sync::Mutex,
    active: {SpanInterface: struct {}},
    errors: {int32: &Bucket},
    latency: [Bucket],
    max_spans_per_error_bucket: integer,
}

// newSpanStore creates a span store.
function new_span_store(name: string, latency_bucket_size: integer, error_bucket_size: integer) -> &SpanStore {
    let mutable s = &SpanStore { active: ({SpanInterface: struct {}})::new(), latency: ([Bucket])::with_length(default_latencies.length() + 1), max_spans_per_error_bucket: error_bucket_size }
    for i in 0..<s.latency.length() {
        s.latency[i] = make_bucket(latency_bucket_size)
    }
    return s
}

// spanStoreForName returns the spanStore for the given name.
//
// It returns nil if it doesn't exist.
function span_store_for_name(name: string) -> &SpanStore {
    let mutable s: &SpanStore = nil
    ssmu.r_lock()
    (s, _) = span_stores[name]
    ssmu.r_unlock()
    return s
}

// spanStoreForNameCreateIfNew returns the spanStore for the given name.
//
// It creates it if it didn't exist.
function span_store_for_name_create_if_new(name: string) -> &SpanStore {
    ssmu.r_lock()
    let (mutable s, mutable ok) = span_stores[name]
    ssmu.r_unlock()
    if ok {
        return s
    }
    ssmu.lock()
    defer ssmu.unlock()
    (s, ok) = span_stores[name]
    if ok {
        return s
    }
    s = new_span_store(name, DEFAULT_BUCKET_SIZE, DEFAULT_BUCKET_SIZE)
    span_stores[name] = s
    return s
}

// spanStoreSetSize resizes the spanStore for the given name.
//
// It creates it if it didn't exist.
function span_store_set_size(name: string, latency_bucket_size: integer, error_bucket_size: integer) {
    ssmu.r_lock()
    let (mutable s, mutable ok) = span_stores[name]
    ssmu.r_unlock()
    if ok {
        s.resize(latency_bucket_size, error_bucket_size)
        return
    }
    ssmu.lock()
    defer ssmu.unlock()
    (s, ok) = span_stores[name]
    if ok {
        s.resize(latency_bucket_size, error_bucket_size)
        return
    }
    s = new_span_store(name, latency_bucket_size, error_bucket_size)
    span_stores[name] = s
}

function (mutable s: &SpanStore).resize(latency_bucket_size: integer, error_bucket_size: integer) {
    s.mu.lock()
    for i in 0..<s.latency.length() {
        s.latency[i].resize(latency_bucket_size)
    }
    for (_, b) in s.errors {
        b.resize(error_bucket_size)
    }
    s.max_spans_per_error_bucket = error_bucket_size
    s.mu.unlock()
}

// add adds a span to the active bucket of the spanStore.
function (mutable s: &SpanStore).add(span: SpanInterface) {
    s.mu.lock()
    s.active[span] = struct {} {}
    s.mu.unlock()
}

// finished removes a span from the active set, and adds a corresponding
// SpanData to a latency or error bucket.
function (mutable s: &SpanStore).finished(span: SpanInterface, sd: &SpanData) {
    let mutable latency = sd.end_time.sub(sd.start_time)
    if latency < 0 {
        latency = 0
    }
    let code = sd.Status.code
    s.mu.lock()
    s.active.remove(span)
    if code == 0 {
        s.latency[latency_bucket(latency)].add(sd)
    } else {
        if s.errors == nil {
            s.errors = ({int32: &Bucket})::new()
        }
        {
            let b = s.errors[code]
            if b != nil {
                b.add(sd)
            } else {
                let b_1 = make_bucket(s.max_spans_per_error_bucket)
                s.errors[code] = &b_1
                b_1.add(sd)
            }
        }
    }
    s.mu.unlock()
}
