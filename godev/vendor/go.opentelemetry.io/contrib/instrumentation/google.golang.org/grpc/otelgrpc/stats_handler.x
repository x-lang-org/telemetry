// Copyright The OpenTelemetry Authors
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

module otelgrpc

import context
import sync.atomic
import time
import "google.golang.org/grpc/codes" as grpc_codes
import "google.golang.org/grpc/stats"
import "google.golang.org/grpc/status"
import "go.opentelemetry.io/contrib/instrumentation/google.golang.org/grpc/otelgrpc/internal"
import "go.opentelemetry.io/otel/attribute"
import "go.opentelemetry.io/otel/codes"
import "go.opentelemetry.io/otel/metric"
import "go.opentelemetry.io/otel/semconv/v1.17.0" as semconv
import "go.opentelemetry.io/otel/trace"

struct GRPCContextKey {
}

struct GRPCContext {
    messages_received: int64,
    messages_sent: int64,
    metric_attrs: [attribute::KeyValue],
}

struct ServerHandler {
    private &Config,
}

// NewServerHandler creates a stats.Handler for gRPC server.
export function new_server_handler(opts: [Option]...) -> stats::Handler {
    let h = &ServerHandler { Config: new_config(opts, "server") }
    return h
}

// TagConn can attach some information to the given context.
export function (h: &ServerHandler).tag_conn(ctx: context::Context, info: &stats::ConnTagInfo) -> context::Context {
    let span = trace::span_from_context(ctx)
    let attrs = peer_attr(peer_from_ctx(ctx))
    span.set_attributes(attrs...)
    return ctx
}

// HandleConn processes the Conn stats.
export function (h: &ServerHandler).handle_conn(ctx: context::Context, info: stats::ConnStats) {
}

// TagRPC can attach some information to the given context.
export function (h: &ServerHandler).tag_rpc(mutable ctx: context::Context, info: &stats::RPCTagInfo) -> context::Context {
    ctx = extract_1(ctx, h.Config.propagators)
    let (name, mutable attrs) = internal::parse_full_method(info.full_method_name)
    attrs = attrs.appending(rpc_system_grpc)
    (ctx, _) = h.tracer.start(trace::context_with_remote_span_context(ctx, trace::span_context_from_context(ctx)), name, trace::with_span_kind(trace::SPAN_KIND_SERVER), trace::with_attributes(attrs...))
    let gctx = GRPCContext { metric_attrs: attrs }
    return context::with_value(ctx, GRPCContextKey {}, &gctx)
}

// HandleRPC processes the RPC stats.
export function (h: &ServerHandler).handle_rpc(ctx: context::Context, rs: stats::RPCStats) {
    h.handle_rpc_1(ctx, rs)
}

struct ClientHandler {
    private &Config,
}

// NewClientHandler creates a stats.Handler for gRPC client.
export function new_client_handler(opts: [Option]...) -> stats::Handler {
    let h = &ClientHandler { Config: new_config(opts, "client") }
    return h
}

// TagRPC can attach some information to the given context.
export function (h: &ClientHandler).tag_rpc(mutable ctx: context::Context, info: &stats::RPCTagInfo) -> context::Context {
    let (name, mutable attrs) = internal::parse_full_method(info.full_method_name)
    attrs = attrs.appending(rpc_system_grpc)
    (ctx, _) = h.tracer.start(ctx, name, trace::with_span_kind(trace::SPAN_KIND_CLIENT), trace::with_attributes(attrs...))
    let gctx = GRPCContext { metric_attrs: attrs }
    return inject_1(context::with_value(ctx, GRPCContextKey {}, &gctx), h.Config.propagators)
}

// HandleRPC processes the RPC stats.
export function (h: &ClientHandler).handle_rpc(ctx: context::Context, rs: stats::RPCStats) {
    h.handle_rpc_1(ctx, rs)
}

// TagConn can attach some information to the given context.
export function (h: &ClientHandler).tag_conn(ctx: context::Context, cti: &stats::ConnTagInfo) -> context::Context {
    let span = trace::span_from_context(ctx)
    let attrs = peer_attr(cti.remote_addr.string())
    span.set_attributes(attrs...)
    return ctx
}

// HandleConn processes the Conn stats.
export function (h: &ClientHandler).handle_conn(_: context::Context, _: stats::ConnStats) {
}

function (c: &Config).handle_rpc_1(ctx: context::Context, rs: stats::RPCStats) {
    let span = trace::span_from_context(ctx)
    let (gctx, _) = try_as<&GRPCContext>(ctx.value(GRPCContextKey {}))
    let mutable message_id: int64 = 0
    let mutable metric_attrs = ([attribute::KeyValue])::with_capacity(gctx.metric_attrs.length() + 1)
    metric_attrs = metric_attrs.extend(gctx.metric_attrs)
    let wctx = without_cancel(ctx)
    when rs is {
        &stats::Begin => {
        }
        &stats::InPayload as rs_1 => {
            if gctx != nil {
                message_id = atomic::add_int64(&gctx.messages_received, 1)
                c.rpc_request_size.record(wctx, (rs_1.length as int64), metric::with_attributes(metric_attrs...))
            }
            if c.received_event {
                span.add_event("message", trace::with_attributes(semconv::message_type_received, semconv::MESSAGE_ID_KEY.int64(message_id), semconv::MESSAGE_COMPRESSED_SIZE_KEY.int(rs_1.compressed_length), semconv::MESSAGE_UNCOMPRESSED_SIZE_KEY.int(rs_1.length)))
            }
        }
        &stats::OutPayload as rs_1 => {
            if gctx != nil {
                message_id = atomic::add_int64(&gctx.messages_sent, 1)
                c.rpc_response_size.record(wctx, (rs_1.length as int64), metric::with_attributes(metric_attrs...))
            }
            if c.sent_event {
                span.add_event("message", trace::with_attributes(semconv::message_type_sent, semconv::MESSAGE_ID_KEY.int64(message_id), semconv::MESSAGE_COMPRESSED_SIZE_KEY.int(rs_1.compressed_length), semconv::MESSAGE_UNCOMPRESSED_SIZE_KEY.int(rs_1.length)))
            }
        }
        &stats::OutTrailer => {
        }
        &stats::End as rs_1 => {
            let mutable rpc_status_attr: attribute::KeyValue = attribute::KeyValue {}
            if rs_1.error != nil {
                let (s, _) = status::from_error(rs_1.error)
                span.set_status(codes::ERROR, s.message())
                rpc_status_attr = semconv::RPCGRPC_STATUS_CODE_KEY.int((s.code() as integer))
            } else {
                rpc_status_attr = semconv::RPCGRPC_STATUS_CODE_KEY.int((grpc_codes::OK as integer))
            }
            span.set_attributes(rpc_status_attr)
            span.end()
            metric_attrs = metric_attrs.appending(rpc_status_attr)
            let elapsed_time = (rs_1.end_time.sub(rs_1.begin_time) as float) / (time::MILLISECOND as float)
            c.rpc_duration.record(wctx, elapsed_time, metric::with_attributes(metric_attrs...))
            c.rpc_requests_per_rpc.record(wctx, atomic::load_int64(&gctx.messages_received), metric::with_attributes(metric_attrs...))
            c.rpc_responses_per_rpc.record(wctx, atomic::load_int64(&gctx.messages_sent), metric::with_attributes(metric_attrs...))
        }
        _ => {
            return
        }
    }
}

function without_cancel(parent: context::Context) -> context::Context {
    if parent == nil {
        panic("cannot create context from nil parent")
    }
    return WithoutCancelCtx { c: parent }
}

struct WithoutCancelCtx {
    c: context::Context,
}

export function (self_recv: WithoutCancelCtx).deadline() -> (time::Time, boolean) {
    return (time::Time {}, false)
}

export function (self_recv: WithoutCancelCtx).done() -> Channel<struct {}> {
    return nil
}

export function (self_recv: WithoutCancelCtx).err() -> Error {
    return nil
}

export function (w: WithoutCancelCtx).value(key: any) -> any {
    return w.c.value(key)
}

export function (w: WithoutCancelCtx).string() -> string {
    return "withoutCancel"
}
