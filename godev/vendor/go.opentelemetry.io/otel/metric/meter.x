// Copyright The OpenTelemetry Authors
// SPDX-License-Identifier: Apache-2.0

module metric

import context
import "go.opentelemetry.io/otel/metric/embedded"

// MeterProvider provides access to named Meter instances, for instrumenting
// an application or package.
//
// Warning: Methods may be added to this interface in minor releases. See
// package documentation on API implementation for information on how to set
// default behavior for unimplemented methods.
export interface MeterProvider extends embedded::MeterProvider {
    function meter(name: string, opts: [MeterOption]...) -> Meter
}

// Meter provides access to instrument instances for recording metrics.
//
// Warning: Methods may be added to this interface in minor releases. See
// package documentation on API implementation for information on how to set
// default behavior for unimplemented methods.
export interface Meter extends embedded::Meter {
    function int64_counter(name: string, options: [Int64CounterOption]...) -> (Int64Counter, Error)
    function int64_up_down_counter(name: string, options: [Int64UpDownCounterOption]...) -> (Int64UpDownCounter, Error)
    function int64_histogram(name: string, options: [Int64HistogramOption]...) -> (Int64Histogram, Error)
    function int64_gauge(name: string, options: [Int64GaugeOption]...) -> (Int64Gauge, Error)
    function int64_observable_counter(name: string, options: [Int64ObservableCounterOption]...) -> (Int64ObservableCounter, Error)
    function int64_observable_up_down_counter(name: string, options: [Int64ObservableUpDownCounterOption]...) -> (Int64ObservableUpDownCounter, Error)
    function int64_observable_gauge(name: string, options: [Int64ObservableGaugeOption]...) -> (Int64ObservableGauge, Error)
    function float64_counter(name: string, options: [Float64CounterOption]...) -> (Float64Counter, Error)
    function float64_up_down_counter(name: string, options: [Float64UpDownCounterOption]...) -> (Float64UpDownCounter, Error)
    function float64_histogram(name: string, options: [Float64HistogramOption]...) -> (Float64Histogram, Error)
    function float64_gauge(name: string, options: [Float64GaugeOption]...) -> (Float64Gauge, Error)
    function float64_observable_counter(name: string, options: [Float64ObservableCounterOption]...) -> (Float64ObservableCounter, Error)
    function float64_observable_up_down_counter(name: string, options: [Float64ObservableUpDownCounterOption]...) -> (Float64ObservableUpDownCounter, Error)
    function float64_observable_gauge(name: string, options: [Float64ObservableGaugeOption]...) -> (Float64ObservableGauge, Error)
    function register_callback(f: Callback, instruments: [Observable]...) -> (Registration, Error)
}

// Callback is a function registered with a Meter that makes observations for
// the set of instruments it is registered with. The Observer parameter is used
// to record measurement observations for these instruments.
//
// The function needs to complete in a finite amount of time and the deadline
// of the passed context is expected to be honored.
//
// The function needs to make unique observations across all registered
// Callbacks. Meaning, it should not report measurements for an instrument with
// the same attributes as another Callback will report.
//
// The function needs to be reentrant and concurrent safe.
//
// Note that Go's mutexes are not reentrant, and locking a mutex takes
// an indefinite amount of time. It is therefore advised to avoid
// using mutexes inside callbacks.
export type Callback = (context::Context, Observer) -> Error

// Observer records measurements for multiple instruments in a Callback.
//
// Warning: Methods may be added to this interface in minor releases. See
// package documentation on API implementation for information on how to set
// default behavior for unimplemented methods.
export interface Observer extends embedded::Observer {
    function observe_float64(obsrv: Float64Observable, value: float, opts: [ObserveOption]...)
    function observe_int64(obsrv: Int64Observable, value: int64, opts: [ObserveOption]...)
}

// Registration is an token representing the unique registration of a callback
// for a set of instruments with a Meter.
//
// Warning: Methods may be added to this interface in minor releases. See
// package documentation on API implementation for information on how to set
// default behavior for unimplemented methods.
export interface Registration extends embedded::Registration {
    function unregister() -> Error
}
