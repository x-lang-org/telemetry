// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module counter_test

import fmt
import os
import path.filepath
import strings
import sync
import testing
import time
import "golang.org/x/telemetry/counter/countertest"
import "golang.org/x/telemetry/internal/counter"
import "golang.org/x/telemetry/internal/regtest"
import "golang.org/x/telemetry/internal/telemetry"
import "golang.org/x/telemetry/internal/testenv"

function init() {
    counter::crash_on_bugs = true
}

export function test_concurrent_extension(t: &testing::T) {
    testenv::skip_if_unsupported_platform(t)
    const NUM_COUNTERS = 50000
    let prog1 = regtest::new_program(t, "inc1", function() -> integer {
        {
            let mutable i = 0
            while i < NUM_COUNTERS {
                counter::new(fmt::sprint("gophers", i)).inc()
                i += 1
            }
        }
        return 0
    })
    let prog2 = regtest::new_program(t, "inc2", function() -> integer {
        {
            let mutable i_1 = NUM_COUNTERS
            while i_1 < (2 * NUM_COUNTERS) {
                counter::new(fmt::sprint("gophers", i_1)).inc()
                i_1 += 1
            }
        }
        return 0
    })
    let dir = t.temp_dir()
    let now = time::now().utc()
    let prog0 = regtest::new_program(t, "init", function() -> integer {
        return 0
    })
    {
        let (_, err) = regtest::run_prog_as_of(t, dir, now, prog0)
        if err != nil {
            t.fatal(err)
        }
    }
    let wg: sync::WaitGroup = sync::WaitGroup {}
    wg.add(2)
    concurrently { function() {
        defer wg.done()
        {
            let (out, err_1) = regtest::run_prog_as_of(t, dir, now, prog1)
            if err_1 != nil {
                t.errorf("prog1 failed: %v; output:\n%s", err_1, out)
            }
        }
    }() }
    concurrently { function() {
        defer wg.done()
        {
            let (out_1, err_2) = regtest::run_prog_as_of(t, dir, now, prog2)
            if err_2 != nil {
                t.errorf("prog2 failed: %v; output:\n%s", err_2, out_1)
            }
        }
    }() }
    wg.wait()
    let counts = read_counts_for_dir(t, telemetry::new_dir(dir).local_dir())
    {
        let (got, want) = (counts.length(), 2 * NUM_COUNTERS)
        if got != want {
            t.errorf("Got %d counters, want %d", got, want)
        }
    }
    for (name, value) in counts {
        if value != 1 {
            t.errorf("count(%s) = %d, want 1", name, value)
        }
    }
}

function read_counts_for_dir(t: &testing::T, dir: string) -> {string: uint64} {
    let (entries, mutable err) = os::read_dir(dir)
    if err != nil {
        t.fatal(err)
    }
    let mutable count_files: [string] = nil
    for entry in entries {
        if strings::has_suffix(entry.name(), ".count") {
            count_files = count_files.appending(filepath::join(dir, entry.name()))
        }
    }
    if count_files.length() != 1 {
        t.fatalf("found %d count files, want 1; directory contents: %v", count_files.length(), entries)
    }
    let (counters, _, _tmp) = countertest::read_file(count_files[0])
    err = _tmp
    if err != nil {
        t.fatal(err)
    }
    return counters
}
