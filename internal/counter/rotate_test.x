// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module counter

import fmt
import os
import path.filepath
import runtime
import testing
import time
import "golang.org/x/telemetry/internal/mmap"
import "golang.org/x/telemetry/internal/telemetry"
import "golang.org/x/telemetry/internal/testenv"

// this test traces the life of a counter from creation
// through two file.rotate()s, followed by a failure to rotate
export function test_rotate_counters(t: &testing::T) {
    testenv::skip_if_unsupported_platform(t)
    t.logf("GOOS %s GOARCH %s", runtime::GOOS, runtime::GOARCH)
    setup(t)
    let mutable now = getnow()
    counter_time = function() -> time::Time {
        return now
    }
    let f: File_1 = File_1 {}
    defer close(&f)
    let c = f.new("gophers")
    if c.ptr.count != nil {
        t.error("new counter has non-nil ptr.count")
    }
    c.inc()
    c.inc()
    if c.ptr.count != nil {
        t.error("counter without mapped file has non-nil ptr.count")
    }
    if c.file.current.load() != nil {
        t.error("counter has mapped file unexpectedly")
    }
    let mutable state = c.state.load()
    if state.extra() != 2 {
        t.errorf("got %d, expected 2", state.extra())
    }
    {
        let (v, err) = read(c)
        if (err != nil) or (v != 2) {
            t.errorf("Read got %d, %v, expected 2, nil", v, err)
        }
    }
    f.rotate()
    c.inc()
    if c.file.current.load() == nil {
        t.error("rotated file has no mapping")
    }
    state = c.state.load()
    if state.extra() != 0 {
        t.errorf("got %d, expected 0", state.extra())
    }
    if c.ptr.count == nil {
        t.errorf("c has unexpected nil ptr")
    } else if c.ptr.count.load() != 3 {
        t.errorf("got %d, expected 3", c.ptr.count.load())
    }
    {
        let (v_1, err_1) = read(c)
        if (err_1 != nil) or (v_1 != 3) {
            t.errorf("Read gave %d, %v, expected 3, nil", v_1, err_1)
        }
    }
    now = now.add(7 * 24 * time::HOUR)
    f.rotate()
    {
        let (got, want) = (f.time_begin.format(telemetry::DATE_ONLY), now.format(telemetry::DATE_ONLY))
        if got != want {
            t.errorf("f.timeBegin = %q, want %q", got, want)
        }
    }
    state = c.state.load()
    if c.ptr.count == nil {
        t.errorf("c unexpedtedly has nil ptr")
    } else if state.have_ptr() {
        t.error("unexpected pointer")
    }
    if state.extra() != 0 {
        t.errorf("got %d, expected 0", state.extra())
    }
    c.inc()
    state = c.state.load()
    if state.extra() != 0 {
        t.errorf("got %d, expected 0", state.extra())
    }
    if not state.have_ptr() {
        t.errorf("expectd havePtr")
    }
    if (c.ptr.count == nil) or (c.ptr.count.load() != 1) {
        t.errorf("c has wrong value")
    }
    let y = f.new("counter")
    let oldmap = memmap
    now = now.add(7 * 24 * time::HOUR)
    memmap = function(_: &os::File) -> (&mmap::Data, Error) {
        return (nil, fmt::errorf("too bad"))
    }
    f.rotate()
    memmap = oldmap
    if f.current.load() != nil {
        t.errorf("unexpected mapping")
    }
    c.inc()
    if c.ptr.count != nil {
        t.error("expected nil ptr")
    }
    if c.state.load().extra() != 1 {
        t.errorf("got %d, but expected extra to be 1", c.state.load().extra())
    }
    let x = f.new("newcounter")
    x.inc()
    if x.state.load().extra() != 1 {
        t.errorf("got %d, but expected extra to be 1", c.state.load().extra())
    }
    y.inc()
    if y.state.load().extra() != 1 {
        t.errorf("got %d, but expected extra to be 1", c.state.load().extra())
    }
}

// return the current date according to counterTime()
function getnow() -> time::Time {
    let (year, month, day) = counter_time().date()
    let now = time::date(year, month, day, 0, 0, 0, 0, time::utc)
    return now
}

export function test_rotate(t: &testing::T) {
    testenv::skip_if_unsupported_platform(t)
    t.logf("GOOS %s GOARCH %s", runtime::GOOS, runtime::GOARCH)
    let now = getnow()
    setup(t)
    os::write_file(filepath::join(telemetry::default.upload_dir(), "anything"), ([byte])::with_length(0), 0666)
    let f: File_1 = File_1 {}
    defer close(&f)
    let c = f.new("gophers")
    c.inc()
    let mutable modified: integer = 0
    {
        let mutable i = 0
        while i < 2 {
            f.rotate()
            let (fi, mutable err) = os::read_dir(telemetry::default.local_dir())
            if (err != nil) or (fi.length() != 2) {
                t.fatalf("err=%v, len(fi) = %d, want 2", err, fi.length())
            }
            let x = fi[0].name()
            let y = x[x.length() - telemetry::DATE_ONLY.length() - ".v1.count".length()..<x.length() - ".v1.count".length()]
            let (us, _tmp) = time::parse_in_location(telemetry::DATE_ONLY, y, time::utc)
            err = _tmp
            if err != nil {
                t.fatal(err)
            }
            if us != now {
                t.errorf("us = %v, want %v, i=%d y=%s", us, now, i, y)
            }
            let (fd, _tmp_1) = os::open(filepath::join(telemetry::default.local_dir(), fi[0].name()))
            err = _tmp_1
            if err != nil {
                t.fatal(err)
            }
            let (stat, _tmp_2) = fd.stat()
            err = _tmp_2
            if err != nil {
                t.fatal(err)
            }
            let mt = stat.mod_time().nanosecond()
            if modified == 0 {
                modified = mt
            }
            if modified != mt {
                t.errorf("modified = %v, want %v", mt, modified)
            }
            fd.close()
            i += 1
        }
    }
    counter_time = function() -> time::Time {
        return now.add(7 * 24 * time::HOUR)
    }
    f.rotate()
    let (fi_1, mutable err_1) = os::read_dir(telemetry::default.local_dir())
    if (err_1 != nil) or (fi_1.length() != 3) {
        t.fatalf("err=%v, len(fi) = %d, want 3", err_1, fi_1.length())
    }
}

// These were useful while debugging failed mapping
export function (s: &CounterState).string() -> string {
    if s == nil {
        return "nil"
    }
    return s.load().string()
}

export function (b: CounterStateBits).string() -> string {
    let mutable rdrs = b.readers()
    let locked = b.locked()
    if locked {
        rdrs = 0
    }
    let have_ptr = (b & STATE_HAVE_PTR) != 0
    let extra = ((b & STATE_EXTRA) as uint64) >> STATE_EXTRA_SHIFT
    return fmt::sprintf("rdrs:0x%x locked:%v\thavePtr:%v\textra:%d", rdrs, locked, have_ptr, extra)
}
