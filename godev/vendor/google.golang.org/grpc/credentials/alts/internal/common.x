/*
 *
 * Copyright 2018 gRPC authors.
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

// Package internal contains common core functionality for ALTS.

module internal

import context
import net
import "google.golang.org/grpc/credentials"

// ClientSide identifies the client in this communication.
export const CLIENT_SIDE: Side = 0
// ServerSide identifies the server in this communication.
export const SERVER_SIDE: Side = 1

// PeerNotRespondingError is returned when a peer server is not responding
// after a channel has been established. It is treated as a temporary connection
// error and re-connection to the server should be attempted.
export let peer_not_responding_error = &PeerNotRespondingError {}

// Side identifies the party's role: client or server.
export type Side = integer

struct PeerNotRespondingError {
}

// Return an error message for the purpose of logging.
export function (e: &PeerNotRespondingError).error() -> string {
    return "peer server is not responding and re-connection should be attempted."
}

// Temporary indicates if this connection error is temporary or fatal.
export function (e: &PeerNotRespondingError).temporary() -> boolean {
    return true
}

// Handshaker defines a ALTS handshaker interface.
export interface Handshaker {
    function client_handshake(ctx: context::Context) -> (net::Conn, credentials::AuthInfo, Error)
    function server_handshake(ctx: context::Context) -> (net::Conn, credentials::AuthInfo, Error)
    function close()
}
