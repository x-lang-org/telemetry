// Copyright 2023 Google Inc.  All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module uuid

import io

// UUID version 7 features a time-ordered value field derived from the widely
// implemented and well known Unix Epoch timestamp source,
// the number of milliseconds seconds since midnight 1 Jan 1970 UTC, leap seconds excluded.
// As well as improved entropy characteristics over versions 1 or 6.
//
// see https://datatracker.ietf.org/doc/html/draft-peabody-dispatch-new-uuid-format-03#name-uuid-version-7
//
// Implementations SHOULD utilize UUID version 7 over UUID version 1 and 6 if possible.
//
// NewV7 returns a Version 7 UUID based on the current time(Unix Epoch).
// Uses the randomness pool if it was enabled with EnableRandPool.
// On error, NewV7 returns Nil and an error
export function new_v7() -> (UUID, Error) {
    let (uuid, err) = new_random()
    if err != nil {
        return (uuid, err)
    }
    make_v7(uuid[..])
    return (uuid, nil)
}

// NewV7FromReader returns a Version 7 UUID based on the current time(Unix Epoch).
// it use NewRandomFromReader fill random bits.
// On error, NewV7FromReader returns Nil and an error.
export function new_v7_from_reader(r: io::Reader) -> (UUID, Error) {
    let (uuid, err) = new_random_from_reader(r)
    if err != nil {
        return (uuid, err)
    }
    make_v7(uuid[..])
    return (uuid, nil)
}

// makeV7 fill 48 bits time (uuid[0] - uuid[5]), set version b0111 (uuid[6])
// uuid[8] already has the right version number (Variant is 10)
// see function NewV7 and NewV7FromReader
function make_v7(mutable uuid: [byte]) {
    _ = uuid[15]
    let (t, s) = get_v7_time()
    uuid[0] = ((t >> 40) as byte)
    uuid[1] = ((t >> 32) as byte)
    uuid[2] = ((t >> 24) as byte)
    uuid[3] = ((t >> 16) as byte)
    uuid[4] = ((t >> 8) as byte)
    uuid[5] = (t as byte)
    uuid[6] = 0x70 | (0x0F & ((s >> 8) as byte))
    uuid[7] = (s as byte)
}

// lastV7time is the last time we returned stored as:
//
//	52 bits of time in milliseconds since epoch
//	12 bits of (fractional nanoseconds) >> 8
let mutable last_v7time: int64

const NANO_PER_MILLI = 1000000

// getV7Time returns the time in milliseconds and nanoseconds / 256.
// The returned (milli << 12 + seq) is guarenteed to be greater than
// (milli << 12 + seq) returned by any previous call to getV7Time.
function get_v7_time() -> (int64, int64) {
    let mutable milli: int64 = 0
    let mutable seq: int64 = 0
    function() {
        time_mu.lock()
        defer time_mu.unlock()
        let nano = time_now().unix_nano()
        milli = nano / NANO_PER_MILLI
        seq = (nano - (milli * NANO_PER_MILLI)) >> 8
        let mutable now = (milli << 12) + seq
        if now <= last_v7time {
            now = last_v7time + 1
            milli = now >> 12
            seq = now & 0xfff
        }
        last_v7time = now
        (milli, seq) = (milli, seq)
        return
    }()
    return (milli, seq)
}
