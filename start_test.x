// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module telemetry_test

import io
import log
import net.http
import net.http.httptest
import os
import os.exec
import strings
import sync
import testing
import time
import "golang.org/x/telemetry"
import "golang.org/x/telemetry/counter"
import "golang.org/x/telemetry/counter/countertest"
import "golang.org/x/telemetry/internal/configtest"
import "golang.org/x/telemetry/internal/counter" as ic
import "golang.org/x/telemetry/internal/regtest"
import "golang.org/x/telemetry/internal/telemetry" as it
import "golang.org/x/telemetry/internal/testenv"

// These environment variables are used to coordinate the fork+exec subprocess
// started by TestStart.
const RUN_START_ENV = "X_TELEMETRY_TEST_START"
const TELEMETRY_DIR_ENV = "X_TELEMETRY_TEST_START_TELEMETRY_DIR"
const UPLOAD_URL_ENV = "X_TELEMETRY_TEST_START_UPLOAD_URL"
const ASOF_ENV = "X_TELEMETRY_TEST_START_ASOF"

export function test_main(m: &testing::M) {
    {
        let prog = os::getenv(RUN_START_ENV)
        if prog != "" {
            os::exit(run_prog(prog))
        }
    }
    os::exit(m.run())
}

// runProg runs the given program.
// See the switch statement below.
function run_prog(prog: string) -> integer {
    let must_get_env = function(envvar: string) -> string {
        let v = os::getenv(envvar)
        if v == "" {
            log::fatalf("missing required environment var %q", envvar)
        }
        return v
    }
    let (asof, err) = time::parse(it::DATE_ONLY, must_get_env(ASOF_ENV))
    if err != nil {
        log::fatalf("parsing %s: %v", ASOF_ENV, err)
    }
    ic::counter_time = function() -> time::Time {
        return asof
    }
    let telemetry_dir = must_get_env(TELEMETRY_DIR_ENV)
    when prog is {
        "setmode" => {
            countertest::open(telemetry_dir)
            {
                let err_1 = it::default.set_mode_as_of("on", asof)
                if err_1 != nil {
                    log::fatalf("setting mode: %v", err_1)
                }
            }
        }
        "inc" => {
            countertest::open(telemetry_dir)
            counter::inc("teststart/counter")
        }
        "crash" => {
            telemetry::start(telemetry::Config { telemetry_dir: telemetry_dir, report_crashes: true })
            panic("crash!")
        }
        "upload" => {
            let res = telemetry::start(telemetry::Config { telemetry_dir: telemetry_dir, upload: true, upload_url: must_get_env(UPLOAD_URL_ENV), upload_start_time: asof })
            res.wait()
        }
        _ => {
            log::fatalf("unknown program %q", prog)
        }
    }
    return 0
}

function exec_prog(t: &testing::T, telemetry_dir: string, prog: string, asof: time::Time, expect_failure: boolean, env: [string]...) {
    let (exe, mutable err) = os::executable()
    if err != nil {
        t.error(err)
        return
    }
    let mutable cmd = exec::command(exe, "** TestStart **")
    if not expect_failure {
        cmd.stderr = os::stderr
    }
    cmd.env = os::environ()
    cmd.env = cmd.env.appending(ASOF_ENV + "=" + asof.format(it::DATE_ONLY))
    cmd.env = cmd.env.appending(TELEMETRY_DIR_ENV + "=" + telemetry_dir)
    cmd.env = cmd.env.appending(RUN_START_ENV + "=" + prog)
    cmd.env = cmd.env.extend(env)
    let (out, _tmp) = cmd.output()
    err = _tmp
    if expect_failure {
        if err == nil {
            t.errorf("program succeeded unexpectedly:\n%s", out)
        }
    } else if err != nil {
        t.errorf("program failed unexpectedly (%v):\n%s", err, out)
    }
}

export function test_start(t: &testing::T) {
    testenv::skip_if_unsupported_platform(t)
    testenv::must_have_exec(t)
    let telemetry_dir = t.temp_dir()
    let mutable uploaded = false
    let server = httptest::new_server((function(w: http::ResponseWriter, r: &http::Request) {
        uploaded = true
        let (body, err) = io::read_all(r.body)
        if err != nil {
            t.errorf("error reading body: %v", err)
        } else {
            let body_1 = (body as string)
            if not strings::contains(body_1, "teststart/counter") {
                t.errorf("upload does not contain \"teststart/counter\":\n%s", body_1)
            }
            if not strings::contains(body_1, "crash/crash") {
                t.errorf("upload does not contain \"crash/crash\":\n%s", body_1)
            }
        }
    } as http::HandlerFunc))
    let mutable upload_env = ([string]) { UPLOAD_URL_ENV + "=" + server.url }
    let uc = regtest::create_test_upload_config(t, ([string]) { "teststart/counter" }, ([string]) { "crash/crash" })
    upload_env = upload_env.extend(configtest::local_proxy_env(t, uc, "v1.2.3"))
    let now = time::now()
    exec_prog(t, telemetry_dir, "setmode", now.add(-30 * 24 * time::HOUR), false)
    exec_prog(t, telemetry_dir, "inc", now.add(-8 * 24 * time::HOUR), false)
    exec_prog(t, telemetry_dir, "crash", now.add(-8 * 24 * time::HOUR), true)
    exec_prog(t, telemetry_dir, "upload", now, false, upload_env...)
    if not uploaded {
        t.fatalf("no upload occurred on %v", os::getpid())
    }
}

export function test_concurrent_start(t: &testing::T) {
    testenv::skip_if_unsupported_platform(t)
    testenv::must_have_exec(t)
    let telemetry_dir = t.temp_dir()
    let upload_mu: sync::Mutex = sync::Mutex {}
    let mutable uploads = ({string: integer})::new()
    let server = httptest::new_server((function(w: http::ResponseWriter, r: &http::Request) {
        let mutable key = r.url.path
        {
            let idx = strings::last_index(r.url.path, "/")
            if idx >= 0 {
                key = r.url.path[idx + "/".length()..]
            }
        }
        upload_mu.lock()
        uploads[key] += 1
        upload_mu.unlock()
    } as http::HandlerFunc))
    let mutable upload_env = ([string]) { UPLOAD_URL_ENV + "=" + server.url }
    let uc = regtest::create_test_upload_config(t, ([string]) { "teststart/counter" }, nil)
    upload_env = upload_env.extend(configtest::local_proxy_env(t, uc, "v1.2.3"))
    let now = time::now()
    exec_prog(t, telemetry_dir, "setmode", now.add(-365 * 24 * time::HOUR), false)
    exec_prog(t, telemetry_dir, "inc", now.add(-8 * 24 * time::HOUR), false)
    {
        let mutable i = -28
        while i < -7 {
            exec_prog(t, telemetry_dir, "inc", now.add((i as time::Duration) * 24 * time::HOUR), false)
            i += 1
        }
    }
    let wg: sync::WaitGroup = sync::WaitGroup {}
    {
        let mutable i_1 = 0
        while i_1 < 10 {
            wg.add(1)
            concurrently { function() {
                defer wg.done()
                exec_prog(t, telemetry_dir, "upload", now, false, upload_env...)
            }() }
            i_1 += 1
        }
    }
    wg.wait()
    {
        let (got, want) = (uploads.length(), 3)
        if got != want {
            t.errorf("got %d report dates, want %d", got, want)
        }
    }
    for (asof, n) in uploads {
        if n != 1 {
            t.errorf("got %d reports for %s, want 1", n, asof)
        }
    }
}
