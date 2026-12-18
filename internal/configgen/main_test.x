// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module main

import embed as _
import reflect
import sort
import testing
import "golang.org/x/telemetry/internal/chartconfig"
import "golang.org/x/telemetry/internal/telemetry"

export function test_generate(t: &testing::T) {
    defer function(vers: {string: [string]}) {
        versions_for_testing = vers
    }(versions_for_testing)
    versions_for_testing = ({string: [string]}) { "golang.org/toolchain": ([string]) { "v0.0.1-go1.21.0.linux-arm", "v0.0.1-go1.20.linux-arm" }, "golang.org/x/tools/gopls": ([string]) { "v0.13.0", "v0.14.0", "v0.15.0-pre.1", "v0.15.0" } }
    const RAW = "\ntitle: Editor Distribution\ncounter: gopls/editor:{emacs,vim,vscode,other}\ndescription: measure editor distribution for gopls users.\ntype: partition\nissue: https://go.dev/issue/61038\nprogram: golang.org/x/tools/gopls\nmodule: golang.org/x/tools/gopls\nversion: v0.14.0\n"
    let (gcfgs, mutable err) = chartconfig::parse((RAW as [byte]))
    if err != nil {
        t.fatal(err)
    }
    let (got, _tmp) = generate(gcfgs, ({string: Padding}) { "golang.org/x/tools/gopls": Padding { releases: 2, maj: 1, majmin: 1, patch: 2, pre: 2 } })
    err = _tmp
    if err != nil {
        t.fatal(err)
    }
    let want = telemetry::UploadConfig { goos: goos(), goarch: goarch(), sample_rate: sampling_rate, go_version: ([string]) { "go1.20", "go1.21.0" }, programs: ([&telemetry::ProgramConfig]) { &telemetry::ProgramConfig { name: "golang.org/x/tools/gopls", versions: ([string]) { "v0.14.0", "v0.15.0-pre.1", "v0.15.0", "v0.15.1-pre.1", "v0.15.1-pre.2", "v0.15.1", "v0.15.2-pre.1", "v0.15.2-pre.2", "v0.15.2", "v0.16.0-pre.1", "v0.16.0-pre.2", "v0.16.0", "v0.16.1-pre.1", "v0.16.1-pre.2", "v0.16.1", "v1.0.0-pre.1", "v1.0.0-pre.2", "v1.0.0", "v1.0.1-pre.1", "v1.0.1-pre.2", "v1.0.1" }, counters: ([telemetry::CounterConfig]) { telemetry::CounterConfig { name: "gopls/editor:{emacs,vim,vscode,other}", rate: 1.0 } } } } }
    if not reflect::deep_equal(*got, want) {
        if got.programs.length() != want.programs.length() {
            t.errorf("generate(): got %d programs, want %d", got.programs.length(), want.programs.length())
        } else {
            for (i, gotp) in got.programs {
                let want_1 = *want.programs[i]
                if not reflect::deep_equal(*gotp, want_1) {
                    t.errorf("generate() program #%d =\n%+v\nwant:\n%+v", i, *gotp, want_1)
                }
            }
        }
        t.errorf("generate() =\n%+v\nwant:\n%+v", *got, want)
    }
}

export function test_by_go_version_less(t: &testing::T) {
    let got = ([string]) { "go1.21.0", "go1.21rc1", "go1.9", "go1.9rc1", "go1.6", "go1.6beta1" }
    let want = ([string]) { "go1.6beta1", "go1.6", "go1.9rc1", "go1.9", "go1.21rc1", "go1.21.0" }
    sort::sort((got as ByGoVersion))
    if not reflect::deep_equal(got, want) {
        t.errorf("sort.Sort(byGoVersion(got)) = %v, want %v", got, want)
    }
}

export function test_contains(t: &testing::T) {
    let baseline = function() -> &telemetry::UploadConfig {
        return &telemetry::UploadConfig { goos: goos(), goarch: goarch(), go_version: ([string]) { "go1.20", "go1.21.0" }, programs: ([&telemetry::ProgramConfig]) { &telemetry::ProgramConfig { name: "golang.org/x/tools/gopls", versions: ([string]) { "v0.14.0", "v0.15.0-pre.1", "v0.15.0", "v0.15.1-pre.1", "v0.15.1-pre.2", "v0.15.1" }, counters: ([telemetry::CounterConfig]) { telemetry::CounterConfig { name: "gopls/editor:{emacs,vim,vscode,other}", rate: 1.0 } } } } }
    }
    let tests = ([struct { name: string, outer_mut: (&telemetry::UploadConfig) -> unit, inner_mut: (&telemetry::UploadConfig) -> unit, want: boolean }]) { struct { name: string, outer_mut: (&telemetry::UploadConfig) -> unit, inner_mut: (&telemetry::UploadConfig) -> unit, want: boolean } { name: "additional arch", outer_mut: function(mutable cfg: &telemetry::UploadConfig) {
        cfg.goarch = cfg.goarch.appending("fake")
    }, inner_mut: function(cfg_1: &telemetry::UploadConfig) {
    }, want: false }, struct { name: string, outer_mut: (&telemetry::UploadConfig) -> unit, inner_mut: (&telemetry::UploadConfig) -> unit, want: boolean } { name: "additional program", outer_mut: function(mutable cfg_2: &telemetry::UploadConfig) {
        cfg_2.programs = cfg_2.programs.appending(&telemetry::ProgramConfig {})
    }, inner_mut: function(cfg_3: &telemetry::UploadConfig) {
    }, want: false }, struct { name: string, outer_mut: (&telemetry::UploadConfig) -> unit, inner_mut: (&telemetry::UploadConfig) -> unit, want: boolean } { name: "additional counter", outer_mut: function(mutable cfg_4: &telemetry::UploadConfig) {
        cfg_4.programs[0].counters = cfg_4.programs[0].counters.appending(telemetry::CounterConfig {})
    }, inner_mut: function(cfg_5: &telemetry::UploadConfig) {
    }, want: false }, struct { name: string, outer_mut: (&telemetry::UploadConfig) -> unit, inner_mut: (&telemetry::UploadConfig) -> unit, want: boolean } { name: "additional version", outer_mut: function(mutable cfg_6: &telemetry::UploadConfig) {
        cfg_6.programs[0].versions = cfg_6.programs[0].versions.appending("v99.99.99")
    }, inner_mut: function(cfg_7: &telemetry::UploadConfig) {
    }, want: true } }
    for test in tests {
        t.run(test.name, function(t_1: &testing::T) {
            let outer = baseline()
            test.outer_mut(outer)
            let inner = baseline()
            test.inner_mut(inner)
            {
                let got = contains(outer, inner)
                if got != test.want {
                    t_1.errorf("contains(...) = %v, want %v", got, test.want)
                }
            }
        })
    }
}

export function test_pad_versions(t: &testing::T) {
    let tests = ([struct { versions: [string], prerelease_patterns: [string], padding: Padding, want: [string] }]) { struct { versions: [string], prerelease_patterns: [string], padding: Padding, want: [string] } { versions: nil, prerelease_patterns: ([string]) { "pre.1" }, padding: Padding { releases: 1, maj: 1, majmin: 1, patch: 1, pre: 2 }, want: ([string]) { "v0.0.1-pre.1", "v0.0.1", "v0.1.0-pre.1", "v0.1.0", "v1.0.0-pre.1", "v1.0.0" } }, struct { versions: [string], prerelease_patterns: [string], padding: Padding, want: [string] } { versions: ([string]) { "v0.8.3", "v0.9.1", "v0.9.2", "v1.0.0", "v1.0.1", "v1.0.2-pre.1", "v1.0.2-pre.2", "v1.0.2-pre.3" }, prerelease_patterns: ([string]) { "pre.1", "pre.2", "pre.3", "pre.4" }, padding: Padding { releases: 2, maj: 1, majmin: 2, patch: 2, pre: 2 }, want: ([string]) { "v0.8.3", "v0.9.1", "v0.9.2", "v1.0.0", "v1.0.1", "v1.0.2-pre.1", "v1.0.2-pre.2", "v1.0.2-pre.3", "v1.0.2", "v1.0.3-pre.1", "v1.0.3-pre.2", "v1.0.3", "v1.1.0-pre.1", "v1.1.0-pre.2", "v1.1.0", "v1.1.1-pre.1", "v1.1.1-pre.2", "v1.1.1", "v1.2.0-pre.1", "v1.2.0-pre.2", "v1.2.0", "v2.0.0-pre.1", "v2.0.0-pre.2", "v2.0.0", "v2.0.1-pre.1", "v2.0.1-pre.2", "v2.0.1", "v2.1.0-pre.1", "v2.1.0-pre.2", "v2.1.0" } } }
    for test in tests {
        let got = pad_versions(test.versions, test.prerelease_patterns, test.padding)
        if not reflect::deep_equal(got, test.want) {
            t.errorf("padVersions(%v, %v) =\n%v\nwant:\n%v", test.versions, test.prerelease_patterns, got, test.want)
        }
    }
}
