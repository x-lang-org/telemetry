// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module upload_test

import bytes
import encoding.json
import fmt
import net.http
import net.http.httptest
import os
import path.filepath
import regexp
import runtime
import strings
import sync
import testing
import time
import "golang.org/x/telemetry/counter"
import "golang.org/x/telemetry/internal/configstore"
import "golang.org/x/telemetry/internal/configtest"
import "golang.org/x/telemetry/internal/regtest"
import "golang.org/x/telemetry/internal/telemetry"
import "golang.org/x/telemetry/internal/testenv"
import "golang.org/x/telemetry/internal/upload"

// runConfig sets up an upload environment for the provided test, with a
// fake proxy allowing the given counters, and a fake upload server.
//
// The returned RunConfig is ready to pass to Run to upload the given
// directory. The second return is a function to fetch all uploaded reports.
//
// For convenience, runConfig also sets the mode in telemetryDir to "on",
// back-dated to a time in the past. Callers that want to run the upload with a
// different mode can reset as necessary.
//
// All associated resources are cleaned up with t.Clean.
function run_config(t: &testing::T, telemetry_dir: string, counters: [string], stack_counters: [string]) -> (upload::RunConfig, () -> [[byte]]) {
    t.helper()
    {
        let err = telemetry::new_dir(telemetry_dir).set_mode_as_of("on", time::now().add(-365 * 24 * time::HOUR))
        if err != nil {
            t.fatal(err)
        }
    }
    let (srv, uploaded) = upload::create_test_upload_server(t)
    let uc = upload::create_test_upload_config(t, counters, stack_counters)
    let env = configtest::local_proxy_env(t, uc, "v1.2.3")
    return (upload::RunConfig { telemetry_dir: telemetry_dir, upload_url: srv.url, log_writer: TestWriter { prefix: "", t: t }, env: env }, uploaded)
}

// testWriter is an io.Writer wrapping t.Log.
struct TestWriter {
    prefix: string,
    t: &testing::T,
}

export function (w: TestWriter).write(p: [byte]) -> (integer, Error) {
    w.t.log(w.prefix + strings::trim_suffix((p as string), "\n"))
    return (p.length(), nil)
}

export function test_run_basic(t: &testing::T) {
    testenv::skip_if_unsupported_platform(t)
    let prog = regtest::new_program(t, "prog", function() -> integer {
        counter::inc("knownCounter")
        counter::inc("unknownCounter")
        counter::new_stack("aStack", 4).inc()
        return 0
    })
    let telemetry_dir = t.temp_dir()
    {
        let (out, mutable err) = regtest::run_prog_as_of(t, telemetry_dir, time::now().add(-8 * 24 * time::HOUR), prog)
        if err != nil {
            t.fatalf("failed to run program: %s", out)
        }
    }
    check_telemetry_files(t, telemetry_dir, TelemetryFiles { counter_files: 1 })
    let log_name = filepath::join(telemetry_dir, "debug")
    let mutable err_1 = os::write_file(log_name, nil, 0666)
    if err_1 != nil {
        t.fatal(err_1)
    }
    let (cfg, get_uploads) = run_config(t, telemetry_dir, ([string]) { "knownCounter", "aStack" }, nil)
    {
        let mutable err_2 = upload::run(cfg)
        if err_2 != nil {
            t.fatal(err_2)
        }
    }
    check_telemetry_files(t, telemetry_dir, TelemetryFiles { local_reports: 1, uploaded_reports: 1 })
    let uploads = get_uploads()
    if uploads.length() != 1 {
        t.fatalf("got %d uploads, want 1", uploads.length())
    }
    let got: telemetry::Report = telemetry::Report {}
    {
        let mutable err_3 = json::unmarshal(uploads[0], &got)
        if err_3 != nil {
            t.fatal(err_3)
        }
    }
    if got.week == "" {
        t.errorf("Uploaded report missing Week field:\n%s", uploads[0])
    }
    if got.programs.length() != 1 {
        t.fatalf("got %d uploaded programs, want 1", got.programs.length())
    }
    let got_program = got.programs[0]
    let mutable want_program = "upload.test"
    let mutable want_version = ""
    if testenv::go1_point() >= 24 {
        want_program = "golang.org/x/telemetry/internal/upload.test"
        want_version = "devel"
    }
    let want = telemetry::Report { week: got.week, x: got.x, programs: ([&telemetry::ProgramReport]) { &telemetry::ProgramReport { program: want_program, version: want_version, go_version: got_program.go_version, goos: runtime::GOOS, goarch: runtime::GOARCH, counters: ({string: int64}) { "knownCounter": 1 }, stacks: ({string: int64})::new() } }, config: "v1.2.3" }
    let (got_formatted, _tmp) = json::marshal_indent(got, "", "\t")
    err_1 = _tmp
    if err_1 != nil {
        t.fatal(err_1)
    }
    let (want_formatted, _tmp_1) = json::marshal_indent(want, "", "\t")
    err_1 = _tmp_1
    if err_1 != nil {
        t.fatal(err_1)
    }
    {
        let (got_1, want_1) = ((got_formatted as string), (want_formatted as string))
        if got_1 != want_1 {
            t.errorf("Mismatching uploaded report:\ngot:\n%s\nwant:\n%s", got_1, want_1)
        }
    }
}

struct TelemetryFiles {
    counter_files: integer,
    local_reports: integer,
    unuploaded_reports: integer,
    uploaded_reports: integer,
}

// checkTelemetryFiles checks that the state of telemetryDir matches the
// desired telemetryFiles.
function check_telemetry_files(t: &testing::T, telemetry_dir: string, want: TelemetryFiles) {
    t.helper()
    let dir = telemetry::new_dir(telemetry_dir)
    let count_files = function(dir_1: string, pattern: string) -> integer {
        let mutable count = 0
        let (fis, mutable err) = os::read_dir(dir_1)
        if err != nil {
            return 0
        }
        let (re, _tmp) = regexp::compile(pattern)
        err = _tmp
        if err != nil {
            t.fatal(err)
        }
        for fi in fis {
            if re.match_string(fi.name()) {
                count += 1
            }
        }
        return count
    }
    let got = TelemetryFiles { counter_files: count_files(dir.local_dir(), "\\.v1\\.count"), local_reports: count_files(dir.local_dir(), "^local\\..*\\.json$"), unuploaded_reports: count_files(dir.local_dir(), "^[0-9].*\\.json$"), uploaded_reports: count_files(dir.upload_dir(), "^[0-9].*\\.json$") }
    if got != want {
        t.errorf("got telemetry files %+v, want %+v", got, want)
    }
}

export function test_run_retries(t: &testing::T) {
    testenv::skip_if_unsupported_platform(t)
    let prog = regtest::new_inc_program(t, "prog", "counter")
    let tests = ([struct { initial_status: integer, initial_files: TelemetryFiles, files_after_retry: TelemetryFiles }]) { struct { initial_status: integer, initial_files: TelemetryFiles, files_after_retry: TelemetryFiles } { initial_status: http::STATUS_OK, initial_files: TelemetryFiles { local_reports: 1, uploaded_reports: 1 }, files_after_retry: TelemetryFiles { local_reports: 1, uploaded_reports: 1 } }, struct { initial_status: integer, initial_files: TelemetryFiles, files_after_retry: TelemetryFiles } { initial_status: http::STATUS_BAD_REQUEST, initial_files: TelemetryFiles { local_reports: 1 }, files_after_retry: TelemetryFiles { local_reports: 1 } }, struct { initial_status: integer, initial_files: TelemetryFiles, files_after_retry: TelemetryFiles } { initial_status: http::STATUS_INTERNAL_SERVER_ERROR, initial_files: TelemetryFiles { local_reports: 1, unuploaded_reports: 1 }, files_after_retry: TelemetryFiles { local_reports: 1, uploaded_reports: 1 } } }
    for test in tests {
        t.run(fmt::sprint(test.initial_status), function(t_1: &testing::T) {
            let telemetry_dir = t_1.temp_dir()
            {
                let (out, err) = regtest::run_prog_as_of(t_1, telemetry_dir, time::now().add(-8 * 24 * time::HOUR), prog)
                if err != nil {
                    t_1.fatalf("failed to run program: %s", out)
                }
            }
            let srv = httptest::new_server((function(w: http::ResponseWriter, r: &http::Request) {
                w.write_header(test.initial_status)
            } as http::HandlerFunc))
            t_1.cleanup(srv.close)
            let dir = telemetry::new_dir(telemetry_dir)
            {
                let err_1 = dir.set_mode_as_of("on", time::now().add(-365 * 24 * time::HOUR))
                if err_1 != nil {
                    t_1.fatal(err_1)
                }
            }
            let uc = upload::create_test_upload_config(t_1, ([string]) { "counter" }, nil)
            let env = configtest::local_proxy_env(t_1, uc, "v1.2.3")
            let bad_cfg = upload::RunConfig { telemetry_dir: telemetry_dir, upload_url: srv.url, env: env }
            {
                let err_2 = upload::run(bad_cfg)
                if err_2 != nil {
                    t_1.fatal(err_2)
                }
            }
            check_telemetry_files(t_1, telemetry_dir, test.initial_files)
            let (good_cfg, _) = run_config(t_1, telemetry_dir, ([string]) { "counter" }, nil)
            {
                let err_3 = upload::run(good_cfg)
                if err_3 != nil {
                    t_1.fatal(err_3)
                }
            }
            check_telemetry_files(t_1, telemetry_dir, test.files_after_retry)
        })
    }
}

export function test_run_multiple_uploads(t: &testing::T) {
    testenv::skip_if_unsupported_platform(t)
    let prog = regtest::new_inc_program(t, "prog", "counter1")
    let telemetry_dir = t.temp_dir()
    let asof1 = time::now().add(-15 * 24 * time::HOUR)
    {
        let (out, err) = regtest::run_prog_as_of(t, telemetry_dir, asof1, prog)
        if err != nil {
            t.fatalf("failed to run program: %s", out)
        }
    }
    let asof2 = time::now().add(-8 * 24 * time::HOUR)
    {
        let (out_1, err_1) = regtest::run_prog_as_of(t, telemetry_dir, asof2, prog)
        if err_1 != nil {
            t.fatalf("failed to run program: %s", out_1)
        }
    }
    let (cfg, get_uploads) = run_config(t, telemetry_dir, ([string]) { "counter1", "counter2" }, nil)
    {
        let err_2 = upload::run(cfg)
        if err_2 != nil {
            t.fatal(err_2)
        }
    }
    let uploads = get_uploads()
    {
        let (got, want) = (uploads.length(), 2)
        if got != want {
            t.fatalf("got %d uploads, want %d", got, want)
        }
    }
    for upload_1 in uploads {
        let report = (upload_1 as string)
        if not strings::contains(report, "counter1") {
            t.errorf("Didn't get an upload for counter1. Report:\n%s", report)
        }
    }
}

export function test_run_empty_upload(t: &testing::T) {
    testenv::skip_if_unsupported_platform(t)
    let prog1 = regtest::new_inc_program(t, "prog1")
    let prog2 = regtest::new_inc_program(t, "prog2", "week2")
    let telemetry_dir = t.temp_dir()
    let asof1 = time::now().add(-15 * 24 * time::HOUR)
    {
        let (out, err) = regtest::run_prog_as_of(t, telemetry_dir, asof1, prog1)
        if err != nil {
            t.fatalf("failed to run program: %s", out)
        }
    }
    let asof2 = time::now().add(-8 * 24 * time::HOUR)
    {
        let (out_1, err_1) = regtest::run_prog_as_of(t, telemetry_dir, asof2, prog2)
        if err_1 != nil {
            t.fatalf("failed to run program: %s", out_1)
        }
    }
    let (cfg, get_uploads) = run_config(t, telemetry_dir, ([string]) { "week1", "week2" }, nil)
    {
        let err_2 = upload::run(cfg)
        if err_2 != nil {
            t.fatal(err_2)
        }
    }
    let uploads = get_uploads()
    {
        let (got, want) = (uploads.length(), 1)
        if got != want {
            t.fatalf("got %d uploads, want %d", got, want)
        }
    }
    for upload_1 in uploads {
        let report = (upload_1 as string)
        if not strings::contains(report, "week2") {
            t.errorf("Didn't get an upload for week2. Report:\n%s", report)
        }
    }
}

export function test_run_missing_date(t: &testing::T) {
    testenv::skip_if_unsupported_platform(t)
    let prog = regtest::new_inc_program(t, "prog", "counter")
    let telemetry_dir = t.temp_dir()
    let asof1 = time::now().add(-15 * 24 * time::HOUR)
    {
        let (out, mutable err) = regtest::run_prog_as_of(t, telemetry_dir, asof1, prog)
        if err != nil {
            t.fatalf("failed to run program: %s", out)
        }
    }
    {
        let local_dir = telemetry::new_dir(telemetry_dir).local_dir()
        let (fis, mutable err_1) = os::read_dir(local_dir)
        if err_1 != nil {
            t.fatal(err_1)
        }
        let mutable count_files: [string] = nil
        for fi in fis {
            if strings::has_suffix(fi.name(), ".v1.count") {
                count_files = count_files.appending(filepath::join(local_dir, fi.name()))
            }
        }
        if count_files.length() != 1 {
            t.fatalf("after first RunProgAsOf, found %d count files, want 1", count_files.length())
        }
        let count_file = count_files[0]
        let (data, _tmp) = os::read_file(count_file)
        err_1 = _tmp
        if err_1 != nil {
            t.fatal(err_1)
        }
        let corrupted = bytes::replace(data, ("TimeBegin:" as [byte]), ("TimxBegin:" as [byte]), 1)
        {
            let mutable err_2 = os::write_file(count_file, corrupted, 0666)
            if err_2 != nil {
                t.fatal(err_2)
            }
        }
    }
    let asof2 = time::now().add(-8 * 24 * time::HOUR)
    {
        let (out_1, mutable err_3) = regtest::run_prog_as_of(t, telemetry_dir, asof2, prog)
        if err_3 != nil {
            t.fatalf("failed to run program: %s", out_1)
        }
    }
    let (cfg, get_uploads) = run_config(t, telemetry_dir, ([string]) { "counter" }, nil)
    {
        let mutable err_4 = upload::run(cfg)
        if err_4 != nil {
            t.fatal(err_4)
        }
    }
    let uploads = get_uploads()
    {
        let (got, want) = (uploads.length(), 1)
        if got != want {
            t.fatalf("got %d uploads, want %d", got, want)
        }
    }
    let report = (uploads[0] as string)
    if not strings::contains(report, "counter") {
        t.errorf("Didn't get an upload for counter. Report:\n%s", report)
    }
}

export function test_run_mode_handling(t: &testing::T) {
    testenv::skip_if_unsupported_platform(t)
    let prog = regtest::new_inc_program(t, "prog1", "counter")
    let tests = ([struct { mode: string, want_config_downloads: int64, want_uploads: integer }]) { struct { mode: string, want_config_downloads: int64, want_uploads: integer } { mode: "off", want_config_downloads: 0, want_uploads: 0 }, struct { mode: string, want_config_downloads: int64, want_uploads: integer } { mode: "local", want_config_downloads: 0, want_uploads: 0 }, struct { mode: string, want_config_downloads: int64, want_uploads: integer } { mode: "on", want_config_downloads: 1, want_uploads: 1 } }
    for test in tests {
        t.run(test.mode, function(t_1: &testing::T) {
            let telemetry_dir = t_1.temp_dir()
            let now = time::now()
            let asof1 = now.add(-15 * 24 * time::HOUR)
            {
                let (out, err) = regtest::run_prog_as_of(t_1, telemetry_dir, asof1, prog)
                if err != nil {
                    t_1.fatalf("failed to run program: %s", out)
                }
            }
            let asof2 = now.add(-8 * 24 * time::HOUR)
            {
                let (out_1, err_1) = regtest::run_prog_as_of(t_1, telemetry_dir, asof2, prog)
                if err_1 != nil {
                    t_1.fatalf("failed to run program: %s", out_1)
                }
            }
            let (cfg, get_uploads) = run_config(t_1, telemetry_dir, ([string]) { "counter" }, nil)
            {
                let err_2 = telemetry::new_dir(telemetry_dir).set_mode_as_of(test.mode, now.add(-10 * 24 * time::HOUR))
                if err_2 != nil {
                    t_1.fatal(err_2)
                }
            }
            let downloads_before = configstore::downloads()
            {
                let err_3 = upload::run(cfg)
                if err_3 != nil {
                    t_1.fatal(err_3)
                }
            }
            {
                let got = configstore::downloads() - downloads_before
                if got != test.want_config_downloads {
                    t_1.errorf("configstore.Download called: %v, want %v", got, test.want_config_downloads)
                }
            }
            let uploads = get_uploads()
            {
                let got_uploads = uploads.length()
                if got_uploads != test.want_uploads {
                    t_1.fatalf("got %d uploads, want %d", got_uploads, test.want_uploads)
                }
            }
        })
    }
}

export function test_run_debug_log(t: &testing::T) {
    testenv::skip_if_unsupported_platform(t)
    let prog = regtest::new_inc_program(t, "prog1", "counter")
    let tests = ([struct { name: string, setup: (t: &testing::T) -> (string, Error), want_debug_logs: integer, want_uploads: integer }]) { struct { name: string, setup: (t: &testing::T) -> (string, Error), want_debug_logs: integer, want_uploads: integer } { name: "valid", setup: function(t_1: &testing::T) -> (string, Error) {
        let mutable user_config_dir = "user config"
        if runtime::GOOS == "windows" {
            user_config_dir = "userconfig"
        }
        let telemetry_dir = filepath::join(t_1.temp_dir(), user_config_dir)
        return (telemetry_dir, os::mkdir_all(filepath::join(telemetry_dir, "debug"), 0755))
    }, want_debug_logs: 1, want_uploads: 1 }, struct { name: string, setup: (t: &testing::T) -> (string, Error), want_debug_logs: integer, want_uploads: integer } { name: "nodebug", setup: function(t_2: &testing::T) -> (string, Error) {
        return (t_2.temp_dir(), nil)
    }, want_uploads: 1 }, struct { name: string, setup: (t: &testing::T) -> (string, Error), want_debug_logs: integer, want_uploads: integer } { name: "not a directory", setup: function(t_3: &testing::T) -> (string, Error) {
        let telemetry_dir_1 = t_3.temp_dir()
        return (telemetry_dir_1, os::write_file(filepath::join(telemetry_dir_1, "debug"), nil, 0666))
    }, want_uploads: 1 } }
    for test in tests {
        t.run(test.name, function(t_4: &testing::T) {
            let (telemetry_dir_2, err) = test.setup(t_4)
            if err != nil {
                t_4.fatalf("failed to configure the telemetry and debug directories: %v", err)
            }
            let now = time::now()
            let asof = now.add(-8 * 24 * time::HOUR)
            {
                let (out, err_1) = regtest::run_prog_as_of(t_4, telemetry_dir_2, asof, prog)
                if err_1 != nil {
                    t_4.fatalf("failed to run program: %s", out)
                }
            }
            let (cfg, get_uploads) = run_config(t_4, telemetry_dir_2, ([string]) { "counter" }, nil)
            {
                let err_2 = upload::run(cfg)
                if err_2 != nil {
                    t_4.fatal(err_2)
                }
            }
            let uploads = get_uploads()
            {
                let got_uploads = uploads.length()
                if got_uploads != test.want_uploads {
                    t_4.errorf("got %d uploads, want %d", got_uploads, test.want_uploads)
                }
            }
            let debug_logs = get_debug_logs(t_4, filepath::join(telemetry_dir_2, "debug"))
            {
                let got_debug_logs = debug_logs.length()
                if got_debug_logs != test.want_debug_logs {
                    t_4.fatalf("got %d debug logs, want %d", got_debug_logs, test.want_debug_logs)
                }
            }
        })
    }
}

export function test_run_concurrent(t: &testing::T) {
    testenv::skip_if_unsupported_platform(t)
    let prog = regtest::new_inc_program(t, "prog1", "counter")
    let telemetry_dir = t.temp_dir()
    let now = time::now().utc()
    let mutable inc_count = 0
    {
        let mutable i = -21
        while i < -7 {
            inc_count += 1
            let asof = now.add((i as time::Duration) * 24 * time::HOUR)
            {
                let (out, err) = regtest::run_prog_as_of(t, telemetry_dir, asof, prog)
                if err != nil {
                    t.fatalf("failed to run program: %s", out)
                }
            }
            i += 1
        }
    }
    let (mutable cfg, get_uploads) = run_config(t, telemetry_dir, ([string]) { "counter" }, nil)
    cfg.start_time = now
    let wg: sync::WaitGroup = sync::WaitGroup {}
    {
        let mutable i_1 = 0
        while i_1 < 5 {
            let mutable i_2 = i_1
            wg.add(1)
            let mutable cfg2 = cfg
            cfg2.log_writer = TestWriter { prefix: fmt::sprintf("uploader #%d: ", i_2), t: t }
            concurrently { function() {
                defer wg.done()
                {
                    let err_1 = upload::run(cfg2)
                    if err_1 != nil {
                        t.errorf("upload.Run #%d failed: %v", i_2, err_1)
                    }
                }
            }() }
            i_1 += 1
        }
    }
    wg.wait()
    let uploads = get_uploads()
    let mutable uploaded_count = 0
    for (i_3, upload_1) in uploads {
        let got: telemetry::Report = telemetry::Report {}
        {
            let err_2 = json::unmarshal(upload_1, &got)
            if err_2 != nil {
                t.fatalf("error unmarshalling uploaded report: %v\ncontents:%s", err_2, upload_1)
            }
        }
        {
            let (got_1, want) = (got.programs.length(), 1)
            if got_1 != want {
                t.fatalf("got %d programs in upload #%d, want %d", got_1, i_3, want)
            }
        }
        uploaded_count += (got.programs[0].counters["counter"] as integer)
    }
    if uploaded_count != inc_count {
        t.errorf("uploaded %d total observations, want %d", uploaded_count, inc_count)
    }
}

function get_debug_logs(t: &testing::T, debug_dir: string) -> [string] {
    t.helper()
    {
        let (stat, err) = os::stat(debug_dir)
        if (err != nil) or not stat.is_dir() {
            return nil
        }
    }
    let (files, err_1) = os::read_dir(debug_dir)
    if err_1 != nil {
        return nil
    }
    let mutable ret: [string] = nil
    for f in files {
        if not strings::has_suffix(f.name(), ".log") {
            t.logf("Ignoring %v", f.name())
            continue
        }
        let (contents, err_2) = os::read_file(filepath::join(debug_dir, f.name()))
        if (err_2 != nil) or not bytes::contains(contents, ("mode on" as [byte])) {
            t.logf("Ignoring %v - unreadable or unexpected contents (err: %v)", f.name(), err_2)
            continue
        }
        ret = ret.appending(f.name())
    }
    return ret
}
