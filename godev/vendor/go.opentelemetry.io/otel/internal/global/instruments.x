// Copyright The OpenTelemetry Authors
// SPDX-License-Identifier: Apache-2.0

module global

import context
import sync.atomic
import "go.opentelemetry.io/otel/metric"
import "go.opentelemetry.io/otel/metric/embedded"

// unwrapper unwraps to return the underlying instrument implementation.
interface Unwrapper {
    private function unwrap() -> metric::Observable
}

struct AfCounter {
    export embedded::Float64ObservableCounter,
    export metric::Float64Observable,
    name: string,
    opts: [metric::Float64ObservableCounterOption],
    delegate: atomic::Value,
}

let _: Unwrapper = (nil as (&AfCounter))
let _: metric::Float64ObservableCounter = (nil as (&AfCounter))

function (i: &AfCounter).set_delegate_1(m: metric::Meter) {
    let (ctr, err) = m.float64_observable_counter(i.name, i.opts...)
    if err != nil {
        get_error_handler().handle(err)
        return
    }
    i.delegate.store(ctr)
}

function (i: &AfCounter).unwrap() -> metric::Observable {
    {
        let ctr = i.delegate.load()
        if ctr != nil {
            return assert_as<metric::Float64ObservableCounter>(ctr)
        }
    }
    return nil
}

struct AfUpDownCounter {
    export embedded::Float64ObservableUpDownCounter,
    export metric::Float64Observable,
    name: string,
    opts: [metric::Float64ObservableUpDownCounterOption],
    delegate: atomic::Value,
}

let _: Unwrapper = (nil as (&AfUpDownCounter))
let _: metric::Float64ObservableUpDownCounter = (nil as (&AfUpDownCounter))

function (i: &AfUpDownCounter).set_delegate_1(m: metric::Meter) {
    let (ctr, err) = m.float64_observable_up_down_counter(i.name, i.opts...)
    if err != nil {
        get_error_handler().handle(err)
        return
    }
    i.delegate.store(ctr)
}

function (i: &AfUpDownCounter).unwrap() -> metric::Observable {
    {
        let ctr = i.delegate.load()
        if ctr != nil {
            return assert_as<metric::Float64ObservableUpDownCounter>(ctr)
        }
    }
    return nil
}

struct AfGauge {
    export embedded::Float64ObservableGauge,
    export metric::Float64Observable,
    name: string,
    opts: [metric::Float64ObservableGaugeOption],
    delegate: atomic::Value,
}

let _: Unwrapper = (nil as (&AfGauge))
let _: metric::Float64ObservableGauge = (nil as (&AfGauge))

function (i: &AfGauge).set_delegate_1(m: metric::Meter) {
    let (ctr, err) = m.float64_observable_gauge(i.name, i.opts...)
    if err != nil {
        get_error_handler().handle(err)
        return
    }
    i.delegate.store(ctr)
}

function (i: &AfGauge).unwrap() -> metric::Observable {
    {
        let ctr = i.delegate.load()
        if ctr != nil {
            return assert_as<metric::Float64ObservableGauge>(ctr)
        }
    }
    return nil
}

struct AiCounter {
    export embedded::Int64ObservableCounter,
    export metric::Int64Observable,
    name: string,
    opts: [metric::Int64ObservableCounterOption],
    delegate: atomic::Value,
}

let _: Unwrapper = (nil as (&AiCounter))
let _: metric::Int64ObservableCounter = (nil as (&AiCounter))

function (i: &AiCounter).set_delegate_1(m: metric::Meter) {
    let (ctr, err) = m.int64_observable_counter(i.name, i.opts...)
    if err != nil {
        get_error_handler().handle(err)
        return
    }
    i.delegate.store(ctr)
}

function (i: &AiCounter).unwrap() -> metric::Observable {
    {
        let ctr = i.delegate.load()
        if ctr != nil {
            return assert_as<metric::Int64ObservableCounter>(ctr)
        }
    }
    return nil
}

struct AiUpDownCounter {
    export embedded::Int64ObservableUpDownCounter,
    export metric::Int64Observable,
    name: string,
    opts: [metric::Int64ObservableUpDownCounterOption],
    delegate: atomic::Value,
}

let _: Unwrapper = (nil as (&AiUpDownCounter))
let _: metric::Int64ObservableUpDownCounter = (nil as (&AiUpDownCounter))

function (i: &AiUpDownCounter).set_delegate_1(m: metric::Meter) {
    let (ctr, err) = m.int64_observable_up_down_counter(i.name, i.opts...)
    if err != nil {
        get_error_handler().handle(err)
        return
    }
    i.delegate.store(ctr)
}

function (i: &AiUpDownCounter).unwrap() -> metric::Observable {
    {
        let ctr = i.delegate.load()
        if ctr != nil {
            return assert_as<metric::Int64ObservableUpDownCounter>(ctr)
        }
    }
    return nil
}

struct AiGauge {
    export embedded::Int64ObservableGauge,
    export metric::Int64Observable,
    name: string,
    opts: [metric::Int64ObservableGaugeOption],
    delegate: atomic::Value,
}

let _: Unwrapper = (nil as (&AiGauge))
let _: metric::Int64ObservableGauge = (nil as (&AiGauge))

function (i: &AiGauge).set_delegate_1(m: metric::Meter) {
    let (ctr, err) = m.int64_observable_gauge(i.name, i.opts...)
    if err != nil {
        get_error_handler().handle(err)
        return
    }
    i.delegate.store(ctr)
}

function (i: &AiGauge).unwrap() -> metric::Observable {
    {
        let ctr = i.delegate.load()
        if ctr != nil {
            return assert_as<metric::Int64ObservableGauge>(ctr)
        }
    }
    return nil
}

// Sync Instruments.
struct SfCounter {
    export embedded::Float64Counter,
    name: string,
    opts: [metric::Float64CounterOption],
    delegate: atomic::Value,
}

let _: metric::Float64Counter = (nil as (&SfCounter))

function (i: &SfCounter).set_delegate_1(m: metric::Meter) {
    let (ctr, err) = m.float64_counter(i.name, i.opts...)
    if err != nil {
        get_error_handler().handle(err)
        return
    }
    i.delegate.store(ctr)
}

export function (i: &SfCounter).add(ctx: context::Context, incr: float, opts: [metric::AddOption]...) {
    {
        let ctr = i.delegate.load()
        if ctr != nil {
            assert_as<metric::Float64Counter>(ctr).add(ctx, incr, opts...)
        }
    }
}

export function (i: &SfCounter).enabled(ctx: context::Context) -> boolean {
    {
        let ctr = i.delegate.load()
        if ctr != nil {
            return assert_as<metric::Float64Counter>(ctr).enabled(ctx)
        }
    }
    return false
}

struct SfUpDownCounter {
    export embedded::Float64UpDownCounter,
    name: string,
    opts: [metric::Float64UpDownCounterOption],
    delegate: atomic::Value,
}

let _: metric::Float64UpDownCounter = (nil as (&SfUpDownCounter))

function (i: &SfUpDownCounter).set_delegate_1(m: metric::Meter) {
    let (ctr, err) = m.float64_up_down_counter(i.name, i.opts...)
    if err != nil {
        get_error_handler().handle(err)
        return
    }
    i.delegate.store(ctr)
}

export function (i: &SfUpDownCounter).add(ctx: context::Context, incr: float, opts: [metric::AddOption]...) {
    {
        let ctr = i.delegate.load()
        if ctr != nil {
            assert_as<metric::Float64UpDownCounter>(ctr).add(ctx, incr, opts...)
        }
    }
}

export function (i: &SfUpDownCounter).enabled(ctx: context::Context) -> boolean {
    {
        let ctr = i.delegate.load()
        if ctr != nil {
            return assert_as<metric::Float64UpDownCounter>(ctr).enabled(ctx)
        }
    }
    return false
}

struct SfHistogram {
    export embedded::Float64Histogram,
    name: string,
    opts: [metric::Float64HistogramOption],
    delegate: atomic::Value,
}

let _: metric::Float64Histogram = (nil as (&SfHistogram))

function (i: &SfHistogram).set_delegate_1(m: metric::Meter) {
    let (ctr, err) = m.float64_histogram(i.name, i.opts...)
    if err != nil {
        get_error_handler().handle(err)
        return
    }
    i.delegate.store(ctr)
}

export function (i: &SfHistogram).record(ctx: context::Context, x: float, opts: [metric::RecordOption]...) {
    {
        let ctr = i.delegate.load()
        if ctr != nil {
            assert_as<metric::Float64Histogram>(ctr).record(ctx, x, opts...)
        }
    }
}

export function (i: &SfHistogram).enabled(ctx: context::Context) -> boolean {
    {
        let ctr = i.delegate.load()
        if ctr != nil {
            return assert_as<metric::Float64Histogram>(ctr).enabled(ctx)
        }
    }
    return false
}

struct SfGauge {
    export embedded::Float64Gauge,
    name: string,
    opts: [metric::Float64GaugeOption],
    delegate: atomic::Value,
}

let _: metric::Float64Gauge = (nil as (&SfGauge))

function (i: &SfGauge).set_delegate_1(m: metric::Meter) {
    let (ctr, err) = m.float64_gauge(i.name, i.opts...)
    if err != nil {
        get_error_handler().handle(err)
        return
    }
    i.delegate.store(ctr)
}

export function (i: &SfGauge).record(ctx: context::Context, x: float, opts: [metric::RecordOption]...) {
    {
        let ctr = i.delegate.load()
        if ctr != nil {
            assert_as<metric::Float64Gauge>(ctr).record(ctx, x, opts...)
        }
    }
}

export function (i: &SfGauge).enabled(ctx: context::Context) -> boolean {
    {
        let ctr = i.delegate.load()
        if ctr != nil {
            return assert_as<metric::Float64Gauge>(ctr).enabled(ctx)
        }
    }
    return false
}

struct SiCounter {
    export embedded::Int64Counter,
    name: string,
    opts: [metric::Int64CounterOption],
    delegate: atomic::Value,
}

let _: metric::Int64Counter = (nil as (&SiCounter))

function (i: &SiCounter).set_delegate_1(m: metric::Meter) {
    let (ctr, err) = m.int64_counter(i.name, i.opts...)
    if err != nil {
        get_error_handler().handle(err)
        return
    }
    i.delegate.store(ctr)
}

export function (i: &SiCounter).add(ctx: context::Context, x: int64, opts: [metric::AddOption]...) {
    {
        let ctr = i.delegate.load()
        if ctr != nil {
            assert_as<metric::Int64Counter>(ctr).add(ctx, x, opts...)
        }
    }
}

export function (i: &SiCounter).enabled(ctx: context::Context) -> boolean {
    {
        let ctr = i.delegate.load()
        if ctr != nil {
            return assert_as<metric::Int64Counter>(ctr).enabled(ctx)
        }
    }
    return false
}

struct SiUpDownCounter {
    export embedded::Int64UpDownCounter,
    name: string,
    opts: [metric::Int64UpDownCounterOption],
    delegate: atomic::Value,
}

let _: metric::Int64UpDownCounter = (nil as (&SiUpDownCounter))

function (i: &SiUpDownCounter).set_delegate_1(m: metric::Meter) {
    let (ctr, err) = m.int64_up_down_counter(i.name, i.opts...)
    if err != nil {
        get_error_handler().handle(err)
        return
    }
    i.delegate.store(ctr)
}

export function (i: &SiUpDownCounter).add(ctx: context::Context, x: int64, opts: [metric::AddOption]...) {
    {
        let ctr = i.delegate.load()
        if ctr != nil {
            assert_as<metric::Int64UpDownCounter>(ctr).add(ctx, x, opts...)
        }
    }
}

export function (i: &SiUpDownCounter).enabled(ctx: context::Context) -> boolean {
    {
        let ctr = i.delegate.load()
        if ctr != nil {
            return assert_as<metric::Int64UpDownCounter>(ctr).enabled(ctx)
        }
    }
    return false
}

struct SiHistogram {
    export embedded::Int64Histogram,
    name: string,
    opts: [metric::Int64HistogramOption],
    delegate: atomic::Value,
}

let _: metric::Int64Histogram = (nil as (&SiHistogram))

function (i: &SiHistogram).set_delegate_1(m: metric::Meter) {
    let (ctr, err) = m.int64_histogram(i.name, i.opts...)
    if err != nil {
        get_error_handler().handle(err)
        return
    }
    i.delegate.store(ctr)
}

export function (i: &SiHistogram).record(ctx: context::Context, x: int64, opts: [metric::RecordOption]...) {
    {
        let ctr = i.delegate.load()
        if ctr != nil {
            assert_as<metric::Int64Histogram>(ctr).record(ctx, x, opts...)
        }
    }
}

export function (i: &SiHistogram).enabled(ctx: context::Context) -> boolean {
    {
        let ctr = i.delegate.load()
        if ctr != nil {
            return assert_as<metric::Int64Histogram>(ctr).enabled(ctx)
        }
    }
    return false
}

struct SiGauge {
    export embedded::Int64Gauge,
    name: string,
    opts: [metric::Int64GaugeOption],
    delegate: atomic::Value,
}

let _: metric::Int64Gauge = (nil as (&SiGauge))

function (i: &SiGauge).set_delegate_1(m: metric::Meter) {
    let (ctr, err) = m.int64_gauge(i.name, i.opts...)
    if err != nil {
        get_error_handler().handle(err)
        return
    }
    i.delegate.store(ctr)
}

export function (i: &SiGauge).record(ctx: context::Context, x: int64, opts: [metric::RecordOption]...) {
    {
        let ctr = i.delegate.load()
        if ctr != nil {
            assert_as<metric::Int64Gauge>(ctr).record(ctx, x, opts...)
        }
    }
}

export function (i: &SiGauge).enabled(ctx: context::Context) -> boolean {
    {
        let ctr = i.delegate.load()
        if ctr != nil {
            return assert_as<metric::Int64Gauge>(ctr).enabled(ctx)
        }
    }
    return false
}
