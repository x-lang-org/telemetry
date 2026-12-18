// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module upload

import fmt
import io
import log
import os
import path
import path.filepath
import runtime.debug
import strings
import time
import "golang.org/x/telemetry/internal/configstore"
import "golang.org/x/telemetry/internal/telemetry"

// RunConfig configures non-default behavior of a call to Run.
//
// All fields are optional, for testing or observability.
export struct RunConfig {
    export telemetry_dir: string `json:"TelemetryDir" xml:"TelemetryDir,xdefault"`,
    export upload_url: string `json:"UploadURL" xml:"UploadURL,xdefault"`,
    export log_writer: io::Writer `json:"LogWriter" xml:"LogWriter,xdefault"`,
    export env: [string] `json:"Env" xml:"Env,xdefault"`,
    export start_time: time::Time `json:"StartTime" xml:"StartTime,xdefault"`,
}

// Run generates and uploads reports, as allowed by the mode file.
export function run(config: RunConfig) -> Error {
    defer function() {
        {
            let err = recover()
            if err != nil {
                log::printf("upload recover: %v", err)
            }
        }
    }()
    let (uploader, err_1) = new_uploader(config)
    if err_1 != nil {
        return err_1
    }
    defer uploader.close()
    return uploader.run()
}

// uploader encapsulates a single upload operation, carrying parameters and
// shared state.
struct Uploader {
    config: &telemetry::UploadConfig,
    config_version: string,
    dir: telemetry::Dir,
    upload_server_url: string,
    start_time: time::Time,
    cache: ParsedCache,
    log_file: &os::File,
    logger: &log::Logger,
}

// newUploader creates a new uploader to use for running the upload for the
// given config.
//
// Uploaders should only be used for one call to [uploader.Run].
function new_uploader(rcfg: RunConfig) -> (&Uploader, Error) {
    let mutable dir: telemetry::Dir = telemetry::Dir {}
    if rcfg.telemetry_dir != "" {
        dir = telemetry::new_dir(rcfg.telemetry_dir)
    } else {
        dir = telemetry::default
    }
    let mutable upload_url = rcfg.upload_url
    if upload_url == "" {
        upload_url = "https://telemetry.go.dev/upload"
    }
    let mutable log_writers: [io::Writer] = nil
    let (mutable log_file, mutable err) = debug_log_file(dir.debug_dir())
    if err != nil {
        log_file = nil
    }
    if log_file != nil {
        log_writers = log_writers.appending(log_file)
    }
    if rcfg.log_writer != nil {
        log_writers = log_writers.appending(rcfg.log_writer)
    }
    let mutable log_writer: io::Writer = nil
    when log_writers.length() is {
        0 => {
            log_writer = io::discard
        }
        1 => {
            log_writer = log_writers[0]
        }
        _ => {
            log_writer = io::multi_writer(log_writers...)
        }
    }
    let logger = log::new(log_writer, "", log::LTIME | log::LMICROSECONDS | log::LSHORTFILE)
    let mutable config: &telemetry::UploadConfig = nil
    let mutable config_version: string = ""
    {
        let (mode, _) = dir.mode()
        if mode == "on" {
            (config, config_version, err) = configstore::download("latest", rcfg.env)
            if err != nil {
                return (nil, err)
            }
        } else {
            config = &telemetry::UploadConfig {}
            config_version = "v0.0.0-0"
        }
    }
    let mutable start_time = time::now().utc()
    if not rcfg.start_time.is_zero() {
        start_time = rcfg.start_time
    }
    return (&Uploader { config: config, config_version: config_version, dir: dir, upload_server_url: upload_url, start_time: start_time, log_file: log_file, logger: logger }, nil)
}

// Close cleans up any resources associated with the uploader.
export function (u: &Uploader).close() -> Error {
    if u.log_file == nil {
        return nil
    }
    return u.log_file.close()
}

// Run generates and uploads reports
export function (u: &Uploader).run() -> Error {
    if telemetry::DISABLED_ON_PLATFORM {
        return nil
    }
    let todo = u.find_work()
    let (ready, err) = u.reports(&todo)
    if err != nil {
        u.logger.printf("Error building reports: %v", err)
        return fmt::errorf("reports failed: %v", err)
    }
    u.logger.printf("Uploading %d reports", ready.length())
    for f in ready {
        u.upload_report(f)
    }
    return nil
}

// debugLogFile arranges to write a log file in the given debug directory, if
// it exists.
function debug_log_file(debug_dir: string) -> (&os::File, Error) {
    let (fd, mutable err) = os::stat(debug_dir)
    if os::is_not_exist(err) {
        return (nil, nil)
    }
    if err != nil {
        return (nil, err)
    }
    if not fd.is_dir() {
        return (nil, fmt::errorf("debug path %q is not a directory", debug_dir))
    }
    let (info, ok) = debug::read_build_info()
    if not ok {
        return (nil, fmt::errorf("no build info"))
    }
    let (year, month, day) = time::now().utc().date()
    let mutable go_vers = info.go_version
    let words = strings::fields(go_vers)
    go_vers = words[0]
    let mutable prog_pkg_path = info.path
    if prog_pkg_path == "" {
        prog_pkg_path = strings::trim_suffix(filepath::base(os::args[0]), ".exe")
    }
    let prog = path::base(prog_pkg_path)
    let mutable prog_vers = info.main.version
    if prog_vers == "(devel)" {
        prog_vers = "devel"
    }
    let log_base = strings::replace_all(fmt::sprintf("%s-%s-%s-%4d%02d%02d-%d.log", prog, prog_vers, go_vers, year, month, day, os::getpid()), " ", "")
    let fname = filepath::join(debug_dir, log_base)
    {
        let (_, mutable err_1) = os::stat(fname)
        if err_1 == nil {
            return (nil, nil)
        }
    }
    let (f, _tmp) = os::open_file(fname, os::O_WRONLY | os::O_CREATE | os::O_EXCL, 0666)
    err = _tmp
    if err != nil {
        if os::is_exist(err) {
            return (nil, nil)
        }
        return (nil, err)
    }
    return (f, nil)
}
