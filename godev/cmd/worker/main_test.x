// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module main

import encoding.json
import net.url
import strings
import testing
import time
import "github.com/google/go-cmp/cmp"
import "golang.org/x/mod/semver"
import "golang.org/x/telemetry/godev/internal/storage"
import "golang.org/x/telemetry/internal/config"
import "golang.org/x/telemetry/internal/telemetry"

let example_reports = ([telemetry::Report]) { telemetry::Report { week: "2999-01-01", last_week: "2998-01-01", x: 0.1, programs: ([&telemetry::ProgramReport]) { &telemetry::ProgramReport { program: "cmd/go", version: "go1.2.3", go_version: "go1.2.3", goos: "darwin", goarch: "arm64", counters: ({string: int64}) { "main": 1 } }, &telemetry::ProgramReport { program: "example.com/mod/pkg", version: "v2.3.4", go_version: "go1.2.3", goos: "darwin", goarch: "arm64", counters: ({string: int64}) { "main": 1, "flag:a": 2, "flag:b": 3 }, stacks: ({string: int64}) { "panic": 4 } }, &telemetry::ProgramReport { program: "example.com/mod/pkg", version: "v2.3.4-pre.1", go_version: "go1.2.3", goos: "darwin", goarch: "arm64", counters: ({string: int64}) { "flag:b": 3 }, stacks: ({string: int64}) { "panic": 2 } } }, config: "v0.0.1" }, telemetry::Report { week: "2999-01-01", last_week: "2998-01-01", x: 0.2, programs: ([&telemetry::ProgramReport]) { &telemetry::ProgramReport { program: "example.com/mod/pkg", version: "v1.2.3", go_version: "go1.2.3", goos: "darwin", goarch: "arm64", counters: ({string: int64}) { "main": 1, "flag:a": 2, "flag:b": 3 }, stacks: ({string: int64}) { "panic": 4 } }, &telemetry::ProgramReport { program: "example.com/mod/pkg", version: "v2.3.4", go_version: "go1.19.0", goos: "darwin", goarch: "arm64", counters: ({string: int64}) { "main": 1, "flag:a": 2, "flag:b": 3 }, stacks: ({string: int64}) { "panic": 4 } } }, config: "v0.0.1" }, telemetry::Report { week: "2999-01-01", last_week: "2998-01-01", x: 0.3, programs: ([&telemetry::ProgramReport]) { &telemetry::ProgramReport { program: "example.com/mod/pkg", version: "v1.2.3", go_version: "go1.2.3", goos: "linux", goarch: "amd64", counters: ({string: int64}) { "main": 4, "flag:a": 5, "flag:b": 6, "flag:c": 1 }, stacks: ({string: int64}) { "panic": 7 } } }, config: "v0.0.1" } }

export function test_group(t: &testing::T) {
    struct Args {
        reports: [telemetry::Report],
    }
    let tests = ([struct { name: string, args: Args, want: Data }]) { struct { name: string, args: Args, want: Data } { name: "single report", args: Args { reports: ([telemetry::Report]) { telemetry::Report { week: "2999-01-01", last_week: "2998-01-01", x: 0.123456789, programs: ([&telemetry::ProgramReport]) { &telemetry::ProgramReport { program: "example.com/mod/pkg", version: "v1.2.3", go_version: "go1.2.3", goos: "darwin", goarch: "arm64", counters: ({string: int64}) { "main": 1, "flag:a": 2, "flag:b": 3 }, stacks: ({string: int64}) { "panic": 4 } } }, config: "v0.0.1" } } }, want: Data { ("2999-01-01" as WeekName): ({ProgramName: {GraphName: {BucketName: {ReportID: int64}}}}) { ("example.com/mod/pkg" as ProgramName): ({GraphName: {BucketName: {ReportID: int64}}}) { ("Version" as GraphName): ({BucketName: {ReportID: int64}}) { ("v1.2.3" as BucketName): ({ReportID: int64}) { (0.1234567890 as ReportID): 1 } }, ("GOOS" as GraphName): ({BucketName: {ReportID: int64}}) { ("darwin" as BucketName): ({ReportID: int64}) { (0.1234567890 as ReportID): 1 } }, ("GOARCH" as GraphName): ({BucketName: {ReportID: int64}}) { ("arm64" as BucketName): ({ReportID: int64}) { (0.1234567890 as ReportID): 1 } }, ("GoVersion" as GraphName): ({BucketName: {ReportID: int64}}) { ("go1.2.3" as BucketName): ({ReportID: int64}) { (0.1234567890 as ReportID): 1 } }, ("main" as GraphName): ({BucketName: {ReportID: int64}}) { ("main" as BucketName): ({ReportID: int64}) { (0.1234567890 as ReportID): 1 } }, ("flag" as GraphName): ({BucketName: {ReportID: int64}}) { ("a" as BucketName): ({ReportID: int64}) { (0.1234567890 as ReportID): 2 }, ("b" as BucketName): ({ReportID: int64}) { (0.1234567890 as ReportID): 3 } } } } } } }
    for tt in tests {
        t.run(tt.name, function(t_1: &testing::T) {
            let got = group(tt.args.reports)
            {
                let diff = cmp::diff(tt.want, got)
                if diff != "" {
                    t_1.errorf("nest() mismatch (-want +got):\n%s", diff)
                }
            }
        })
    }
}

export function test_partition(t: &testing::T) {
    let normal_version = function(b: BucketName) -> BucketName {
        return (semver::major_minor((b as string)) as BucketName)
    }
    let normal_go_version = function(b_1: BucketName) -> BucketName {
        return (go_major_minor((b_1 as string)) as BucketName)
    }
    let example_data = group(example_reports)
    struct Args {
        program: ProgramName,
        name: GraphName,
        buckets: [BucketName],
    }
    let tests = ([struct { name: string, data: Data, args: Args, opts: PartitionOptions, want: &Chart }]) { struct { name: string, data: Data, args: Args, opts: PartitionOptions, want: &Chart } { name: "major.minor.patch version counter", data: example_data, args: Args { program: "example.com/mod/pkg", name: "Version", buckets: ([BucketName]) { "v1.2.3", "v2.3.4", "v4.5.6" } }, opts: PartitionOptions { normalize_bucket: normal_version }, want: &Chart { id: "charts:example.com/mod/pkg:Version", name: "Version", type: "partition", data: ([&Datum]) { &Datum { week: "2999-01-01", key: "v1.2", value: 2 }, &Datum { week: "2999-01-01", key: "v2.3", value: 2 }, &Datum { week: "2999-01-01", key: "v4.5", value: 0 } } } }, struct { name: string, data: Data, args: Args, opts: PartitionOptions, want: &Chart } { name: "all nonempty versions", data: example_data, args: Args { program: "example.com/mod/pkg", name: "Version", buckets: ([BucketName]) { "v1.2.3", "v2.3.4", "v4.5.6" } }, opts: PartitionOptions { ignore_empty_buckets: true }, want: &Chart { id: "charts:example.com/mod/pkg:Version", name: "Version", type: "partition", data: ([&Datum]) { &Datum { week: "2999-01-01", key: "v1.2.3", value: 2 }, &Datum { week: "2999-01-01", key: "v2.3.4", value: 2 } } } }, struct { name: string, data: Data, args: Args, opts: PartitionOptions, want: &Chart } { name: "major.minor version counter should have same result as major.minor.patch", data: example_data, args: Args { program: "example.com/mod/pkg", name: "Version", buckets: ([BucketName]) { "v1.2.3", "v2.3.4" } }, opts: PartitionOptions { normalize_bucket: normal_version }, want: &Chart { id: "charts:example.com/mod/pkg:Version", name: "Version", type: "partition", data: ([&Datum]) { &Datum { week: "2999-01-01", key: "v1.2", value: 2 }, &Datum { week: "2999-01-01", key: "v2.3", value: 2 } } } }, struct { name: string, data: Data, args: Args, opts: PartitionOptions, want: &Chart } { name: "duplicated counter should be ignored", data: example_data, args: Args { program: "example.com/mod/pkg", name: "Version", buckets: ([BucketName]) { "v1.2.3", "v2.3.4", "v1.2.3" } }, opts: PartitionOptions { normalize_bucket: normal_version }, want: &Chart { id: "charts:example.com/mod/pkg:Version", name: "Version", type: "partition", data: ([&Datum]) { &Datum { week: "2999-01-01", key: "v1.2", value: 2 }, &Datum { week: "2999-01-01", key: "v2.3", value: 2 } } } }, struct { name: string, data: Data, args: Args, opts: PartitionOptions, want: &Chart } { name: "goos counter", data: example_data, args: Args { program: "example.com/mod/pkg", name: "GOOS", buckets: ([BucketName]) { "darwin", "linux" } }, want: &Chart { id: "charts:example.com/mod/pkg:GOOS", name: "GOOS", type: "partition", data: ([&Datum]) { &Datum { week: "2999-01-01", key: "darwin", value: 2 }, &Datum { week: "2999-01-01", key: "linux", value: 1 } } } }, struct { name: string, data: Data, args: Args, opts: PartitionOptions, want: &Chart } { name: "GoVersion counter", data: example_data, args: Args { program: "example.com/mod/pkg", name: "GoVersion", buckets: ([BucketName]) { "go1.2.3", "go2.3.4" } }, opts: PartitionOptions { normalize_bucket: normal_go_version }, want: &Chart { id: "charts:example.com/mod/pkg:GoVersion", name: "GoVersion", type: "partition", data: ([&Datum]) { &Datum { week: "2999-01-01", key: "go1.2", value: 3 }, &Datum { week: "2999-01-01", key: "go2.3", value: 0 } } } }, struct { name: string, data: Data, args: Args, opts: PartitionOptions, want: &Chart } { name: "three days, multiple versions", data: Data { "2999-01-01": ({ProgramName: {GraphName: {BucketName: {ReportID: int64}}}}) { "example.com/mod/pkg": ({GraphName: {BucketName: {ReportID: int64}}}) { "Version": ({BucketName: {ReportID: int64}}) { "v1.2.3": ({ReportID: int64}) { 0.1: 2 }, "v2.3.4": ({ReportID: int64}) { 0.1: 3 } } } }, "2999-01-04": ({ProgramName: {GraphName: {BucketName: {ReportID: int64}}}}) { "example.com/mod/pkg": ({GraphName: {BucketName: {ReportID: int64}}}) { "Version": ({BucketName: {ReportID: int64}}) { "v1.2.3": ({ReportID: int64}) { 0.3: 2 }, "v2.3.4": ({ReportID: int64}) { 0.4: 5 } } } }, "2999-01-05": ({ProgramName: {GraphName: {BucketName: {ReportID: int64}}}}) { "example.com/mod/pkg": ({GraphName: {BucketName: {ReportID: int64}}}) { "Version": ({BucketName: {ReportID: int64}}) { "v2.3.4": ({ReportID: int64}) { 0.5: 6 } } } } }, args: Args { program: "example.com/mod/pkg", name: "Version", buckets: ([BucketName]) { "v1.2.3", "v2.3.4" } }, opts: PartitionOptions { normalize_bucket: normal_version }, want: &Chart { id: "charts:example.com/mod/pkg:Version", name: "Version", type: "partition", data: ([&Datum]) { &Datum { week: "2999-01-05", key: "v1.2", value: 2 }, &Datum { week: "2999-01-05", key: "v2.3", value: 3 } } } }, struct { name: string, data: Data, args: Args, opts: PartitionOptions, want: &Chart } { name: "three days, multiple GOOS", data: Data { "2999-01-01": ({ProgramName: {GraphName: {BucketName: {ReportID: int64}}}}) { "example.com/mod/pkg": ({GraphName: {BucketName: {ReportID: int64}}}) { "GOOS": ({BucketName: {ReportID: int64}}) { "darwin": ({ReportID: int64}) { 0.1: 2, 0.2: 2, 0.3: 2 }, "linux": ({ReportID: int64}) { 0.1: 2, 0.2: 2 } } } }, "2999-01-02": ({ProgramName: {GraphName: {BucketName: {ReportID: int64}}}}) { "example.com/mod/pkg": ({GraphName: {BucketName: {ReportID: int64}}}) { "GOOS": ({BucketName: {ReportID: int64}}) { "darwin": ({ReportID: int64}) { 0.4: 2, 0.5: 2 }, "linux": ({ReportID: int64}) { 0.6: 5 } } } }, "2999-01-03": ({ProgramName: {GraphName: {BucketName: {ReportID: int64}}}}) { "example.com/mod/pkg": ({GraphName: {BucketName: {ReportID: int64}}}) { "GOOS": ({BucketName: {ReportID: int64}}) { "darwin": ({ReportID: int64}) { 0.6: 3 } } } } }, args: Args { program: "example.com/mod/pkg", name: "GOOS", buckets: ([BucketName]) { "darwin", "linux" } }, want: &Chart { id: "charts:example.com/mod/pkg:GOOS", name: "GOOS", type: "partition", data: ([&Datum]) { &Datum { week: "2999-01-03", key: "darwin", value: 6 }, &Datum { week: "2999-01-03", key: "linux", value: 3 } } } }, struct { name: string, data: Data, args: Args, opts: PartitionOptions, want: &Chart } { name: "two days data, missing GOOS in first day", data: Data { "2999-01-01": ({ProgramName: {GraphName: {BucketName: {ReportID: int64}}}}) { "example.com/mod/pkg": ({GraphName: {BucketName: {ReportID: int64}}}) { "Version": ({BucketName: {ReportID: int64}}) { "v1.2": ({ReportID: int64}) { 0.1: 2 } } } }, "2999-01-02": ({ProgramName: {GraphName: {BucketName: {ReportID: int64}}}}) { "example.com/mod/pkg": ({GraphName: {BucketName: {ReportID: int64}}}) { "GOOS": ({BucketName: {ReportID: int64}}) { "darwin": ({ReportID: int64}) { 0.3: 2 }, "linux": ({ReportID: int64}) { 0.3: 2 } } } } }, args: Args { program: "example.com/mod/pkg", name: "GOOS", buckets: ([BucketName]) { "darwin", "linux" } }, want: &Chart { id: "charts:example.com/mod/pkg:GOOS", name: "GOOS", type: "partition", data: ([&Datum]) { &Datum { week: "2999-01-02", key: "darwin", value: 1 }, &Datum { week: "2999-01-02", key: "linux", value: 1 } } } }, struct { name: string, data: Data, args: Args, opts: PartitionOptions, want: &Chart } { name: "three days, missing version data all days", data: Data { "2999-01-01": ({ProgramName: {GraphName: {BucketName: {ReportID: int64}}}}) { "example.com/mod/pkg": ({GraphName: {BucketName: {ReportID: int64}}}) { "GOOS": ({BucketName: {ReportID: int64}}) { "GOOS": ({ReportID: int64}) { 0.1: 2 }, "GOOS:darwin": ({ReportID: int64}) { 0.1: 2 } } } }, "2999-01-02": ({ProgramName: {GraphName: {BucketName: {ReportID: int64}}}}) { "example.com/mod/pkg": ({GraphName: {BucketName: {ReportID: int64}}}) { "GOOS": ({BucketName: {ReportID: int64}}) { "GOOS": ({ReportID: int64}) { 0.6: 5 }, "GOOS:linux": ({ReportID: int64}) { 0.6: 5 } } } }, "2999-01-03": ({ProgramName: {GraphName: {BucketName: {ReportID: int64}}}}) { "example.com/mod/pkg": ({GraphName: {BucketName: {ReportID: int64}}}) { "GOOS": ({BucketName: {ReportID: int64}}) { "GOOS": ({ReportID: int64}) { 0.6: 3 }, "GOOS:darwin": ({ReportID: int64}) { 0.6: 3 } } } } }, args: Args { program: "example.com/mod/pkg", name: "Version", buckets: ([BucketName]) { "v1.2.3", "v2.3.4" } }, opts: PartitionOptions { normalize_bucket: normal_version }, want: nil } }
    for tc in tests {
        t.run(tc.name, function(t_1: &testing::T) {
            let got = tc.data.partition(tc.args.program, tc.args.name, tc.args.buckets, tc.opts)
            {
                let diff = cmp::diff(tc.want, got)
                if diff != "" {
                    t_1.errorf("partition() mismatch (-want +got):\n%s", diff)
                }
            }
        })
    }
}

export function test_charts(t: &testing::T) {
    let example_data = group(example_reports)
    let cfg = &config::Config { UploadConfig: &telemetry::UploadConfig { goos: ([string]) { "darwin" }, goarch: ([string]) { "amd64" }, go_version: ([string]) { "go1.2.3", "go1.19.0" }, sample_rate: 1, programs: ([&telemetry::ProgramConfig]) { &telemetry::ProgramConfig { name: "cmd/go", versions: ([string]) { "go1.2.3" }, counters: ([telemetry::CounterConfig]) { telemetry::CounterConfig { name: "main" } } }, &telemetry::ProgramConfig { name: "cmd/compiler", versions: ([string]) { "go1.2.3" }, counters: ([telemetry::CounterConfig]) { telemetry::CounterConfig { name: "count1" } } }, &telemetry::ProgramConfig { name: "example.com/mod/pkg", versions: ([string]) { "v2.3.4", "v2.3.4-pre.1", "v0.15.0" }, counters: ([telemetry::CounterConfig]) { telemetry::CounterConfig { name: "count2" }, telemetry::CounterConfig { name: "flag:{a,b,c}" } } } } } }
    let want = &Chartdata { date_range: ([string; 2]) { "2999-01-01", "2999-01-01" }, programs: ([&Program]) { &Program { id: "charts:cmd/go", name: "cmd/go", charts: ([&Chart]) { &Chart { id: "charts:cmd/go:GOOS", name: "GOOS", type: "partition", data: ([&Datum]) { &Datum { week: "2999-01-01", key: "darwin", value: 1 } } }, &Chart { id: "charts:cmd/go:GoVersion", name: "GoVersion", type: "partition", data: ([&Datum]) { &Datum { week: "2999-01-01", key: "go1.2", value: 1 } } }, &Chart { id: "charts:cmd/go:main", name: "main", type: "partition", data: ([&Datum]) { &Datum { week: "2999-01-01", key: "main", value: 1 } } } } }, &Program { id: "charts:cmd/compiler", name: "cmd/compiler" }, &Program { id: "charts:example.com/mod/pkg", name: "example.com/mod/pkg", charts: ([&Chart]) { &Chart { id: "charts:example.com/mod/pkg:Version", name: "Version", type: "partition", data: ([&Datum]) { &Datum { week: "2999-01-01", key: "v2.3.4-pre.1", value: 1 }, &Datum { week: "2999-01-01", key: "v2.3.4", value: 2 } } }, &Chart { id: "charts:example.com/mod/pkg:GOOS", name: "GOOS", type: "partition", data: ([&Datum]) { &Datum { week: "2999-01-01", key: "darwin", value: 2 } } }, &Chart { id: "charts:example.com/mod/pkg:GOARCH", name: "GOARCH", type: "partition", data: ([&Datum]) { &Datum { week: "2999-01-01", key: "amd64", value: 1 } } }, &Chart { id: "charts:example.com/mod/pkg:GoVersion", name: "GoVersion", type: "partition", data: ([&Datum]) { &Datum { week: "2999-01-01", key: "go1.2", value: 3 }, &Datum { week: "2999-01-01", key: "go1.19", value: 1 } } }, &Chart { id: "charts:example.com/mod/pkg:flag", name: "flag", type: "partition", data: ([&Datum]) { &Datum { week: "2999-01-01", key: "a", value: 3 }, &Datum { week: "2999-01-01", key: "b", value: 3 }, &Datum { week: "2999-01-01", key: "c", value: 1 } } } } } }, num_reports: 1 }
    let got = charts(cfg, "2999-01-01", "2999-01-01", example_data, ([float]) { 0.12345 })
    {
        let diff = cmp::diff(want, got)
        if diff != "" {
            t.errorf("charts = %+v\n, (-want +got): %v", got, diff)
        }
    }
}

export function test_write_count(t: &testing::T) {
    struct KeyValue {
        week: WeekName,
        program: ProgramName,
        chart: GraphName,
        bucket: BucketName,
        x: ReportID,
        value: int64,
    }
    let testcases = ([struct { name: string, inputs: [KeyValue], want: [KeyValue] }]) { struct { name: string, inputs: [KeyValue], want: [KeyValue] } { name: "program version counter should have value", inputs: ([KeyValue]) { KeyValue { week: "2987-07-01", program: "golang.org/x/tools/gopls", chart: "Version", bucket: "v0.15.3", x: 0.00009, value: 1 } }, want: ([KeyValue]) { KeyValue { week: "2987-07-01", program: "golang.org/x/tools/gopls", chart: "Version", bucket: "v0.15.3", x: 0.00009, value: 1 } } }, struct { name: string, inputs: [KeyValue], want: [KeyValue] } { name: "only one count with same prefix and counter", inputs: ([KeyValue]) { KeyValue { week: "2987-06-30", program: "cmd/go", chart: "go/invocations", bucket: "go/invocations", x: 0.86995, value: 84 } }, want: ([KeyValue]) { KeyValue { week: "2987-06-30", program: "cmd/go", chart: "go/invocations", bucket: "go/invocations", x: 0.86995, value: 84 } } }, struct { name: string, inputs: [KeyValue], want: [KeyValue] } { name: "overwrite values when calling multiple times", inputs: ([KeyValue]) { KeyValue { week: "2987-06-30", program: "golang.org/x/tools/gopls", chart: "GOOS", bucket: "windows", x: 0.86018, value: 1 }, KeyValue { week: "2987-06-30", program: "golang.org/x/tools/gopls", chart: "GOOS", bucket: "windows", x: 0.86018, value: 2 }, KeyValue { week: "2987-06-30", program: "golang.org/x/tools/gopls", chart: "GOOS", bucket: "windows", x: 0.86018, value: 3 } }, want: ([KeyValue]) { KeyValue { week: "2987-06-30", program: "golang.org/x/tools/gopls", chart: "GOOS", bucket: "windows", x: 0.86018, value: 3 } } }, struct { name: string, inputs: [KeyValue], want: [KeyValue] } { name: "multiple counters", inputs: ([KeyValue]) { KeyValue { week: "2987-06-30", program: "golang.org/x/tools/gopls", chart: "GOOS", bucket: "windows", x: 0.86018, value: 2 }, KeyValue { week: "2987-06-30", program: "golang.org/x/tools/gopls", chart: "GOOS", bucket: "linux", x: 0.86018, value: 4 } }, want: ([KeyValue]) { KeyValue { week: "2987-06-30", program: "golang.org/x/tools/gopls", chart: "GOOS", bucket: "windows", x: 0.86018, value: 2 }, KeyValue { week: "2987-06-30", program: "golang.org/x/tools/gopls", chart: "GOOS", bucket: "linux", x: 0.86018, value: 4 } } } }
    for tc in testcases {
        t.run(tc.name, function(t_1: &testing::T) {
            let d = make(Data)
            for input in tc.inputs {
                d.write_count(input.week, input.program, input.chart, input.bucket, input.x, input.value)
            }
            for want in tc.want {
                let got = d[want.week][want.program][want.chart][want.bucket][want.x]
                if want.value != got {
                    t_1.errorf("d[%q][%q][%q][%q][%v] = %v, want %v", want.week, want.program, want.chart, want.bucket, want.x, got, want.value)
                }
            }
        })
    }
}

export function test_parse_date_range(t: &testing::T) {
    let testcases = ([struct { name: string, url: string, want_start: time::Time, want_end: time::Time, want_err: boolean }]) { struct { name: string, url: string, want_start: time::Time, want_end: time::Time, want_err: boolean } { name: "regular key start & end input", url: "http://localhost:8082/chart/?start=2024-06-10&end=2024-06-17", want_start: time::date(2024, 06, 10, 0, 0, 0, 0, time::utc), want_end: time::date(2024, 06, 17, 0, 0, 0, 0, time::utc) }, struct { name: string, url: string, want_start: time::Time, want_end: time::Time, want_err: boolean } { name: "regular key date input", url: "http://localhost:8082/chart/?date=2024-06-11", want_start: time::date(2024, 06, 11, 0, 0, 0, 0, time::utc), want_end: time::date(2024, 06, 11, 0, 0, 0, 0, time::utc) }, struct { name: string, url: string, want_start: time::Time, want_end: time::Time, want_err: boolean } { name: "malformatted value for start", url: "http://localhost:8082/chart/?start=2024-066-01&end=2024-06-17", want_err: true }, struct { name: string, url: string, want_start: time::Time, want_end: time::Time, want_err: boolean } { name: "malformatted value for start", url: "http://localhost:8082/chart/?start=2024-06-10&end=2024-06-179", want_err: true }, struct { name: string, url: string, want_start: time::Time, want_end: time::Time, want_err: boolean } { name: "end is earlier than start", url: "http://localhost:8082/chart/?start=2024-06-17&end=2024-06-10", want_err: true }, struct { name: string, url: string, want_start: time::Time, want_end: time::Time, want_err: boolean } { name: "have only start but missing end", url: "http://localhost:8082/chart/?start=2024-06-01", want_err: true }, struct { name: string, url: string, want_start: time::Time, want_end: time::Time, want_err: boolean } { name: "key date and start used together", url: "http://localhost:8082/chart/?start=2024-06-17&date=2024-06-19", want_err: true } }
    for tc in testcases {
        t.run(tc.name, function(t_1: &testing::T) {
            let (url_1, mutable err) = url::parse(tc.url)
            if err != nil {
                t_1.fatalf("failed to parse url %q: %v", url_1, err)
            }
            let (got_start, got_end, _tmp) = parse_date_range(url_1)
            err = _tmp
            if tc.want_err and (err == nil) {
                t_1.errorf("parseDateRange %v should return error but return nil", tc.url)
            }
            if not tc.want_err and (err != nil) {
                t_1.errorf("parseDateRange %v should return nil but return error: %v", tc.url, err)
            }
            if not tc.want_err {
                if not got_start.equal(tc.want_start) or not got_end.equal(tc.want_end) {
                    t_1.errorf("parseDateRange(%s) = (%s, %s), want (%s, %s)", tc.url, got_start.format(telemetry::DATE_ONLY), got_end.format(telemetry::DATE_ONLY), tc.want_start.format(telemetry::DATE_ONLY), tc.want_end.format(telemetry::DATE_ONLY))
                }
            }
        })
    }
}

export function test_read_merged_reports(t: &testing::T) {
    let ctx = t.context()
    let (merge, mutable err) = storage::new_fs_bucket(ctx, t.temp_dir(), "merge")
    if err != nil {
        t.fatal(err)
    }
    let want = ([telemetry::Report]) { telemetry::Report { week: "2026-06-20", x: 0.1, programs: ([&telemetry::ProgramReport]) { &telemetry::ProgramReport { program: "cmd/go", stacks: ({string: int64}) { "crash/crash\n" + strings::repeat("a", 70 * 1024): 1 } } } }, telemetry::Report { week: "2026-06-20", x: 0.2 } }
    let (w, _tmp) = merge.object("2026-06-20.json").new_writer(ctx)
    err = _tmp
    if err != nil {
        t.fatal(err)
    }
    let enc = json::new_encoder(w)
    for r in want {
        {
            let mutable err_1 = enc.encode(r)
            if err_1 != nil {
                t.fatal(err_1)
            }
        }
    }
    {
        let mutable err_2 = w.close()
        if err_2 != nil {
            t.fatal(err_2)
        }
    }
    let (got, _tmp_1) = read_merged_reports(ctx, "2026-06-20.json", &storage::API { merge: merge })
    err = _tmp_1
    if err != nil {
        t.fatalf("readMergedReports: %v", err)
    }
    {
        let diff = cmp::diff(want, got)
        if diff != "" {
            t.errorf("readMergedReports mismatch (-want +got):\n%s", diff)
        }
    }
}
