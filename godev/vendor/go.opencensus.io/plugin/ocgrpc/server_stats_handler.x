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

import time
import context
import "go.opencensus.io/tag"
import "google.golang.org/grpc/grpclog"
import "google.golang.org/grpc/stats"

// statsTagRPC gets the metadata from gRPC context, extracts the encoded tags from
// it and creates a new tag.Map and puts them into the returned context.
function (h: &ServerHandler).stats_tag_rpc(mutable ctx: context::Context, info: &stats::RPCTagInfo) -> context::Context {
    let start_time = time::now()
    if info == nil {
        if grpclog::v(2) {
            grpclog::infof("opencensus: TagRPC called with nil info.")
        }
        return ctx
    }
    let d = &RpcData { start_time: start_time, method: info.full_method_name }
    let propagated = h.extract_propagated_tags(ctx)
    ctx = tag::new_context(ctx, propagated)
    (ctx, _) = tag::new(ctx, tag::upsert(key_server_method, method_name(info.full_method_name)))
    return context::with_value(ctx, rpc_data_key, d)
}

// extractPropagatedTags creates a new tag map containing the tags extracted from the
// gRPC metadata.
function (h: &ServerHandler).extract_propagated_tags(ctx: context::Context) -> &tag::Map {
    let buf = stats::tags(ctx)
    if buf == nil {
        return nil
    }
    let (propagated, err) = tag::decode(buf)
    if err != nil {
        if grpclog::v(2) {
            grpclog::warningf("opencensus: Failed to decode tags from gRPC metadata failed to decode: %v", err)
        }
        return nil
    }
    return propagated
}
