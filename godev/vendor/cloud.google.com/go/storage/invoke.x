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
import net
import net.http
import net.url
import strings
import "cloud.google.com/go/internal"
import "cloud.google.com/go/internal/version"
import "cloud.google.com/go/storage/internal" as sinternal
import "github.com/google/uuid"
import "github.com/googleapis/gax-go/v2" as gax
import "google.golang.org/api/googleapi"
import "google.golang.org/grpc/codes"
import "google.golang.org/grpc/status"

let default_retry: &RetryConfig = &RetryConfig {}

let x_goog_default_header = fmt::sprintf("gl-go/%s gccl/%s", version::go(), sinternal::VERSION)

// run determines whether a retry is necessary based on the config and
// idempotency information. It then calls the function with or without retries
// as appropriate, using the configured settings.
function run(ctx: context::Context, call: () -> Error, mutable retry: &RetryConfig, is_idempotent: boolean, set_header: (string, integer) -> unit) -> Error {
    let mutable attempts = 1
    let invocation_id = uuid::new().string()
    if retry == nil {
        retry = default_retry
    }
    if ((retry.policy == RETRY_IDEMPOTENT) and not is_idempotent) or (retry.policy == RETRY_NEVER) {
        set_header(invocation_id, attempts)
        return call()
    }
    let mutable bo = gax::Backoff {}
    if retry.backoff != nil {
        bo.multiplier = retry.backoff.multiplier
        bo.initial = retry.backoff.initial
        bo.max = retry.backoff.max
    }
    let mutable error_func: (err: Error) -> boolean = should_retry
    if retry.should_retry != nil {
        error_func = retry.should_retry
    }
    return internal::retry(ctx, bo, function() -> (boolean, Error) {
        let mutable err: Error = nil
        _ = err
        set_header(invocation_id, attempts)
        err = call()
        attempts += 1
        return (not error_func(err), err)
    })
}

function set_retry_header_http(req: interface { function header() -> http::Header }) -> (string, integer) -> unit {
    return function(invocation_id: string, attempts: integer) {
        if req == nil {
            return
        }
        let header = req.header()
        let invocation_header = fmt::sprintf("gccl-invocation-id/%v gccl-attempt-count/%v", invocation_id, attempts)
        let x_goog_header = strings::join(([string]) { invocation_header, x_goog_default_header }, " ")
        header.set("x-goog-api-client", x_goog_header)
    }
}

// TODO: Implement method setting header via context for gRPC
function set_retry_header_grpc(_: context::Context) -> (string, integer) -> unit {
    return function(_: string, _: integer) {
        return
    }
}

// ShouldRetry returns true if an error is retryable, based on best practice
// guidance from GCS. See
// https://cloud.google.com/storage/docs/retry-strategy#go for more information
// on what errors are considered retryable.
//
// If you would like to customize retryable errors, use the WithErrorFunc to
// supply a RetryOption to your library calls. For example, to retry additional
// errors, you can write a custom func that wraps ShouldRetry and also specifies
// additional errors that should return true.
export function should_retry(err: Error) -> boolean {
    if err == nil {
        return false
    }
    if errors::is(err, io::err_unexpected_eof) {
        return true
    }
    when err is {
        &net::OpError as e => {
            if strings::contains(e.error(), "use of closed network connection") {
                return true
            }
        }
        &googleapi::ErrorValue as e => {
            return (e.code == 408) or (e.code == 429) or ((e.code >= 500) and (e.code < 600))
        }
        &url::ErrorValue as e => {
            let retriable = ([string]) { "connection refused", "connection reset" }
            for s in retriable {
                if strings::contains(e.error(), s) {
                    return true
                }
            }
        }
        interface { function temporary() -> boolean } as e => {
            if e.temporary() {
                return true
            }
        }
    }
    {
        let (st, ok) = status::from_error(err)
        if ok and (st.code() == codes::UNAVAILABLE) {
            return true
        }
    }
    {
        let (e_1, ok_1) = try_as<interface { function unwrap() -> Error }>(err)
        if ok_1 {
            return should_retry(e_1.unwrap())
        }
    }
    return false
}
