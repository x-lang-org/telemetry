// Copyright 2019, OpenCensus Authors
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

struct EvictedQueue {
    queue: [any],
    capacity: integer,
    dropped_count: integer,
}

function new_evicted_queue(capacity: integer) -> &EvictedQueue {
    let eq = &EvictedQueue { capacity: capacity, queue: ([any])::with_length(0) }
    return eq
}

function (mutable eq: &EvictedQueue).add(value: any) {
    if eq.queue.length() == eq.capacity {
        eq.queue = eq.queue[1..]
        eq.dropped_count += 1
    }
    eq.queue = eq.queue.appending(value)
}
