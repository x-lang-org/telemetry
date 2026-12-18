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
import "go.opencensus.io/resource"

// Descriptor holds metadata about a metric.
export struct Descriptor {
    export name: string `json:"Name" xml:"Name,xdefault"`,
    export description: string `json:"Description" xml:"Description,xdefault"`,
    export unit: UnitType `json:"Unit" xml:"Unit,xdefault"`,
    export type: Type `json:"Type" xml:"Type,xdefault"`,
    export label_keys: [LabelKey] `json:"LabelKeys" xml:"LabelKeys,xdefault"`,
}

// Metric represents a quantity measured against a resource with different
// label value combinations.
export struct Metric {
    export descriptor: Descriptor `json:"Descriptor" xml:"Descriptor,xdefault"`,
    export resource: &resource::Resource `json:"Resource" xml:"Resource,xdefault"`,
    export time_series: [&TimeSeries] `json:"TimeSeries" xml:"TimeSeries,xdefault"`,
}

// TimeSeries is a sequence of points associated with a combination of label
// values.
export struct TimeSeries {
    export label_values: [LabelValue] `json:"LabelValues" xml:"LabelValues,xdefault"`,
    export points: [Point] `json:"Points" xml:"Points,xdefault"`,
    export start_time: time::Time `json:"StartTime" xml:"StartTime,xdefault"`,
}
