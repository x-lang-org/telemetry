// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

//x:build !(go1.27 && !http2legacy)

module http2

import fmt
import math

struct RoundRobinWriteScheduler {
    control: WriteQueue,
    streams: {uint32: &WriteQueue},
    head: &WriteQueue,
    queue_pool: WriteQueuePool,
}

// newRoundRobinWriteScheduler constructs a new write scheduler.
// The round robin scheduler prioritizes control frames
// like SETTINGS and PING over DATA frames.
// When there are no control frames to send, it performs a round-robin
// selection from the ready streams.
function new_round_robin_write_scheduler() -> WriteScheduler {
    let ws = &RoundRobinWriteScheduler { streams: ({uint32: &WriteQueue})::new() }
    return ws
}

export function (mutable ws: &RoundRobinWriteScheduler).open_stream(stream_id: uint32, options: OpenStreamOptions) {
    if ws.streams[stream_id] != nil {
        panic(fmt::errorf("stream %d already opened", stream_id))
    }
    let mutable q = ws.queue_pool.get()
    ws.streams[stream_id] = q
    if ws.head == nil {
        ws.head = q
        q.next = q
        q.prev = q
    } else {
        q.prev = ws.head.prev
        q.next = ws.head
        q.prev.next = q
        q.next.prev = q
    }
}

export function (mutable ws: &RoundRobinWriteScheduler).close_stream(stream_id: uint32) {
    let mutable q = ws.streams[stream_id]
    if q == nil {
        return
    }
    if q.next == q {
        ws.head = nil
    } else {
        q.prev.next = q.next
        q.next.prev = q.prev
        if ws.head == q {
            ws.head = q.next
        }
    }
    ws.streams.remove(stream_id)
    ws.queue_pool.put(q)
}

export function (ws: &RoundRobinWriteScheduler).adjust_stream(stream_id: uint32, priority: PriorityParam) {
}

export function (ws: &RoundRobinWriteScheduler).push(wr: FrameWriteRequest) {
    if wr.is_control() {
        ws.control.push_1(wr)
        return
    }
    let q = ws.streams[wr.stream_id()]
    if q == nil {
        if wr.data_size() > 0 {
            panic("add DATA on non-open stream")
        }
        ws.control.push_1(wr)
        return
    }
    q.push_1(wr)
}

export function (mutable ws: &RoundRobinWriteScheduler).pop() -> (FrameWriteRequest, boolean) {
    if not ws.control.empty() {
        return (ws.control.shift(), true)
    }
    if ws.head == nil {
        return (FrameWriteRequest {}, false)
    }
    let mutable q = ws.head
    loop {
        {
            let (wr, ok) = q.consume_1(math::MAX_INT32)
            if ok {
                ws.head = q.next
                return (wr, true)
            }
        }
        q = q.next
        if q == ws.head {
            break
        }
    }
    return (FrameWriteRequest {}, false)
}
