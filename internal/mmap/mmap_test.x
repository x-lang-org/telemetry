// Copyright 2024 The Go Authors.  All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module mmap_test

import fmt
import log
import os
import os.exec
import path.filepath
import runtime
import sync
import sync.atomic
import testing
import unsafe
import "golang.org/x/telemetry/internal/counter"
import "golang.org/x/telemetry/internal/mmap"
import "golang.org/x/telemetry/internal/testenv"

// If the sharedFileEnv environment variable is set,
// increment an atomic value in that file rather than
// run the test.
const SHARED_FILE_ENV = "MMAP_TEST_SHARED_FILE"

export function test_main(m: &testing::M) {
    {
        let name = os::getenv(SHARED_FILE_ENV)
        if name != "" {
            let (_, mapping, err) = open_mapped(name)
            if err != nil {
                log::fatalf("openMapped failed: %v", err)
            }
            let v = (((&mapping.data[0]) as unsafe::Pointer) as (&atomic::Uint64))
            v.add(1)
            os::exit(0)
        }
    }
    os::exit(m.run())
}

function open_mapped(name: string) -> (&os::File, &mmap::Data, Error) {
    let (f, mutable err) = os::open_file(name, os::O_RDWR | os::O_CREATE, 0666)
    if err != nil {
        return (nil, nil, fmt::errorf("open failed: %v", err))
    }
    let (data, _tmp) = mmap::mmap(f)
    err = _tmp
    if err != nil {
        return (nil, nil, fmt::errorf("Mmap failed: %v", err))
    }
    return (f, data, nil)
}

// Via golang/go#68389 and golang/go#68458, we learned that 64-bit atomics were
// unreliable on linux/arm in Go 1.21. This was fixed in
// https://go.dev/cl/525637, but only for ARMv7 and later.
function skip_if_linux_arm(t: &testing::T) {
    if (runtime::GOOS == "linux") and (runtime::GOARCH == "arm") {
        t.skipf("64-bit atomics may not work on linux/arm")
    }
}

export function test_shared_memory(t: &testing::T) {
    testenv::skip_if_unsupported_platform(t)
    skip_if_linux_arm(t)
    let dir = t.temp_dir()
    let name = filepath::join(dir, "shared.count")
    let zero: [byte; 8] = ([byte; 8])::zero()
    {
        let mutable err = os::write_file(name, zero[..], 0666)
        if err != nil {
            t.fatal(err)
        }
    }
    let (exe, mutable err_1) = os::executable()
    if err_1 != nil {
        t.fatal(err_1)
    }
    const CONCURRENCY = 100
    let wg: sync::WaitGroup = sync::WaitGroup {}
    let env = os::environ().appending(SHARED_FILE_ENV + "=" + name)
    {
        let mutable i = 0
        while i < CONCURRENCY {
            let mutable i_1 = i
            wg.add(1)
            concurrently { function() {
                defer wg.done()
                let mutable cmd = exec::command(exe)
                cmd.env = env
                {
                    let err_2 = cmd.run()
                    if err_2 != nil {
                        t.errorf("subcommand #%d failed: %v", i_1, err_2)
                    }
                }
            }() }
            i += 1
        }
    }
    wg.wait()
    let (data, _tmp) = counter::read_mapped(name)
    err_1 = _tmp
    if err_1 != nil {
        t.fatalf("final read failed: %v", err_1)
    }
    let v = (((&data[0]) as unsafe::Pointer) as (&atomic::Uint64))
    {
        let got = v.load()
        if got != CONCURRENCY {
            t.errorf("incremented %d times, want %d", got, CONCURRENCY)
        }
    }
}

export function test_multiple_maps(t: &testing::T) {
    testenv::skip_if_unsupported_platform(t)
    skip_if_linux_arm(t)
    let dir = t.temp_dir()
    let name = filepath::join(dir, "shared.count")
    let zero: [byte; 8] = ([byte; 8])::zero()
    {
        let err = os::write_file(name, zero[..], 0666)
        if err != nil {
            t.fatal(err)
        }
    }
    let mutable mappings: [&mmap::Data] = nil
    let mutable values: [&atomic::Uint64] = nil
    const N_MAPS = 3
    {
        let mutable i = 0
        while i < N_MAPS {
            let (f, mapping, err_1) = open_mapped(name)
            if err_1 != nil {
                t.fatal(err_1)
            }
            mappings = mappings.appending(mapping)
            let mutable i_1 = i
            defer function() {
                if i_1 > 0 {
                    mmap::munmap(mapping)
                }
                f.close()
            }()
            values = values.appending((((&mapping.data[0]) as unsafe::Pointer) as (&atomic::Uint64)))
            i += 1
        }
    }
    let wg: sync::WaitGroup = sync::WaitGroup {}
    const N_ADDS = 100
    for v in values {
        let v_1 = v
        wg.add(1)
        concurrently { function() {
            defer wg.done()
            {
                let mutable i_2 = 0
                while i_2 < 100 {
                    v_1.add(1)
                    i_2 += 1
                }
            }
        }() }
    }
    wg.wait()
    for (i_3, v_2) in values {
        {
            let (got, want) = (v_2.load(), ((N_MAPS * N_ADDS) as uint64))
            if got != want {
                t.errorf("counter %d has value %d, want %d", i_3, got, want)
            }
        }
    }
    mmap::munmap(mappings[0])
    for (i_4, v_3) in values[1..] {
        {
            let (got_1, want_1) = (v_3.load(), ((N_MAPS * N_ADDS) as uint64))
            if got_1 != want_1 {
                t.errorf("counter %d has value %d, want %d", i_4, got_1, want_1)
            }
        }
    }
}
