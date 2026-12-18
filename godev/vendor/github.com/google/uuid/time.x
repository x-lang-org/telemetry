// Copyright 2016 Google Inc.  All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module uuid

import encoding.binary
import sync
import time

// A Time represents a time as the number of 100's of nanoseconds since 15 Oct
// 1582.
export type Time = int64

const LILLIAN = 2299160
const UNIX = 2440587
const EPOCH = UNIX - LILLIAN
const G1582 = EPOCH * 86400
const G1582NS100 = G1582 * 10000000

let mutable time_mu: sync::Mutex
let mutable lasttime: uint64
let mutable clock_seq: uint16
let time_now = time::now

// UnixTime converts t the number of seconds and nanoseconds using the Unix
// epoch of 1 Jan 1970.
export function (t: Time).unix_time() -> (int64, int64) {
    let mutable sec: int64 = 0
    _ = sec
    let mutable nsec: int64 = 0
    _ = nsec
    sec = ((t - G1582NS100) as int64)
    nsec = (sec % 10000000) * 100
    sec /= 10000000
    return (sec, nsec)
}

// GetTime returns the current Time (100s of nanoseconds since 15 Oct 1582) and
// clock sequence as well as adjusting the clock sequence as needed.  An error
// is returned if the current time cannot be determined.
export function get_time() -> (Time, uint16, Error) {
    defer time_mu.unlock()
    time_mu.lock()
    return get_time_1()
}

function get_time_1() -> (Time, uint16, Error) {
    let t = time_now()
    if clock_seq == 0 {
        set_clock_sequence_1(-1)
    }
    let now = ((t.unix_nano() / 100) as uint64) + G1582NS100
    if now <= lasttime {
        clock_seq = ((clock_seq + 1) & 0x3fff) | 0x8000
    }
    lasttime = now
    return ((now as Time), clock_seq, nil)
}

// ClockSequence returns the current clock sequence, generating one if not
// already set.  The clock sequence is only used for Version 1 UUIDs.
//
// The uuid package does not use global static storage for the clock sequence or
// the last time a UUID was generated.  Unless SetClockSequence is used, a new
// random clock sequence is generated the first time a clock sequence is
// requested by ClockSequence, GetTime, or NewUUID.  (section 4.2.1.1)
export function clock_sequence() -> integer {
    defer time_mu.unlock()
    time_mu.lock()
    return clock_sequence_1()
}

function clock_sequence_1() -> integer {
    if clock_seq == 0 {
        set_clock_sequence_1(-1)
    }
    return ((clock_seq & 0x3fff) as integer)
}

// SetClockSequence sets the clock sequence to the lower 14 bits of seq.  Setting to
// -1 causes a new sequence to be generated.
export function set_clock_sequence(seq: integer) {
    defer time_mu.unlock()
    time_mu.lock()
    set_clock_sequence_1(seq)
}

function set_clock_sequence_1(mutable seq: integer) {
    if seq == -1 {
        let b: [byte; 2] = ([byte; 2])::zero()
        random_bits(b[..])
        seq = ((b[0] as integer) << 8) | (b[1] as integer)
    }
    let old_seq = clock_seq
    clock_seq = ((seq & 0x3fff) as uint16) | 0x8000
    if old_seq != clock_seq {
        lasttime = 0
    }
}

// Time returns the time in 100s of nanoseconds since 15 Oct 1582 encoded in
// uuid.  The time is only defined for version 1, 2, 6 and 7 UUIDs.
export function (uuid: UUID).time() -> Time {
    let mutable t: Time = 0
    when uuid.version() is {
        6 => {
            let mutable time_1 = binary::big_endian.uint64(uuid[..<8])
            t = (time_1 as Time)
        }
        7 => {
            let mutable time_2 = binary::big_endian.uint64(uuid[..<8])
            t = ((((time_2 >> 16) * 10000) + G1582NS100) as Time)
        }
        _ => {
            let mutable time_3 = (binary::big_endian.uint32(uuid[0..<4]) as int64)
            time_3 |= (binary::big_endian.uint16(uuid[4..<6]) as int64) << 32
            time_3 |= ((binary::big_endian.uint16(uuid[6..<8]) & 0xfff) as int64) << 48
            t = (time_3 as Time)
        }
    }
    return t
}

// ClockSequence returns the clock sequence encoded in uuid.
// The clock sequence is only well defined for version 1 and 2 UUIDs.
export function (uuid: UUID).clock_sequence() -> integer {
    return (binary::big_endian.uint16(uuid[8..<10]) as integer) & 0x3fff
}
