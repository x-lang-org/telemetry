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
//

module tag

import bytes
import context
import fmt
import sort

// Tag is a key value pair that can be propagated on wire.
export struct Tag {
    export key: Key `json:"Key" xml:"Key,xdefault"`,
    export value: string `json:"Value" xml:"Value,xdefault"`,
}

struct TagContent {
    value: string,
    m: Metadatas,
}

// Map is a map of tags. Use New to create a context containing
// a new Map.
export struct Map {
    m: {Key: TagContent},
}

// Value returns the value for the key if a value for the key exists.
export function (m: &Map).value(k: Key) -> (string, boolean) {
    if m == nil {
        return ("", false)
    }
    let (v, ok) = m.m[k]
    return (v.value, ok)
}

export function (m: &Map).string() -> string {
    if m == nil {
        return "nil"
    }
    let mutable keys = ([Key])::with_capacity(m.m.length())
    for (k, _) in m.m {
        keys = keys.appending(k)
    }
    sort::slice(keys, function(i: integer, j: integer) -> boolean {
        return keys[i].name() < keys[j].name()
    })
    let buffer: bytes::Buffer = bytes::Buffer {}
    buffer.write_string("{ ")
    for k_1 in keys {
        buffer.write_string(fmt::sprintf("{%v %v}", k_1.name_field, m.m[k_1]))
    }
    buffer.write_string(" }")
    return buffer.string()
}

function (mutable m: &Map).insert(k: Key, v: string, md: Metadatas) {
    {
        let (_, ok) = m.m[k]
        if ok {
            return
        }
    }
    m.m[k] = TagContent { value: v, m: md }
}

function (mutable m: &Map).update(k: Key, v: string, md: Metadatas) {
    {
        let (_, ok) = m.m[k]
        if ok {
            m.m[k] = TagContent { value: v, m: md }
        }
    }
}

function (mutable m: &Map).upsert(k: Key, v: string, md: Metadatas) {
    m.m[k] = TagContent { value: v, m: md }
}

function (m: &Map).delete(k: Key) {
    m.m.remove(k)
}

function new_map() -> &Map {
    return &Map { m: ({Key: TagContent})::new() }
}

// Mutator modifies a tag map.
export interface Mutator {
    function mutate(t: &Map) -> (&Map, Error)
}

// Insert returns a mutator that inserts a
// value associated with k. If k already exists in the tag map,
// mutator doesn't update the value.
// Metadata applies metadata to the tag. It is optional.
// Metadatas are applied in the order in which it is provided.
// If more than one metadata updates the same attribute then
// the update from the last metadata prevails.
export function insert(k: Key, v: string, mds: [Metadata]...) -> Mutator {
    return &Mutator_1 { fn: function(m: &Map) -> (&Map, Error) {
        if not check_value(v) {
            return (nil, err_invalid_value)
        }
        m.insert(k, v, create_metadatas(mds...))
        return (m, nil)
    } }
}

// Update returns a mutator that updates the
// value of the tag associated with k with v. If k doesn't
// exists in the tag map, the mutator doesn't insert the value.
// Metadata applies metadata to the tag. It is optional.
// Metadatas are applied in the order in which it is provided.
// If more than one metadata updates the same attribute then
// the update from the last metadata prevails.
export function update(k: Key, v: string, mds: [Metadata]...) -> Mutator {
    return &Mutator_1 { fn: function(m: &Map) -> (&Map, Error) {
        if not check_value(v) {
            return (nil, err_invalid_value)
        }
        m.update(k, v, create_metadatas(mds...))
        return (m, nil)
    } }
}

// Upsert returns a mutator that upserts the
// value of the tag associated with k with v. It inserts the
// value if k doesn't exist already. It mutates the value
// if k already exists.
// Metadata applies metadata to the tag. It is optional.
// Metadatas are applied in the order in which it is provided.
// If more than one metadata updates the same attribute then
// the update from the last metadata prevails.
export function upsert(k: Key, v: string, mds: [Metadata]...) -> Mutator {
    return &Mutator_1 { fn: function(m: &Map) -> (&Map, Error) {
        if not check_value(v) {
            return (nil, err_invalid_value)
        }
        m.upsert(k, v, create_metadatas(mds...))
        return (m, nil)
    } }
}

function create_metadatas(mds: [Metadata]...) -> Metadatas {
    let metas: Metadatas = Metadatas {}
    if mds.length() > 0 {
        for md in mds {
            if md != nil {
                md(&metas)
            }
        }
    } else {
        with_ttl(ttl_unlimited_propagation)(&metas)
    }
    return metas
}

// Delete returns a mutator that deletes
// the value associated with k.
export function delete(k: Key) -> Mutator {
    return &Mutator_1 { fn: function(m: &Map) -> (&Map, Error) {
        m.delete(k)
        return (m, nil)
    } }
}

// New returns a new context that contains a tag map
// originated from the incoming context and modified
// with the provided mutators.
export function new(ctx: context::Context, mutator: [Mutator]...) -> (context::Context, Error) {
    let mutable m = new_map()
    let orig = from_context(ctx)
    if orig != nil {
        for (k, v) in orig.m {
            if not check_key_name(k.name()) {
                return (ctx, fmt::errorf("key:%q: %v", k, err_invalid_key_name))
            }
            if not check_value(v.value) {
                return (ctx, fmt::errorf("key:%q value:%q: %v", k.name(), v, err_invalid_value))
            }
            m.insert(k, v.value, v.m)
        }
    }
    let mutable err: Error = nil
    for mod in mutator {
        (m, err) = mod.mutate(m)
        if err != nil {
            return (ctx, err)
        }
    }
    return (new_context(ctx, m), nil)
}

// Do is similar to pprof.Do: a convenience for installing the tags
// from the context as Go profiler labels. This allows you to
// correlated runtime profiling with stats.
//
// It converts the key/values from the given map to Go profiler labels
// and calls pprof.Do.
//
// Do is going to do nothing if your Go version is below 1.9.
export function do(ctx: context::Context, f: (ctx: context::Context) -> unit) {
    do_1(ctx, f)
}

struct Mutator_1 {
    fn: (t: &Map) -> (&Map, Error),
}

export function (m: &Mutator_1).mutate(t: &Map) -> (&Map, Error) {
    return m.fn(t)
}
