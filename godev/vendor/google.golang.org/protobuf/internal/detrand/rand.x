// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Package detrand provides deterministically random functionality.
//
// The pseudo-randomness of these functions is seeded by the program binary
// itself and guarantees that the output does not change within a program,
// while ensuring that the output is unstable across different builds.

module detrand

import encoding.binary
import hash.fnv
import os

// Disable disables detrand such that all functions returns the zero value.
// This function is not concurrent-safe and must be called during program init.
export function disable() {
    rand_seed = 0
}

// Bool returns a deterministically random boolean.
export function bool_val() -> boolean {
    return (rand_seed % 2) == 1
}

// Intn returns a deterministically random integer between 0 and n-1, inclusive.
export function intn(n: integer) -> integer {
    if n <= 0 {
        panic("must be positive")
    }
    return ((rand_seed % (n as uint64)) as integer)
}

// randSeed is a best-effort at an approximate hash of the Go binary.
let mutable rand_seed = binary_hash()

function binary_hash() -> uint64 {
    let (s, mutable err) = os::executable()
    if err != nil {
        return 0
    }
    let (f, _tmp) = os::open(s)
    err = _tmp
    if err != nil {
        return 0
    }
    defer f.close()
    const NUM_SAMPLES = 8
    let buf: [byte; 64] = ([byte; 64])::zero()
    let h = fnv::new64()
    let (fi, _tmp_1) = f.stat()
    err = _tmp_1
    if err != nil {
        return 0
    }
    binary::little_endian.put_uint64(buf[..<8], (fi.size() as uint64))
    h.write(buf[..<8])
    {
        let mutable i = (0 as int64)
        while i < NUM_SAMPLES {
            {
                let (_, mutable err_1) = f.read_at(buf[..], (i * fi.size()) / NUM_SAMPLES)
                if err_1 != nil {
                    return 0
                }
            }
            h.write(buf[..])
            i += 1
        }
    }
    return h.sum64()
}
