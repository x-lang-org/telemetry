// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Package http2 implements the HTTP/2 protocol.
//
// Almost no users should need to import this package directly.
// The net/http package supports HTTP/2 natively.
//
// To enable or disable HTTP/2 support in net/http clients and servers, see
// [http.Transport.Protocols] and [http.Server.Protocols].
//
// To configure HTTP/2 parameters, see
// [http.Transport.HTTP2] and [http.Server.HTTP2].
//
// To create HTTP/1 or HTTP/2 connections, see
// [http.Transport.NewClientConn].

module http2

import bufio
import crypto.tls
import errors
import fmt
import net
import net.http
import os
import sort
import strconv
import strings
import sync
import time
import "golang.org/x/net/http/httpguts"

export let mutable verbose_logs: boolean
let mutable log_frame_writes: boolean
let mutable log_frame_reads: boolean
// Enabling extended CONNECT by causes browsers to attempt to use
// WebSockets-over-HTTP/2. This results in problems when the server's websocket
// package doesn't support extended CONNECT.
//
// Disable extended CONNECT by default for now.
//
// Issue #71128.
let mutable disable_extended_connect_protocol = true

function init() {
    let e = os::getenv("GODEBUG")
    if strings::contains(e, "http2debug=1") {
        verbose_logs = true
    }
    if strings::contains(e, "http2debug=2") {
        verbose_logs = true
        log_frame_writes = true
        log_frame_reads = true
    }
    if strings::contains(e, "http2xconnect=1") {
        disable_extended_connect_protocol = false
    }
}

// ClientPreface is the string that must be sent by new
// connections from clients.
export const CLIENT_PREFACE = "PRI * HTTP/2.0\r\n\r\nSM\r\n\r\n"
// SETTINGS_MAX_FRAME_SIZE default
// https://httpwg.org/specs/rfc7540.html#rfc.section.6.5.2
const INITIAL_MAX_FRAME_SIZE = 16384
// NextProtoTLS is the NPN/ALPN protocol negotiated during
// HTTP/2's TLS setup.
export const NEXT_PROTO_TLS = "h2"
// https://httpwg.org/specs/rfc7540.html#SettingValues
const INITIAL_HEADER_TABLE_SIZE = 4096
const INITIAL_WINDOW_SIZE = 65535
const DEFAULT_MAX_READ_FRAME_SIZE = 1 << 20

let client_preface = (CLIENT_PREFACE as [byte])

type StreamState = integer

// HTTP/2 stream states.
//
// See http://tools.ietf.org/html/rfc7540#section-5.1.
//
// For simplicity, the server code merges "reserved (local)" into
// "half-closed (remote)". This is one less state transition to track.
// The only downside is that we send PUSH_PROMISEs slightly less
// liberally than allowable. More discussion here:
// https://lists.w3.org/Archives/Public/ietf-http-wg/2016JulSep/0599.html
//
// "reserved (remote)" is omitted since the client code does not
// support server push.
const STATE_IDLE: StreamState = 0
const STATE_OPEN: StreamState = 1
const STATE_HALF_CLOSED_LOCAL: StreamState = 2
const STATE_HALF_CLOSED_REMOTE: StreamState = 3
const STATE_CLOSED: StreamState = 4

let state_name = ([string]) { STATE_IDLE: "Idle", STATE_OPEN: "Open", STATE_HALF_CLOSED_LOCAL: "HalfClosedLocal", STATE_HALF_CLOSED_REMOTE: "HalfClosedRemote", STATE_CLOSED: "Closed" }

export function (st: StreamState).string() -> string {
    return state_name[st]
}

// Setting is a setting parameter: which setting it is, and its value.
export struct Setting {
    export id: SettingID `json:"ID" xml:"ID,xdefault"`,
    export val: uint32 `json:"Val" xml:"Val,xdefault"`,
}

export function (s: Setting).string() -> string {
    return fmt::sprintf("[%v = %d]", s.id, s.val)
}

// Valid reports whether the setting is valid.
export function (s: Setting).valid() -> Error {
    when s.id is {
        SETTING_ENABLE_PUSH => {
            if (s.val != 1) and (s.val != 0) {
                return (ERR_CODE_PROTOCOL as ConnectionError)
            }
        }
        SETTING_INITIAL_WINDOW_SIZE => {
            if s.val > ((1 << 31) - 1) {
                return (ERR_CODE_FLOW_CONTROL as ConnectionError)
            }
        }
        SETTING_MAX_FRAME_SIZE => {
            if (s.val < 16384) or (s.val > ((1 << 24) - 1)) {
                return (ERR_CODE_PROTOCOL as ConnectionError)
            }
        }
        SETTING_ENABLE_CONNECT_PROTOCOL => {
            if (s.val != 1) and (s.val != 0) {
                return (ERR_CODE_PROTOCOL as ConnectionError)
            }
        }
    }
    return nil
}

// A SettingID is an HTTP/2 setting as defined in
// https://httpwg.org/specs/rfc7540.html#iana-settings
export type SettingID = uint16

export const SETTING_HEADER_TABLE_SIZE: SettingID = 0x1
export const SETTING_ENABLE_PUSH: SettingID = 0x2
export const SETTING_MAX_CONCURRENT_STREAMS: SettingID = 0x3
export const SETTING_INITIAL_WINDOW_SIZE: SettingID = 0x4
export const SETTING_MAX_FRAME_SIZE: SettingID = 0x5
export const SETTING_MAX_HEADER_LIST_SIZE: SettingID = 0x6
export const SETTING_ENABLE_CONNECT_PROTOCOL: SettingID = 0x8
export const SETTING_NO_RFC7540_PRIORITIES: SettingID = 0x9

let setting_name = ({SettingID: string}) { SETTING_HEADER_TABLE_SIZE: "HEADER_TABLE_SIZE", SETTING_ENABLE_PUSH: "ENABLE_PUSH", SETTING_MAX_CONCURRENT_STREAMS: "MAX_CONCURRENT_STREAMS", SETTING_INITIAL_WINDOW_SIZE: "INITIAL_WINDOW_SIZE", SETTING_MAX_FRAME_SIZE: "MAX_FRAME_SIZE", SETTING_MAX_HEADER_LIST_SIZE: "MAX_HEADER_LIST_SIZE", SETTING_ENABLE_CONNECT_PROTOCOL: "ENABLE_CONNECT_PROTOCOL", SETTING_NO_RFC7540_PRIORITIES: "NO_RFC7540_PRIORITIES" }

export function (s: SettingID).string() -> string {
    {
        let (v, ok) = setting_name[s]
        if ok {
            return v
        }
    }
    return fmt::sprintf("UNKNOWN_SETTING_%d", (s as uint16))
}

// validWireHeaderFieldName reports whether v is a valid header field
// name (key). See httpguts.ValidHeaderFieldName for the base rules.
//
// Further, http2 says:
//
//	"Just as in HTTP/1.x, header field names are strings of ASCII
//	characters that are compared in a case-insensitive
//	fashion. However, header field names MUST be converted to
//	lowercase prior to their encoding in HTTP/2. "
function valid_wire_header_field_name(v: string) -> boolean {
    if v.length() == 0 {
        return false
    }
    for r in v {
        if not httpguts::is_token_rune(r) {
            return false
        }
        if ('A' <= r) and (r <= 'Z') {
            return false
        }
    }
    return true
}

function http_code_string(code: integer) -> string {
    when code is {
        200 => {
            return "200"
        }
        404 => {
            return "404"
        }
    }
    return strconv::itoa(code)
}

// from pkg io
interface StringWriter {
    function write_string(s: string) -> (integer, Error)
}

// A closeWaiter is like a sync.WaitGroup but only goes 1 to 0 (open to closed).
type CloseWaiter = Channel<struct {}>

// Init makes a closeWaiter usable.
// It exists because so a closeWaiter value can be placed inside a
// larger struct and have the Mutex and Cond's memory in the same
// allocation.
export function (cw: &CloseWaiter).init() {
    *cw = Channel<struct {}>::new()
}

// Close marks the closeWaiter as closed and unblocks any waiters.
export function (cw: CloseWaiter).close() {
    close(cw)
}

// Wait waits for the closeWaiter to become closed.
export function (cw: CloseWaiter).wait() {
    cw.receive()
}

// bufferedWriter is a buffered writer that writes to w.
// Its buffered writer is lazily allocated as needed, to minimize
// idle memory usage with many connections.
struct BufferedWriter {
    _: Incomparable,
    conn: net::Conn,
    bw: &bufio::Writer,
    byte_timeout: time::Duration,
}

function new_buffered_writer(conn: net::Conn, timeout: time::Duration) -> &BufferedWriter {
    return &BufferedWriter { conn: conn, byte_timeout: timeout }
}

// bufWriterPoolBufferSize is the size of bufio.Writer's
// buffers created using bufWriterPool.
//
// TODO: pick a less arbitrary value? this is a bit under
// (3 x typical 1500 byte MTU) at least. Other than that,
// not much thought went into it.
const BUF_WRITER_POOL_BUFFER_SIZE = 4 << 10

let buf_writer_pool = sync::Pool { new: function() -> any {
    return bufio::new_writer_size(nil, BUF_WRITER_POOL_BUFFER_SIZE)
} }

export function (w: &BufferedWriter).available() -> integer {
    if w.bw == nil {
        return BUF_WRITER_POOL_BUFFER_SIZE
    }
    return w.bw.available()
}

export function (mutable w: &BufferedWriter).write(p: [byte]) -> (integer, Error) {
    if w.bw == nil {
        let bw = assert_as<&bufio::Writer>(buf_writer_pool.get())
        bw.reset((w as (&BufferedWriterTimeoutWriter)))
        w.bw = bw
    }
    return w.bw.write(p)
}

export function (mutable w: &BufferedWriter).flush() -> Error {
    let bw = w.bw
    if bw == nil {
        return nil
    }
    let err = bw.flush()
    bw.reset(nil)
    buf_writer_pool.put(bw)
    w.bw = nil
    return err
}

type BufferedWriterTimeoutWriter = BufferedWriter

export function (w: &BufferedWriterTimeoutWriter).write(p: [byte]) -> (integer, Error) {
    return write_with_byte_timeout(w.conn, w.byte_timeout, p)
}

// writeWithByteTimeout writes to conn.
// If more than timeout passes without any bytes being written to the connection,
// the write fails.
function write_with_byte_timeout(conn: net::Conn, timeout: time::Duration, p: [byte]) -> (integer, Error) {
    let mutable n: integer = 0
    _ = n
    if timeout <= 0 {
        return conn.write(p)
    }
    loop {
        conn.set_write_deadline(time::now().add(timeout))
        let (nn, err_1) = conn.write(p[n..])
        n += nn
        if (n == p.length()) or (nn == 0) or not errors::is(err_1, os::err_deadline_exceeded) {
            conn.set_write_deadline(time::Time {})
            return (n, err_1)
        }
    }
}

function must_uint31(v: int32) -> uint32 {
    if (v < 0) or (v > 2147483647) {
        panic("out of range")
    }
    return (v as uint32)
}

// bodyAllowedForStatus reports whether a given response status code
// permits a body. See RFC 7230, section 3.3.
function body_allowed_for_status(status: integer) -> boolean {
    when {
        ((status >= 100) and (status <= 199)) => {
            return false
        }
        (status == 204) => {
            return false
        }
        (status == 304) => {
            return false
        }
    }
    return true
}

struct HttpError {
    _: Incomparable,
    msg: string,
    timeout_field: boolean,
}

export function (e: &HttpError).error() -> string {
    return e.msg
}

export function (e: &HttpError).timeout() -> boolean {
    return e.timeout_field
}

export function (e: &HttpError).temporary() -> boolean {
    return true
}

let err_timeout: Error = &HttpError { msg: "http2: timeout awaiting response headers", timeout_field: true }

interface ConnectionStater {
    function connection_state() -> tls::ConnectionState
}

let sorter_pool = sync::Pool { new: function() -> any {
    return &Sorter {}
} }

struct Sorter {
    v: [string],
}

export function (s: &Sorter).len() -> integer {
    return s.v.length()
}

export function (mutable s: &Sorter).swap(i: integer, j: integer) {
    (s.v[i], s.v[j]) = (s.v[j], s.v[i])
}

export function (s: &Sorter).less(i: integer, j: integer) -> boolean {
    return s.v[i] < s.v[j]
}

// Keys returns the sorted keys of h.
//
// The returned slice is only valid until s used again or returned to
// its pool.
export function (mutable s: &Sorter).keys(h: http::Header) -> [string] {
    let mutable keys = s.v[..<0]
    for (k, _) in h {
        keys = keys.appending(k)
    }
    s.v = keys
    sort::sort(s)
    return keys
}

export function (mutable s: &Sorter).sort_strings(ss: [string]) {
    let save = s.v
    s.v = ss
    sort::sort(s)
    s.v = save
}

// incomparable is a zero-width, non-comparable type. Adding it to a struct
// makes that struct also non-comparable, and generally doesn't add
// any size (as long as it's first).
type Incomparable = [() -> unit; 0]
