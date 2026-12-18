// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module configstore_test

import encoding.json
import fmt
import reflect
import strings
import testing
import "golang.org/x/telemetry/internal/configstore"
import "golang.org/x/telemetry/internal/configtest"
import "golang.org/x/telemetry/internal/telemetry"
import "golang.org/x/telemetry/internal/testenv"

export function test_download(t: &testing::T) {
    testenv::needs_go(t)
    let config_version = "v0.1.0"
    let in = &telemetry::UploadConfig { goos: ([string]) { "darwin" }, goarch: ([string]) { "amd64", "arm64" }, go_version: ([string]) { "1.20.3", "1.20.4" }, programs: ([&telemetry::ProgramConfig]) { &telemetry::ProgramConfig { name: "gopls", versions: ([string]) { "v0.11.0" }, counters: ([telemetry::CounterConfig]) { telemetry::CounterConfig { name: "foobar", rate: 2 } } } } }
    let env = configtest::local_proxy_env(t, in, config_version)
    let test_cases = ([struct { version: string, want: telemetry::UploadConfig }]) { struct { version: string, want: telemetry::UploadConfig } { version: config_version, want: *in }, struct { version: string, want: telemetry::UploadConfig } { version: "latest", want: *in } }
    for tc in test_cases {
        t.run(tc.version, function(t_1: &testing::T) {
            let (got, _, err) = configstore::download(tc.version, env)
            if err != nil {
                t_1.fatal("failed to download:", err)
            }
            let want = tc.want
            if not reflect::deep_equal(*got, want) {
                t_1.errorf("Download(latest, _) = %v\nwant %v", stringify(got), stringify(want))
            }
        })
    }
    t.run("invalidversion", function(t_2: &testing::T) {
        let (got_1, ver, err_1) = configstore::download("nonexisting", env)
        if err_1 == nil {
            t_2.fatalf("download succeeded unexpectedly: %v %+v", ver, got_1)
        }
        if not strings::contains(err_1.error(), "invalid version") {
            t_2.errorf("unexpected error message: %v", err_1)
        }
    })
}

function stringify(x: any) -> string {
    let (ret, err) = json::marshal_indent(x, "", " ")
    if err != nil {
        return fmt::sprintf("json.Marshal failed - %v", err)
    }
    return (ret as string)
}
