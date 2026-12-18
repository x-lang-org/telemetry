// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module config

import embed as _
import encoding.json
import os
import path.filepath
import testing
import "golang.org/x/telemetry/internal/telemetry"

export function test_config(t: &testing::T) {
    let (f, err) = os::open(filepath::from_slash("../../config/config.json"))
    if os::is_not_exist(err) {
        t.skip("config file not found")
    }
    if err != nil {
        t.fatal(err)
    }
    defer f.close()
    let cfg: telemetry::UploadConfig = telemetry::UploadConfig {}
    let d = json::new_decoder(f)
    d.disallow_unknown_fields()
    {
        let err_1 = d.decode(&cfg)
        if err_1 != nil {
            t.fatal(err_1)
        }
    }
}

export function test_internal_config(t: &testing::T) {
    let (got, err) = read_config("testdata/config.json")
    if err != nil {
        t.fatal(err)
    }
    let want_goos = ([string]) { "linux", "darwin" }
    let want_goarch = ([string]) { "amd64", "arm64" }
    let want_go_version = ([string]) { "go1.20", "go1.20.1" }
    let want_programs = ([string]) { "golang.org/x/tools/gopls", "cmd/go" }
    let want_versions = ([[string; 2]]) { ([string; 2]) { "golang.org/x/tools/gopls", "v0.10.1" }, ([string; 2]) { "golang.org/x/tools/gopls", "v0.11.0" } }
    let want_counters = ([[string; 2]]) { ([string; 2]) { "golang.org/x/tools/gopls", "editor:emacs" }, ([string; 2]) { "golang.org/x/tools/gopls", "editor:vim" }, ([string; 2]) { "golang.org/x/tools/gopls", "editor:vscode" }, ([string; 2]) { "golang.org/x/tools/gopls", "editor:other" }, ([string; 2]) { "cmd/go", "go/buildcache/miss:0" }, ([string; 2]) { "cmd/go", "go/buildcache/miss:1" }, ([string; 2]) { "cmd/go", "go/buildcache/miss:10" }, ([string; 2]) { "cmd/go", "go/buildcache/miss:100" } }
    let want_prefix = ([[string; 2]]) { ([string; 2]) { "golang.org/x/tools/gopls", "editor" }, ([string; 2]) { "cmd/go", "go/buildcache/miss" } }
    for w in want_goos {
        if not got.has_goos(w) {
            t.errorf("got.HasGOOS(%s) = false: want true", w)
        }
    }
    for w_1 in want_goarch {
        if not got.has_goarch(w_1) {
            t.errorf("got.HasGOARCH(%s) = false: want true", w_1)
        }
    }
    for w_2 in want_go_version {
        if not got.has_go_version(w_2) {
            t.errorf("got.HasGoVersion(%s) = false: want true", w_2)
        }
    }
    for w_3 in want_programs {
        if not got.has_program(w_3) {
            t.errorf("got.HasProgram(%s) = false: want true", w_3)
        }
    }
    for w_4 in want_versions {
        if not got.has_version(w_4[0], w_4[1]) {
            t.errorf("got.HasVersion(%s, %s) = false: want true", w_4[0], w_4)
        }
    }
    for w_5 in want_counters {
        if not got.has_counter(w_5[0], w_5[1]) {
            t.errorf("got.HasCounter(%s, %s) = false: want true", w_5[0], w_5[1])
        }
    }
    for w_6 in want_prefix {
        if not got.has_counter_prefix(w_6[0], w_6[1]) {
            t.errorf("got.HasCounterPrefix(%s, %s) = false: want true", w_6[0], w_6[1])
        }
    }
}
