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

module transport

import bufio
import context
import encoding.base64
import fmt
import io
import net
import net.http
import net.http.httputil
import net.url
import "google.golang.org/grpc/internal"
import "google.golang.org/grpc/internal/proxyattributes"
import "google.golang.org/grpc/resolver"
import time

const PROXY_AUTH_HEADER_KEY = "Proxy-Authorization"

// To read a response from a net.Conn, http.ReadResponse() takes a bufio.Reader.
// It's possible that this reader reads more than what's need for the response
// and stores those bytes in the buffer. bufConn wraps the original net.Conn
// and the bufio.Reader to make sure we don't lose the bytes in the buffer.
struct BufConn {
    export Conn: net::Conn,
    r: io::Reader,
}

export function (recv_target: BufConn).close() -> Error {
    return recv_target.Conn.close()
}

export function (recv_target: BufConn).local_addr() -> net::Addr {
    return recv_target.Conn.local_addr()
}

export function (recv_target: BufConn).remote_addr() -> net::Addr {
    return recv_target.Conn.remote_addr()
}

export function (recv_target: BufConn).set_deadline(t: time::Time) -> Error {
    return recv_target.Conn.set_deadline(t)
}

export function (recv_target: BufConn).set_read_deadline(t: time::Time) -> Error {
    return recv_target.Conn.set_read_deadline(t)
}

export function (recv_target: BufConn).set_write_deadline(t: time::Time) -> Error {
    return recv_target.Conn.set_write_deadline(t)
}

export function (recv_target: BufConn).write(b: [byte]) -> (integer, Error) {
    return recv_target.Conn.write(b)
}

export function (c: &BufConn).read(b: [byte]) -> (integer, Error) {
    return c.r.read(b)
}

function basic_auth(username: string, password: string) -> string {
    let auth = username + ":" + password
    return base64::std_encoding.encode_to_string((auth as [byte]))
}

function do_http_connect_handshake(ctx: context::Context, conn: net::Conn, grpc_ua: string, opts: proxyattributes::Options) -> (net::Conn, Error) {
    let mutable result_0: net::Conn = nil
    let mutable err: Error = nil
    function() {
        defer function() {
            if err != nil {
                conn.close()
            }
        }()
        let req = &http::Request { method: http::METHOD_CONNECT, url: &url::URL { host: opts.connect_addr }, header: ({string: [string]}) { "User-Agent": ([string]) { grpc_ua } } }
        {
            let user = opts.user
            if user != nil {
                let u = user.username()
                let (p, _) = user.password()
                req.header.add(PROXY_AUTH_HEADER_KEY, "Basic " + basic_auth(u, p))
            }
        }
        {
            let mutable err_1 = send_http_request(ctx, req, conn)
            if err_1 != nil {
                (result_0, err) = (nil, fmt::errorf("failed to write the HTTP request: %v", err_1))
                return
            }
        }
        let r = bufio::new_reader(conn)
        let (resp, _tmp) = http::read_response(r, req)
        err = _tmp
        if err != nil {
            (result_0, err) = (nil, fmt::errorf("reading server HTTP response: %v", err))
            return
        }
        defer resp.body.close()
        if resp.status_code != http::STATUS_OK {
            let (dump, mutable err_2) = httputil::dump_response(resp, true)
            if err_2 != nil {
                (result_0, err) = (nil, fmt::errorf("failed to do connect handshake, status code: %s", resp.status))
                return
            }
            (result_0, err) = (nil, fmt::errorf("failed to do connect handshake, response: %q", dump))
            return
        }
        if r.buffered() != 0 {
            (result_0, err) = (&BufConn { Conn: conn, r: r }, nil)
            return
        }
        (result_0, err) = (conn, nil)
        return
    }()
    return (result_0, err)
}

// proxyDial establishes a TCP connection to the specified address and performs an HTTP CONNECT handshake.
function proxy_dial(ctx: context::Context, addr: resolver::Address, grpc_ua: string, opts: proxyattributes::Options) -> (net::Conn, Error) {
    let (conn, err) = internal::net_dialer_with_tcp_keepalive().dial_context(ctx, "tcp", addr.addr)
    if err != nil {
        return (nil, err)
    }
    return do_http_connect_handshake(ctx, conn, grpc_ua, opts)
}

function send_http_request(ctx: context::Context, mutable req: &http::Request, conn: net::Conn) -> Error {
    req = req.with_context(ctx)
    {
        let err = req.write(conn)
        if err != nil {
            return fmt::errorf("failed to write the HTTP request: %v", err)
        }
    }
    return nil
}
