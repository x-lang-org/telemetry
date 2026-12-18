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

import "google.golang.org/grpc"

// InterceptorType is the flag to define which gRPC interceptor
// the InterceptorInfo object is.
export type InterceptorType = uint8

// UndefinedInterceptor is the type for the interceptor information that is not
// well initialized or categorized to other types.
export const UNDEFINED_INTERCEPTOR: InterceptorType = 0
// UnaryClient is the type for grpc.UnaryClient interceptor.
export const UNARY_CLIENT: InterceptorType = 1
// StreamClient is the type for grpc.StreamClient interceptor.
export const STREAM_CLIENT: InterceptorType = 2
// UnaryServer is the type for grpc.UnaryServer interceptor.
export const UNARY_SERVER: InterceptorType = 3
// StreamServer is the type for grpc.StreamServer interceptor.
export const STREAM_SERVER: InterceptorType = 4

// InterceptorInfo is the union of some arguments to four types of
// gRPC interceptors.
export struct InterceptorInfo {
    export method: string `json:"Method" xml:"Method,xdefault"`,
    export unary_server_info: &grpc::UnaryServerInfo `json:"UnaryServerInfo" xml:"UnaryServerInfo,xdefault"`,
    export stream_server_info: &grpc::StreamServerInfo `json:"StreamServerInfo" xml:"StreamServerInfo,xdefault"`,
    export type: InterceptorType `json:"Type" xml:"Type,xdefault"`,
}
