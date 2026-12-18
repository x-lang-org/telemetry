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

import "github.com/golang/groupcache/lru"

// A simple lru.Cache wrapper that tracks the keys of the current contents and
// the cumulative number of evicted items.
struct LruMap {
    cache_keys: {lru::Key: boolean},
    cache: &lru::Cache,
    dropped_count: integer,
}

function new_lru_map(size: integer) -> &LruMap {
    let mutable lm = &LruMap { cache_keys: ({lru::Key: boolean})::new(), cache: lru::new(size), dropped_count: 0 }
    lm.cache.on_evicted = function(key: lru::Key, value: any) {
        lm.cache_keys.remove(key)
        lm.dropped_count += 1
    }
    return lm
}

function (lm: LruMap).len() -> integer {
    return lm.cache.len()
}

function (lm: LruMap).keys() -> [any] {
    let mutable keys = ([any])::with_capacity(lm.cache_keys.length())
    for (k, _) in lm.cache_keys {
        keys = keys.appending(k)
    }
    return keys
}

function (mutable lm: &LruMap).add(key: any, value: any) {
    lm.cache_keys[(key as lru::Key)] = true
    lm.cache.add((key as lru::Key), value)
}

function (lm: &LruMap).get(key: any) -> (any, boolean) {
    return lm.cache.get(key)
}
