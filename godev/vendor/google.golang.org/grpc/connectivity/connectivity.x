/*
 *
 * Copyright 2017 gRPC authors.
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

// Package connectivity defines connectivity semantics.
// For details, see https://github.com/grpc/grpc/blob/master/doc/connectivity-semantics-and-api.md.

module connectivity

import "google.golang.org/grpc/grpclog"

let logger = grpclog::component("core")

// State indicates the state of connectivity.
// It can be the state of a ClientConn or SubConn.
export type State = integer

export function (s: State).string() -> string {
    when s is {
        IDLE => {
            return "IDLE"
        }
        CONNECTING => {
            return "CONNECTING"
        }
        READY => {
            return "READY"
        }
        TRANSIENT_FAILURE => {
            return "TRANSIENT_FAILURE"
        }
        SHUTDOWN => {
            return "SHUTDOWN"
        }
        _ => {
            logger.errorf("unknown connectivity state: %d", s)
            return "INVALID_STATE"
        }
    }
}

// Idle indicates the ClientConn is idle.
export const IDLE: State = 0
// Connecting indicates the ClientConn is connecting.
export const CONNECTING: State = 1
// Ready indicates the ClientConn is ready for work.
export const READY: State = 2
// TransientFailure indicates the ClientConn has seen a failure but expects to recover.
export const TRANSIENT_FAILURE: State = 3
// Shutdown indicates the ClientConn has started shutting down.
export const SHUTDOWN: State = 4

// ServingMode indicates the current mode of operation of the server.
//
// Only xDS enabled gRPC servers currently report their serving mode.
export type ServingMode = integer

// ServingModeStarting indicates that the server is starting up.
export const SERVING_MODE_STARTING: ServingMode = 0
// ServingModeServing indicates that the server contains all required
// configuration and is serving RPCs.
export const SERVING_MODE_SERVING: ServingMode = 1
// ServingModeNotServing indicates that the server is not accepting new
// connections. Existing connections will be closed gracefully, allowing
// in-progress RPCs to complete. A server enters this mode when it does not
// contain the required configuration to serve RPCs.
export const SERVING_MODE_NOT_SERVING: ServingMode = 2

export function (s: ServingMode).string() -> string {
    when s is {
        SERVING_MODE_STARTING => {
            return "STARTING"
        }
        SERVING_MODE_SERVING => {
            return "SERVING"
        }
        SERVING_MODE_NOT_SERVING => {
            return "NOT_SERVING"
        }
        _ => {
            logger.errorf("unknown serving mode: %d", s)
            return "INVALID_MODE"
        }
    }
}
