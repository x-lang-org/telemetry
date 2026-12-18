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

import errors

const COUNTER_LEN = 12

let err_invalid_counter = errors::new("invalid counter")

// Counter is a 96-bit, little-endian counter.
export struct Counter {
    value_field: [byte; COUNTER_LEN],
    invalid: boolean,
    overflow_len: integer,
}

// Value returns the current value of the counter as a byte slice.
export function (c: &Counter).value() -> ([byte], Error) {
    if c.invalid {
        return (nil, err_invalid_counter)
    }
    return (c.value_field[..], nil)
}

// Inc increments the counter and checks for overflow.
export function (mutable c: &Counter).inc() {
    if c.invalid {
        return
    }
    let mutable i = 0
    while i < c.overflow_len {
        c.value_field[i] += 1
        if c.value_field[i] != 0 {
            break
        }
        i += 1
    }
    if i == c.overflow_len {
        c.invalid = true
    }
}
