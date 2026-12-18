// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module http2

import errors
import io
import sync

// pipe is a goroutine-safe io.Reader/io.Writer pair. It's like
// io.Pipe except there are no PipeReader/PipeWriter halves, and the
// underlying buffer is an interface. (io.Pipe is always unbuffered)
struct Pipe {
    mu: sync::Mutex,
    c: sync::Cond,
    b: PipeBuffer,
    unread: integer,
    err_field: Error,
    break_err: Error,
    donec: Channel<struct {}>,
    read_fn: () -> unit,
}

interface PipeBuffer extends io::Writer, io::Reader {
    function len() -> integer
}

// setBuffer initializes the pipe buffer.
// It has no effect if the pipe is already closed.
function (mutable p: &Pipe).set_buffer(b: PipeBuffer) {
    p.mu.lock()
    defer p.mu.unlock()
    if (p.err_field != nil) or (p.break_err != nil) {
        return
    }
    p.b = b
}

export function (p: &Pipe).len() -> integer {
    p.mu.lock()
    defer p.mu.unlock()
    if p.b == nil {
        return p.unread
    }
    return p.b.len()
}

// Read waits until data is available and copies bytes
// from the buffer into p.
export function (mutable p: &Pipe).read(d: [byte]) -> (integer, Error) {
    p.mu.lock()
    defer p.mu.unlock()
    if p.c.l == nil {
        p.c.l = &p.mu
    }
    loop {
        if p.break_err != nil {
            return (0, p.break_err)
        }
        if (p.b != nil) and (p.b.len() > 0) {
            return p.b.read(d)
        }
        if p.err_field != nil {
            if p.read_fn != nil {
                p.read_fn()
                p.read_fn = nil
            }
            p.b = nil
            return (0, p.err_field)
        }
        p.c.wait()
    }
}

let err_closed_pipe_write = errors::new("write on closed buffer")
let err_uninitialized_pipe_write = errors::new("write on uninitialized buffer")

// Write copies bytes from p into the buffer and wakes a reader.
// It is an error to write more data than the buffer can hold.
export function (mutable p: &Pipe).write(d: [byte]) -> (integer, Error) {
    p.mu.lock()
    defer p.mu.unlock()
    if p.c.l == nil {
        p.c.l = &p.mu
    }
    defer p.c.signal()
    if (p.err_field != nil) or (p.break_err != nil) {
        return (0, err_closed_pipe_write)
    }
    if p.b == nil {
        return (0, err_uninitialized_pipe_write)
    }
    return p.b.write(d)
}

// CloseWithError causes the next Read (waking up a current blocked
// Read if needed) to return the provided err after all data has been
// read.
//
// The error must be non-nil.
export function (p: &Pipe).close_with_error(err: Error) {
    p.close_with_error_1(&p.err_field, err, nil)
}

// BreakWithError causes the next Read (waking up a current blocked
// Read if needed) to return the provided err immediately, without
// waiting for unread data.
export function (p: &Pipe).break_with_error(err: Error) {
    p.close_with_error_1(&p.break_err, err, nil)
}

// closeWithErrorAndCode is like CloseWithError but also sets some code to run
// in the caller's goroutine before returning the error.
function (p: &Pipe).close_with_error_and_code(err: Error, fn: () -> unit) {
    p.close_with_error_1(&p.err_field, err, fn)
}

function (mutable p: &Pipe).close_with_error_1(dst: &Error, err: Error, fn: () -> unit) {
    if err == nil {
        panic("err must be non-nil")
    }
    p.mu.lock()
    defer p.mu.unlock()
    if p.c.l == nil {
        p.c.l = &p.mu
    }
    defer p.c.signal()
    if *dst != nil {
        return
    }
    p.read_fn = fn
    if dst == &p.break_err {
        if p.b != nil {
            p.unread += p.b.len()
        }
        p.b = nil
    }
    *dst = err
    p.close_done_locked()
}

// requires p.mu be held.
function (p: &Pipe).close_done_locked() {
    if p.donec == nil {
        return
    }
    wait race {
        p.donec.receive() => {
        }
        _ => {
            close(p.donec)
        }
    }
}

// Err returns the error (if any) first set by BreakWithError or CloseWithError.
export function (p: &Pipe).err() -> Error {
    p.mu.lock()
    defer p.mu.unlock()
    if p.break_err != nil {
        return p.break_err
    }
    return p.err_field
}

// Done returns a channel which is closed if and when this pipe is closed
// with CloseWithError.
export function (mutable p: &Pipe).done() -> Channel<struct {}> {
    p.mu.lock()
    defer p.mu.unlock()
    if p.donec == nil {
        p.donec = Channel<struct {}>::new()
        if (p.err_field != nil) or (p.break_err != nil) {
            p.close_done_locked()
        }
    }
    return p.donec
}
