/*
 *
 * Copyright 2017 gRPC authors.
 *
 * Licensed under the Apache License, Version 2.0 (the "License");
 * you may not use this file except in compliance with the License.
 * You may obtain a copy of the License at
 *
 *     http://www.apache.org/licenses/LICENSE-2.0
 *
 * Unless required by applicable law or agreed to in writing, software
 * distributed under the License is distributed on an "AS IS" BASIS,
 * WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
 * See the License for the specific language governing permissions and
 * limitations under the License.
 *
 */

// Package backoff implement the backoff strategy for gRPC.
//
// This is kept in internal until the gRPC project decides whether or not to
// allow alternative backoff strategies.

module backoff

import context
import errors
import math.rand.v2 as rand
import time
import "google.golang.org/grpc/backoff" as grpcbackoff

// Strategy defines the methodology for backing off after a grpc connection
// failure.
export interface Strategy {
    function backoff(retries: integer) -> time::Duration
}

// DefaultExponential is an exponential backoff implementation using the
// default values for all the configurable knobs defined in
// https://github.com/grpc/grpc/blob/master/doc/connection-backoff.md.
export let default_exponential = Exponential { config: grpcbackoff::default_config }

// Exponential implements exponential backoff algorithm as defined in
// https://github.com/grpc/grpc/blob/master/doc/connection-backoff.md.
export struct Exponential {
    export config: grpcbackoff::Config `json:"Config" xml:"Config,xdefault"`,
}

// Backoff returns the amount of time to wait before the next retry given the
// number of retries.
export function (bc: Exponential).backoff(mutable retries: integer) -> time::Duration {
    if retries == 0 {
        return bc.config.base_delay
    }
    let (mutable backoff, max_1) = ((bc.config.base_delay as float), (bc.config.max_delay as float))
    while (backoff < max_1) and (retries > 0) {
        backoff *= bc.config.multiplier
        retries -= 1
    }
    if backoff > max_1 {
        backoff = max_1
    }
    backoff *= 1 + (bc.config.jitter * ((rand::float64_val() * 2) - 1))
    if backoff < 0 {
        return 0
    }
    return (backoff as time::Duration)
}

// ErrResetBackoff is the error to be returned by the function executed by RunF,
// to instruct the latter to reset its backoff state.
export let err_reset_backoff = errors::new("reset backoff state")

// RunF provides a convenient way to run a function f repeatedly until the
// context expires or f returns a non-nil error that is not ErrResetBackoff.
// When f returns ErrResetBackoff, RunF continues to run f, but resets its
// backoff state before doing so. backoff accepts an integer representing the
// number of retries, and returns the amount of time to backoff.
export function run_f(ctx: context::Context, f: () -> Error, backoff: (integer) -> time::Duration) {
    let mutable attempt = 0
    let timer = time::new_timer(0)
    while ctx.err() == nil {
        wait race {
            timer.c.receive() => {
            }
            ctx.done().receive() => {
                timer.stop()
                return
            }
        }
        let err = f()
        if errors::is(err, err_reset_backoff) {
            timer.reset(0)
            attempt = 0
            continue
        }
        if err != nil {
            return
        }
        timer.reset(backoff(attempt))
        attempt += 1
    }
}
