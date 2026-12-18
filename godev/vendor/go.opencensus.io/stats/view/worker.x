// Copyright 2017, OpenCensus Authors
//
// Licensed under the Apache License, Version 2.0 (the "License");
// you may not use this file except in compliance with the License.
// You may obtain a copy of the License at
//
//     http://www.apache.org/licenses/LICENSE-2.0
//
// Unless required by applicable law or agreed to in writing, software
// distributed under the License is distributed on an "AS IS" BASIS,
// WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
// See the License for the specific language governing permissions and
// limitations under the License.
//

module view

import fmt
import sync
import time
import "go.opencensus.io/resource"
import "go.opencensus.io/metric/metricdata"
import "go.opencensus.io/metric/metricproducer"
import "go.opencensus.io/stats"
import "go.opencensus.io/stats/internal"
import "go.opencensus.io/tag"

function init() {
    default_worker = assert_as<&Worker>(new_meter())
    concurrently { default_worker.start_1() }
    internal::default_recorder = record
    internal::measurement_recorder = record_measurement
}

struct MeasureRef {
    measure: string,
    views: {&ViewInternal: struct {}},
}

struct Worker {
    measures: {string: &MeasureRef},
    views: {string: &ViewInternal},
    view_start_times: {&ViewInternal: time::Time},
    timer: &time::Ticker,
    c: Channel<Command>,
    quit: Channel<boolean>,
    done: Channel<boolean>,
    mu: sync::RWMutex,
    r: &resource::Resource,
    exporters_mu: sync::RWMutex,
    exporters: {Exporter: struct {}},
}

// Meter defines an interface which allows a single process to maintain
// multiple sets of metrics exports (intended for the advanced case where a
// single process wants to report metrics about multiple objects, such as
// multiple databases or HTTP services).
//
// Note that this is an advanced use case, and the static functions in this
// module should cover the common use cases.
export interface Meter extends stats::Recorder {
    function find(name: string) -> &View
    function register(views: [&View]...) -> Error
    function unregister(views: [&View]...)
    function set_reporting_period(time::Duration)
    function register_exporter(Exporter)
    function unregister_exporter(Exporter)
    function set_resource(&resource::Resource)
    function start()
    function stop()
    function retrieve_data(view_name: string) -> ([&Row], Error)
}

let _: Meter = (nil as (&Worker))

let mutable default_worker: &Worker

let default_reporting_duration = 10 * time::SECOND

// Find returns a registered view associated with this name.
// If no registered view is found, nil is returned.
export function find(name: string) -> &View {
    return default_worker.find(name)
}

// Find returns a registered view associated with this name.
// If no registered view is found, nil is returned.
export function (mutable w: &Worker).find(name: string) -> &View {
    let req = &GetViewByNameReq { name: name, c: Channel<&GetViewByNameResp>::new() }
    w.c.send(req)
    let resp = req.c.receive()
    return resp.v
}

// Register begins collecting data for the given views.
// Once a view is registered, it reports data to the registered exporters.
export function register(views: [&View]...) -> Error {
    return default_worker.register(views...)
}

// Register begins collecting data for the given views.
// Once a view is registered, it reports data to the registered exporters.
export function (mutable w: &Worker).register(views: [&View]...) -> Error {
    let req = &RegisterViewReq { views: views, err: Channel<Error>::new() }
    w.c.send(req)
    return req.err.receive()
}

// Unregister the given views. Data will not longer be exported for these views
// after Unregister returns.
// It is not necessary to unregister from views you expect to collect for the
// duration of your program execution.
export function unregister(views: [&View]...) {
    default_worker.unregister(views...)
}

// Unregister the given views. Data will not longer be exported for these views
// after Unregister returns.
// It is not necessary to unregister from views you expect to collect for the
// duration of your program execution.
export function (mutable w: &Worker).unregister(views: [&View]...) {
    let mutable names = ([string])::with_length(views.length())
    for i in 0..<views.length() {
        names[i] = views[i].name
    }
    let req = &UnregisterFromViewReq { views: names, done: Channel<struct {}>::new() }
    w.c.send(req)
    req.done.receive()
}

// RetrieveData gets a snapshot of the data collected for the the view registered
// with the given name. It is intended for testing only.
export function retrieve_data(view_name: string) -> ([&Row], Error) {
    return default_worker.retrieve_data(view_name)
}

// RetrieveData gets a snapshot of the data collected for the the view registered
// with the given name. It is intended for testing only.
export function (mutable w: &Worker).retrieve_data(view_name: string) -> ([&Row], Error) {
    let req = &RetrieveDataReq { now: time::now(), v: view_name, c: Channel<&RetrieveDataResp>::new() }
    w.c.send(req)
    let resp = req.c.receive()
    return (resp.rows, resp.err)
}

function record(tags: &tag::Map, ms: any, attachments: {string: any}) {
    default_worker.record(tags, ms, attachments)
}

function record_measurement(tags: &tag::Map, ms: [stats::Measurement], attachments: {string: any}) {
    default_worker.record_measurement(tags, ms, attachments)
}

// Record records a set of measurements ms associated with the given tags and attachments.
export function (w: &Worker).record(tags: &tag::Map, ms: any, attachments: {string: any}) {
    w.record_measurement(tags, assert_as<[stats::Measurement]>(ms), attachments)
}

// recordMeasurement records a set of measurements ms associated with the given tags and attachments.
// This is the same as Record but without an interface{} type to avoid allocations
function (mutable w: &Worker).record_measurement(tags: &tag::Map, ms: [stats::Measurement], attachments: {string: any}) {
    let req = &RecordReq { tm: tags, ms: ms, attachments: attachments, t: time::now() }
    w.c.send(req)
}

// SetReportingPeriod sets the interval between reporting aggregated views in
// the program. If duration is less than or equal to zero, it enables the
// default behavior.
//
// Note: each exporter makes different promises about what the lowest supported
// duration is. For example, the Stackdriver exporter recommends a value no
// lower than 1 minute. Consult each exporter per your needs.
export function set_reporting_period(d: time::Duration) {
    default_worker.set_reporting_period(d)
}

// Stop stops the default worker.
export function stop() {
    default_worker.stop()
}

// SetReportingPeriod sets the interval between reporting aggregated views in
// the program. If duration is less than or equal to zero, it enables the
// default behavior.
//
// Note: each exporter makes different promises about what the lowest supported
// duration is. For example, the Stackdriver exporter recommends a value no
// lower than 1 minute. Consult each exporter per your needs.
export function (mutable w: &Worker).set_reporting_period(d: time::Duration) {
    let req = &SetReportingPeriodReq { d: d, c: Channel<boolean>::new() }
    w.c.send(req)
    req.c.receive()
}

// NewMeter constructs a Meter instance. You should only need to use this if
// you need to separate out Measurement recordings and View aggregations within
// a single process.
export function new_meter() -> Meter {
    return &Worker { measures: ({string: &MeasureRef})::new(), views: ({string: &ViewInternal})::new(), view_start_times: ({&ViewInternal: time::Time})::new(), timer: time::new_ticker(default_reporting_duration), c: Channel<Command>::new(1024), quit: Channel<boolean>::new(), done: Channel<boolean>::new(), exporters: ({Exporter: struct {}})::new() }
}

// SetResource associates all data collected by this Meter with the specified
// resource. This resource is reported when using metricexport.ReadAndExport;
// it is not provided when used with ExportView/RegisterExporter, because that
// interface does not provide a means for reporting the Resource.
export function (mutable w: &Worker).set_resource(r: &resource::Resource) {
    w.r = r
}

export function (w: &Worker).start() {
    concurrently { w.start_1() }
}

function (w: &Worker).start_1() {
    let prod_mgr = metricproducer::global_manager()
    prod_mgr.add_producer(w)
    loop {
        wait race {
            let cmd = w.c.receive() => {
                cmd.handle_command(w)
            }
            w.timer.c.receive() => {
                w.report_usage()
            }
            w.quit.receive() => {
                w.timer.stop()
                close(w.c)
                close(w.done)
                return
            }
        }
    }
}

export function (w: &Worker).stop() {
    let prod_mgr = metricproducer::global_manager()
    prod_mgr.delete_producer(w)
    wait race {
        w.quit.receive() => {
        }
        _ => {
            close(w.quit)
        }
    }
    w.done.receive()
}

function (mutable w: &Worker).get_measure_ref(name: string) -> &MeasureRef {
    {
        let (mr, ok) = w.measures[name]
        if ok {
            return mr
        }
    }
    let mr_1 = &MeasureRef { measure: name, views: ({&ViewInternal: struct {}})::new() }
    w.measures[name] = mr_1
    return mr_1
}

function (mutable w: &Worker).try_register_view(v: &View) -> (&ViewInternal, Error) {
    w.mu.lock()
    defer w.mu.unlock()
    let (vi, err) = new_view_internal(v)
    if err != nil {
        return (nil, err)
    }
    {
        let (x, ok) = w.views[vi.view.name]
        if ok {
            if not x.view.same(vi.view) {
                return (nil, fmt::errorf("cannot register view %q; a different view with the same name is already registered", v.name))
            }
            return (x, nil)
        }
    }
    w.views[vi.view.name] = vi
    w.view_start_times[vi] = time::now()
    let mutable ref = w.get_measure_ref(vi.view.measure.name())
    ref.views[vi] = struct {} {}
    return (vi, nil)
}

function (w: &Worker).unregister_view(v: &ViewInternal) {
    w.mu.lock()
    defer w.mu.unlock()
    w.views.remove(v.view.name)
    w.view_start_times.remove(v)
    {
        let measure = w.measures[v.view.measure.name()]
        if measure != nil {
            measure.views.remove(v)
        }
    }
}

function (w: &Worker).report_view(v: &ViewInternal) {
    if not v.is_subscribed() {
        return
    }
    let rows = v.collected_rows()
    let view_data = &Data { view: v.view, start: w.view_start_times[v], end: time::now(), rows: rows }
    w.exporters_mu.lock()
    defer w.exporters_mu.unlock()
    for (e, _) in w.exporters {
        e.export_view(view_data)
    }
}

function (w: &Worker).report_usage() {
    w.mu.lock()
    defer w.mu.unlock()
    for (_, v) in w.views {
        w.report_view(v)
    }
}

function (w: &Worker).to_metric(v: &ViewInternal, now: time::Time) -> &metricdata::Metric {
    if not v.is_subscribed() {
        return nil
    }
    return view_to_metric(v, w.r, now)
}

// Read reads all view data and returns them as metrics.
// It is typically invoked by metric reader to export stats in metric format.
export function (w: &Worker).read() -> [&metricdata::Metric] {
    w.mu.lock()
    defer w.mu.unlock()
    let now = time::now()
    let mutable metrics = ([&metricdata::Metric])::with_capacity(w.views.length())
    for (_, v) in w.views {
        let metric = w.to_metric(v, now)
        if metric != nil {
            metrics = metrics.appending(metric)
        }
    }
    return metrics
}

export function (mutable w: &Worker).register_exporter(e: Exporter) {
    w.exporters_mu.lock()
    defer w.exporters_mu.unlock()
    w.exporters[e] = struct {} {}
}

export function (w: &Worker).unregister_exporter(e: Exporter) {
    w.exporters_mu.lock()
    defer w.exporters_mu.unlock()
    w.exporters.remove(e)
}
