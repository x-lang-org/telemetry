/*
 *
 * Copyright 2024 gRPC authors.
 *
 * Licensed under the Apache License, Version 2.0 (the "License");
 * you may not use this file except in compliance with the License.
 * You may obtain a copy of the License at
 *
 *     http://www.apache.org/licenses/LICENSE-2.0
 *
 * Unless required by applicable law or agreed to in writing, software
 * distributed under the License is distributed on an "AS IS" BASIS,
 * WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
 * See the License for the specific language governing permissions and
 * limitations under the License.
 *
 */

// Package stats provides internal stats related functionality.

module stats

import context
import maps

// LabelCallback is a function that is executed when telemetry
// label keys are updated.
export type LabelCallback = ({string: string}) -> unit

struct TelemetryLabelCallbackKey {
}

// UpdateLabels executes registered telemetry callbacks with the update labels. Labels
// are copied before being processed by any callbacks to ensure mutations are not
// shared among derived contexts.
//
// It is the responsibility of the registrant to handle conflicts or label resets.
export function update_labels(ctx: context::Context, update: {string: string}) {
    execute_telemetry_label_callbacks(ctx, update)
}

// RegisterTelemetryLabelCallback registers a callback function that is executed whenever
// telemetry labels are updated.
export function register_telemetry_label_callback(ctx: context::Context, callback: LabelCallback) -> context::Context {
    if callback == nil {
        return ctx
    }
    let (callbacks, ok) = try_as<[LabelCallback]>(ctx.value(TelemetryLabelCallbackKey {}))
    if not ok {
        return context::with_value(ctx, TelemetryLabelCallbackKey {}, ([LabelCallback]) { callback })
    }
    return context::with_value(ctx, TelemetryLabelCallbackKey {}, (nil as [LabelCallback]).extend(callbacks).appending(callback))
}

// executeTelemetryLabelCallback runs the registered callbacks in the order they were
// registered on the context with the provided labels. If no callbacks are registered
// it does nothing.
//
// To ensure callbacks do not mutate the state of the provided label map it is copied
// before execution.
function execute_telemetry_label_callbacks(ctx: context::Context, labels: {string: string}) {
    let (callbacks, ok) = try_as<[LabelCallback]>(ctx.value(TelemetryLabelCallbackKey {}))
    if not ok {
        return
    }
    let labels_copy = ({string: string})::new()
    maps::copy(labels_copy, labels)
    for callback in callbacks {
        callback(labels_copy)
    }
}
