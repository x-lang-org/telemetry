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

import errors
import math.rand
import time
import "google.golang.org/api/googleapi"
import "google.golang.org/grpc"
import "google.golang.org/grpc/codes"
import "google.golang.org/grpc/status"

// CallOption is an option used by Invoke to control behaviors of RPC calls.
// CallOption works by modifying relevant fields of CallSettings.
export interface CallOption {
    function resolve(cs: &CallSettings)
}

// Retryer is used by Invoke to determine retry behavior.
export interface Retryer {
    function retry(err: Error) -> (time::Duration, boolean)
}

type RetryerOption = () -> Retryer

export function (o: RetryerOption).resolve(mutable s: &CallSettings) {
    s.retry = o
}

// WithRetry sets CallSettings.Retry to fn.
export function with_retry(fn: () -> Retryer) -> CallOption {
    return (fn as RetryerOption)
}

// OnErrorFunc returns a Retryer that retries if and only if the previous attempt
// returns an error that satisfies shouldRetry.
//
// Pause times between retries are specified by bo. bo is only used for its
// parameters; each Retryer has its own copy.
export function on_error_func(bo: Backoff, should_retry: (err: Error) -> boolean) -> Retryer {
    return &ErrorRetryer { should_retry: should_retry, backoff: bo }
}

struct ErrorRetryer {
    backoff: Backoff,
    should_retry: (err: Error) -> boolean,
}

export function (r: &ErrorRetryer).retry(err: Error) -> (time::Duration, boolean) {
    if r.should_retry(err) {
        return (r.backoff.pause(), true)
    }
    return (0, false)
}

// OnCodes returns a Retryer that retries if and only if
// the previous attempt returns a GRPC error whose error code is stored in cc.
// Pause times between retries are specified by bo.
//
// bo is only used for its parameters; each Retryer has its own copy.
export function on_codes(cc: [codes::Code], bo: Backoff) -> Retryer {
    return &BoRetryer { backoff: bo, codes: (nil as [codes::Code]).extend(cc) }
}

struct BoRetryer {
    backoff: Backoff,
    codes: [codes::Code],
}

export function (r: &BoRetryer).retry(err: Error) -> (time::Duration, boolean) {
    let (st, ok) = status::from_error(err)
    if not ok {
        return (0, false)
    }
    let c = st.code()
    for rc in r.codes {
        if c == rc {
            return (r.backoff.pause(), true)
        }
    }
    return (0, false)
}

// OnHTTPCodes returns a Retryer that retries if and only if
// the previous attempt returns a googleapi.Error whose status code is stored in
// cc. Pause times between retries are specified by bo.
//
// bo is only used for its parameters; each Retryer has its own copy.
export function on_http_codes(bo: Backoff, cc: [integer]...) -> Retryer {
    let mutable codes_1 = ({integer: boolean})::with_capacity(cc.length())
    for c in cc {
        codes_1[c] = true
    }
    return &HttpRetryer { backoff: bo, codes: codes_1 }
}

struct HttpRetryer {
    backoff: Backoff,
    codes: {integer: boolean},
}

export function (r: &HttpRetryer).retry(err: Error) -> (time::Duration, boolean) {
    let gerr: &googleapi::ErrorValue = nil
    if not errors::as(err, &gerr) {
        return (0, false)
    }
    if r.codes[gerr.code] {
        return (r.backoff.pause(), true)
    }
    return (0, false)
}

// Backoff implements exponential backoff. The wait time between retries is a
// random value between 0 and the "retry period" - the time between retries. The
// retry period starts at Initial and increases by the factor of Multiplier
// every retry, but is capped at Max.
//
// Note: MaxNumRetries / RPCDeadline is specifically not provided. These should
// be built on top of Backoff.
export struct Backoff {
    export initial: time::Duration `json:"Initial" xml:"Initial,xdefault"`,
    export max: time::Duration `json:"Max" xml:"Max,xdefault"`,
    export multiplier: float `json:"Multiplier" xml:"Multiplier,xdefault"`,
    cur: time::Duration,
}

// Pause returns the next time.Duration that the caller should use to backoff.
export function (mutable bo: &Backoff).pause() -> time::Duration {
    if bo.initial == 0 {
        bo.initial = time::SECOND
    }
    if bo.cur == 0 {
        bo.cur = bo.initial
    }
    if bo.max == 0 {
        bo.max = 30 * time::SECOND
    }
    if bo.multiplier < 1 {
        bo.multiplier = 2
    }
    let d = ((1 + rand::int63n((bo.cur as int64))) as time::Duration)
    bo.cur = (((bo.cur as float) * bo.multiplier) as time::Duration)
    if bo.cur > bo.max {
        bo.cur = bo.max
    }
    return d
}

type GrpcOpt = [grpc::CallOption]

export function (o: GrpcOpt).resolve(mutable s: &CallSettings) {
    s.grpc = o
}

struct PathOpt {
    p: string,
}

export function (p: PathOpt).resolve(mutable s: &CallSettings) {
    s.path = p.p
}

struct TimeoutOpt {
    t: time::Duration,
}

export function (t: TimeoutOpt).resolve(mutable s: &CallSettings) {
    s.timeout = t.t
}

// WithPath applies a Path override to the HTTP-based APICall.
//
// This is for internal use only.
export function with_path(p: string) -> CallOption {
    return &PathOpt { p: p }
}

// WithGRPCOptions allows passing gRPC call options during client creation.
export function with_grpc_options(opt: [grpc::CallOption]...) -> CallOption {
    return ((nil as [grpc::CallOption]).extend(opt) as GrpcOpt)
}

// WithTimeout is a convenience option for setting a context.WithTimeout on the
// singular context.Context used for **all** APICall attempts. Calculated from
// the start of the first APICall attempt.
// If the context.Context provided to Invoke already has a Deadline set, that
// will always be respected over the deadline calculated using this option.
export function with_timeout(t: time::Duration) -> CallOption {
    return &TimeoutOpt { t: t }
}

// CallSettings allow fine-grained control over how calls are made.
export struct CallSettings {
    export retry: () -> Retryer `json:"Retry" xml:"Retry,xdefault"`,
    export grpc: [grpc::CallOption] `json:"GRPC" xml:"GRPC,xdefault"`,
    export path: string `json:"Path" xml:"Path,xdefault"`,
    timeout: time::Duration,
}
