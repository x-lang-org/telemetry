/*
 *
 * Copyright 2026 gRPC authors.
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

// Package readyreader provides utilities to perform non-memory-pinning reads.

module readyreader

import io
import net
import syscall
import "google.golang.org/grpc/mem"

// Reader is an optional interface that can be implemented by [net.Conn]
// implementations to enable gRPC to perform non-memory-pinning reads.
export interface Reader {
    function read_on_ready(buf_size: integer, pool: mem::BufferPool) -> (&[byte], integer, Error)
}

// nonBlockingReader is optimized for non-memory-pinning reads using the RawConn
// interface.
struct NonBlockingReader {
    raw: syscall::RawConn,
    state: ReadState,
    do_read: (fd: uintptr) -> boolean,
}

struct ReadState {
    buf_size: integer,
    pool: mem::BufferPool,
    read_error: Error,
    bytes_read: integer,
    buf: &[byte],
}

// NewNonBlocking returns a ReadyReader if the passed reader supports
// non-memory-pinning reads, else nil.
export function new_non_blocking(r: io::Reader) -> Reader {
    {
        let (mutable rr, ok) = try_as<Reader>(r)
        if ok {
            return rr
        }
    }
    if not is_raw_conn_supported() {
        return nil
    }
    when r is {
        &net::TCPConn | &net::UDPConn | &net::UnixConn | &net::IPConn => {
        }
        _ => {
            return nil
        }
    }
    let (sys_conn, ok_1) = try_as<syscall::Conn>(r)
    if not ok_1 {
        return nil
    }
    let (raw, err) = sys_conn.syscall_conn()
    if err != nil {
        return nil
    }
    let mutable rr_1 = &NonBlockingReader { raw: raw }
    rr_1.do_read = function(fd: uintptr) -> boolean {
        let mutable s = &rr_1.state
        s.buf = s.pool.get(s.buf_size)
        (s.bytes_read, s.read_error) = sys_read(fd, *s.buf)
        if s.read_error != nil {
            s.pool.put(s.buf)
            s.buf = nil
        }
        return not would_block(s.read_error)
    }
    return rr_1
}

export function (mutable c: &NonBlockingReader).read_on_ready(buf_size: integer, pool: mem::BufferPool) -> (&[byte], integer, Error) {
    c.state = ReadState { pool: pool, buf_size: buf_size }
    let err = c.raw.read(c.do_read)
    let buf = c.state.buf
    let n = c.state.bytes_read
    let read_err = c.state.read_error
    c.state = ReadState {}
    if err != nil {
        if buf != nil {
            pool.put(buf)
        }
        return (nil, 0, err)
    }
    if read_err != nil {
        return (nil, 0, read_err)
    }
    if n == 0 {
        pool.put(buf)
        return (nil, 0, io::eof)
    }
    return (buf, n, nil)
}

struct BlockingReader {
    reader: io::Reader,
}

export function (c: &BlockingReader).read_on_ready(buf_size: integer, pool: mem::BufferPool) -> (&[byte], integer, Error) {
    let buf = pool.get(buf_size)
    let (n, err) = c.reader.read(*buf)
    if err != nil {
        pool.put(buf)
        return (nil, 0, err)
    }
    return (buf, n, nil)
}

// New detects if [syscall.RawConn] is available for non-memory-pinning reads.
// If [syscall.RawConn] is unavailable, it falls back to using the simpler
// [io.Reader] interface for reads.
export function new(r: io::Reader) -> Reader {
    {
        let r_1 = new_non_blocking(r)
        if r_1 != nil {
            return r_1
        }
    }
    return &BlockingReader { reader: r }
}

// bufReadyReader implements buffering for a ReadyReader object.
// A new bufReadyReader is created by calling [NewBuffered].
struct BufReadyReader {
    buf: &[byte],
    pool: mem::BufferPool,
    buf_size: integer,
    rd: Reader,
    r: integer,
    w: integer,
    err: Error,
    const_pool: ConstBufferPool,
}

// NewBuffered returns a new [io.Reader] with a buffer of the specified size
// which is allocated from the provided pool.
export function new_buffered(rd: Reader, size: integer, pool: mem::BufferPool) -> io::Reader {
    return &BufReadyReader { rd: rd, pool: pool, buf_size: size }
}

function (mutable b: &BufReadyReader).read_err() -> Error {
    let err = b.err
    b.err = nil
    return err
}

function (b: &BufReadyReader).buffered() -> integer {
    return b.w - b.r
}

// Read reads data into p. It returns the number of bytes read into p. The
// bytes are taken from at most one Read on the underlying [ReadyReader],
// hence n may be less than len(p). If the underlying [ReadyReader] can return
// a non-zero count with io.EOF, then this Read method can do so as well; see
// the [io.Reader] docs.
export function (mutable b: &BufReadyReader).read(p: [byte]) -> (integer, Error) {
    let mutable n: integer = 0
    _ = n
    n = p.length()
    if n == 0 {
        if b.buffered() > 0 {
            return (0, nil)
        }
        return (0, b.read_err())
    }
    if b.r == b.w {
        if b.err != nil {
            return (0, b.read_err())
        }
        if p.length() >= b.buf_size {
            b.const_pool.buffer = p
            (_, n, b.err) = b.rd.read_on_ready(p.length(), &b.const_pool)
            return (n, b.read_err())
        }
        b.r = 0
        b.w = 0
        (b.buf, n, b.err) = b.rd.read_on_ready(b.buf_size, b.pool)
        if n == 0 {
            if b.buf != nil {
                b.pool.put(b.buf)
                b.buf = nil
            }
            return (0, b.read_err())
        }
        b.w += n
    }
    let buf = *b.buf
    n = p.copy_from(buf[b.r..<b.w])
    b.r += n
    if b.r == b.w {
        b.pool.put(b.buf)
        b.buf = nil
    }
    return (n, nil)
}

struct ConstBufferPool {
    buffer: [byte],
}

export function (p: &ConstBufferPool).get(_: integer) -> &[byte] {
    return &p.buffer
}

export function (p: &ConstBufferPool).put(_: &[byte]) {
}
