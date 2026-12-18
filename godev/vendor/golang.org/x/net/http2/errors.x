// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module http2

import errors
import fmt

// An ErrCode is an unsigned 32-bit error code as defined in the HTTP/2 spec.
export type ErrCode = uint32

export const ERR_CODE_NO: ErrCode = 0x0
export const ERR_CODE_PROTOCOL: ErrCode = 0x1
export const ERR_CODE_INTERNAL: ErrCode = 0x2
export const ERR_CODE_FLOW_CONTROL: ErrCode = 0x3
export const ERR_CODE_SETTINGS_TIMEOUT: ErrCode = 0x4
export const ERR_CODE_STREAM_CLOSED: ErrCode = 0x5
export const ERR_CODE_FRAME_SIZE: ErrCode = 0x6
export const ERR_CODE_REFUSED_STREAM: ErrCode = 0x7
export const ERR_CODE_CANCEL: ErrCode = 0x8
export const ERR_CODE_COMPRESSION: ErrCode = 0x9
export const ERR_CODE_CONNECT: ErrCode = 0xa
export const ERR_CODE_ENHANCE_YOUR_CALM: ErrCode = 0xb
export const ERR_CODE_INADEQUATE_SECURITY: ErrCode = 0xc
export const ERR_CODE_HTTP11_REQUIRED: ErrCode = 0xd

let err_code_name = ({ErrCode: string}) { ERR_CODE_NO: "NO_ERROR", ERR_CODE_PROTOCOL: "PROTOCOL_ERROR", ERR_CODE_INTERNAL: "INTERNAL_ERROR", ERR_CODE_FLOW_CONTROL: "FLOW_CONTROL_ERROR", ERR_CODE_SETTINGS_TIMEOUT: "SETTINGS_TIMEOUT", ERR_CODE_STREAM_CLOSED: "STREAM_CLOSED", ERR_CODE_FRAME_SIZE: "FRAME_SIZE_ERROR", ERR_CODE_REFUSED_STREAM: "REFUSED_STREAM", ERR_CODE_CANCEL: "CANCEL", ERR_CODE_COMPRESSION: "COMPRESSION_ERROR", ERR_CODE_CONNECT: "CONNECT_ERROR", ERR_CODE_ENHANCE_YOUR_CALM: "ENHANCE_YOUR_CALM", ERR_CODE_INADEQUATE_SECURITY: "INADEQUATE_SECURITY", ERR_CODE_HTTP11_REQUIRED: "HTTP_1_1_REQUIRED" }

export function (e: ErrCode).string() -> string {
    {
        let (s, ok) = err_code_name[e]
        if ok {
            return s
        }
    }
    return fmt::sprintf("unknown error code 0x%x", (e as uint32))
}

function (e: ErrCode).string_token() -> string {
    {
        let (s, ok) = err_code_name[e]
        if ok {
            return s
        }
    }
    return fmt::sprintf("ERR_UNKNOWN_%d", (e as uint32))
}

// ConnectionError is an error that results in the termination of the
// entire connection.
export type ConnectionError = ErrCode

export function (e: ConnectionError).error() -> string {
    return fmt::sprintf("connection error: %s", (e as ErrCode))
}

// StreamError is an error that only affects one stream within an
// HTTP/2 connection.
export struct StreamError {
    export stream_id: uint32 `json:"StreamID" xml:"StreamID,xdefault"`,
    export code: ErrCode `json:"Code" xml:"Code,xdefault"`,
    export cause: Error `json:"Cause" xml:"Cause,xdefault"`,
}

// errFromPeer is a sentinel error value for StreamError.Cause to
// indicate that the StreamError was sent from the peer over the wire
// and wasn't locally generated in the Transport.
let err_from_peer = errors::new("received from peer")

function stream_error(id: uint32, code: ErrCode) -> StreamError {
    return StreamError { stream_id: id, code: code }
}

export function (e: StreamError).error() -> string {
    if e.cause != nil {
        return fmt::sprintf("stream error: stream ID %d; %v; %v", e.stream_id, e.code, e.cause)
    }
    return fmt::sprintf("stream error: stream ID %d; %v", e.stream_id, e.code)
}

// 6.9.1 The Flow Control Window
// "If a sender receives a WINDOW_UPDATE that causes a flow control
// window to exceed this maximum it MUST terminate either the stream
// or the connection, as appropriate. For streams, [...]; for the
// connection, a GOAWAY frame with a FLOW_CONTROL_ERROR code."
struct GoAwayFlowError {
}

export function (self_recv: GoAwayFlowError).error() -> string {
    return "connection exceeded flow control window size"
}

// connError represents an HTTP/2 ConnectionError error code, along
// with a string (for debugging) explaining why.
//
// Errors of this type are only returned by the frame parser functions
// and converted into ConnectionError(Code), after stashing away
// the Reason into the Framer's errDetail field, accessible via
// the (*Framer).ErrorDetail method.
struct ConnError {
    export code: ErrCode `json:"Code" xml:"Code,xdefault"`,
    export reason: string `json:"Reason" xml:"Reason,xdefault"`,
}

export function (e: ConnError).error() -> string {
    return fmt::sprintf("http2: connection error: %v: %v", e.code, e.reason)
}

type PseudoHeaderError = string

export function (e: PseudoHeaderError).error() -> string {
    return fmt::sprintf("invalid pseudo-header %q", (e as string))
}

type DuplicatePseudoHeaderError = string

export function (e: DuplicatePseudoHeaderError).error() -> string {
    return fmt::sprintf("duplicate pseudo-header %q", (e as string))
}

type HeaderFieldNameError = string

export function (e: HeaderFieldNameError).error() -> string {
    return fmt::sprintf("invalid header field name %q", (e as string))
}

type HeaderFieldValueError = string

export function (e: HeaderFieldValueError).error() -> string {
    return fmt::sprintf("invalid header field value for %q", (e as string))
}

let err_mix_pseudo_header_types = errors::new("mix of request and response pseudo headers")
let err_pseudo_after_regular = errors::new("pseudo header field after regular")
