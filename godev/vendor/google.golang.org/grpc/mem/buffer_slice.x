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

module mem

import fmt
import io

// 32 KiB is what io.Copy uses.
const READ_ALL_BUF_SIZE = 32 * 1024

// BufferSlice offers a means to represent data that spans one or more Buffer
// instances. A BufferSlice is meant to be immutable after creation, and methods
// like Ref create and return copies of the slice. This is why all methods have
// value receivers rather than pointer receivers.
//
// Note that any of the methods that read the underlying buffers such as Ref,
// Len or CopyTo etc., will panic if any underlying buffers have already been
// freed. It is recommended to not directly interact with any of the underlying
// buffers directly, rather such interactions should be mediated through the
// various methods on this type.
//
// By convention, any APIs that return (mem.BufferSlice, error) should reduce
// the burden on the caller by never returning a mem.BufferSlice that needs to
// be freed if the error is non-nil, unless explicitly stated.
export type BufferSlice = [Buffer]

// Len returns the sum of the length of all the Buffers in this slice.
//
// # Warning
//
// Invoking the built-in len on a BufferSlice will return the number of buffers
// in the slice, and *not* the value returned by this function.
export function (s: BufferSlice).len() -> integer {
    let mutable length: integer = 0
    for b in s {
        length += b.len()
    }
    return length
}

// Ref invokes Ref on each buffer in the slice.
export function (s: BufferSlice).ref() {
    for b in s {
        b.ref()
    }
}

// Free invokes Buffer.Free() on each Buffer in the slice.
export function (s: BufferSlice).free() {
    for b in s {
        b.free()
    }
}

// CopyTo copies each of the underlying Buffer's data into the given buffer,
// returning the number of bytes copied. Has the same semantics as the copy
// builtin in that it will copy as many bytes as it can, stopping when either dst
// is full or s runs out of data, returning the minimum of s.Len() and len(dst).
export function (s: BufferSlice).copy_to(dst: [byte]) -> integer {
    let mutable off = 0
    for b in s {
        off += dst[off..].copy_from(b.read_only_data())
    }
    return off
}

// Materialize concatenates all the underlying Buffer's data into a single
// contiguous buffer using CopyTo.
export function (s: BufferSlice).materialize() -> [byte] {
    let l = s.len()
    if l == 0 {
        return nil
    }
    let out = ([byte])::with_length(l)
    s.copy_to(out)
    return out
}

// MaterializeToBuffer functions like Materialize except that it writes the data
// to a single Buffer pulled from the given BufferPool.
//
// As a special case, if the input BufferSlice only actually has one Buffer, this
// function simply increases the refcount before returning said Buffer. Freeing this
// buffer won't release it until the BufferSlice is itself released.
export function (s: BufferSlice).materialize_to_buffer(pool: BufferPool) -> Buffer {
    if s.length() == 1 {
        s[0].ref()
        return s[0]
    }
    let s_len = s.len()
    if s_len == 0 {
        return EmptyBuffer {}
    }
    let buf = pool.get(s_len)
    s.copy_to(*buf)
    return new_buffer(buf, pool)
}

// Reader returns a new Reader for the input slice after taking references to
// each underlying buffer.
export function (s: BufferSlice).reader() -> &Reader {
    s.ref()
    return &Reader { data: s, len: s.len() }
}

// Reader exposes a BufferSlice's data as an io.Reader, allowing it to interface
// with other systems.
//
// Buffers will be freed as they are read.
//
// A Reader can be constructed from a BufferSlice; alternatively the zero value
// of a Reader may be used after calling Reset on it.
export struct Reader {
    data: BufferSlice,
    len: integer,
    buffer_idx: integer,
}

// Remaining returns the number of unread bytes remaining in the slice.
export function (r: &Reader).remaining() -> integer {
    return r.len
}

// Reset frees the currently held buffer slice and starts reading from the
// provided slice. This allows reusing the reader object.
export function (mutable r: &Reader).reset(s: BufferSlice) {
    r.data.free()
    s.ref()
    r.data = s
    r.len = s.len()
    r.buffer_idx = 0
}

// Close frees the underlying BufferSlice and never returns an error. Subsequent
// calls to Read will return (0, io.EOF).
export function (mutable r: &Reader).close() -> Error {
    r.data.free()
    r.data = nil
    r.len = 0
    return nil
}

function (mutable r: &Reader).free_first_buffer_if_empty() -> boolean {
    if (r.data.length() == 0) or (r.buffer_idx != r.data[0].len()) {
        return false
    }
    r.data[0].free()
    r.data = r.data[1..]
    r.buffer_idx = 0
    return true
}

export function (mutable r: &Reader).read(mutable buf: [byte]) -> (integer, Error) {
    let mutable n: integer = 0
    _ = n
    if r.len == 0 {
        return (0, io::eof)
    }
    while (buf.length() != 0) and (r.len != 0) {
        let data = r.data[0].read_only_data()
        let copied = buf.copy_from(data[r.buffer_idx..])
        r.len -= copied
        r.buffer_idx += copied
        n += copied
        buf = buf[copied..]
        r.free_first_buffer_if_empty()
    }
    return (n, nil)
}

// ReadByte reads a single byte.
export function (mutable r: &Reader).read_byte() -> (byte, Error) {
    if r.len == 0 {
        return (0, io::eof)
    }
    while r.free_first_buffer_if_empty() {
    }
    let b = r.data[0].read_only_data()[r.buffer_idx]
    r.len -= 1
    r.buffer_idx += 1
    r.free_first_buffer_if_empty()
    return (b, nil)
}

let _: io::Writer = (nil as (&Writer))

struct Writer {
    buffers: &BufferSlice,
    pool: BufferPool,
}

export function (w: &Writer).write(p: [byte]) -> (integer, Error) {
    let b = copy(p, w.pool)
    *w.buffers = (*w.buffers).appending(b)
    return (b.len(), nil)
}

// NewWriter wraps the given BufferSlice and BufferPool to implement the
// io.Writer interface. Every call to Write copies the contents of the given
// buffer into a new Buffer pulled from the given pool and the Buffer is
// added to the given BufferSlice.
export function new_writer(buffers: &BufferSlice, pool: BufferPool) -> io::Writer {
    return &Writer { buffers: buffers, pool: pool }
}

// ReadAll reads from r until an error or EOF and returns the data it read.
// A successful call returns err == nil, not err == EOF. Because ReadAll is
// defined to read from src until EOF, it does not treat an EOF from Read
// as an error to be reported.
//
// Important: A failed call returns a non-nil error and may also return
// partially read buffers. It is the responsibility of the caller to free the
// BufferSlice returned, or its memory will not be reused.
export function read_all(r: io::Reader, pool: BufferPool) -> (BufferSlice, Error) {
    let mutable result: BufferSlice = nil
    {
        let (wt, ok) = try_as<io::WriterTo>(r)
        if ok {
            let w = new_writer(&result, pool)
            let (_, mutable err) = wt.write_to(w)
            return (result, err)
        }
    }
    label 'next_buffer:
    loop {
        let buf = pool.get(READ_ALL_BUF_SIZE)
        *buf = (*buf)[..<(*buf).capacity()]
        let mutable used_cap = 0
        loop {
            let (n, mutable err_1) = r.read((*buf)[used_cap..])
            used_cap += n
            if err_1 != nil {
                if used_cap == 0 {
                    pool.put(buf)
                } else {
                    *buf = (*buf)[..<used_cap]
                    result = result.appending(new_buffer(buf, pool))
                }
                if err_1 == io::eof {
                    err_1 = nil
                }
                return (result, err_1)
            }
            if (*buf).length() == used_cap {
                result = result.appending(new_buffer(buf, pool))
                continue 'next_buffer
            }
        }
    }
}

// Discard skips the next n bytes, returning the number of bytes discarded.
//
// It frees buffers as they are fully consumed.
//
// If Discard skips fewer than n bytes, it also returns an error.
export function (mutable r: &Reader).discard(mutable n: integer) -> (integer, Error) {
    let mutable discarded: integer = 0
    _ = discarded
    let total = n
    while (n > 0) and (r.len > 0) {
        let cur_data = r.data[0].read_only_data()
        let cur_size = min(n, cur_data.length() - r.buffer_idx)
        n -= cur_size
        r.len -= cur_size
        r.buffer_idx += cur_size
        if r.buffer_idx >= cur_data.length() {
            r.data[0].free()
            r.data = r.data[1..]
            r.buffer_idx = 0
        }
    }
    discarded = total - n
    if n > 0 {
        return (discarded, fmt::errorf("insufficient bytes in reader"))
    }
    return (discarded, nil)
}

// Peek returns the next n bytes without advancing the reader.
//
// Peek appends results to the provided res slice and returns the updated slice.
// This pattern allows re-using the storage of res if it has sufficient
// capacity.
//
// The returned subslices are views into the underlying buffers and are only
// valid until the reader is advanced past the corresponding buffer.
//
// If Peek returns fewer than n bytes, it also returns an error.
export function (r: &Reader).peek(mutable n: integer, mutable res: [[byte]]) -> ([[byte]], Error) {
    {
        let mutable i = 0
        while (n > 0) and (i < r.data.length()) {
            let cur_data = r.data[i].read_only_data()
            let mutable start = 0
            if i == 0 {
                start = r.buffer_idx
            }
            let cur_size = min(n, cur_data.length() - start)
            if cur_size == 0 {
                i += 1
                continue
            }
            res = res.appending(cur_data[start..<start + cur_size])
            n -= cur_size
            i += 1
        }
    }
    if n > 0 {
        return (nil, fmt::errorf("insufficient bytes in reader"))
    }
    return (res, nil)
}
