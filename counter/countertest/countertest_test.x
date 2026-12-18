// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module countertest

import fmt
import slices
import strings
import sync
import testing
import "golang.org/x/telemetry/counter"
import "golang.org/x/telemetry/internal/telemetry"
import "golang.org/x/telemetry/internal/testenv"

export function test_read_counter(t: &testing::T) {
    testenv::skip_if_unsupported_platform(t)
    let c = counter::new("foobar")
    let (got, err) = read_counter(c)
    if err != nil {
        t.errorf("ReadCounter = (%d, %v), want (0,nil)", got, err)
    }
    if got != 0 {
        t.fatalf("ReadCounter = %d, want 0", got)
    }
    let wg: sync::WaitGroup = sync::WaitGroup {}
    wg.add(100)
    {
        let mutable i = 0
        while i < 100 {
            concurrently { function() {
                c.inc()
                wg.done()
            }() }
            i += 1
        }
    }
    wg.wait()
    {
        let (got_1, err_1) = read_counter(c)
        if (err_1 != nil) or (got_1 != 100) {
            t.errorf("ReadCounter = (%v, %v), want (%v, nil)", got_1, err_1, 100)
        }
    }
}

export function test_read_stack_counter(t: &testing::T) {
    testenv::skip_if_unsupported_platform(t)
    let c = counter::new_stack("foobar", 8)
    {
        let (got, err) = read_stack_counter(c)
        if (err != nil) or (got.length() != 0) {
            t.errorf("ReadStackCounter = (%#v, %v), want (map with zero elements, nil)", got, err)
        }
    }
    let wg: sync::WaitGroup = sync::WaitGroup {}
    wg.add(100)
    {
        let mutable i = 0
        while i < 100 {
            concurrently { function() {
                c.inc()
                wg.done()
            }() }
            i += 1
        }
    }
    wg.wait()
    let (got_1, err_1) = read_stack_counter(c)
    if (err_1 != nil) or (got_1.length() != 1) {
        t.fatalf("ReadStackCounter = (%v, %v), want to read one entry", stringify(got_1), err_1)
    }
    for (k, v) in got_1 {
        if not strings::contains(k, t.name()) or (v != 100) {
            t.fatalf("ReadStackCounter = %v, want a stack counter with value 100", got_1)
        }
    }
}

export function test_support(t: &testing::T) {
    if SUPPORTED_PLATFORM == telemetry::DISABLED_ON_PLATFORM {
        t.errorf("supported mismatch: us %v, telemetry.internal.Disabled %v", SUPPORTED_PLATFORM, telemetry::DISABLED_ON_PLATFORM)
    }
}

function stringify(m: {string: uint64}) -> string {
    let mutable kv = ([string])::with_capacity(m.length())
    for (k, v) in m {
        kv = kv.appending(fmt::sprintf("%q:%v", k, v))
    }
    slices::sort(kv)
    return "{" + strings::join(kv, " ") + "}"
}
