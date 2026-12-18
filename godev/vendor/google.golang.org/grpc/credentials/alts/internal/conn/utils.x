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

module conn

import "google.golang.org/grpc/credentials/alts/internal" as core

// NewOutCounter returns an outgoing counter initialized to the starting sequence
// number for the client/server side of a connection.
export function new_out_counter(s: core::Side, overflow_len: integer) -> Counter {
    let mutable c: Counter = Counter {}
    _ = c
    c.overflow_len = overflow_len
    if s == core::SERVER_SIDE {
        c.value_field[COUNTER_LEN - 1] = 0x80
    }
    return c
}

// NewInCounter returns an incoming counter initialized to the starting sequence
// number for the client/server side of a connection. This is used in ALTS record
// to check that incoming counters are as expected, since ALTS record guarantees
// that messages are unwrapped in the same order that the peer wrapped them.
export function new_in_counter(s: core::Side, overflow_len: integer) -> Counter {
    let mutable c: Counter = Counter {}
    _ = c
    c.overflow_len = overflow_len
    if s == core::CLIENT_SIDE {
        c.value_field[COUNTER_LEN - 1] = 0x80
    }
    return c
}

// CounterFromValue creates a new counter given an initial value.
export function counter_from_value(value: [byte], overflow_len: integer) -> Counter {
    let mutable c: Counter = Counter {}
    _ = c
    c.overflow_len = overflow_len
    c.value_field[..].copy_from(value)
    return c
}

// CounterSide returns the connection side (client/server) a sequence counter is
// associated with.
export function counter_side(c: [byte]) -> core::Side {
    if (c[COUNTER_LEN - 1] & 0x80) == 0x80 {
        return core::SERVER_SIDE
    }
    return core::CLIENT_SIDE
}
