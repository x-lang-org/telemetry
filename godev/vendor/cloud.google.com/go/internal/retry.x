// Copyright 2016 Google LLC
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

module internal

import context
import fmt
import time
import "github.com/googleapis/gax-go/v2" as gax

// Retry calls the supplied function f repeatedly according to the provided
// backoff parameters. It returns when one of the following occurs:
// When f's first return value is true, Retry immediately returns with f's second
// return value.
// When the provided context is done, Retry returns with an error that
// includes both ctx.Error() and the last error returned by f.
export function retry(ctx: context::Context, bo: gax::Backoff, f: () -> (boolean, Error)) -> Error {
    return retry_1(ctx, bo, f, gax::sleep)
}

function retry_1(ctx: context::Context, bo: gax::Backoff, f: () -> (boolean, Error), sleep: (context::Context, time::Duration) -> Error) -> Error {
    let mutable last_err: Error = nil
    loop {
        let (stop, err) = f()
        if stop {
            return err
        }
        if (err != nil) and (err != context::canceled) and (err != context::deadline_exceeded) {
            last_err = err
        }
        let p = bo.pause()
        {
            let ctx_err = sleep(ctx, p)
            if ctx_err != nil {
                if last_err != nil {
                    return WrappedCallErr { ctx_err: ctx_err, wrapped_err: last_err }
                }
                return ctx_err
            }
        }
    }
}

// Use this error type to return an error which allows introspection of both
// the context error and the error from the service.
struct WrappedCallErr {
    ctx_err: Error,
    wrapped_err: Error,
}

export function (e: WrappedCallErr).error() -> string {
    return fmt::sprintf("retry failed with %v; last error: %v", e.ctx_err, e.wrapped_err)
}

export function (e: WrappedCallErr).unwrap() -> Error {
    return e.wrapped_err
}

// Is allows errors.Is to match the error from the call as well as context
// sentinel errors.
export function (e: WrappedCallErr).is(err: Error) -> boolean {
    return (e.ctx_err == err) or (e.wrapped_err == err)
}
