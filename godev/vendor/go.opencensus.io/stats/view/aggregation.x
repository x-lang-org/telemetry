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

import time

// AggType represents the type of aggregation function used on a View.
export type AggType = integer

// All available aggregation types.
export const AGG_TYPE_NONE: AggType = 0
export const AGG_TYPE_COUNT: AggType = 1
export const AGG_TYPE_SUM: AggType = 2
export const AGG_TYPE_DISTRIBUTION: AggType = 3
export const AGG_TYPE_LAST_VALUE: AggType = 4

export function (t: AggType).string() -> string {
    return agg_type_name[t]
}

let agg_type_name = ({AggType: string}) { AGG_TYPE_NONE: "None", AGG_TYPE_COUNT: "Count", AGG_TYPE_SUM: "Sum", AGG_TYPE_DISTRIBUTION: "Distribution", AGG_TYPE_LAST_VALUE: "LastValue" }

// Aggregation represents a data aggregation method. Use one of the functions:
// Count, Sum, or Distribution to construct an Aggregation.
export struct Aggregation {
    export type: AggType `json:"Type" xml:"Type,xdefault"`,
    export buckets: [float] `json:"Buckets" xml:"Buckets,xdefault"`,
    new_data: (time::Time) -> AggregationData,
}

let agg_count = &Aggregation { type: AGG_TYPE_COUNT, new_data: function(t_1: time::Time) -> AggregationData {
    return &CountData { start: t_1 }
} }
let agg_sum = &Aggregation { type: AGG_TYPE_SUM, new_data: function(t_2: time::Time) -> AggregationData {
    return &SumData { start: t_2 }
} }

// Count indicates that data collected and aggregated
// with this method will be turned into a count value.
// For example, total number of accepted requests can be
// aggregated by using Count.
export function count() -> &Aggregation {
    return agg_count
}

// Sum indicates that data collected and aggregated
// with this method will be summed up.
// For example, accumulated request bytes can be aggregated by using
// Sum.
export function sum() -> &Aggregation {
    return agg_sum
}

// Distribution indicates that the desired aggregation is
// a histogram distribution.
//
// A distribution aggregation may contain a histogram of the values in the
// population. The bucket boundaries for that histogram are described
// by the bounds. This defines len(bounds)+1 buckets.
//
// If len(bounds) >= 2 then the boundaries for bucket index i are:
//
//	[-infinity, bounds[i]) for i = 0
//	[bounds[i-1], bounds[i]) for 0 < i < length
//	[bounds[i-1], +infinity) for i = length
//
// If len(bounds) is 0 then there is no histogram associated with the
// distribution. There will be a single bucket with boundaries
// (-infinity, +infinity).
//
// If len(bounds) is 1 then there is no finite buckets, and that single
// element is the common boundary of the overflow and underflow buckets.
export function distribution(bounds: [float]...) -> &Aggregation {
    let mutable agg = &Aggregation { type: AGG_TYPE_DISTRIBUTION, buckets: bounds }
    agg.new_data = function(t: time::Time) -> AggregationData {
        return new_distribution_data(agg, t)
    }
    return agg
}

// LastValue only reports the last value recorded using this
// aggregation. All other measurements will be dropped.
export function last_value() -> &Aggregation {
    return &Aggregation { type: AGG_TYPE_LAST_VALUE, new_data: function(_: time::Time) -> AggregationData {
        return &LastValueData {}
    } }
}
