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

module metricproducer

import sync

// Manager maintains a list of active producers. Producers can register
// with the manager to allow readers to read all metrics provided by them.
// Readers can retrieve all producers registered with the manager,
// read metrics from the producers and export them.
export struct Manager {
    mu: sync::RWMutex,
    producers: {Producer: struct {}},
}

let mutable prod_mgr: &Manager

let mutable once: sync::Once

// GlobalManager is a single instance of producer manager
// that is used by all producers and all readers.
export function global_manager() -> &Manager {
    once.do(function() {
        prod_mgr = &Manager {}
        prod_mgr.producers = ({Producer: struct {}})::new()
    })
    return prod_mgr
}

// AddProducer adds the producer to the Manager if it is not already present.
export function (mutable pm: &Manager).add_producer(producer: Producer) {
    if producer == nil {
        return
    }
    pm.mu.lock()
    defer pm.mu.unlock()
    pm.producers[producer] = struct {} {}
}

// DeleteProducer deletes the producer from the Manager if it is present.
export function (pm: &Manager).delete_producer(producer: Producer) {
    if producer == nil {
        return
    }
    pm.mu.lock()
    defer pm.mu.unlock()
    pm.producers.remove(producer)
}

// GetAll returns a slice of all producer currently registered with
// the Manager. For each call it generates a new slice. The slice
// should not be cached as registration may change at any time. It is
// typically called periodically by exporter to read metrics from
// the producers.
export function (pm: &Manager).get_all() -> [Producer] {
    pm.mu.lock()
    defer pm.mu.unlock()
    let mutable producers = ([Producer])::with_length(pm.producers.length())
    let mutable i = 0
    for (producer, _) in pm.producers {
        producers[i] = producer
        i += 1
    }
    return producers
}
