// Copyright 2016, Google Inc.
// All rights reserved.
//
// Redistribution and use in source and binary forms, with or without
// modification, are permitted provided that the following conditions are
// met:
//
//     * Redistributions of source code must retain the above copyright
// notice, this list of conditions and the following disclaimer.
//     * Redistributions in binary form must reproduce the above
// copyright notice, this list of conditions and the following disclaimer
// in the documentation and/or other materials provided with the
// distribution.
//     * Neither the name of Google Inc. nor the names of its
// contributors may be used to endorse or promote products derived from
// this software without specific prior written permission.
//
// THIS SOFTWARE IS PROVIDED BY THE COPYRIGHT HOLDERS AND CONTRIBUTORS
// "AS IS" AND ANY EXPRESS OR IMPLIED WARRANTIES, INCLUDING, BUT NOT
// LIMITED TO, THE IMPLIED WARRANTIES OF MERCHANTABILITY AND FITNESS FOR
// A PARTICULAR PURPOSE ARE DISCLAIMED. IN NO EVENT SHALL THE COPYRIGHT
// OWNER OR CONTRIBUTORS BE LIABLE FOR ANY DIRECT, INDIRECT, INCIDENTAL,
// SPECIAL, EXEMPLARY, OR CONSEQUENTIAL DAMAGES (INCLUDING, BUT NOT
// LIMITED TO, PROCUREMENT OF SUBSTITUTE GOODS OR SERVICES; LOSS OF USE,
// DATA, OR PROFITS; OR BUSINESS INTERRUPTION) HOWEVER CAUSED AND ON ANY
// THEORY OF LIABILITY, WHETHER IN CONTRACT, STRICT LIABILITY, OR TORT
// (INCLUDING NEGLIGENCE OR OTHERWISE) ARISING IN ANY WAY OUT OF THE USE
// OF THIS SOFTWARE, EVEN IF ADVISED OF THE POSSIBILITY OF SUCH DAMAGE.

module gax

import context
import strings
import time
import "github.com/googleapis/gax-go/v2/apierror"

// APICall is a user defined call stub.
export type APICall = (context::Context, CallSettings) -> Error

// Invoke calls the given APICall, performing retries as specified by opts, if
// any.
export function invoke(ctx: context::Context, call: APICall, opts: [CallOption]...) -> Error {
    let settings: CallSettings = CallSettings {}
    for opt in opts {
        opt.resolve(&settings)
    }
    return invoke_1(ctx, call, settings, sleep)
}

// Sleep is similar to time.Sleep, but it can be interrupted by ctx.Done() closing.
// If interrupted, Sleep returns ctx.Err().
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

type Sleeper = (ctx: context::Context, d: time::Duration) -> Error

// invoke implements Invoke, taking an additional sleeper argument for testing.
function invoke_1(mutable ctx: context::Context, call: APICall, settings: CallSettings, sp: Sleeper) -> Error {
    let mutable retryer: Retryer = nil
    {
        let (_, ok) = ctx.deadline()
        if not ok and (settings.timeout != 0) {
            let (c, cc) = context::with_timeout(ctx, settings.timeout)
            defer cc()
            ctx = c
        }
    }
    loop {
        let mutable err = call(ctx, settings)
        if err == nil {
            return nil
        }
        if strings::contains(err.error(), "x509: certificate signed by unknown authority") {
            return err
        }
        {
            let (apierr, ok_1) = apierror::from_error(err)
            if ok_1 {
                err = apierr
            }
        }
        if settings.retry == nil {
            return err
        }
        if retryer == nil {
            {
                let r = settings.retry()
                if r != nil {
                    retryer = r
                } else {
                    return err
                }
            }
        }
        {
            let (d, ok_2) = retryer.retry(err)
            if not ok_2 {
                return err
            } else {
                {
                    err = sp(ctx, d)
                    if err != nil {
                        return err
                    }
                }
            }
        }
    }
}
