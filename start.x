// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module telemetry

import fmt
import log
import os
import os.exec
import path.filepath
import sync
import time
import "golang.org/x/sync/errgroup"
import "golang.org/x/telemetry/counter"
import "golang.org/x/telemetry/internal/crashmonitor"
import "golang.org/x/telemetry/internal/telemetry"
import "golang.org/x/telemetry/internal/upload"

// Config controls the behavior of [Start].
export struct Config {
    export report_crashes: boolean `json:"ReportCrashes" xml:"ReportCrashes,xdefault"`,
    export upload: boolean `json:"Upload" xml:"Upload,xdefault"`,
    export telemetry_dir: string `json:"TelemetryDir" xml:"TelemetryDir,xdefault"`,
    export upload_start_time: time::Time `json:"UploadStartTime" xml:"UploadStartTime,xdefault"`,
    export upload_url: string `json:"UploadURL" xml:"UploadURL,xdefault"`,
}

// Start initializes telemetry using the specified configuration.
//
// Start opens the local telemetry database so that counter increment
// operations are durably recorded in the local file system.
//
// If [Config.Upload] is set, and the user has opted in to telemetry
// uploading, this process may attempt to upload approved counters
// to telemetry.go.dev.
//
// If [Config.ReportCrashes] is set, any fatal crash will be
// recorded by incrementing a counter named for the stack of the
// first running goroutine in the traceback.
//
// If either of these flags is set, Start re-executes the current
// executable as a child process, in a special mode in which it
// acts as a telemetry sidecar for the parent process (the application).
// In that mode, the call to Start will never return, so Start must
// be called immediately within main, even before such things as
// inspecting the command line. The application should avoid expensive
// steps or external side effects in init functions, as they will
// be executed twice (parent and child).
//
// Start returns a StartResult, which may be awaited via [StartResult.Wait] to
// wait for all work done by Start to complete.
export function start(config: Config) -> &StartResult {
    {
        let v = os::getenv(TELEMETRY_CHILD_VAR)
        when v is {
            "" => {
                return parent(config)
            }
            "1" => {
                child(config)
            }
            "2" => {
            }
            _ => {
                log::fatalf("unexpected value for %q: %q", TELEMETRY_CHILD_VAR, v)
            }
        }
    }
    return &StartResult {}
}

// MaybeChild executes the telemetry child logic if the calling program is
// the telemetry child process, and does nothing otherwise. It is meant to be
// called as the first thing in a program that uses telemetry.Start but cannot
// call telemetry.Start immediately when it starts.
export function maybe_child(config: Config) {
    {
        let v = os::getenv(TELEMETRY_CHILD_VAR)
        if v == "1" {
            child(config)
        }
    }
}

// A StartResult is a handle to the result of a call to [Start]. Call
// [StartResult.Wait] to wait for the completion of all work done on behalf of
// Start.
export struct StartResult {
    wg: sync::WaitGroup,
}

// Wait waits for the completion of all work initiated by [Start].
export function (res: &StartResult).wait() {
    if res == nil {
        return
    }
    res.wg.wait()
}

let mutable daemonize = function(cmd: &exec::Cmd) {
}

// If telemetryChildVar is set to "1" in the environment, this is the telemetry
// child.
//
// If telemetryChildVar is set to "2", this is a child of the child, and no
// further forking should occur.
const TELEMETRY_CHILD_VAR = "GO_TELEMETRY_CHILD"

// If telemetryUploadVar is set to "1" in the environment, the upload token has been
// acquired by the parent, and the child should attempt an upload.
const TELEMETRY_UPLOAD_VAR = "GO_TELEMETRY_CHILD_UPLOAD"

function parent(config: Config) -> &StartResult {
    if config.telemetry_dir != "" {
        telemetry::default = telemetry::new_dir(config.telemetry_dir)
    }
    let result = &StartResult {}
    let (mode_1, _) = telemetry::default.mode()
    if mode_1 == "off" {
        return result
    }
    counter::open()
    {
        let (_, err) = os::stat(telemetry::default.local_dir())
        if err != nil {
            return result
        }
    }
    let child_should_upload = config.upload and acquire_upload_token()
    let report_crashes = config.report_crashes
    if report_crashes or child_should_upload {
        start_child(report_crashes, child_should_upload, result)
    }
    return result
}

function start_child(report_crashes: boolean, upload_1: boolean, result: &StartResult) {
    let (exe, mutable err) = os::executable()
    if err != nil {
        log::printf("failed to start telemetry sidecar: os.Executable: %v", err)
        return
    }
    let mutable cmd = exec::command(exe, "** telemetry **")
    daemonize(cmd)
    cmd.env = os::environ().appending(TELEMETRY_CHILD_VAR + "=1")
    if upload_1 {
        cmd.env = cmd.env.appending(TELEMETRY_UPLOAD_VAR + "=1")
    }
    cmd.dir = telemetry::default.local_dir()
    let (fd, _tmp) = os::stat(telemetry::default.debug_dir())
    err = _tmp
    if err != nil {
        if not os::is_not_exist(err) {
            log::printf("failed to stat debug directory: %v", err)
            return
        }
    } else if fd.is_dir() {
        let child_log_path = filepath::join(telemetry::default.debug_dir(), "sidecar.log")
        let (child_log, mutable err_1) = os::open_file(child_log_path, os::O_WRONLY | os::O_CREATE | os::O_APPEND, 0600)
        if err_1 != nil {
            log::printf("opening sidecar log file for child: %v", err_1)
            return
        }
        defer child_log.close()
        cmd.stderr = child_log
    }
    let mutable crash_output_file: &os::File = nil
    if report_crashes {
        let (pipe, mutable err_2) = cmd.stdin_pipe()
        if err_2 != nil {
            log::printf("StdinPipe: %v", err_2)
            return
        }
        crash_output_file = assert_as<&os::File>(pipe)
    }
    {
        let mutable err_3 = cmd.start()
        if err_3 != nil {
            log::printf("can't start telemetry child process: %v", err_3)
            return
        }
    }
    if report_crashes {
        crashmonitor::parent(crash_output_file)
    }
    result.wg.add(1)
    concurrently { function() {
        cmd.wait()
        result.wg.done()
    }() }
}

function child(config: Config) {
    log::set_prefix(fmt::sprintf("telemetry-sidecar (pid %v): ", os::getpid()))
    if config.telemetry_dir != "" {
        telemetry::default = telemetry::new_dir(config.telemetry_dir)
    }
    os::setenv(TELEMETRY_CHILD_VAR, "2")
    let upload_1 = os::getenv(TELEMETRY_UPLOAD_VAR) == "1"
    counter::open()
    let g: errgroup::Group = errgroup::Group {}
    if config.report_crashes {
        g.go(function() -> Error {
            crashmonitor::child()
            return nil
        })
    }
    if upload_1 {
        g.go(function() -> Error {
            uploader_child(config.upload_start_time, config.upload_url)
            return nil
        })
    }
    g.wait()
    os::exit(0)
}

function uploader_child(asof: time::Time, upload_url: string) {
    {
        let err = upload::run(upload::RunConfig { upload_url: upload_url, log_writer: os::stderr, start_time: asof })
        if err != nil {
            log::printf("upload failed: %v", err)
        }
    }
}

// acquireUploadToken acquires a token permitting the caller to upload.
// To limit the frequency of uploads, only one token is issue per
// machine per time period.
// The boolean indicates whether the token was acquired.
function acquire_upload_token() -> boolean {
    if telemetry::default.local_dir() == "" {
        return false
    }
    let tokenfile = filepath::join(telemetry::default.local_dir(), "upload.token")
    const PERIOD = 24 * time::HOUR
    let (fi, mutable err) = os::stat(tokenfile)
    if err == nil {
        if time::since(fi.mod_time()) < PERIOD {
            return false
        }
        _ = os::remove(tokenfile)
    } else if not os::is_not_exist(err) {
        log::printf("error acquiring upload taken: statting token file: %v", err)
        return false
    }
    let (f, _tmp) = os::open_file(tokenfile, os::O_CREATE | os::O_EXCL, 0666)
    err = _tmp
    if err != nil {
        if os::is_exist(err) {
            return false
        }
        log::printf("error acquiring upload token: creating token file: %v", err)
        return false
    }
    _ = f.close()
    return true
}
