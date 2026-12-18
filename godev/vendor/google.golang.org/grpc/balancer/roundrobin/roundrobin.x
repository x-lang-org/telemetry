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

// Package roundrobin defines a roundrobin balancer. Roundrobin balancer is
// installed as one of the default balancers in gRPC, users don't need to
// explicitly install this balancer.

module roundrobin

import fmt
import "google.golang.org/grpc/balancer"
import "google.golang.org/grpc/balancer/endpointsharding"
import "google.golang.org/grpc/balancer/pickfirst"
import "google.golang.org/grpc/grpclog"
import "google.golang.org/grpc/internal/grpclog" as internalgrpclog

// Name is the name of round_robin balancer.
export const NAME = "round_robin"

let logger = grpclog::component("roundrobin")

function init() {
    balancer::register(Builder {})
}

struct Builder {
}

export function (bb: Builder).name() -> string {
    return NAME
}

export function (bb: Builder).build(cc: balancer::ClientConn, opts: balancer::BuildOptions) -> balancer::Balancer {
    let child_builder = balancer::get(pickfirst::NAME).build
    let mutable bal = &RrBalancer { cc: cc, Balancer: endpointsharding::new_balancer(cc, opts, child_builder, endpointsharding::Options {}) }
    bal.logger = internalgrpclog::new_prefix_logger(logger, fmt::sprintf("[%p] ", bal))
    bal.logger.infof("Created")
    return bal
}

struct RrBalancer {
    export balancer::Balancer,
    cc: balancer::ClientConn,
    logger: &internalgrpclog::PrefixLogger,
}

export function (b: &RrBalancer).update_client_conn_state(ccs: balancer::ClientConnState) -> Error {
    return b.Balancer.update_client_conn_state(balancer::ClientConnState { resolver_state: pickfirst::enable_health_listener(ccs.resolver_state) })
}
