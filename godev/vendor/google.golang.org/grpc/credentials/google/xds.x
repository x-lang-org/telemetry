/*
 *
 * Copyright 2021 gRPC authors.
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

module google

import context
import net
import net.url
import strings
import "google.golang.org/grpc/credentials"
import "google.golang.org/grpc/internal/xds"

const CFE_CLUSTER_NAME_PREFIX = "google_cfe_"

const CFE_CLUSTER_RESOURCE_NAME_PREFIX = "/envoy.config.cluster.v3.Cluster/google_cfe_"

const CFE_CLUSTER_AUTHORITY_NAME = "traffic-director-c2p.xds.googleapis.com"

// clusterTransportCreds is a combo of TLS + ALTS.
//
// On the client, ClientHandshake picks TLS or ALTS based on address attributes.
// - if attributes has cluster name
//   - if cluster name has prefix "google_cfe_", or
//     "xdstp://traffic-director-c2p.xds.googleapis.com/envoy.config.cluster.v3.Cluster/google_cfe_",
//     use TLS
//   - otherwise, use ALTS
//
// - else, do TLS
//
// On the server, ServerHandshake always does TLS.
struct ClusterTransportCreds {
    tls: credentials::TransportCredentials,
    alts: credentials::TransportCredentials,
}

function new_cluster_transport_creds(tls: credentials::TransportCredentials, alts: credentials::TransportCredentials) -> &ClusterTransportCreds {
    return &ClusterTransportCreds { tls: tls, alts: alts }
}

// clusterName returns the xDS cluster name stored in the attributes in the
// context.
function cluster_name(ctx: context::Context) -> string {
    let chi = credentials::client_handshake_info_from_context(ctx)
    if chi.attributes == nil {
        return ""
    }
    let (cluster, _) = xds::get_xds_handshake_cluster_name(chi.attributes)
    return cluster
}

// isDirectPathCluster returns true if the cluster in the context is a
// directpath cluster, meaning ALTS should be used.
function is_direct_path_cluster(ctx: context::Context) -> boolean {
    let cluster = cluster_name(ctx)
    if cluster == "" {
        return false
    }
    if strings::has_prefix(cluster, CFE_CLUSTER_NAME_PREFIX) {
        return false
    }
    if not strings::has_prefix(cluster, "xdstp:") {
        return true
    }
    let (u, err) = url::parse(cluster)
    if err != nil {
        return true
    }
    return (u.host != CFE_CLUSTER_AUTHORITY_NAME) or not strings::has_prefix(u.path, CFE_CLUSTER_RESOURCE_NAME_PREFIX)
}

export function (c: &ClusterTransportCreds).client_handshake(ctx: context::Context, authority: string, raw_conn: net::Conn) -> (net::Conn, credentials::AuthInfo, Error) {
    if is_direct_path_cluster(ctx) {
        return c.alts.client_handshake(ctx, authority, raw_conn)
    }
    return c.tls.client_handshake(ctx, authority, raw_conn)
}

export function (c: &ClusterTransportCreds).server_handshake(conn: net::Conn) -> (net::Conn, credentials::AuthInfo, Error) {
    return c.tls.server_handshake(conn)
}

export function (c: &ClusterTransportCreds).info() -> credentials::ProtocolInfo {
    return c.tls.info()
}

export function (c: &ClusterTransportCreds).clone() -> credentials::TransportCredentials {
    return &ClusterTransportCreds { tls: c.tls.clone(), alts: c.alts.clone() }
}

export function (c: &ClusterTransportCreds).override_server_name(s: string) -> Error {
    {
        let err = c.tls.override_server_name(s)
        if err != nil {
            return err
        }
    }
    return c.alts.override_server_name(s)
}
