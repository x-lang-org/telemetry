// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module httpcommon

import compress.flate
import compress.gzip
import errors
import io
import io.fs
import sync

let err_concurrent_read = errors::new("http: concurrent read on response body")

// incomparable is a zero-width, non-comparable type. Adding it to a struct
// makes that struct also non-comparable, and generally doesn't add
// any size (as long as it's first).
type Incomparable = [() -> unit; 0]

// GzipReader wraps a response body so it can lazily
// get gzip.Reader from the pool on the first call to Read.
// After Close is called it puts gzip.Reader to the pool immediately
// if there is no Read in progress or later when Read completes.
export struct GzipReader {
    _: Incomparable,
    export body: io::ReadCloser `json:"Body" xml:"Body,xdefault"`,
    mu: sync::Mutex,
    zr: &gzip::Reader,
    zerr: Error,
}

struct EofReader {
}

export function (self_recv: EofReader).read(_: [byte]) -> (integer, Error) {
    return (0, io::eof)
}

export function (self_recv: EofReader).read_byte() -> (byte, Error) {
    return (0, io::eof)
}

let gzip_pool = sync::Pool { new: function() -> any {
    return &gzip::Reader {}
} }

// gzipPoolGet gets a gzip.Reader from the pool and resets it to read from r.
function gzip_pool_get(r: io::Reader) -> (&gzip::Reader, Error) {
    let zr = assert_as<&gzip::Reader>(gzip_pool.get())
    {
        let err = zr.reset(r)
        if err != nil {
            gzip_pool_put(zr)
            return (nil, err)
        }
    }
    return (zr, nil)
}

// gzipPoolPut puts a gzip.Reader back into the pool.
function gzip_pool_put(zr: &gzip::Reader) {
    let r: flate::Reader = EofReader {}
    zr.reset(r)
    gzip_pool.put(zr)
}

// acquire returns a gzip.Reader for reading response body.
// The reader must be released after use.
function (mutable gz: &GzipReader).acquire() -> (&gzip::Reader, Error) {
    gz.mu.lock()
    defer gz.mu.unlock()
    if gz.zerr != nil {
        return (nil, gz.zerr)
    }
    if gz.zr == nil {
        gz.zerr = err_concurrent_read
        gz.mu.unlock()
        let (zr, err) = gzip_pool_get(gz.body)
        gz.mu.lock()
        if gz.zerr != err_concurrent_read {
            if zr != nil {
                gzip_pool_put(zr)
            }
            return (nil, gz.zerr)
        }
        (gz.zr, gz.zerr) = (zr, err)
        if gz.zerr != nil {
            return (nil, gz.zerr)
        }
    }
    let ret = gz.zr
    (gz.zr, gz.zerr) = (nil, err_concurrent_read)
    return (ret, nil)
}

// release returns the gzip.Reader to the pool if Close was called during Read.
function (mutable gz: &GzipReader).release(zr: &gzip::Reader) {
    gz.mu.lock()
    defer gz.mu.unlock()
    if gz.zerr == err_concurrent_read {
        (gz.zr, gz.zerr) = (zr, nil)
    } else {
        gzip_pool_put(zr)
    }
}

// close returns the gzip.Reader to the pool immediately or
// signals release to do so after Read completes.
function (mutable gz: &GzipReader).close_1() {
    gz.mu.lock()
    defer gz.mu.unlock()
    if (gz.zerr == nil) and (gz.zr != nil) {
        gzip_pool_put(gz.zr)
        gz.zr = nil
    }
    gz.zerr = fs::err_closed
}

export function (gz: &GzipReader).read(p: [byte]) -> (integer, Error) {
    let mutable n: integer = 0
    let mutable err: Error = nil
    function() {
        let (zr, _tmp) = gz.acquire()
        err = _tmp
        if err != nil {
            (n, err) = (0, err)
            return
        }
        defer gz.release(zr)
        (n, err) = zr.read(p)
        return
    }()
    return (n, err)
}

export function (gz: &GzipReader).close() -> Error {
    gz.close_1()
    return gz.body.close()
}
