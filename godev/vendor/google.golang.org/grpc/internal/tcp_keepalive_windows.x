//x:build windows

/*
 * Copyright 2023 gRPC authors.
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

module internal

import net
import syscall
import time
import "golang.org/x/sys/windows"

// NetDialerWithTCPKeepalive returns a net.Dialer that enables TCP keepalives on
// the underlying connection with OS default values for keepalive parameters.
//
// TODO: Once https://github.com/golang/go/issues/62254 lands, and the
// appropriate Go version becomes less than our least supported Go version, we
// should look into using the new API to make things more straightforward.
export function net_dialer_with_tcp_keepalive() -> &net::Dialer {
    return &net::Dialer { keep_alive: ((-1) as time::Duration), control: function(_: string, _: string, c: syscall::RawConn) -> Error {
        return c.control(function(fd: uintptr) {
            windows::setsockopt_int((fd as windows::Handle), windows::SOL_SOCKET, windows::SO_KEEPALIVE, 1)
        })
    } }
}
