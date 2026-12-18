/*
 *
 * Copyright 2025 gRPC authors.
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

module stats

import context
import "google.golang.org/grpc/stats"

struct CombinedHandler {
    handlers: [stats::Handler],
}

// NewCombinedHandler combines multiple stats.Handlers into a single handler.
//
// It returns nil if no handlers are provided. If only one handler is
// provided, it is returned directly without wrapping.
export function new_combined_handler(handlers: [stats::Handler]...) -> stats::Handler {
    when handlers.length() is {
        0 => {
            return nil
        }
        1 => {
            return handlers[0]
        }
        _ => {
            return &CombinedHandler { handlers: handlers }
        }
    }
}

export function (ch: &CombinedHandler).tag_rpc(mutable ctx: context::Context, info: &stats::RPCTagInfo) -> context::Context {
    for h in ch.handlers {
        ctx = h.tag_rpc(ctx, info)
    }
    return ctx
}

export function (ch: &CombinedHandler).handle_rpc(ctx: context::Context, stats_1: stats::RPCStats) {
    for h in ch.handlers {
        h.handle_rpc(ctx, stats_1)
    }
}

export function (ch: &CombinedHandler).tag_conn(mutable ctx: context::Context, info: &stats::ConnTagInfo) -> context::Context {
    for h in ch.handlers {
        ctx = h.tag_conn(ctx, info)
    }
    return ctx
}

export function (ch: &CombinedHandler).handle_conn(ctx: context::Context, stats_1: stats::ConnStats) {
    for h in ch.handlers {
        h.handle_conn(ctx, stats_1)
    }
}
