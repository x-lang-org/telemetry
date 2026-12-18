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

// Package internal contains functionality internal to the dns resolver package.

module internal

import context
import errors
import net
import time

// NetResolver groups the methods on net.Resolver that are used by the DNS
// resolver implementation. This allows the default net.Resolver instance to be
// overridden from tests.
export interface NetResolver {
    function lookup_host(ctx: context::Context, host: string) -> ([string], Error)
    function lookup_srv(ctx: context::Context, service: string, proto: string, name: string) -> (string, [&net::SRV], Error)
    function lookup_txt(ctx: context::Context, name: string) -> ([string], Error)
}

// ErrMissingAddr is the error returned when building a DNS resolver when
// the provided target name is empty.
export let err_missing_addr = errors::new("dns resolver: missing address")
// ErrEndsWithColon is the error returned when building a DNS resolver when
// the provided target name ends with a colon that is supposed to be the
// separator between host and port.  E.g. "::" is a valid address as it is
// an IPv6 address (host only) and "[::]:" is invalid as it ends with a
// colon as the host and port separator
export let err_ends_with_colon = errors::new("dns resolver: missing port after port-separator colon")

// The following vars are overridden from tests.
// TimeAfterFunc is used by the DNS resolver to wait for the given duration
// to elapse. In non-test code, this is implemented by time.After. In test
// code, this can be used to control the amount of time the resolver is
// blocked waiting for the duration to elapse.
export let mutable time_after_func: (time::Duration) -> Channel<time::Time>
// TimeNowFunc is used by the DNS resolver to get the current time.
// In non-test code, this is implemented by time.Now. In test code,
// this can be used to control the current time for the resolver.
export let mutable time_now_func: () -> time::Time
// TimeUntilFunc is used by the DNS resolver to calculate the remaining
// wait time for re-resolution. In non-test code, this is implemented by
// time.Until. In test code, this can be used to control the remaining
// time for resolver to wait for re-resolution.
export let mutable time_until_func: (time::Time) -> time::Duration
// NewNetResolver returns the net.Resolver instance for the given target.
export let mutable new_net_resolver: (string) -> (NetResolver, Error)
// AddressDialer is the dialer used to dial the DNS server. It accepts the
// Host portion of the URL corresponding to the user's dial target and
// returns a dial function.
export let mutable address_dialer: (address: string) -> (context::Context, string, string) -> (net::Conn, Error)
