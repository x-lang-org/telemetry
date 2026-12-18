// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Package timeseries implements a time series structure for stats collection.

module timeseries

import fmt
import log
import time

const TIME_SERIES_NUM_BUCKETS = 64
const MINUTE_HOUR_SERIES_NUM_BUCKETS = 60

let time_series_resolutions = ([time::Duration]) { 1 * time::SECOND, 10 * time::SECOND, 1 * time::MINUTE, 10 * time::MINUTE, 1 * time::HOUR, 6 * time::HOUR, 24 * time::HOUR, 7 * 24 * time::HOUR, 4 * 7 * 24 * time::HOUR, 16 * 7 * 24 * time::HOUR }

let minute_hour_series_resolutions = ([time::Duration]) { 1 * time::SECOND, 1 * time::MINUTE }

// An Observable is a kind of data that can be aggregated in a time series.
export interface Observable {
    function multiply(ratio: float)
    function add(other: Observable)
    function clear()
    function copy_from(other: Observable)
}

// Float attaches the methods of Observable to a float64.
export type FloatValue = float

// NewFloat returns a Float.
export function new_float() -> Observable {
    let f = (0 as FloatValue)
    return &f
}

// String returns the float as a string.
export function (f: &FloatValue).string() -> string {
    return fmt::sprintf("%g", f.value())
}

// Value returns the float's value.
export function (f: &FloatValue).value() -> float {
    return ((*f) as float)
}

export function (f: &FloatValue).multiply(ratio: float) {
    *f *= (ratio as FloatValue)
}

export function (f: &FloatValue).add(other: Observable) {
    let o = assert_as<&FloatValue>(other)
    *f += *o
}

export function (f: &FloatValue).clear() {
    *f = 0
}

export function (f: &FloatValue).copy_from(other: Observable) {
    let o = assert_as<&FloatValue>(other)
    *f = *o
}

// A Clock tells the current time.
export interface Clock {
    function time() -> time::Time
}

type DefaultClock = integer

let mutable default_clock_instance: DefaultClock

export function (self_recv: DefaultClock).time() -> time::Time {
    return time::now()
}

// Information kept per level. Each level consists of a circular list of
// observations. The start of the level may be derived from end and the
// len(buckets) * sizeInMillis.
struct TsLevel {
    oldest: integer,
    newest: integer,
    end: time::Time,
    size: time::Duration,
    buckets: [Observable],
    provider: () -> Observable,
}

export function (mutable l: &TsLevel).clear() {
    l.oldest = 0
    l.newest = l.buckets.length() - 1
    l.end = time::Time {}
    for i in 0..<l.buckets.length() {
        if l.buckets[i] != nil {
            l.buckets[i].clear()
            l.buckets[i] = nil
        }
    }
}

export function (mutable l: &TsLevel).init_level(size: time::Duration, num_buckets: integer, f: () -> Observable) {
    l.size = size
    l.provider = f
    l.buckets = ([Observable])::with_length(num_buckets)
}

// Each level is represented by a sequence of buckets. Each bucket spans an
// interval equal to the resolution of the level. New observations are added
// to the last bucket.
struct TimeSeries_1 {
    provider: () -> Observable,
    num_buckets: integer,
    levels: [&TsLevel],
    last_add: time::Time,
    total_field: Observable,
    clock: Clock,
    pending: Observable,
    pending_time: time::Time,
    dirty: boolean,
}

// init initializes a level according to the supplied criteria.
function (mutable ts: &TimeSeries_1).init(resolutions: [time::Duration], f: () -> Observable, num_buckets: integer, clock: Clock) {
    ts.provider = f
    ts.num_buckets = num_buckets
    ts.clock = clock
    ts.levels = ([&TsLevel])::with_length(resolutions.length())
    for i in 0..<resolutions.length() {
        if (i > 0) and (resolutions[i - 1] >= resolutions[i]) {
            log::print("timeseries: resolutions must be monotonically increasing")
            break
        }
        let new_level = &TsLevel {}
        new_level.init_level(resolutions[i], ts.num_buckets, ts.provider)
        ts.levels[i] = new_level
    }
    ts.clear()
}

// Clear removes all observations from the time series.
export function (mutable ts: &TimeSeries_1).clear() {
    ts.last_add = time::Time {}
    ts.total_field = ts.reset_observation(ts.total_field)
    ts.pending = ts.reset_observation(ts.pending)
    ts.pending_time = time::Time {}
    ts.dirty = false
    for i in 0..<ts.levels.length() {
        ts.levels[i].clear()
    }
}

// Add records an observation at the current time.
export function (ts: &TimeSeries_1).add(observation: Observable) {
    ts.add_with_time(observation, ts.clock.time())
}

// AddWithTime records an observation at the specified time.
export function (mutable ts: &TimeSeries_1).add_with_time(observation: Observable, t: time::Time) {
    let small_bucket_duration = ts.levels[0].size
    if t.after(ts.last_add) {
        ts.last_add = t
    }
    if t.after(ts.pending_time) {
        ts.advance(t)
        ts.merge_pending_updates()
        ts.pending_time = ts.levels[0].end
        ts.pending.copy_from(observation)
        ts.dirty = true
    } else if t.after(ts.pending_time.add(-1 * small_bucket_duration)) {
        ts.pending.add(observation)
        ts.dirty = true
    } else {
        ts.merge_value(observation, t)
    }
}

// mergeValue inserts the observation at the specified time in the past into all levels.
function (ts: &TimeSeries_1).merge_value(observation: Observable, t: time::Time) {
    for level in ts.levels {
        let index = (ts.num_buckets - 1) - ((level.end.sub(t) / level.size) as integer)
        if (0 <= index) and (index < ts.num_buckets) {
            let bucket_number = (level.oldest + index) % ts.num_buckets
            if level.buckets[bucket_number] == nil {
                level.buckets[bucket_number] = level.provider()
            }
            level.buckets[bucket_number].add(observation)
        }
    }
    ts.total_field.add(observation)
}

// mergePendingUpdates applies the pending updates into all levels.
function (mutable ts: &TimeSeries_1).merge_pending_updates() {
    if ts.dirty {
        ts.merge_value(ts.pending, ts.pending_time)
        ts.pending = ts.reset_observation(ts.pending)
        ts.dirty = false
    }
}

// advance cycles the buckets at each level until the latest bucket in
// each level can hold the time specified.
function (ts: &TimeSeries_1).advance(mutable t: time::Time) {
    if not t.after(ts.levels[0].end) {
        return
    }
    {
        let mutable i = 0
        while i < ts.levels.length() {
            let mutable level = ts.levels[i]
            if not level.end.before(t) {
                break
            }
            if not t.before(level.end.add(level.size * (ts.num_buckets as time::Duration))) {
                for b in level.buckets {
                    ts.reset_observation(b)
                }
                level.end = time::unix(0, (t.unix_nano() / level.size.nanoseconds()) * level.size.nanoseconds())
            }
            while t.after(level.end) {
                level.end = level.end.add(level.size)
                level.newest = level.oldest
                level.oldest = (level.oldest + 1) % ts.num_buckets
                ts.reset_observation(level.buckets[level.newest])
            }
            t = level.end
            i += 1
        }
    }
}

// Latest returns the sum of the num latest buckets from the level.
export function (ts: &TimeSeries_1).latest(level: integer, num: integer) -> Observable {
    let now = ts.clock.time()
    if ts.levels[0].end.before(now) {
        ts.advance(now)
    }
    ts.merge_pending_updates()
    let result = ts.provider()
    let l = ts.levels[level]
    let mutable index = l.newest
    {
        let mutable i = 0
        while i < num {
            if l.buckets[index] != nil {
                result.add(l.buckets[index])
            }
            if index == 0 {
                index = ts.num_buckets
            }
            index -= 1
            i += 1
        }
    }
    return result
}

// LatestBuckets returns a copy of the num latest buckets from level.
export function (ts: &TimeSeries_1).latest_buckets(level: integer, num: integer) -> [Observable] {
    if (level < 0) or (level > ts.levels.length()) {
        log::print("timeseries: bad level argument: ", level)
        return nil
    }
    if (num < 0) or (num >= ts.num_buckets) {
        log::print("timeseries: bad num argument: ", num)
        return nil
    }
    let mutable results = ([Observable])::with_length(num)
    let now = ts.clock.time()
    if ts.levels[0].end.before(now) {
        ts.advance(now)
    }
    ts.merge_pending_updates()
    let l = ts.levels[level]
    let mutable index = l.newest
    {
        let mutable i = 0
        while i < num {
            let result = ts.provider()
            results[i] = result
            if l.buckets[index] != nil {
                result.copy_from(l.buckets[index])
            }
            if index == 0 {
                index = ts.num_buckets
            }
            index -= 1
            i += 1
        }
    }
    return results
}

// ScaleBy updates observations by scaling by factor.
export function (ts: &TimeSeries_1).scale_by(factor: float) {
    for l in ts.levels {
        {
            let mutable i = 0
            while i < ts.num_buckets {
                l.buckets[i].multiply(factor)
                i += 1
            }
        }
    }
    ts.total_field.multiply(factor)
    ts.pending.multiply(factor)
}

// Range returns the sum of observations added over the specified time range.
// If start or finish times don't fall on bucket boundaries of the same
// level, then return values are approximate answers.
export function (ts: &TimeSeries_1).range(start: time::Time, finish: time::Time) -> Observable {
    return ts.compute_range(start, finish, 1)[0]
}

// Recent returns the sum of observations from the last delta.
export function (ts: &TimeSeries_1).recent(delta: time::Duration) -> Observable {
    let now = ts.clock.time()
    return ts.range(now.add(-delta), now)
}

// Total returns the total of all observations.
export function (ts: &TimeSeries_1).total() -> Observable {
    ts.merge_pending_updates()
    return ts.total_field
}

// ComputeRange computes a specified number of values into a slice using
// the observations recorded over the specified time period. The return
// values are approximate if the start or finish times don't fall on the
// bucket boundaries at the same level or if the number of buckets spanning
// the range is not an integral multiple of num.
export function (ts: &TimeSeries_1).compute_range(start: time::Time, finish: time::Time, num: integer) -> [Observable] {
    if start.after(finish) {
        log::printf("timeseries: start > finish, %v>%v", start, finish)
        return nil
    }
    if num < 0 {
        log::printf("timeseries: num < 0, %v", num)
        return nil
    }
    let results = ([Observable])::with_length(num)
    for l in ts.levels {
        if not start.before(l.end.add(-l.size * (ts.num_buckets as time::Duration))) {
            ts.extract(l, start, finish, num, results)
            return results
        }
    }
    ts.extract(ts.levels[ts.levels.length() - 1], start, finish, num, results)
    return results
}

// RecentList returns the specified number of values in slice over the most
// recent time period of the specified range.
export function (ts: &TimeSeries_1).recent_list(delta: time::Duration, num: integer) -> [Observable] {
    if delta < 0 {
        return nil
    }
    let now = ts.clock.time()
    return ts.compute_range(now.add(-delta), now, num)
}

// extract returns a slice of specified number of observations from a given
// level over a given range.
function (ts: &TimeSeries_1).extract(l: &TsLevel, start: time::Time, finish: time::Time, num: integer, mutable results: [Observable]) {
    ts.merge_pending_updates()
    let src_interval = l.size
    let dst_interval = finish.sub(start) / (num as time::Duration)
    let mutable dst_start = start
    let mutable src_start = l.end.add(-src_interval * (ts.num_buckets as time::Duration))
    let mutable src_index = 0
    if dst_start.after(src_start) {
        let advance = ((dst_start.sub(src_start) / src_interval) as integer)
        src_index += advance
        src_start = src_start.add((advance as time::Duration) * src_interval)
    }
    {
        let mutable i = 0
        while i < num {
            results[i] = ts.reset_observation(results[i])
            let dst_end = dst_start.add(dst_interval)
            while (src_index < ts.num_buckets) and src_start.before(dst_end) {
                let mutable src_end = src_start.add(src_interval)
                if src_end.after(ts.last_add) {
                    src_end = ts.last_add
                }
                if not src_end.before(dst_start) {
                    let src_value = l.buckets[(src_index + l.oldest) % ts.num_buckets]
                    if not src_start.before(dst_start) and not src_end.after(dst_end) {
                        if src_value != nil {
                            results[i].add(src_value)
                        }
                    } else {
                        let overlap_start = max_time(src_start, dst_start)
                        let overlap_end = min_time(src_end, dst_end)
                        let base = src_end.sub(src_start)
                        let fraction = overlap_end.sub(overlap_start).seconds() / base.seconds()
                        let used = ts.provider()
                        if src_value != nil {
                            used.copy_from(src_value)
                        }
                        used.multiply(fraction)
                        results[i].add(used)
                    }
                    if src_end.after(dst_end) {
                        break
                    }
                }
                src_index += 1
                src_start = src_start.add(src_interval)
            }
            dst_start = dst_start.add(dst_interval)
            i += 1
        }
    }
}

// resetObservation clears the content so the struct may be reused.
function (ts: &TimeSeries_1).reset_observation(mutable observation: Observable) -> Observable {
    if observation == nil {
        observation = ts.provider()
    } else {
        observation.clear()
    }
    return observation
}

// TimeSeries tracks data at granularities from 1 second to 16 weeks.
export struct TimeSeries {
    private TimeSeries_1,
}

// NewTimeSeries creates a new TimeSeries using the function provided for creating new Observable.
export function new_time_series(f: () -> Observable) -> &TimeSeries {
    return new_time_series_with_clock(f, default_clock_instance)
}

// NewTimeSeriesWithClock creates a new TimeSeries using the function provided for creating new Observable and the clock for
// assigning timestamps.
export function new_time_series_with_clock(f: () -> Observable, clock: Clock) -> &TimeSeries {
    let ts = &TimeSeries {}
    ts.TimeSeries_1.init(time_series_resolutions, f, TIME_SERIES_NUM_BUCKETS, clock)
    return ts
}

// MinuteHourSeries tracks data at granularities of 1 minute and 1 hour.
export struct MinuteHourSeries {
    private TimeSeries_1,
}

// NewMinuteHourSeries creates a new MinuteHourSeries using the function provided for creating new Observable.
export function new_minute_hour_series(f: () -> Observable) -> &MinuteHourSeries {
    return new_minute_hour_series_with_clock(f, default_clock_instance)
}

// NewMinuteHourSeriesWithClock creates a new MinuteHourSeries using the function provided for creating new Observable and the clock for
// assigning timestamps.
export function new_minute_hour_series_with_clock(f: () -> Observable, clock: Clock) -> &MinuteHourSeries {
    let ts = &MinuteHourSeries {}
    ts.TimeSeries_1.init(minute_hour_series_resolutions, f, MINUTE_HOUR_SERIES_NUM_BUCKETS, clock)
    return ts
}

export function (ts: &MinuteHourSeries).minute() -> Observable {
    return ts.TimeSeries_1.latest(0, 60)
}

export function (ts: &MinuteHourSeries).hour() -> Observable {
    return ts.TimeSeries_1.latest(1, 60)
}

function min_time(a: time::Time, b: time::Time) -> time::Time {
    if a.before(b) {
        return a
    }
    return b
}

function max_time(a: time::Time, b: time::Time) -> time::Time {
    if a.after(b) {
        return a
    }
    return b
}
