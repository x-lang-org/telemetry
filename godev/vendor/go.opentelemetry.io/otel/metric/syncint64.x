// Copyright The OpenTelemetry Authors
// SPDX-License-Identifier: Apache-2.0

module metric

import context
import "go.opentelemetry.io/otel/metric/embedded"

// Int64Counter is an instrument that records increasing int64 values.
//
// Warning: Methods may be added to this interface in minor releases. See
// package documentation on API implementation for information on how to set
// default behavior for unimplemented methods.
export interface Int64Counter extends embedded::Int64Counter {
    function add(ctx: context::Context, incr: int64, options: [AddOption]...)
    function enabled(context::Context) -> boolean
}

// Int64CounterConfig contains options for synchronous counter instruments that
// record int64 values.
export struct Int64CounterConfig {
    description_field: string,
    unit_field: string,
}

// NewInt64CounterConfig returns a new [Int64CounterConfig] with all opts
// applied.
export function new_int64_counter_config(opts: [Int64CounterOption]...) -> Int64CounterConfig {
    let mutable config: Int64CounterConfig = Int64CounterConfig {}
    for o in opts {
        {
            let (_, ok) = try_as<ExperimentalOption>(o)
            if ok {
                continue
            }
        }
        config = o.apply_int64_counter(config)
    }
    return config
}

// Description returns the configured description.
export function (c: Int64CounterConfig).description() -> string {
    return c.description_field
}

// Unit returns the configured unit.
export function (c: Int64CounterConfig).unit() -> string {
    return c.unit_field
}

// Int64CounterOption applies options to a [Int64CounterConfig]. See
// [InstrumentOption] for other options that can be used as an
// Int64CounterOption.
export interface Int64CounterOption {
    private function apply_int64_counter(Int64CounterConfig) -> Int64CounterConfig
}

// Int64UpDownCounter is an instrument that records increasing or decreasing
// int64 values.
//
// Warning: Methods may be added to this interface in minor releases. See
// package documentation on API implementation for information on how to set
// default behavior for unimplemented methods.
export interface Int64UpDownCounter extends embedded::Int64UpDownCounter {
    function add(ctx: context::Context, incr: int64, options: [AddOption]...)
    function enabled(context::Context) -> boolean
}

// Int64UpDownCounterConfig contains options for synchronous counter
// instruments that record int64 values.
export struct Int64UpDownCounterConfig {
    description_field: string,
    unit_field: string,
}

// NewInt64UpDownCounterConfig returns a new [Int64UpDownCounterConfig] with
// all opts applied.
export function new_int64_up_down_counter_config(opts: [Int64UpDownCounterOption]...) -> Int64UpDownCounterConfig {
    let mutable config: Int64UpDownCounterConfig = Int64UpDownCounterConfig {}
    for o in opts {
        {
            let (_, ok) = try_as<ExperimentalOption>(o)
            if ok {
                continue
            }
        }
        config = o.apply_int64_up_down_counter(config)
    }
    return config
}

// Description returns the configured description.
export function (c: Int64UpDownCounterConfig).description() -> string {
    return c.description_field
}

// Unit returns the configured unit.
export function (c: Int64UpDownCounterConfig).unit() -> string {
    return c.unit_field
}

// Int64UpDownCounterOption applies options to a [Int64UpDownCounterConfig].
// See [InstrumentOption] for other options that can be used as an
// Int64UpDownCounterOption.
export interface Int64UpDownCounterOption {
    private function apply_int64_up_down_counter(Int64UpDownCounterConfig) -> Int64UpDownCounterConfig
}

// Int64Histogram is an instrument that records a distribution of int64
// values.
//
// Warning: Methods may be added to this interface in minor releases. See
// package documentation on API implementation for information on how to set
// default behavior for unimplemented methods.
export interface Int64Histogram extends embedded::Int64Histogram {
    function record(ctx: context::Context, incr: int64, options: [RecordOption]...)
    function enabled(context::Context) -> boolean
}

// Int64HistogramConfig contains options for synchronous histogram instruments
// that record int64 values.
export struct Int64HistogramConfig {
    description_field: string,
    unit_field: string,
    explicit_bucket_boundaries_field: [float],
}

// NewInt64HistogramConfig returns a new [Int64HistogramConfig] with all opts
// applied.
export function new_int64_histogram_config(opts: [Int64HistogramOption]...) -> Int64HistogramConfig {
    let mutable config: Int64HistogramConfig = Int64HistogramConfig {}
    for o in opts {
        {
            let (_, ok) = try_as<ExperimentalOption>(o)
            if ok {
                continue
            }
        }
        config = o.apply_int64_histogram(config)
    }
    return config
}

// Description returns the configured description.
export function (c: Int64HistogramConfig).description() -> string {
    return c.description_field
}

// Unit returns the configured unit.
export function (c: Int64HistogramConfig).unit() -> string {
    return c.unit_field
}

// ExplicitBucketBoundaries returns the configured explicit bucket boundaries.
export function (c: Int64HistogramConfig).explicit_bucket_boundaries() -> [float] {
    return c.explicit_bucket_boundaries_field
}

// Int64HistogramOption applies options to a [Int64HistogramConfig]. See
// [InstrumentOption] for other options that can be used as an
// Int64HistogramOption.
export interface Int64HistogramOption {
    private function apply_int64_histogram(Int64HistogramConfig) -> Int64HistogramConfig
}

// Int64Gauge is an instrument that records instantaneous int64 values.
//
// Warning: Methods may be added to this interface in minor releases. See
// package documentation on API implementation for information on how to set
// default behavior for unimplemented methods.
export interface Int64Gauge extends embedded::Int64Gauge {
    function record(ctx: context::Context, value: int64, options: [RecordOption]...)
    function enabled(context::Context) -> boolean
}

// Int64GaugeConfig contains options for synchronous gauge instruments that
// record int64 values.
export struct Int64GaugeConfig {
    description_field: string,
    unit_field: string,
}

// NewInt64GaugeConfig returns a new [Int64GaugeConfig] with all opts
// applied.
export function new_int64_gauge_config(opts: [Int64GaugeOption]...) -> Int64GaugeConfig {
    let mutable config: Int64GaugeConfig = Int64GaugeConfig {}
    for o in opts {
        {
            let (_, ok) = try_as<ExperimentalOption>(o)
            if ok {
                continue
            }
        }
        config = o.apply_int64_gauge(config)
    }
    return config
}

// Description returns the configured description.
export function (c: Int64GaugeConfig).description() -> string {
    return c.description_field
}

// Unit returns the configured unit.
export function (c: Int64GaugeConfig).unit() -> string {
    return c.unit_field
}

// Int64GaugeOption applies options to a [Int64GaugeConfig]. See
// [InstrumentOption] for other options that can be used as a
// Int64GaugeOption.
export interface Int64GaugeOption {
    private function apply_int64_gauge(Int64GaugeConfig) -> Int64GaugeConfig
}
