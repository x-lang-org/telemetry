// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module http2

// WriteScheduler is the interface implemented by HTTP/2 write schedulers.
// Methods are never called concurrently.
//
// Deprecated: User-provided write schedulers are deprecated.
export interface WriteScheduler {
    function open_stream(stream_id: uint32, options: OpenStreamOptions)
    function close_stream(stream_id: uint32)
    function adjust_stream(stream_id: uint32, priority: PriorityParam)
    function push(wr: FrameWriteRequest)
    function pop() -> (FrameWriteRequest, boolean)
}

// OpenStreamOptions specifies extra options for WriteScheduler.OpenStream.
//
// Deprecated: User-provided write schedulers are deprecated.
export struct OpenStreamOptions {
    export pusher_id: uint32 `json:"PusherID" xml:"PusherID,xdefault"`,
    priority: PriorityParam,
}

// PriorityWriteSchedulerConfig configures a priorityWriteScheduler.
//
// Deprecated: User-provided write schedulers are deprecated.
export struct PriorityWriteSchedulerConfig {
    export max_closed_nodes_in_tree: integer `json:"MaxClosedNodesInTree" xml:"MaxClosedNodesInTree,xdefault"`,
    export max_idle_nodes_in_tree: integer `json:"MaxIdleNodesInTree" xml:"MaxIdleNodesInTree,xdefault"`,
    export throttle_out_of_order_writes: boolean `json:"ThrottleOutOfOrderWrites" xml:"ThrottleOutOfOrderWrites,xdefault"`,
}
