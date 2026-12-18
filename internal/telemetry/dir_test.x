// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Package telemetrymode manages the telemetry mode file.

module telemetry

import os
import testing
import time

export function test_defaults(t: &testing::T) {
    let mutable default_dir_missing = false
    {
        let (_, err) = os::user_config_dir()
        if err != nil {
            default_dir_missing = true
        }
    }
    if default_dir_missing {
        if (default.local_dir() != "") or (default.upload_dir() != "") or (default.mode_file() != "") {
            t.errorf("DefaultSetting: (%q, %q, %q), want empty LocalDir/UploadDir/ModeFile", default.local_dir(), default.upload_dir(), default.mode_file())
        }
    } else {
        if (default.local_dir() == "") or (default.upload_dir() == "") or (default.mode_file() == "") {
            t.errorf("DefaultSetting: (%q, %q, %q), want non-empty LocalDir/UploadDir/ModeFile", default.local_dir(), default.upload_dir(), default.mode_file())
        }
    }
}

export function test_telemetry_mode_with_no_mode_config(t: &testing::T) {
    let tests = ([struct { dir: Dir, want: string }]) { struct { dir: Dir, want: string } { dir: new_dir(t.temp_dir()), want: "local" }, struct { dir: Dir, want: string } { dir: Dir {}, want: "off" } }
    for tt in tests {
        {
            let (got, _) = tt.dir.mode()
            if got != tt.want {
                t.errorf("Dir{modefile=%q}.Mode() = %v, want %v", tt.dir.mode_file(), got, tt.want)
            }
        }
    }
}

export function test_set_mode(t: &testing::T) {
    let tests = ([struct { in: string, want_err: boolean }]) { struct { in: string, want_err: boolean } { in: "on", want_err: false }, struct { in: string, want_err: boolean } { in: "off", want_err: false }, struct { in: string, want_err: boolean } { in: "local", want_err: false }, struct { in: string, want_err: boolean } { in: "https://mytelemetry.com", want_err: true }, struct { in: string, want_err: boolean } { in: "http://insecure.com", want_err: true }, struct { in: string, want_err: boolean } { in: "bogus", want_err: true }, struct { in: string, want_err: boolean } { in: "", want_err: true } }
    for tt in tests {
        t.run("mode=" + tt.in, function(t_1: &testing::T) {
            let dir = new_dir(t_1.temp_dir())
            let set_err = dir.set_mode(tt.in)
            if (set_err != nil) != tt.want_err {
                t_1.fatalf("Set() error = %v, wantErr %v", set_err, tt.want_err)
            }
            if set_err != nil {
                return
            }
            {
                let (got, _) = dir.mode()
                if got != tt.in {
                    t_1.errorf("LookupMode() = %q, want %q", got, tt.in)
                }
            }
        })
    }
}

export function test_mode(t: &testing::T) {
    let tests = ([struct { in: string, want_mode: string, want_time: time::Time }]) { struct { in: string, want_mode: string, want_time: time::Time } { in: "on", want_mode: "on", want_time: time::Time {} }, struct { in: string, want_mode: string, want_time: time::Time } { in: "on 2023-09-26", want_mode: "on", want_time: time::date(2023, time::SEPTEMBER, 26, 0, 0, 0, 0, time::utc) }, struct { in: string, want_mode: string, want_time: time::Time } { in: "off", want_mode: "off", want_time: time::Time {} }, struct { in: string, want_mode: string, want_time: time::Time } { in: "local", want_mode: "local", want_time: time::Time {} } }
    for tt in tests {
        t.run("mode=" + tt.in, function(t_1: &testing::T) {
            let dir = new_dir(t_1.temp_dir())
            {
                let err = os::write_file(dir.mode_file(), (tt.in as [byte]), 0666)
                if err != nil {
                    t_1.fatal(err)
                }
            }
            {
                let (got_mode, got_time) = dir.mode()
                if (got_mode != tt.want_mode) or (got_time != tt.want_time) {
                    t_1.errorf("ModeFilePath(contents=%s).Mode() = %q, %v, want %q, %v", tt.in, got_mode, got_time, tt.want_mode, tt.want_time)
                }
            }
        })
    }
}
