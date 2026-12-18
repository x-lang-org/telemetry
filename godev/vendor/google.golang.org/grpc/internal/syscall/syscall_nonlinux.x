//x:build !linux

/*
 *
 * Copyright 2018 gRPC authors.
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

// Package syscall provides functionalities that grpc uses to get low-level
// operating system stats/info.

module syscall

import net
import sync
import time
import "google.golang.org/grpc/grpclog"

let mutable once: sync::Once

let logger = grpclog::component("core")

function log() {
    once.do(function() {
        logger.info("CPU time info is unavailable on non-linux environments.")
    })
}

// GetCPUTime returns the how much CPU time has passed since the start of this
// process. It always returns 0 under non-linux environments.
export function get_cpu_time() -> int64 {
    log()
    return 0
}

// Rusage is an empty struct under non-linux environments.
export struct Rusage {
}

// GetRusage is a no-op function under non-linux environments.
export function get_rusage() -> &Rusage {
    log()
    return nil
}

// CPUTimeDiff returns the differences of user CPU time and system CPU time used
// between two Rusage structs. It a no-op function for non-linux environments.
export function cpu_time_diff(_: &Rusage, _: &Rusage) -> (float, float) {
    log()
    return (0, 0)
}

// SetTCPUserTimeout is a no-op function under non-linux environments.
export function set_tcp_user_timeout(_: net::Conn, _: time::Duration) -> Error {
    log()
    return nil
}

// GetTCPUserTimeout is a no-op function under non-linux environments.
// A negative return value indicates the operation is not supported
export function get_tcp_user_timeout(_: net::Conn) -> (integer, Error) {
    log()
    return (-1, nil)
}
