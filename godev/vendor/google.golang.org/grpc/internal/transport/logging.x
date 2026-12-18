/*
 *
 * Copyright 2023 gRPC authors.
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

module transport

import fmt
import "google.golang.org/grpc/grpclog"
import "google.golang.org/grpc/internal/grpclog" as internalgrpclog

let logger = grpclog::component("transport")

function prefix_logger_for_server_transport(p: &Http2Server) -> &internalgrpclog::PrefixLogger {
    return internalgrpclog::new_prefix_logger(logger, fmt::sprintf("[server-transport %p] ", p))
}

function prefix_logger_for_server_handler_transport(p: &ServerHandlerTransport) -> &internalgrpclog::PrefixLogger {
    return internalgrpclog::new_prefix_logger(logger, fmt::sprintf("[server-handler-transport %p] ", p))
}

function prefix_logger_for_client_transport(p: &Http2Client) -> &internalgrpclog::PrefixLogger {
    return internalgrpclog::new_prefix_logger(logger, fmt::sprintf("[client-transport %p] ", p))
}
