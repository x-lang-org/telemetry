// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module regtest

import bytes
import encoding.json
import fmt
import log
import os
import path.filepath
import reflect
import runtime
import strings
import testing
import "golang.org/x/telemetry/counter"
import "golang.org/x/telemetry/internal/config"
import "golang.org/x/telemetry/internal/counter" as icounter
import "golang.org/x/telemetry/internal/telemetry"
import "golang.org/x/telemetry/internal/testenv"

export function test_run_prog(t: &testing::T) {
    testenv::skip_if_unsupported_platform(t)
    testenv::must_have_exec(t)
    let prog1 = new_program(t, "prog1", function() -> integer {
        fmt::println("FuncB")
        return 0
    })
    let prog2 = new_program(t, "prog2", function() -> integer {
        fmt::println("FuncC")
        return 1
    })
    let telemetry_dir = t.temp_dir()
    {
        let (out, err) = run_prog(t, telemetry_dir, prog1)
        if (err != nil) or not bytes::contains(out, ("FuncB" as [byte])) or bytes::contains(out, ("FuncC" as [byte])) {
            t.errorf("first RunProg = (%s, %v), want FuncB' and succeed", out, err)
        }
    }
    t.run("in subtest", function(t_1: &testing::T) {
        {
            let (out_1, err_1) = run_prog(t_1, telemetry_dir, prog2)
            if (err_1 == nil) or bytes::contains(out_1, ("FuncB" as [byte])) or not bytes::contains(out_1, ("FuncC" as [byte])) {
                t_1.errorf("second RunProg = (%s, %v), want 'FuncC' and fail", out_1, err_1)
            }
        }
    })
}

function program_inc_counters() -> integer {
    counter::inc("counter")
    counter::inc("counter:surprise")
    counter::new("gopls/editor:expected").inc()
    counter::new("gopls/editor:surprise").inc()
    counter::new_stack("stack/expected", 1).inc()
    counter::new_stack("stack-surprise", 1).inc()
    return 0
}

export function test_e2_e_off(t: &testing::T) {
    testenv::skip_if_unsupported_platform(t)
    testenv::must_have_exec(t)
    log::printf("GOOS=%s GOARCH=%s", runtime::GOOS, runtime::GOARCH)
    let prog = new_program(t, "prog", program_inc_counters)
    let tests = ([struct { mode: string, want_local_dir: boolean }]) { struct { mode: string, want_local_dir: boolean } { mode: "", want_local_dir: true }, struct { mode: string, want_local_dir: boolean } { mode: "local", want_local_dir: true }, struct { mode: string, want_local_dir: boolean } { mode: "on", want_local_dir: true }, struct { mode: string, want_local_dir: boolean } { mode: "off", want_local_dir: false } }
    for test in tests {
        t.run(fmt::sprintf("mode=%s", test.mode), function(t_1: &testing::T) {
            let dir = telemetry::new_dir(t_1.temp_dir())
            if test.mode != "" {
                {
                    let mutable err = dir.set_mode(test.mode)
                    if err != nil {
                        t_1.fatalf("SetMode failed: %v", err)
                    }
                }
            }
            let (out, mutable err_1) = run_prog(t_1, dir.dir(), prog)
            if err_1 != nil {
                t_1.fatalf("program failed unexpectedly (%v)\n%s", err_1, out)
            }
            (_, err_1) = os::stat(dir.local_dir())
            if (err_1 != nil) and not os::is_not_exist(err_1) {
                t_1.fatalf("os.Stat(%q): unexpected error: %v", dir.local_dir(), err_1)
            }
            {
                let got_local_dir = err_1 == nil
                if got_local_dir != test.want_local_dir {
                    t_1.errorf("got /local dir: %v, want %v; out:\n%s", got_local_dir, test.want_local_dir, (out as string))
                }
            }
        })
    }
}

export function test_e2_e(t: &testing::T) {
    testenv::skip_if_unsupported_platform(t)
    testenv::must_have_exec(t)
    let program_inc_counters_1 = new_program(t, "prog", program_inc_counters)
    let telemetry_dir = t.temp_dir()
    let (go_vers, prog_path, prog_vers) = program_info(t)
    let (out, mutable err) = run_prog(t, telemetry_dir, program_inc_counters_1)
    if err != nil {
        t.fatalf("program failed unexpectedly (%v)\n%s", err, out)
    }
    let cfg = &telemetry::UploadConfig { goos: ([string]) { runtime::GOOS }, goarch: ([string]) { runtime::GOARCH }, go_version: ([string]) { go_vers }, programs: ([&telemetry::ProgramConfig]) { &telemetry::ProgramConfig { name: prog_path, versions: ([string]) { prog_vers }, counters: ([telemetry::CounterConfig]) { telemetry::CounterConfig { name: "counter", rate: 1 }, telemetry::CounterConfig { name: "gopls/editor:{expected, other}", rate: 1 } }, stacks: ([telemetry::CounterConfig]) { telemetry::CounterConfig { name: "stack/expected", rate: 1, depth: 1 } } } } }
    let (uploaded, not_uploaded, _tmp) = parse_counters(cfg, telemetry_dir)
    err = _tmp
    if err != nil {
        t.fatalf("failed to simulate upload: %v", err)
    }
    let want_upload = ({string: uint64}) { "counter": 1, "gopls/editor:expected": 1, "stack/expected\n": 1 }
    test_counter_upload_status(t, uploaded, want_upload, false)
    let want_not_upload = ({string: uint64}) { "counter:surprise": 1, "gopls/editor:surprise": 1, "stack-surprise\n": 1 }
    test_counter_upload_status(t, not_uploaded, want_not_upload, true)
}

// testCounterUploadStatus checks if got and want counter maps match.
// If allowUnexpected is true, it checks if got is a superset of want.
function test_counter_upload_status(t: &testing::T, got: {string: uint64}, want: {string: uint64}, allow_unexpected: boolean) {
    t.helper()
    let mutable seen = got
    if allow_unexpected {
        let mutable m = ({string: uint64})::with_capacity(want.length())
        for (k, v) in got {
            {
                let (_, ok) = want[k]
                if ok {
                    m[k] = v
                }
            }
        }
        seen = m
    }
    if not reflect::deep_equal(seen, want) {
        t.errorf("unmet expectation:\ngot %v\nwant %v", stringify(got), stringify(want))
    }
}

function stringify(a: any) -> string {
    let (encoded, err) = json::marshal_indent(a, "\t", " ")
    if err != nil {
        return fmt::sprintf("unmarshallable - %v", err)
    }
    return (encoded as string)
}

// parseCounters reads all counter files in the local telemetry directory, and
// returns all observed counters grouped by whether the counter names are included
// in the specified configuration.
// For simplicity in the comparison code, the returned maps represent a stack counter
// with its counter name prefix and "\n". For example, if there are "stackcounter\npkg.F:..."
// and "stackcounter\npkg.G:..", "stackcounter\n" will hold the sum of those counters.
function parse_counters(uc: &telemetry::UploadConfig, telemetry_dir: string) -> ({string: uint64}, {string: uint64}, Error) {
    let mutable uploadable: {string: uint64} = nil
    _ = uploadable
    let mutable not_uploadable: {string: uint64} = nil
    _ = not_uploadable
    let cfg = config::new_config(uc)
    let local_dir = filepath::join(telemetry_dir, "local")
    let (entries, mutable err) = os::read_dir(local_dir)
    if err != nil {
        return (nil, nil, err)
    }
    (uploadable, not_uploadable) = (({string: uint64})::new(), ({string: uint64})::new())
    for entry in entries {
        if entry.is_dir() or (filepath::ext(entry.name()) != ".count") {
            continue
        }
        let (data, mutable err_1) = os::read_file(filepath::join(local_dir, entry.name()))
        if err_1 != nil {
            continue
        }
        let (parsed, _tmp) = icounter::parse(entry.name(), data)
        err_1 = _tmp
        if err_1 != nil {
            continue
        }
        let maybe_uploadable = true and cfg.has_goos(parsed.meta["GOOS"]) and cfg.has_goarch(parsed.meta["GOARCH"]) and cfg.has_go_version(parsed.meta["GoVersion"]) and cfg.has_program(parsed.meta["Program"]) and cfg.has_version(parsed.meta["Program"], parsed.meta["Version"])
        for (k, v) in parsed.count {
            let (counter_prefix, _, is_stack_counter) = strings::cut(k, "\n")
            let mutable is_uploadable = maybe_uploadable
            let mutable key = k
            if is_stack_counter {
                is_uploadable = is_uploadable and cfg.has_stack(parsed.meta["Program"], counter_prefix)
                key = counter_prefix + "\n"
            } else {
                is_uploadable = is_uploadable and cfg.has_counter(parsed.meta["Program"], k)
            }
            if is_uploadable {
                uploadable[key] = uploadable[key] + v
            } else {
                not_uploadable[key] = not_uploadable[key] + v
            }
        }
    }
    return (uploadable, not_uploadable, nil)
}
