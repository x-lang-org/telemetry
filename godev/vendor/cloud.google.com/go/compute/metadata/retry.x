// Copyright 2021 Google LLC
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

module metadata

import context
import io
import math.rand
import net.http
import time

const MAX_RETRY_ATTEMPTS = 5

let mutable syscall_retryable = function(_: Error) -> boolean {
    return false
}

// defaultBackoff is basically equivalent to gax.Backoff without the need for
// the dependency.
struct DefaultBackoff {
    max: time::Duration,
    mul: float,
    cur: time::Duration,
}

export function (mutable b: &DefaultBackoff).pause() -> time::Duration {
    let d = ((1 + rand::int63n((b.cur as int64))) as time::Duration)
    b.cur = (((b.cur as float) * b.mul) as time::Duration)
    if b.cur > b.max {
        b.cur = b.max
    }
    return d
}

// sleep is the equivalent of gax.Sleep without the need for the dependency.
function sleep(ctx: context::Context, d: time::Duration) -> Error {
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

function new_retryer() -> &MetadataRetryer {
    return &MetadataRetryer { bo: &DefaultBackoff { cur: 100 * time::MILLISECOND, max: 30 * time::SECOND, mul: 2 } }
}

interface Backoff {
    function pause() -> time::Duration
}

struct MetadataRetryer {
    bo: Backoff,
    attempts: integer,
}

export function (mutable r: &MetadataRetryer).retry(status: integer, err: Error) -> (time::Duration, boolean) {
    if status == http::STATUS_OK {
        return (0, false)
    }
    let retry_ok = should_retry(status, err)
    if not retry_ok {
        return (0, false)
    }
    if r.attempts == MAX_RETRY_ATTEMPTS {
        return (0, false)
    }
    r.attempts += 1
    return (r.bo.pause(), true)
}

function should_retry(status: integer, err: Error) -> boolean {
    if (500 <= status) and (status <= 599) {
        return true
    }
    if status == http::STATUS_TOO_MANY_REQUESTS {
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
    {
        let (err_2, ok_1) = try_as<interface { function unwrap() -> Error }>(err)
        if ok_1 {
            return should_retry(status, err_2.unwrap())
        }
    }
    return false
}
