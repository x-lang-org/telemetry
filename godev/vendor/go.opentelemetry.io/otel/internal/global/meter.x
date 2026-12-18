// Copyright The OpenTelemetry Authors
// SPDX-License-Identifier: Apache-2.0

module global

import container.list
import context
import reflect
import sync
import "go.opentelemetry.io/otel/metric"
import "go.opentelemetry.io/otel/metric/embedded"

// meterProvider is a placeholder for a configured SDK MeterProvider.
//
// All MeterProvider functionality is forwarded to a delegate once
// configured.
struct MeterProvider {
    export embedded::MeterProvider,
    mtx: sync::Mutex,
    meters: {Il: &Meter},
    delegate: metric::MeterProvider,
}

// setDelegate configures p to delegate all MeterProvider functionality to
// provider.
//
// All Meters provided prior to this function call are switched out to be
// Meters provided by provider. All instruments and callbacks are recreated and
// delegated.
//
// It is guaranteed by the caller that this happens only once.
function (mutable p: &MeterProvider).set_delegate_1(provider: metric::MeterProvider) {
    p.mtx.lock()
    defer p.mtx.unlock()
    p.delegate = provider
    if p.meters.length() == 0 {
        return
    }
    for (_, meter) in p.meters {
        meter.set_delegate_1(provider)
    }
    p.meters = nil
}

// Meter implements MeterProvider.
export function (mutable p: &MeterProvider).meter(name: string, opts: [metric::MeterOption]...) -> metric::Meter {
    p.mtx.lock()
    defer p.mtx.unlock()
    if p.delegate != nil {
        return p.delegate.meter(name, opts...)
    }
    let c = metric::new_meter_config(opts...)
    let key = Il { name: name, version: c.instrumentation_version(), schema: c.schema_url(), attrs: c.instrumentation_attributes() }
    if p.meters == nil {
        p.meters = ({Il: &Meter})::new()
    }
    {
        let (val, ok) = p.meters[key]
        if ok {
            return val
        }
    }
    let t = &Meter { name: name, opts: opts, instruments: ({InstID: DelegatedInstrument})::new() }
    p.meters[key] = t
    return t
}

// meter is a placeholder for a metric.Meter.
//
// All Meter functionality is forwarded to a delegate once configured.
// Otherwise, all functionality is forwarded to a NoopMeter.
struct Meter {
    export embedded::Meter,
    name: string,
    opts: [metric::MeterOption],
    mtx: sync::Mutex,
    instruments: {InstID: DelegatedInstrument},
    registry: list::List,
    delegate: metric::Meter,
}

interface DelegatedInstrument {
    private function set_delegate_1(metric::Meter)
}

// instID are the identifying properties of an instrument.
struct InstID {
    name: string,
    description: string,
    kind: reflect::Type,
    unit: string,
}

// setDelegate configures m to delegate all Meter functionality to Meters
// created by provider.
//
// All subsequent calls to the Meter methods will be passed to the delegate.
//
// It is guaranteed by the caller that this happens only once.
function (mutable m: &Meter).set_delegate_1(provider: metric::MeterProvider) {
    m.mtx.lock()
    defer m.mtx.unlock()
    let meter = provider.meter(m.name, m.opts...)
    m.delegate = meter
    for (_, inst) in m.instruments {
        inst.set_delegate_1(meter)
    }
    let mutable n: &list::Element = nil
    {
        let mutable e = m.registry.front()
        while e != nil {
            let r = assert_as<&Registration>(e.value)
            r.set_delegate_1(meter)
            n = e.next()
            m.registry.remove(e)
            e = n
        }
    }
    m.instruments = nil
    m.registry.init()
}

export function (mutable m: &Meter).int64_counter(name: string, options: [metric::Int64CounterOption]...) -> (metric::Int64Counter, Error) {
    m.mtx.lock()
    defer m.mtx.unlock()
    if m.delegate != nil {
        return m.delegate.int64_counter(name, options...)
    }
    let cfg = metric::new_int64_counter_config(options...)
    let id = InstID { name: name, kind: reflect::type_for<&SiCounter>(), description: cfg.description(), unit: cfg.unit() }
    {
        let (f, ok) = m.instruments[id]
        if ok {
            return (assert_as<metric::Int64Counter>(f), nil)
        }
    }
    let i = &SiCounter { name: name, opts: options }
    m.instruments[id] = i
    return (i, nil)
}

export function (mutable m: &Meter).int64_up_down_counter(name: string, options: [metric::Int64UpDownCounterOption]...) -> (metric::Int64UpDownCounter, Error) {
    m.mtx.lock()
    defer m.mtx.unlock()
    if m.delegate != nil {
        return m.delegate.int64_up_down_counter(name, options...)
    }
    let cfg = metric::new_int64_up_down_counter_config(options...)
    let id = InstID { name: name, kind: reflect::type_for<&SiUpDownCounter>(), description: cfg.description(), unit: cfg.unit() }
    {
        let (f, ok) = m.instruments[id]
        if ok {
            return (assert_as<metric::Int64UpDownCounter>(f), nil)
        }
    }
    let i = &SiUpDownCounter { name: name, opts: options }
    m.instruments[id] = i
    return (i, nil)
}

export function (mutable m: &Meter).int64_histogram(name: string, options: [metric::Int64HistogramOption]...) -> (metric::Int64Histogram, Error) {
    m.mtx.lock()
    defer m.mtx.unlock()
    if m.delegate != nil {
        return m.delegate.int64_histogram(name, options...)
    }
    let cfg = metric::new_int64_histogram_config(options...)
    let id = InstID { name: name, kind: reflect::type_for<&SiHistogram>(), description: cfg.description(), unit: cfg.unit() }
    {
        let (f, ok) = m.instruments[id]
        if ok {
            return (assert_as<metric::Int64Histogram>(f), nil)
        }
    }
    let i = &SiHistogram { name: name, opts: options }
    m.instruments[id] = i
    return (i, nil)
}

export function (mutable m: &Meter).int64_gauge(name: string, options: [metric::Int64GaugeOption]...) -> (metric::Int64Gauge, Error) {
    m.mtx.lock()
    defer m.mtx.unlock()
    if m.delegate != nil {
        return m.delegate.int64_gauge(name, options...)
    }
    let cfg = metric::new_int64_gauge_config(options...)
    let id = InstID { name: name, kind: reflect::type_for<&SiGauge>(), description: cfg.description(), unit: cfg.unit() }
    {
        let (f, ok) = m.instruments[id]
        if ok {
            return (assert_as<metric::Int64Gauge>(f), nil)
        }
    }
    let i = &SiGauge { name: name, opts: options }
    m.instruments[id] = i
    return (i, nil)
}

export function (mutable m: &Meter).int64_observable_counter(name: string, options: [metric::Int64ObservableCounterOption]...) -> (metric::Int64ObservableCounter, Error) {
    m.mtx.lock()
    defer m.mtx.unlock()
    if m.delegate != nil {
        return m.delegate.int64_observable_counter(name, options...)
    }
    let cfg = metric::new_int64_observable_counter_config(options...)
    let id = InstID { name: name, kind: reflect::type_for<&AiCounter>(), description: cfg.description(), unit: cfg.unit() }
    {
        let (f, ok) = m.instruments[id]
        if ok {
            return (assert_as<metric::Int64ObservableCounter>(f), nil)
        }
    }
    let i = &AiCounter { name: name, opts: options }
    m.instruments[id] = i
    return (i, nil)
}

export function (mutable m: &Meter).int64_observable_up_down_counter(name: string, options: [metric::Int64ObservableUpDownCounterOption]...) -> (metric::Int64ObservableUpDownCounter, Error) {
    m.mtx.lock()
    defer m.mtx.unlock()
    if m.delegate != nil {
        return m.delegate.int64_observable_up_down_counter(name, options...)
    }
    let cfg = metric::new_int64_observable_up_down_counter_config(options...)
    let id = InstID { name: name, kind: reflect::type_for<&AiUpDownCounter>(), description: cfg.description(), unit: cfg.unit() }
    {
        let (f, ok) = m.instruments[id]
        if ok {
            return (assert_as<metric::Int64ObservableUpDownCounter>(f), nil)
        }
    }
    let i = &AiUpDownCounter { name: name, opts: options }
    m.instruments[id] = i
    return (i, nil)
}

export function (mutable m: &Meter).int64_observable_gauge(name: string, options: [metric::Int64ObservableGaugeOption]...) -> (metric::Int64ObservableGauge, Error) {
    m.mtx.lock()
    defer m.mtx.unlock()
    if m.delegate != nil {
        return m.delegate.int64_observable_gauge(name, options...)
    }
    let cfg = metric::new_int64_observable_gauge_config(options...)
    let id = InstID { name: name, kind: reflect::type_for<&AiGauge>(), description: cfg.description(), unit: cfg.unit() }
    {
        let (f, ok) = m.instruments[id]
        if ok {
            return (assert_as<metric::Int64ObservableGauge>(f), nil)
        }
    }
    let i = &AiGauge { name: name, opts: options }
    m.instruments[id] = i
    return (i, nil)
}

export function (mutable m: &Meter).float64_counter(name: string, options: [metric::Float64CounterOption]...) -> (metric::Float64Counter, Error) {
    m.mtx.lock()
    defer m.mtx.unlock()
    if m.delegate != nil {
        return m.delegate.float64_counter(name, options...)
    }
    let cfg = metric::new_float64_counter_config(options...)
    let id = InstID { name: name, kind: reflect::type_for<&SfCounter>(), description: cfg.description(), unit: cfg.unit() }
    {
        let (f, ok) = m.instruments[id]
        if ok {
            return (assert_as<metric::Float64Counter>(f), nil)
        }
    }
    let i = &SfCounter { name: name, opts: options }
    m.instruments[id] = i
    return (i, nil)
}

export function (mutable m: &Meter).float64_up_down_counter(name: string, options: [metric::Float64UpDownCounterOption]...) -> (metric::Float64UpDownCounter, Error) {
    m.mtx.lock()
    defer m.mtx.unlock()
    if m.delegate != nil {
        return m.delegate.float64_up_down_counter(name, options...)
    }
    let cfg = metric::new_float64_up_down_counter_config(options...)
    let id = InstID { name: name, kind: reflect::type_for<&SfUpDownCounter>(), description: cfg.description(), unit: cfg.unit() }
    {
        let (f, ok) = m.instruments[id]
        if ok {
            return (assert_as<metric::Float64UpDownCounter>(f), nil)
        }
    }
    let i = &SfUpDownCounter { name: name, opts: options }
    m.instruments[id] = i
    return (i, nil)
}

export function (mutable m: &Meter).float64_histogram(name: string, options: [metric::Float64HistogramOption]...) -> (metric::Float64Histogram, Error) {
    m.mtx.lock()
    defer m.mtx.unlock()
    if m.delegate != nil {
        return m.delegate.float64_histogram(name, options...)
    }
    let cfg = metric::new_float64_histogram_config(options...)
    let id = InstID { name: name, kind: reflect::type_for<&SfHistogram>(), description: cfg.description(), unit: cfg.unit() }
    {
        let (f, ok) = m.instruments[id]
        if ok {
            return (assert_as<metric::Float64Histogram>(f), nil)
        }
    }
    let i = &SfHistogram { name: name, opts: options }
    m.instruments[id] = i
    return (i, nil)
}

export function (mutable m: &Meter).float64_gauge(name: string, options: [metric::Float64GaugeOption]...) -> (metric::Float64Gauge, Error) {
    m.mtx.lock()
    defer m.mtx.unlock()
    if m.delegate != nil {
        return m.delegate.float64_gauge(name, options...)
    }
    let cfg = metric::new_float64_gauge_config(options...)
    let id = InstID { name: name, kind: reflect::type_for<&SfGauge>(), description: cfg.description(), unit: cfg.unit() }
    {
        let (f, ok) = m.instruments[id]
        if ok {
            return (assert_as<metric::Float64Gauge>(f), nil)
        }
    }
    let i = &SfGauge { name: name, opts: options }
    m.instruments[id] = i
    return (i, nil)
}

export function (mutable m: &Meter).float64_observable_counter(name: string, options: [metric::Float64ObservableCounterOption]...) -> (metric::Float64ObservableCounter, Error) {
    m.mtx.lock()
    defer m.mtx.unlock()
    if m.delegate != nil {
        return m.delegate.float64_observable_counter(name, options...)
    }
    let cfg = metric::new_float64_observable_counter_config(options...)
    let id = InstID { name: name, kind: reflect::type_for<&AfCounter>(), description: cfg.description(), unit: cfg.unit() }
    {
        let (f, ok) = m.instruments[id]
        if ok {
            return (assert_as<metric::Float64ObservableCounter>(f), nil)
        }
    }
    let i = &AfCounter { name: name, opts: options }
    m.instruments[id] = i
    return (i, nil)
}

export function (mutable m: &Meter).float64_observable_up_down_counter(name: string, options: [metric::Float64ObservableUpDownCounterOption]...) -> (metric::Float64ObservableUpDownCounter, Error) {
    m.mtx.lock()
    defer m.mtx.unlock()
    if m.delegate != nil {
        return m.delegate.float64_observable_up_down_counter(name, options...)
    }
    let cfg = metric::new_float64_observable_up_down_counter_config(options...)
    let id = InstID { name: name, kind: reflect::type_for<&AfUpDownCounter>(), description: cfg.description(), unit: cfg.unit() }
    {
        let (f, ok) = m.instruments[id]
        if ok {
            return (assert_as<metric::Float64ObservableUpDownCounter>(f), nil)
        }
    }
    let i = &AfUpDownCounter { name: name, opts: options }
    m.instruments[id] = i
    return (i, nil)
}

export function (mutable m: &Meter).float64_observable_gauge(name: string, options: [metric::Float64ObservableGaugeOption]...) -> (metric::Float64ObservableGauge, Error) {
    m.mtx.lock()
    defer m.mtx.unlock()
    if m.delegate != nil {
        return m.delegate.float64_observable_gauge(name, options...)
    }
    let cfg = metric::new_float64_observable_gauge_config(options...)
    let id = InstID { name: name, kind: reflect::type_for<&AfGauge>(), description: cfg.description(), unit: cfg.unit() }
    {
        let (f, ok) = m.instruments[id]
        if ok {
            return (assert_as<metric::Float64ObservableGauge>(f), nil)
        }
    }
    let i = &AfGauge { name: name, opts: options }
    m.instruments[id] = i
    return (i, nil)
}

// RegisterCallback captures the function that will be called during Collect.
export function (m: &Meter).register_callback(f: metric::Callback, insts: [metric::Observable]...) -> (metric::Registration, Error) {
    m.mtx.lock()
    defer m.mtx.unlock()
    if m.delegate != nil {
        return m.delegate.register_callback(unwrap_callback(f), unwrap_instruments(insts)...)
    }
    let mutable reg = &Registration { instruments: insts, function: f }
    let e = m.registry.push_back(reg)
    reg.unreg = function() -> Error {
        m.mtx.lock()
        _ = m.registry.remove(e)
        m.mtx.unlock()
        return nil
    }
    return (reg, nil)
}

function unwrap_instruments(instruments: [metric::Observable]) -> [metric::Observable] {
    let mutable out = ([metric::Observable])::with_capacity(instruments.length())
    for inst in instruments {
        {
            let (in, ok) = try_as<Unwrapper>(inst)
            if ok {
                out = out.appending(in.unwrap())
            } else {
                out = out.appending(inst)
            }
        }
    }
    return out
}

struct Registration {
    export embedded::Registration,
    instruments: [metric::Observable],
    function: metric::Callback,
    unreg: () -> Error,
    unreg_mu: sync::Mutex,
}

struct UnwrapObs {
    export embedded::Observer,
    obs: metric::Observer,
}

// unwrapFloat64Observable returns an expected metric.Float64Observable after
// unwrapping the global object.
function unwrap_float64_observable(mutable inst: metric::Float64Observable) -> metric::Float64Observable {
    {
        let (unwrapped, ok) = try_as<Unwrapper>(inst)
        if ok {
            {
                let (float_obs, ok_1) = try_as<metric::Float64Observable>(unwrapped.unwrap())
                if ok_1 {
                    inst = float_obs
                }
            }
        }
    }
    return inst
}

// unwrapInt64Observable returns an expected metric.Int64Observable after
// unwrapping the global object.
function unwrap_int64_observable(mutable inst: metric::Int64Observable) -> metric::Int64Observable {
    {
        let (unwrapped, ok) = try_as<Unwrapper>(inst)
        if ok {
            {
                let (unint, ok_1) = try_as<metric::Int64Observable>(unwrapped.unwrap())
                if ok_1 {
                    inst = unint
                }
            }
        }
    }
    return inst
}

export function (uo: &UnwrapObs).observe_float64(inst: metric::Float64Observable, value: float, opts: [metric::ObserveOption]...) {
    uo.obs.observe_float64(unwrap_float64_observable(inst), value, opts...)
}

export function (uo: &UnwrapObs).observe_int64(inst: metric::Int64Observable, value: int64, opts: [metric::ObserveOption]...) {
    uo.obs.observe_int64(unwrap_int64_observable(inst), value, opts...)
}

function unwrap_callback(f: metric::Callback) -> metric::Callback {
    return function(ctx: context::Context, obs: metric::Observer) -> Error {
        return f(ctx, &UnwrapObs { obs: obs })
    }
}

function (mutable c: &Registration).set_delegate_1(m: metric::Meter) {
    c.unreg_mu.lock()
    defer c.unreg_mu.unlock()
    if c.unreg == nil {
        return
    }
    let (reg, err) = m.register_callback(unwrap_callback(c.function), unwrap_instruments(c.instruments)...)
    if err != nil {
        get_error_handler().handle(err)
        return
    }
    c.unreg = reg.unregister
}

export function (mutable c: &Registration).unregister() -> Error {
    c.unreg_mu.lock()
    defer c.unreg_mu.unlock()
    if c.unreg == nil {
        return nil
    }
    let mutable err: Error = nil
    (err, c.unreg) = (c.unreg(), nil)
    return err
}
