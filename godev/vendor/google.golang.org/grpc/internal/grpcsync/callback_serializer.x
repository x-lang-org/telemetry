/*
 *
 * Copyright 2022 gRPC authors.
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

module grpcsync

import context
import errors
import "google.golang.org/grpc/internal/buffer"

// ErrSerializerClosed is returned by ScheduleAndWait if the CallbackSerializer
// was closed before the callback could be scheduled.
export let err_serializer_closed = errors::new("callback serializer is closed")

// CallbackSerializer provides a mechanism to schedule callbacks in a
// synchronized manner. It provides a FIFO guarantee on the order of execution
// of scheduled callbacks. New callbacks can be scheduled by invoking the
// Schedule() method.
//
// This type is safe for concurrent access.
export struct CallbackSerializer {
    done_field: Channel<struct {}>,
    callbacks: &buffer::Unbounded<(context::Context) -> unit>,
}

// NewCallbackSerializer returns a new CallbackSerializer instance. The provided
// context will be passed to the scheduled callbacks. Users should cancel the
// provided context to shutdown the CallbackSerializer. It is guaranteed that no
// callbacks will be added once this context is canceled, and any pending un-run
// callbacks will be executed before the serializer is shut down.
export function new_callback_serializer(ctx: context::Context) -> &CallbackSerializer {
    let cs = &CallbackSerializer { done_field: Channel<struct {}>::new(), callbacks: buffer::new_unbounded<(context::Context) -> unit>() }
    concurrently { cs.run(ctx) }
    return cs
}

// TrySchedule tries to schedule the provided callback function f to be
// executed in the order it was added. This is a best-effort operation. If the
// context passed to NewCallbackSerializer was canceled before this method is
// called, the callback will not be scheduled.
//
// Callbacks are expected to honor the context when performing any blocking
// operations, and should return early when the context is canceled.
export function (cs: &CallbackSerializer).try_schedule(f: (ctx: context::Context) -> unit) {
    cs.callbacks.put(f)
}

// ScheduleOr schedules the provided callback function f to be executed in the
// order it was added. If the context passed to NewCallbackSerializer has been
// canceled before this method is called, the onFailure callback will be
// executed inline instead.
//
// Callbacks are expected to honor the context when performing any blocking
// operations, and should return early when the context is canceled.
export function (cs: &CallbackSerializer).schedule_or(f: (ctx: context::Context) -> unit, on_failure: () -> unit) {
    if cs.callbacks.put(f) != nil {
        on_failure()
    }
}

// ScheduleAndWait schedules the provided callback function f to be executed in
// the order it was added and blocks until f has run. If the context passed to
// NewCallbackSerializer was canceled before this method is called, f is not run
// and ScheduleAndWait returns ErrSerializerClosed.
//
// Callbacks are expected to honor the context when performing any blocking
// operations, and should return early when the context is canceled.
export function (cs: &CallbackSerializer).schedule_and_wait(f: (ctx: context::Context) -> unit) -> Error {
    let done = Channel<struct {}>::new()
    let mutable err: Error = nil
    cs.schedule_or(function(ctx: context::Context) {
        f(ctx)
        close(done)
    }, function() {
        err = err_serializer_closed
        close(done)
    })
    done.receive()
    return err
}

function (cs: &CallbackSerializer).run(ctx: context::Context) {
    defer close(cs.done_field)
    context::after_func(ctx, cs.callbacks.close)
    for cb in cs.callbacks.get() {
        cs.callbacks.load()
        cb(ctx)
    }
}

// Done returns a channel that is closed after the context passed to
// NewCallbackSerializer is canceled and all callbacks have been executed.
export function (cs: &CallbackSerializer).done() -> Channel<struct {}> {
    return cs.done_field
}
