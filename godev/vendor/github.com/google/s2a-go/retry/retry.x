/*
 *
 * Copyright 2023 Google LLC
 *
 * Licensed under the Apache License, Version 2.0 (the "License");
 * you may not use this file except in compliance with the License.
 * You may obtain a copy of the License at
 *
 *     https://www.apache.org/licenses/LICENSE-2.0
 *
 * Unless required by applicable law or agreed to in writing, software
 * distributed under the License is distributed on an "AS IS" BASIS,
 * WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
 * See the License for the specific language governing permissions and
 * limitations under the License.
 *
 */

// Package retry provides a retry helper for talking to S2A gRPC server.
// The implementation is modeled after
// https://github.com/googleapis/google-cloud-go/blob/main/compute/metadata/retry.go

module retry

import context
import math.rand
import time
import "google.golang.org/grpc/grpclog"

const MAX_RETRY_ATTEMPTS = 5
const MAX_RETRY_FOR_LOOPS = 10

struct DefaultBackoff {
    max: time::Duration,
    mul: float,
    cur: time::Duration,
}

// Pause returns a duration, which is used as the backoff wait time
// before the next retry.
export function (mutable b: &DefaultBackoff).pause() -> time::Duration {
    let d = ((1 + rand::int63n((b.cur as int64))) as time::Duration)
    b.cur = (((b.cur as float) * b.mul) as time::Duration)
    if b.cur > b.max {
        b.cur = b.max
    }
    return d
}

// Sleep will wait for the specified duration or return on context
// expiration.
export function sleep(ctx: context::Context, d: time::Duration) -> Error {
    let t = time::new_timer(d)
    wait race {
        ctx.done().receive() => {
            t.stop()
            return ctx.err()
        }
        t.c.receive() => {
            return nil
        }
    }
}

// NewRetryer creates an instance of S2ARetryer using the defaultBackoff
// implementation.
export let new_retryer = function() -> &S2ARetryer {
    return &S2ARetryer { bo: &DefaultBackoff { cur: 100 * time::MILLISECOND, max: 30 * time::SECOND, mul: 2 } }
}

interface Backoff {
    function pause() -> time::Duration
}

// S2ARetryer implements a retry helper for talking to S2A gRPC server.
export struct S2ARetryer {
    bo: Backoff,
    attempts_field: integer,
}

// Attempts return the number of retries attempted.
export function (r: &S2ARetryer).attempts() -> integer {
    return r.attempts_field
}

// Retry returns a boolean indicating whether retry should be performed
// and the backoff duration.
export function (mutable r: &S2ARetryer).retry(err: Error) -> (time::Duration, boolean) {
    if err == nil {
        return (0, false)
    }
    if r.attempts_field >= MAX_RETRY_ATTEMPTS {
        return (0, false)
    }
    r.attempts_field += 1
    return (r.bo.pause(), true)
}

// Run uses S2ARetryer to execute the function passed in, until success or reaching
// max number of retry attempts.
export function run(ctx: context::Context, f: () -> Error) {
    let retryer = new_retryer()
    let mutable for_loop_cnt = 0
    let mutable err: Error = nil
    loop {
        err = f()
        {
            let (bo, should_retry) = retryer.retry(err)
            if should_retry {
                if grpclog::v(1) {
                    grpclog::infof("will attempt retry: %v", err)
                }
                if ctx.err() != nil {
                    if grpclog::v(1) {
                        grpclog::infof("exit retry loop due to context error: %v", ctx.err())
                    }
                    break
                }
                {
                    let err_sleep = sleep(ctx, bo)
                    if err_sleep != nil {
                        if grpclog::v(1) {
                            grpclog::infof("exit retry loop due to sleep error: %v", err_sleep)
                        }
                        break
                    }
                }
                for_loop_cnt += 1
                if for_loop_cnt > MAX_RETRY_FOR_LOOPS {
                    if grpclog::v(1) {
                        grpclog::infof("exit the for loop after too many retries")
                    }
                    break
                }
                continue
            }
        }
        if grpclog::v(1) {
            grpclog::infof("retry conditions not met, exit the loop")
        }
        break
    }
}
