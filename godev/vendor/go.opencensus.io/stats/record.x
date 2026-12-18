// Copyright 2018, OpenCensus Authors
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

module stats

import context
import "go.opencensus.io/metric/metricdata"
import "go.opencensus.io/stats/internal"
import "go.opencensus.io/tag"

function init() {
    internal::subscription_reporter = function(measure: string) {
        mu.lock()
        measures[measure].subscribe()
        mu.unlock()
    }
}

// Recorder provides an interface for exporting measurement information from
// the static Record method by using the WithRecorder option.
export interface Recorder {
    function record(&tag::Map, any, {string: any})
}

struct RecordOptions {
    attachments: metricdata::Attachments,
    mutators: [tag::Mutator],
    measurements: [Measurement],
    recorder: Recorder,
}

// WithAttachments applies provided exemplar attachments.
export function with_attachments(attachments: metricdata::Attachments) -> Options {
    return function(mutable ro: &RecordOptions) {
        ro.attachments = attachments
    }
}

// WithTags applies provided tag mutators.
export function with_tags(mutators: [tag::Mutator]...) -> Options {
    return function(mutable ro: &RecordOptions) {
        ro.mutators = mutators
    }
}

// WithMeasurements applies provided measurements.
export function with_measurements(measurements: [Measurement]...) -> Options {
    return function(mutable ro: &RecordOptions) {
        ro.measurements = measurements
    }
}

// WithRecorder records the measurements to the specified `Recorder`, rather
// than to the global metrics recorder.
export function with_recorder(meter: Recorder) -> Options {
    return function(mutable ro: &RecordOptions) {
        ro.recorder = meter
    }
}

// Options apply changes to recordOptions.
export type Options = (&RecordOptions) -> unit

function create_record_option(ros: [Options]...) -> &RecordOptions {
    let o = &RecordOptions {}
    for ro in ros {
        ro(o)
    }
    return o
}

alias MeasurementRecorder = (tags: &tag::Map, measurement: [Measurement], attachments: {string: any}) -> unit

// Record records one or multiple measurements with the same context at once.
// If there are any tags in the context, measurements will be tagged with them.
export function record(ctx: context::Context, ms: [Measurement]...) {
    if ms.length() == 0 {
        return
    }
    let recorder = assert_as<MeasurementRecorder>(internal::measurement_recorder)
    let mutable record_1 = false
    for m in ms {
        if m.desc.subscribed() {
            record_1 = true
            break
        }
    }
    if not record_1 {
        return
    }
    recorder(tag::from_context(ctx), ms, nil)
    return
}

// RecordWithTags records one or multiple measurements at once.
//
// Measurements will be tagged with the tags in the context mutated by the mutators.
// RecordWithTags is useful if you want to record with tag mutations but don't want
// to propagate the mutations in the context.
export function record_with_tags(ctx: context::Context, mutators: [tag::Mutator], ms: [Measurement]...) -> Error {
    return record_with_options(ctx, with_tags(mutators...), with_measurements(ms...))
}

// RecordWithOptions records measurements from the given options (if any) against context
// and tags and attachments in the options (if any).
// If there are any tags in the context, measurements will be tagged with them.
export function record_with_options(mutable ctx: context::Context, ros: [Options]...) -> Error {
    let o = create_record_option(ros...)
    if o.measurements.length() == 0 {
        return nil
    }
    let mutable recorder = internal::default_recorder
    if o.recorder != nil {
        recorder = o.recorder.record
    }
    if recorder == nil {
        return nil
    }
    let mutable record_1 = false
    for m in o.measurements {
        if m.desc.subscribed() {
            record_1 = true
            break
        }
    }
    if not record_1 {
        return nil
    }
    if o.mutators.length() > 0 {
        let mutable err: Error = nil
        {
            (ctx, err) = tag::new(ctx, o.mutators...)
            if err != nil {
                return err
            }
        }
    }
    recorder(tag::from_context(ctx), o.measurements, o.attachments)
    return nil
}
