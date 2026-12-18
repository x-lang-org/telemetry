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

// Package service manages connections between the VM application and the ALTS
// handshaker service.

module service

import sync
import time
import "google.golang.org/grpc" as grpc
import "google.golang.org/grpc/credentials/insecure"
import "google.golang.org/grpc/internal/envconfig"
import "google.golang.org/grpc/keepalive"

// mu guards hsConnMap and hsDialer.
let mutable mu: sync::Mutex
// hsConn represents a mapping from a hypervisor handshaker service address
// to a corresponding connection to a hypervisor handshaker service
// instance.
let mutable hs_conn_map = ({string: &grpc::ClientConn})::new()

// Dial dials the handshake service in the hypervisor. If a connection has
// already been established, this function returns it. Otherwise, a new
// connection is created.
export function dial(hs_address: string) -> (&grpc::ClientConn, Error) {
    mu.lock()
    defer mu.unlock()
    let (mutable hs_conn, ok) = hs_conn_map[hs_address]
    if not ok {
        let mutable err: Error = nil
        let mutable opts = ([grpc::DialOption]) { grpc::with_transport_credentials(insecure::new_credentials()), grpc::with_disable_service_config() }
        if envconfig::alts_handshaker_keepalive_params {
            opts = opts.appending(grpc::with_keepalive_params(keepalive::ClientParameters { timeout: 10 * time::SECOND, time: 10 * time::MINUTE }))
        }
        (hs_conn, err) = grpc::new_client(hs_address, opts...)
        if err != nil {
            return (nil, err)
        }
        hs_conn_map[hs_address] = hs_conn
    }
    return (hs_conn, nil)
}

// CloseForTesting closes all open connections to the handshaker service.
//
// For testing purposes only.
export function close_for_testing() -> Error {
    for (_, hs_conn) in hs_conn_map {
        if hs_conn == nil {
            continue
        }
        {
            let err = hs_conn.close()
            if err != nil {
                return err
            }
        }
    }
    hs_conn_map = ({string: &grpc::ClientConn})::new()
    return nil
}
