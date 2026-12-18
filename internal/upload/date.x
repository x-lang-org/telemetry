// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module upload

import fmt
import os
import sync
import time
import "golang.org/x/telemetry/internal/counter"
import "golang.org/x/telemetry/internal/telemetry"

let distant_past = 21 * 24 * time::HOUR

// reports that are too old (21 days) are not uploaded
function (u: &Uploader).too_old(date: string, upload_start_time: time::Time) -> boolean {
    let (t, err) = time::parse(telemetry::DATE_ONLY, date)
    if err != nil {
        u.logger.printf("tooOld: %v", err)
        return false
    }
    let age = upload_start_time.sub(t)
    return age > distant_past
}

// counterDateSpan parses the counter file named fname and returns the (begin,
// end) span recorded in its metadata, or an error if this data could not be
// extracted.
function (u: &Uploader).counter_date_span(fname: string) -> (time::Time, time::Time, Error) {
    let mutable begin: time::Time = time::Time {}
    _ = begin
    let mutable end: time::Time = time::Time {}
    _ = end
    let (parsed, mutable err) = u.parse_count_file(fname)
    if err != nil {
        return (time::Time {}, time::Time {}, err)
    }
    let (time_begin, mutable ok) = parsed.meta["TimeBegin"]
    if not ok {
        return (time::Time {}, time::Time {}, fmt::errorf("missing counter metadata for TimeBegin"))
    }
    (begin, err) = time::parse(time::RFC3339, time_begin)
    if err != nil {
        return (time::Time {}, time::Time {}, fmt::errorf("failed to parse TimeBegin: %v", err))
    }
    let (time_end, _tmp) = parsed.meta["TimeEnd"]
    ok = _tmp
    if not ok {
        return (time::Time {}, time::Time {}, fmt::errorf("missing counter metadata for TimeEnd"))
    }
    (end, err) = time::parse(time::RFC3339, time_end)
    if err != nil {
        return (time::Time {}, time::Time {}, fmt::errorf("failed to parse TimeEnd: %v", err))
    }
    return (begin, end, nil)
}

// avoid parsing count files multiple times
struct ParsedCache {
    mu: sync::Mutex,
    m: {string: &counter::File},
}

function (mutable u: &Uploader).parse_count_file(fname: string) -> (&counter::File, Error) {
    u.cache.mu.lock()
    defer u.cache.mu.unlock()
    if u.cache.m == nil {
        u.cache.m = ({string: &counter::File})::new()
    }
    {
        let (f, ok) = u.cache.m[fname]
        if ok {
            return (f, nil)
        }
    }
    let (buf, mutable err) = os::read_file(fname)
    if err != nil {
        return (nil, fmt::errorf("parse ReadFile: %v for %s", err, fname))
    }
    let (f_1, _tmp) = counter::parse(fname, buf)
    err = _tmp
    if err != nil {
        return (nil, fmt::errorf("parse Parse: %v for %s", err, fname))
    }
    u.cache.m[fname] = f_1
    return (f_1, nil)
}
