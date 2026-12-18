// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module upload

import bytes
import fmt
import io
import log
import net.http
import net.http.httptest
import os
import path.filepath
import runtime
import strings
import sync
import testing
import time
import "golang.org/x/telemetry/counter"
import "golang.org/x/telemetry/internal/configtest"
import "golang.org/x/telemetry/internal/regtest"
import "golang.org/x/telemetry/internal/telemetry"
import "golang.org/x/telemetry/internal/testenv"

// CreateTestUploadServer creates a test server that records the uploaded data.
// The server is closed as part of cleaning up t.
export function create_test_upload_server(t: &testing::T) -> (&httptest::Server, () -> [[byte]]) {
    let s = &UploadQueue {}
    let srv = httptest::new_server((function(w: http::ResponseWriter, r: &http::Request) {
        let (buf, err) = io::read_all(r.body)
        if err != nil {
            t.errorf("invalid request received: %v", err)
            http::error_val(w, "read failed", http::STATUS_BAD_REQUEST)
            return
        }
        s.append(buf)
    } as http::HandlerFunc))
    t.cleanup(srv.close)
    return (srv, s.get)
}

struct UploadQueue {
    mu: sync::Mutex,
    data: [[byte]],
}

export function (mutable s: &UploadQueue).append(data: [byte]) {
    s.mu.lock()
    defer s.mu.unlock()
    s.data = s.data.appending(data)
}

export function (s: &UploadQueue).get() -> [[byte]] {
    s.mu.lock()
    defer s.mu.unlock()
    return s.data
}

export function create_test_upload_config(t: &testing::T, counter_names: [string], stack_counter_names: [string]) -> &telemetry::UploadConfig {
    let (go_version, prog_path, prog_version) = regtest::program_info(t)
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

export function test_dates(t: &testing::T) {
    testenv::skip_if_unsupported_platform(t)
    let prog = regtest::new_program(t, "prog", function() -> integer {
        counter::inc("testing")
        counter::new_stack("aStack", 4).inc()
        return 0
    })
    let telemetry_dir = t.temp_dir()
    {
        let (out, err) = regtest::run_prog(t, telemetry_dir, prog)
        if err != nil {
            t.fatalf("failed to run program: %s", out)
        }
    }
    let cs = read_count_file_info(t, filepath::join(telemetry_dir, "local"))
    let uc = create_test_upload_config(t, nil, ([string]) { "aStack" })
    let env = configtest::local_proxy_env(t, uc, "v1.2.3")
    const TODAY = "2020-01-24"
    const YESTERDAY = "2020-01-23"
    let (telemetry_enable_time, _) = time::parse(date_format, "2019-12-01")
    let tests = ([Test]) { Test { name: "beforefirstupload", today: "2019-12-04", date: "2019-12-03", begins: "2019-12-01", ends: "2019-12-03", readys: ([string]) { "2019-12-01", "2019-12-02" }, want_local: 1, want_ready: 1, want_uploadeds: 1 }, Test { name: "oktoupload", today: "2019-12-10", date: "2019-12-09", begins: "2019-12-02", ends: "2019-12-09", readys: ([string]) { "2019-12-07" }, want_local: 1, want_uploadeds: 2 }, Test { name: "oldcountfile", today: TODAY, date: "2020-01-01", begins: "2020-01-01", ends: older_than(t, TODAY, distant_past, "oldcountfile"), want_local: 1 }, Test { name: "todayscountfile", today: TODAY, date: "2020-01-02", begins: "2020-01-08", ends: TODAY, want_counts: 1 }, Test { name: "yesterdaycountfile", today: TODAY, date: "2020-01-03", begins: "2020-01-16", ends: YESTERDAY, want_local: 1, want_uploadeds: 1 }, Test { name: "alreadydonelocal", today: TODAY, date: "2020-01-04", begins: "2020-01-16", ends: YESTERDAY, locals: ([string]) { YESTERDAY }, want_counts: 0, want_local: 1 }, Test { name: "alreadydoneuploaded", today: TODAY, date: "2020-01-05", begins: "2020-01-16", ends: "2020-01-23", uploads: ([string]) { "2020-01-23" }, want_counts: 0, want_local: 0, want_uploadeds: 1 }, Test { name: "futurereadyfile", today: "2020-01-24", date: "2020-01-06", begins: "2020-01-16", ends: "2020-01-24", readys: ([string]) { "2020-01-25" }, want_counts: 1, want_ready: 1 } }
    for tx in tests {
        t.run(tx.name, function(t_1: &testing::T) {
            let telemetry_dir_1 = t_1.temp_dir()
            let (srv, uploaded) = create_test_upload_server(t_1)
            let dbg = filepath::join(telemetry_dir_1, "debug")
            {
                let err_1 = os::mkdir_all(dbg, 0777)
                if err_1 != nil {
                    t_1.fatal(err_1)
                }
            }
            let (mutable uploader, err_2) = new_uploader(RunConfig { telemetry_dir: telemetry_dir_1, upload_url: srv.url, env: env })
            if err_2 != nil {
                t_1.fatal(err_2)
            }
            defer uploader.close()
            {
                let err_3 = uploader.dir.set_mode_as_of("on", telemetry_enable_time)
                if err_3 != nil {
                    t_1.fatal(err_3)
                }
            }
            uploader.start_time = must_parse_date(tx.today)
            let want_upload_count = do_test(t_1, uploader, &tx, cs)
            {
                let got = uploaded().length()
                if want_upload_count != got {
                    t_1.errorf("server got %d upload requests, want %d", got, want_upload_count)
                }
            }
        })
    }
}

function must_parse_date(d: string) -> time::Time {
    let (x, err) = time::parse(telemetry::DATE_ONLY, d)
    if err != nil {
        log::fatalf("couldn't parse time %s", d)
    }
    return x
}

// return a day more than 'old' before 'today'
function older_than(t: &testing::T, today: string, old: time::Duration, nm: string) -> string {
    let (x, err) = time::parse(telemetry::DATE_ONLY, today)
    if err != nil {
        t.errorf("%q not a day in test %s (%v)", today, nm, err)
        return today
    }
    let ans = x.add(-old - (24 * time::HOUR))
    let msg = ans.format(telemetry::DATE_ONLY)
    return msg
}

// Test is a single test.
//
// All dates are in YYYY-MM-DD format.
export struct Test {
    name: string,
    today: string,
    date: string,
    begins: string,
    ends: string,
    locals: [string],
    readys: [string],
    uploads: [string],
    want_counts: integer,
    want_ready: integer,
    want_local: integer,
    want_uploadeds: integer,
}

// Information from the counter file so its contents can be
// modified for tests
struct CountFileInfo {
    begin_offset: integer,
    end_offset: integer,
    buf: [byte],
    name_prefix: string,
    original_name: string,
}

// return useful information from the counter file to be used
// in creating tests. also compute and return the UploadConfig
// Note that there must be exactly one counter file in localDir.
function read_count_file_info(t: &testing::T, local_dir: string) -> &CountFileInfo {
    let (fis, err) = os::read_dir(local_dir)
    if err != nil {
        t.fatal(err)
    }
    let mutable count_file_name: string = ""
    let mutable count_file_buf: [byte] = nil
    for f in fis {
        if strings::has_suffix(f.name(), ".count") {
            count_file_name = filepath::join(local_dir, f.name())
            let (buf, err_1) = os::read_file(count_file_name)
            if err_1 != nil {
                t.fatal(err_1)
            }
            count_file_buf = buf
            break
        }
    }
    if count_file_buf.length() == 0 {
        t.fatalf("no contents read for %s", count_file_name)
    }
    let mutable cfilename: string = count_file_name
    cfilename = filepath::base(cfilename)
    let flds = strings::split(cfilename, "-")
    if flds.length() != 7 {
        t.fatalf("got %d fields, expected 7 (%q)", flds.length(), cfilename)
    }
    let pr = strings::join(flds[..<4], "-") + "-"
    let mutable ans = CountFileInfo { buf: count_file_buf, name_prefix: pr, original_name: count_file_name }
    let mutable idx = bytes::index(count_file_buf, ("TimeEnd: " as [byte]))
    if idx < 0 {
        t.fatalf("couldn't find TimeEnd in count file %q", count_file_buf[..<100])
    }
    ans.end_offset = idx + "TimeEnd: ".length()
    idx = bytes::index(count_file_buf, ("TimeBegin: " as [byte]))
    if idx < 0 {
        t.fatalf("couldn't find TimeBegin in countfile %q", count_file_buf[..<100])
    }
    ans.begin_offset = idx + "TimeBegin: ".length()
    return &ans
}

function do_test(t: &testing::T, u: &Uploader, test: &Test, known: &CountFileInfo) -> integer {
    let contents = bytes::join(([[byte]]) { known.buf[..<known.begin_offset], (test.begins as [byte]), known.buf[known.begin_offset + "YYYY-MM-DD".length()..<known.end_offset], (test.ends as [byte]), known.buf[known.end_offset + "YYYY-MM-DD".length()..] }, nil)
    let filename = known.name_prefix + test.date + ".v1.count"
    {
        let mutable err = os::mkdir_all(u.dir.local_dir(), 0777)
        if err != nil {
            t.fatal(err)
        }
    }
    {
        let mutable err_1 = os::write_file(filepath::join(u.dir.local_dir(), filename), contents, 0666)
        if err_1 != nil {
            t.fatalf("writing count file for %s (%s): %v", test.name, filename, err_1)
        }
    }
    for x in test.locals {
        let nm = fmt::sprintf("local.%s.json", x)
        {
            let mutable err_2 = os::write_file(filepath::join(u.dir.local_dir(), nm), ([byte])::with_length(0), 0666)
            if err_2 != nil {
                t.fatalf("%v writing local file %s", err_2, nm)
            }
        }
    }
    for x_1 in test.readys {
        let nm_1 = fmt::sprintf("%s.json", x_1)
        {
            let mutable err_3 = os::write_file(filepath::join(u.dir.local_dir(), nm_1), ([byte])::with_length(0), 0666)
            if err_3 != nil {
                t.fatalf("%v writing ready file %s", err_3, nm_1)
            }
        }
    }
    if test.uploads.length() > 0 {
        os::mkdir_all(u.dir.upload_dir(), 0777)
    }
    for x_2 in test.uploads {
        let nm_2 = fmt::sprintf("%s.json", x_2)
        {
            let mutable err_4 = os::write_file(filepath::join(u.dir.upload_dir(), nm_2), ([byte])::with_length(0), 0666)
            if err_4 != nil {
                t.fatalf("%v writing upload %s", err_4, nm_2)
            }
        }
    }
    u.run()
    let mutable cfiles: integer = 0
    let mutable rfiles: integer = 0
    let mutable lfiles: integer = 0
    let mutable ufiles: integer = 0
    let (mutable fis, mutable err_5) = os::read_dir(u.dir.local_dir())
    if err_5 != nil {
        t.errorf("%v reading localdir %s", err_5, u.dir.local_dir())
        return 0
    }
    for f in fis {
        when {
            strings::has_suffix(f.name(), ".v1.count") => {
                cfiles += 1
            }
            (f.name() == "weekends") => {
            }
            strings::has_prefix(f.name(), "local.") => {
                lfiles += 1
            }
            strings::has_suffix(f.name(), ".json") => {
                rfiles += 1
            }
            _ => {
                t.errorf("for %s, unexpected local file %s", test.name, f.name())
            }
        }
    }
    let mutable logcnt: integer = 0
    let (logs, _tmp) = os::read_dir(u.dir.debug_dir())
    err_5 = _tmp
    if err_5 == nil {
        logcnt = logs.length()
    }
    if logcnt != 1 {
        t.errorf("expected 1 log file, got %d", logcnt)
    }
    (fis, err_5) = os::read_dir(u.dir.upload_dir())
    if err_5 != nil {
        t.errorf("%v reading uploaddir %s", err_5, u.dir.upload_dir())
        return 0
    }
    ufiles = fis.length()
    if test.want_counts != cfiles {
        t.errorf("%s: got %d countfiles, wanted %d", test.name, cfiles, test.want_counts)
    }
    if test.want_ready != rfiles {
        t.errorf("%s: got %d ready files, wanted %d", test.name, rfiles, test.want_ready)
    }
    if test.want_local != lfiles {
        t.errorf("%s: got %d localfiles, wanted %d", test.name, lfiles, test.want_local)
    }
    if test.want_uploadeds != ufiles {
        t.errorf("%s: got %d uploaded files, wanted %d", test.name, ufiles, test.want_uploadeds)
    }
    return ufiles - test.uploads.length()
}
