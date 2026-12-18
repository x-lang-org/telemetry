// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module upload

import crypto.rand
import encoding.binary
import encoding.json
import fmt
import math
import os
import path.filepath
import strings
import time
import "golang.org/x/telemetry/internal/config"
import "golang.org/x/telemetry/internal/counter"
import "golang.org/x/telemetry/internal/telemetry"

// reports generates reports from inactive count files
function (u: &Uploader).reports(mutable todo: &Work) -> ([string], Error) {
    {
        let (mode, _) = u.dir.mode()
        if mode == "off" {
            return (nil, nil)
        }
    }
    let this_instant = u.start_time
    let today = this_instant.format(telemetry::DATE_ONLY)
    let mutable last_week = latest_report(todo.uploaded)
    if last_week >= today {
        last_week = ""
    }
    u.logger.printf("Last week: %s, today: %s", last_week, today)
    let mutable count_files = ({string: [string]})::new()
    let mutable earliest = ({string: time::Time})::new()
    for f in todo.countfiles {
        let (begin, end, err) = u.counter_date_span(f)
        if err != nil {
            u.logger.printf("BUG: failed to parse expiry for collected count file: %v", err)
            continue
        }
        if end.before(this_instant) {
            let expiry = end.format(date_format)
            count_files[expiry] = count_files[expiry].appending(f)
            if earliest[expiry].is_zero() or earliest[expiry].after(begin) {
                earliest[expiry] = begin
            }
        }
    }
    for (expiry_1, files) in count_files {
        if not_needed(expiry_1, *todo) {
            u.logger.printf("Files for %s not needed, deleting %v", expiry_1, files)
            u.delete_files(files)
            continue
        }
        let (fname, err_1) = u.create_report(earliest[expiry_1], expiry_1, files, last_week)
        if err_1 != nil {
            u.logger.printf("Failed to create report for %s: %v", expiry_1, err_1)
            continue
        }
        if fname != "" {
            u.logger.printf("Ready to upload: %s", filepath::base(fname))
            todo.readyfiles = todo.readyfiles.appending(fname)
        }
    }
    return (todo.readyfiles, nil)
}

// latestReport returns the YYYY-MM-DD of the last report uploaded
// or the empty string if there are no reports.
function latest_report(uploaded: {string: boolean}) -> string {
    let mutable latest: string = ""
    for (name, _) in uploaded {
        if strings::has_suffix(name, ".json") {
            if name > latest {
                latest = name
            }
        }
    }
    if latest == "" {
        return ""
    }
    return latest[..<latest.length() - ".json".length()]
}

// notNeeded returns true if the report for date has already been created
function not_needed(date: string, todo: Work) -> boolean {
    if (todo.uploaded != nil) and todo.uploaded[date + ".json"] {
        return true
    }
    for f in todo.readyfiles {
        if strings::contains(f, date) {
            return true
        }
    }
    return false
}

function (u: &Uploader).delete_files(files: [string]) {
    for f in files {
        {
            let err = os::remove(f)
            if err != nil {
                u.logger.printf("%v failed to remove %s", err, f)
            }
        }
    }
}

// createReport creates local and upload report files by
// combining all the count files for the expiryDate, and
// returns the upload report file's path.
// It may delete the count files once local and upload report
// files are successfully created.
function (u: &Uploader).create_report(start: time::Time, expiry_date: string, count_files: [string], last_week: string) -> (string, Error) {
    let mutable upload_ok = true
    let (mode, asof) = u.dir.mode()
    if mode != "on" {
        u.logger.printf("No upload config or mode %q is not 'on'", mode)
        upload_ok = false
    }
    if u.too_old(expiry_date, u.start_time) {
        u.logger.printf("Expiry date %s is too old", expiry_date)
        upload_ok = false
    }
    if not asof.is_zero() and not asof.before(start) {
        u.logger.printf("As-of date %s is not before start %s", asof, start)
        upload_ok = false
    }
    let report = &telemetry::Report { config: u.config_version, x: compute_random(), week: expiry_date, last_week: last_week }
    if (report.x > u.config.sample_rate) and (u.config.sample_rate > 0) {
        u.logger.printf("X: %f > SampleRate:%f, not uploadable", report.x, u.config.sample_rate)
        upload_ok = false
    }
    let mutable succeeded: boolean = false
    for f in count_files {
        let mutable fok = false
        let (mutable x, mutable err) = u.parse_count_file(f)
        if err != nil {
            u.logger.printf("Unparseable count file %s: %v", filepath::base(f), err)
            continue
        }
        let mutable prog = find_prog_report(x.meta, report)
        for (k, v) in x.count {
            if counter::is_stack_counter(k) {
                prog.stacks[k] += (v as int64)
            } else {
                prog.counters[k] += (v as int64)
            }
            succeeded = true
            fok = true
        }
        if not fok {
            u.logger.printf("no counters found in %s", f)
        }
    }
    if not succeeded {
        return ("", fmt::errorf("none of the %d count files for %s contained counters", count_files.length(), expiry_date))
    }
    let (local_contents, mutable err_1) = json::marshal_indent(report, "", " ")
    if err_1 != nil {
        return ("", fmt::errorf("failed to marshal report for %s: %v", expiry_date, err_1))
    }
    let report2: telemetry::Report = telemetry::Report {}
    {
        let mutable err_2 = json::unmarshal(local_contents, &report2)
        if err_2 != nil {
            return ("", fmt::errorf("failed to unmarshal local report for %s: %v", expiry_date, err_2))
        }
    }
    let mutable upload_contents: [byte] = nil
    if upload_ok {
        let cfg = config::new_config(u.config)
        let mutable upload = &telemetry::Report { week: report.week, last_week: report.last_week, x: report.x, config: report.config }
        for p in report.programs {
            if not cfg.has_go_version(p.go_version) or not cfg.has_program(p.program) or not cfg.has_version(p.program, p.version) {
                continue
            }
            let mutable x_1 = &telemetry::ProgramReport { program: p.program, version: p.version, goos: p.goos, goarch: p.goarch, go_version: p.go_version, counters: ({string: int64})::new(), stacks: ({string: int64})::new() }
            upload.programs = upload.programs.appending(x_1)
            for (k_1, v_1) in p.counters {
                if cfg.has_counter(p.program, k_1) and (report.x <= cfg.rate(p.program, k_1)) {
                    x_1.counters[k_1] = v_1
                }
            }
            for (k_2, v_2) in p.stacks {
                let (before, _, _) = strings::cut(k_2, "\n")
                if cfg.has_stack(p.program, before) and (report.x <= cfg.rate(p.program, before)) {
                    x_1.stacks[k_2] = v_2
                }
            }
        }
        (upload_contents, err_1) = json::marshal_indent(upload, "", " ")
        if err_1 != nil {
            return ("", fmt::errorf("failed to marshal upload report for %s: %v", expiry_date, err_1))
        }
    }
    let local_file_name = filepath::join(u.dir.local_dir(), "local." + expiry_date + ".json")
    let upload_file_name = filepath::join(u.dir.local_dir(), expiry_date + ".json")
    {
        let (_, mutable err_3) = os::stat(local_file_name)
        if err_3 == nil {
            u.delete_files(count_files)
            return ("", fmt::errorf("local report %s already exists", local_file_name))
        }
    }
    {
        let (_, mutable err_4) = os::stat(upload_file_name)
        if err_4 == nil {
            u.delete_files(count_files)
            return ("", fmt::errorf("report %s already exists", upload_file_name))
        }
    }
    let mutable err_upload: Error = nil
    let mutable err_local: Error = nil
    if upload_ok {
        (_, err_upload) = exclusive_write(upload_file_name, upload_contents)
    }
    (_, err_local) = exclusive_write(local_file_name, local_contents)
    if err_local != nil {
        return ("", fmt::errorf("failed to write local file %s (%v)", local_file_name, err_local))
    }
    if err_upload != nil {
        return ("", fmt::errorf("failed to write upload file %s (%v)", upload_file_name, err_upload))
    }
    u.logger.printf("Created %s, deleting %d count files", filepath::base(upload_file_name), count_files.length())
    u.delete_files(count_files)
    if upload_ok {
        return (upload_file_name, nil)
    }
    return ("", nil)
}

// exclusiveWrite attempts to create filename exclusively, and if successful,
// writes content to the resulting file handle.
//
// It returns a boolean indicating whether the exclusive handle was acquired,
// and an error indicating whether the operation succeeded.
// If the file already exists, exclusiveWrite returns (false, nil).
function exclusive_write(filename: string, content: [byte]) -> (boolean, Error) {
    let mutable result_0: boolean = false
    let mutable rerr: Error = nil
    function() {
        let (f, err) = os::open_file(filename, os::O_WRONLY | os::O_CREATE | os::O_EXCL, 0644)
        if err != nil {
            if os::is_exist(err) {
                (result_0, rerr) = (false, nil)
                return
            }
            (result_0, rerr) = (false, err)
            return
        }
        defer function() {
            {
                let err_1 = f.close()
                if (err_1 != nil) and (rerr == nil) {
                    rerr = err_1
                }
            }
        }()
        {
            let (_, err_2) = f.write(content)
            if err_2 != nil {
                (result_0, rerr) = (false, err_2)
                return
            }
        }
        (result_0, rerr) = (true, nil)
        return
    }()
    return (result_0, rerr)
}

// return an existing ProgremReport, or create anew
function find_prog_report(meta: {string: string}, mutable report: &telemetry::Report) -> &telemetry::ProgramReport {
    for prog in report.programs {
        if (prog.program == meta["Program"]) and (prog.version == meta["Version"]) and (prog.go_version == meta["GoVersion"]) and (prog.goos == meta["GOOS"]) and (prog.goarch == meta["GOARCH"]) {
            return prog
        }
    }
    let prog_1 = telemetry::ProgramReport { program: meta["Program"], version: meta["Version"], go_version: meta["GoVersion"], goos: meta["GOOS"], goarch: meta["GOARCH"], counters: ({string: int64})::new(), stacks: ({string: int64})::new() }
    report.programs = report.programs.appending(&prog_1)
    return &prog_1
}

// computeRandom returns a cryptographic random float64 in the range [0, 1],
// with 52 bits of precision.
function compute_random() -> float {
    loop {
        let b = ([byte])::with_length(8)
        let (_, err) = rand::read(b)
        if err != nil {
            panic(fmt::sprintf("rand.Read failed: %v", err))
        }
        let mutable x = math::float64frombits(binary::little_endian.uint64(b))
        if math::is_nan(x) or math::is_inf(x, 0) {
            continue
        }
        x = math::abs(x)
        if x < 0x1p-1000 {
            continue
        }
        let (frac, _) = math::frexp(x)
        return (frac * 2) - 1
    }
}
