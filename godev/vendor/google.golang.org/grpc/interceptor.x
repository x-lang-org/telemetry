/*
 *
 * Copyright 2016 gRPC authors.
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

// UnaryInvoker is called by UnaryClientInterceptor to complete RPCs.
export type UnaryInvoker = (ctx: context::Context, method: string, req: any, reply: any, cc: &ClientConn, opts: [CallOption]...) -> Error

// UnaryClientInterceptor intercepts the execution of a unary RPC on the client.
// Unary interceptors can be specified as a DialOption, using
// WithUnaryInterceptor() or WithChainUnaryInterceptor(), when creating a
// ClientConn. When a unary interceptor(s) is set on a ClientConn, gRPC
// delegates all unary RPC invocations to the interceptor, and it is the
// responsibility of the interceptor to call invoker to complete the processing
// of the RPC.
//
// method is the RPC name. req and reply are the corresponding request and
// response messages. cc is the ClientConn on which the RPC was invoked. invoker
// is the handler to complete the RPC and it is the responsibility of the
// interceptor to call it. opts contain all applicable call options, including
// defaults from the ClientConn as well as per-call options.
//
// The returned error must be compatible with the status package.
export type UnaryClientInterceptor = (ctx: context::Context, method: string, req: any, reply: any, cc: &ClientConn, invoker: UnaryInvoker, opts: [CallOption]...) -> Error

// Streamer is called by StreamClientInterceptor to create a ClientStream.
export type Streamer = (ctx: context::Context, desc: &StreamDesc, cc: &ClientConn, method: string, opts: [CallOption]...) -> (ClientStream, Error)

// StreamClientInterceptor intercepts the creation of a ClientStream. Stream
// interceptors can be specified as a DialOption, using WithStreamInterceptor()
// or WithChainStreamInterceptor(), when creating a ClientConn. When a stream
// interceptor(s) is set on the ClientConn, gRPC delegates all stream creations
// to the interceptor, and it is the responsibility of the interceptor to call
// streamer.
//
// desc contains a description of the stream. cc is the ClientConn on which the
// RPC was invoked. streamer is the handler to create a ClientStream and it is
// the responsibility of the interceptor to call it. opts contain all applicable
// call options, including defaults from the ClientConn as well as per-call
// options.
//
// StreamClientInterceptor may return a custom ClientStream to intercept all I/O
// operations. The returned error must be compatible with the status package.
export type StreamClientInterceptor = (ctx: context::Context, desc: &StreamDesc, cc: &ClientConn, method: string, streamer: Streamer, opts: [CallOption]...) -> (ClientStream, Error)

// UnaryServerInfo consists of various information about a unary RPC on
// server side. All per-rpc information may be mutated by the interceptor.
export struct UnaryServerInfo {
    export server: any `json:"Server" xml:"Server,xdefault"`,
    export full_method: string `json:"FullMethod" xml:"FullMethod,xdefault"`,
}

// UnaryHandler defines the handler invoked by UnaryServerInterceptor to complete the normal
// execution of a unary RPC.
//
// If a UnaryHandler returns an error, it should either be produced by the
// status package, or be one of the context errors. Otherwise, gRPC will use
// codes.Unknown as the status code and err.Error() as the status message of the
// RPC.
export type UnaryHandler = (ctx: context::Context, req: any) -> (any, Error)

// UnaryServerInterceptor provides a hook to intercept the execution of a unary RPC on the server. info
// contains all the information of this RPC the interceptor can operate on. And handler is the wrapper
// of the service method implementation. It is the responsibility of the interceptor to invoke handler
// to complete the RPC.
export type UnaryServerInterceptor = (ctx: context::Context, req: any, info: &UnaryServerInfo, handler: UnaryHandler) -> (any, Error)

// StreamServerInfo consists of various information about a streaming RPC on
// server side. All per-rpc information may be mutated by the interceptor.
export struct StreamServerInfo {
    export full_method: string `json:"FullMethod" xml:"FullMethod,xdefault"`,
    export is_client_stream: boolean `json:"IsClientStream" xml:"IsClientStream,xdefault"`,
    export is_server_stream: boolean `json:"IsServerStream" xml:"IsServerStream,xdefault"`,
}

// StreamServerInterceptor provides a hook to intercept the execution of a
// streaming RPC on the server.
//
// srv is the service implementation on which the RPC was invoked, and needs to
// be passed to handler, and not used otherwise. ss is the server side of the
// stream. info contains all the information of this RPC the interceptor can
// operate on. And handler is the service method implementation. It is the
// responsibility of the interceptor to invoke handler to complete the RPC.
export type StreamServerInterceptor = (srv: any, ss: ServerStream, info: &StreamServerInfo, handler: StreamHandler) -> Error
