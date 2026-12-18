/*
Copyright 2013 Google Inc.

Licensed under the Apache License, Version 2.0 (the "License");
you may not use this file except in compliance with the License.
You may obtain a copy of the License at

     http://www.apache.org/licenses/LICENSE-2.0

Unless required by applicable law or agreed to in writing, software
distributed under the License is distributed on an "AS IS" BASIS,
WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
See the License for the specific language governing permissions and
limitations under the License.
*/

// Package lru implements an LRU cache.

module lru

import container.list

// Cache is an LRU cache. It is not safe for concurrent access.
export struct Cache {
    export max_entries: integer `json:"MaxEntries" xml:"MaxEntries,xdefault"`,
    export on_evicted: (key: Key, value: any) -> unit `json:"OnEvicted" xml:"OnEvicted,xdefault"`,
    ll: &list::List,
    cache: {any: &list::Element},
}

// A Key may be any value that is comparable. See http://golang.org/ref/spec#Comparison_operators
export interface Key {}

struct Entry {
    key: Key,
    value: any,
}

// New creates a new Cache.
// If maxEntries is zero, the cache has no limit and it's assumed
// that eviction is done by the caller.
export function new(max_entries: integer) -> &Cache {
    return &Cache { max_entries: max_entries, ll: list::new(), cache: ({any: &list::Element})::new() }
}

// Add adds a value to the cache.
export function (mutable c: &Cache).add(key: Key, value: any) {
    if c.cache == nil {
        c.cache = ({any: &list::Element})::new()
        c.ll = list::new()
    }
    {
        let (ee, ok) = c.cache[key]
        if ok {
            c.ll.move_to_front(ee)
            assert_as<&Entry>(ee.value).value = value
            return
        }
    }
    let ele = c.ll.push_front(&Entry { key: key, value: value })
    c.cache[key] = ele
    if (c.max_entries != 0) and (c.ll.len() > c.max_entries) {
        c.remove_oldest()
    }
}

// Get looks up a key's value from the cache.
export function (c: &Cache).get(key: Key) -> (any, boolean) {
    if c.cache == nil {
        return (nil, false)
    }
    {
        let (ele, hit) = c.cache[key]
        if hit {
            c.ll.move_to_front(ele)
            return (assert_as<&Entry>(ele.value).value, true)
        }
    }
    return (nil, false)
}

// Remove removes the provided key from the cache.
export function (c: &Cache).remove(key: Key) {
    if c.cache == nil {
        return
    }
    {
        let (ele, hit) = c.cache[key]
        if hit {
            c.remove_element(ele)
        }
    }
}

// RemoveOldest removes the oldest item from the cache.
export function (c: &Cache).remove_oldest() {
    if c.cache == nil {
        return
    }
    let ele = c.ll.back()
    if ele != nil {
        c.remove_element(ele)
    }
}

function (c: &Cache).remove_element(e: &list::Element) {
    c.ll.remove(e)
    let kv = assert_as<&Entry>(e.value)
    c.cache.remove(kv.key)
    if c.on_evicted != nil {
        c.on_evicted(kv.key, kv.value)
    }
}

// Len returns the number of items in the cache.
export function (c: &Cache).len() -> integer {
    if c.cache == nil {
        return 0
    }
    return c.ll.len()
}

// Clear purges all stored items from the cache.
export function (mutable c: &Cache).clear() {
    if c.on_evicted != nil {
        for (_, e) in c.cache {
            let kv = assert_as<&Entry>(e.value)
            c.on_evicted(kv.key, kv.value)
        }
    }
    c.ll = nil
    c.cache = nil
}
