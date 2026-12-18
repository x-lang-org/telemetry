// Copyright 2021 Google LLC.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module gensupport

import errors
import io
import net
import strings
import time
import "github.com/googleapis/gax-go/v2"
import "google.golang.org/api/googleapi"

// Backoff is an interface around gax.Backoff's Pause method, allowing tests to provide their
// own implementation.
export interface Backoff {
    function pause() -> time::Duration
}

// These are declared as global variables so that tests can overwrite them.
// Default per-chunk deadline for resumable uploads.
let default_retry_deadline = 32 * time::SECOND
// Default backoff timer.
let backoff = function() -> Backoff {
    return &gax::Backoff { initial: 100 * time::MILLISECOND }
}
// syscallRetryable is a platform-specific hook, specified in retryable_linux.go
let mutable syscall_retryable: (Error) -> boolean = function(err: Error) -> boolean {
    return false
}

// statusTooManyRequests is returned by the storage API if the
// per-project limits have been temporarily exceeded. The request
// should be retried.
// https://cloud.google.com/storage/docs/json_api/v1/status-codes#standardcodes
const STATUS_TOO_MANY_REQUESTS = 429
// statusRequestTimeout is returned by the storage API if the
// upload connection was broken. The request should be retried.
const STATUS_REQUEST_TIMEOUT = 408

// shouldRetry indicates whether an error is retryable for the purposes of this
// package, unless a ShouldRetry func is specified by the RetryConfig instead.
// It follows guidance from
// https://cloud.google.com/storage/docs/exponential-backoff .
function should_retry(status: integer, err: Error) -> boolean {
    if (500 <= status) and (status <= 599) {
        return true
    }
    if (status == STATUS_TOO_MANY_REQUESTS) or (status == STATUS_REQUEST_TIMEOUT) {
        return true
    }
    if err == io::err_unexpected_eof {
        return true
    }
    if syscall_retryable(err) {
        return true
    }
    {
        let (err_1, ok) = try_as<interface { function temporary() -> boolean }>(err)
        if ok {
            if err_1.temporary() {
                return true
            }
        }
    }
    let op_err: &net::OpError = nil
    if errors::as(err, &op_err) {
        if strings::contains(op_err.error(), "use of closed network connection") {
            return true
        }
    }
    {
        let (err_2, ok_1) = try_as<interface { function unwrap() -> Error }>(err)
        if ok_1 {
            return should_retry(status, err_2.unwrap())
        }
    }
    return false
}

// RetryConfig allows configuration of backoff timing and retryable errors.
export struct RetryConfig {
    export backoff_field: &gax::Backoff `json:"Backoff" xml:"Backoff,xdefault"`,
    export should_retry: (err: Error) -> boolean `json:"ShouldRetry" xml:"ShouldRetry,xdefault"`,
}

// Get a new backoff object based on the configured values.
function (r: &RetryConfig).backoff() -> Backoff {
    if (r == nil) or (r.backoff_field == nil) {
        return backoff()
    }
    return &gax::Backoff { initial: r.backoff_field.initial, max: r.backoff_field.max, multiplier: r.backoff_field.multiplier }
}

// This is kind of hacky; it is necessary because ShouldRetry expects to
// handle HTTP errors via googleapi.Error, but the error has not yet been
// wrapped with a googleapi.Error at this layer, and the ErrorFunc type
// in the manual layer does not pass in a status explicitly as it does
// here. So, we must wrap error status codes in a googleapi.Error so that
// ShouldRetry can parse this correctly.
function (r: &RetryConfig).error_func() -> (status: integer, err: Error) -> boolean {
    if (r == nil) or (r.should_retry == nil) {
        return should_retry
    }
    return function(status: integer, err: Error) -> boolean {
        if status >= 400 {
            return r.should_retry(&googleapi::ErrorValue { code: status })
        }
        return r.should_retry(err)
    }
}
