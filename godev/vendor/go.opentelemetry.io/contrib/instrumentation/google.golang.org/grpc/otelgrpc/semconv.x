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

import "go.opentelemetry.io/otel/attribute"
import "go.opentelemetry.io/otel/semconv/v1.17.0" as semconv

// Semantic conventions for attribute keys for gRPC.
// Name of message transmitted or received.
export const RPC_NAME_KEY = ("name" as attribute::Key)
// Type of message transmitted or received.
export const RPC_MESSAGE_TYPE_KEY = ("message.type" as attribute::Key)
// Identifier of message transmitted or received.
export const RPC_MESSAGE_ID_KEY = ("message.id" as attribute::Key)
// The compressed size of the message transmitted or received in bytes.
export const RPC_MESSAGE_COMPRESSED_SIZE_KEY = ("message.compressed_size" as attribute::Key)
// The uncompressed size of the message transmitted or received in
// bytes.
export const RPC_MESSAGE_UNCOMPRESSED_SIZE_KEY = ("message.uncompressed_size" as attribute::Key)

// Semantic conventions for common RPC attributes.
// Semantic convention for gRPC as the remoting system.
export let rpc_system_grpc = semconv::rpc_system_grpc
// Semantic convention for a message named message.
export let rpc_name_message = RPC_NAME_KEY.string("message")
// Semantic conventions for RPC message types.
export let rpc_message_type_sent = RPC_MESSAGE_TYPE_KEY.string("SENT")
export let rpc_message_type_received = RPC_MESSAGE_TYPE_KEY.string("RECEIVED")
