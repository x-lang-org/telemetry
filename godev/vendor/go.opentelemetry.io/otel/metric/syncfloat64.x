// Copyright The OpenTelemetry Authors
// SPDX-License-Identifier: Apache-2.0

module metric

import context
import "go.opentelemetry.io/otel/metric/embedded"

// Float64Counter is an instrument that records increasing float64 values.
//
// Warning: Methods may be added to this interface in minor releases. See
// package documentation on API implementation for information on how to set
// default behavior for unimplemented methods.
export interface Float64Counter extends embedded::Float64Counter {
    function add(ctx: context::Context, incr: float, options: [AddOption]...)
    function enabled(context::Context) -> boolean
}

// Float64CounterConfig contains options for synchronous counter instruments that
// record float64 values.
export struct Float64CounterConfig {
    description_field: string,
    unit_field: string,
}

// NewFloat64CounterConfig returns a new [Float64CounterConfig] with all opts
// applied.
export function new_float64_counter_config(opts: [Float64CounterOption]...) -> Float64CounterConfig {
    let mutable config: Float64CounterConfig = Float64CounterConfig {}
    for o in opts {
        {
            let (_, ok) = try_as<ExperimentalOption>(o)
            if ok {
                continue
            }
        }
        config = o.apply_float64_counter(config)
    }
    return config
}

// Description returns the configured description.
export function (c: Float64CounterConfig).description() -> string {
    return c.description_field
}

// Unit returns the configured unit.
export function (c: Float64CounterConfig).unit() -> string {
    return c.unit_field
}

// Float64CounterOption applies options to a [Float64CounterConfig]. See
// [InstrumentOption] for other options that can be used as a
// Float64CounterOption.
export interface Float64CounterOption {
    private function apply_float64_counter(Float64CounterConfig) -> Float64CounterConfig
}

// Float64UpDownCounter is an instrument that records increasing or decreasing
// float64 values.
//
// Warning: Methods may be added to this interface in minor releases. See
// package documentation on API implementation for information on how to set
// default behavior for unimplemented methods.
export interface Float64UpDownCounter extends embedded::Float64UpDownCounter {
    function add(ctx: context::Context, incr: float, options: [AddOption]...)
    function enabled(context::Context) -> boolean
}

// Float64UpDownCounterConfig contains options for synchronous counter
// instruments that record float64 values.
export struct Float64UpDownCounterConfig {
    description_field: string,
    unit_field: string,
}

// NewFloat64UpDownCounterConfig returns a new [Float64UpDownCounterConfig]
// with all opts applied.
export function new_float64_up_down_counter_config(opts: [Float64UpDownCounterOption]...) -> Float64UpDownCounterConfig {
    let mutable config: Float64UpDownCounterConfig = Float64UpDownCounterConfig {}
    for o in opts {
        {
            let (_, ok) = try_as<ExperimentalOption>(o)
            if ok {
                continue
            }
        }
        config = o.apply_float64_up_down_counter(config)
    }
    return config
}

// Description returns the configured description.
export function (c: Float64UpDownCounterConfig).description() -> string {
    return c.description_field
}

// Unit returns the configured unit.
export function (c: Float64UpDownCounterConfig).unit() -> string {
    return c.unit_field
}

// Float64UpDownCounterOption applies options to a
// [Float64UpDownCounterConfig]. See [InstrumentOption] for other options that
// can be used as a Float64UpDownCounterOption.
export interface Float64UpDownCounterOption {
    private function apply_float64_up_down_counter(Float64UpDownCounterConfig) -> Float64UpDownCounterConfig
}

// Float64Histogram is an instrument that records a distribution of float64
// values.
//
// Warning: Methods may be added to this interface in minor releases. See
// package documentation on API implementation for information on how to set
// default behavior for unimplemented methods.
export interface Float64Histogram extends embedded::Float64Histogram {
    function record(ctx: context::Context, incr: float, options: [RecordOption]...)
    function enabled(context::Context) -> boolean
}

// Float64HistogramConfig contains options for synchronous histogram
// instruments that record float64 values.
export struct Float64HistogramConfig {
    description_field: string,
    unit_field: string,
    explicit_bucket_boundaries_field: [float],
}

// NewFloat64HistogramConfig returns a new [Float64HistogramConfig] with all
// opts applied.
export function new_float64_histogram_config(opts: [Float64HistogramOption]...) -> Float64HistogramConfig {
    let mutable config: Float64HistogramConfig = Float64HistogramConfig {}
    for o in opts {
        {
            let (_, ok) = try_as<ExperimentalOption>(o)
            if ok {
                continue
            }
        }
        config = o.apply_float64_histogram(config)
    }
    return config
}

// Description returns the configured description.
export function (c: Float64HistogramConfig).description() -> string {
    return c.description_field
}

// Unit returns the configured unit.
export function (c: Float64HistogramConfig).unit() -> string {
    return c.unit_field
}

// ExplicitBucketBoundaries returns the configured explicit bucket boundaries.
export function (c: Float64HistogramConfig).explicit_bucket_boundaries() -> [float] {
    return c.explicit_bucket_boundaries_field
}

// Float64HistogramOption applies options to a [Float64HistogramConfig]. See
// [InstrumentOption] for other options that can be used as a
// Float64HistogramOption.
export interface Float64HistogramOption {
    private function apply_float64_histogram(Float64HistogramConfig) -> Float64HistogramConfig
}

// Float64Gauge is an instrument that records instantaneous float64 values.
//
// Warning: Methods may be added to this interface in minor releases. See
// package documentation on API implementation for information on how to set
// default behavior for unimplemented methods.
export interface Float64Gauge extends embedded::Float64Gauge {
    function record(ctx: context::Context, value: float, options: [RecordOption]...)
    function enabled(context::Context) -> boolean
}

// Float64GaugeConfig contains options for synchronous gauge instruments that
// record float64 values.
export struct Float64GaugeConfig {
    description_field: string,
    unit_field: string,
}

// NewFloat64GaugeConfig returns a new [Float64GaugeConfig] with all opts
// applied.
export function new_float64_gauge_config(opts: [Float64GaugeOption]...) -> Float64GaugeConfig {
    let mutable config: Float64GaugeConfig = Float64GaugeConfig {}
    for o in opts {
        {
            let (_, ok) = try_as<ExperimentalOption>(o)
            if ok {
                continue
            }
        }
        config = o.apply_float64_gauge(config)
    }
    return config
}

// Description returns the configured description.
export function (c: Float64GaugeConfig).description() -> string {
    return c.description_field
}

// Unit returns the configured unit.
export function (c: Float64GaugeConfig).unit() -> string {
    return c.unit_field
}

// Float64GaugeOption applies options to a [Float64GaugeConfig]. See
// [InstrumentOption] for other options that can be used as a
// Float64GaugeOption.
export interface Float64GaugeOption {
    private function apply_float64_gauge(Float64GaugeConfig) -> Float64GaugeConfig
}
