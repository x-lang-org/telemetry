// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

//x:build !(go1.27 && !http2legacy)

module http2

import math

// NewRandomWriteScheduler constructs a WriteScheduler that ignores HTTP/2
// priorities. Control frames like SETTINGS and PING are written before DATA
// frames, but if no control frames are queued and multiple streams have queued
// HEADERS or DATA frames, Pop selects a ready stream arbitrarily.
//
// Deprecated: User-provided write schedulers are deprecated.
export function new_random_write_scheduler() -> WriteScheduler {
    return &RandomWriteScheduler { sq: ({uint32: &WriteQueue})::new() }
}

struct RandomWriteScheduler {
    zero: WriteQueue,
    sq: {uint32: &WriteQueue},
    queue_pool: WriteQueuePool,
}

export function (ws: &RandomWriteScheduler).open_stream(stream_id: uint32, options: OpenStreamOptions) {
}

export function (ws: &RandomWriteScheduler).close_stream(stream_id: uint32) {
    let (q, ok) = ws.sq[stream_id]
    if not ok {
        return
    }
    ws.sq.remove(stream_id)
    ws.queue_pool.put(q)
}

export function (ws: &RandomWriteScheduler).adjust_stream(stream_id: uint32, priority: PriorityParam) {
}

export function (mutable ws: &RandomWriteScheduler).push(wr: FrameWriteRequest) {
    if wr.is_control() {
        ws.zero.push_1(wr)
        return
    }
    let id = wr.stream_id()
    let (mutable q, ok) = ws.sq[id]
    if not ok {
        q = ws.queue_pool.get()
        ws.sq[id] = q
    }
    q.push_1(wr)
}

export function (ws: &RandomWriteScheduler).pop() -> (FrameWriteRequest, boolean) {
    if not ws.zero.empty() {
        return (ws.zero.shift(), true)
    }
    for (stream_id, q) in ws.sq {
        {
            let (wr, ok) = q.consume_1(math::MAX_INT32)
            if ok {
                if q.empty() {
                    ws.sq.remove(stream_id)
                    ws.queue_pool.put(q)
                }
                return (wr, true)
            }
        }
    }
    return (FrameWriteRequest {}, false)
}
