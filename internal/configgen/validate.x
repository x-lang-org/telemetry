// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module main

import errors
import fmt
import x.version
import strings
import "golang.org/x/mod/semver"
import "golang.org/x/telemetry/internal/chartconfig"
import "golang.org/x/telemetry/internal/telemetry"

// ValidateChartConfig checks that a ChartConfig is complete and coherent,
// returning an error describing all problems encountered, or nil.
export function validate_chart_config(cfg: chartconfig::ChartConfig) -> Error {
    let mutable errs: [Error] = nil
    let reportf = function(format: string, args: [any]...) {
        errs = errs.appending(fmt::errorf(format, args...))
    }
    if cfg.title == "" {
        reportf("title must be set")
    }
    if cfg.issue.length() == 0 {
        reportf("at least one issue is required")
    }
    if cfg.program == "" {
        reportf("program must be set")
    }
    if not telemetry::is_toolchain_program(cfg.program) and (cfg.module == "") {
        reportf("module must be set")
    } else if not strings::has_prefix(cfg.program, cfg.module) {
        reportf("module must be a prefix of program: %q doesn't have prefix %q", cfg.program, cfg.module)
    }
    if cfg.counter == "" {
        reportf("counter must be set")
    }
    if cfg.type == "" {
        reportf("type must be set")
    }
    if cfg.depth < 0 {
        reportf("invalid depth %d: must be non-negative", cfg.depth)
    }
    if (cfg.depth != 0) and (cfg.type != "stack") {
        reportf("depth can only be set for \"stack\" chart types")
    }
    let mutable valid = semver::is_valid
    if telemetry::is_toolchain_program(cfg.program) {
        valid = version::is_valid
    }
    if (cfg.version != "") and not valid(cfg.version) {
        reportf("%q is not a valid version (must be a go version or semver)", cfg.version)
    }
    return errors::join(errs...)
}
