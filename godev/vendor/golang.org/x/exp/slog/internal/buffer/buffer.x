// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Package buffer provides a pool-allocated byte buffer.

module buffer

import sync

// Buffer adapted from go/src/fmt/print.go
export type Buffer = [byte]

// Having an initial size gives a dramatic speedup.
let buf_pool = sync::Pool { new: function() -> any {
    let b = ([byte])::with_capacity(1024)
    return ((&b) as (&Buffer))
} }

export function new() -> &Buffer {
    return assert_as<&Buffer>(buf_pool.get())
}

export function (b: &Buffer).free() {
    const MAX_BUFFER_SIZE = 16 << 10
    if (*b).capacity() <= MAX_BUFFER_SIZE {
        *b = (*b)[..<0]
        buf_pool.put(b)
    }
}

export function (b: &Buffer).reset() {
    *b = (*b)[..<0]
}

export function (b: &Buffer).write(p: [byte]) -> (integer, Error) {
    *b = (*b).extend(p)
    return (p.length(), nil)
}

export function (b: &Buffer).write_string(s: string) {
    *b = (*b).extend(s)
}

export function (b: &Buffer).write_byte(c: byte) {
    *b = (*b).appending(c)
}

export function (b: &Buffer).write_pos_int(i: integer) {
    b.write_pos_int_width(i, 0)
}

// WritePosIntWidth writes non-negative integer i to the buffer, padded on the left
// by zeroes to the given width. Use a width of 0 to omit padding.
export function (b: &Buffer).write_pos_int_width(mutable i: integer, mutable width: integer) {
    if i < 0 {
        panic("negative int")
    }
    let mutable bb: [byte; 20] = ([byte; 20])::zero()
    let mutable bp = bb.length() - 1
    while (i >= 10) or (width > 1) {
        width -= 1
        let q = i / 10
        bb[bp] = ((('0' + i) - (q * 10)) as byte)
        bp -= 1
        i = q
    }
    bb[bp] = (('0' + i) as byte)
    b.write(bb[bp..])
}

export function (b: &Buffer).string() -> string {
    return ((*b) as string)
}
