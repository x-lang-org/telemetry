// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

//x:build !(go1.27 && !http2legacy)

module http2

import fmt
import math
import sort

// RFC 7540, Section 5.3.5: the default weight is 16.
const PRIORITY_DEFAULT_WEIGHT_RFC7540 = 15

// NewPriorityWriteScheduler constructs a WriteScheduler that schedules
// frames by following HTTP/2 priorities as described in RFC 7540 Section 5.3.
// If cfg is nil, default options are used.
//
// Deprecated: The RFC 7540 write scheduler has known bugs and performance issues,
// and RFC 7540 prioritization was deprecated in RFC 9113.
export function new_priority_write_scheduler(cfg: &PriorityWriteSchedulerConfig) -> WriteScheduler {
    return new_priority_write_scheduler_rfc7540(cfg)
}

function new_priority_write_scheduler_rfc7540(mutable cfg: &PriorityWriteSchedulerConfig) -> WriteScheduler {
    if cfg == nil {
        cfg = &PriorityWriteSchedulerConfig { max_closed_nodes_in_tree: 10, max_idle_nodes_in_tree: 10, throttle_out_of_order_writes: false }
    }
    let mutable ws = &PriorityWriteSchedulerRFC7540 { nodes: ({uint32: &PriorityNodeRFC7540})::new(), max_closed_nodes_in_tree: cfg.max_closed_nodes_in_tree, max_idle_nodes_in_tree: cfg.max_idle_nodes_in_tree, enable_write_throttle: cfg.throttle_out_of_order_writes }
    ws.nodes[0] = &ws.root
    if cfg.throttle_out_of_order_writes {
        ws.write_throttle_limit = 1024
    } else {
        ws.write_throttle_limit = math::MAX_INT32
    }
    return ws
}

type PriorityNodeStateRFC7540 = integer

const PRIORITY_NODE_OPEN_RFC7540: PriorityNodeStateRFC7540 = 0
const PRIORITY_NODE_CLOSED_RFC7540: PriorityNodeStateRFC7540 = 1
const PRIORITY_NODE_IDLE_RFC7540: PriorityNodeStateRFC7540 = 2

// priorityNodeRFC7540 is a node in an HTTP/2 priority tree.
// Each node is associated with a single stream ID.
// See RFC 7540, Section 5.3.
struct PriorityNodeRFC7540 {
    q: WriteQueue,
    id: uint32,
    weight: uint8,
    state: PriorityNodeStateRFC7540,
    bytes: int64,
    subtree_bytes: int64,
    parent: &PriorityNodeRFC7540,
    kids: &PriorityNodeRFC7540,
    prev: &PriorityNodeRFC7540,
    next: &PriorityNodeRFC7540,
}

function (mutable n: &PriorityNodeRFC7540).set_parent(mutable parent: &PriorityNodeRFC7540) {
    if n == parent {
        panic("setParent to self")
    }
    if n.parent == parent {
        return
    }
    {
        let mutable parent_1 = n.parent
        if parent_1 != nil {
            if n.prev == nil {
                parent_1.kids = n.next
            } else {
                n.prev.next = n.next
            }
            if n.next != nil {
                n.next.prev = n.prev
            }
        }
    }
    n.parent = parent
    if parent == nil {
        n.next = nil
        n.prev = nil
    } else {
        n.next = parent.kids
        n.prev = nil
        if n.next != nil {
            n.next.prev = n
        }
        parent.kids = n
    }
}

function (mutable n: &PriorityNodeRFC7540).add_bytes(b: int64) {
    n.bytes += b
    while n != nil {
        n.subtree_bytes += b
        n = n.parent
    }
}

// walkReadyInOrder iterates over the tree in priority order, calling f for each node
// with a non-empty write queue. When f returns true, this function returns true and the
// walk halts. tmp is used as scratch space for sorting.
//
// f(n, openParent) takes two arguments: the node to visit, n, and a bool that is true
// if any ancestor p of n is still open (ignoring the root node).
function (n: &PriorityNodeRFC7540).walk_ready_in_order(mutable open_parent: boolean, tmp: &[&PriorityNodeRFC7540], f: (&PriorityNodeRFC7540, boolean) -> boolean) -> boolean {
    if not n.q.empty() and f(n, open_parent) {
        return true
    }
    if n.kids == nil {
        return false
    }
    if n.id != 0 {
        open_parent = open_parent or (n.state == PRIORITY_NODE_OPEN_RFC7540)
    }
    let w = n.kids.weight
    let mutable need_sort = false
    {
        let mutable k = n.kids.next
        while k != nil {
            if k.weight != w {
                need_sort = true
                break
            }
            k = k.next
        }
    }
    if not need_sort {
        {
            let mutable k_1 = n.kids
            while k_1 != nil {
                if k_1.walk_ready_in_order(open_parent, tmp, f) {
                    return true
                }
                k_1 = k_1.next
            }
        }
        return false
    }
    *tmp = (*tmp)[..<0]
    while n.kids != nil {
        *tmp = (*tmp).appending(n.kids)
        n.kids.set_parent(nil)
    }
    sort::sort(((*tmp) as SortPriorityNodeSiblingsRFC7540))
    {
        let mutable i = (*tmp).length() - 1
        while i >= 0 {
            (*tmp)[i].set_parent(n)
            i -= 1
        }
    }
    {
        let mutable k_2 = n.kids
        while k_2 != nil {
            if k_2.walk_ready_in_order(open_parent, tmp, f) {
                return true
            }
            k_2 = k_2.next
        }
    }
    return false
}

type SortPriorityNodeSiblingsRFC7540 = [&PriorityNodeRFC7540]

export function (z: SortPriorityNodeSiblingsRFC7540).len() -> integer {
    return z.length()
}

export function (mutable z: SortPriorityNodeSiblingsRFC7540).swap(i: integer, k: integer) {
    (z[i], z[k]) = (z[k], z[i])
}

export function (z: SortPriorityNodeSiblingsRFC7540).less(i: integer, k: integer) -> boolean {
    let (wi, bi) = ((z[i].weight as float) + 1, (z[i].subtree_bytes as float))
    let (wk, bk) = ((z[k].weight as float) + 1, (z[k].subtree_bytes as float))
    if (bi == 0) and (bk == 0) {
        return wi >= wk
    }
    if bk == 0 {
        return false
    }
    return (bi / bk) <= (wi / wk)
}

struct PriorityWriteSchedulerRFC7540 {
    root: PriorityNodeRFC7540,
    nodes: {uint32: &PriorityNodeRFC7540},
    max_id: uint32,
    closed_nodes: [&PriorityNodeRFC7540],
    idle_nodes: [&PriorityNodeRFC7540],
    max_closed_nodes_in_tree: integer,
    max_idle_nodes_in_tree: integer,
    write_throttle_limit: int32,
    enable_write_throttle: boolean,
    tmp: [&PriorityNodeRFC7540],
    queue_pool: WriteQueuePool,
}

export function (mutable ws: &PriorityWriteSchedulerRFC7540).open_stream(stream_id: uint32, options: OpenStreamOptions) {
    {
        let mutable curr = ws.nodes[stream_id]
        if curr != nil {
            if curr.state != PRIORITY_NODE_IDLE_RFC7540 {
                panic(fmt::sprintf("stream %d already opened", stream_id))
            }
            curr.state = PRIORITY_NODE_OPEN_RFC7540
            return
        }
    }
    let mutable parent = ws.nodes[options.pusher_id]
    if parent == nil {
        parent = &ws.root
    }
    let n = &PriorityNodeRFC7540 { q: *ws.queue_pool.get(), id: stream_id, weight: PRIORITY_DEFAULT_WEIGHT_RFC7540, state: PRIORITY_NODE_OPEN_RFC7540 }
    n.set_parent(parent)
    ws.nodes[stream_id] = n
    if stream_id > ws.max_id {
        ws.max_id = stream_id
    }
}

export function (ws: &PriorityWriteSchedulerRFC7540).close_stream(stream_id: uint32) {
    if stream_id == 0 {
        panic("violation of WriteScheduler interface: cannot close stream 0")
    }
    if ws.nodes[stream_id] == nil {
        panic(fmt::sprintf("violation of WriteScheduler interface: unknown stream %d", stream_id))
    }
    if ws.nodes[stream_id].state != PRIORITY_NODE_OPEN_RFC7540 {
        panic(fmt::sprintf("violation of WriteScheduler interface: stream %d already closed", stream_id))
    }
    let mutable n = ws.nodes[stream_id]
    n.state = PRIORITY_NODE_CLOSED_RFC7540
    n.add_bytes(-n.bytes)
    let q = n.q
    ws.queue_pool.put(&q)
    if ws.max_closed_nodes_in_tree > 0 {
        ws.add_closed_or_idle_node(&ws.closed_nodes, ws.max_closed_nodes_in_tree, n)
    } else {
        ws.remove_node(n)
    }
}

export function (mutable ws: &PriorityWriteSchedulerRFC7540).adjust_stream(stream_id: uint32, priority: PriorityParam) {
    if stream_id == 0 {
        panic("adjustPriority on root")
    }
    let mutable n = ws.nodes[stream_id]
    if n == nil {
        if (stream_id <= ws.max_id) or (ws.max_idle_nodes_in_tree == 0) {
            return
        }
        ws.max_id = stream_id
        n = &PriorityNodeRFC7540 { q: *ws.queue_pool.get(), id: stream_id, weight: PRIORITY_DEFAULT_WEIGHT_RFC7540, state: PRIORITY_NODE_IDLE_RFC7540 }
        n.set_parent(&ws.root)
        ws.nodes[stream_id] = n
        ws.add_closed_or_idle_node(&ws.idle_nodes, ws.max_idle_nodes_in_tree, n)
    }
    let parent = ws.nodes[priority.stream_dep]
    if parent == nil {
        n.set_parent(&ws.root)
        n.weight = PRIORITY_DEFAULT_WEIGHT_RFC7540
        return
    }
    if n == parent {
        return
    }
    {
        let mutable x = parent.parent
        while x != nil {
            if x == n {
                parent.set_parent(n.parent)
                break
            }
            x = x.parent
        }
    }
    if priority.exclusive {
        let mutable k = parent.kids
        while k != nil {
            let next = k.next
            if k != n {
                k.set_parent(n)
            }
            k = next
        }
    }
    n.set_parent(parent)
    n.weight = priority.weight
}

export function (ws: &PriorityWriteSchedulerRFC7540).push(wr: FrameWriteRequest) {
    let mutable n: &PriorityNodeRFC7540 = nil
    if wr.is_control() {
        n = &ws.root
    } else {
        let id = wr.stream_id()
        n = ws.nodes[id]
        if n == nil {
            if wr.data_size() > 0 {
                panic("add DATA on non-open stream")
            }
            n = &ws.root
        }
    }
    n.q.push_1(wr)
}

export function (mutable ws: &PriorityWriteSchedulerRFC7540).pop() -> (FrameWriteRequest, boolean) {
    let mutable wr: FrameWriteRequest = FrameWriteRequest {}
    _ = wr
    let mutable ok: boolean = false
    _ = ok
    ws.root.walk_ready_in_order(false, &ws.tmp, function(n: &PriorityNodeRFC7540, open_parent: boolean) -> boolean {
        let mutable limit = (math::MAX_INT32 as int32)
        if open_parent {
            limit = ws.write_throttle_limit
        }
        (wr, ok) = n.q.consume_1(limit)
        if not ok {
            return false
        }
        n.add_bytes((wr.data_size() as int64))
        if open_parent {
            ws.write_throttle_limit += 1024
            if ws.write_throttle_limit < 0 {
                ws.write_throttle_limit = math::MAX_INT32
            }
        } else if ws.enable_write_throttle {
            ws.write_throttle_limit = 1024
        }
        return true
    })
    return (wr, ok)
}

function (ws: &PriorityWriteSchedulerRFC7540).add_closed_or_idle_node(list: &[&PriorityNodeRFC7540], max_size: integer, n: &PriorityNodeRFC7540) {
    if max_size == 0 {
        return
    }
    if (*list).length() == max_size {
        ws.remove_node((*list)[0])
        let x = (*list)[1..]
        (*list).copy_from(x)
        *list = (*list)[..<x.length()]
    }
    *list = (*list).appending(n)
}

function (ws: &PriorityWriteSchedulerRFC7540).remove_node(n: &PriorityNodeRFC7540) {
    while n.kids != nil {
        n.kids.set_parent(n.parent)
    }
    n.set_parent(nil)
    ws.nodes.remove(n.id)
}
