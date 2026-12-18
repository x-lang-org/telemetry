// Copyright 2019 Google LLC.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

//x:build go1.11 && linux

module grpc

import context
import net
import syscall
import "google.golang.org/grpc"

// defaultTCPUserTimeout is the default TCP_USER_TIMEOUT socket option. By
// default is 20 seconds.
const TCP_USER_TIMEOUT_MILLISECONDS = 20000
// Copied from golang.org/x/sys/unix.TCP_USER_TIMEOUT.
const TCP_USER_TIMEOUT_OP = 0x12

function init() {
    timeout_dialer_option = grpc::with_context_dialer(dial_tcp_user_timeout)
}

function dial_tcp_user_timeout(ctx: context::Context, addr: string) -> (net::Conn, Error) {
    let control = function(network: string, address: string, c: syscall::RawConn) -> Error {
        let mutable syscall_err: Error = nil
        let control_err = c.control(function(fd: uintptr) {
            syscall_err = syscall::setsockopt_int((fd as integer), syscall::IPPROTO_TCP, TCP_USER_TIMEOUT_OP, TCP_USER_TIMEOUT_MILLISECONDS)
        })
        if syscall_err != nil {
            return syscall_err
        }
        if control_err != nil {
            return control_err
        }
        return nil
    }
    let d = &net::Dialer { control: control }
    return d.dial_context(ctx, "tcp", addr)
}
