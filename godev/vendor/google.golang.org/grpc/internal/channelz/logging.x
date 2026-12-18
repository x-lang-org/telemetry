/*
 *
 * Copyright 2020 gRPC authors.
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

module channelz

import fmt
import "google.golang.org/grpc/grpclog"

let logger = grpclog::component("channelz")

// Info logs and adds a trace event if channelz is on.
export function info(l: grpclog::DepthLoggerV2, e: Entity, args: [any]...) {
    add_trace_event(l, e, 1, &TraceEvent { desc: fmt::sprint(args...), severity: CT_INFO })
}

// Infof logs and adds a trace event if channelz is on.
export function infof(l: grpclog::DepthLoggerV2, e: Entity, format: string, args: [any]...) {
    add_trace_event(l, e, 1, &TraceEvent { desc: fmt::sprintf(format, args...), severity: CT_INFO })
}

// Warning logs and adds a trace event if channelz is on.
export function warning(l: grpclog::DepthLoggerV2, e: Entity, args: [any]...) {
    add_trace_event(l, e, 1, &TraceEvent { desc: fmt::sprint(args...), severity: CT_WARNING })
}

// Warningf logs and adds a trace event if channelz is on.
export function warningf(l: grpclog::DepthLoggerV2, e: Entity, format: string, args: [any]...) {
    add_trace_event(l, e, 1, &TraceEvent { desc: fmt::sprintf(format, args...), severity: CT_WARNING })
}

// Error logs and adds a trace event if channelz is on.
export function error_val(l: grpclog::DepthLoggerV2, e: Entity, args: [any]...) {
    add_trace_event(l, e, 1, &TraceEvent { desc: fmt::sprint(args...), severity: CT_ERROR })
}

// Errorf logs and adds a trace event if channelz is on.
export function errorf(l: grpclog::DepthLoggerV2, e: Entity, format: string, args: [any]...) {
    add_trace_event(l, e, 1, &TraceEvent { desc: fmt::sprintf(format, args...), severity: CT_ERROR })
}
