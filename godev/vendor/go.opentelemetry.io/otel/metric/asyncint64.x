// Copyright The OpenTelemetry Authors
// SPDX-License-Identifier: Apache-2.0

module metric

import context
import "go.opentelemetry.io/otel/metric/embedded"

// Int64Observable describes a set of instruments used asynchronously to record
// int64 measurements once per collection cycle. Observations of these
// instruments are only made within a callback.
//
// Warning: Methods may be added to this interface in minor releases.
export interface Int64Observable extends Observable {
    private function int64_observable()
}

// Int64ObservableCounter is an instrument used to asynchronously record
// increasing int64 measurements once per collection cycle. Observations are
// only made within a callback for this instrument. The value observed is
// assumed the to be the cumulative sum of the count.
//
// Warning: Methods may be added to this interface in minor releases. See
// package documentation on API implementation for information on how to set
// default behavior for unimplemented methods.
export interface Int64ObservableCounter extends embedded::Int64ObservableCounter, Int64Observable {}

// Int64ObservableCounterConfig contains options for asynchronous counter
// instruments that record int64 values.
export struct Int64ObservableCounterConfig {
    description_field: string,
    unit_field: string,
    callbacks_field: [Int64Callback],
}

// NewInt64ObservableCounterConfig returns a new [Int64ObservableCounterConfig]
// with all opts applied.
export function new_int64_observable_counter_config(opts: [Int64ObservableCounterOption]...) -> Int64ObservableCounterConfig {
    let mutable config: Int64ObservableCounterConfig = Int64ObservableCounterConfig {}
    for o in opts {
        {
            let (_, ok) = try_as<ExperimentalOption>(o)
            if ok {
                continue
            }
        }
        config = o.apply_int64_observable_counter(config)
    }
    return config
}

// Description returns the configured description.
export function (c: Int64ObservableCounterConfig).description() -> string {
    return c.description_field
}

// Unit returns the configured unit.
export function (c: Int64ObservableCounterConfig).unit() -> string {
    return c.unit_field
}

// Callbacks returns the configured callbacks.
export function (c: Int64ObservableCounterConfig).callbacks() -> [Int64Callback] {
    return c.callbacks_field
}

// Int64ObservableCounterOption applies options to a
// [Int64ObservableCounterConfig]. See [Int64ObservableOption] and
// [InstrumentOption] for other options that can be used as an
// Int64ObservableCounterOption.
export interface Int64ObservableCounterOption {
    private function apply_int64_observable_counter(Int64ObservableCounterConfig) -> Int64ObservableCounterConfig
}

// Int64ObservableUpDownCounter is an instrument used to asynchronously record
// int64 measurements once per collection cycle. Observations are only made
// within a callback for this instrument. The value observed is assumed the to
// be the cumulative sum of the count.
//
// Warning: Methods may be added to this interface in minor releases. See
// package documentation on API implementation for information on how to set
// default behavior for unimplemented methods.
export interface Int64ObservableUpDownCounter extends embedded::Int64ObservableUpDownCounter, Int64Observable {}

// Int64ObservableUpDownCounterConfig contains options for asynchronous counter
// instruments that record int64 values.
export struct Int64ObservableUpDownCounterConfig {
    description_field: string,
    unit_field: string,
    callbacks_field: [Int64Callback],
}

// NewInt64ObservableUpDownCounterConfig returns a new
// [Int64ObservableUpDownCounterConfig] with all opts applied.
export function new_int64_observable_up_down_counter_config(opts: [Int64ObservableUpDownCounterOption]...) -> Int64ObservableUpDownCounterConfig {
    let mutable config: Int64ObservableUpDownCounterConfig = Int64ObservableUpDownCounterConfig {}
    for o in opts {
        {
            let (_, ok) = try_as<ExperimentalOption>(o)
            if ok {
                continue
            }
        }
        config = o.apply_int64_observable_up_down_counter(config)
    }
    return config
}

// Description returns the configured description.
export function (c: Int64ObservableUpDownCounterConfig).description() -> string {
    return c.description_field
}

// Unit returns the configured unit.
export function (c: Int64ObservableUpDownCounterConfig).unit() -> string {
    return c.unit_field
}

// Callbacks returns the configured callbacks.
export function (c: Int64ObservableUpDownCounterConfig).callbacks() -> [Int64Callback] {
    return c.callbacks_field
}

// Int64ObservableUpDownCounterOption applies options to a
// [Int64ObservableUpDownCounterConfig]. See [Int64ObservableOption] and
// [InstrumentOption] for other options that can be used as an
// Int64ObservableUpDownCounterOption.
export interface Int64ObservableUpDownCounterOption {
    private function apply_int64_observable_up_down_counter(Int64ObservableUpDownCounterConfig) -> Int64ObservableUpDownCounterConfig
}

// Int64ObservableGauge is an instrument used to asynchronously record
// instantaneous int64 measurements once per collection cycle. Observations are
// only made within a callback for this instrument.
//
// Warning: Methods may be added to this interface in minor releases. See
// package documentation on API implementation for information on how to set
// default behavior for unimplemented methods.
export interface Int64ObservableGauge extends embedded::Int64ObservableGauge, Int64Observable {}

// Int64ObservableGaugeConfig contains options for asynchronous counter
// instruments that record int64 values.
export struct Int64ObservableGaugeConfig {
    description_field: string,
    unit_field: string,
    callbacks_field: [Int64Callback],
}

// NewInt64ObservableGaugeConfig returns a new [Int64ObservableGaugeConfig]
// with all opts applied.
export function new_int64_observable_gauge_config(opts: [Int64ObservableGaugeOption]...) -> Int64ObservableGaugeConfig {
    let mutable config: Int64ObservableGaugeConfig = Int64ObservableGaugeConfig {}
    for o in opts {
        {
            let (_, ok) = try_as<ExperimentalOption>(o)
            if ok {
                continue
            }
        }
        config = o.apply_int64_observable_gauge(config)
    }
    return config
}

// Description returns the configured description.
export function (c: Int64ObservableGaugeConfig).description() -> string {
    return c.description_field
}

// Unit returns the configured unit.
export function (c: Int64ObservableGaugeConfig).unit() -> string {
    return c.unit_field
}

// Callbacks returns the configured callbacks.
export function (c: Int64ObservableGaugeConfig).callbacks() -> [Int64Callback] {
    return c.callbacks_field
}

// Int64ObservableGaugeOption applies options to a
// [Int64ObservableGaugeConfig]. See [Int64ObservableOption] and
// [InstrumentOption] for other options that can be used as an
// Int64ObservableGaugeOption.
export interface Int64ObservableGaugeOption {
    private function apply_int64_observable_gauge(Int64ObservableGaugeConfig) -> Int64ObservableGaugeConfig
}

// Int64Observer is a recorder of int64 measurements.
//
// Warning: Methods may be added to this interface in minor releases. See
// package documentation on API implementation for information on how to set
// default behavior for unimplemented methods.
export interface Int64Observer extends embedded::Int64Observer {
    function observe(value: int64, options: [ObserveOption]...)
}

// Int64Callback is a function registered with a Meter that makes observations
// for an Int64Observable instrument it is registered with. Calls to the
// Int64Observer record measurement values for the Int64Observable.
//
// The function needs to complete in a finite amount of time and the deadline
// of the passed context is expected to be honored.
//
// The function needs to make unique observations across all registered
// Int64Callbacks. Meaning, it should not report measurements with the same
// attributes as another Int64Callbacks also registered for the same
// instrument.
//
// The function needs to be reentrant and concurrent safe.
//
// Note that Go's mutexes are not reentrant, and locking a mutex takes
// an indefinite amount of time. It is therefore advised to avoid
// using mutexes inside callbacks.
export type Int64Callback = (context::Context, Int64Observer) -> Error

// Int64ObservableOption applies options to int64 Observer instruments.
export interface Int64ObservableOption extends Int64ObservableCounterOption, Int64ObservableUpDownCounterOption, Int64ObservableGaugeOption {}

struct Int64CallbackOpt {
    cback: Int64Callback,
}

function (o: Int64CallbackOpt).apply_int64_observable_counter(mutable cfg: Int64ObservableCounterConfig) -> Int64ObservableCounterConfig {
    cfg.callbacks_field = cfg.callbacks_field.appending(o.cback)
    return cfg
}

function (o: Int64CallbackOpt).apply_int64_observable_up_down_counter(mutable cfg: Int64ObservableUpDownCounterConfig) -> Int64ObservableUpDownCounterConfig {
    cfg.callbacks_field = cfg.callbacks_field.appending(o.cback)
    return cfg
}

function (o: Int64CallbackOpt).apply_int64_observable_gauge(mutable cfg: Int64ObservableGaugeConfig) -> Int64ObservableGaugeConfig {
    cfg.callbacks_field = cfg.callbacks_field.appending(o.cback)
    return cfg
}

// WithInt64Callback adds callback to be called for an instrument.
export function with_int64_callback(callback: Int64Callback) -> Int64ObservableOption {
    return Int64CallbackOpt { cback: callback }
}
