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

module channelz

import syscall
import "golang.org/x/sys/unix"

// SocketOptionData defines the struct to hold socket option data, and related
// getter function to obtain info from fd.
export struct SocketOptionData {
    export linger: &unix::Linger `json:"Linger" xml:"Linger,xdefault"`,
    export recv_timeout: &unix::Timeval `json:"RecvTimeout" xml:"RecvTimeout,xdefault"`,
    export send_timeout: &unix::Timeval `json:"SendTimeout" xml:"SendTimeout,xdefault"`,
    export tcp_info: &unix::TCPInfo `json:"TCPInfo" xml:"TCPInfo,xdefault"`,
}

// Getsockopt defines the function to get socket options requested by channelz.
// It is to be passed to syscall.RawConn.Control().
export function (mutable s: &SocketOptionData).getsockopt(fd: uintptr) {
    {
        let (v, err) = unix::getsockopt_linger((fd as integer), syscall::SOL_SOCKET, syscall::SO_LINGER)
        if err == nil {
            s.linger = v
        }
    }
    {
        let (v_1, err_1) = unix::getsockopt_timeval((fd as integer), syscall::SOL_SOCKET, syscall::SO_RCVTIMEO)
        if err_1 == nil {
            s.recv_timeout = v_1
        }
    }
    {
        let (v_2, err_2) = unix::getsockopt_timeval((fd as integer), syscall::SOL_SOCKET, syscall::SO_SNDTIMEO)
        if err_2 == nil {
            s.send_timeout = v_2
        }
    }
    {
        let (v_3, err_3) = unix::getsockopt_tcp_info((fd as integer), syscall::SOL_TCP, syscall::TCP_INFO)
        if err_3 == nil {
            s.tcp_info = v_3
        }
    }
}

// GetSocketOption gets the socket option info of the conn.
export function get_socket_option(socket: any) -> &SocketOptionData {
    let (c, ok) = try_as<syscall::Conn>(socket)
    if not ok {
        return nil
    }
    let data = &SocketOptionData {}
    {
        let (raw_conn, err) = c.syscall_conn()
        if err == nil {
            raw_conn.control(data.getsockopt)
            return data
        }
    }
    return nil
}
