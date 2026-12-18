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
import io
import net
import strconv
import time
import "google.golang.org/grpc"
import "google.golang.org/grpc/codes" as grpc_codes
import "google.golang.org/grpc/metadata"
import "google.golang.org/grpc/peer"
import "google.golang.org/grpc/status"
import "google.golang.org/protobuf/proto"
import "go.opentelemetry.io/contrib/instrumentation/google.golang.org/grpc/otelgrpc/internal"
import "go.opentelemetry.io/otel/attribute"
import "go.opentelemetry.io/otel/codes"
import "go.opentelemetry.io/otel/metric"
import "go.opentelemetry.io/otel/semconv/v1.17.0" as semconv
import "go.opentelemetry.io/otel/trace"

type MessageType = attribute::KeyValue

// Event adds an event of the messageType to the span associated with the
// passed context with a message id.
export function (m: MessageType).event(ctx: context::Context, id: integer, _: any) {
    let span = trace::span_from_context(ctx)
    if not span.is_recording() {
        return
    }
    span.add_event("message", trace::with_attributes((m as attribute::KeyValue), RPC_MESSAGE_ID_KEY.int(id)))
}

let message_sent = (rpc_message_type_sent as MessageType)
let message_received = (rpc_message_type_received as MessageType)

// UnaryClientInterceptor returns a grpc.UnaryClientInterceptor suitable
// for use in a grpc.Dial call.
//
// Deprecated: Use [NewClientHandler] instead.
export function unary_client_interceptor(opts: [Option]...) -> grpc::UnaryClientInterceptor {
    let cfg = new_config(opts, "client")
    let tracer = cfg.tracer_provider.tracer(SCOPE_NAME, trace::with_instrumentation_version(version()))
    return function(mutable ctx: context::Context, method: string, req: any, reply: any, cc: &grpc::ClientConn, invoker: grpc::UnaryInvoker, call_opts: [grpc::CallOption]...) -> Error {
        let i = &InterceptorInfo { method: method, type: UNARY_CLIENT }
        if (cfg.filter != nil) and not cfg.filter(i) {
            return invoker(ctx, method, req, reply, cc, call_opts...)
        }
        let (name, attr, _) = telemetry_attributes(method, cc.target())
        let start_opts = ([trace::SpanStartOption]) { trace::with_span_kind(trace::SPAN_KIND_CLIENT), trace::with_attributes(attr...) }.extend(cfg.span_start_options)
        let (_tmp, span) = tracer.start(ctx, name, start_opts...)
        ctx = _tmp
        defer span.end()
        ctx = inject_1(ctx, cfg.propagators)
        if cfg.sent_event {
            message_sent.event(ctx, 1, req)
        }
        let err = invoker(ctx, method, req, reply, cc, call_opts...)
        if cfg.received_event {
            message_received.event(ctx, 1, reply)
        }
        if err != nil {
            let (s, _) = status::from_error(err)
            span.set_status(codes::ERROR, s.message())
            span.set_attributes(status_code_attr(s.code()))
        } else {
            span.set_attributes(status_code_attr(grpc_codes::OK))
        }
        return err
    }
}

// clientStream  wraps around the embedded grpc.ClientStream, and intercepts the RecvMsg and
// SendMsg method call.
struct ClientStream {
    export grpc::ClientStream,
    desc: &grpc::StreamDesc,
    span: trace::Span,
    received_event: boolean,
    sent_event: boolean,
    received_message_id: integer,
    sent_message_id: integer,
}

let _ = proto::marshal

export function (mutable w: &ClientStream).recv_msg(m: any) -> Error {
    let err = w.ClientStream.recv_msg(m)
    if (err == nil) and not w.desc.server_streams {
        w.end_span(nil)
    } else if err == io::eof {
        w.end_span(nil)
    } else if err != nil {
        w.end_span(err)
    } else {
        w.received_message_id += 1
        if w.received_event {
            message_received.event(w.context(), w.received_message_id, m)
        }
    }
    return err
}

export function (mutable w: &ClientStream).send_msg(m: any) -> Error {
    let err = w.ClientStream.send_msg(m)
    w.sent_message_id += 1
    if w.sent_event {
        message_sent.event(w.context(), w.sent_message_id, m)
    }
    if err != nil {
        w.end_span(err)
    }
    return err
}

export function (w: &ClientStream).header() -> (metadata::MD, Error) {
    let (md, err) = w.ClientStream.header()
    if err != nil {
        w.end_span(err)
    }
    return (md, err)
}

export function (w: &ClientStream).close_send() -> Error {
    let err = w.ClientStream.close_send()
    if err != nil {
        w.end_span(err)
    }
    return err
}

function wrap_client_stream(ctx: context::Context, s: grpc::ClientStream, desc: &grpc::StreamDesc, span: trace::Span, cfg: &Config) -> &ClientStream {
    return &ClientStream { ClientStream: s, span: span, desc: desc, received_event: cfg.received_event, sent_event: cfg.sent_event }
}

function (w: &ClientStream).end_span(err: Error) {
    if err != nil {
        let (s, _) = status::from_error(err)
        w.span.set_status(codes::ERROR, s.message())
        w.span.set_attributes(status_code_attr(s.code()))
    } else {
        w.span.set_attributes(status_code_attr(grpc_codes::OK))
    }
    w.span.end()
}

// StreamClientInterceptor returns a grpc.StreamClientInterceptor suitable
// for use in a grpc.Dial call.
//
// Deprecated: Use [NewClientHandler] instead.
export function stream_client_interceptor(opts: [Option]...) -> grpc::StreamClientInterceptor {
    let cfg = new_config(opts, "client")
    let tracer = cfg.tracer_provider.tracer(SCOPE_NAME, trace::with_instrumentation_version(version()))
    return function(mutable ctx: context::Context, desc: &grpc::StreamDesc, cc: &grpc::ClientConn, method: string, streamer: grpc::Streamer, call_opts: [grpc::CallOption]...) -> (grpc::ClientStream, Error) {
        let i = &InterceptorInfo { method: method, type: STREAM_CLIENT }
        if (cfg.filter != nil) and not cfg.filter(i) {
            return streamer(ctx, desc, cc, method, call_opts...)
        }
        let (name, attr, _) = telemetry_attributes(method, cc.target())
        let start_opts = ([trace::SpanStartOption]) { trace::with_span_kind(trace::SPAN_KIND_CLIENT), trace::with_attributes(attr...) }.extend(cfg.span_start_options)
        let (_tmp, span) = tracer.start(ctx, name, start_opts...)
        ctx = _tmp
        ctx = inject_1(ctx, cfg.propagators)
        let (s, err) = streamer(ctx, desc, cc, method, call_opts...)
        if err != nil {
            let (grpc_status, _) = status::from_error(err)
            span.set_status(codes::ERROR, grpc_status.message())
            span.set_attributes(status_code_attr(grpc_status.code()))
            span.end()
            return (s, err)
        }
        let stream = wrap_client_stream(ctx, s, desc, span, cfg)
        return (stream, nil)
    }
}

// UnaryServerInterceptor returns a grpc.UnaryServerInterceptor suitable
// for use in a grpc.NewServer call.
//
// Deprecated: Use [NewServerHandler] instead.
export function unary_server_interceptor(opts: [Option]...) -> grpc::UnaryServerInterceptor {
    let cfg = new_config(opts, "server")
    let tracer = cfg.tracer_provider.tracer(SCOPE_NAME, trace::with_instrumentation_version(version()))
    return function(mutable ctx: context::Context, req: any, info: &grpc::UnaryServerInfo, handler: grpc::UnaryHandler) -> (any, Error) {
        let i = &InterceptorInfo { unary_server_info: info, type: UNARY_SERVER }
        if (cfg.filter != nil) and not cfg.filter(i) {
            return handler(ctx, req)
        }
        ctx = extract_1(ctx, cfg.propagators)
        let (name, attr, mutable metric_attrs) = telemetry_attributes(info.full_method, peer_from_ctx(ctx))
        let start_opts = ([trace::SpanStartOption]) { trace::with_span_kind(trace::SPAN_KIND_SERVER), trace::with_attributes(attr...) }.extend(cfg.span_start_options)
        let (_tmp, span) = tracer.start(trace::context_with_remote_span_context(ctx, trace::span_context_from_context(ctx)), name, start_opts...)
        ctx = _tmp
        defer span.end()
        if cfg.received_event {
            message_received.event(ctx, 1, req)
        }
        let before = time::now()
        let (resp, err) = handler(ctx, req)
        let (s, _) = status::from_error(err)
        if err != nil {
            let (status_code, msg) = server_status(s)
            span.set_status(status_code, msg)
            if cfg.sent_event {
                message_sent.event(ctx, 1, s.proto())
            }
        } else {
            if cfg.sent_event {
                message_sent.event(ctx, 1, resp)
            }
        }
        let grpc_status_code_attr = status_code_attr(s.code())
        span.set_attributes(grpc_status_code_attr)
        let elapsed_time = (time::since(before) as float) / (time::MILLISECOND as float)
        metric_attrs = metric_attrs.appending(grpc_status_code_attr)
        cfg.rpc_duration.record(ctx, elapsed_time, metric::with_attributes(metric_attrs...))
        return (resp, err)
    }
}

// serverStream wraps around the embedded grpc.ServerStream, and intercepts the RecvMsg and
// SendMsg method call.
struct ServerStream {
    export grpc::ServerStream,
    ctx: context::Context,
    received_message_id: integer,
    sent_message_id: integer,
    received_event: boolean,
    sent_event: boolean,
}

export function (w: &ServerStream).context() -> context::Context {
    return w.ctx
}

export function (mutable w: &ServerStream).recv_msg(m: any) -> Error {
    let err = w.ServerStream.recv_msg(m)
    if err == nil {
        w.received_message_id += 1
        if w.received_event {
            message_received.event(w.context(), w.received_message_id, m)
        }
    }
    return err
}

export function (mutable w: &ServerStream).send_msg(m: any) -> Error {
    let err = w.ServerStream.send_msg(m)
    w.sent_message_id += 1
    if w.sent_event {
        message_sent.event(w.context(), w.sent_message_id, m)
    }
    return err
}

function wrap_server_stream(ctx: context::Context, ss: grpc::ServerStream, cfg: &Config) -> &ServerStream {
    return &ServerStream { ServerStream: ss, ctx: ctx, received_event: cfg.received_event, sent_event: cfg.sent_event }
}

// StreamServerInterceptor returns a grpc.StreamServerInterceptor suitable
// for use in a grpc.NewServer call.
//
// Deprecated: Use [NewServerHandler] instead.
export function stream_server_interceptor(opts: [Option]...) -> grpc::StreamServerInterceptor {
    let cfg = new_config(opts, "server")
    let tracer = cfg.tracer_provider.tracer(SCOPE_NAME, trace::with_instrumentation_version(version()))
    return function(srv: any, ss: grpc::ServerStream, info: &grpc::StreamServerInfo, handler: grpc::StreamHandler) -> Error {
        let mutable ctx = ss.context()
        let i = &InterceptorInfo { stream_server_info: info, type: STREAM_SERVER }
        if (cfg.filter != nil) and not cfg.filter(i) {
            return handler(srv, wrap_server_stream(ctx, ss, cfg))
        }
        ctx = extract_1(ctx, cfg.propagators)
        let (name, attr, _) = telemetry_attributes(info.full_method, peer_from_ctx(ctx))
        let start_opts = ([trace::SpanStartOption]) { trace::with_span_kind(trace::SPAN_KIND_SERVER), trace::with_attributes(attr...) }.extend(cfg.span_start_options)
        let (_tmp, span) = tracer.start(trace::context_with_remote_span_context(ctx, trace::span_context_from_context(ctx)), name, start_opts...)
        ctx = _tmp
        defer span.end()
        let err = handler(srv, wrap_server_stream(ctx, ss, cfg))
        if err != nil {
            let (s, _) = status::from_error(err)
            let (status_code, msg) = server_status(s)
            span.set_status(status_code, msg)
            span.set_attributes(status_code_attr(s.code()))
        } else {
            span.set_attributes(status_code_attr(grpc_codes::OK))
        }
        return err
    }
}

// telemetryAttributes returns a span name and span and metric attributes from
// the gRPC method and peer address.
function telemetry_attributes(full_method: string, peer_address: string) -> (string, [attribute::KeyValue], [attribute::KeyValue]) {
    let (name, method_attrs) = internal::parse_full_method(full_method)
    let peer_attrs = peer_attr(peer_address)
    let mutable attrs = ([attribute::KeyValue])::with_capacity(1 + method_attrs.length() + peer_attrs.length())
    attrs = attrs.appending(rpc_system_grpc)
    attrs = attrs.extend(method_attrs)
    let metric_attrs = attrs[..<1 + method_attrs.length()]
    attrs = attrs.extend(peer_attrs)
    return (name, attrs, metric_attrs)
}

// peerAttr returns attributes about the peer address.
function peer_attr(addr: string) -> [attribute::KeyValue] {
    let (mutable host, p, mutable err) = net::split_host_port(addr)
    if err != nil {
        return nil
    }
    if host == "" {
        host = "127.0.0.1"
    }
    let (port, _tmp) = strconv::atoi(p)
    err = _tmp
    if err != nil {
        return nil
    }
    let mutable attr: [attribute::KeyValue] = nil
    {
        let ip = net::parse_ip(host)
        if ip != nil {
            attr = ([attribute::KeyValue]) { semconv::net_sock_peer_addr(host), semconv::net_sock_peer_port(port) }
        } else {
            attr = ([attribute::KeyValue]) { semconv::net_peer_name(host), semconv::net_peer_port(port) }
        }
    }
    return attr
}

// peerFromCtx returns a peer address from a context, if one exists.
function peer_from_ctx(ctx: context::Context) -> string {
    let (p, ok) = peer::from_context(ctx)
    if not ok {
        return ""
    }
    return p.addr.string()
}

// statusCodeAttr returns status code attribute based on given gRPC code.
function status_code_attr(c: grpc_codes::Code) -> attribute::KeyValue {
    return GRPC_STATUS_CODE_KEY.int64((c as int64))
}

// serverStatus returns a span status code and message for a given gRPC
// status code. It maps specific gRPC status codes to a corresponding span
// status code and message. This function is intended for use on the server
// side of a gRPC connection.
//
// If the gRPC status code is Unknown, DeadlineExceeded, Unimplemented,
// Internal, Unavailable, or DataLoss, it returns a span status code of Error
// and the message from the gRPC status. Otherwise, it returns a span status
// code of Unset and an empty message.
function server_status(grpc_status: &status::Status) -> (codes::Code, string) {
    when grpc_status.code() is {
        grpc_codes::UNKNOWN | grpc_codes::DEADLINE_EXCEEDED | grpc_codes::UNIMPLEMENTED | grpc_codes::INTERNAL | grpc_codes::UNAVAILABLE | grpc_codes::DATA_LOSS => {
            return (codes::ERROR, grpc_status.message())
        }
        _ => {
            return (codes::UNSET, "")
        }
    }
}
