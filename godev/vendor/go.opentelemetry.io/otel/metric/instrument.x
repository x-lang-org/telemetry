// Copyright The OpenTelemetry Authors
// SPDX-License-Identifier: Apache-2.0

module metric

import "go.opentelemetry.io/otel/attribute"

// Observable is used as a grouping mechanism for all instruments that are
// updated within a Callback.
export interface Observable {
    private function observable()
}

// InstrumentOption applies options to all instruments.
export interface InstrumentOption extends Int64CounterOption, Int64UpDownCounterOption, Int64HistogramOption, Int64GaugeOption, Int64ObservableCounterOption, Int64ObservableUpDownCounterOption, Int64ObservableGaugeOption, Float64CounterOption, Float64UpDownCounterOption, Float64HistogramOption, Float64GaugeOption, Float64ObservableCounterOption, Float64ObservableUpDownCounterOption, Float64ObservableGaugeOption {}

// HistogramOption applies options to histogram instruments.
export interface HistogramOption extends Int64HistogramOption, Float64HistogramOption {}

type DescOpt = string

function (o: DescOpt).apply_float64_counter(mutable c: Float64CounterConfig) -> Float64CounterConfig {
    c.description_field = (o as string)
    return c
}

function (o: DescOpt).apply_float64_up_down_counter(mutable c: Float64UpDownCounterConfig) -> Float64UpDownCounterConfig {
    c.description_field = (o as string)
    return c
}

function (o: DescOpt).apply_float64_histogram(mutable c: Float64HistogramConfig) -> Float64HistogramConfig {
    c.description_field = (o as string)
    return c
}

function (o: DescOpt).apply_float64_gauge(mutable c: Float64GaugeConfig) -> Float64GaugeConfig {
    c.description_field = (o as string)
    return c
}

function (o: DescOpt).apply_float64_observable_counter(mutable c: Float64ObservableCounterConfig) -> Float64ObservableCounterConfig {
    c.description_field = (o as string)
    return c
}

function (o: DescOpt).apply_float64_observable_up_down_counter(mutable c: Float64ObservableUpDownCounterConfig) -> Float64ObservableUpDownCounterConfig {
    c.description_field = (o as string)
    return c
}

function (o: DescOpt).apply_float64_observable_gauge(mutable c: Float64ObservableGaugeConfig) -> Float64ObservableGaugeConfig {
    c.description_field = (o as string)
    return c
}

function (o: DescOpt).apply_int64_counter(mutable c: Int64CounterConfig) -> Int64CounterConfig {
    c.description_field = (o as string)
    return c
}

function (o: DescOpt).apply_int64_up_down_counter(mutable c: Int64UpDownCounterConfig) -> Int64UpDownCounterConfig {
    c.description_field = (o as string)
    return c
}

function (o: DescOpt).apply_int64_histogram(mutable c: Int64HistogramConfig) -> Int64HistogramConfig {
    c.description_field = (o as string)
    return c
}

function (o: DescOpt).apply_int64_gauge(mutable c: Int64GaugeConfig) -> Int64GaugeConfig {
    c.description_field = (o as string)
    return c
}

function (o: DescOpt).apply_int64_observable_counter(mutable c: Int64ObservableCounterConfig) -> Int64ObservableCounterConfig {
    c.description_field = (o as string)
    return c
}

function (o: DescOpt).apply_int64_observable_up_down_counter(mutable c: Int64ObservableUpDownCounterConfig) -> Int64ObservableUpDownCounterConfig {
    c.description_field = (o as string)
    return c
}

function (o: DescOpt).apply_int64_observable_gauge(mutable c: Int64ObservableGaugeConfig) -> Int64ObservableGaugeConfig {
    c.description_field = (o as string)
    return c
}

// WithDescription sets the instrument description.
export function with_description(desc: string) -> InstrumentOption {
    return (desc as DescOpt)
}

type UnitOpt = string

function (o: UnitOpt).apply_float64_counter(mutable c: Float64CounterConfig) -> Float64CounterConfig {
    c.unit_field = (o as string)
    return c
}

function (o: UnitOpt).apply_float64_up_down_counter(mutable c: Float64UpDownCounterConfig) -> Float64UpDownCounterConfig {
    c.unit_field = (o as string)
    return c
}

function (o: UnitOpt).apply_float64_histogram(mutable c: Float64HistogramConfig) -> Float64HistogramConfig {
    c.unit_field = (o as string)
    return c
}

function (o: UnitOpt).apply_float64_gauge(mutable c: Float64GaugeConfig) -> Float64GaugeConfig {
    c.unit_field = (o as string)
    return c
}

function (o: UnitOpt).apply_float64_observable_counter(mutable c: Float64ObservableCounterConfig) -> Float64ObservableCounterConfig {
    c.unit_field = (o as string)
    return c
}

function (o: UnitOpt).apply_float64_observable_up_down_counter(mutable c: Float64ObservableUpDownCounterConfig) -> Float64ObservableUpDownCounterConfig {
    c.unit_field = (o as string)
    return c
}

function (o: UnitOpt).apply_float64_observable_gauge(mutable c: Float64ObservableGaugeConfig) -> Float64ObservableGaugeConfig {
    c.unit_field = (o as string)
    return c
}

function (o: UnitOpt).apply_int64_counter(mutable c: Int64CounterConfig) -> Int64CounterConfig {
    c.unit_field = (o as string)
    return c
}

function (o: UnitOpt).apply_int64_up_down_counter(mutable c: Int64UpDownCounterConfig) -> Int64UpDownCounterConfig {
    c.unit_field = (o as string)
    return c
}

function (o: UnitOpt).apply_int64_histogram(mutable c: Int64HistogramConfig) -> Int64HistogramConfig {
    c.unit_field = (o as string)
    return c
}

function (o: UnitOpt).apply_int64_gauge(mutable c: Int64GaugeConfig) -> Int64GaugeConfig {
    c.unit_field = (o as string)
    return c
}

function (o: UnitOpt).apply_int64_observable_counter(mutable c: Int64ObservableCounterConfig) -> Int64ObservableCounterConfig {
    c.unit_field = (o as string)
    return c
}

function (o: UnitOpt).apply_int64_observable_up_down_counter(mutable c: Int64ObservableUpDownCounterConfig) -> Int64ObservableUpDownCounterConfig {
    c.unit_field = (o as string)
    return c
}

function (o: UnitOpt).apply_int64_observable_gauge(mutable c: Int64ObservableGaugeConfig) -> Int64ObservableGaugeConfig {
    c.unit_field = (o as string)
    return c
}

// WithUnit sets the instrument unit.
//
// The unit u should be defined using the appropriate [UCUM](https://ucum.org) case-sensitive code.
export function with_unit(u: string) -> InstrumentOption {
    return (u as UnitOpt)
}

// WithExplicitBucketBoundaries sets the instrument explicit bucket boundaries.
//
// This option is considered "advisory", and may be ignored by API implementations.
export function with_explicit_bucket_boundaries(bounds: [float]...) -> HistogramOption {
    return (bounds as BucketOpt)
}

type BucketOpt = [float]

function (o: BucketOpt).apply_float64_histogram(mutable c: Float64HistogramConfig) -> Float64HistogramConfig {
    c.explicit_bucket_boundaries_field = o
    return c
}

function (o: BucketOpt).apply_int64_histogram(mutable c: Int64HistogramConfig) -> Int64HistogramConfig {
    c.explicit_bucket_boundaries_field = o
    return c
}

// AddOption applies options to an addition measurement. See
// [MeasurementOption] for other options that can be used as an AddOption.
export interface AddOption {
    private function apply_add(AddConfig) -> AddConfig
}

// AddConfig contains options for an addition measurement.
export struct AddConfig {
    attrs: attribute::Set,
}

// NewAddConfig returns a new [AddConfig] with all opts applied.
export function new_add_config(opts: [AddOption]) -> AddConfig {
    let mutable config = AddConfig { attrs: *attribute::empty_set() }
    for o in opts {
        {
            let (_, ok) = try_as<ExperimentalOption>(o)
            if ok {
                continue
            }
        }
        config = o.apply_add(config)
    }
    return config
}

// Attributes returns the configured attribute set.
export function (c: AddConfig).attributes() -> attribute::Set {
    return c.attrs
}

// RecordOption applies options to an addition measurement. See
// [MeasurementOption] for other options that can be used as a RecordOption.
export interface RecordOption {
    private function apply_record(RecordConfig) -> RecordConfig
}

// RecordConfig contains options for a recorded measurement.
export struct RecordConfig {
    attrs: attribute::Set,
}

// NewRecordConfig returns a new [RecordConfig] with all opts applied.
export function new_record_config(opts: [RecordOption]) -> RecordConfig {
    let mutable config = RecordConfig { attrs: *attribute::empty_set() }
    for o in opts {
        {
            let (_, ok) = try_as<ExperimentalOption>(o)
            if ok {
                continue
            }
        }
        config = o.apply_record(config)
    }
    return config
}

// Attributes returns the configured attribute set.
export function (c: RecordConfig).attributes() -> attribute::Set {
    return c.attrs
}

// ObserveOption applies options to an addition measurement. See
// [MeasurementOption] for other options that can be used as a ObserveOption.
export interface ObserveOption {
    private function apply_observe(ObserveConfig) -> ObserveConfig
}

// ObserveConfig contains options for an observed measurement.
export struct ObserveConfig {
    attrs: attribute::Set,
}

// NewObserveConfig returns a new [ObserveConfig] with all opts applied.
export function new_observe_config(opts: [ObserveOption]) -> ObserveConfig {
    let mutable config = ObserveConfig { attrs: *attribute::empty_set() }
    for o in opts {
        {
            let (_, ok) = try_as<ExperimentalOption>(o)
            if ok {
                continue
            }
        }
        config = o.apply_observe(config)
    }
    return config
}

// Attributes returns the configured attribute set.
export function (c: ObserveConfig).attributes() -> attribute::Set {
    return c.attrs
}

// MeasurementOption applies options to all instrument measurement.
export interface MeasurementOption extends AddOption, RecordOption, ObserveOption {}

struct AttrOpt {
    set_field: attribute::Set,
}

export function (mutable o: &AttrOpt).set(set: attribute::Set) {
    o.set_field = set
}

// mergeSets returns the union of keys between a and b. Any duplicate keys will
// use the value associated with b.
function merge_sets(a: attribute::Set, b: attribute::Set) -> attribute::Set {
    let iter = attribute::new_merge_iterator(&b, &a)
    let mutable merged = ([attribute::KeyValue])::with_capacity(a.len() + b.len())
    while iter.next() {
        merged = merged.appending(iter.attribute())
    }
    return attribute::new_set(merged...)
}

function (o: &AttrOpt).apply_add(mutable c: AddConfig) -> AddConfig {
    when {
        (o.set_field.len() == 0) => {
        }
        (c.attrs.len() == 0) => {
            c.attrs = o.set_field
        }
        _ => {
            c.attrs = merge_sets(c.attrs, o.set_field)
        }
    }
    return c
}

function (o: &AttrOpt).apply_record(mutable c: RecordConfig) -> RecordConfig {
    when {
        (o.set_field.len() == 0) => {
        }
        (c.attrs.len() == 0) => {
            c.attrs = o.set_field
        }
        _ => {
            c.attrs = merge_sets(c.attrs, o.set_field)
        }
    }
    return c
}

function (o: &AttrOpt).apply_observe(mutable c: ObserveConfig) -> ObserveConfig {
    when {
        (o.set_field.len() == 0) => {
        }
        (c.attrs.len() == 0) => {
            c.attrs = o.set_field
        }
        _ => {
            c.attrs = merge_sets(c.attrs, o.set_field)
        }
    }
    return c
}

// WithAttributeSet sets the attribute Set associated with a measurement is
// made with.
//
// If multiple WithAttributeSet or WithAttributes options are passed the
// attributes will be merged together in the order they are passed. Attributes
// with duplicate keys will use the last value passed.
//
// Experimental: The returned option may implement
// [go.opentelemetry.io/otel/metric/x.Settable][attribute.Set], which can be
// used to replace the option's attribute set and reuse the option without
// additional allocations. This behavior is experimental and may be changed or
// removed in a future release without notice.
export function with_attribute_set(attributes: attribute::Set) -> MeasurementOption {
    return &AttrOpt { set_field: attributes }
}

// WithAttributes converts attributes into an attribute Set and sets the Set to
// be associated with a measurement. This is shorthand for:
//
//	cp := make([]attribute.KeyValue, len(attributes))
//	copy(cp, attributes)
//	WithAttributeSet(attribute.NewSet(cp...))
//
// [attribute.NewSet] may modify the passed attributes so this will make a copy
// of attributes before creating a set in order to ensure this function is
// concurrent safe. This makes this option function less optimized in
// comparison to [WithAttributeSet]. Therefore, [WithAttributeSet] should be
// preferred for performance sensitive code.
//
// See [WithAttributeSet] for information about how multiple WithAttributes are
// merged.
//
// Experimental: The returned option may implement
// [go.opentelemetry.io/otel/metric/x.Settable][[]attribute.KeyValue], which can be
// used to replace the option's attributes and reuse the option without
// additional allocations. This behavior is experimental and may be changed or
// removed in a future release without notice.
export function with_attributes(attributes: [attribute::KeyValue]...) -> MeasurementOption {
    let cp = ([attribute::KeyValue])::with_length(attributes.length())
    cp.copy_from(attributes)
    return &AttrOpt { set_field: attribute::new_set(cp...) }
}
