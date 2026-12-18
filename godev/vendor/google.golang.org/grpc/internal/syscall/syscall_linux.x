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

// Package syscall provides functionalities that grpc uses to get low-level operating system
// stats/info.

module syscall

import fmt
import net
import syscall
import time
import "golang.org/x/sys/unix"
import "google.golang.org/grpc/grpclog"

let logger = grpclog::component("core")

// GetCPUTime returns the how much CPU time has passed since the start of this process.
export function get_cpu_time() -> int64 {
    let ts: unix::Timespec = unix::Timespec {}
    {
        let err = unix::clock_gettime(unix::CLOCK_PROCESS_CPUTIME_ID, &ts)
        if err != nil {
            logger.fatal(err)
        }
    }
    return ts.nano()
}

// Rusage is an alias for syscall.Rusage under linux environment.
export alias Rusage = syscall::Rusage

// GetRusage returns the resource usage of current process.
export function get_rusage() -> &Rusage {
    let rusage = &Rusage {}
    syscall::getrusage(syscall::RUSAGE_SELF, rusage)
    return rusage
}

// CPUTimeDiff returns the differences of user CPU time and system CPU time used
// between two Rusage structs.
export function cpu_time_diff(first: &Rusage, latest: &Rusage) -> (float, float) {
    let utime_diffs = latest.utime.sec - first.utime.sec
    let utime_diffus = latest.utime.usec - first.utime.usec
    let stime_diffs = latest.stime.sec - first.stime.sec
    let stime_diffus = latest.stime.usec - first.stime.usec
    let u_time_elapsed = (utime_diffs as float) + ((utime_diffus as float) * 1.0e-6)
    let s_time_elapsed = (stime_diffs as float) + ((stime_diffus as float) * 1.0e-6)
    return (u_time_elapsed, s_time_elapsed)
}

// SetTCPUserTimeout sets the TCP user timeout on a connection's socket
export function set_tcp_user_timeout(conn: net::Conn, timeout: time::Duration) -> Error {
    let (tcpconn, ok) = try_as<&net::TCPConn>(conn)
    if not ok {
        return nil
    }
    let (raw_conn, mutable err) = tcpconn.syscall_conn()
    if err != nil {
        return fmt::errorf("error getting raw connection: %v", err)
    }
    err = raw_conn.control(function(fd: uintptr) {
        err = syscall::setsockopt_int((fd as integer), syscall::IPPROTO_TCP, unix::TCP_USER_TIMEOUT, ((timeout / time::MILLISECOND) as integer))
    })
    if err != nil {
        return fmt::errorf("error setting option on socket: %v", err)
    }
    return nil
}

// GetTCPUserTimeout gets the TCP user timeout on a connection's socket
export function get_tcp_user_timeout(conn: net::Conn) -> (integer, Error) {
    let mutable opt: integer = 0
    _ = opt
    let mutable err: Error = nil
    _ = err
    let (tcpconn, ok) = try_as<&net::TCPConn>(conn)
    if not ok {
        err = fmt::errorf("conn is not *net.TCPConn. got %T", conn)
        return (opt, err)
    }
    let (raw_conn, _tmp) = tcpconn.syscall_conn()
    err = _tmp
    if err != nil {
        err = fmt::errorf("error getting raw connection: %v", err)
        return (opt, err)
    }
    err = raw_conn.control(function(fd: uintptr) {
        (opt, err) = syscall::getsockopt_int((fd as integer), syscall::IPPROTO_TCP, unix::TCP_USER_TIMEOUT)
    })
    if err != nil {
        err = fmt::errorf("error getting option on socket: %v", err)
        return (opt, err)
    }
    return (opt, err)
}
