// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Defensive debug-only utility to track that functions run on the
// goroutine that they're supposed to.

module http2

import bytes
import errors
import fmt
import os
import runtime
import strconv
import sync
import sync.atomic

export let debug_goroutines = os::getenv("DEBUG_HTTP2_GOROUTINES") == "1"

// Setting DebugGoroutines to false during a test to disable goroutine debugging
// results in race detector complaints when a test leaves goroutines running before
// returning. Tests shouldn't do this, of course, but when they do it generally shows
// up as infrequent, hard-to-debug flakes. (See #66519.)
//
// Disable goroutine debugging during individual tests with an atomic bool.
// (Note that it's safe to enable/disable debugging mid-test, so the actual race condition
// here is harmless.)
let mutable disable_debug_goroutines: atomic::Bool

type GoroutineLock = uint64

function new_goroutine_lock() -> GoroutineLock {
    if not debug_goroutines or disable_debug_goroutines.load() {
        return 0
    }
    return (cur_goroutine_id() as GoroutineLock)
}

function (g: GoroutineLock).check() {
    if not debug_goroutines or disable_debug_goroutines.load() {
        return
    }
    if cur_goroutine_id() != (g as uint64) {
        panic("running on the wrong goroutine")
    }
}

function (g: GoroutineLock).check_not_on() {
    if not debug_goroutines or disable_debug_goroutines.load() {
        return
    }
    if cur_goroutine_id() == (g as uint64) {
        panic("running on the wrong goroutine")
    }
}

let goroutine_space = ("goroutine " as [byte])

function cur_goroutine_id() -> uint64 {
    let bp = assert_as<&[byte]>(little_buf.get())
    defer little_buf.put(bp)
    let mutable b = *bp
    b = b[..<runtime::stack(b, false)]
    b = bytes::trim_prefix(b, goroutine_space)
    let i = bytes::index_byte(b, ' ')
    if i < 0 {
        panic(fmt::sprintf("No space found in %q", b))
    }
    b = b[..<i]
    let (n, err) = parse_uint_bytes(b, 10, 64)
    if err != nil {
        panic(fmt::sprintf("Failed to parse goroutine ID out of %q: %v", b, err))
    }
    return n
}

let little_buf = sync::Pool { new: function() -> any {
    let buf = ([byte])::with_length(64)
    return &buf
} }

// parseUintBytes is like strconv.ParseUint, but using a []byte.
function parse_uint_bytes(mutable s: [byte], mutable base: integer, mutable bit_size: integer) -> (uint64, Error) {
    let mutable n: uint64 = 0
    _ = n
    let mutable err: Error = nil
    _ = err
    let mutable cutoff: uint64 = 0
    let mutable max_val: uint64 = 0
    if bit_size == 0 {
        bit_size = (strconv::INT_SIZE as integer)
    }
    let s0 = s
    when {
        (s.length() < 1) => {
            err = strconv::err_syntax
            jump 'error
        }
        ((2 <= base) and (base <= 36)) => {
        }
        (base == 0) => {
            when {
                ((s[0] == '0') and (s.length() > 1) and ((s[1] == 'x') or (s[1] == 'X'))) => {
                    base = 16
                    s = s[2..]
                    if s.length() < 1 {
                        err = strconv::err_syntax
                        jump 'error
                    }
                }
                (s[0] == '0') => {
                    base = 8
                }
                _ => {
                    base = 10
                }
            }
        }
        _ => {
            err = errors::new("invalid base " + strconv::itoa(base))
            jump 'error
        }
    }
    n = 0
    cutoff = cutoff64(base)
    max_val = (1 << (bit_size as uint)) - 1
    {
        let mutable i = 0
        while i < s.length() {
            let mutable v: byte = 0
            let d = s[i]
            when {
                (('0' <= d) and (d <= '9')) => {
                    v = d - '0'
                }
                (('a' <= d) and (d <= 'z')) => {
                    v = (d - 'a') + 10
                }
                (('A' <= d) and (d <= 'Z')) => {
                    v = (d - 'A') + 10
                }
                _ => {
                    n = 0
                    err = strconv::err_syntax
                    jump 'error
                }
            }
            if (v as integer) >= base {
                n = 0
                err = strconv::err_syntax
                jump 'error
            }
            if n >= cutoff {
                n = (1 << 64) - 1
                err = strconv::err_range
                jump 'error
            }
            n *= (base as uint64)
            let n1 = n + (v as uint64)
            if (n1 < n) or (n1 > max_val) {
                n = (1 << 64) - 1
                err = strconv::err_range
                jump 'error
            }
            n = n1
            i += 1
        }
    }
    return (n, nil)
    label 'error:
    return (n, &strconv::NumError { func: "ParseUint", num: (s0 as string), err: err })
}

// Return the first number n such that n*base >= 1<<64.
function cutoff64(base: integer) -> uint64 {
    if base < 2 {
        return 0
    }
    return (((1 << 64) - 1) / (base as uint64)) + 1
}
