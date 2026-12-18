//x:build grpcnotrace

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

module grpc

import context
import fmt

struct Notrace {
}

export function (self_recv: Notrace).lazy_log(x: fmt::Stringer, sensitive: boolean) {
}

export function (self_recv: Notrace).lazy_printf(format: string, a: [any]...) {
}

export function (self_recv: Notrace).set_error() {
}

export function (self_recv: Notrace).set_recycler(f: (any) -> unit) {
}

export function (self_recv: Notrace).set_trace_info(trace_id: uint64, span_id: uint64) {
}

export function (self_recv: Notrace).set_max_events(m: integer) {
}

export function (self_recv: Notrace).finish() {
}

function new_trace(family: string, title: string) -> TraceLog {
    return Notrace {}
}

function new_trace_context(ctx: context::Context, tr: TraceLog) -> context::Context {
    return ctx
}

function new_trace_event_log(family: string, title: string) -> TraceEventLog {
    return nil
}
