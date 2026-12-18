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

import time

// samplePeriod is the minimum time between accepting spans in a single bucket.
const SAMPLE_PERIOD = time::SECOND

// defaultLatencies contains the default latency bucket bounds.
// TODO: consider defaults, make configurable
let default_latencies = ([time::Duration; 8]) { 10 * time::MICROSECOND, 100 * time::MICROSECOND, time::MILLISECOND, 10 * time::MILLISECOND, 100 * time::MILLISECOND, time::SECOND, 10 * time::SECOND, time::MINUTE }

// bucket is a container for a set of spans for a particular error code or latency range.
struct Bucket {
    next_time: time::Time,
    buffer: [&SpanData],
    next_index: integer,
    overflow: boolean,
}

function make_bucket(buffer_size: integer) -> Bucket {
    return Bucket { buffer: ([&SpanData])::with_length(buffer_size) }
}

// add adds a span to the bucket, if nextTime has been reached.
function (mutable b: &Bucket).add(s: &SpanData) {
    if s.end_time.before(b.next_time) {
        return
    }
    if b.buffer.length() == 0 {
        return
    }
    b.next_time = s.end_time.add(SAMPLE_PERIOD)
    b.buffer[b.next_index] = s
    b.next_index += 1
    if b.next_index == b.buffer.length() {
        b.next_index = 0
        b.overflow = true
    }
}

// size returns the number of spans in the bucket.
function (b: &Bucket).size() -> integer {
    if b.overflow {
        return b.buffer.length()
    }
    return b.next_index
}

// span returns the ith span in the bucket.
function (b: &Bucket).span(i: integer) -> &SpanData {
    if not b.overflow {
        return b.buffer[i]
    }
    if i < (b.buffer.length() - b.next_index) {
        return b.buffer[b.next_index + i]
    }
    return b.buffer[(b.next_index + i) - b.buffer.length()]
}

// resize changes the size of the bucket to n, keeping up to n existing spans.
function (mutable b: &Bucket).resize(n: integer) {
    let cur = b.size()
    let mutable new_buffer = ([&SpanData])::with_length(n)
    if cur < n {
        {
            let mutable i = 0
            while i < cur {
                new_buffer[i] = b.span(i)
                i += 1
            }
        }
        b.buffer = new_buffer
        b.next_index = cur
        b.overflow = false
        return
    }
    {
        let mutable i_1 = 0
        while i_1 < n {
            new_buffer[i_1] = b.span((i_1 + cur) - n)
            i_1 += 1
        }
    }
    b.buffer = new_buffer
    b.next_index = 0
    b.overflow = true
}

// latencyBucket returns the appropriate bucket number for a given latency.
function latency_bucket(latency: time::Duration) -> integer {
    let mutable i = 0
    while (i < default_latencies.length()) and (latency >= default_latencies[i]) {
        i += 1
    }
    return i
}

// latencyBucketBounds returns the lower and upper bounds for a latency bucket
// number.
//
// The lower bound is inclusive, the upper bound is exclusive (except for the
// last bucket.)
function latency_bucket_bounds(index: integer) -> (time::Duration, time::Duration) {
    if index == 0 {
        return (0, default_latencies[index])
    }
    if index == default_latencies.length() {
        return (default_latencies[index - 1], (1 << 63) - 1)
    }
    return (default_latencies[index - 1], default_latencies[index])
}
