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

module ocgrpc

import context
import "go.opencensus.io/trace"
import "google.golang.org/grpc/stats"

// ClientHandler implements a gRPC stats.Handler for recording OpenCensus stats and
// traces. Use with gRPC clients only.
export struct ClientHandler {
    export start_options: trace::StartOptions `json:"StartOptions" xml:"StartOptions,xdefault"`,
}

// HandleConn exists to satisfy gRPC stats.Handler.
export function (c: &ClientHandler).handle_conn(ctx: context::Context, cs: stats::ConnStats) {
}

// TagConn exists to satisfy gRPC stats.Handler.
export function (c: &ClientHandler).tag_conn(ctx: context::Context, cti: &stats::ConnTagInfo) -> context::Context {
    return ctx
}

// HandleRPC implements per-RPC tracing and stats instrumentation.
export function (c: &ClientHandler).handle_rpc(ctx: context::Context, rs: stats::RPCStats) {
    trace_handle_rpc(ctx, rs)
    stats_handle_rpc(ctx, rs)
}

// TagRPC implements per-RPC context management.
export function (c: &ClientHandler).tag_rpc(mutable ctx: context::Context, rti: &stats::RPCTagInfo) -> context::Context {
    ctx = c.trace_tag_rpc(ctx, rti)
    ctx = c.stats_tag_rpc(ctx, rti)
    return ctx
}
