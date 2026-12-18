// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// The view command is a server intended to be run on a users machine to
// display the local counters and time series charts of counters.

module view

import fmt
import html.template
import reflect
import testing
import time
import "golang.org/x/telemetry/internal/config"
import "golang.org/x/telemetry/internal/telemetry"

export function test_summary(t: &testing::T) {
    struct Args {
        cfg: &config::Config,
        meta: {string: string},
        counts: {string: uint64},
    }
    let cfg = config::new_config(&telemetry::UploadConfig { goos: ([string]) { "linux" }, goarch: ([string]) { "amd64" }, go_version: ([string]) { "go1.20.1" }, programs: ([&telemetry::ProgramConfig]) { &telemetry::ProgramConfig { name: "gopls", versions: ([string]) { "v1.2.3" }, counters: ([telemetry::CounterConfig]) { telemetry::CounterConfig { name: "editor" } } } } })
    let tests = ([struct { name: string, args: Args, want: template::HTML }]) { struct { name: string, args: Args, want: template::HTML } { name: "empty summary", args: Args { cfg: cfg, meta: ({string: string}) { "Program": "gopls", "Version": "v1.2.3", "GOOS": "linux", "GOARCH": "amd64", "GoVersion": "go1.20.1" }, counts: ({string: uint64}) { "editor": 10 } }, want: ("" as template::HTML) }, struct { name: string, args: Args, want: template::HTML } { name: "empty config/unknown program", args: Args { cfg: config::new_config(&telemetry::UploadConfig {}), meta: ({string: string}) { "Program": "gopls", "Version": "v1.2.3", "GOOS": "linux", "GOARCH": "amd64", "GoVersion": "go1.20.1" }, counts: ({string: uint64}) { "editor": 10 } }, want: ("The program <code>gopls</code> is unregistered. No data from this set would be uploaded to the Go team." as template::HTML) }, struct { name: string, args: Args, want: template::HTML } { name: "unknown counter", args: Args { cfg: cfg, meta: ({string: string}) { "Program": "gopls", "Version": "v1.2.3", "GOOS": "linux", "GOARCH": "amd64", "GoVersion": "go1.20.1" }, counts: ({string: uint64}) { "editor": 10, "foobar": 10 } }, want: ("Unregistered counter(s) <code>foobar</code> would be excluded from a report. " as template::HTML) }, struct { name: string, args: Args, want: template::HTML } { name: "unknown goos", args: Args { cfg: cfg, meta: ({string: string}) { "Program": "gopls", "Version": "v1.2.3", "GOOS": "windows", "GOARCH": "arm64", "GoVersion": "go1.20.1" }, counts: ({string: uint64}) { "editor": 10, "foobar": 10 } }, want: ("The GOOS/GOARCH combination <code>windows/arm64</code>  is unregistered. No data from this set would be uploaded to the Go team." as template::HTML) }, struct { name: string, args: Args, want: template::HTML } { name: "multiple unknown fields", args: Args { cfg: cfg, meta: ({string: string}) { "Program": "gopls", "Version": "v1.2.5", "GOOS": "linux", "GOARCH": "amd64", "GoVersion": "go1.25.1" }, counts: ({string: uint64}) { "editor": 10, "foobar": 10 } }, want: ("The go version <code>go1.25.1</code>  is unregistered. No data from this set would be uploaded to the Go team." as template::HTML) } }
    for tt in tests {
        t.run(tt.name, function(t_1: &testing::T) {
            let got = summary(tt.args.cfg, tt.args.meta, tt.args.counts)
            if not reflect::deep_equal(got, tt.want) {
                t_1.errorf("summary() = %q, want %q", got, tt.want)
            }
        })
    }
}

export function test_reports_domain(t: &testing::T) {
    let must_parse_date = function(date: string) -> time::Time {
        let (ts, err) = time::parse(telemetry::DATE_ONLY, date)
        if err != nil {
            t.fatalf("failed to parse date %q: %v", date, err)
        }
        return ts
    }
    let tests = ([struct { name: string, report_dates: [string], want: [time::Time; 2], want_err: boolean }]) { struct { name: string, report_dates: [string], want: [time::Time; 2], want_err: boolean } { name: "empty", want_err: true }, struct { name: string, report_dates: [string], want: [time::Time; 2], want_err: boolean } { name: "one", report_dates: ([string]) { "2024-01-08" }, want: ([time::Time; 2]) { must_parse_date("2024-01-01"), must_parse_date("2024-01-08") } }, struct { name: string, report_dates: [string], want: [time::Time; 2], want_err: boolean } { name: "two", report_dates: ([string]) { "2024-04-08", "2024-06-01" }, want: ([time::Time; 2]) { must_parse_date("2024-04-01"), must_parse_date("2024-06-01") } }, struct { name: string, report_dates: [string], want: [time::Time; 2], want_err: boolean } { name: "three", report_dates: ([string]) { "2024-04-08", "2024-01-08", "2024-06-01" }, want: ([time::Time; 2]) { must_parse_date("2024-01-01"), must_parse_date("2024-06-01") } } }
    for tt in tests {
        t.run(tt.name, function(t_1: &testing::T) {
            let mutable reports_1 = ([&TelemetryReport])::with_length(tt.report_dates.length())
            for (i, date_1) in tt.report_dates {
                let (week_end, err_1) = parse_report_date(date_1)
                if err_1 != nil {
                    t_1.fatalf("parseReport(%v) failed: %v", date_1, err_1)
                }
                reports_1[i] = &TelemetryReport { week_end: week_end, id: fmt::sprintf("report-%d", i) }
            }
            let (got, err_2) = reports_domain(reports_1)
            if (tt.want_err and (err_2 == nil)) or ((err_2 == nil) and not reflect::deep_equal(got, tt.want)) {
                t_1.errorf("reportsDomain() = (%v, %v), want (%v, err=%v)", got, err_2, tt.want, tt.want_err)
            }
        })
    }
}
