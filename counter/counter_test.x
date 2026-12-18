// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module counter_test

import os
import os.exec
import testing
import "golang.org/x/telemetry/counter"
import "golang.org/x/telemetry/internal/telemetry"
import "golang.org/x/telemetry/internal/testenv"

const TELEMETRY_DIR_ENV_VAR = "_COUNTER_TEST_TELEMETRY_DIR"

export function test_main(m: &testing::M) {
    {
        let dir = os::getenv(TELEMETRY_DIR_ENV_VAR)
        if dir != "" {
            telemetry::default = telemetry::new_dir(dir)
            counter::open()
            counter::open_and_rotate()
            os::exit(0)
        }
    }
    os::exit(m.run())
}

export function test_open_api_misuse(t: &testing::T) {
    testenv::skip_if_unsupported_platform(t)
    let (exe, err) = os::executable()
    if err != nil {
        t.fatal(err)
    }
    let mutable cmd = exec::command(exe)
    cmd.env = os::environ().appending(TELEMETRY_DIR_ENV_VAR + "=" + t.temp_dir())
    {
        let err_1 = cmd.run()
        if err_1 == nil {
            t.error("Failed to detect API misuse: no error from calling both Open and OpenAndRotate")
        }
    }
}
