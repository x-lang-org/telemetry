// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module http2

import errors
import fmt
import sync

// Buffer chunks are allocated from a pool to reduce pressure on GC.
// The maximum wasted space per dataBuffer is 2x the largest size class,
// which happens when the dataBuffer has multiple chunks and there is
// one unread byte in both the first and last chunks. We use a few size
// classes to minimize overheads for servers that typically receive very
// small request bodies.
//
// TODO: Benchmark to determine if the pools are necessary. The GC may have
// improved enough that we can instead allocate chunks like this:
// make([]byte, max(16<<10, expectedBytesRemaining))
let data_chunk_pools = ([sync::Pool; 5]) { sync::Pool { new: function() -> any {
    return new(([byte; 1 << 10])::zero())
} }, sync::Pool { new: function() -> any {
    return new(([byte; 2 << 10])::zero())
} }, sync::Pool { new: function() -> any {
    return new(([byte; 4 << 10])::zero())
} }, sync::Pool { new: function() -> any {
    return new(([byte; 8 << 10])::zero())
} }, sync::Pool { new: function() -> any {
    return new(([byte; 16 << 10])::zero())
} } }

function get_data_buffer_chunk(size: int64) -> [byte] {
    when {
        (size <= (1 << 10)) => {
            return assert_as<&[byte; 1 << 10]>(data_chunk_pools[0].get())[..]
        }
        (size <= (2 << 10)) => {
            return assert_as<&[byte; 2 << 10]>(data_chunk_pools[1].get())[..]
        }
        (size <= (4 << 10)) => {
            return assert_as<&[byte; 4 << 10]>(data_chunk_pools[2].get())[..]
        }
        (size <= (8 << 10)) => {
            return assert_as<&[byte; 8 << 10]>(data_chunk_pools[3].get())[..]
        }
        _ => {
            return assert_as<&[byte; 16 << 10]>(data_chunk_pools[4].get())[..]
        }
    }
}

function put_data_buffer_chunk(p: [byte]) {
    when p.length() is {
        (1 << 10) => {
            data_chunk_pools[0].put((p as (&[byte; 1 << 10])))
        }
        (2 << 10) => {
            data_chunk_pools[1].put((p as (&[byte; 2 << 10])))
        }
        (4 << 10) => {
            data_chunk_pools[2].put((p as (&[byte; 4 << 10])))
        }
        (8 << 10) => {
            data_chunk_pools[3].put((p as (&[byte; 8 << 10])))
        }
        (16 << 10) => {
            data_chunk_pools[4].put((p as (&[byte; 16 << 10])))
        }
        _ => {
            panic(fmt::sprintf("unexpected buffer len=%v", p.length()))
        }
    }
}

// dataBuffer is an io.ReadWriter backed by a list of data chunks.
// Each dataBuffer is used to read DATA frames on a single stream.
// The buffer is divided into chunks so the server can limit the
// total memory used by a single connection without limiting the
// request body size on any single stream.
struct DataBuffer {
    chunks: [[byte]],
    r: integer,
    w: integer,
    size: integer,
    expected: int64,
}

let err_read_empty = errors::new("read from empty dataBuffer")

// Read copies bytes from the buffer into p.
// It is an error to read when no data is available.
export function (mutable b: &DataBuffer).read(mutable p: [byte]) -> (integer, Error) {
    if b.size == 0 {
        return (0, err_read_empty)
    }
    let mutable ntotal: integer = 0
    while (p.length() > 0) and (b.size > 0) {
        let read_from = b.bytes_from_first_chunk()
        let n = p.copy_from(read_from)
        p = p[n..]
        ntotal += n
        b.r += n
        b.size -= n
        if b.r == b.chunks[0].length() {
            put_data_buffer_chunk(b.chunks[0])
            let end = b.chunks.length() - 1
            b.chunks[..<end].copy_from(b.chunks[1..])
            b.chunks[end] = nil
            b.chunks = b.chunks[..<end]
            b.r = 0
        }
    }
    return (ntotal, nil)
}

function (b: &DataBuffer).bytes_from_first_chunk() -> [byte] {
    if b.chunks.length() == 1 {
        return b.chunks[0][b.r..<b.w]
    }
    return b.chunks[0][b.r..]
}

// Len returns the number of bytes of the unread portion of the buffer.
export function (b: &DataBuffer).len() -> integer {
    return b.size
}

// Write appends p to the buffer.
export function (mutable b: &DataBuffer).write(mutable p: [byte]) -> (integer, Error) {
    let ntotal = p.length()
    while p.length() > 0 {
        let want = max((p.length() as int64), b.expected)
        let chunk = b.last_chunk_or_alloc(want)
        let n = chunk[b.w..].copy_from(p)
        p = p[n..]
        b.w += n
        b.size += n
        b.expected -= (n as int64)
    }
    return (ntotal, nil)
}

function (mutable b: &DataBuffer).last_chunk_or_alloc(want: int64) -> [byte] {
    if b.chunks.length() != 0 {
        let last = b.chunks[b.chunks.length() - 1]
        if b.w < last.length() {
            return last
        }
    }
    let chunk = get_data_buffer_chunk(want)
    b.chunks = b.chunks.appending(chunk)
    b.w = 0
    return chunk
}
