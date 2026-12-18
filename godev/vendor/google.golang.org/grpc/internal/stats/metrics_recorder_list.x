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

import fmt
import "google.golang.org/grpc/experimental/stats" as estats
import "google.golang.org/grpc/internal"
import "google.golang.org/grpc/stats"

// MetricsRecorderList forwards Record calls to all of its metricsRecorders.
//
// It eats any record calls where the label values provided do not match the
// number of label keys.
export struct MetricsRecorderList {
    export internal::EnforceMetricsRecorderEmbedding,
    metrics_recorders: [estats::MetricsRecorder],
}

// NewMetricsRecorderList creates a new metric recorder list with all the stats
// handlers provided which implement the MetricsRecorder interface.
// If no stats handlers provided implement the MetricsRecorder interface,
// the MetricsRecorder list returned is a no-op.
export function new_metrics_recorder_list(shs: [stats::Handler]) -> &MetricsRecorderList {
    let mutable mrs: [estats::MetricsRecorder] = nil
    for sh in shs {
        {
            let (mr, ok) = try_as<estats::MetricsRecorder>(sh)
            if ok {
                mrs = mrs.appending(mr)
            }
        }
    }
    return &MetricsRecorderList { metrics_recorders: mrs }
}

function verify_labels(desc: &estats::MetricDescriptor, labels_recv: [string]...) {
    {
        let (got, want) = (labels_recv.length(), desc.labels.length() + desc.optional_labels.length())
        if got != want {
            panic(fmt::sprintf("Received %d labels in call to record metric %q, but expected %d.", got, desc.name, want))
        }
    }
}

// RecordInt64Count records the measurement alongside labels on the int
// count associated with the provided handle.
export function (l: &MetricsRecorderList).record_int64_count(handle: &estats::Int64CountHandle, incr: int64, labels: [string]...) {
    verify_labels(handle.descriptor(), labels...)
    for metric_recorder in l.metrics_recorders {
        metric_recorder.record_int64_count(handle, incr, labels...)
    }
}

// RecordInt64UpDownCount records the measurement alongside labels on the int
// count associated with the provided handle.
export function (l: &MetricsRecorderList).record_int64_up_down_count(handle: &estats::Int64UpDownCountHandle, incr: int64, labels: [string]...) {
    verify_labels(handle.descriptor(), labels...)
    for metric_recorder in l.metrics_recorders {
        metric_recorder.record_int64_up_down_count(handle, incr, labels...)
    }
}

// RecordFloat64Count records the measurement alongside labels on the float
// count associated with the provided handle.
export function (l: &MetricsRecorderList).record_float64_count(handle: &estats::Float64CountHandle, incr: float, labels: [string]...) {
    verify_labels(handle.descriptor(), labels...)
    for metric_recorder in l.metrics_recorders {
        metric_recorder.record_float64_count(handle, incr, labels...)
    }
}

// RecordInt64Histo records the measurement alongside labels on the int
// histo associated with the provided handle.
export function (l: &MetricsRecorderList).record_int64_histo(handle: &estats::Int64HistoHandle, incr: int64, labels: [string]...) {
    verify_labels(handle.descriptor(), labels...)
    for metric_recorder in l.metrics_recorders {
        metric_recorder.record_int64_histo(handle, incr, labels...)
    }
}

// RecordFloat64Histo records the measurement alongside labels on the float
// histo associated with the provided handle.
export function (l: &MetricsRecorderList).record_float64_histo(handle: &estats::Float64HistoHandle, incr: float, labels: [string]...) {
    verify_labels(handle.descriptor(), labels...)
    for metric_recorder in l.metrics_recorders {
        metric_recorder.record_float64_histo(handle, incr, labels...)
    }
}

// RecordInt64Gauge records the measurement alongside labels on the int
// gauge associated with the provided handle.
export function (l: &MetricsRecorderList).record_int64_gauge(handle: &estats::Int64GaugeHandle, incr: int64, labels: [string]...) {
    verify_labels(handle.descriptor(), labels...)
    for metric_recorder in l.metrics_recorders {
        metric_recorder.record_int64_gauge(handle, incr, labels...)
    }
}

// RegisterAsyncReporter forwards the registration to all underlying metrics
// recorders.
//
// It returns a cleanup function that, when called, invokes the cleanup function
// returned by each underlying recorder, ensuring the reporter is unregistered
// from all of them.
export function (l: &MetricsRecorderList).register_async_reporter(reporter: estats::AsyncMetricReporter, metrics: [estats::AsyncMetric]...) -> () -> unit {
    let mutable descriptors_map = ({&estats::MetricDescriptor: boolean})::with_capacity(metrics.length())
    for m in metrics {
        descriptors_map[m.descriptor()] = true
    }
    let mutable unregister_fns = ([() -> unit])::with_capacity(l.metrics_recorders.length())
    for mr in l.metrics_recorders {
        let wrapped_callback = function(recorder: estats::AsyncMetricsRecorder) -> Error {
            let wrapped_recorder = &AsyncRecorderWrapper { delegate: recorder, descriptors: descriptors_map }
            return reporter.report(wrapped_recorder)
        }
        unregister_fns = unregister_fns.appending(mr.register_async_reporter((wrapped_callback as estats::AsyncMetricReporterFunc), metrics...))
    }
    return internal::async_reporter_cleanup_delegate(default_clean_up(unregister_fns))
}

function default_clean_up(unregister_fns: [() -> unit]) -> () -> unit {
    return function() {
        for unregister in unregister_fns {
            unregister()
        }
    }
}

struct AsyncRecorderWrapper {
    delegate: estats::AsyncMetricsRecorder,
    descriptors: {&estats::MetricDescriptor: boolean},
}

// RecordIntAsync64Gauge records the measurement alongside labels on the int
// gauge associated with the provided handle.
export function (w: &AsyncRecorderWrapper).record_int64_async_gauge(handle: &estats::Int64AsyncGaugeHandle, value: int64, labels: [string]...) {
    let d = handle.descriptor()
    {
        let (_, ok) = w.descriptors[d]
        if not ok {
            return
        }
    }
    verify_labels(d, labels...)
    w.delegate.record_int64_async_gauge(handle, value, labels...)
}
