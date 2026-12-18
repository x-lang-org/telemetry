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

module ocgrpc

import context
import time
import "go.opencensus.io/tag"
import "google.golang.org/grpc/grpclog"
import "google.golang.org/grpc/stats"

// statsTagRPC gets the tag.Map populated by the application code, serializes
// its tags into the GRPC metadata in order to be sent to the server.
function (h: &ClientHandler).stats_tag_rpc(mutable ctx: context::Context, info: &stats::RPCTagInfo) -> context::Context {
    let start_time = time::now()
    if info == nil {
        if grpclog::v(2) {
            grpclog::info("clientHandler.TagRPC called with nil info.")
        }
        return ctx
    }
    let d = &RpcData { start_time: start_time, method: info.full_method_name }
    let ts = tag::from_context(ctx)
    if ts != nil {
        let encoded = tag::encode(ts)
        ctx = stats::set_tags(ctx, encoded)
    }
    return context::with_value(ctx, rpc_data_key, d)
}
