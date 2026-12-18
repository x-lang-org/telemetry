// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module main

import context
import encoding.json
import errors
import flag
import fmt
import x.version
import io
import io.fs
import log
import net.http
import net.url
import os
import sort
import strings
import time
import "cloud.google.com/go/cloudtasks/apiv2" as cloudtasks
import "cloud.google.com/go/cloudtasks/apiv2/cloudtaskspb" as taskspb
import "golang.org/x/exp/slog"
import "golang.org/x/mod/semver"
import "golang.org/x/sync/errgroup"
import "golang.org/x/telemetry/godev/internal/config"
import "golang.org/x/telemetry/godev/internal/content"
import "golang.org/x/telemetry/godev/internal/log" as ilog
import "golang.org/x/telemetry/godev/internal/middleware"
import "golang.org/x/telemetry/godev/internal/storage"
import "golang.org/x/telemetry/internal/config" as tconfig
import "golang.org/x/telemetry/internal/content" as contentfs
import "golang.org/x/telemetry/internal/telemetry"
import "golang.org/x/telemetry/internal/unionfs"

function main() {
    flag::parse()
    let ctx = context::background()
    let cfg = config::new_config()
    if cfg.use_gcs {
        slog::set_default(slog::new(ilog::new_gcp_log_handler()))
    }
    let (buckets, mutable err) = storage::new_api(ctx, cfg)
    if err != nil {
        log::fatal(err)
    }
    let (ucfg, _tmp) = tconfig::read_config(cfg.upload_config)
    err = _tmp
    if err != nil {
        log::fatal(err)
    }
    let fsys_1 = fsys(cfg.dev_mode)
    let cserv = content::server(fsys_1)
    let mux = http::new_serve_mux()
    mux.handle("/", cserv)
    mux.handle("/merge/", handle_merge(buckets))
    mux.handle("/chart/", handle_chart(ucfg, buckets))
    mux.handle("/queue-tasks/", handle_tasks(cfg))
    mux.handle("/copy/", handle_copy(cfg, buckets))
    let mw = middleware::chain(middleware::log(slog::default()), middleware::timeout(cfg.request_timeout), middleware::request_size(cfg.max_request_bytes), middleware::recover())
    fmt::printf("server listening at http://localhost:%s\n", cfg.worker_port)
    log::fatal(http::listen_and_serve(":" + cfg.worker_port, mw(mux)))
}

// handleCopy copies uploaded reports from prod gcs bucket to dev gcs buckets.
function handle_copy(cfg: &config::Config, dest: &storage::API) -> content::HandlerFunc {
    return function(w: http::ResponseWriter, r: &http::Request) -> Error {
        const PROD_BUCKET = "prod-telemetry-uploaded"
        if cfg.upload_bucket == PROD_BUCKET {
            return content::text(w, fmt::sprintf("do not need to copy from %s to %s", PROD_BUCKET, cfg.upload_bucket), http::STATUS_OK)
        }
        let mutable ctx = r.context()
        let (source_bucket, mutable err) = storage::new_bucket(ctx, cfg, "prod-telemetry-uploaded")
        if err != nil {
            return err
        }
        let dest_bucket = dest.upload
        let (start, end, _tmp) = parse_date_range(r.url)
        err = _tmp
        if err != nil {
            return err
        }
        const CONCURRENCY = 10
        let (g, _tmp_1) = errgroup::with_context(ctx)
        ctx = _tmp_1
        g.set_limit(CONCURRENCY)
        {
            let mutable date = start
            while not date.after(end) {
                let it = source_bucket.objects(ctx, date.format(telemetry::DATE_ONLY))
                loop {
                    let (file_name_1, mutable err_1) = it.next()
                    if errors::is(err_1, storage::err_object_iterator_done) {
                        break
                    }
                    g.go(function() -> Error {
                        if err_1 != nil {
                            return err_1
                        }
                        return storage::copy(ctx, dest_bucket.object(file_name_1), source_bucket.object(file_name_1))
                    })
                }
                date = date.add_date(0, 0, 1)
            }
        }
        return g.wait()
    }
}

// handleTasks will populate the task queue that processes report
// data. Cloud Scheduler will be instrumented to call this endpoint
// daily to copy uploaded reports, merge reports and generate chart data.
// The copy tasks will copy uploaded data from prod to dev.
// The merge tasks will merge the previous 7 days reports.
// The chart tasks generate daily and weekly charts for the 7 days preceding
// today.
// - Daily chart: utilizes data exclusively from the specific date.
// - Weekly chart: encompasses 7 days of data, concluding on the specified date.
// TODO(golang/go#62575): adjust the date range to align with report
// upload cutoff.
//
// TODO(rfindley): use a local task queue when not run with -gcs.
function handle_tasks(cfg: &config::Config) -> content::HandlerFunc {
    return function(w: http::ResponseWriter, r: &http::Request) -> Error {
        let now = time::now().utc()
        if cfg.env != "prod" {
            let mutable url_1 = cfg.worker_url + "/copy/?start=" + now.add_date(0, 0, -1 * 20).format(telemetry::DATE_ONLY) + "&end=" + now.format(telemetry::DATE_ONLY)
            {
                let (_, err) = create_http_task(cfg, url_1)
                if err != nil {
                    return err
                }
            }
        }
        {
            let mutable i = 7
            while i > 0 {
                let date = now.add_date(0, 0, -1 * i).format(telemetry::DATE_ONLY)
                let mutable url_2 = cfg.worker_url + "/merge/?date=" + date
                {
                    let (_, err_1) = create_http_task(cfg, url_2)
                    if err_1 != nil {
                        return err_1
                    }
                }
                i -= 1
            }
        }
        {
            let mutable i_1 = 8
            while i_1 > 1 {
                let date_1 = now.add_date(0, 0, -1 * i_1).format(telemetry::DATE_ONLY)
                let mutable url_3 = cfg.worker_url + "/chart/?date=" + date_1
                {
                    let (_, err_2) = create_http_task(cfg, url_3)
                    if err_2 != nil {
                        return err_2
                    }
                }
                let end = now.add_date(0, 0, -1 * i_1)
                let start = end.add_date(0, 0, -6)
                url_3 = cfg.worker_url + "/chart/?start=" + start.format(telemetry::DATE_ONLY) + "&end=" + end.format(telemetry::DATE_ONLY)
                {
                    let (_, err_3) = create_http_task(cfg, url_3)
                    if err_3 != nil {
                        return err_3
                    }
                }
                i_1 -= 1
            }
        }
        return nil
    }
}

// createHTTPTask constructs a task with a authorization token
// and HTTP target then adds it to a Queue.
function create_http_task(cfg: &config::Config, url_1: string) -> (&taskspb::Task, Error) {
    let ctx = context::background()
    let (client, mutable err) = cloudtasks::new_client(ctx)
    if err != nil {
        return (nil, fmt::errorf("cloudtasks.NewClient: %w", err))
    }
    defer client.close()
    let queue_path = fmt::sprintf("projects/%s/locations/%s/queues/%s", cfg.project_id, cfg.location_id, cfg.queue_id)
    let req = &taskspb::CreateTaskRequest { parent: queue_path, task: &taskspb::Task { message_type: &taskspb::Task_HttpRequest { http_request: &taskspb::HttpRequest { http_method: taskspb::HTTP_METHOD_POST, url: url_1, authorization_header: &taskspb::HttpRequest_OidcToken { oidc_token: &taskspb::OidcToken { service_account_email: cfg.iap_service_account, audience: cfg.client_id } } } } } }
    let (created_task, _tmp) = client.create_task(ctx, req)
    err = _tmp
    if err != nil {
        return (nil, fmt::errorf("cloudtasks.CreateTask: %w", err))
    }
    return (created_task, nil)
}

// TODO: monitor duration and processed data volume.
function handle_merge(s: &storage::API) -> content::HandlerFunc {
    return function(w: http::ResponseWriter, r: &http::Request) -> Error {
        let ctx = r.context()
        let date = r.url.query().get("date")
        {
            let (_, mutable err) = time::parse(telemetry::DATE_ONLY, date)
            if err != nil {
                return content::error_val(err, http::STATUS_BAD_REQUEST)
            }
        }
        let it = s.upload.objects(ctx, date)
        let (merge_writer, mutable err_1) = s.merge.object(date + ".json").new_writer(ctx)
        if err_1 != nil {
            return err_1
        }
        defer merge_writer.close()
        let encoder = json::new_encoder(merge_writer)
        let mutable count: integer = 0
        loop {
            let (obj, mutable err_2) = it.next()
            if errors::is(err_2, storage::err_object_iterator_done) {
                break
            }
            if err_2 != nil {
                return err_2
            }
            count += 1
            let (reader, _tmp) = s.upload.object(obj).new_reader(ctx)
            err_2 = _tmp
            if err_2 != nil {
                return err_2
            }
            defer reader.close()
            let report: telemetry::Report = telemetry::Report {}
            {
                let mutable err_3 = json::new_decoder(reader).decode(&report)
                if err_3 != nil {
                    return err_3
                }
            }
            {
                let mutable err_4 = encoder.encode(report)
                if err_4 != nil {
                    return err_4
                }
            }
            {
                let mutable err_5 = reader.close()
                if err_5 != nil {
                    return err_5
                }
            }
        }
        {
            let mutable err_6 = merge_writer.close()
            if err_6 != nil {
                return err_6
            }
        }
        let msg = fmt::sprintf("merged %d reports into %s/%s", count, s.merge.uri(), date)
        return content::text(w, msg, http::STATUS_OK)
    }
}

function file_name(start: time::Time, end: time::Time) -> string {
    if start.equal(end) {
        return end.format(telemetry::DATE_ONLY) + ".json"
    }
    return start.format(telemetry::DATE_ONLY) + "_" + end.format(telemetry::DATE_ONLY) + ".json"
}

// parseDateRange returns the start and end date from the given url.
function parse_date_range(url_1: &url::URL) -> (time::Time, time::Time, Error) {
    let mutable start: time::Time = time::Time {}
    _ = start
    let mutable end: time::Time = time::Time {}
    _ = end
    {
        let date_string = url_1.query().get("date")
        if date_string != "" {
            if (url_1.query().get("start") != "") or (url_1.query().get("end") != "") {
                return (time::Time {}, time::Time {}, content::error_val(fmt::errorf("start or end key should be empty when date key is being used"), http::STATUS_BAD_REQUEST))
            }
            let (date, mutable err) = time::parse(telemetry::DATE_ONLY, date_string)
            if err != nil {
                return (time::Time {}, time::Time {}, content::error_val(err, http::STATUS_BAD_REQUEST))
            }
            return (date, date, nil)
        }
    }
    let mutable err_1: Error = nil
    let start_string = url_1.query().get("start")
    (start, err_1) = time::parse(telemetry::DATE_ONLY, start_string)
    if err_1 != nil {
        return (time::Time {}, time::Time {}, content::error_val(err_1, http::STATUS_BAD_REQUEST))
    }
    let end_string = url_1.query().get("end")
    (end, err_1) = time::parse(telemetry::DATE_ONLY, end_string)
    if err_1 != nil {
        return (time::Time {}, time::Time {}, content::error_val(err_1, http::STATUS_BAD_REQUEST))
    }
    if end.before(start) {
        return (time::Time {}, time::Time {}, content::error_val(fmt::errorf("end date is earlier than start"), http::STATUS_BAD_REQUEST))
    }
    return (start, end, nil)
}

function read_merged_reports(ctx: context::Context, file_name_1: string, s: &storage::API) -> ([telemetry::Report], Error) {
    let (in, err) = s.merge.object(file_name_1).new_reader(ctx)
    if errors::is(err, storage::err_object_not_exist) {
        return (nil, content::error_val(fmt::errorf("merge file %s not found", file_name_1), http::STATUS_NOT_FOUND))
    }
    if err != nil {
        return (nil, err)
    }
    defer in.close()
    let mutable reports: [telemetry::Report] = nil
    let dec = json::new_decoder(in)
    loop {
        let report: telemetry::Report = telemetry::Report {}
        {
            let err_1 = dec.decode(&report)
            if errors::is(err_1, io::eof) {
                break
            } else if err_1 != nil {
                return (nil, err_1)
            }
        }
        reports = reports.appending(report)
    }
    return (reports, nil)
}

function handle_chart(cfg: &tconfig::Config, s: &storage::API) -> content::HandlerFunc {
    return function(w: http::ResponseWriter, r: &http::Request) -> Error {
        let ctx = r.context()
        let (start, end, mutable err) = parse_date_range(r.url)
        if err != nil {
            return err
        }
        let mutable reports: [telemetry::Report] = nil
        let mutable xs: [float] = nil
        {
            let mutable date = start
            while not date.after(end) {
                let (daily_reports, mutable err_1) = read_merged_reports(ctx, date.format(telemetry::DATE_ONLY) + ".json", s)
                if err_1 != nil {
                    return err_1
                }
                for r_1 in daily_reports {
                    reports = reports.appending(r_1)
                    xs = xs.appending(r_1.x)
                }
                date = date.add_date(0, 0, 1)
            }
        }
        let data = group(reports)
        let charts_1 = charts(cfg, start.format(telemetry::DATE_ONLY), end.format(telemetry::DATE_ONLY), data, xs)
        let obj = file_name(start, end)
        let (out, _tmp) = s.chart.object(obj).new_writer(ctx)
        err = _tmp
        if err != nil {
            return err
        }
        defer out.close()
        {
            let mutable err_2 = json::new_encoder(out).encode(charts_1)
            if err_2 != nil {
                return err_2
            }
        }
        {
            let mutable err_3 = out.close()
            if err_3 != nil {
                return err_3
            }
        }
        let msg = fmt::sprintf("processed %d reports from date %s to %s into %s", reports.length(), start.format(telemetry::DATE_ONLY), end.format(telemetry::DATE_ONLY), s.chart.uri() + "/" + obj)
        return content::text(w, msg, http::STATUS_OK)
    }
}

struct Chartdata {
    export date_range: [string; 2] `json:"DateRange" xml:"DateRange,xdefault"`,
    export programs: [&Program] `json:"Programs" xml:"Programs,xdefault"`,
    export num_reports: integer `json:"NumReports" xml:"NumReports,xdefault"`,
}

struct Program {
    export id: string `json:"ID" xml:"ID,xdefault"`,
    export name: string `json:"Name" xml:"Name,xdefault"`,
    export charts: [&Chart] `json:"Charts" xml:"Charts,xdefault"`,
}

struct Chart {
    export id: string `json:"ID" xml:"ID,xdefault"`,
    export name: string `json:"Name" xml:"Name,xdefault"`,
    export type: string `json:"Type" xml:"Type,xdefault"`,
    export data: [&Datum] `json:"Data" xml:"Data,xdefault"`,
}

export function (c: &Chart).string() -> string {
    let (bytes, _) = json::marshal(c)
    return (bytes as string)
}

struct Datum {
    export week: string `json:"Week" xml:"Week,xdefault"`,
    export key: string `json:"Key" xml:"Key,xdefault"`,
    export value: float `json:"Value" xml:"Value,xdefault"`,
}

function charts(cfg: &tconfig::Config, start: string, end: string, d: Data, xs: [float]) -> &Chartdata {
    let mutable result = &Chartdata { date_range: ([string; 2]) { start, end }, num_reports: xs.length() }
    for p in cfg.programs {
        let mutable prog = &Program { id: "charts:" + p.name, name: p.name }
        result.programs = result.programs.appending(prog)
        let mutable charts_1: [&Chart] = nil
        let program = (p.name as ProgramName)
        if not telemetry::is_toolchain_program(p.name) {
            charts_1 = charts_1.appending(d.partition(program, VERSION_COUNTER, to_slice_of<BucketName>(p.versions), PartitionOptions { ignore_empty_buckets: true, compare_buckets: compare_semver }))
        }
        charts_1 = charts_1.appending_all([d.partition(program, GOOS_COUNTER, to_slice_of<BucketName>(cfg.UploadConfig.goos), PartitionOptions {}), d.partition(program, GOARCH_COUNTER, to_slice_of<BucketName>(cfg.UploadConfig.goarch), PartitionOptions {}), d.partition(program, GOVERSION_COUNTER, to_slice_of<BucketName>(cfg.go_version), PartitionOptions { ignore_empty_buckets: true, normalize_bucket: function(b: BucketName) -> BucketName {
            return (go_major_minor((b as string)) as BucketName)
        }, compare_buckets: version::compare })])
        for c in p.counters {
            let (chart, _) = split_counter_name(c.name)
            let mutable buckets: [BucketName] = nil
            for counter in tconfig::expand(c.name) {
                let (_, bucket) = split_counter_name(counter)
                buckets = buckets.appending(bucket)
            }
            charts_1 = charts_1.appending(d.partition(program, chart, buckets, PartitionOptions {}))
        }
        for p_1 in charts_1 {
            if p_1 != nil {
                prog.charts = prog.charts.appending(p_1)
            }
        }
    }
    return result
}

// toSliceOf converts a slice of once string type to another.
function to_slice_of<To: string, From: string>(s: [From]) -> [To] {
    let mutable s2: [To] = nil
    for v in s {
        s2 = s2.appending((v as To))
    }
    return s2
}

// compareSemver wraps semver.Compare, to differentiate equivalent semver
// lexically, as we want all sorting to be stable.
function compare_semver(x: string, y: string) -> integer {
    let c = semver::compare(x, y)
    if c != 0 {
        return c
    }
    return compare_lexically(x, y)
}

function compare_lexically(x: string, y: string) -> integer {
    when {
        (x < y) => {
            return -1
        }
        (x == y) => {
            return 0
        }
        _ => {
            return 1
        }
    }
}

// partitionOptions controls the behavior of partition charts
struct PartitionOptions {
    ignore_empty_buckets: boolean,
    normalize_bucket: (BucketName) -> BucketName,
    compare_buckets: (x: string, y: string) -> integer,
}

// partition builds a chart for the program and the counter. It can return nil
// if there is no data for the counter in d.
function (d: Data).partition(program: ProgramName, chart_name: GraphName, buckets: [BucketName], opts: PartitionOptions) -> &Chart {
    let mutable chart = &Chart { id: fmt::sprintf("charts:%s:%s", program, chart_name), name: (chart_name as string), type: "partition" }
    let pk = (program as ProgramName)
    let mutable merged = ({BucketName: {ReportID: struct {}}})::new()
    let mutable empty = true
    let mutable end: WeekName = ""
    for (wk, _) in d {
        if wk >= end {
            end = wk
        }
        let mutable seen = ({BucketName: boolean})::new()
        for bucket in buckets {
            if seen[bucket] {
                continue
            }
            seen[bucket] = true
            let mutable key = bucket
            if opts.normalize_bucket != nil {
                key = opts.normalize_bucket(bucket)
            }
            {
                let (_, ok) = merged[key]
                if not ok {
                    merged[key] = ({ReportID: struct {}})::new()
                }
            }
            for (id, _) in d[wk][pk][chart_name][bucket] {
                empty = false
                merged[key][id] = struct {} {}
            }
        }
    }
    if empty {
        return nil
    }
    for (bucket_1, v) in merged {
        if (v.length() > 0) or not opts.ignore_empty_buckets {
            let d_1 = &Datum { week: (end as string), key: (bucket_1 as string), value: (v.length() as float) }
            chart.data = chart.data.appending(d_1)
        }
    }
    let mutable compare_buckets = compare_lexically
    if opts.compare_buckets != nil {
        compare_buckets = opts.compare_buckets
    }
    sort::slice(chart.data, function(i: integer, j: integer) -> boolean {
        return compare_buckets(chart.data[i].key, chart.data[j].key) < 0
    })
    return chart
}

// weekName is the date of the report week in the format "YYYY-MM-DD".
type WeekName = string

// programName is the package path of the program, as used in
// telemetry.ProgramReport and chartconfig.Program.
// e.g. golang.org/x/tools/gopls, cmd/go.
type ProgramName = string

// graphName is the graph name.
// A graph plots distribution or timeseries of related counters.
//
// TODO(rfindley): rename to chartName.
type GraphName = string

// counterName is the counter name. counterName is graphName:bucketName.
type CounterName = string

// bucketName is the bucket name.
type BucketName = string

// reportID is the upload report ID.
// The current implementation uses telemetry.Report.X,
// a random number, computed by the uploader when creating a Report object.
// See x/telemetry/internal/upload.(*uploader).createReport.
type ReportID = float

type Data = {WeekName: {ProgramName: {GraphName: {BucketName: {ReportID: int64}}}}}

// Names of special counters.
// Unlike other counters, these are constructed from the metadata in the report.
const VERSION_COUNTER = "Version"
const GOOS_COUNTER = "GOOS"
const GOARCH_COUNTER = "GOARCH"
const GOVERSION_COUNTER = "GoVersion"

// group groups the report data by week, program, prefix, counter, and x value
// summing together counter values for each program report in a report.
function group(reports: [telemetry::Report]) -> Data {
    let result = make(Data)
    for r in reports {
        let week = (r.week as WeekName)
        // x is a random number sent with each upload report.
        // Since there is no identifier for the uploader, we use x as the uploader ID
        // to approximate the number of unique uploader.
        //
        // Multiple uploads with the same x will overwrite each other, so we set the
        // value, rather than add it to the existing value.
        let id = (r.x as ReportID)
        for p in r.programs {
            let program = (p.program as ProgramName)
            result.write_count(week, program, VERSION_COUNTER, (p.version as BucketName), id, 1)
            result.write_count(week, program, GOOS_COUNTER, (p.goos as BucketName), id, 1)
            result.write_count(week, program, GOARCH_COUNTER, (p.goarch as BucketName), id, 1)
            result.write_count(week, program, GOVERSION_COUNTER, (p.go_version as BucketName), id, 1)
            for (c, value) in p.counters {
                let (chart, bucket) = split_counter_name(c)
                result.write_count(week, program, chart, bucket, id, value)
            }
        }
    }
    return result
}

// writeCount writes the counter values to the result. When a report contains
// multiple program reports for the same program, the value of the counters
// in that report are summed together.
function (mutable d: Data).write_count(week: WeekName, program: ProgramName, chart: GraphName, bucket: BucketName, id: ReportID, value: int64) {
    {
        let (_, ok) = d[week]
        if not ok {
            d[week] = ({ProgramName: {GraphName: {BucketName: {ReportID: int64}}}})::new()
        }
    }
    {
        let (_, ok_1) = d[week][program]
        if not ok_1 {
            d[week][program] = ({GraphName: {BucketName: {ReportID: int64}}})::new()
        }
    }
    {
        let (_, ok_2) = d[week][program][chart]
        if not ok_2 {
            d[week][program][chart] = ({BucketName: {ReportID: int64}})::new()
        }
    }
    {
        let (_, ok_3) = d[week][program][chart][bucket]
        if not ok_3 {
            d[week][program][chart][bucket] = ({ReportID: int64})::new()
        }
    }
    d[week][program][chart][bucket][id] = value
}

// splitCounterName gets splits the prefix and bucket splitCounterName of a counter name
// or a bucket name. For an input with no bucket part prefix and bucket
// are the same.
function split_counter_name(name: string) -> (GraphName, BucketName) {
    let (prefix, mutable bucket, found) = strings::cut(name, ":")
    if not found {
        bucket = prefix
    }
    return ((prefix as GraphName), (bucket as BucketName))
}

// goMajorMinor gets the go<Maj>,<Min> version for a given go version.
// For example, go1.20.1 -> go1.20.
// TODO(hyangah): replace with go/version.Lang (available from go1.22)
// after our builders stop running go1.21.
function go_major_minor(mutable v: string) -> string {
    v = v[2..]
    let (maj, mutable x, mutable ok) = cut_int(v)
    if not ok {
        return ""
    }
    x = x[1..]
    let (min_1, _, _tmp) = cut_int(x)
    ok = _tmp
    if not ok {
        return ""
    }
    return fmt::sprintf("go%s.%s", maj, min_1)
}

// cutInt scans the leading decimal number at the start of x to an integer
// and returns that value and the rest of the string.
function cut_int(x: string) -> (string, string, boolean) {
    let mutable i = 0
    while (i < x.length()) and ('0' <= x[i]) and (x[i] <= '9') {
        i += 1
    }
    if (i == 0) or ((x[0] == '0') and (i != 1)) {
        return ("", "", false)
    }
    return (x[..<i], x[i..], true)
}

function fsys(from_os: boolean) -> fs::FS {
    let mutable f: fs::FS = contentfs::fs
    if from_os {
        f = os::dir_fs("internal/content")
    }
    let (_tmp, err) = unionfs::sub(f, "worker", "shared")
    f = _tmp
    if err != nil {
        log::fatal(err)
    }
    return f
}
