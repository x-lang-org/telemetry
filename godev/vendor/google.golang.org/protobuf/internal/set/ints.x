// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Package set provides simple set data structures for uint64s.

module set

import math.bits

// int64s represents a set of integers within the range of 0..63.
type Int64s = uint64

export function (bs: &Int64s).len() -> integer {
    return bits::ones_count64(((*bs) as uint64))
}

export function (bs: &Int64s).has(n: uint64) -> boolean {
    return (((*bs) as uint64) & ((1 as uint64) << n)) > 0
}

export function (bs: &Int64s).set(n: uint64) {
    *(bs as (&uint64)) |= (1 as uint64) << n
}

export function (bs: &Int64s).clear(n: uint64) {
    *(bs as (&uint64)) &= ~((1 as uint64) << n)
}

// Ints represents a set of integers within the range of 0..math.MaxUint64.
export struct Ints {
    lo: Int64s,
    hi: {uint64: struct {}},
}

export function (bs: &Ints).len() -> integer {
    return bs.lo.len() + bs.hi.length()
}

export function (bs: &Ints).has(n: uint64) -> boolean {
    if n < 64 {
        return bs.lo.has(n)
    }
    let (_, ok) = bs.hi[n]
    return ok
}

export function (mutable bs: &Ints).set(n: uint64) {
    if n < 64 {
        bs.lo.set(n)
        return
    }
    if bs.hi == nil {
        bs.hi = ({uint64: struct {}})::new()
    }
    bs.hi[n] = struct {} {}
}

export function (bs: &Ints).clear(n: uint64) {
    if n < 64 {
        bs.lo.clear(n)
        return
    }
    bs.hi.remove(n)
}
