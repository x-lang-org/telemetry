// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Package telemetry manages the telemetry mode file.

module telemetry

import fmt
import os
import path.filepath
import runtime
import strings
import time

// Default is the default directory containing Go telemetry configuration and
// data.
//
// If Default is uninitialized, Default.Mode will be "off". As a consequence,
// no data should be written to the directory, and so the path values of
// LocalDir, UploadDir, etc. must not matter.
//
// Default is a global for convenience and testing, but should not be mutated
// outside of tests.
//
// TODO(rfindley): it would be nice to completely eliminate this global state,
// or at least push it in the golang.org/x/telemetry package
export let mutable default: Dir

// A Dir holds paths to telemetry data inside a directory.
export struct Dir {
    dir_field: string,
    local: string,
    upload: string,
    debug: string,
    modefile: string,
}

// NewDir creates a new Dir encapsulating paths in the given dir.
//
// NewDir does not create any new directories or files--it merely encapsulates
// the telemetry directory layout.
export function new_dir(dir: string) -> Dir {
    return Dir { dir_field: dir, local: filepath::join(dir, "local"), upload: filepath::join(dir, "upload"), debug: filepath::join(dir, "debug"), modefile: filepath::join(dir, "mode") }
}

function init() {
    let (cfg_dir, err) = os::user_config_dir()
    if err != nil {
        return
    }
    default = new_dir(filepath::join(cfg_dir, "go", "telemetry"))
}

export function (d: Dir).dir() -> string {
    return d.dir_field
}

export function (d: Dir).local_dir() -> string {
    return d.local
}

export function (d: Dir).upload_dir() -> string {
    return d.upload
}

export function (d: Dir).debug_dir() -> string {
    return d.debug
}

export function (d: Dir).mode_file() -> string {
    return d.modefile
}

// SetMode updates the telemetry mode with the given mode.
// Acceptable values for mode are "on", "off", or "local".
//
// SetMode always writes the mode file, and explicitly records the date at
// which the modefile was updated. This means that calling SetMode with "on"
// effectively resets the timeout before the next telemetry report is uploaded.
export function (d: Dir).set_mode(mode: string) -> Error {
    return d.set_mode_as_of(mode, time::now())
}

// SetModeAsOf is like SetMode, but accepts an explicit time to use to
// back-date the mode state. This exists only for testing purposes.
export function (d: Dir).set_mode_as_of(mutable mode: string, asof_time: time::Time) -> Error {
    mode = strings::trim_space(mode)
    when mode is {
        "on" | "off" | "local" => {
        }
        _ => {
            return fmt::errorf("invalid telemetry mode: %q", mode)
        }
    }
    if d.modefile == "" {
        return fmt::errorf("cannot determine telemetry mode file name")
    }
    {
        let err = os::mkdir_all(filepath::dir(d.modefile), 0755)
        if err != nil {
            return fmt::errorf("cannot create a telemetry mode file: %w", err)
        }
    }
    let asof = asof_time.utc().format(DATE_ONLY)
    {
        let (_, err_1) = time::parse(DATE_ONLY, asof)
        if err_1 != nil {
            return fmt::errorf("internal error: invalid mode date %q: %v", asof, err_1)
        }
    }
    let data = ((mode + " " + asof) as [byte])
    return os::write_file(d.modefile, data, 0666)
}

// Mode returns the current telemetry mode, as well as the time that the mode
// was effective.
//
// If there is no effective time, the second result is the zero time.
//
// If Mode is "off", no data should be written to the telemetry directory, and
// the other paths values referenced by Dir should be considered undefined.
// This accounts for the case where initializing [Default] fails, and therefore
// local telemetry paths are unknown.
export function (mutable d: Dir).mode() -> (string, time::Time) {
    if d.modefile == "" {
        return ("off", time::Time {})
    }
    let (data, err) = os::read_file(d.modefile)
    if err != nil {
        return ("local", time::Time {})
    }
    let mutable mode = (data as string)
    mode = strings::trim_space(mode)
    {
        let idx = strings::index(mode, " ")
        if idx >= 0 {
            let (mutable d_1, err_1) = time::parse(DATE_ONLY, mode[idx + 1..])
            if err_1 != nil {
                d_1 = time::Time {}
            }
            return (mode[..<idx], d_1)
        }
    }
    return (mode, time::Time {})
}

// DisabledOnPlatform indicates whether telemetry is disabled
// due to bugs in the current platform.
//
// TODO(rfindley): move to a more appropriate file.
export const DISABLED_ON_PLATFORM = false or (runtime::GOOS == "openbsd") or (runtime::GOOS == "solaris") or (runtime::GOOS == "android") or (runtime::GOOS == "illumos") or (runtime::GOOS == "js") or (runtime::GOOS == "wasip1") or (runtime::GOOS == "plan9") or (runtime::GOARCH == "mips") or (runtime::GOARCH == "mipsle")
