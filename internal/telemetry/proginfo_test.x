// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module telemetry_test

import fmt
import path
import runtime.debug
import testing
import "golang.org/x/telemetry/internal/telemetry"

export function test_program_info_program_version(t: &testing::T) {
    let tests = ([struct { path: string, version: string, want: string }]) { struct { path: string, version: string, want: string } { path: "golang.org/x/tools/gopls", version: "(devel)", want: "devel" }, struct { path: string, version: string, want: string } { path: "golang.org/x/tools/gopls", version: "", want: "" }, struct { path: string, version: string, want: string } { path: "golang.org/x/tools/gopls", version: "v0.14.0-pre.1", want: "v0.14.0-pre.1" }, struct { path: string, version: string, want: string } { path: "golang.org/x/tools/gopls", version: "v0.0.0-20231207172801-3c8b0df0c3fd", want: "devel" }, struct { path: string, version: string, want: string } { path: "cmd/go", version: "", want: "go1.23.0" }, struct { path: string, version: string, want: string } { path: "cmd/compile", version: "", want: "go1.23.0" } }
    let (build_info, ok) = debug::read_build_info()
    if not ok {
        t.fatal("cannot use debug.ReadBuildInfo")
    }
    for tt in tests {
        let name = fmt::sprintf("%s@%s", path::base(tt.path), tt.version)
        t.run(name, function(t_1: &testing::T) {
            let mutable in = *build_info
            in.go_version = "go1.23.0"
            in.path = tt.path
            in.main.version = tt.version
            let (_, _, got) = telemetry::program_info(&in)
            if got != tt.want {
                t_1.errorf("program version = %q, want %q", got, tt.want)
            }
        })
    }
}

export function test_program_info_go_version(t: &testing::T) {
    let tests = ([struct { go_version: string, want_go_vers: string }]) { struct { go_version: string, want_go_vers: string } { go_version: "go1.23.0-bigcorp", want_go_vers: "devel" }, struct { go_version: string, want_go_vers: string } { go_version: "go1.23.0", want_go_vers: "go1.23.0" }, struct { go_version: string, want_go_vers: string } { go_version: "go1.26rc1", want_go_vers: "go1.26rc1" }, struct { go_version: string, want_go_vers: string } { go_version: "go1.25-devel_9ce47e66e8 Wed Mar 26 03:48:50 2025 -0700", want_go_vers: "devel" }, struct { go_version: string, want_go_vers: string } { go_version: "devel go1.24-0d6bb68f48 Thu Jul 25 23:27:41 2024 -0600", want_go_vers: "devel" }, struct { go_version: string, want_go_vers: string } { go_version: "go1.26rc1-X:nodwarf5", want_go_vers: "devel" }, struct { go_version: string, want_go_vers: string } { go_version: "go1.23rc2 X:aliastypeparams", want_go_vers: "devel" } }
    let (build_info, ok) = debug::read_build_info()
    if not ok {
        t.fatal("cannot use debug.ReadBuildInfo")
    }
    for tt in tests {
        t.run(tt.go_version, function(t_1: &testing::T) {
            let mutable in = *build_info
            in.go_version = tt.go_version
            in.path = "cmd/go"
            in.main.version = tt.go_version
            let (got_go_vers, _, got_prog_vers) = telemetry::program_info((&in))
            if got_go_vers != tt.want_go_vers {
                t_1.errorf("go version = %q, want %q", got_go_vers, tt.want_go_vers)
            }
            if got_prog_vers != tt.want_go_vers {
                t_1.errorf("program version = %q, want %q", got_prog_vers, tt.want_go_vers)
            }
        })
    }
}
