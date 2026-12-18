/*
 *
 * Copyright 2015 gRPC authors.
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

module grpc

import bytes
import fmt
import io
import net
import strings
import sync
import time

// EnableTracing controls whether to trace RPCs using the golang.org/x/net/trace package.
// This should only be set before any RPCs are sent or received by this program.
export let mutable enable_tracing: boolean

// methodFamily returns the trace family for the given method.
// It turns "/pkg.Service/GetFoo" into "pkg.Service".
function method_family(mutable m: string) -> string {
    m = strings::trim_prefix(m, "/")
    {
        let i = strings::index(m, "/")
        if i >= 0 {
            m = m[..<i]
        }
    }
    return m
}

// traceEventLog mirrors golang.org/x/net/trace.EventLog.
//
// It exists in order to avoid importing x/net/trace on grpcnotrace builds.
interface TraceEventLog {
    function printf(format: string, a: [any]...)
    function errorf(format: string, a: [any]...)
    function finish()
}

// traceLog mirrors golang.org/x/net/trace.Trace.
//
// It exists in order to avoid importing x/net/trace on grpcnotrace builds.
interface TraceLog {
    function lazy_log(x: fmt::Stringer, sensitive: boolean)
    function lazy_printf(format: string, a: [any]...)
    function set_error()
    function set_recycler(f: (any) -> unit)
    function set_trace_info(trace_id: uint64, span_id: uint64)
    function set_max_events(m: integer)
    function finish()
}

// traceInfo contains tracing information for an RPC.
struct TraceInfo {
    tr: TraceLog,
    first_line: FirstLine,
}

// firstLine is the first line of an RPC trace.
// It may be mutated after construction; remoteAddr specifically may change
// during client-side use.
struct FirstLine {
    mu: sync::Mutex,
    client: boolean,
    remote_addr: net::Addr,
    deadline: time::Duration,
}

export function (mutable f: &FirstLine).set_remote_addr(addr: net::Addr) {
    f.mu.lock()
    f.remote_addr = addr
    f.mu.unlock()
}

export function (f: &FirstLine).string() -> string {
    f.mu.lock()
    defer f.mu.unlock()
    let line: bytes::Buffer = bytes::Buffer {}
    io::write_string(&line, "RPC: ")
    if f.client {
        io::write_string(&line, "to")
    } else {
        io::write_string(&line, "from")
    }
    fmt::fprintf(&line, " %v deadline:", f.remote_addr)
    if f.deadline != 0 {
        fmt::fprint(&line, f.deadline)
    } else {
        io::write_string(&line, "none")
    }
    return line.string()
}

const TRUNCATE_SIZE = 100

function truncate(x: string, l: integer) -> string {
    if l > x.length() {
        return x
    }
    return x[..<l]
}

// payload represents an RPC request or response payload.
struct Payload {
    sent: boolean,
    msg: any,
}

export function (p: Payload).string() -> string {
    if p.sent {
        return truncate(fmt::sprintf("sent: %v", p.msg), TRUNCATE_SIZE)
    }
    return truncate(fmt::sprintf("recv: %v", p.msg), TRUNCATE_SIZE)
}

struct FmtStringer {
    format: string,
    a: [any],
}

export function (f: &FmtStringer).string() -> string {
    return fmt::sprintf(f.format, f.a...)
}

type Stringer = string

export function (s: Stringer).string() -> string {
    return (s as string)
}
