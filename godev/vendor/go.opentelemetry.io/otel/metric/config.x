// Copyright The OpenTelemetry Authors
// SPDX-License-Identifier: Apache-2.0

module metric

import slices
import "go.opentelemetry.io/otel/attribute"

// MeterConfig contains options for Meters.
export struct MeterConfig {
    instrumentation_version_field: string,
    schema_url_field: string,
    attrs: attribute::Set,
    no_cmp: [() -> unit; 0],
}

// InstrumentationVersion returns the version of the library providing
// instrumentation.
export function (cfg: MeterConfig).instrumentation_version() -> string {
    return cfg.instrumentation_version_field
}

// InstrumentationAttributes returns the attributes associated with the library
// providing instrumentation.
export function (cfg: MeterConfig).instrumentation_attributes() -> attribute::Set {
    return cfg.attrs
}

// SchemaURL is the schema_url of the library providing instrumentation.
export function (cfg: MeterConfig).schema_url() -> string {
    return cfg.schema_url_field
}

// MeterOption is an interface for applying Meter options.
export interface MeterOption {
    private function apply_meter(MeterConfig) -> MeterConfig
}

interface ExperimentalOption {
    function experimental()
}

// NewMeterConfig creates a new MeterConfig and applies
// all the given options.
export function new_meter_config(opts: [MeterOption]...) -> MeterConfig {
    let mutable config: MeterConfig = MeterConfig {}
    for o in opts {
        {
            let (_, ok) = try_as<ExperimentalOption>(o)
            if ok {
                continue
            }
        }
        config = o.apply_meter(config)
    }
    return config
}

type MeterOptionFunc = (MeterConfig) -> MeterConfig

function (fn: MeterOptionFunc).apply_meter(cfg: MeterConfig) -> MeterConfig {
    return fn(cfg)
}

// WithInstrumentationVersion sets the instrumentation version.
export function with_instrumentation_version(version: string) -> MeterOption {
    return (function(mutable config: MeterConfig) -> MeterConfig {
        config.instrumentation_version_field = version
        return config
    } as MeterOptionFunc)
}

// WithInstrumentationAttributes adds the instrumentation attributes.
//
// This is equivalent to calling [WithInstrumentationAttributeSet] with an
// [attribute.Set] created from a clone of the passed attributes.
// [WithInstrumentationAttributeSet] is recommended for more control.
//
// If multiple [WithInstrumentationAttributes] or [WithInstrumentationAttributeSet]
// options are passed, the attributes will be merged together in the order
// they are passed. Attributes with duplicate keys will use the last value passed.
export function with_instrumentation_attributes(attr: [attribute::KeyValue]...) -> MeterOption {
    let set = attribute::new_set(slices::clone(attr)...)
    return with_instrumentation_attribute_set(set)
}

// WithInstrumentationAttributeSet adds the instrumentation attributes.
//
// If multiple [WithInstrumentationAttributes] or [WithInstrumentationAttributeSet]
// options are passed, the attributes will be merged together in the order
// they are passed. Attributes with duplicate keys will use the last value passed.
export function with_instrumentation_attribute_set(set: attribute::Set) -> MeterOption {
    if set.len() == 0 {
        return (function(config: MeterConfig) -> MeterConfig {
            return config
        } as MeterOptionFunc)
    }
    return (function(mutable config_1: MeterConfig) -> MeterConfig {
        if config_1.attrs.len() == 0 {
            config_1.attrs = set
        } else {
            config_1.attrs = merge_sets(config_1.attrs, set)
        }
        return config_1
    } as MeterOptionFunc)
}

// WithSchemaURL sets the schema URL.
export function with_schema_url(schema_url: string) -> MeterOption {
    return (function(mutable config: MeterConfig) -> MeterConfig {
        config.schema_url_field = schema_url
        return config
    } as MeterOptionFunc)
}
