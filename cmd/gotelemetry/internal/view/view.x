// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// The view command is a server intended to be run on a user's machine to
// display the local counters and time series charts of counters.

module view

import bytes
import encoding.json
import fmt
import html
import html.template
import io.fs
import log
import net
import net.http
import os
import path
import sort
import strconv
import strings
import time
import "golang.org/x/telemetry/cmd/gotelemetry/internal/browser"
import "golang.org/x/telemetry/internal/config"
import "golang.org/x/telemetry/internal/configstore"
import "golang.org/x/telemetry/internal/content" as contentfs
import "golang.org/x/telemetry/internal/counter" as tcounter
import "golang.org/x/telemetry/internal/telemetry"
import "golang.org/x/telemetry/internal/unionfs"

export struct Server {
    export addr: string `json:"Addr" xml:"Addr,xdefault"`,
    export dev: boolean `json:"Dev" xml:"Dev,xdefault"`,
    export fs_config: string `json:"FsConfig" xml:"FsConfig,xdefault"`,
    export open: boolean `json:"Open" xml:"Open,xdefault"`,
}

// Serve starts the telemetry viewer and runs indefinitely.
export function (s: &Server).serve() {
    let mutable fsys: fs::FS = contentfs::fs
    if s.dev {
        fsys = os::dir_fs("internal/content")
        contentfs::run_es_build(true)
    }
    let mutable err: Error = nil
    (fsys, err) = unionfs::sub(fsys, "gotelemetryview", "shared")
    if err != nil {
        log::fatal(err)
    }
    let mux = http::new_serve_mux()
    mux.handle("/", s.handle_index(fsys))
    let (listener, _tmp) = net::listen("tcp", s.addr)
    err = _tmp
    if err != nil {
        log::fatal(err)
    }
    let addr = fmt::sprintf("http://%s", listener.addr())
    fmt::printf("server listening at %s\n", addr)
    if s.open {
        browser::open(addr)
    }
    log::fatal(http::serve(listener, mux))
}

struct Page {
    export config: &config::Config `json:"Config" xml:"Config,xdefault"`,
    export pretty_config: string `json:"PrettyConfig" xml:"PrettyConfig,xdefault"`,
    export config_versions: [string] `json:"ConfigVersions" xml:"ConfigVersions,xdefault"`,
    export requested_config: string `json:"RequestedConfig" xml:"RequestedConfig,xdefault"`,
    export files: [&CounterFile] `json:"Files" xml:"Files,xdefault"`,
    export reports: [&TelemetryReport] `json:"Reports" xml:"Reports,xdefault"`,
    export charts: &Chartdata `json:"Charts" xml:"Charts,xdefault"`,
}

// TODO: filtering and pagination for date ranges
function (s: &Server).handle_index(fsys: fs::FS) -> HandlerFunc {
    return function(w: http::ResponseWriter, r: &http::Request) -> Error {
        if r.url.path != "/" {
            http::file_server(http::fs(fsys)).serve_http(w, r)
            return nil
        }
        let mutable requested_config = r.url.query().get("config")
        if requested_config == "" {
            requested_config = "latest"
        }
        let (mutable cfg, mutable err) = s.config_at(requested_config)
        if err != nil {
            log::printf("Falling back to empty config: %v", err)
            (cfg, _) = s.config_at("empty")
        }
        let (cfg_version_list, _tmp) = config_versions()
        err = _tmp
        if err != nil {
            return err
        }
        let (cfg_json, _tmp_1) = json::marshal_indent(cfg, "", "\t")
        err = _tmp_1
        if err != nil {
            return err
        }
        let local_dir = telemetry::default.local_dir()
        {
            let (_, mutable err_1) = os::stat(local_dir)
            if err_1 != nil {
                return fmt::errorf("The telemetry dir %s does not exist.\nThere is nothing to report.", telemetry::default.local_dir())
            }
        }
        let (reports_1, _tmp_2) = reports(local_dir, cfg)
        err = _tmp_2
        if err != nil {
            return err
        }
        let (files_1, _tmp_3) = files(local_dir, cfg)
        err = _tmp_3
        if err != nil {
            return err
        }
        let (charts_1, _tmp_4) = charts(reports_1.extend(pending(files_1, cfg)), cfg)
        err = _tmp_4
        if err != nil {
            return err
        }
        let data = Page { config: cfg, pretty_config: (cfg_json as string), config_versions: cfg_version_list, reports: reports_1, files: files_1, charts: charts_1, requested_config: requested_config }
        return render_template(w, fsys, "index.html", data, http::STATUS_OK)
    }
}

// configAt gets the config at a given version.
function (s: Server).config_at(version: string) -> (&config::Config, Error) {
    let mutable ucfg: &config::Config = nil
    _ = ucfg
    let mutable err: Error = nil
    _ = err
    if (version == "") or (version == "empty") {
        return (config::new_config(&telemetry::UploadConfig {}), nil)
    }
    if s.fs_config != "" {
        (ucfg, err) = config::read_config(s.fs_config)
        if err != nil {
            return (nil, err)
        }
    } else {
        let (cfg, _, mutable err_1) = configstore::download(version, nil)
        if err_1 != nil {
            return (nil, err_1)
        }
        ucfg = config::new_config(cfg)
    }
    return (ucfg, nil)
}

// configVersions is the set of config versions the user may select from the UI.
// TODO: get the list of versions available from the proxy.
function config_versions() -> ([string], Error) {
    let v = ([string]) { "latest" }
    return (v, nil)
}

// reports reads the local report files from a directory.
function reports(dir: string, cfg: &config::Config) -> ([&TelemetryReport], Error) {
    let fsys = os::dir_fs(dir)
    let (entries, mutable err) = fs::read_dir(fsys, ".")
    if err != nil {
        return (nil, err)
    }
    let mutable reports_1: [&TelemetryReport] = nil
    for e in entries {
        if path::ext(e.name()) != ".json" {
            continue
        }
        let (data, mutable err_1) = fs::read_file(fsys, e.name())
        if err_1 != nil {
            log::printf("read report file failed: %v", err_1)
            continue
        }
        let report: &telemetry::Report = nil
        {
            let mutable err_2 = json::unmarshal(data, &report)
            if err_2 != nil {
                log::printf("unmarshal report file %v failed: %v, skipping...", e.name(), err_2)
                continue
            }
        }
        let (wrapped, _tmp) = new_telemetry_report(report, cfg)
        err_1 = _tmp
        if err_1 != nil {
            log::printf("processing report file %v failed: %v, skipping", e.name(), err_1)
            continue
        }
        reports_1 = reports_1.appending(wrapped)
    }
    sort::slice(reports_1, function(i: integer, j: integer) -> boolean {
        return reports_1[j].week < reports_1[i].week
    })
    return (reports_1, nil)
}

// telemetryReport wraps telemetry report to add convenience fields for the UI.
struct TelemetryReport {
    export &telemetry::Report,
    export id: string `json:"ID" xml:"ID,xdefault"`,
    export week_end: time::Time `json:"WeekEnd" xml:"WeekEnd,xdefault"`,
    export programs: [&TelemetryProgram] `json:"Programs" xml:"Programs,xdefault"`,
}

struct TelemetryProgram {
    export &telemetry::ProgramReport,
    export id: string `json:"ID" xml:"ID,xdefault"`,
    export summary: template::HTML `json:"Summary" xml:"Summary,xdefault"`,
}

function new_telemetry_report(t: &telemetry::Report, cfg: &config::Config) -> (&TelemetryReport, Error) {
    let (week_end, err) = parse_report_date(t.week)
    if err != nil {
        return (nil, fmt::errorf("unexpected Week %q in the report", t.week))
    }
    let mutable prgms: [&TelemetryProgram] = nil
    for p in t.programs {
        let meta = ({string: string}) { "Program": p.program, "Version": p.version, "GOOS": p.goos, "GOARCH": p.goarch, "GoVersion": p.go_version }
        let mutable counters = ({string: uint64})::new()
        for (k, v) in p.counters {
            counters[k] = (v as uint64)
        }
        prgms = prgms.appending(&TelemetryProgram { ProgramReport: p, id: strings::join(([string]) { "reports", t.week, p.program, p.version, p.goos, p.goarch, p.go_version }, ":"), summary: summary(cfg, meta, counters) })
    }
    return (&TelemetryReport { Report: t, week_end: week_end, id: "reports:" + t.week, programs: prgms }, nil)
}

// files reads the local counter files from a directory.
function files(dir: string, cfg: &config::Config) -> ([&CounterFile], Error) {
    let fsys = os::dir_fs(dir)
    let (entries, mutable err) = fs::read_dir(fsys, ".")
    if err != nil {
        return (nil, err)
    }
    let mutable files_1: [&CounterFile] = nil
    for e in entries {
        if e.is_dir() or (path::ext(e.name()) != ".count") {
            continue
        }
        let (data, mutable err_1) = fs::read_file(fsys, e.name())
        if err_1 != nil {
            log::printf("read counter file failed: %v", err_1)
            continue
        }
        let (file, _tmp) = tcounter::parse(e.name(), data)
        err_1 = _tmp
        if err_1 != nil {
            log::printf("parse counter file failed: %v", err_1)
            continue
        }
        files_1 = files_1.appending(new_counter_file(e.name(), file, cfg))
    }
    return (files_1, nil)
}

// counterFile wraps counter file to add convenience fields for the UI.
struct CounterFile {
    export &tcounter::File,
    export id: string `json:"ID" xml:"ID,xdefault"`,
    export summary: template::HTML `json:"Summary" xml:"Summary,xdefault"`,
    export active_meta: {string: boolean} `json:"ActiveMeta" xml:"ActiveMeta,xdefault"`,
    export counts: [&Count] `json:"Counts" xml:"Counts,xdefault"`,
    export stacks: [&Stack] `json:"Stacks" xml:"Stacks,xdefault"`,
}

struct Count {
    export name: string `json:"Name" xml:"Name,xdefault"`,
    export value: uint64 `json:"Value" xml:"Value,xdefault"`,
    export active: boolean `json:"Active" xml:"Active,xdefault"`,
}

struct Stack {
    export name: string `json:"Name" xml:"Name,xdefault"`,
    export trace: string `json:"Trace" xml:"Trace,xdefault"`,
    export value: uint64 `json:"Value" xml:"Value,xdefault"`,
    export active: boolean `json:"Active" xml:"Active,xdefault"`,
}

function new_counter_file(name: string, c: &tcounter::File, cfg: &config::Config) -> &CounterFile {
    let active_meta = ({string: boolean}) { "Program": cfg.has_program(c.meta["Program"]), "Version": cfg.has_version(c.meta["Program"], c.meta["Version"]), "GOOS": cfg.has_goos(c.meta["GOOS"]), "GOARCH": cfg.has_goarch(c.meta["GOARCH"]), "GoVersion": cfg.has_go_version(c.meta["GoVersion"]) }
    let mutable counts: [&Count] = nil
    let mutable stacks: [&Stack] = nil
    for (k, v) in c.count {
        {
            let (summary_1, details, ok) = strings::cut(k, "\n")
            if ok {
                let active = cfg.has_stack(c.meta["Program"], k)
                stacks = stacks.appending(&Stack { name: summary_1, trace: details, value: v, active: active })
            } else {
                let active_1 = cfg.has_counter(c.meta["Program"], k)
                counts = counts.appending(&Count { name: k, value: v, active: active_1 })
            }
        }
    }
    sort::slice(counts, function(i: integer, j: integer) -> boolean {
        return counts[i].name < counts[j].name
    })
    sort::slice(stacks, function(i_1: integer, j_1: integer) -> boolean {
        return stacks[i_1].name < stacks[j_1].name
    })
    return &CounterFile { File: c, id: name, active_meta: active_meta, counts: counts, stacks: stacks, summary: summary(cfg, c.meta, c.count) }
}

// summary generates a summary of a set of telemetry data. It describes what data is
// located in the set is not allowed given a config and how the data would be handled
// in the event of a telemetry upload event.
function summary(cfg: &config::Config, meta: {string: string}, counts: {string: uint64}) -> template::HTML {
    let msg = " is unregistered. No data from this set would be uploaded to the Go team."
    {
        let prog = meta["Program"]
        if not (cfg.has_program(prog)) {
            return (fmt::sprintf("The program <code>%s</code>" + msg, html::escape_string(prog)) as template::HTML)
        }
    }
    let result: strings::Builder = strings::Builder {}
    if not (cfg.has_goos(meta["GOOS"])) or not (cfg.has_goarch(meta["GOARCH"])) {
        return (fmt::sprintf("The GOOS/GOARCH combination <code>%s/%s</code> " + msg, html::escape_string(meta["GOOS"]), html::escape_string(meta["GOARCH"])) as template::HTML)
    }
    let go_version = meta["GoVersion"]
    if not (cfg.has_go_version(go_version)) {
        return (fmt::sprintf("The go version <code>%s</code> " + msg, html::escape_string(go_version)) as template::HTML)
    }
    let version = meta["Version"]
    if not (cfg.has_version(meta["Program"], version)) {
        return (fmt::sprintf("The version <code>%s</code> " + msg, html::escape_string(version)) as template::HTML)
    }
    let mutable counters: [string] = nil
    for (c, _) in counts {
        let (summary_1, _, ok) = strings::cut(c, "\n")
        if ok and not cfg.has_stack(meta["Program"], c) {
            counters = counters.appending(fmt::sprintf("<code>%s</code>", html::escape_string(summary_1)))
        }
        if not ok and not (cfg.has_counter(meta["Program"], c)) {
            counters = counters.appending(fmt::sprintf("<code>%s</code>", html::escape_string(c)))
        }
    }
    if counters.length() > 0 {
        result.write_string("Unregistered counter(s) ")
        result.write_string(strings::join(counters, ", "))
        result.write_string(" would be excluded from a report. ")
    }
    return (result.string() as template::HTML)
}

struct Chartdata {
    export programs: [&Program] `json:"Programs" xml:"Programs,xdefault"`,
    export date_range: [string; 2] `json:"DateRange" xml:"DateRange,xdefault"`,
    export upload_day: string `json:"UploadDay" xml:"UploadDay,xdefault"`,
}

struct Program {
    export id: string `json:"ID" xml:"ID,xdefault"`,
    export name: string `json:"Name" xml:"Name,xdefault"`,
    export counters: [&Counter] `json:"Counters" xml:"Counters,xdefault"`,
    export active: boolean `json:"Active" xml:"Active,xdefault"`,
}

struct Counter {
    export id: string `json:"ID" xml:"ID,xdefault"`,
    export name: string `json:"Name" xml:"Name,xdefault"`,
    export data: [&Datum] `json:"Data" xml:"Data,xdefault"`,
    export active: boolean `json:"Active" xml:"Active,xdefault"`,
}

struct Datum {
    export week: string `json:"Week" xml:"Week,xdefault"`,
    export program: string `json:"Program" xml:"Program,xdefault"`,
    export version: string `json:"Version" xml:"Version,xdefault"`,
    export goarch: string `json:"GOARCH" xml:"GOARCH,xdefault"`,
    export goos: string `json:"GOOS" xml:"GOOS,xdefault"`,
    export go_version: string `json:"GoVersion" xml:"GoVersion,xdefault"`,
    export key: string `json:"Key" xml:"Key,xdefault"`,
    export value: int64 `json:"Value" xml:"Value,xdefault"`,
}

// formatDateTime formats the date to the format that
// includes time zone. Telemetry uses UTC for date string
// parsing, but JavaScript Date parsing uses local time
// unless the date string include the time zone info.
function format_date_time(date: time::Time) -> string {
    return date.format("2006-01-02T15:04:05Z")
}

// parseReportDate parses the date string in the format
// used byt the telemetry report.
function parse_report_date(s: string) -> (time::Time, Error) {
    return time::parse(telemetry::DATE_ONLY, s)
}

// charts returns chartdata for a set of telemetry reports. It uses the config
// to determine if the programs and counters are active.
function charts(reports_1: [&TelemetryReport], cfg: &config::Config) -> (&Chartdata, Error) {
    let data = grouped(reports_1)
    let (domain, err) = reports_domain(reports_1)
    if err != nil {
        return (nil, err)
    }
    let mutable result = &Chartdata { date_range: ([string; 2]) { format_date_time(domain[0]), format_date_time(domain[1]) }, upload_day: strings::to_lower(domain[1].weekday().string()) }
    for (pg, pgdata) in data {
        let mutable prog = &Program { id: "charts:" + pg.name, name: pg.name, active: cfg.has_program(pg.name) }
        result.programs = result.programs.appending(prog)
        for (c, cdata) in pgdata {
            let count = &Counter { id: "charts:" + pg.name + ":" + c.name, name: c.name, data: cdata, active: cfg.has_counter(pg.name, c.name) or cfg.has_counter_prefix(pg.name, c.name) }
            prog.counters = prog.counters.appending(count)
            sort::slice(count.data, function(i: integer, j: integer) -> boolean {
                let (a, err1) = strconv::parse_float(count.data[i].key, 32)
                let (b, err2) = strconv::parse_float(count.data[j].key, 32)
                if (err1 == nil) and (err2 == nil) {
                    return a < b
                }
                return count.data[i].key < count.data[j].key
            })
        }
        sort::slice(prog.counters, function(i_1: integer, j_1: integer) -> boolean {
            return prog.counters[i_1].name < prog.counters[j_1].name
        })
    }
    sort::slice(result.programs, function(i_2: integer, j_2: integer) -> boolean {
        return result.programs[i_2].name < result.programs[j_2].name
    })
    return (result, nil)
}

// reportsDomain computes a common reportsDomain.
function reports_domain(reports_1: [&TelemetryReport]) -> ([time::Time; 2], Error) {
    let mutable start: time::Time = time::Time {}
    let mutable end: time::Time = time::Time {}
    for r in reports_1 {
        if start.is_zero() or start.after(r.week_end) {
            start = r.week_end
        }
        if end.is_zero() or r.week_end.after(end) {
            end = r.week_end
        }
    }
    if start.is_zero() or end.is_zero() {
        return (([time::Time; 2])::zero(), fmt::errorf("no report with valid Week data"))
    }
    start = start.add_date(0, 0, -7)
    return (([time::Time; 2]) { start, end }, nil)
}

struct ProgramKey {
    export name: string `json:"Name" xml:"Name,xdefault"`,
}

struct CounterKey {
    export name: string `json:"Name" xml:"Name,xdefault"`,
}

// grouped returns normalized counter data grouped by program and counter.
function grouped(reports_1: [&TelemetryReport]) -> {ProgramKey: {CounterKey: [&Datum]}} {
    let mutable result = ({ProgramKey: {CounterKey: [&Datum]}})::new()
    for r in reports_1 {
        let week_start = format_date_time(r.week_end.add_date(0, 0, -7))
        for e in r.programs {
            let pgkey = ProgramKey { name: e.program }
            {
                let (_, ok) = result[pgkey]
                if not ok {
                    result[pgkey] = ({CounterKey: [&Datum]})::new()
                }
            }
            for (counter, value) in e.counters {
                let (name, bucket, found) = strings::cut(counter, ":")
                let mutable key = name
                if found {
                    key = bucket
                }
                let element = &Datum { week: week_start, program: e.program, version: e.version, goarch: e.goarch, goos: e.goos, go_version: e.go_version, key: key, value: value }
                let ckey = CounterKey { name: name }
                result[pgkey][ckey] = result[pgkey][ckey].appending(element)
            }
            for (counter_1, value_1) in e.stacks {
                let (summary_1, _, _) = strings::cut(counter_1, "\n")
                let element_1 = &Datum { week: week_start, program: e.program, version: e.version, goarch: e.goarch, goos: e.goos, go_version: e.go_version, key: summary_1, value: value_1 }
                let ckey_1 = CounterKey { name: summary_1 }
                result[pgkey][ckey_1] = result[pgkey][ckey_1].appending(element_1)
            }
        }
    }
    return result
}

// pending transforms the active counter files into a report. Used to add
// the data they contain to the charts in the UI.
function pending(files_1: [&CounterFile], cfg: &config::Config) -> [&TelemetryReport] {
    let mutable reports_1 = ({string: &telemetry::Report})::new()
    for f in files_1 {
        let (tb, err) = time::parse(time::RFC3339, f.meta["TimeEnd"])
        if err != nil {
            log::printf("skipping malformed %v: unexpected TimeEnd value %q", f.id, f.meta["TimeEnd"])
            continue
        }
        let week = tb.format(telemetry::DATE_ONLY)
        {
            let (_, ok) = reports_1[week]
            if not ok {
                reports_1[week] = &telemetry::Report { week: week }
            }
        }
        let mutable program = &telemetry::ProgramReport { program: f.meta["Program"], goos: f.meta["GOOS"], goarch: f.meta["GOARCH"], go_version: f.meta["GoVersion"], version: f.meta["Version"] }
        program.counters = ({string: int64})::new()
        program.stacks = ({string: int64})::new()
        for (k, v) in f.count {
            if tcounter::is_stack_counter(k) {
                program.stacks[k] = (v as int64)
            } else {
                program.counters[k] = (v as int64)
            }
        }
        reports_1[week].programs = reports_1[week].programs.appending(program)
    }
    let mutable result: [&TelemetryReport] = nil
    for (_, r) in reports_1 {
        let (wrapped, err_1) = new_telemetry_report(r, cfg)
        if err_1 != nil {
            log::printf("skipping the invalid report from week %v: %v", r.week, err_1)
            continue
        }
        result = result.appending(wrapped)
    }
    return result
}

type HandlerFunc = (http::ResponseWriter, &http::Request) -> Error

export function (f: HandlerFunc).serve_http(w: http::ResponseWriter, r: &http::Request) {
    {
        let err = f(w, r)
        if err != nil {
            http::error_val(w, err.error(), http::STATUS_INTERNAL_SERVER_ERROR)
        }
    }
}

// renderTemplate executes a template response.
function render_template(w: http::ResponseWriter, fsys: fs::FS, tmpl_path: string, data: any, code: integer) -> Error {
    let (mutable patterns, mutable err) = tmpl_patterns(fsys, tmpl_path)
    if err != nil {
        return err
    }
    patterns = patterns.appending(tmpl_path)
    let funcs = template::FuncMap { "chartName": function(mutable name: string) -> string {
        (name, _, _) = strings::cut(name, ":")
        return name
    }, "programName": function(mutable name_1: string) -> string {
        name_1 = strings::trim_prefix(name_1, "golang.org/")
        name_1 = strings::trim_prefix(name_1, "github.com/")
        return name_1
    } }
    let (tmpl, _tmp) = template::new("").funcs(funcs).parse_fs(fsys, patterns...)
    err = _tmp
    if err != nil {
        return err
    }
    let mutable name_2 = path::base(tmpl_path)
    let buf: bytes::Buffer = bytes::Buffer {}
    {
        let mutable err_1 = tmpl.execute_template(&buf, name_2, data)
        if err_1 != nil {
            return err_1
        }
    }
    if code != 0 {
        w.write_header(code)
    }
    w.header().set("Content-Type", "text/html")
    w.header().set("Content-Length", strconv::itoa(buf.len()))
    {
        let (_, mutable err_2) = w.write(buf.bytes())
        if err_2 != nil {
            return err_2
        }
    }
    return nil
}

// tmplPatterns generates a slice of file patterns to use in template.ParseFS.
function tmpl_patterns(fsys: fs::FS, tmpl_path: string) -> ([string], Error) {
    let mutable patterns: [string] = nil
    let globs = ([string]) { "*.tmpl", path::join(path::dir(tmpl_path), "*.tmpl") }
    for g in globs {
        let (matches, err) = fs::glob(fsys, g)
        if err != nil {
            return (nil, err)
        }
        patterns = patterns.extend(matches)
    }
    return (patterns, nil)
}
