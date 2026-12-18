// Copyright The OpenTelemetry Authors
// SPDX-License-Identifier: Apache-2.0

module metric

import context
import "go.opentelemetry.io/otel/metric/embedded"

// Float64Observable describes a set of instruments used asynchronously to
// record float64 measurements once per collection cycle. Observations of
// these instruments are only made within a callback.
//
// Warning: Methods may be added to this interface in minor releases.
export interface Float64Observable extends Observable {
    private function float64_observable()
}

// Float64ObservableCounter is an instrument used to asynchronously record
// increasing float64 measurements once per collection cycle. Observations are
// only made within a callback for this instrument. The value observed is
// assumed the to be the cumulative sum of the count.
//
// Warning: Methods may be added to this interface in minor releases. See
// package documentation on API implementation for information on how to set
// default behavior for
// unimplemented methods.
export interface Float64ObservableCounter extends embedded::Float64ObservableCounter, Float64Observable {}

// Float64ObservableCounterConfig contains options for asynchronous counter
// instruments that record float64 values.
export struct Float64ObservableCounterConfig {
    description_field: string,
    unit_field: string,
    callbacks_field: [Float64Callback],
}

// NewFloat64ObservableCounterConfig returns a new
// [Float64ObservableCounterConfig] with all opts applied.
export function new_float64_observable_counter_config(opts: [Float64ObservableCounterOption]...) -> Float64ObservableCounterConfig {
    let mutable config: Float64ObservableCounterConfig = Float64ObservableCounterConfig {}
    for o in opts {
        {
            let (_, ok) = try_as<ExperimentalOption>(o)
            if ok {
                continue
            }
        }
        config = o.apply_float64_observable_counter(config)
    }
    return config
}

// Description returns the configured description.
export function (c: Float64ObservableCounterConfig).description() -> string {
    return c.description_field
}

// Unit returns the configured unit.
export function (c: Float64ObservableCounterConfig).unit() -> string {
    return c.unit_field
}

// Callbacks returns the configured callbacks.
export function (c: Float64ObservableCounterConfig).callbacks() -> [Float64Callback] {
    return c.callbacks_field
}

// Float64ObservableCounterOption applies options to a
// [Float64ObservableCounterConfig]. See [Float64ObservableOption] and
// [InstrumentOption] for other options that can be used as a
// Float64ObservableCounterOption.
export interface Float64ObservableCounterOption {
    private function apply_float64_observable_counter(Float64ObservableCounterConfig) -> Float64ObservableCounterConfig
}

// Float64ObservableUpDownCounter is an instrument used to asynchronously
// record float64 measurements once per collection cycle. Observations are only
// made within a callback for this instrument. The value observed is assumed
// the to be the cumulative sum of the count.
//
// Warning: Methods may be added to this interface in minor releases. See
// package documentation on API implementation for information on how to set
// default behavior for unimplemented methods.
export interface Float64ObservableUpDownCounter extends embedded::Float64ObservableUpDownCounter, Float64Observable {}

// Float64ObservableUpDownCounterConfig contains options for asynchronous
// counter instruments that record float64 values.
export struct Float64ObservableUpDownCounterConfig {
    description_field: string,
    unit_field: string,
    callbacks_field: [Float64Callback],
}

// NewFloat64ObservableUpDownCounterConfig returns a new
// [Float64ObservableUpDownCounterConfig] with all opts applied.
export function new_float64_observable_up_down_counter_config(opts: [Float64ObservableUpDownCounterOption]...) -> Float64ObservableUpDownCounterConfig {
    let mutable config: Float64ObservableUpDownCounterConfig = Float64ObservableUpDownCounterConfig {}
    for o in opts {
        {
            let (_, ok) = try_as<ExperimentalOption>(o)
            if ok {
                continue
            }
        }
        config = o.apply_float64_observable_up_down_counter(config)
    }
    return config
}

// Description returns the configured description.
export function (c: Float64ObservableUpDownCounterConfig).description() -> string {
    return c.description_field
}

// Unit returns the configured unit.
export function (c: Float64ObservableUpDownCounterConfig).unit() -> string {
    return c.unit_field
}

// Callbacks returns the configured callbacks.
export function (c: Float64ObservableUpDownCounterConfig).callbacks() -> [Float64Callback] {
    return c.callbacks_field
}

// Float64ObservableUpDownCounterOption applies options to a
// [Float64ObservableUpDownCounterConfig]. See [Float64ObservableOption] and
// [InstrumentOption] for other options that can be used as a
// Float64ObservableUpDownCounterOption.
export interface Float64ObservableUpDownCounterOption {
    private function apply_float64_observable_up_down_counter(Float64ObservableUpDownCounterConfig) -> Float64ObservableUpDownCounterConfig
}

// Float64ObservableGauge is an instrument used to asynchronously record
// instantaneous float64 measurements once per collection cycle. Observations
// are only made within a callback for this instrument.
//
// Warning: Methods may be added to this interface in minor releases. See
// package documentation on API implementation for information on how to set
// default behavior for unimplemented methods.
export interface Float64ObservableGauge extends embedded::Float64ObservableGauge, Float64Observable {}

// Float64ObservableGaugeConfig contains options for asynchronous counter
// instruments that record float64 values.
export struct Float64ObservableGaugeConfig {
    description_field: string,
    unit_field: string,
    callbacks_field: [Float64Callback],
}

// NewFloat64ObservableGaugeConfig returns a new [Float64ObservableGaugeConfig]
// with all opts applied.
export function new_float64_observable_gauge_config(opts: [Float64ObservableGaugeOption]...) -> Float64ObservableGaugeConfig {
    let mutable config: Float64ObservableGaugeConfig = Float64ObservableGaugeConfig {}
    for o in opts {
        {
            let (_, ok) = try_as<ExperimentalOption>(o)
            if ok {
                continue
            }
        }
        config = o.apply_float64_observable_gauge(config)
    }
    return config
}

// Description returns the configured description.
export function (c: Float64ObservableGaugeConfig).description() -> string {
    return c.description_field
}

// Unit returns the configured unit.
export function (c: Float64ObservableGaugeConfig).unit() -> string {
    return c.unit_field
}

// Callbacks returns the configured callbacks.
export function (c: Float64ObservableGaugeConfig).callbacks() -> [Float64Callback] {
    return c.callbacks_field
}

// Float64ObservableGaugeOption applies options to a
// [Float64ObservableGaugeConfig]. See [Float64ObservableOption] and
// [InstrumentOption] for other options that can be used as a
// Float64ObservableGaugeOption.
export interface Float64ObservableGaugeOption {
    private function apply_float64_observable_gauge(Float64ObservableGaugeConfig) -> Float64ObservableGaugeConfig
}

// Float64Observer is a recorder of float64 measurements.
//
// Warning: Methods may be added to this interface in minor releases. See
// package documentation on API implementation for information on how to set
// default behavior for unimplemented methods.
export interface Float64Observer extends embedded::Float64Observer {
    function observe(value: float, options: [ObserveOption]...)
}

// Float64Callback is a function registered with a Meter that makes
// observations for a Float64Observable instrument it is registered with.
// Calls to the Float64Observer record measurement values for the
// Float64Observable.
//
// The function needs to complete in a finite amount of time and the deadline
// of the passed context is expected to be honored.
//
// The function needs to make unique observations across all registered
// Float64Callbacks. Meaning, it should not report measurements with the same
// attributes as another Float64Callbacks also registered for the same
// instrument.
//
// The function needs to be reentrant and concurrent safe.
//
// Note that Go's mutexes are not reentrant, and locking a mutex takes
// an indefinite amount of time. It is therefore advised to avoid
// using mutexes inside callbacks.
export type Float64Callback = (context::Context, Float64Observer) -> Error

// Float64ObservableOption applies options to float64 Observer instruments.
export interface Float64ObservableOption extends Float64ObservableCounterOption, Float64ObservableUpDownCounterOption, Float64ObservableGaugeOption {}

struct Float64CallbackOpt {
    cback: Float64Callback,
}

function (o: Float64CallbackOpt).apply_float64_observable_counter(mutable cfg: Float64ObservableCounterConfig) -> Float64ObservableCounterConfig {
    cfg.callbacks_field = cfg.callbacks_field.appending(o.cback)
    return cfg
}

function (o: Float64CallbackOpt).apply_float64_observable_up_down_counter(mutable cfg: Float64ObservableUpDownCounterConfig) -> Float64ObservableUpDownCounterConfig {
    cfg.callbacks_field = cfg.callbacks_field.appending(o.cback)
    return cfg
}

function (o: Float64CallbackOpt).apply_float64_observable_gauge(mutable cfg: Float64ObservableGaugeConfig) -> Float64ObservableGaugeConfig {
    cfg.callbacks_field = cfg.callbacks_field.appending(o.cback)
    return cfg
}

// WithFloat64Callback adds callback to be called for an instrument.
export function with_float64_callback(callback: Float64Callback) -> Float64ObservableOption {
    return Float64CallbackOpt { cback: callback }
}
