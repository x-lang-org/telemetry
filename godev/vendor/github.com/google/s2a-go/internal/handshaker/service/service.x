/*
 *
 * Copyright 2021 Google LLC
 *
 * Licensed under the Apache License, Version 2.0 (the "License");
 * you may not use this file except in compliance with the License.
 * You may obtain a copy of the License at
 *
 *     https://www.apache.org/licenses/LICENSE-2.0
 *
 * Unless required by applicable law or agreed to in writing, software
 * distributed under the License is distributed on an "AS IS" BASIS,
 * WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
 * See the License for the specific language governing permissions and
 * limitations under the License.
 *
 */

// Package service is a utility for calling the S2A handshaker service.

module service

import context
import sync
import "google.golang.org/grpc" as grpc
import "google.golang.org/grpc/credentials"
import "google.golang.org/grpc/credentials/insecure"

// mu guards hsConnMap and hsDialer.
let mutable mu: sync::Mutex
// hsConnMap represents a mapping from an S2A handshaker service address
// to a corresponding connection to an S2A handshaker service instance.
let mutable hs_conn_map = ({string: &grpc::ClientConn})::new()
// hsDialer will be reassigned in tests.
let hs_dialer = grpc::dial_context

// Dial dials the S2A handshaker service. If a connection has already been
// established, this function returns it. Otherwise, a new connection is
// created.
export function dial(ctx: context::Context, handshaker_service_address: string, transport_creds: credentials::TransportCredentials) -> (&grpc::ClientConn, Error) {
    mu.lock()
    defer mu.unlock()
    let (mutable hs_conn, ok) = hs_conn_map[handshaker_service_address]
    if not ok {
        let mutable grpc_opts: [grpc::DialOption] = nil
        if transport_creds != nil {
            grpc_opts = grpc_opts.appending(grpc::with_transport_credentials(transport_creds))
        } else {
            grpc_opts = grpc_opts.appending(grpc::with_transport_credentials(insecure::new_credentials()))
        }
        let mutable err: Error = nil
        (hs_conn, err) = hs_dialer(ctx, handshaker_service_address, grpc_opts...)
        if err != nil {
            return (nil, err)
        }
        hs_conn_map[handshaker_service_address] = hs_conn
    }
    return (hs_conn, nil)
}
