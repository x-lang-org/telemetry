// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module content

import bytes
import errors
import io.fs
import log.slog
import net.http
import net.http.httptest
import os
import path
import strings
import testing
import "github.com/google/go-cmp/cmp"
import "golang.org/x/telemetry/internal/testenv"

export function test_server_serve_http(t: &testing::T) {
    testenv::needs_go1_point(t, 28)
    let fsys = os::dir_fs("testdata")
    defer function(l: &slog::Logger) {
        slog::set_default(l)
    }(slog::default())
    let server_1 = server(fsys, handler("/data", handle_template(fsys)), handler("/json", handle_json()), handler("/text", handle_text()), handler("/teapot", handle_teapot()), handler("/error", handle_error()))
    let tests = ([struct { path: string, want_out: string, want_code: integer, want_log_containing: string }]) { struct { path: string, want_out: string, want_code: integer, want_log_containing: string } { path: "/index.html", want_out: "redirect.html.out", want_code: http::STATUS_MOVED_PERMANENTLY, want_log_containing: "" }, struct { path: string, want_out: string, want_code: integer, want_log_containing: string } { path: "/index", want_out: "redirect.out", want_code: http::STATUS_MOVED_PERMANENTLY, want_log_containing: "" }, struct { path: string, want_out: string, want_code: integer, want_log_containing: string } { path: "/json", want_out: "json.out", want_code: http::STATUS_OK, want_log_containing: "" }, struct { path: string, want_out: string, want_code: integer, want_log_containing: string } { path: "/text", want_out: "text.out", want_code: http::STATUS_OK, want_log_containing: "" }, struct { path: string, want_out: string, want_code: integer, want_log_containing: string } { path: "/error", want_out: "error.out", want_code: http::STATUS_BAD_REQUEST, want_log_containing: "Oh no" }, struct { path: string, want_out: string, want_code: integer, want_log_containing: string } { path: "/teapot", want_out: "teapot.out", want_code: http::STATUS_TEAPOT, want_log_containing: "418" }, struct { path: string, want_out: string, want_code: integer, want_log_containing: string } { path: "/style.css", want_out: "style.css.out", want_code: http::STATUS_OK, want_log_containing: "" }, struct { path: string, want_out: string, want_code: integer, want_log_containing: string } { path: "/", want_out: "index.html.out", want_code: http::STATUS_OK, want_log_containing: "" }, struct { path: string, want_out: string, want_code: integer, want_log_containing: string } { path: "/data", want_out: "data.html.out", want_code: http::STATUS_OK, want_log_containing: "" }, struct { path: string, want_out: string, want_code: integer, want_log_containing: string } { path: "/markdown", want_out: "markdown.md.out", want_code: http::STATUS_OK, want_log_containing: "" }, struct { path: string, want_out: string, want_code: integer, want_log_containing: string } { path: "/404", want_out: "404.html.out", want_code: http::STATUS_NOT_FOUND, want_log_containing: "404" }, struct { path: string, want_out: string, want_code: integer, want_log_containing: string } { path: "/subdir", want_out: "subdir/index.html.out", want_code: http::STATUS_OK, want_log_containing: "" }, struct { path: string, want_out: string, want_code: integer, want_log_containing: string } { path: "/noindex/", want_out: "noindex/noindex.html.out", want_code: http::STATUS_OK, want_log_containing: "" } }
    for tt in tests {
        t.run(tt.path, function(t_1: &testing::T) {
            let buf: bytes::Buffer = bytes::Buffer {}
            slog::set_default(slog::new(slog::new_text_handler(&buf, nil)))
            let rr = httptest::new_recorder()
            let (req, mutable err) = http::new_request("GET", tt.path, nil)
            if err != nil {
                t_1.fatal(err)
            }
            server_1.serve_http(rr, req)
            let got = strings::trim_space(rr.body.string())
            let (data, _tmp) = os::read_file(path::join("testdata", tt.want_out))
            err = _tmp
            if err != nil {
                t_1.fatal(err)
            }
            let want_body = strings::trim_space((data as string))
            {
                let diff = cmp::diff(want_body, got)
                if diff != "" {
                    t_1.errorf("response body mismatch (-want, +got):\n%s", diff)
                }
            }
            if rr.code != tt.want_code {
                t_1.errorf("response code = %d, want %d", rr.code, tt.want_code)
            }
            if not strings::contains(buf.string(), tt.want_log_containing) {
                t_1.errorf("no log containing %q", tt.want_log_containing)
            }
        })
    }
}

export function test_stat(t: &testing::T) {
    let fsys = os::dir_fs("testdata")
    let tests = ([struct { url_path: string, want: string }]) { struct { url_path: string, want: string } { url_path: "/", want: "index.html" }, struct { url_path: string, want: string } { url_path: "/markdown", want: "markdown.md" }, struct { url_path: string, want: string } { url_path: "/sub/path", want: "sub/path" } }
    for tt in tests {
        t.run(tt.url_path, function(t_1: &testing::T) {
            {
                let (got, _) = stat(fsys, tt.url_path)
                if got != tt.want {
                    t_1.errorf("stat() = %v, want %v", got, tt.want)
                }
            }
        })
    }
}

function handle_template(fsys: fs::FS) -> HandlerFunc {
    return function(w: http::ResponseWriter, _: &http::Request) -> Error {
        return template(w, fsys, "data.html", "Data from Handler", http::STATUS_OK)
    }
}

function handle_json() -> HandlerFunc {
    return function(w: http::ResponseWriter, _: &http::Request) -> Error {
        return json(w, struct { export data: string `json:"Data" xml:"Data,xdefault"` } { data: "Data" }, http::STATUS_OK)
    }
}

function handle_text() -> HandlerFunc {
    return function(w: http::ResponseWriter, _: &http::Request) -> Error {
        return text(w, "Hello, World!", http::STATUS_OK)
    }
}

function handle_teapot() -> HandlerFunc {
    return function(w: http::ResponseWriter, r: &http::Request) -> Error {
        return status(w, http::STATUS_TEAPOT)
    }
}

function handle_error() -> HandlerFunc {
    return function(w: http::ResponseWriter, r: &http::Request) -> Error {
        return error_val(errors::new("Oh no! Bad Request"), http::STATUS_BAD_REQUEST)
    }
}
