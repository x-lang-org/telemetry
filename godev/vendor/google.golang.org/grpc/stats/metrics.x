/*
 * Copyright 2024 gRPC authors.
 *
 * Licensed under the Apache License, Version 2.0 (the "License");
 * you may not use this file except in compliance with the License.
 * You may obtain a copy of the License at
 *
 *     http://www.apache.org/licenses/LICENSE-2.0
 *
 * Unless required by applicable law or agreed to in writing, software
 * distributed under the License is distributed on an "AS IS" BASIS,
 * WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
 * See the License for the specific language governing permissions and
 * limitations under the License.
 */

module stats

import maps

// MetricSet is a set of metrics to record. Once created, MetricSet is immutable,
// however Add and Remove can make copies with specific metrics added or
// removed, respectively.
//
// Do not construct directly; use NewMetricSet instead.
export struct MetricSet {
    metrics_field: {string: boolean},
}

// NewMetricSet returns a MetricSet containing metricNames.
export function new_metric_set(metric_names: [string]...) -> &MetricSet {
    let mutable new_metrics = ({string: boolean})::new()
    for metric in metric_names {
        new_metrics[metric] = true
    }
    return &MetricSet { metrics_field: new_metrics }
}

// Metrics returns the metrics set. The returned map is read-only and must not
// be modified.
export function (m: &MetricSet).metrics() -> {string: boolean} {
    return m.metrics_field
}

// Add adds the metricNames to the metrics set and returns a new copy with the
// additional metrics.
export function (m: &MetricSet).add(metric_names: [string]...) -> &MetricSet {
    let mutable new_metrics = ({string: boolean})::new()
    for (metric, _) in m.metrics_field {
        new_metrics[metric] = true
    }
    for metric_1 in metric_names {
        new_metrics[metric_1] = true
    }
    return &MetricSet { metrics_field: new_metrics }
}

// Join joins the metrics passed in with the metrics set, and returns a new copy
// with the merged metrics.
export function (m: &MetricSet).join(metrics: &MetricSet) -> &MetricSet {
    let new_metrics = ({string: boolean})::new()
    maps::copy(new_metrics, m.metrics_field)
    maps::copy(new_metrics, metrics.metrics_field)
    return &MetricSet { metrics_field: new_metrics }
}

// Remove removes the metricNames from the metrics set and returns a new copy
// with the metrics removed.
export function (m: &MetricSet).remove(metric_names: [string]...) -> &MetricSet {
    let mutable new_metrics = ({string: boolean})::new()
    for (metric, _) in m.metrics_field {
        new_metrics[metric] = true
    }
    for metric_1 in metric_names {
        new_metrics.remove(metric_1)
    }
    return &MetricSet { metrics_field: new_metrics }
}
