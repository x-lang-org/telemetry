// Copyright The OpenTelemetry Authors
// SPDX-License-Identifier: Apache-2.0

module global

import errors
import sync
import sync.atomic
import "go.opentelemetry.io/otel/internal/errorhandler"
import "go.opentelemetry.io/otel/metric"
import "go.opentelemetry.io/otel/propagation"
import "go.opentelemetry.io/otel/trace"

struct TracerProviderHolder {
    tp: trace::TracerProvider,
}
struct PropagatorsHolder {
    tm: propagation::TextMapPropagator,
}
struct MeterProviderHolder {
    mp: metric::MeterProvider,
}

let global_tracer = default_tracer_value()
let global_propagators = default_propagators_value()
let global_meter_provider = default_meter_provider()
let mutable delegate_trace_once: sync::Once
let mutable delegate_text_map_propagator_once: sync::Once
let mutable delegate_meter_once: sync::Once

// GetErrorHandler returns the global ErrorHandler instance.
//
// The default ErrorHandler instance returned will log all errors to STDERR
// until an override ErrorHandler is set with SetErrorHandler. All
// ErrorHandler returned prior to this will automatically forward errors to
// the set instance instead of logging.
//
// Subsequent calls to SetErrorHandler after the first will not forward errors
// to the new ErrorHandler for prior returned instances.
export function get_error_handler() -> ErrorHandler {
    return errorhandler::get_error_handler()
}

// SetErrorHandler sets the global ErrorHandler to h.
//
// The first time this is called all ErrorHandler previously returned from
// GetErrorHandler will send errors to h instead of the default logging
// ErrorHandler. Subsequent calls will set the global ErrorHandler, but not
// delegate errors to h.
export function set_error_handler(h: ErrorHandler) {
    errorhandler::set_error_handler(h)
}

// TracerProvider is the internal implementation for global.TracerProvider.
export function tracer_provider() -> trace::TracerProvider {
    return assert_as<TracerProviderHolder>(global_tracer.load()).tp
}

// SetTracerProvider is the internal implementation for global.SetTracerProvider.
export function set_tracer_provider(tp: trace::TracerProvider) {
    let current = tracer_provider()
    {
        let (_, c_ok) = try_as<&TracerProvider>(current)
        if c_ok {
            {
                let (_, tp_ok) = try_as<&TracerProvider>(tp)
                if tp_ok and (current == tp) {
                    error_val(errors::new("no delegate configured in tracer provider"), "Setting tracer provider to its current value. No delegate will be configured")
                    return
                }
            }
        }
    }
    delegate_trace_once.do(function() {
        {
            let (def, ok) = try_as<&TracerProvider>(current)
            if ok {
                def.set_delegate_1(tp)
            }
        }
    })
    global_tracer.store(TracerProviderHolder { tp: tp })
}

// TextMapPropagator is the internal implementation for global.TextMapPropagator.
export function text_map_propagator() -> propagation::TextMapPropagator {
    return assert_as<PropagatorsHolder>(global_propagators.load()).tm
}

// SetTextMapPropagator is the internal implementation for global.SetTextMapPropagator.
export function set_text_map_propagator(p: propagation::TextMapPropagator) {
    let current = text_map_propagator()
    {
        let (_, c_ok) = try_as<&TextMapPropagator>(current)
        if c_ok {
            {
                let (_, p_ok) = try_as<&TextMapPropagator>(p)
                if p_ok and (current == p) {
                    error_val(errors::new("no delegate configured in text map propagator"), "Setting text map propagator to its current value. No delegate will be configured")
                    return
                }
            }
        }
    }
    delegate_text_map_propagator_once.do(function() {
        {
            let (def, ok) = try_as<&TextMapPropagator>(current)
            if ok {
                def.set_delegate(p)
            }
        }
    })
    global_propagators.store(PropagatorsHolder { tm: p })
}

// MeterProvider is the internal implementation for global.MeterProvider.
export function meter_provider() -> metric::MeterProvider {
    return assert_as<MeterProviderHolder>(global_meter_provider.load()).mp
}

// SetMeterProvider is the internal implementation for global.SetMeterProvider.
export function set_meter_provider(mp: metric::MeterProvider) {
    let current = meter_provider()
    {
        let (_, c_ok) = try_as<&MeterProvider>(current)
        if c_ok {
            {
                let (_, mp_ok) = try_as<&MeterProvider>(mp)
                if mp_ok and (current == mp) {
                    error_val(errors::new("no delegate configured in meter provider"), "Setting meter provider to its current value. No delegate will be configured")
                    return
                }
            }
        }
    }
    delegate_meter_once.do(function() {
        {
            let (def, ok) = try_as<&MeterProvider>(current)
            if ok {
                def.set_delegate_1(mp)
            }
        }
    })
    global_meter_provider.store(MeterProviderHolder { mp: mp })
}

function default_tracer_value() -> &atomic::Value {
    let v = &atomic::Value {}
    v.store(TracerProviderHolder { tp: &TracerProvider {} })
    return v
}

function default_propagators_value() -> &atomic::Value {
    let v = &atomic::Value {}
    v.store(PropagatorsHolder { tm: new_text_map_propagator() })
    return v
}

function default_meter_provider() -> &atomic::Value {
    let v = &atomic::Value {}
    v.store(MeterProviderHolder { mp: &MeterProvider {} })
    return v
}
