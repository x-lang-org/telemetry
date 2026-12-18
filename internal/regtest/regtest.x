// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Package regtest provides helpers for end-to-end testing
// involving counter and upload packages.

module regtest

import fmt
import log
import os
import os.exec
import runtime
import runtime.debug
import strings
import testing
import time
import "golang.org/x/telemetry/counter"
import "golang.org/x/telemetry/counter/countertest"
import "golang.org/x/telemetry/internal/counter" as internalcounter
import "golang.org/x/telemetry/internal/telemetry"

const TELEMETRY_DIR_ENV_VAR = "_COUNTERTEST_RUN_TELEMETRY_DIR"
const ASOF_ENV_VAR = "_COUNTERTEST_ASOF"
const ENTRY_POINT_ENV_VAR = "_COUNTERTEST_ENTRYPOINT"

let telemetry_dir_env_var_value = os::getenv(TELEMETRY_DIR_ENV_VAR)
let asof_env_var_value = os::getenv(ASOF_ENV_VAR)
let entry_point_env_var_value = os::getenv(ENTRY_POINT_ENV_VAR)

// Program is a value that can be used to identify a program in the test.
export type Program = string

// NewProgram returns a Program value that can be used to identify a program
// to run by RunProg. The program must be registered with NewProgram before
// the first call to RunProg in the test function.
//
// RunProg runs this binary in a separate process with special environment
// variables that specify the entry point. When this binary runs with the
// environment variables that match the specified name, NewProgram calls
// the given fn and exits with the return value. Note that all the code
// before NewProgram is executed in both the main process and the subprocess.
export function new_program(t: &testing::T, name: string, fn: () -> integer) -> Program {
    if (telemetry_dir_env_var_value != "") and (entry_point_env_var_value == name) {
        fmt::fprintf(os::stderr, "running program %q\n", name)
        if asof_env_var_value != "" {
            let (asof, err) = time::parse(telemetry::DATE_ONLY, asof_env_var_value)
            if err != nil {
                log::fatalf("error parsing asof time %q: %v", asof, err)
            }
            fmt::fprintf(os::stderr, "setting counter time to %s\n", name)
            internalcounter::counter_time = function() -> time::Time {
                return asof
            }
        }
        countertest::open(telemetry_dir_env_var_value)
        os::exit(fn())
    }
    let (test_name, _, _) = strings::cut(t.name(), "/")
    let (mutable registered, ok) = registered_programs[test_name]
    if not ok {
        registered = ({string: boolean})::new()
    }
    if registered[name] {
        t.fatalf("program %q was already registered", name)
    }
    registered[name] = true
    return (name as Program)
}

// NewIncProgram returns a basic program that increments the given counters and
// exits with status 0.
export function new_inc_program(t: &testing::T, name: string, counters: [string]...) -> Program {
    return new_program(t, name, function() -> integer {
        for c in counters {
            counter::inc(c)
        }
        return 0
    })
}

// registeredPrograms stores all registered program names to detect duplicate registrations.
let registered_programs = ({string: {string: boolean}})::new()

// RunProg runs the program prog in a separate process with the specified
// telemetry directory. RunProg can be called multiple times in the same test,
// but all the programs must be registered with NewProgram before the first
// call to RunProg.
export function run_prog(t: &testing::T, telemetry_dir: string, prog: Program) -> ([byte], Error) {
    return run_prog_as_of(t, telemetry_dir, time::Time {}, prog)
}

// RunProgAsOf is like RunProg, but executes the program as of a specific
// counter time.
export function run_prog_as_of(t: &testing::T, telemetry_dir: string, asof: time::Time, prog: Program) -> ([byte], Error) {
    if telemetry_dir_env_var_value != "" {
        fmt::fprintf(os::stderr, "unknown program %q\n %s %s", prog, telemetry_dir_env_var_value, entry_point_env_var_value)
        os::exit(2)
    }
    let (test_name, _, _) = strings::cut(t.name(), "/")
    let (test_bin, err) = os::executable()
    if err != nil {
        return (nil, fmt::errorf("cannot determine the current process's executable name: %v", err))
    }
    let mutable cmd = exec::command(test_bin, "-test.run", fmt::sprintf("^%s$", test_name))
    cmd.env = os::environ().appending_all([TELEMETRY_DIR_ENV_VAR + "=" + telemetry_dir, ENTRY_POINT_ENV_VAR + "=" + (prog as string)])
    if not asof.is_zero() {
        cmd.env = cmd.env.appending(ASOF_ENV_VAR + "=" + asof.format(telemetry::DATE_ONLY))
    }
    return cmd.combined_output()
}

// ProgramInfo returns the go version, program name and version info the
// process would record in its counter file.
export function program_info(t: &testing::T) -> (string, string, string) {
    let (info, ok) = debug::read_build_info()
    if not ok {
        t.fatal("cannot read build info - it's likely this setup is unsupported by the counter package")
    }
    return telemetry::program_info(info)
}

// CreateTestUploadConfig creates a new upload config for the current program,
// permitting the given counters.
export function create_test_upload_config(t: &testing::T, counter_names: [string], stack_counter_names: [string]) -> &telemetry::UploadConfig {
    let (go_version, prog_path, prog_version) = program_info(t)
    let (goos, goarch) = (runtime::GOOS, runtime::GOARCH)
    let mutable program_config = &telemetry::ProgramConfig { name: prog_path, versions: ([string]) { prog_version } }
    for c in counter_names {
        program_config.counters = program_config.counters.appending(telemetry::CounterConfig { name: c, rate: 1 })
    }
    for c_1 in stack_counter_names {
        program_config.stacks = program_config.stacks.appending(telemetry::CounterConfig { name: c_1, rate: 1, depth: 16 })
    }
    return &telemetry::UploadConfig { goos: ([string]) { goos }, goarch: ([string]) { goarch }, sample_rate: 1.0, go_version: ([string]) { go_version }, programs: ([&telemetry::ProgramConfig]) { program_config } }
}
