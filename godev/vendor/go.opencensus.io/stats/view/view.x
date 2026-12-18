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

module view

import bytes
import errors
import fmt
import reflect
import sort
import sync.atomic
import time
import "go.opencensus.io/metric/metricdata"
import "go.opencensus.io/stats"
import "go.opencensus.io/tag"

// View allows users to aggregate the recorded stats.Measurements.
// Views need to be passed to the Register function before data will be
// collected and sent to Exporters.
export struct View {
    export name: string `json:"Name" xml:"Name,xdefault"`,
    export description: string `json:"Description" xml:"Description,xdefault"`,
    export tag_keys: [tag::Key] `json:"TagKeys" xml:"TagKeys,xdefault"`,
    export measure: stats::Measure `json:"Measure" xml:"Measure,xdefault"`,
    export aggregation: &Aggregation `json:"Aggregation" xml:"Aggregation,xdefault"`,
}

// WithName returns a copy of the View with a new name. This is useful for
// renaming views to cope with limitations placed on metric names by various
// backends.
export function (v: &View).with_name(name: string) -> &View {
    let mutable v_new = *v
    v_new.name = name
    return &v_new
}

// same compares two views and returns true if they represent the same aggregation.
function (v: &View).same(other: &View) -> boolean {
    if v == other {
        return true
    }
    if v == nil {
        return false
    }
    return reflect::deep_equal(v.aggregation, other.aggregation) and (v.measure.name() == other.measure.name())
}

// ErrNegativeBucketBounds error returned if histogram contains negative bounds.
//
// Deprecated: this should not be public.
export let err_negative_bucket_bounds = errors::new("negative bucket bounds not supported")

// canonicalize canonicalizes v by setting explicit
// defaults for Name and Description and sorting the TagKeys
function (mutable v: &View).canonicalize() -> Error {
    if v.measure == nil {
        return fmt::errorf("cannot register view %q: measure not set", v.name)
    }
    if v.aggregation == nil {
        return fmt::errorf("cannot register view %q: aggregation not set", v.name)
    }
    if v.name == "" {
        v.name = v.measure.name()
    }
    if v.description == "" {
        v.description = v.measure.description()
    }
    {
        let err = check_view_name(v.name)
        if err != nil {
            return err
        }
    }
    sort::slice(v.tag_keys, function(i: integer, j: integer) -> boolean {
        return v.tag_keys[i].name() < v.tag_keys[j].name()
    })
    sort::float64s(v.aggregation.buckets)
    for b in v.aggregation.buckets {
        if b < 0 {
            return err_negative_bucket_bounds
        }
    }
    v.aggregation.buckets = drop_zero_bounds(v.aggregation.buckets...)
    return nil
}

function drop_zero_bounds(bounds: [float]...) -> [float] {
    for (i, bound) in bounds {
        if bound > 0 {
            return bounds[i..]
        }
    }
    return ([float])::with_length(0)
}

// viewInternal is the internal representation of a View.
struct ViewInternal {
    view: &View,
    subscribed: uint32,
    collector: &Collector,
    metric_descriptor: &metricdata::Descriptor,
}

function new_view_internal(v: &View) -> (&ViewInternal, Error) {
    return (&ViewInternal { view: v, collector: &Collector { signatures: ({string: AggregationData})::new(), a: v.aggregation }, metric_descriptor: view_to_metric_descriptor(v) }, nil)
}

function (v: &ViewInternal).subscribe() {
    atomic::store_uint32(&v.subscribed, 1)
}

function (v: &ViewInternal).unsubscribe() {
    atomic::store_uint32(&v.subscribed, 0)
}

// isSubscribed returns true if the view is exporting
// data by subscription.
function (v: &ViewInternal).is_subscribed() -> boolean {
    return atomic::load_uint32(&v.subscribed) == 1
}

function (v: &ViewInternal).clear_rows() {
    v.collector.clear_rows()
}

function (v: &ViewInternal).collected_rows() -> [&Row] {
    return v.collector.collected_rows(v.view.tag_keys)
}

function (v: &ViewInternal).add_sample(m: &tag::Map, val: float, attachments: {string: any}, t: time::Time) {
    if not v.is_subscribed() {
        return
    }
    let sig = (encode_with_keys(m, v.view.tag_keys) as string)
    v.collector.add_sample(sig, val, attachments, t)
}

// A Data is a set of rows about usage of the single measure associated
// with the given view. Each row is specific to a unique set of tags.
export struct Data {
    export view: &View `json:"View" xml:"View,xdefault"`,
    export start: time::Time `json:"Start" xml:"Start,xdefault"`,
    export end: time::Time `json:"End" xml:"End,xdefault"`,
    export rows: [&Row] `json:"Rows" xml:"Rows,xdefault"`,
}

// Row is the collected value for a specific set of key value pairs a.k.a tags.
export struct Row {
    export tags: [tag::Tag] `json:"Tags" xml:"Tags,xdefault"`,
    export data: AggregationData `json:"Data" xml:"Data,xdefault"`,
}

export function (r: &Row).string() -> string {
    let buffer: bytes::Buffer = bytes::Buffer {}
    buffer.write_string("{ ")
    buffer.write_string("{ ")
    for t in r.tags {
        buffer.write_string(fmt::sprintf("{%v %v}", t.key.name(), t.value))
    }
    buffer.write_string(" }")
    buffer.write_string(fmt::sprintf("%v", r.data))
    buffer.write_string(" }")
    return buffer.string()
}

// Equal returns true if both rows are equal. Tags are expected to be ordered
// by the key name. Even if both rows have the same tags but the tags appear in
// different orders it will return false.
export function (r: &Row).equal(other: &Row) -> boolean {
    if r == other {
        return true
    }
    return reflect::deep_equal(r.tags, other.tags) and r.data.equal_1(other.data)
}

const MAX_NAME_LENGTH = 255

// Returns true if the given string contains only printable characters.
function is_printable(str: string) -> boolean {
    for r in str {
        if not ((r >= ' ') and (r <= '~')) {
            return false
        }
    }
    return true
}

function check_view_name(name: string) -> Error {
    if name.length() > MAX_NAME_LENGTH {
        return fmt::errorf("view name cannot be larger than %v", MAX_NAME_LENGTH)
    }
    if not is_printable(name) {
        return fmt::errorf("view name needs to be an ASCII string")
    }
    return nil
}
