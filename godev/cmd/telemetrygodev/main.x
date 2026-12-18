// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Telemetrygodev serves the telemetry.go.dev website.

module main

import context
import embed as _
import encoding.json
import errors
import flag
import fmt
import io
import io.fs
import log
import net.http
import os
import strings
import time
import "golang.org/x/exp/slog"
import "golang.org/x/mod/semver"
import "golang.org/x/telemetry/godev/internal/config"
import "golang.org/x/telemetry/godev/internal/content"
import "golang.org/x/telemetry/godev/internal/log" as ilog
import "golang.org/x/telemetry/godev/internal/middleware"
import "golang.org/x/telemetry/godev/internal/storage"
import "golang.org/x/telemetry/internal/chartconfig"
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
    let handler = new_handler(ctx, cfg)
    fmt::printf("server listening at http://:%s\n", cfg.server_port)
    log::fatal(http::listen_and_serve(":" + cfg.server_port, handler))
}

// renderer implements shared template rendering for handlers below.
type Renderer = (w: http::ResponseWriter, tmpl: string, page: any) -> Error

function new_handler(ctx: context::Context, cfg: &config::Config) -> http::Handler {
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
    let mux = http::new_serve_mux()
    let render = function(w: http::ResponseWriter, tmpl: string, page: any) -> Error {
        return content::template(w, fsys_1, tmpl, page, http::STATUS_OK)
    }
    let logger = slog::default()
    mux.handle("GET /", handle_root(render, fsys_1, buckets.chart, logger))
    mux.handle("GET /config", handle_config(fsys_1, ucfg))
    mux.handle("POST /upload/", handle_upload(ucfg, buckets.upload))
    mux.handle("GET /charts/{$}", handle_chart_list(render, buckets.chart))
    mux.handle("GET /charts/{date}", handle_chart(render, buckets.chart))
    mux.handle("GET /data/{$}", handle_data_list(render, buckets.merge))
    mux.handle("GET /data/{date}", handle_data(buckets.merge))
    let mw = middleware::chain(middleware::log(logger), middleware::timeout(cfg.request_timeout), middleware::request_size(cfg.max_request_bytes), middleware::recover())
    return mw(mux)
}

// breadcrumb holds a breadcrumb nav element.
//
// If Link is empty, breadcrumbs are rendered as plain text.
struct Breadcrumb {
    export link: string `json:"Link" xml:"Link,xdefault"`,
    export label: string `json:"Label" xml:"Label,xdefault"`,
}

struct IndexPage {
    export chart_title: string `json:"ChartTitle" xml:"ChartTitle,xdefault"`,
    export charts: {string: any} `json:"Charts" xml:"Charts,xdefault"`,
    export chart_error: string `json:"ChartError" xml:"ChartError,xdefault"`,
}

export function (self_recv: IndexPage).breadcrumbs() -> [Breadcrumb] {
    return ([Breadcrumb]) { Breadcrumb { link: "/", label: "Go Telemetry" }, Breadcrumb { label: "Home" } }
}

function handle_root(render: Renderer, fsys_1: fs::FS, chart_bucket: storage::BucketHandle, log_1: &slog::Logger) -> content::HandlerFunc {
    let cserv = content::server(fsys_1)
    return function(w: http::ResponseWriter, r: &http::Request) -> Error {
        if r.url.path != "/" {
            cserv.serve_http(w, r)
            return nil
        }
        let mutable page = IndexPage {}
        let ctx = r.context()
        let mutable chart_date: string = ""
        let mutable chart_obj: string = ""
        let it = chart_bucket.objects(ctx, "")
        loop {
            let (obj, err) = it.next()
            if errors::is(err, storage::err_object_iterator_done) {
                break
            } else if err != nil {
                return err
            }
            let mutable date = strings::trim_suffix(obj, ".json")
            if date == obj {
                continue
            }
            let (_, end, aggregate) = strings::cut(date, "_")
            if aggregate {
                date = end
            }
            if date >= chart_date {
                chart_date = date
                if aggregate or (date > chart_date) {
                    chart_obj = obj
                }
            }
        }
        if chart_obj == "" {
            page.chart_error = "No data."
        } else {
            page.chart_title = chart_title(chart_obj)
            let (charts, err_1) = load_charts(ctx, chart_obj, chart_bucket)
            if err_1 != nil {
                log_1.error_context(ctx, fmt::sprintf("error loading index charts: %v", err_1))
                page.chart_error = "Error loading charts."
            } else {
                page.charts = charts
            }
        }
        return render(w, "index.html", page)
    }
}

function chart_title(obj_name: string) -> string {
    let (start, end, aggregate) = strings::cut(strings::trim_suffix(obj_name, ".json"), "_")
    if aggregate {
        return fmt::sprintf("Aggregate charts for %s to %s", start, end)
    }
    return fmt::sprintf("Charts for %s", start)
}

type ChartsPage = [string]

export function (self_recv: ChartsPage).breadcrumbs() -> [Breadcrumb] {
    return ([Breadcrumb]) { Breadcrumb { link: "/", label: "Go Telemetry" }, Breadcrumb { label: "Charts" } }
}

function handle_chart_list(render: Renderer, chart_bucket: storage::BucketHandle) -> content::HandlerFunc {
    return function(w: http::ResponseWriter, r: &http::Request) -> Error {
        let it = chart_bucket.objects(r.context(), "")
        let mutable page: ChartsPage = nil
        loop {
            let (obj, err) = it.next()
            if errors::is(err, storage::err_object_iterator_done) {
                break
            } else if err != nil {
                return err
            }
            let date = strings::trim_suffix(obj, ".json")
            if date == obj {
                continue
            }
            page = page.appending(date)
        }
        return render(w, "allcharts.html", page)
    }
}

struct ChartPage {
    export date: string `json:"Date" xml:"Date,xdefault"`,
    export chart_title: string `json:"ChartTitle" xml:"ChartTitle,xdefault"`,
    export charts: {string: any} `json:"Charts" xml:"Charts,xdefault"`,
}

export function (p: ChartPage).breadcrumbs() -> [Breadcrumb] {
    return ([Breadcrumb]) { Breadcrumb { link: "/", label: "Go Telemetry" }, Breadcrumb { link: "/charts/", label: "Charts" }, Breadcrumb { label: p.date } }
}

function handle_chart(render: Renderer, chart_bucket: storage::BucketHandle) -> content::HandlerFunc {
    return function(w: http::ResponseWriter, r: &http::Request) -> Error {
        let date = r.path_value("date")
        if not valid_chart_date(date) {
            return content::error_val(fmt::errorf("invalid chart date: %q", date), http::STATUS_BAD_REQUEST)
        }
        let mutable page = ChartPage { date: date }
        let mutable err: Error = nil
        let obj_name = date + ".json"
        page.chart_title = chart_title(obj_name)
        (page.charts, err) = load_charts(r.context(), obj_name, chart_bucket)
        if errors::is(err, storage::err_object_not_exist) {
            return content::status(w, http::STATUS_NOT_FOUND)
        } else if err != nil {
            return err
        }
        return render(w, "charts.html", page)
    }
}

function valid_chart_date(date: string) -> boolean {
    let (start, end, aggregate) = strings::cut(date, "_")
    {
        let (_, err) = time::parse(telemetry::DATE_ONLY, start)
        if err != nil {
            return false
        }
    }
    if aggregate {
        {
            let (_, err_1) = time::parse(telemetry::DATE_ONLY, end)
            if err_1 != nil {
                return false
            }
        }
    }
    return true
}

struct DataPage {
    export dates: [string] `json:"Dates" xml:"Dates,xdefault"`,
}

export function (self_recv: DataPage).breadcrumbs() -> [Breadcrumb] {
    return ([Breadcrumb]) { Breadcrumb { link: "/", label: "Go Telemetry" }, Breadcrumb { label: "Data" } }
}

function handle_data_list(render: Renderer, merge_bucket: storage::BucketHandle) -> content::HandlerFunc {
    return function(w: http::ResponseWriter, r: &http::Request) -> Error {
        let it = merge_bucket.objects(r.context(), "")
        let mutable page: DataPage = DataPage {}
        loop {
            let (obj, err) = it.next()
            if errors::is(err, storage::err_object_iterator_done) {
                break
            } else if err != nil {
                return err
            }
            let date = strings::trim_suffix(obj, ".json")
            if date == obj {
                continue
            }
            page.dates = page.dates.appending(date)
        }
        return render(w, "data.html", page)
    }
}

function handle_data(merge_bucket: storage::BucketHandle) -> content::HandlerFunc {
    return function(w: http::ResponseWriter, r: &http::Request) -> Error {
        let date = r.path_value("date")
        {
            let (_, mutable err) = time::parse(telemetry::DATE_ONLY, date)
            if err != nil {
                return content::error_val(fmt::errorf("invalid YYYY-MM-DD date: %q", date), http::STATUS_BAD_REQUEST)
            }
        }
        let (reader, mutable err_1) = merge_bucket.object(date + ".json").new_reader(r.context())
        if errors::is(err_1, storage::err_object_not_exist) {
            return content::error_val(fmt::errorf("data for %q not found", date), http::STATUS_NOT_FOUND)
        } else if err_1 != nil {
            return err_1
        }
        defer reader.close()
        let (data, _tmp) = io::read_all(reader)
        err_1 = _tmp
        if err_1 != nil {
            return err_1
        }
        w.header().set("Content-Type", "text/plain")
        (_, err_1) = w.write(data)
        return err_1
    }
}

function load_charts(ctx: context::Context, chart_obj: string, bucket: storage::BucketHandle) -> ({string: any}, Error) {
    let (reader, mutable err) = bucket.object(chart_obj).new_reader(ctx)
    if err != nil {
        return (nil, err)
    }
    defer reader.close()
    let (data, _tmp) = io::read_all(reader)
    err = _tmp
    if err != nil {
        return (nil, err)
    }
    let charts: {string: any} = nil
    {
        let mutable err_1 = json::unmarshal(data, &charts)
        if err_1 != nil {
            return (nil, err_1)
        }
    }
    return (charts, nil)
}

function handle_upload(ucfg: &tconfig::Config, upload_bucket: storage::BucketHandle) -> content::HandlerFunc {
    return function(w: http::ResponseWriter, r: &http::Request) -> Error {
        let ctx = r.context()
        let report: telemetry::Report = telemetry::Report {}
        {
            let err = json::new_decoder(r.body).decode(&report)
            if err != nil {
                return content::error_val(fmt::errorf("invalid JSON payload: %v", err), http::STATUS_BAD_REQUEST)
            }
        }
        {
            let err_1 = validate(&report, ucfg)
            if err_1 != nil {
                return content::error_val(fmt::errorf("invalid report: %v", err_1), http::STATUS_BAD_REQUEST)
            }
        }
        let name = fmt::sprintf("%s/%g.json", report.week, report.x)
        let (f, err_2) = upload_bucket.object(name).new_writer(ctx)
        if err_2 != nil {
            return err_2
        }
        {
            let err_3 = json::new_encoder(f).encode(report)
            if err_3 != nil {
                _ = f.close()
                return err_3
            }
        }
        {
            let err_4 = f.close()
            if err_4 != nil {
                return err_4
            }
        }
        return content::status(w, http::STATUS_OK)
    }
}

// validate validates the telemetry report data against the latest config.
function validate(r: &telemetry::Report, cfg: &tconfig::Config) -> Error {
    {
        let (_, err) = time::parse(telemetry::DATE_ONLY, r.week)
        if err != nil {
            return fmt::errorf("invalid week %s", r.week)
        }
    }
    if not semver::is_valid(r.config) {
        return fmt::errorf("invalid config %s", r.config)
    }
    if r.x == 0 {
        return fmt::errorf("invalid X %g", r.x)
    }
    for p in r.programs {
        if not cfg.has_goarch(p.goarch) or not cfg.has_goos(p.goos) or not cfg.has_go_version(p.go_version) or not cfg.has_program(p.program) or not cfg.has_version(p.program, p.version) {
            return fmt::errorf("unknown program build %s@%q %q %s/%s", p.program, p.version, p.go_version, p.goos, p.goarch)
        }
        for (c, _) in p.counters {
            if not cfg.has_counter(p.program, c) {
                return fmt::errorf("unknown counter %s", c)
            }
        }
        for (s, _) in p.stacks {
            let (prefix, _, _) = strings::cut(s, "\n")
            if not cfg.has_stack(p.program, prefix) {
                return fmt::errorf("unknown stack %s", s)
            }
        }
    }
    return nil
}

function fsys(from_os: boolean) -> fs::FS {
    let mutable f: fs::FS = contentfs::fs
    if from_os {
        f = os::dir_fs("internal/content")
        contentfs::run_es_build(true)
    }
    let (_tmp, err) = unionfs::sub(f, "telemetrygodev", "shared")
    f = _tmp
    if err != nil {
        log::fatal(err)
    }
    return f
}

struct ConfigPage {
    export version: string `json:"Version" xml:"Version,xdefault"`,
    export chart_config: string `json:"ChartConfig" xml:"ChartConfig,xdefault"`,
    export upload_config: string `json:"UploadConfig" xml:"UploadConfig,xdefault"`,
}

export function (self_recv: ConfigPage).breadcrumbs() -> [Breadcrumb] {
    return ([Breadcrumb]) { Breadcrumb { link: "/", label: "Go Telemetry" }, Breadcrumb { label: "Upload Configuration" } }
}

function handle_config(fsys_1: fs::FS, ucfg: &tconfig::Config) -> content::HandlerFunc {
    let ccfg = chartconfig::raw()
    let cfg = ucfg.UploadConfig
    let version = "default"
    return function(w: http::ResponseWriter, r: &http::Request) -> Error {
        let (mutable cfg_json, err) = json::marshal_indent(cfg, "", "\t")
        if err != nil {
            cfg_json = ("unknown" as [byte])
        }
        let page = ConfigPage { version: version, chart_config: (ccfg as string), upload_config: (cfg_json as string) }
        return content::template(w, fsys_1, "config.html", page, http::STATUS_OK)
    }
}
