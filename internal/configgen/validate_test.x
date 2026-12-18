// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module main

import strings
import testing
import "golang.org/x/telemetry/internal/chartconfig"

export function test_loaded_charts_are_valid(t: &testing::T) {
    let (charts, err) = chartconfig::load()
    if err != nil {
        t.fatal("chartconfig.Load() failed:", err)
    }
    for (i, chart) in charts {
        {
            let err_1 = validate_chart_config(chart)
            if err_1 != nil {
                t.errorf("Chart %d is invalid: %v", i, err_1)
            }
        }
    }
    if t.failed() {
        return
    }
    for tc in ([struct { name: string, paddings: {string: Padding} }; 2]) { struct { name: string, paddings: {string: Padding} } { name: "regularPaddings", paddings: regular_paddings }, struct { name: string, paddings: {string: Padding} } { name: "minimumPaddings", paddings: minimum_paddings } } {
        t.run(tc.name, function(t_1: &testing::T) {
            if testing::short() {
                t_1.skip("not running test that uses internet in short mode")
            }
            let (_, err_2) = generate(charts, tc.paddings)
            if err_2 != nil {
                t_1.errorf("generate(charts, %s): %v", tc.name, err_2)
            }
        })
    }
}

export function test_validate_ok(t: &testing::T) {
    const INPUT = "\ntitle: Editor Distribution\ncounter: gopls/editor:{emacs,vim,vscode,other}\ntype: partition\nissue: https://go.dev/issue/12345\nprogram: golang.org/x/tools/gopls\nmodule: golang.org/x/tools/gopls\n"
    let (records, err) = chartconfig::parse((INPUT as [byte]))
    if err != nil {
        t.fatal(err)
    }
    if records.length() != 1 {
        t.fatalf("Parse(%q) returned %d records, want exactly 1", INPUT, records.length())
    }
    {
        let err_1 = validate_chart_config(records[0])
        if err_1 != nil {
            t.errorf("Validate(%q) = %v, want nil", INPUT, err_1)
        }
    }
}

export function test_validate(t: &testing::T) {
    let tests = ({string: [string]}) { "description:bar": ([string]) { "title", "program", "issue", "counter", "type" }, "version:1.2.3.4": ([string]) { "semver" }, "depth:-1": ([string]) { "non-negative", "stack" } }
    for (input, want_errs) in tests {
        let (records, mutable err) = chartconfig::parse((input as [byte]))
        if err != nil {
            t.fatal(err)
        }
        if records.length() != 1 {
            t.fatalf("Parse(%q) returned %d records, want exactly 1", input, records.length())
        }
        err = validate_chart_config(records[0])
        if err == nil {
            t.fatalf("Validate(%q) succeeded unexpectedly", input)
        }
        let errs = err.error()
        for want in want_errs {
            if not strings::contains(errs, want) {
                t.errorf("Validate(%q) = %v, want containing %q", input, err, want)
            }
        }
    }
}
