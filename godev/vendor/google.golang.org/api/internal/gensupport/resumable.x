// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module gensupport

import context
import errors
import fmt
import io
import net.http
import strings
import sync
import time
import "github.com/google/uuid"
import "google.golang.org/api/internal"

// ResumableUpload is used by the generated APIs to provide resumable uploads.
// It is not used by developers directly.
export struct ResumableUpload {
    export client: &http::Client `json:"Client" xml:"Client,xdefault"`,
    export uri: string `json:"URI" xml:"URI,xdefault"`,
    export user_agent: string `json:"UserAgent" xml:"UserAgent,xdefault"`,
    export media: &MediaBuffer `json:"Media" xml:"Media,xdefault"`,
    export media_type: string `json:"MediaType" xml:"MediaType,xdefault"`,
    mu: sync::Mutex,
    progress_field: int64,
    export callback: (int64) -> unit `json:"Callback" xml:"Callback,xdefault"`,
    export retry: &RetryConfig `json:"Retry" xml:"Retry,xdefault"`,
    export chunk_retry_deadline: time::Duration `json:"ChunkRetryDeadline" xml:"ChunkRetryDeadline,xdefault"`,
    invocation_id: string,
    attempts: integer,
}

// Progress returns the number of bytes uploaded at this point.
export function (rx: &ResumableUpload).progress() -> int64 {
    rx.mu.lock()
    defer rx.mu.unlock()
    return rx.progress_field
}

// doUploadRequest performs a single HTTP request to upload data.
// off specifies the offset in rx.Media from which data is drawn.
// size is the number of bytes in data.
// final specifies whether data is the final chunk to be uploaded.
function (rx: &ResumableUpload).do_upload_request(ctx: context::Context, data: io::Reader, off: int64, size: int64, final: boolean) -> (&http::Response, Error) {
    let (mutable req, err) = http::new_request("POST", rx.uri, data)
    if err != nil {
        return (nil, err)
    }
    req.content_length = size
    let mutable content_range: string = ""
    if final {
        if size == 0 {
            content_range = fmt::sprintf("bytes */%v", off)
        } else {
            content_range = fmt::sprintf("bytes %v-%v/%v", off, (off + size) - 1, off + size)
        }
    } else {
        content_range = fmt::sprintf("bytes %v-%v/*", off, (off + size) - 1)
    }
    req.header.set("Content-Range", content_range)
    req.header.set("Content-Type", rx.media_type)
    req.header.set("User-Agent", rx.user_agent)
    let base_x_goog_header = "gl-go/" + go_version() + " gdcl/" + internal::VERSION
    let invocation_header = fmt::sprintf("gccl-invocation-id/%s gccl-attempt-count/%d", rx.invocation_id, rx.attempts)
    req.header.set("X-Goog-Api-Client", strings::join(([string]) { base_x_goog_header, invocation_header }, " "))
    req.header.set("X-Goog-Gcs-Idempotency-Token", rx.invocation_id)
    req.header.set("X-GUploader-No-308", "yes")
    return send_request(ctx, rx.client, req)
}

function status_resume_incomplete(resp: &http::Response) -> boolean {
    return (resp != nil) and (resp.header.get("X-Http-Status-Code-Override") == "308")
}

// reportProgress calls a user-supplied callback to report upload progress.
// If old==updated, the callback is not called.
function (mutable rx: &ResumableUpload).report_progress(old: int64, updated: int64) {
    if (updated - old) == 0 {
        return
    }
    rx.mu.lock()
    rx.progress_field = updated
    rx.mu.unlock()
    if rx.callback != nil {
        rx.callback(updated)
    }
}

// transferChunk performs a single HTTP request to upload a single chunk from rx.Media.
function (rx: &ResumableUpload).transfer_chunk(ctx: context::Context) -> (&http::Response, Error) {
    let (chunk, off, size, mutable err) = rx.media.chunk()
    let done = err == io::eof
    if not done and (err != nil) {
        return (nil, err)
    }
    let (res, _tmp) = rx.do_upload_request(ctx, chunk, off, (size as int64), done)
    err = _tmp
    if err != nil {
        return (res, err)
    }
    if res.status_code == 308 {
        return (nil, errors::new("unexpected 308 response status code"))
    }
    if res.status_code == http::STATUS_OK {
        rx.report_progress(off, off + (size as int64))
    }
    if status_resume_incomplete(res) {
        rx.media.next()
    }
    return (res, nil)
}

// Upload starts the process of a resumable upload with a cancellable context.
// It retries using the provided back off strategy until cancelled or the
// strategy indicates to stop retrying.
// It is called from the auto-generated API code and is not visible to the user.
// Before sending an HTTP request, Upload calls any registered hook functions,
// and calls the returned functions after the request returns (see send.go).
// rx is private to the auto-generated API code.
// Exactly one of resp or err will be nil.  If resp is non-nil, the caller must call resp.Body.Close.
export function (mutable rx: &ResumableUpload).upload(ctx: context::Context) -> (&http::Response, Error) {
    let mutable resp: &http::Response = nil
    _ = resp
    let mutable err: Error = nil
    _ = err
    let prepare_return = function(resp_1: &http::Response, err_1: Error) -> (&http::Response, Error) {
        if err_1 != nil {
            if (resp_1 != nil) and (resp_1.body != nil) {
                resp_1.body.close()
            }
            return (nil, err_1)
        }
        if resp_1 == nil {
            return (nil, fmt::errorf("upload request to %v not sent, choose larger value for ChunkRetryDealine", rx.uri))
        }
        return (resp_1, nil)
    }
    let error_func = rx.retry.error_func()
    let mutable retry_deadline: time::Duration = 0
    if rx.chunk_retry_deadline != 0 {
        retry_deadline = rx.chunk_retry_deadline
    } else {
        retry_deadline = default_retry_deadline
    }
    loop {
        let mutable pause: time::Duration = 0
        let bo = rx.retry.backoff()
        let quit_after_timer = time::new_timer(retry_deadline)
        rx.attempts = 1
        rx.invocation_id = uuid::new().string()
        loop {
            let pause_timer = time::new_timer(pause)
            wait race {
                ctx.done().receive() => {
                    quit_after_timer.stop()
                    pause_timer.stop()
                    if err == nil {
                        err = ctx.err()
                    }
                    return prepare_return(resp, err)
                }
                pause_timer.c.receive() => {
                }
                quit_after_timer.c.receive() => {
                    pause_timer.stop()
                    return prepare_return(resp, err)
                }
            }
            pause_timer.stop()
            wait race {
                ctx.done().receive() => {
                    quit_after_timer.stop()
                    if err == nil {
                        err = ctx.err()
                    }
                    return prepare_return(resp, err)
                }
                quit_after_timer.c.receive() => {
                    return prepare_return(resp, err)
                }
                _ => {
                }
            }
            (resp, err) = rx.transfer_chunk(ctx)
            let mutable status: integer = 0
            if resp != nil {
                status = resp.status_code
            }
            if not error_func(status, err) {
                quit_after_timer.stop()
                break
            }
            rx.attempts += 1
            pause = bo.pause()
            if (resp != nil) and (resp.body != nil) {
                resp.body.close()
            }
        }
        if status_resume_incomplete(resp) {
            resp.body.close()
            continue
        }
        return prepare_return(resp, err)
    }
}
