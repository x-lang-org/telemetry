/*
 *
 * Copyright 2024 gRPC authors.
 *
 * Licensed under the Apache License, Version 2.0 (the "License");
 * you may not use this file except in compliance with the License.
 * You may obtain a copy of the License at
 *
 *     http://www.apache.org/licenses/LICENSE-2.0
 *
 * Unless required by applicable law or agreed to in writing, software
 * distributed under the License is distributed on an "AS IS" BASIS,
 * WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
 * See the License for the specific language governing permissions and
 * limitations under the License.
 *
 */

// Package mem provides utilities that facilitate memory reuse in byte slices
// that are used as buffers.
//
// # Experimental
//
// Notice: All APIs in this package are EXPERIMENTAL and may be changed or
// removed in a later release.

module mem

import fmt
import sync
import sync.atomic
import "google.golang.org/grpc/internal/mem"

// A Buffer represents a reference counted piece of data (in bytes) that can be
// acquired by a call to NewBuffer() or Copy(). A reference to a Buffer may be
// released by calling Free(), which invokes the free function given at creation
// only after all references are released.
//
// Note that a Buffer is not safe for concurrent access and instead each
// goroutine should use its own reference to the data, which can be acquired via
// a call to Ref().
//
// Attempts to access the underlying data after releasing the reference to the
// Buffer will panic.
export interface Buffer {
    function read_only_data() -> [byte]
    function ref()
    function free()
    function len() -> integer
    function slice(start: integer, end: integer) -> Buffer
    private function split(n: integer) -> (Buffer, Buffer)
    private function read_1(buf: [byte]) -> (integer, Buffer)
}

let buffer_object_pool = sync::Pool { new: function() -> any {
    return &Buffer_1 {}
} }

// IsBelowBufferPoolingThreshold returns true if the given size is less than or
// equal to the threshold for buffer pooling. This is used to determine whether
// to pool buffers or allocate them directly.
export function is_below_buffer_pooling_threshold(size: integer) -> boolean {
    return size <= mem::buffer_pooling_threshold
}

struct Buffer_1 {
    refs: atomic::Int32,
    data: [byte],
    root_buf: &Buffer_1,
    orig_data: &[byte],
    pool: BufferPool,
}

function new_buffer_1() -> &Buffer_1 {
    return assert_as<&Buffer_1>(buffer_object_pool.get())
}

// NewBuffer creates a new Buffer from the given data, initializing the reference
// counter to 1. The data will then be returned to the given pool when all
// references to the returned Buffer are released. As a special case to avoid
// additional allocations, if the given buffer pool is nil, the returned buffer
// will be a "no-op" Buffer where invoking Buffer.Free() does nothing and the
// underlying data is never freed.
//
// Note that the backing array of the given data is not copied.
export function new_buffer(data: &[byte], pool: BufferPool) -> Buffer {
    if (pool == nil) or is_below_buffer_pooling_threshold((*data).capacity()) {
        return ((*data) as (SliceBuffer))
    }
    let mutable b = new_buffer_1()
    b.orig_data = data
    b.data = *data
    b.pool = pool
    b.root_buf = b
    b.refs.store(1)
    return b
}

// Copy creates a new Buffer from the given data, initializing the reference
// counter to 1.
//
// It acquires a []byte from the given pool and copies over the backing array
// of the given data. The []byte acquired from the pool is returned to the
// pool when all references to the returned Buffer are released.
export function copy(data: [byte], pool: BufferPool) -> Buffer {
    if is_below_buffer_pooling_threshold(data.length()) {
        let buf = make(SliceBuffer, data.length())
        buf.copy_from(data)
        return buf
    }
    let buf_1 = pool.get(data.length())
    (*buf_1).copy_from(data)
    return new_buffer(buf_1, pool)
}

export function (b: &Buffer_1).read_only_data() -> [byte] {
    if b.root_buf == nil {
        panic("Cannot read freed buffer")
    }
    return b.data
}

export function (b: &Buffer_1).ref() {
    if b.refs.add(1) <= 1 {
        panic("Cannot ref freed buffer")
    }
}

export function (mutable b: &Buffer_1).free() {
    let refs = b.refs.add(-1)
    if refs < 0 {
        panic("Cannot free freed buffer")
    }
    if refs > 0 {
        return
    }
    b.data = nil
    if b.root_buf == b {
        if b.pool != nil {
            b.pool.put(b.orig_data)
            b.pool = nil
        }
        b.orig_data = nil
    } else {
        b.root_buf.free()
    }
    b.root_buf = nil
    buffer_object_pool.put(b)
}

export function (b: &Buffer_1).len() -> integer {
    return b.read_only_data().length()
}

export function (b: &Buffer_1).slice(start: integer, end: integer) -> Buffer {
    if b.root_buf == nil {
        panic("Cannot slice freed buffer")
    }
    let data = b.data[start..<end]
    if data.length() == 0 {
        return EmptyBuffer {}
    }
    if data.length() == b.data.length() {
        b.ref()
        return b
    }
    b.root_buf.ref()
    let mutable s = new_buffer_1()
    s.data = data
    s.root_buf = b.root_buf
    s.refs.store(1)
    return s
}

function (mutable b: &Buffer_1).split(n: integer) -> (Buffer, Buffer) {
    if (b.root_buf == nil) or (b.root_buf.refs.add(1) <= 1) {
        panic("Cannot split freed buffer")
    }
    let mutable split = new_buffer_1()
    split.data = b.data[n..]
    split.root_buf = b.root_buf
    split.refs.store(1)
    b.data = b.data[..<n]
    return (b, split)
}

function (mutable b: &Buffer_1).read_1(buf: [byte]) -> (integer, Buffer) {
    if b.root_buf == nil {
        panic("Cannot read freed buffer")
    }
    let n = buf.copy_from(b.data)
    if n == b.data.length() {
        b.free()
        return (n, nil)
    }
    b.data = b.data[n..]
    return (n, b)
}

export function (b: &Buffer_1).string() -> string {
    return fmt::sprintf("mem.Buffer(%p, data: %p, length: %d)", b, b.read_only_data(), b.read_only_data().length())
}

// ReadUnsafe reads bytes from the given Buffer into the provided slice.
// It does not perform safety checks.
export function read_unsafe(dst: [byte], buf: Buffer) -> (integer, Buffer) {
    return buf.read_1(dst)
}

// SplitUnsafe modifies the receiver to point to the first n bytes while it
// returns a new reference to the remaining bytes. The returned Buffer
// functions just like a normal reference acquired using Ref().
export function split_unsafe(buf: Buffer, n: integer) -> (Buffer, Buffer) {
    return buf.split(n)
}

struct EmptyBuffer {
}

export function (e: EmptyBuffer).read_only_data() -> [byte] {
    return nil
}

export function (e: EmptyBuffer).ref() {
}

export function (e: EmptyBuffer).free() {
}

export function (e: EmptyBuffer).len() -> integer {
    return 0
}

export function (e: EmptyBuffer).slice(start: integer, end: integer) -> Buffer {
    if (start != 0) or (end != 0) {
        panic(fmt::sprintf("slice bounds out of range [%d:%d] with length 0", start, end))
    }
    return e
}

function (e: EmptyBuffer).split(_: integer) -> (Buffer, Buffer) {
    return (e, e)
}

function (e: EmptyBuffer).read_1(_: [byte]) -> (integer, Buffer) {
    return (0, e)
}

// SliceBuffer is a Buffer implementation that wraps a byte slice. It provides
// methods for reading, splitting, and managing the byte slice.
export type SliceBuffer = [byte]

// ReadOnlyData returns the byte slice.
export function (s: SliceBuffer).read_only_data() -> [byte] {
    return s
}

// Ref is a noop implementation of Ref.
export function (s: SliceBuffer).ref() {
}

// Free is a noop implementation of Free.
export function (s: SliceBuffer).free() {
}

// Len is a noop implementation of Len.
export function (s: SliceBuffer).len() -> integer {
    return s.length()
}

// Slice returns a new SliceBuffer that is a view into the receiver from [start:end).
export function (s: SliceBuffer).slice(start: integer, end: integer) -> Buffer {
    return s[start..<end]
}

function (s: SliceBuffer).split(n: integer) -> (Buffer, Buffer) {
    return (s[..<n], s[n..])
}

function (s: SliceBuffer).read_1(buf: [byte]) -> (integer, Buffer) {
    let n = buf.copy_from(s)
    if n == s.length() {
        return (n, nil)
    }
    return (n, s[n..])
}
