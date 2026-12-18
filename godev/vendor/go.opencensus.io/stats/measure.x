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

module stats

import sync
import sync.atomic

// Measure represents a single numeric value to be tracked and recorded.
// For example, latency, request bytes, and response bytes could be measures
// to collect from a server.
//
// Measures by themselves have no outside effects. In order to be exported,
// the measure needs to be used in a View. If no Views are defined over a
// measure, there is very little cost in recording it.
export interface Measure {
    function name() -> string
    function description() -> string
    function unit() -> string
}

// measureDescriptor is the untyped descriptor associated with each measure.
// Int64Measure and Float64Measure wrap measureDescriptor to provide typed
// recording APIs.
// Two Measures with the same name will have the same measureDescriptor.
struct MeasureDescriptor {
    subs: int32,
    name: string,
    description: string,
    unit: string,
}

function (m: &MeasureDescriptor).subscribe() {
    atomic::store_int32(&m.subs, 1)
}

function (m: &MeasureDescriptor).subscribed() -> boolean {
    return atomic::load_int32(&m.subs) == 1
}

let mutable mu: sync::RWMutex
let mutable measures = ({string: &MeasureDescriptor})::new()

function register_measure_handle(name: string, desc: string, unit: string) -> &MeasureDescriptor {
    mu.lock()
    defer mu.unlock()
    {
        let (stored, ok) = measures[name]
        if ok {
            return stored
        }
    }
    let m = &MeasureDescriptor { name: name, description: desc, unit: unit }
    measures[name] = m
    return m
}

// Measurement is the numeric value measured when recording stats. Each measure
// provides methods to create measurements of their kind. For example, Int64Measure
// provides M to convert an int64 into a measurement.
export struct Measurement {
    v: float,
    m: Measure,
    desc: &MeasureDescriptor,
}

// Value returns the value of the Measurement as a float64.
export function (m: Measurement).value() -> float {
    return m.v
}

// Measure returns the Measure from which this Measurement was created.
export function (m: Measurement).measure() -> Measure {
    return m.m
}
