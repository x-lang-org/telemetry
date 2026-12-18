// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// csv dumps all the active counters. The output is
// a sequence of lines
// value,"counter-name",program, version,go-version,goos, garch
// sorted by counter name. It looks at the files in
// telemetry.LocalDir that are counter files or local reports
// By design it pays no attention to dates. The combination
// of program version and go version are deemed sufficient.

module csv

import encoding.json
import fmt
import log
import os
import path.filepath
import sort
import strings
import "golang.org/x/telemetry/internal/counter"
import "golang.org/x/telemetry/internal/telemetry"

struct File {
    path: string,
    name: string,
    counters: &counter::File,
    report: &telemetry::Report,
}

export function csv() {
    let (files, mutable err) = readdir(telemetry::default.local_dir(), nil)
    if err != nil {
        log::fatal(err)
    }
    for f in files {
        if strings::has_suffix(f.name, "v1.count") {
            let (buf, mutable err_1) = os::read_file(f.path)
            if err_1 != nil {
                log::print(err_1)
                continue
            }
            let (cf, _tmp) = counter::parse(f.name, buf)
            err_1 = _tmp
            if err_1 != nil {
                log::print(err_1)
                continue
            }
            f.counters = cf
        } else if strings::has_suffix(f.name, ".json") {
            let (buf_1, mutable err_2) = os::read_file(f.path)
            if err_2 != nil {
                log::print(err_2)
                continue
            }
            let x: telemetry::Report = telemetry::Report {}
            {
                let mutable err_3 = json::unmarshal(buf_1, &x)
                if err_3 != nil {
                    log::print(err_3)
                    continue
                }
            }
            f.report = &x
        }
    }
    print_table(files)
}

struct Record {
    goos: string,
    garch: string,
    program: string,
    version: string,
    goversion: string,
    cntr: string,
    count: integer,
}

function print_table(files: [&File]) {
    let mutable lines = ({string: &Record})::new()
    let work = function(k: string, v: int64, rec: &Record) {
        let (mutable x, ok) = lines[k]
        if not ok {
            x = &Record {}
            *x = *rec
            x.cntr = k
        }
        x.count += (v as integer)
        lines[k] = x
    }
    let worku = function(k_1: string, v_1: uint64, rec_1: &Record) {
        work(k_1, (v_1 as int64), rec_1)
    }
    for f in files {
        if f.counters != nil {
            let mutable rec_2: Record = Record {}
            rec_2.goos = f.counters.meta["GOOS"]
            rec_2.garch = f.counters.meta["GOARCH"]
            rec_2.program = f.counters.meta["Program"]
            rec_2.version = f.counters.meta["Version"]
            rec_2.goversion = f.counters.meta["GoVersion"]
            for (k_2, v_2) in f.counters.count {
                worku(k_2, v_2, &rec_2)
            }
        } else if f.report != nil {
            for p in f.report.programs {
                let mutable rec_3: Record = Record {}
                rec_3.goos = p.goos
                rec_3.garch = p.goarch
                rec_3.goversion = p.go_version
                rec_3.program = p.program
                rec_3.version = p.version
                for (k_3, v_3) in p.counters {
                    work(k_3, v_3, &rec_3)
                }
                for (k_4, v_4) in p.stacks {
                    work(k_4, v_4, &rec_3)
                }
            }
        }
    }
    let mutable keys = ([string])::with_capacity(lines.length())
    for (k_5, _) in lines {
        keys = keys.appending(k_5)
    }
    sort::strings(keys)
    for k_6 in keys {
        print_record(lines[k_6])
    }
}

function print_record(r: &Record) {
    fmt::printf("%d,%q,%s,%s,%s,%s,%s\n", r.count, r.cntr, r.program, r.version, r.goversion, r.goos, r.garch)
}

function readdir(dir: string, mutable files: [&File]) -> ([&File], Error) {
    let (fi, err) = os::read_dir(dir)
    if err != nil {
        return (nil, err)
    }
    for f in fi {
        files = files.appending(&File { path: filepath::join(dir, f.name()), name: f.name() })
    }
    return (files, nil)
}
