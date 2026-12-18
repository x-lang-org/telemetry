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

// Package stats contains experimental metrics/stats API's.

module stats

import context
import "google.golang.org/grpc/internal"
import "google.golang.org/grpc/stats"

struct CustomLabelKey {
}

// NewContextWithCustomLabel returns a new context with the provided custom label
// attached. The label will be propagated to all metric instruments specified in gRFC A108.
export function new_context_with_custom_label(ctx: context::Context, label_: string) -> context::Context {
    return context::with_value(ctx, CustomLabelKey {}, label_)
}

// CustomLabelFromContext returns the custom label from the context if it exists.
// If the custom label is not present, it returns an empty string.
export function custom_label_from_context(ctx: context::Context) -> string {
    let (label_, _) = try_as<string>(ctx.value(CustomLabelKey {}))
    return label_
}

// MetricsRecorder records on metrics derived from metric registry.
// Implementors must embed UnimplementedMetricsRecorder.
export interface MetricsRecorder extends internal::EnforceMetricsRecorderEmbedding {
    function record_int64_count(handle: &Int64CountHandle, incr: int64, labels: [string]...)
    function record_float64_count(handle: &Float64CountHandle, incr: float, labels: [string]...)
    function record_int64_histo(handle: &Int64HistoHandle, incr: int64, labels: [string]...)
    function record_float64_histo(handle: &Float64HistoHandle, incr: float, labels: [string]...)
    function record_int64_gauge(handle: &Int64GaugeHandle, incr: int64, labels: [string]...)
    function record_int64_up_down_count(handle: &Int64UpDownCountHandle, incr: int64, labels: [string]...)
    function register_async_reporter(reporter: AsyncMetricReporter, descriptors: [AsyncMetric]...) -> () -> unit
}

// AsyncMetricReporter is an interface for types that record metrics asynchronously
// for the set of descriptors they are registered with. The AsyncMetricsRecorder
// parameter is used to record values for these metrics.
//
// Implementations must make unique recordings across all registered
// AsyncMetricReporters. Meaning, they should not report values for a metric with
// the same attributes as another AsyncMetricReporter will report.
//
// Implementations must be concurrent-safe.
export interface AsyncMetricReporter {
    function report(AsyncMetricsRecorder) -> Error
}

// AsyncMetricReporterFunc is an adapter to allow the use of ordinary functions as
// AsyncMetricReporters.
export type AsyncMetricReporterFunc = (AsyncMetricsRecorder) -> Error

// Report calls f(r).
export function (f: AsyncMetricReporterFunc).report(r: AsyncMetricsRecorder) -> Error {
    return f(r)
}

// AsyncMetricsRecorder records on asynchronous metrics derived from metric registry.
export interface AsyncMetricsRecorder {
    function record_int64_async_gauge(handle: &Int64AsyncGaugeHandle, incr: int64, labels: [string]...)
}

// Metrics is an experimental legacy alias of the now-stable stats.MetricSet.
// Metrics will be deleted in a future release.
export alias Metrics = stats::MetricSet

// Metric was replaced by direct usage of strings.
export alias Metric = string

// NewMetrics is an experimental legacy alias of the now-stable
// stats.NewMetricSet.  NewMetrics will be deleted in a future release.
export function new_metrics(metrics: [Metric]...) -> &Metrics {
    return stats::new_metric_set(metrics...)
}

// UnimplementedMetricsRecorder must be embedded to have forward compatible implementations.
export struct UnimplementedMetricsRecorder {
    export internal::EnforceMetricsRecorderEmbedding,
}

// RecordInt64Count provides a no-op implementation.
export function (self_recv: UnimplementedMetricsRecorder).record_int64_count(_: &Int64CountHandle, _: int64, _: [string]...) {
}

// RecordFloat64Count provides a no-op implementation.
export function (self_recv: UnimplementedMetricsRecorder).record_float64_count(_: &Float64CountHandle, _: float, _: [string]...) {
}

// RecordInt64Histo provides a no-op implementation.
export function (self_recv: UnimplementedMetricsRecorder).record_int64_histo(_: &Int64HistoHandle, _: int64, _: [string]...) {
}

// RecordFloat64Histo provides a no-op implementation.
export function (self_recv: UnimplementedMetricsRecorder).record_float64_histo(_: &Float64HistoHandle, _: float, _: [string]...) {
}

// RecordInt64Gauge provides a no-op implementation.
export function (self_recv: UnimplementedMetricsRecorder).record_int64_gauge(_: &Int64GaugeHandle, _: int64, _: [string]...) {
}

// RecordInt64UpDownCount provides a no-op implementation.
export function (self_recv: UnimplementedMetricsRecorder).record_int64_up_down_count(_: &Int64UpDownCountHandle, _: int64, _: [string]...) {
}

// RegisterAsyncReporter provides a no-op implementation.
export function (self_recv: UnimplementedMetricsRecorder).register_async_reporter(_: AsyncMetricReporter, _: [AsyncMetric]...) -> () -> unit {
    return function() {
    }
}
