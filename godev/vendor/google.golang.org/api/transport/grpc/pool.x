// Copyright 2020 Google LLC.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module grpc

import context
import fmt
import sync.atomic
import "google.golang.org/api/internal"
import "google.golang.org/grpc"

// ConnPool is a pool of grpc.ClientConns.
export alias ConnPool = internal::ConnPool

let _: ConnPool = &RoundRobinConnPool {}

let _: ConnPool = &SingleConnPool {}

// singleConnPool is a special case for a single connection.
struct SingleConnPool {
    export &grpc::ClientConn,
}

export function (p: &SingleConnPool).conn() -> &grpc::ClientConn {
    return p.ClientConn
}

export function (p: &SingleConnPool).num() -> integer {
    return 1
}

struct RoundRobinConnPool {
    conns: [&grpc::ClientConn],
    idx: uint32,
}

export function (p: &RoundRobinConnPool).num() -> integer {
    return p.conns.length()
}

export function (p: &RoundRobinConnPool).conn() -> &grpc::ClientConn {
    let i = atomic::add_uint32(&p.idx, 1)
    return p.conns[i % (p.conns.length() as uint32)]
}

export function (p: &RoundRobinConnPool).close() -> Error {
    let mutable errs: MultiError = nil
    for conn in p.conns {
        {
            let err = conn.close()
            if err != nil {
                errs = errs.appending(err)
            }
        }
    }
    if errs.length() == 0 {
        return nil
    }
    return errs
}

export function (p: &RoundRobinConnPool).invoke(ctx: context::Context, method: string, args: any, reply: any, opts: [grpc::CallOption]...) -> Error {
    return p.conn().invoke(ctx, method, args, reply, opts...)
}

export function (p: &RoundRobinConnPool).new_stream(ctx: context::Context, desc: &grpc::StreamDesc, method: string, opts: [grpc::CallOption]...) -> (grpc::ClientStream, Error) {
    return p.conn().new_stream(ctx, desc, method, opts...)
}

// multiError represents errors from multiple conns in the group.
//
// TODO: figure out how and whether this is useful to export. End users should
// not be depending on the transport/grpc package directly, so there might need
// to be some service-specific multi-error type.
type MultiError = [Error]

export function (m: MultiError).error() -> string {
    let (mutable s, mutable n) = ("", 0)
    for e in m {
        if e != nil {
            if n == 0 {
                s = e.error()
            }
            n += 1
        }
    }
    when n is {
        0 => {
            return "(0 errors)"
        }
        1 => {
            return s
        }
        2 => {
            return s + " (and 1 other error)"
        }
    }
    return fmt::sprintf("%s (and %d other errors)", s, n - 1)
}
