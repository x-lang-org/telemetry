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

module halfconn

import errors

// counter is a 64-bit counter.
struct Counter {
    val: uint64,
    has_overflowed: boolean,
}

// newCounter creates a new counter with the initial value set to val.
function new_counter(val: uint64) -> Counter {
    return Counter { val: val }
}

// value returns the current value of the counter.
function (c: &Counter).value() -> (uint64, Error) {
    if c.has_overflowed {
        return (0, errors::new("counter has overflowed"))
    }
    return (c.val, nil)
}

// increment increments the counter and checks for overflow.
function (mutable c: &Counter).increment() {
    if c.has_overflowed {
        return
    }
    c.val += 1
    if c.val == 0 {
        c.has_overflowed = true
    }
}

// reset sets the counter value to zero and sets the hasOverflowed flag to
// false.
function (mutable c: &Counter).reset() {
    c.val = 0
    c.has_overflowed = false
}
