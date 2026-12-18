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

module ocgrpc

import context
import strings
import "google.golang.org/grpc/codes"
import "google.golang.org/grpc/metadata"
import "google.golang.org/grpc/stats"
import "google.golang.org/grpc/status"
import "go.opencensus.io/trace"
import "go.opencensus.io/trace/propagation"

const TRACE_CONTEXT_KEY = "grpc-trace-bin"

// TagRPC creates a new trace span for the client side of the RPC.
//
// It returns ctx with the new trace span added and a serialization of the
// SpanContext added to the outgoing gRPC metadata.
function (c: &ClientHandler).trace_tag_rpc(mutable ctx: context::Context, rti: &stats::RPCTagInfo) -> context::Context {
    let mutable name = strings::trim_prefix(rti.full_method_name, "/")
    name = strings::replace(name, "/", ".", -1)
    let (_tmp, span) = trace::start_span(ctx, name, trace::with_sampler(c.start_options.sampler), trace::with_span_kind(trace::SPAN_KIND_CLIENT))
    ctx = _tmp
    let trace_context_binary = propagation::binary(span.span_context())
    return metadata::append_to_outgoing_context(ctx, TRACE_CONTEXT_KEY, (trace_context_binary as string))
}

// TagRPC creates a new trace span for the server side of the RPC.
//
// It checks the incoming gRPC metadata in ctx for a SpanContext, and if
// it finds one, uses that SpanContext as the parent context of the new span.
//
// It returns ctx, with the new trace span added.
function (s: &ServerHandler).trace_tag_rpc(mutable ctx: context::Context, rti: &stats::RPCTagInfo) -> context::Context {
    let (md, _) = metadata::from_incoming_context(ctx)
    let mutable name = strings::trim_prefix(rti.full_method_name, "/")
    name = strings::replace(name, "/", ".", -1)
    let trace_context = md[TRACE_CONTEXT_KEY]
    let mutable parent: trace::SpanContext = trace::SpanContext {}
    let mutable have_parent: boolean = false
    if trace_context.length() > 0 {
        let trace_context_binary = (trace_context[0] as [byte])
        (parent, have_parent) = propagation::from_binary(trace_context_binary)
        if have_parent and not s.is_public_endpoint {
            let (mutable ctx_1, _) = trace::start_span_with_remote_parent(ctx, name, parent, trace::with_span_kind(trace::SPAN_KIND_SERVER), trace::with_sampler(s.start_options.sampler))
            return ctx_1
        }
    }
    let (_tmp, span) = trace::start_span(ctx, name, trace::with_span_kind(trace::SPAN_KIND_SERVER), trace::with_sampler(s.start_options.sampler))
    ctx = _tmp
    if have_parent {
        span.add_link(trace::Link { trace_id: parent.trace_id, span_id: parent.span_id, type: trace::LINK_TYPE_CHILD })
    }
    return ctx
}

function trace_handle_rpc(ctx: context::Context, rs: stats::RPCStats) {
    let span = trace::from_context(ctx)
    when rs is {
        &stats::Begin as rs_1 => {
            span.add_attributes(trace::bool_attribute("Client", rs_1.client), trace::bool_attribute("FailFast", rs_1.fail_fast))
        }
        &stats::InPayload as rs_1 => {
            span.add_message_receive_event(0, (rs_1.length as int64), (rs_1.wire_length as int64))
        }
        &stats::OutPayload as rs_1 => {
            span.add_message_send_event(0, (rs_1.length as int64), (rs_1.wire_length as int64))
        }
        &stats::End as rs_1 => {
            if rs_1.error != nil {
                let (s, ok) = status::from_error(rs_1.error)
                if ok {
                    span.set_status(trace::Status { code: (s.code() as int32), message: s.message() })
                } else {
                    span.set_status(trace::Status { code: (codes::INTERNAL as int32), message: rs_1.error.error() })
                }
            }
            span.end()
        }
    }
}
