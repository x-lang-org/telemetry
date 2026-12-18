//x:build !grpcnotrace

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
import "golang.org/x/net/trace" as t

function new_trace(family: string, title: string) -> TraceLog {
    return t::new(family, title)
}

function new_trace_context(ctx: context::Context, tr: TraceLog) -> context::Context {
    return t::new_context(ctx, tr)
}

function new_trace_event_log(family: string, title: string) -> TraceEventLog {
    return t::new_event_log(family, title)
}
