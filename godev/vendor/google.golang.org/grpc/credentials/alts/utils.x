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

module alts

import context
import errors
import strings
import "google.golang.org/grpc/codes"
import "google.golang.org/grpc/peer"
import "google.golang.org/grpc/status"

// AuthInfoFromContext extracts the alts.AuthInfo object from the given context,
// if it exists. This API should be used by gRPC server RPC handlers to get
// information about the communicating peer. For client-side, use grpc.Peer()
// CallOption.
export function auth_info_from_context(ctx: context::Context) -> (AuthInfo, Error) {
    let (p, ok) = peer::from_context(ctx)
    if not ok {
        return (nil, errors::new("no Peer found in Context"))
    }
    return auth_info_from_peer(p)
}

// AuthInfoFromPeer extracts the alts.AuthInfo object from the given peer, if it
// exists. This API should be used by gRPC clients after obtaining a peer object
// using the grpc.Peer() CallOption.
export function auth_info_from_peer(p: &peer::Peer) -> (AuthInfo, Error) {
    let (alts_auth_info, ok) = try_as<AuthInfo>(p.auth_info)
    if not ok {
        return (nil, errors::new("no alts.AuthInfo found in Peer"))
    }
    return (alts_auth_info, nil)
}

// ClientAuthorizationCheck checks whether the client is authorized to access
// the requested resources based on the given expected client service accounts.
// This API should be used by gRPC server RPC handlers. This API should not be
// used by clients.
export function client_authorization_check(ctx: context::Context, expected_service_accounts: [string]) -> Error {
    let (auth_info, err) = auth_info_from_context(ctx)
    if err != nil {
        return status::errorf(codes::PERMISSION_DENIED, "The context is not an ALTS-compatible context: %v", err)
    }
    let peer_1 = auth_info.peer_service_account()
    for sa in expected_service_accounts {
        if strings::equal_fold(peer_1, sa) {
            return nil
        }
    }
    return status::errorf(codes::PERMISSION_DENIED, "Client %v is not authorized", peer_1)
}
