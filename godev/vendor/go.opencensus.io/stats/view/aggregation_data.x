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

import math
import time
import "go.opencensus.io/metric/metricdata"

// AggregationData represents an aggregated value from a collection.
// They are reported on the view data during exporting.
// Mosts users won't directly access aggregration data.
export interface AggregationData {
    private function is_aggregation_data() -> boolean
    private function add_sample(v: float, attachments: {string: any}, t: time::Time)
    private function clone() -> AggregationData
    private function equal_1(other: AggregationData) -> boolean
    private function to_point(t: metricdata::Type, time: time::Time) -> metricdata::Point
    function start_time() -> time::Time
}

const EPSILON = 1e-9

// CountData is the aggregated data for the Count aggregation.
// A count aggregation processes data and counts the recordings.
//
// Most users won't directly access count data.
export struct CountData {
    export start: time::Time `json:"Start" xml:"Start,xdefault"`,
    export value: int64 `json:"Value" xml:"Value,xdefault"`,
}

function (a: &CountData).is_aggregation_data() -> boolean {
    return true
}

function (mutable a: &CountData).add_sample(_: float, _: {string: any}, _: time::Time) {
    a.value = a.value + 1
}

function (a: &CountData).clone() -> AggregationData {
    return &CountData { value: a.value, start: a.start }
}

function (a: &CountData).equal_1(other: AggregationData) -> boolean {
    let (a2, ok) = try_as<&CountData>(other)
    if not ok {
        return false
    }
    return a.start.equal(a2.start) and (a.value == a2.value)
}

function (a: &CountData).to_point(metric_type: metricdata::Type, t: time::Time) -> metricdata::Point {
    when metric_type is {
        metricdata::TYPE_CUMULATIVE_INT64 => {
            return metricdata::new_int64_point(t, a.value)
        }
        _ => {
            panic("unsupported metricdata.Type")
        }
    }
}

// StartTime returns the start time of the data being aggregated by CountData.
export function (a: &CountData).start_time() -> time::Time {
    return a.start
}

// SumData is the aggregated data for the Sum aggregation.
// A sum aggregation processes data and sums up the recordings.
//
// Most users won't directly access sum data.
export struct SumData {
    export start: time::Time `json:"Start" xml:"Start,xdefault"`,
    export value: float `json:"Value" xml:"Value,xdefault"`,
}

function (a: &SumData).is_aggregation_data() -> boolean {
    return true
}

function (mutable a: &SumData).add_sample(v: float, _: {string: any}, _: time::Time) {
    a.value += v
}

function (a: &SumData).clone() -> AggregationData {
    return &SumData { value: a.value, start: a.start }
}

function (a: &SumData).equal_1(other: AggregationData) -> boolean {
    let (a2, ok) = try_as<&SumData>(other)
    if not ok {
        return false
    }
    return a.start.equal(a2.start) and (math::pow(a.value - a2.value, 2) < EPSILON)
}

function (a: &SumData).to_point(metric_type: metricdata::Type, t: time::Time) -> metricdata::Point {
    when metric_type is {
        metricdata::TYPE_CUMULATIVE_INT64 => {
            return metricdata::new_int64_point(t, (a.value as int64))
        }
        metricdata::TYPE_CUMULATIVE_FLOAT64 => {
            return metricdata::new_float64_point(t, a.value)
        }
        _ => {
            panic("unsupported metricdata.Type")
        }
    }
}

// StartTime returns the start time of the data being aggregated by SumData.
export function (a: &SumData).start_time() -> time::Time {
    return a.start
}

// DistributionData is the aggregated data for the
// Distribution aggregation.
//
// Most users won't directly access distribution data.
//
// For a distribution with N bounds, the associated DistributionData will have
// N+1 buckets.
export struct DistributionData {
    export count: int64 `json:"Count" xml:"Count,xdefault"`,
    export min: float `json:"Min" xml:"Min,xdefault"`,
    export max: float `json:"Max" xml:"Max,xdefault"`,
    export mean: float `json:"Mean" xml:"Mean,xdefault"`,
    export sum_of_squared_dev: float `json:"SumOfSquaredDev" xml:"SumOfSquaredDev,xdefault"`,
    export count_per_bucket: [int64] `json:"CountPerBucket" xml:"CountPerBucket,xdefault"`,
    export exemplars_per_bucket: [&metricdata::Exemplar] `json:"ExemplarsPerBucket" xml:"ExemplarsPerBucket,xdefault"`,
    bounds: [float],
    export start: time::Time `json:"Start" xml:"Start,xdefault"`,
}

function new_distribution_data(agg: &Aggregation, t: time::Time) -> &DistributionData {
    let bucket_count = agg.buckets.length() + 1
    return &DistributionData { count_per_bucket: ([int64])::with_length(bucket_count), exemplars_per_bucket: ([&metricdata::Exemplar])::with_length(bucket_count), bounds: agg.buckets, min: math::MAX_FLOAT64, max: math::SMALLEST_NONZERO_FLOAT64, start: t }
}

// Sum returns the sum of all samples collected.
export function (a: &DistributionData).sum() -> float {
    return a.mean * (a.count as float)
}

function (a: &DistributionData).variance() -> float {
    if a.count <= 1 {
        return 0
    }
    return a.sum_of_squared_dev / ((a.count - 1) as float)
}

function (a: &DistributionData).is_aggregation_data() -> boolean {
    return true
}

// TODO(songy23): support exemplar attachments.
function (mutable a: &DistributionData).add_sample(v: float, attachments: {string: any}, t: time::Time) {
    if v < a.min {
        a.min = v
    }
    if v > a.max {
        a.max = v
    }
    a.count += 1
    a.add_to_bucket(v, attachments, t)
    if a.count == 1 {
        a.mean = v
        return
    }
    let old_mean = a.mean
    a.mean = a.mean + ((v - a.mean) / (a.count as float))
    a.sum_of_squared_dev = a.sum_of_squared_dev + ((v - old_mean) * (v - a.mean))
}

function (mutable a: &DistributionData).add_to_bucket(v: float, attachments: {string: any}, t: time::Time) {
    let mutable count_1: &int64 = nil
    let mutable i: integer = 0
    let mutable b: float = 0.0
    for (i_1, b_1) in a.bounds {
        (i, b) = (i_1, b_1)
        if v < b {
            count_1 = &a.count_per_bucket[i]
            break
        }
    }
    if count_1 == nil {
        i = a.bounds.length()
        count_1 = &a.count_per_bucket[i]
    }
    *count_1 += 1
    {
        let exemplar = get_exemplar(v, attachments, t)
        if exemplar != nil {
            a.exemplars_per_bucket[i] = exemplar
        }
    }
}

function get_exemplar(v: float, attachments: {string: any}, t: time::Time) -> &metricdata::Exemplar {
    if attachments.length() == 0 {
        return nil
    }
    return &metricdata::Exemplar { value: v, timestamp: t, attachments: attachments }
}

function (a: &DistributionData).clone() -> AggregationData {
    let mutable c = *a
    c.count_per_bucket = (nil as [int64]).extend(a.count_per_bucket)
    c.exemplars_per_bucket = (nil as [&metricdata::Exemplar]).extend(a.exemplars_per_bucket)
    return &c
}

function (a: &DistributionData).equal_1(other: AggregationData) -> boolean {
    let (a2, ok) = try_as<&DistributionData>(other)
    if not ok {
        return false
    }
    if a2 == nil {
        return false
    }
    if a.count_per_bucket.length() != a2.count_per_bucket.length() {
        return false
    }
    for i in 0..<a.count_per_bucket.length() {
        if a.count_per_bucket[i] != a2.count_per_bucket[i] {
            return false
        }
    }
    return a.start.equal(a2.start) and (a.count == a2.count) and (a.min == a2.min) and (a.max == a2.max) and (math::pow(a.mean - a2.mean, 2) < EPSILON) and (math::pow(a.variance() - a2.variance(), 2) < EPSILON)
}

function (a: &DistributionData).to_point(metric_type: metricdata::Type, t: time::Time) -> metricdata::Point {
    when metric_type is {
        metricdata::TYPE_CUMULATIVE_DISTRIBUTION => {
            let mutable buckets = ([metricdata::Bucket])::with_length(0)
            {
                let mutable i = 0
                while i < a.count_per_bucket.length() {
                    buckets = buckets.appending(metricdata::Bucket { count: a.count_per_bucket[i], exemplar: a.exemplars_per_bucket[i] })
                    i += 1
                }
            }
            let bucket_options = &metricdata::BucketOptions { bounds: a.bounds }
            let val = &metricdata::Distribution { count: a.count, sum: a.sum(), sum_of_squared_deviation: a.sum_of_squared_dev, bucket_options: bucket_options, buckets: buckets }
            return metricdata::new_distribution_point(t, val)
        }
        _ => {
            panic("unsupported metricdata.Type")
        }
    }
}

// StartTime returns the start time of the data being aggregated by DistributionData.
export function (a: &DistributionData).start_time() -> time::Time {
    return a.start
}

// LastValueData returns the last value recorded for LastValue aggregation.
export struct LastValueData {
    export value: float `json:"Value" xml:"Value,xdefault"`,
}

function (l: &LastValueData).is_aggregation_data() -> boolean {
    return true
}

function (mutable l: &LastValueData).add_sample(v: float, _: {string: any}, _: time::Time) {
    l.value = v
}

function (l: &LastValueData).clone() -> AggregationData {
    return &LastValueData { value: l.value }
}

function (l: &LastValueData).equal_1(other: AggregationData) -> boolean {
    let (a2, ok) = try_as<&LastValueData>(other)
    if not ok {
        return false
    }
    return l.value == a2.value
}

function (l: &LastValueData).to_point(metric_type: metricdata::Type, t: time::Time) -> metricdata::Point {
    when metric_type is {
        metricdata::TYPE_GAUGE_INT64 => {
            return metricdata::new_int64_point(t, (l.value as int64))
        }
        metricdata::TYPE_GAUGE_FLOAT64 => {
            return metricdata::new_float64_point(t, l.value)
        }
        _ => {
            panic("unsupported metricdata.Type")
        }
    }
}

// StartTime returns an empty time value as start time is not recorded when using last value
// aggregation.
export function (l: &LastValueData).start_time() -> time::Time {
    return time::Time {}
}

// ClearStart clears the Start field from data if present. Useful for testing in cases where the
// start time will be nondeterministic.
export function clear_start(mutable data: AggregationData) {
    when data is {
        &CountData as data_1 => {
            data_1.start = time::Time {}
        }
        &SumData as data_1 => {
            data_1.start = time::Time {}
        }
        &DistributionData as data_1 => {
            data_1.start = time::Time {}
        }
    }
}
