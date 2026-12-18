// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Package testenv contains helper functions for skipping tests
// based on which tools are present in the environment.

module testenv

import bytes
import fmt
import x.build
import os.exec
import runtime
import sync
import testing
import "golang.org/x/telemetry/internal/telemetry"

// NeedsLocalhostNet skips t if networking does not work for ports opened
// with "localhost".
export function needs_localhost_net(t: testing::TB) {
    when runtime::GOOS is {
        "js" | "wasip1" => {
            t.skipf("Listening on \"localhost\" fails on %s; see https://go.dev/issue/59718", runtime::GOOS)
        }
    }
}

let mutable has_go_once: sync::Once
let mutable has_go_err: Error

// HasGo checks whether the current system has 'go'.
export function has_go() -> Error {
    has_go_once.do(function() {
        let cmd = exec::command("go", "env", "GOROOT")
        let (mutable out, err) = cmd.output()
        if err != nil {
            has_go_err = fmt::errorf("%v: %v", cmd, err)
            return
        }
        out = bytes::trim_space(out)
        if out.length() == 0 {
            has_go_err = fmt::errorf("%v: no GOROOT - incomplete go installation", cmd)
        }
    })
    return has_go_err
}

// NeedsGo skips t if the current system does not have 'go'  or
// cannot run them with exec.Command.
export function needs_go(t: testing::TB) {
    {
        let err = has_go()
        if err != nil {
            t.skipf("skipping test: go is not available - %v", err)
        }
    }
}

// SkipIfUnsupportedPlatform skips test if the current os/arch
// are not support.
export function skip_if_unsupported_platform(t: testing::TB) {
    t.helper()
    if telemetry::DISABLED_ON_PLATFORM {
        t.skip("telemetry is unsupported on this platform")
    }
}

// MustHaveExec checks that the current system can start new processes
// using os.StartProcess or (more commonly) exec.Command.
// If not, MustHaveExec calls t.Skip with an explanation.
export function must_have_exec(t: testing::TB) {
    when runtime::GOOS is {
        "wasip1" | "js" | "ios" => {
            t.skipf("skipping test: may not be able to exec subprocess on %s/%s", runtime::GOOS, runtime::GOARCH)
        }
    }
}

// Go1Point returns the x in Go 1.x.
export function go1_point() -> integer {
    {
        let mutable i = build::default.release_tags.length() - 1
        while i >= 0 {
            let version: integer = 0
            {
                let (_, err) = fmt::sscanf(build::default.release_tags[i], "go1.%d", &version)
                if err != nil {
                    i -= 1
                    continue
                }
            }
            return version
            i -= 1
        }
    }
    panic("bad release tags")
}

// NeedsGo1Point skips t if the Go version used to run the test is older than
// 1.x.
export function needs_go1_point(t: testing::TB, x: integer) {
    if go1_point() < x {
        t.helper()
        t.skipf("running Go version %q is version 1.%d, older than required 1.%d", runtime::version(), go1_point(), x)
    }
}
