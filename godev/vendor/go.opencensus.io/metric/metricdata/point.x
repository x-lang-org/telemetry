// Copyright 2018, OpenCensus Authors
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

module metricdata

import time

// Point is a single data point of a time series.
export struct Point {
    export time: time::Time `json:"Time" xml:"Time,xdefault"`,
    export value: any `json:"Value" xml:"Value,xdefault"`,
}

// NewFloat64Point creates a new Point holding a float64 value.
export function new_float64_point(t: time::Time, val: float) -> Point {
    return Point { value: val, time: t }
}

// NewInt64Point creates a new Point holding an int64 value.
export function new_int64_point(t: time::Time, val: int64) -> Point {
    return Point { value: val, time: t }
}

// NewDistributionPoint creates a new Point holding a Distribution value.
export function new_distribution_point(t: time::Time, val: &Distribution) -> Point {
    return Point { value: val, time: t }
}

// NewSummaryPoint creates a new Point holding a Summary value.
export function new_summary_point(t: time::Time, val: &Summary) -> Point {
    return Point { value: val, time: t }
}

// ValueVisitor allows reading the value of a point.
export interface ValueVisitor {
    function visit_float64_value(float)
    function visit_int64_value(int64)
    function visit_distribution_value(&Distribution)
    function visit_summary_value(&Summary)
}

// ReadValue accepts a ValueVisitor and calls the appropriate method with the
// value of this point.
// Consumers of Point should use this in preference to switching on the type
// of the value directly, since new value types may be added.
export function (p: Point).read_value(vv: ValueVisitor) {
    when p.value is {
        int64 as v => {
            vv.visit_int64_value(v)
        }
        float as v => {
            vv.visit_float64_value(v)
        }
        &Distribution as v => {
            vv.visit_distribution_value(v)
        }
        &Summary as v => {
            vv.visit_summary_value(v)
        }
        _ => {
            panic("unexpected value type")
        }
    }
}

// Distribution contains summary statistics for a population of values. It
// optionally contains a histogram representing the distribution of those
// values across a set of buckets.
export struct Distribution {
    export count: int64 `json:"Count" xml:"Count,xdefault"`,
    export sum: float `json:"Sum" xml:"Sum,xdefault"`,
    export sum_of_squared_deviation: float `json:"SumOfSquaredDeviation" xml:"SumOfSquaredDeviation,xdefault"`,
    export bucket_options: &BucketOptions `json:"BucketOptions" xml:"BucketOptions,xdefault"`,
    export buckets: [Bucket] `json:"Buckets" xml:"Buckets,xdefault"`,
}

// BucketOptions describes the bounds of the histogram buckets in this
// distribution.
export struct BucketOptions {
    export bounds: [float] `json:"Bounds" xml:"Bounds,xdefault"`,
}

// Bucket represents a single bucket (value range) in a distribution.
export struct Bucket {
    export count: int64 `json:"Count" xml:"Count,xdefault"`,
    export exemplar: &Exemplar `json:"Exemplar" xml:"Exemplar,xdefault"`,
}

// Summary is a representation of percentiles.
export struct Summary {
    export count: int64 `json:"Count" xml:"Count,xdefault"`,
    export sum: float `json:"Sum" xml:"Sum,xdefault"`,
    export has_count_and_sum: boolean `json:"HasCountAndSum" xml:"HasCountAndSum,xdefault"`,
    export snapshot: Snapshot `json:"Snapshot" xml:"Snapshot,xdefault"`,
}

// Snapshot represents percentiles over an arbitrary time.
// The values in this struct can be reset at arbitrary unknown times, with
// the requirement that all of them are reset at the same time.
export struct Snapshot {
    export count: int64 `json:"Count" xml:"Count,xdefault"`,
    export sum: float `json:"Sum" xml:"Sum,xdefault"`,
    export percentiles: {float: float} `json:"Percentiles" xml:"Percentiles,xdefault"`,
}

// Type is the overall type of metric, including its value type and whether it
// represents a cumulative total (since the start time) or if it represents a
// gauge value.
export type Type = integer

// Metric types.
export const TYPE_GAUGE_INT64: Type = 0
export const TYPE_GAUGE_FLOAT64: Type = 1
export const TYPE_GAUGE_DISTRIBUTION: Type = 2
export const TYPE_CUMULATIVE_INT64: Type = 3
export const TYPE_CUMULATIVE_FLOAT64: Type = 4
export const TYPE_CUMULATIVE_DISTRIBUTION: Type = 5
export const TYPE_SUMMARY: Type = 6
