// Copyright 2014 Google LLC
//
// Licensed under the Apache License, Version 2.0 (the "License");
// you may not use this file except in compliance with the License.
// You may obtain a copy of the License at
//
//      http://www.apache.org/licenses/LICENSE-2.0
//
// Unless required by applicable law or agreed to in writing, software
// distributed under the License is distributed on an "AS IS" BASIS,
// WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
// See the License for the specific language governing permissions and
// limitations under the License.

module storage

import context
import errors
import fmt
import io
import sync
import time
import unicode.utf8

// A Writer writes a Cloud Storage object.
export struct Writer {
    export ObjectAttrs,
    export send_crc32_c: boolean `json:"SendCRC32C" xml:"SendCRC32C,xdefault"`,
    export chunk_size: integer `json:"ChunkSize" xml:"ChunkSize,xdefault"`,
    export chunk_retry_deadline: time::Duration `json:"ChunkRetryDeadline" xml:"ChunkRetryDeadline,xdefault"`,
    export progress_func: (int64) -> unit `json:"ProgressFunc" xml:"ProgressFunc,xdefault"`,
    ctx: context::Context,
    o: &ObjectHandle,
    opened: boolean,
    pw: &io::PipeWriter,
    donec: Channel<struct {}>,
    obj: &ObjectAttrs,
    mu: sync::Mutex,
    err: Error,
}

// Write appends to w. It implements the io.Writer interface.
//
// Since writes happen asynchronously, Write may return a nil
// error even though the write failed (or will fail). Always
// use the error returned from Writer.Close to determine if
// the upload was successful.
//
// Writes will be retried on transient errors from the server, unless
// Writer.ChunkSize has been set to zero.
export function (w: &Writer).write(p: [byte]) -> (integer, Error) {
    let mutable n: integer = 0
    _ = n
    let mutable err: Error = nil
    _ = err
    w.mu.lock()
    let werr = w.err
    w.mu.unlock()
    if werr != nil {
        return (0, werr)
    }
    if not w.opened {
        {
            let mutable err_1 = w.open_writer_1()
            if err_1 != nil {
                return (0, err_1)
            }
        }
    }
    (n, err) = w.pw.write(p)
    if err != nil {
        w.mu.lock()
        let werr_1 = w.err
        w.mu.unlock()
        if errors::is(werr_1, context::canceled) or errors::is(werr_1, context::deadline_exceeded) {
            return (n, werr_1)
        }
    }
    return (n, err)
}

// Close completes the write operation and flushes any buffered data.
// If Close doesn't return an error, metadata about the written object
// can be retrieved by calling Attrs.
export function (w: &Writer).close() -> Error {
    if not w.opened {
        {
            let err = w.open_writer_1()
            if err != nil {
                return err
            }
        }
    }
    {
        let err_1 = w.pw.close()
        if err_1 != nil {
            return err_1
        }
    }
    w.donec.receive()
    w.mu.lock()
    defer w.mu.unlock()
    return w.err
}

function (mutable w: &Writer).open_writer_1() -> Error {
    let mutable err: Error = nil
    _ = err
    {
        let mutable err_1 = w.validate_write_attrs()
        if err_1 != nil {
            return err_1
        }
    }
    if w.o.gen != DEFAULT_GEN {
        return fmt::errorf("storage: generation not supported on Writer, got %v", w.o.gen)
    }
    let is_idempotent = (w.o.conds != nil) and ((w.o.conds.generation_match >= 0) or (w.o.conds.does_not_exist == true))
    let opts = make_storage_opts(is_idempotent, w.o.retry, w.o.user_project)
    let params = &OpenWriterParams { ctx: w.ctx, chunk_size: w.chunk_size, chunk_retry_deadline: w.chunk_retry_deadline, bucket: w.o.bucket, attrs: &w.ObjectAttrs, conds: w.o.conds, encryption_key: w.o.encryption_key, send_crc32_c: w.send_crc32_c, donec: w.donec, set_error: w.error, progress: w.progress, set_obj: function(o: &ObjectAttrs) {
        w.obj = o
    } }
    {
        let mutable err_2 = w.ctx.err()
        if err_2 != nil {
            return err_2
        }
    }
    (w.pw, err) = w.o.c.tc.open_writer(params, opts...)
    if err != nil {
        return err
    }
    w.opened = true
    concurrently { w.monitor_cancel() }
    return nil
}

// monitorCancel is intended to be used as a background goroutine. It monitors the
// context, and when it observes that the context has been canceled, it manually
// closes things that do not take a context.
function (mutable w: &Writer).monitor_cancel() {
    wait race {
        w.ctx.done().receive() => {
            w.mu.lock()
            let werr = w.ctx.err()
            w.err = werr
            w.mu.unlock()
            w.close_with_error(werr)
        }
        w.donec.receive() => {
        }
    }
}

// CloseWithError aborts the write operation with the provided error.
// CloseWithError always returns nil.
//
// Deprecated: cancel the context passed to NewWriter instead.
export function (w: &Writer).close_with_error(err: Error) -> Error {
    if not w.opened {
        return nil
    }
    return w.pw.close_with_error(err)
}

// Attrs returns metadata about a successfully-written object.
// It's only valid to call it after Close returns nil.
export function (w: &Writer).attrs() -> &ObjectAttrs {
    return w.obj
}

function (w: &Writer).validate_write_attrs() -> Error {
    let attrs = w.ObjectAttrs
    if attrs.name != w.o.object {
        return fmt::errorf("storage: Writer.Name %q does not match object name %q", attrs.name, w.o.object)
    }
    if not utf8::valid_string(attrs.name) {
        return fmt::errorf("storage: object name %q is not valid UTF-8", attrs.name)
    }
    if (attrs.kms_key_name != "") and (w.o.encryption_key != nil) {
        return errors::new("storage: cannot use KMSKeyName with a customer-supplied encryption key")
    }
    if w.chunk_size < 0 {
        return errors::new("storage: Writer.ChunkSize must be non-negative")
    }
    return nil
}

// progress is a convenience wrapper that reports write progress to the Writer
// ProgressFunc if it is set and progress is non-zero.
function (w: &Writer).progress(p: int64) {
    if (w.progress_func != nil) and (p != 0) {
        w.progress_func(p)
    }
}

// error acquires the Writer's lock, sets the Writer's err to the given error,
// then relinquishes the lock.
function (mutable w: &Writer).error(err: Error) {
    w.mu.lock()
    w.err = err
    w.mu.unlock()
}
