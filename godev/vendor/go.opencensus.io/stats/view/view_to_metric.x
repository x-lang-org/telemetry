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
//

module view

import time
import "go.opencensus.io/resource"
import "go.opencensus.io/metric/metricdata"
import "go.opencensus.io/stats"

function get_unit(unit: string) -> metricdata::UnitType {
    when unit is {
        "1" => {
            return metricdata::UNIT_DIMENSIONLESS
        }
        "ms" => {
            return metricdata::UNIT_MILLISECONDS
        }
        "By" => {
            return metricdata::UNIT_BYTES
        }
    }
    return metricdata::UNIT_DIMENSIONLESS
}

function get_type(v: &View) -> metricdata::Type {
    let m = v.measure
    let agg = v.aggregation
    when agg.type is {
        AGG_TYPE_SUM => {
            when m is {
                &stats::Int64Measure => {
                    return metricdata::TYPE_CUMULATIVE_INT64
                }
                &stats::Float64Measure => {
                    return metricdata::TYPE_CUMULATIVE_FLOAT64
                }
                _ => {
                    panic("unexpected measure type")
                }
            }
        }
        AGG_TYPE_DISTRIBUTION => {
            return metricdata::TYPE_CUMULATIVE_DISTRIBUTION
        }
        AGG_TYPE_LAST_VALUE => {
            when m is {
                &stats::Int64Measure => {
                    return metricdata::TYPE_GAUGE_INT64
                }
                &stats::Float64Measure => {
                    return metricdata::TYPE_GAUGE_FLOAT64
                }
                _ => {
                    panic("unexpected measure type")
                }
            }
        }
        AGG_TYPE_COUNT => {
            when m is {
                &stats::Int64Measure => {
                    return metricdata::TYPE_CUMULATIVE_INT64
                }
                &stats::Float64Measure => {
                    return metricdata::TYPE_CUMULATIVE_INT64
                }
                _ => {
                    panic("unexpected measure type")
                }
            }
        }
        _ => {
            panic("unexpected aggregation type")
        }
    }
}

function get_label_keys(v: &View) -> [metricdata::LabelKey] {
    let mutable label_keys = ([metricdata::LabelKey])::with_length(0)
    for k in v.tag_keys {
        label_keys = label_keys.appending(metricdata::LabelKey { key: k.name() })
    }
    return label_keys
}

function view_to_metric_descriptor(v: &View) -> &metricdata::Descriptor {
    return &metricdata::Descriptor { name: v.name, description: v.description, unit: convert_unit(v), type: get_type(v), label_keys: get_label_keys(v) }
}

function convert_unit(v: &View) -> metricdata::UnitType {
    when v.aggregation.type is {
        AGG_TYPE_COUNT => {
            return metricdata::UNIT_DIMENSIONLESS
        }
        _ => {
            return get_unit(v.measure.unit())
        }
    }
}

function to_label_values(row: &Row, expected_keys: [metricdata::LabelKey]) -> [metricdata::LabelValue] {
    let mutable label_values = ([metricdata::LabelValue])::with_length(0)
    let mutable tag_map = ({string: string})::new()
    for tag in row.tags {
        tag_map[tag.key.name()] = tag.value
    }
    for key in expected_keys {
        {
            let (val, ok) = tag_map[key.key]
            if ok {
                label_values = label_values.appending(metricdata::new_label_value(val))
            } else {
                label_values = label_values.appending(metricdata::LabelValue {})
            }
        }
    }
    return label_values
}

function row_to_timeseries(v: &ViewInternal, row: &Row, now: time::Time) -> &metricdata::TimeSeries {
    return &metricdata::TimeSeries { points: ([metricdata::Point]) { row.data.to_point(v.metric_descriptor.type, now) }, label_values: to_label_values(row, v.metric_descriptor.label_keys), start_time: row.data.start_time() }
}

function view_to_metric(v: &ViewInternal, r: &resource::Resource, now: time::Time) -> &metricdata::Metric {
    let rows = v.collected_rows()
    if rows.length() == 0 {
        return nil
    }
    let mutable ts = ([&metricdata::TimeSeries])::with_length(0)
    for row in rows {
        ts = ts.appending(row_to_timeseries(v, row, now))
    }
    let m = &metricdata::Metric { descriptor: *v.metric_descriptor, time_series: ts, resource: r }
    return m
}
