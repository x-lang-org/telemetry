/*
 *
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
 *
 */

module stats

import maps
import "google.golang.org/grpc/grpclog"
import "google.golang.org/grpc/internal"
import "google.golang.org/grpc/stats"

function init() {
    internal::snapshot_metric_registry_for_testing = snapshot_metrics_registry_for_testing
}

let logger = grpclog::component("metrics-registry")

// DefaultMetrics are the default metrics registered through global metrics
// registry. This is written to at initialization time only, and is read only
// after initialization.
export let mutable default_metrics = stats::new_metric_set()

// MetricDescriptor is the data for a registered metric.
export struct MetricDescriptor {
    export name: string `json:"Name" xml:"Name,xdefault"`,
    export description: string `json:"Description" xml:"Description,xdefault"`,
    export unit: string `json:"Unit" xml:"Unit,xdefault"`,
    export labels: [string] `json:"Labels" xml:"Labels,xdefault"`,
    export optional_labels: [string] `json:"OptionalLabels" xml:"OptionalLabels,xdefault"`,
    export default: boolean `json:"Default" xml:"Default,xdefault"`,
    export type: MetricType `json:"Type" xml:"Type,xdefault"`,
    export bounds: [float] `json:"Bounds" xml:"Bounds,xdefault"`,
}

// MetricType is the type of metric.
export type MetricType = integer

// Type of metric supported by this instrument registry.
export const METRIC_TYPE_INT_COUNT: MetricType = 0
export const METRIC_TYPE_FLOAT_COUNT: MetricType = 1
export const METRIC_TYPE_INT_HISTO: MetricType = 2
export const METRIC_TYPE_FLOAT_HISTO: MetricType = 3
export const METRIC_TYPE_INT_GAUGE: MetricType = 4
export const METRIC_TYPE_INT_UP_DOWN_COUNT: MetricType = 5
export const METRIC_TYPE_INT_ASYNC_GAUGE: MetricType = 6

// Int64CountHandle is a typed handle for a int count metric. This handle
// is passed at the recording point in order to know which metric to record
// on.
export type Int64CountHandle = MetricDescriptor

// Descriptor returns the int64 count handle typecast to a pointer to a
// MetricDescriptor.
export function (h: &Int64CountHandle).descriptor() -> &MetricDescriptor {
    return (h as (&MetricDescriptor))
}

// Record records the int64 count value on the metrics recorder provided.
export function (h: &Int64CountHandle).record(recorder: MetricsRecorder, incr: int64, labels: [string]...) {
    recorder.record_int64_count(h, incr, labels...)
}

// Int64UpDownCountHandle is a typed handle for an int up-down counter metric.
// This handle is passed at the recording point in order to know which metric
// to record on.
export type Int64UpDownCountHandle = MetricDescriptor

// Descriptor returns the int64 up-down counter handle typecast to a pointer to a
// MetricDescriptor.
export function (h: &Int64UpDownCountHandle).descriptor() -> &MetricDescriptor {
    return (h as (&MetricDescriptor))
}

// Record records the int64 up-down counter value on the metrics recorder provided.
// The value 'v' can be positive to increment or negative to decrement.
export function (h: &Int64UpDownCountHandle).record(recorder: MetricsRecorder, v: int64, labels: [string]...) {
    recorder.record_int64_up_down_count(h, v, labels...)
}

// Float64CountHandle is a typed handle for a float count metric. This handle is
// passed at the recording point in order to know which metric to record on.
export type Float64CountHandle = MetricDescriptor

// Descriptor returns the float64 count handle typecast to a pointer to a
// MetricDescriptor.
export function (h: &Float64CountHandle).descriptor() -> &MetricDescriptor {
    return (h as (&MetricDescriptor))
}

// Record records the float64 count value on the metrics recorder provided.
export function (h: &Float64CountHandle).record(recorder: MetricsRecorder, incr: float, labels: [string]...) {
    recorder.record_float64_count(h, incr, labels...)
}

// Int64HistoHandle is a typed handle for an int histogram metric. This handle
// is passed at the recording point in order to know which metric to record on.
export type Int64HistoHandle = MetricDescriptor

// Descriptor returns the int64 histo handle typecast to a pointer to a
// MetricDescriptor.
export function (h: &Int64HistoHandle).descriptor() -> &MetricDescriptor {
    return (h as (&MetricDescriptor))
}

// Record records the int64 histo value on the metrics recorder provided.
export function (h: &Int64HistoHandle).record(recorder: MetricsRecorder, incr: int64, labels: [string]...) {
    recorder.record_int64_histo(h, incr, labels...)
}

// Float64HistoHandle is a typed handle for a float histogram metric. This
// handle is passed at the recording point in order to know which metric to
// record on.
export type Float64HistoHandle = MetricDescriptor

// Descriptor returns the float64 histo handle typecast to a pointer to a
// MetricDescriptor.
export function (h: &Float64HistoHandle).descriptor() -> &MetricDescriptor {
    return (h as (&MetricDescriptor))
}

// Record records the float64 histo value on the metrics recorder provided.
export function (h: &Float64HistoHandle).record(recorder: MetricsRecorder, incr: float, labels: [string]...) {
    recorder.record_float64_histo(h, incr, labels...)
}

// Int64GaugeHandle is a typed handle for an int gauge metric. This handle is
// passed at the recording point in order to know which metric to record on.
export type Int64GaugeHandle = MetricDescriptor

// Descriptor returns the int64 gauge handle typecast to a pointer to a
// MetricDescriptor.
export function (h: &Int64GaugeHandle).descriptor() -> &MetricDescriptor {
    return (h as (&MetricDescriptor))
}

// Record records the int64 histo value on the metrics recorder provided.
export function (h: &Int64GaugeHandle).record(recorder: MetricsRecorder, incr: int64, labels: [string]...) {
    recorder.record_int64_gauge(h, incr, labels...)
}

// AsyncMetric is a marker interface for asynchronous metric types.
export interface AsyncMetric {
    private function is_async()
    function descriptor() -> &MetricDescriptor
}

// Int64AsyncGaugeHandle is a typed handle for an int gauge metric. This handle is
// passed at the recording point in order to know which metric to record on.
export type Int64AsyncGaugeHandle = MetricDescriptor

// isAsync implements the AsyncMetric interface.
function (h: &Int64AsyncGaugeHandle).is_async() {
}

// Descriptor returns the int64 gauge handle typecast to a pointer to a
// MetricDescriptor.
export function (h: &Int64AsyncGaugeHandle).descriptor() -> &MetricDescriptor {
    return (h as (&MetricDescriptor))
}

// Record records the int64 gauge value on the metrics recorder provided.
export function (h: &Int64AsyncGaugeHandle).record(recorder: AsyncMetricsRecorder, value: int64, labels: [string]...) {
    recorder.record_int64_async_gauge(h, value, labels...)
}

// registeredMetrics are the registered metric descriptor names.
let mutable registered_metrics = ({string: boolean})::new()

// metricsRegistry contains all of the registered metrics.
//
// This is written to only at init time, and read only after that.
let mutable metrics_registry = ({string: &MetricDescriptor})::new()

// DescriptorForMetric returns the MetricDescriptor from the global registry.
//
// Returns nil if MetricDescriptor not present.
export function descriptor_for_metric(metric_name: string) -> &MetricDescriptor {
    return metrics_registry[metric_name]
}

function register_metric(metric_name: string, def: boolean) {
    if registered_metrics[metric_name] {
        logger.fatalf("metric %v already registered", metric_name)
    }
    registered_metrics[metric_name] = true
    if def {
        default_metrics = default_metrics.add(metric_name)
    }
}

// RegisterInt64Count registers the metric description onto the global registry.
// It returns a typed handle to use to recording data.
//
// NOTE: this function must only be called during initialization time (i.e. in
// an init() function), and is not thread-safe. If multiple metrics are
// registered with the same name, this function will panic.
export function register_int64_count(mutable descriptor: MetricDescriptor) -> &Int64CountHandle {
    register_metric(descriptor.name, descriptor.default)
    descriptor.type = METRIC_TYPE_INT_COUNT
    let desc_ptr = &descriptor
    metrics_registry[descriptor.name] = desc_ptr
    return (desc_ptr as (&Int64CountHandle))
}

// RegisterFloat64Count registers the metric description onto the global
// registry. It returns a typed handle to use to recording data.
//
// NOTE: this function must only be called during initialization time (i.e. in
// an init() function), and is not thread-safe. If multiple metrics are
// registered with the same name, this function will panic.
export function register_float64_count(mutable descriptor: MetricDescriptor) -> &Float64CountHandle {
    register_metric(descriptor.name, descriptor.default)
    descriptor.type = METRIC_TYPE_FLOAT_COUNT
    let desc_ptr = &descriptor
    metrics_registry[descriptor.name] = desc_ptr
    return (desc_ptr as (&Float64CountHandle))
}

// RegisterInt64Histo registers the metric description onto the global registry.
// It returns a typed handle to use to recording data.
//
// NOTE: this function must only be called during initialization time (i.e. in
// an init() function), and is not thread-safe. If multiple metrics are
// registered with the same name, this function will panic.
export function register_int64_histo(mutable descriptor: MetricDescriptor) -> &Int64HistoHandle {
    register_metric(descriptor.name, descriptor.default)
    descriptor.type = METRIC_TYPE_INT_HISTO
    let desc_ptr = &descriptor
    metrics_registry[descriptor.name] = desc_ptr
    return (desc_ptr as (&Int64HistoHandle))
}

// RegisterFloat64Histo registers the metric description onto the global
// registry. It returns a typed handle to use to recording data.
//
// NOTE: this function must only be called during initialization time (i.e. in
// an init() function), and is not thread-safe. If multiple metrics are
// registered with the same name, this function will panic.
export function register_float64_histo(mutable descriptor: MetricDescriptor) -> &Float64HistoHandle {
    register_metric(descriptor.name, descriptor.default)
    descriptor.type = METRIC_TYPE_FLOAT_HISTO
    let desc_ptr = &descriptor
    metrics_registry[descriptor.name] = desc_ptr
    return (desc_ptr as (&Float64HistoHandle))
}

// RegisterInt64Gauge registers the metric description onto the global registry.
// It returns a typed handle to use to recording data.
//
// NOTE: this function must only be called during initialization time (i.e. in
// an init() function), and is not thread-safe. If multiple metrics are
// registered with the same name, this function will panic.
export function register_int64_gauge(mutable descriptor: MetricDescriptor) -> &Int64GaugeHandle {
    register_metric(descriptor.name, descriptor.default)
    descriptor.type = METRIC_TYPE_INT_GAUGE
    let desc_ptr = &descriptor
    metrics_registry[descriptor.name] = desc_ptr
    return (desc_ptr as (&Int64GaugeHandle))
}

// RegisterInt64UpDownCount registers the metric description onto the global registry.
// It returns a typed handle to use for recording data.
//
// NOTE: this function must only be called during initialization time (i.e. in
// an init() function), and is not thread-safe. If multiple metrics are
// registered with the same name, this function will panic.
export function register_int64_up_down_count(mutable descriptor: MetricDescriptor) -> &Int64UpDownCountHandle {
    register_metric(descriptor.name, descriptor.default)
    descriptor.type = METRIC_TYPE_INT_UP_DOWN_COUNT
    let desc_ptr = &descriptor
    metrics_registry[descriptor.name] = desc_ptr
    return (desc_ptr as (&Int64UpDownCountHandle))
}

// RegisterInt64AsyncGauge registers the metric description onto the global registry.
// It returns a typed handle to use for recording data.
//
// NOTE: this function must only be called during initialization time (i.e. in
// an init() function), and is not thread-safe. If multiple metrics are
// registered with the same name, this function will panic.
export function register_int64_async_gauge(mutable descriptor: MetricDescriptor) -> &Int64AsyncGaugeHandle {
    register_metric(descriptor.name, descriptor.default)
    descriptor.type = METRIC_TYPE_INT_ASYNC_GAUGE
    let desc_ptr = &descriptor
    metrics_registry[descriptor.name] = desc_ptr
    return (desc_ptr as (&Int64AsyncGaugeHandle))
}

// snapshotMetricsRegistryForTesting snapshots the global data of the metrics
// registry. Returns a cleanup function that sets the metrics registry to its
// original state.
function snapshot_metrics_registry_for_testing() -> () -> unit {
    let old_default_metrics = default_metrics
    let old_registered_metrics = registered_metrics
    let old_metrics_registry = metrics_registry
    registered_metrics = ({string: boolean})::new()
    metrics_registry = ({string: &MetricDescriptor})::new()
    maps::copy(registered_metrics, registered_metrics)
    maps::copy(metrics_registry, metrics_registry)
    return function() {
        default_metrics = old_default_metrics
        registered_metrics = old_registered_metrics
        metrics_registry = old_metrics_registry
    }
}
