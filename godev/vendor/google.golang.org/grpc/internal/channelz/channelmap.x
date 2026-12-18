/*
 *
 * Copyright 2018 gRPC authors.
 *
 * Licensed under the Apache License, Version 2.0 (the "License");
 * you may not use this file except in compliance with the License.
 * You may obtain a copy of the License at
 *
 *     http://www.apache.org/licenses/LICENSE-2.0
 *
 * Unless required by applicable law or agreed to in writing, software
 * distributed under the License is distributed on an "AS IS" BASIS,
 * WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
 * See the License for the specific language governing permissions and
 * limitations under the License.
 *
 */

module channelz

import fmt
import sort
import sync
import time

// entry represents a node in the channelz database.
interface Entry extends Entity {
    private function add_child(id: int64, e: Entry)
    private function delete_child(id: int64)
    private function trigger_delete()
    private function delete_self_if_ready()
    private function get_parent_id() -> int64
}

// channelMap is the storage data structure for channelz.
//
// Methods of channelMap can be divided into two categories with respect to
// locking.
//
// 1. Methods acquire the global lock.
// 2. Methods that can only be called when global lock is held.
//
// A second type of method need always to be called inside a first type of method.
struct ChannelMap {
    mu: sync::RWMutex,
    top_level_channels: {int64: struct {}},
    channels: {int64: &Channel},
    sub_channels: {int64: &SubChannel},
    sockets: {int64: &Socket},
    servers: {int64: &Server},
}

function new_channel_map() -> &ChannelMap {
    return &ChannelMap { top_level_channels: ({int64: struct {}})::new(), channels: ({int64: &Channel})::new(), sub_channels: ({int64: &SubChannel})::new(), sockets: ({int64: &Socket})::new(), servers: ({int64: &Server})::new() }
}

function (mutable c: &ChannelMap).add_server(id: int64, mutable s: &Server) {
    c.mu.lock()
    defer c.mu.unlock()
    s.cm = c
    c.servers[id] = s
}

function (mutable c: &ChannelMap).add_channel(id: int64, mutable cn: &Channel, is_top_channel: boolean, pid: int64) {
    c.mu.lock()
    defer c.mu.unlock()
    cn.trace_field.cm = c
    c.channels[id] = cn
    if is_top_channel {
        c.top_level_channels[id] = struct {} {}
    } else {
        {
            let p = c.channels[pid]
            if p != nil {
                p.add_child(id, cn)
            } else {
                logger.infof("channel %d references invalid parent ID %d", id, pid)
            }
        }
    }
}

function (mutable c: &ChannelMap).add_sub_channel(id: int64, mutable sc: &SubChannel, pid: int64) {
    c.mu.lock()
    defer c.mu.unlock()
    sc.trace_field.cm = c
    c.sub_channels[id] = sc
    {
        let p = c.channels[pid]
        if p != nil {
            p.add_child(id, sc)
        } else {
            logger.infof("subchannel %d references invalid parent ID %d", id, pid)
        }
    }
}

function (mutable c: &ChannelMap).add_socket(mutable s: &Socket) {
    c.mu.lock()
    defer c.mu.unlock()
    s.cm = c
    c.sockets[s.id] = s
    if s.parent == nil {
        logger.infof("normal socket %d has no parent", s.id)
    }
    assert_as<Entry>(s.parent).add_child(s.id, s)
}

// removeEntry triggers the removal of an entry, which may not indeed delete the
// entry, if it has to wait on the deletion of its children and until no other
// entity's channel trace references it.  It may lead to a chain of entry
// deletion. For example, deleting the last socket of a gracefully shutting down
// server will lead to the server being also deleted.
function (c: &ChannelMap).remove_entry(id: int64) {
    c.mu.lock()
    defer c.mu.unlock()
    c.find_entry(id).trigger_delete()
}

// tracedChannel represents tracing operations which are present on both
// channels and subChannels.
interface TracedChannel {
    private function get_channel_trace() -> &ChannelTrace
    private function incr_trace_ref_count()
    private function decr_trace_ref_count()
    private function get_ref_name() -> string
}

// c.mu must be held by the caller
function (c: &ChannelMap).decr_trace_ref_count(id: int64) {
    let e = c.find_entry(id)
    {
        let (v, ok) = try_as<TracedChannel>(e)
        if ok {
            v.decr_trace_ref_count()
            e.delete_self_if_ready()
        }
    }
}

// c.mu must be held by the caller.
function (c: &ChannelMap).find_entry(id: int64) -> Entry {
    {
        let (v, ok) = c.channels[id]
        if ok {
            return v
        }
    }
    {
        let (v_1, ok_1) = c.sub_channels[id]
        if ok_1 {
            return v_1
        }
    }
    {
        let (v_2, ok_2) = c.servers[id]
        if ok_2 {
            return v_2
        }
    }
    {
        let (v_3, ok_3) = c.sockets[id]
        if ok_3 {
            return v_3
        }
    }
    return &DummyEntry { id_not_found: id }
}

// c.mu must be held by the caller
//
// deleteEntry deletes an entry from the channelMap. Before calling this method,
// caller must check this entry is ready to be deleted, i.e removeEntry() has
// been called on it, and no children still exist.
function (c: &ChannelMap).delete_entry(id: int64) -> Entry {
    {
        let (v, ok) = c.sockets[id]
        if ok {
            c.sockets.remove(id)
            return v
        }
    }
    {
        let (v_1, ok_1) = c.sub_channels[id]
        if ok_1 {
            c.sub_channels.remove(id)
            return v_1
        }
    }
    {
        let (v_2, ok_2) = c.channels[id]
        if ok_2 {
            c.channels.remove(id)
            c.top_level_channels.remove(id)
            return v_2
        }
    }
    {
        let (v_3, ok_3) = c.servers[id]
        if ok_3 {
            c.servers.remove(id)
            return v_3
        }
    }
    return &DummyEntry { id_not_found: id }
}

function (c: &ChannelMap).trace_event(id: int64, desc: &TraceEvent) {
    c.mu.lock()
    defer c.mu.unlock()
    let child = c.find_entry(id)
    let (child_tc, ok) = try_as<TracedChannel>(child)
    if not ok {
        return
    }
    child_tc.get_channel_trace().append(&TraceEvent_1 { desc: desc.desc, severity: desc.severity, timestamp: time::now() })
    if desc.parent != nil {
        let parent = c.find_entry(child.get_parent_id())
        let mutable chan_type: RefChannelType = 0
        when child is {
            &Channel => {
                chan_type = REF_CHANNEL
            }
            &SubChannel => {
                chan_type = REF_SUB_CHANNEL
            }
        }
        {
            let (parent_tc, ok_1) = try_as<TracedChannel>(parent)
            if ok_1 {
                parent_tc.get_channel_trace().append(&TraceEvent_1 { desc: desc.parent.desc, severity: desc.parent.severity, timestamp: time::now(), ref_id: id, ref_name: child_tc.get_ref_name(), ref_type: chan_type })
                child_tc.incr_trace_ref_count()
            }
        }
    }
}

type Int64Slice = [int64]

export function (s: Int64Slice).len() -> integer {
    return s.length()
}

export function (mutable s: Int64Slice).swap(i: integer, j: integer) {
    (s[i], s[j]) = (s[j], s[i])
}

export function (s: Int64Slice).less(i: integer, j: integer) -> boolean {
    return s[i] < s[j]
}

function copy_map(m: {int64: string}) -> {int64: string} {
    let mutable n = ({int64: string})::new()
    for (k, v) in m {
        n[k] = v
    }
    return n
}

function (c: &ChannelMap).get_top_channels(id: int64, mutable max_results: integer) -> ([&Channel], boolean) {
    if max_results <= 0 {
        max_results = entries_per_page
    }
    c.mu.r_lock()
    defer c.mu.r_unlock()
    let l = (c.top_level_channels.length() as int64)
    let mutable ids = ([int64])::with_capacity(l)
    for (k, _) in c.top_level_channels {
        ids = ids.appending(k)
    }
    sort::sort((ids as Int64Slice))
    let idx = sort::search(ids.length(), function(i: integer) -> boolean {
        return ids[i] >= id
    })
    let mutable end = true
    let mutable t: [&Channel] = nil
    for v in ids[idx..] {
        if t.length() == max_results {
            end = false
            break
        }
        {
            let (cn, ok) = c.channels[v]
            if ok {
                t = t.appending(cn)
            }
        }
    }
    return (t, end)
}

function (c: &ChannelMap).get_servers(id: int64, mutable max_results: integer) -> ([&Server], boolean) {
    if max_results <= 0 {
        max_results = entries_per_page
    }
    c.mu.r_lock()
    defer c.mu.r_unlock()
    let mutable ids = ([int64])::with_capacity(c.servers.length())
    for (k, _) in c.servers {
        ids = ids.appending(k)
    }
    sort::sort((ids as Int64Slice))
    let idx = sort::search(ids.length(), function(i: integer) -> boolean {
        return ids[i] >= id
    })
    let mutable end = true
    let mutable s: [&Server] = nil
    for v in ids[idx..] {
        if s.length() == max_results {
            end = false
            break
        }
        {
            let (svr, ok) = c.servers[v]
            if ok {
                s = s.appending(svr)
            }
        }
    }
    return (s, end)
}

function (c: &ChannelMap).get_server_sockets(id: int64, start_id: int64, mutable max_results: integer) -> ([&Socket], boolean) {
    if max_results <= 0 {
        max_results = entries_per_page
    }
    c.mu.r_lock()
    defer c.mu.r_unlock()
    let (svr, ok) = c.servers[id]
    if not ok {
        return (nil, true)
    }
    let svrskts = svr.sockets
    let mutable ids = ([int64])::with_capacity(svrskts.length())
    let mutable sks = ([&Socket])::with_capacity(min(svrskts.length(), max_results))
    for (k, _) in svrskts {
        ids = ids.appending(k)
    }
    sort::sort((ids as Int64Slice))
    let idx = sort::search(ids.length(), function(i: integer) -> boolean {
        return ids[i] >= start_id
    })
    let mutable end = true
    for v in ids[idx..] {
        if sks.length() == max_results {
            end = false
            break
        }
        {
            let (ns, ok_1) = c.sockets[v]
            if ok_1 {
                sks = sks.appending(ns)
            }
        }
    }
    return (sks, end)
}

function (c: &ChannelMap).get_channel(id: int64) -> &Channel {
    c.mu.r_lock()
    defer c.mu.r_unlock()
    return c.channels[id]
}

function (c: &ChannelMap).get_sub_channel(id: int64) -> &SubChannel {
    c.mu.r_lock()
    defer c.mu.r_unlock()
    return c.sub_channels[id]
}

function (c: &ChannelMap).get_socket(id: int64) -> &Socket {
    c.mu.r_lock()
    defer c.mu.r_unlock()
    return c.sockets[id]
}

function (c: &ChannelMap).get_server(id: int64) -> &Server {
    c.mu.r_lock()
    defer c.mu.r_unlock()
    return c.servers[id]
}

struct DummyEntry {
    id_not_found: int64,
    export Entity,
}

export function (d: &DummyEntry).string() -> string {
    return fmt::sprintf("non-existent entity #%d", d.id_not_found)
}

export function (d: &DummyEntry).id() -> int64 {
    return d.id_not_found
}

function (d: &DummyEntry).add_child(id: int64, e: Entry) {
    logger.infof("attempt to add child of type %T with id %d to a parent (id=%d) that doesn't currently exist", e, id, d.id_not_found)
}

function (d: &DummyEntry).delete_child(id: int64) {
    logger.infof("attempt to delete child with id %d from a parent (id=%d) that doesn't currently exist", id, d.id_not_found)
}

function (d: &DummyEntry).trigger_delete() {
    logger.warningf("attempt to delete an entry (id=%d) that doesn't currently exist", d.id_not_found)
}

function (self_recv: &DummyEntry).delete_self_if_ready() {
}

function (self_recv: &DummyEntry).get_parent_id() -> int64 {
    return 0
}

// Entity is implemented by all channelz types.
export interface Entity extends fmt::Stringer {
    private function is_entity()
    private function id_1() -> int64
}
