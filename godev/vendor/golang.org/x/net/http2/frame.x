// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module http2

import bytes
import encoding.binary
import errors
import fmt
import io
import log
import slices
import strings
import sync
import "golang.org/x/net/http/httpguts"
import "golang.org/x/net/http2/hpack"
import "golang.org/x/net/internal/httpsfv"

const FRAME_HEADER_LEN = 9

let pad_zeros = ([byte])::with_length(255)

// A FrameType is a registered frame type as defined in
// https://httpwg.org/specs/rfc7540.html#rfc.section.11.2 and other future
// RFCs.
export type FrameType = uint8

export const FRAME_DATA: FrameType = 0x0
export const FRAME_HEADERS: FrameType = 0x1
export const FRAME_PRIORITY: FrameType = 0x2
export const FRAME_RST_STREAM: FrameType = 0x3
export const FRAME_SETTINGS: FrameType = 0x4
export const FRAME_PUSH_PROMISE: FrameType = 0x5
export const FRAME_PING: FrameType = 0x6
export const FRAME_GO_AWAY: FrameType = 0x7
export const FRAME_WINDOW_UPDATE: FrameType = 0x8
export const FRAME_CONTINUATION: FrameType = 0x9
export const FRAME_PRIORITY_UPDATE: FrameType = 0x10

let frame_names = ([string]) { FRAME_DATA: "DATA", FRAME_HEADERS: "HEADERS", FRAME_PRIORITY: "PRIORITY", FRAME_RST_STREAM: "RST_STREAM", FRAME_SETTINGS: "SETTINGS", FRAME_PUSH_PROMISE: "PUSH_PROMISE", FRAME_PING: "PING", FRAME_GO_AWAY: "GOAWAY", FRAME_WINDOW_UPDATE: "WINDOW_UPDATE", FRAME_CONTINUATION: "CONTINUATION", FRAME_PRIORITY_UPDATE: "PRIORITY_UPDATE" }

export function (t: FrameType).string() -> string {
    if (t as integer) < frame_names.length() {
        return frame_names[t]
    }
    return fmt::sprintf("UNKNOWN_FRAME_TYPE_%d", t)
}

// Flags is a bitmask of HTTP/2 flags.
// The meaning of flags varies depending on the frame type.
export type Flags = uint8

// Has reports whether f contains all (0 or more) flags in v.
export function (f: Flags).has(v: Flags) -> boolean {
    return (f & v) == v
}

// Frame-specific FrameHeader flag bits.
// Data Frame
export const FLAG_DATA_END_STREAM: Flags = 0x1
export const FLAG_DATA_PADDED: Flags = 0x8
// Headers Frame
export const FLAG_HEADERS_END_STREAM: Flags = 0x1
export const FLAG_HEADERS_END_HEADERS: Flags = 0x4
export const FLAG_HEADERS_PADDED: Flags = 0x8
export const FLAG_HEADERS_PRIORITY: Flags = 0x20
// Settings Frame
export const FLAG_SETTINGS_ACK: Flags = 0x1
// Ping Frame
export const FLAG_PING_ACK: Flags = 0x1
// Continuation Frame
export const FLAG_CONTINUATION_END_HEADERS: Flags = 0x4
export const FLAG_PUSH_PROMISE_END_HEADERS: Flags = 0x4
export const FLAG_PUSH_PROMISE_PADDED: Flags = 0x8

let flag_name = ({FrameType: {Flags: string}}) { FRAME_DATA: ({Flags: string}) { FLAG_DATA_END_STREAM: "END_STREAM", FLAG_DATA_PADDED: "PADDED" }, FRAME_HEADERS: ({Flags: string}) { FLAG_HEADERS_END_STREAM: "END_STREAM", FLAG_HEADERS_END_HEADERS: "END_HEADERS", FLAG_HEADERS_PADDED: "PADDED", FLAG_HEADERS_PRIORITY: "PRIORITY" }, FRAME_SETTINGS: ({Flags: string}) { FLAG_SETTINGS_ACK: "ACK" }, FRAME_PING: ({Flags: string}) { FLAG_PING_ACK: "ACK" }, FRAME_CONTINUATION: ({Flags: string}) { FLAG_CONTINUATION_END_HEADERS: "END_HEADERS" }, FRAME_PUSH_PROMISE: ({Flags: string}) { FLAG_PUSH_PROMISE_END_HEADERS: "END_HEADERS", FLAG_PUSH_PROMISE_PADDED: "PADDED" } }

// a frameParser parses a frame given its FrameHeader and payload
// bytes. The length of payload will always equal fh.Length (which
// might be 0).
type FrameParser = (fc: &FrameCache, fh: FrameHeader, count_error: (string) -> unit, payload: [byte]) -> (Frame, Error)

let frame_parsers = ([FrameParser]) { FRAME_DATA: parse_data_frame, FRAME_HEADERS: parse_headers_frame, FRAME_PRIORITY: parse_priority_frame, FRAME_RST_STREAM: parse_rst_stream_frame, FRAME_SETTINGS: parse_settings_frame, FRAME_PUSH_PROMISE: parse_push_promise, FRAME_PING: parse_ping_frame, FRAME_GO_AWAY: parse_go_away_frame, FRAME_WINDOW_UPDATE: parse_window_update_frame, FRAME_CONTINUATION: parse_continuation_frame, FRAME_PRIORITY_UPDATE: parse_priority_update_frame }

function type_frame_parser(t: FrameType) -> FrameParser {
    if (t as integer) < frame_parsers.length() {
        {
            let f = frame_parsers[t]
            if f != nil {
                return f
            }
        }
    }
    return parse_unknown_frame
}

// A FrameHeader is the 9 byte header of all HTTP/2 frames.
//
// See https://httpwg.org/specs/rfc7540.html#FrameHeader
export struct FrameHeader {
    valid: boolean,
    export type: FrameType `json:"Type" xml:"Type,xdefault"`,
    export flags: Flags `json:"Flags" xml:"Flags,xdefault"`,
    export length: uint32 `json:"Length" xml:"Length,xdefault"`,
    export stream_id: uint32 `json:"StreamID" xml:"StreamID,xdefault"`,
}

// Header returns h. It exists so FrameHeaders can be embedded in other
// specific frame types and implement the Frame interface.
export function (h: FrameHeader).header() -> FrameHeader {
    return h
}

export function (h: FrameHeader).string() -> string {
    let buf: bytes::Buffer = bytes::Buffer {}
    buf.write_string("[FrameHeader ")
    h.write_debug(&buf)
    buf.write_byte(']')
    return buf.string()
}

function (h: FrameHeader).write_debug(buf: &bytes::Buffer) {
    buf.write_string(h.type.string())
    if h.flags != 0 {
        buf.write_string(" flags=")
        let mutable set = 0
        {
            let mutable i = (0 as uint8)
            while i < 8 {
                if (h.flags & (1 << i)) == 0 {
                    i += 1
                    continue
                }
                set += 1
                if set > 1 {
                    buf.write_byte('|')
                }
                let name = flag_name[h.type][((1 << i) as Flags)]
                if name != "" {
                    buf.write_string(name)
                } else {
                    fmt::fprintf(buf, "0x%x", 1 << i)
                }
                i += 1
            }
        }
    }
    if h.stream_id != 0 {
        fmt::fprintf(buf, " stream=%d", h.stream_id)
    }
    fmt::fprintf(buf, " len=%d", h.length)
}

function (h: &FrameHeader).check_valid() {
    if not h.valid {
        panic("Frame accessor called on non-owned Frame")
    }
}

function (mutable h: &FrameHeader).invalidate() {
    h.valid = false
}

// frame header bytes.
// Used only by ReadFrameHeader.
let fh_bytes = sync::Pool { new: function() -> any {
    let buf = ([byte])::with_length(FRAME_HEADER_LEN)
    return &buf
} }

function invalid_http1_looking_frame_header() -> FrameHeader {
    let (fh, _) = read_frame_header_1(([byte])::with_length(FRAME_HEADER_LEN), strings::new_reader("HTTP/1.1 "))
    return fh
}

// ReadFrameHeader reads 9 bytes from r and returns a FrameHeader.
// Most users should use Framer.ReadFrame instead.
export function read_frame_header(r: io::Reader) -> (FrameHeader, Error) {
    let bufp = assert_as<&[byte]>(fh_bytes.get())
    defer fh_bytes.put(bufp)
    return read_frame_header_1(*bufp, r)
}

function read_frame_header_1(buf: [byte], r: io::Reader) -> (FrameHeader, Error) {
    let (_, err) = io::read_full(r, buf[..<FRAME_HEADER_LEN])
    if err != nil {
        return (FrameHeader {}, err)
    }
    return (FrameHeader { length: (((buf[0] as uint32) << 16) | ((buf[1] as uint32) << 8) | (buf[2] as uint32)), type: (buf[3] as FrameType), flags: (buf[4] as Flags), stream_id: binary::big_endian.uint32(buf[5..]) & ((1 << 31) - 1), valid: true }, nil)
}

// A Frame is the base interface implemented by all frame types.
// Callers will generally type-assert the specific frame type:
// *HeadersFrame, *SettingsFrame, *WindowUpdateFrame, etc.
//
// Frames are only valid until the next call to Framer.ReadFrame.
export interface Frame {
    function header() -> FrameHeader
    private function invalidate()
}

// A Framer reads and writes Frames.
export struct Framer {
    r: io::Reader,
    last_frame: Frame,
    err_detail: Error,
    count_error: (err_token: string) -> unit,
    last_header_stream: uint32,
    last_frame_type: FrameType,
    max_read_size: uint32,
    header_buf: [byte; FRAME_HEADER_LEN],
    get_read_buf: (size: uint32) -> [byte],
    read_buf: [byte],
    max_write_size: uint32,
    w: io::Writer,
    wbuf: [byte],
    export allow_illegal_writes: boolean `json:"AllowIllegalWrites" xml:"AllowIllegalWrites,xdefault"`,
    export allow_illegal_reads: boolean `json:"AllowIllegalReads" xml:"AllowIllegalReads,xdefault"`,
    export read_meta_headers: &hpack::Decoder `json:"ReadMetaHeaders" xml:"ReadMetaHeaders,xdefault"`,
    export max_header_list_size: uint32 `json:"MaxHeaderListSize" xml:"MaxHeaderListSize,xdefault"`,
    log_reads: boolean,
    log_writes: boolean,
    debug_framer: &Framer,
    debug_framer_buf: &bytes::Buffer,
    debug_read_loggerf: (string, [any]...) -> unit,
    debug_write_loggerf: (string, [any]...) -> unit,
    frame_cache: &FrameCache,
}

function (fr: &Framer).max_header_list_size_1() -> uint32 {
    if fr.max_header_list_size == 0 {
        return 16 << 20
    }
    return fr.max_header_list_size
}

function (mutable f: &Framer).start_write(ftype: FrameType, flags: Flags, stream_id: uint32) {
    f.wbuf = f.wbuf[..<0].appending_all([0, 0, 0, (ftype as byte), (flags as byte), ((stream_id >> 24) as byte), ((stream_id >> 16) as byte), ((stream_id >> 8) as byte), (stream_id as byte)])
}

function (f: &Framer).end_write() -> Error {
    let length = f.wbuf.length() - FRAME_HEADER_LEN
    if length >= (1 << 24) {
        return err_frame_too_large
    }
    _ = f.wbuf[..<0].appending_all([((length >> 16) as byte), ((length >> 8) as byte), (length as byte)])
    if f.log_writes {
        f.log_write()
    }
    let (n, mutable err) = f.w.write(f.wbuf)
    if (err == nil) and (n != f.wbuf.length()) {
        err = io::err_short_write
    }
    return err
}

function (mutable f: &Framer).log_write() {
    if f.debug_framer == nil {
        f.debug_framer_buf = &bytes::Buffer {}
        f.debug_framer = new_framer(nil, f.debug_framer_buf)
        f.debug_framer.log_reads = false
        f.debug_framer.allow_illegal_reads = true
    }
    f.debug_framer_buf.write(f.wbuf)
    let (fr, err) = f.debug_framer.read_frame()
    if err != nil {
        f.debug_write_loggerf("http2: Framer %p: failed to decode just-written frame", f)
        return
    }
    f.debug_write_loggerf("http2: Framer %p: wrote %v", f, summarize_frame(fr))
}

function (mutable f: &Framer).write_byte(v: byte) {
    f.wbuf = f.wbuf.appending(v)
}

function (mutable f: &Framer).write_bytes(v: [byte]) {
    f.wbuf = f.wbuf.extend(v)
}

function (mutable f: &Framer).write_uint16(v: uint16) {
    f.wbuf = f.wbuf.appending_all([((v >> 8) as byte), (v as byte)])
}

function (mutable f: &Framer).write_uint32(v: uint32) {
    f.wbuf = f.wbuf.appending_all([((v >> 24) as byte), ((v >> 16) as byte), ((v >> 8) as byte), (v as byte)])
}

const MIN_MAX_FRAME_SIZE = 1 << 14
const MAX_FRAME_SIZE = (1 << 24) - 1

// SetReuseFrames allows the Framer to reuse Frames.
// If called on a Framer, Frames returned by calls to ReadFrame are only
// valid until the next call to ReadFrame.
export function (mutable fr: &Framer).set_reuse_frames() {
    if fr.frame_cache != nil {
        return
    }
    fr.frame_cache = &FrameCache {}
}

struct FrameCache {
    data_frame: DataFrame,
}

function (fc: &FrameCache).get_data_frame() -> &DataFrame {
    if fc == nil {
        return &DataFrame {}
    }
    return &fc.data_frame
}

// NewFramer returns a Framer that writes frames to w and reads them from r.
export function new_framer(w: io::Writer, r: io::Reader) -> &Framer {
    let mutable fr = &Framer { w: w, r: r, count_error: function(_: string) {
    }, log_reads: log_frame_reads, log_writes: log_frame_writes, debug_read_loggerf: log::printf, debug_write_loggerf: log::printf }
    fr.get_read_buf = function(size: uint32) -> [byte] {
        if fr.read_buf.capacity() >= (size as integer) {
            return fr.read_buf[..<size]
        }
        fr.read_buf = ([byte])::with_length(size)
        return fr.read_buf
    }
    fr.set_max_read_frame_size(MAX_FRAME_SIZE)
    return fr
}

// SetMaxReadFrameSize sets the maximum size of a frame
// that will be read by a subsequent call to ReadFrame.
// It is the caller's responsibility to advertise this
// limit with a SETTINGS frame.
export function (mutable fr: &Framer).set_max_read_frame_size(mutable v: uint32) {
    if v > MAX_FRAME_SIZE {
        v = MAX_FRAME_SIZE
    }
    fr.max_read_size = v
}

// ErrorDetail returns a more detailed error of the last error
// returned by Framer.ReadFrame. For instance, if ReadFrame
// returns a StreamError with code PROTOCOL_ERROR, ErrorDetail
// will say exactly what was invalid. ErrorDetail is not guaranteed
// to return a non-nil value and like the rest of the http2 package,
// its return value is not protected by an API compatibility promise.
// ErrorDetail is reset after the next call to ReadFrame.
export function (fr: &Framer).error_detail() -> Error {
    return fr.err_detail
}

// ErrFrameTooLarge is returned from Framer.ReadFrame when the peer
// sends a frame that is larger than declared with SetMaxReadFrameSize.
export let err_frame_too_large = errors::new("http2: frame too large")

// terminalReadFrameError reports whether err is an unrecoverable
// error from ReadFrame and no other frames should be read.
function terminal_read_frame_error(err: Error) -> boolean {
    {
        let (_, ok) = try_as<StreamError>(err)
        if ok {
            return false
        }
    }
    return err != nil
}

// ReadFrameHeader reads the header of the next frame.
// It reads the 9-byte fixed frame header, and does not read any portion of the
// frame payload. The caller is responsible for consuming the payload, either
// with ReadFrameForHeader or directly from the Framer's io.Reader.
//
// If the frame is larger than previously set with SetMaxReadFrameSize, it
// returns the frame header and ErrFrameTooLarge.
//
// If the returned FrameHeader.StreamID is non-zero, it indicates the stream
// responsible for the error.
export function (mutable fr: &Framer).read_frame_header() -> (FrameHeader, Error) {
    fr.err_detail = nil
    let (fh, err) = read_frame_header_1(fr.header_buf[..], fr.r)
    if err != nil {
        return (fh, err)
    }
    if fh.length > fr.max_read_size {
        if fh == invalid_http1_looking_frame_header() {
            return (fh, fmt::errorf("http2: failed reading the frame payload: %w, note that the frame header looked like an HTTP/1.1 header", err_frame_too_large))
        }
        return (fh, err_frame_too_large)
    }
    {
        let err_1 = fr.check_frame_order(fh)
        if err_1 != nil {
            return (fh, err_1)
        }
    }
    return (fh, nil)
}

// ReadFrameForHeader reads the payload for the frame with the given FrameHeader.
//
// It behaves identically to ReadFrame, other than not checking the maximum
// frame size.
export function (mutable fr: &Framer).read_frame_for_header(fh: FrameHeader) -> (Frame, Error) {
    if fr.last_frame != nil {
        fr.last_frame.invalidate()
    }
    let payload = fr.get_read_buf(fh.length)
    {
        let (_, err) = io::read_full(fr.r, payload)
        if err != nil {
            if fh == invalid_http1_looking_frame_header() {
                return (nil, fmt::errorf("http2: failed reading the frame payload: %w, note that the frame header looked like an HTTP/1.1 header", err))
            }
            return (nil, err)
        }
    }
    let (f, err_1) = type_frame_parser(fh.type)(fr.frame_cache, fh, fr.count_error, payload)
    if err_1 != nil {
        {
            let (ce, ok) = try_as<ConnError>(err_1)
            if ok {
                return (nil, fr.conn_error(ce.code, ce.reason))
            }
        }
        return (nil, err_1)
    }
    fr.last_frame = f
    if fr.log_reads {
        fr.debug_read_loggerf("http2: Framer %p: read %v", fr, summarize_frame(f))
    }
    if (fh.type == FRAME_HEADERS) and (fr.read_meta_headers != nil) {
        return fr.read_meta_frame(assert_as<&HeadersFrame>(f))
    }
    return (f, nil)
}

// ReadFrame reads a single frame. The returned Frame is only valid
// until the next call to ReadFrame or ReadFrameBodyForHeader.
//
// If the frame is larger than previously set with SetMaxReadFrameSize, the
// returned error is ErrFrameTooLarge. Other errors may be of type
// ConnectionError, StreamError, or anything else from the underlying
// reader.
//
// If ReadFrame returns an error and a non-nil Frame, the Frame's StreamID
// indicates the stream responsible for the error.
export function (fr: &Framer).read_frame() -> (Frame, Error) {
    let (fh, err) = fr.read_frame_header()
    if err != nil {
        return (nil, err)
    }
    return fr.read_frame_for_header(fh)
}

// connError returns ConnectionError(code) but first
// stashes away a public reason to the caller can optionally relay it
// to the peer before hanging up on them. This might help others debug
// their implementations.
function (mutable fr: &Framer).conn_error(code: ErrCode, reason: string) -> Error {
    fr.err_detail = errors::new(reason)
    return (code as ConnectionError)
}

// checkFrameOrder reports an error if f is an invalid frame to return
// next from ReadFrame. Mostly it checks whether HEADERS and
// CONTINUATION frames are contiguous.
function (mutable fr: &Framer).check_frame_order(fh: FrameHeader) -> Error {
    let last_type = fr.last_frame_type
    fr.last_frame_type = fh.type
    if fr.allow_illegal_reads {
        return nil
    }
    if fr.last_header_stream != 0 {
        if fh.type != FRAME_CONTINUATION {
            return fr.conn_error(ERR_CODE_PROTOCOL, fmt::sprintf("got %s for stream %d; expected CONTINUATION following %s for stream %d", fh.type, fh.stream_id, last_type, fr.last_header_stream))
        }
        if fh.stream_id != fr.last_header_stream {
            return fr.conn_error(ERR_CODE_PROTOCOL, fmt::sprintf("got CONTINUATION for stream %d; expected stream %d", fh.stream_id, fr.last_header_stream))
        }
    } else if fh.type == FRAME_CONTINUATION {
        return fr.conn_error(ERR_CODE_PROTOCOL, fmt::sprintf("unexpected CONTINUATION for stream %d", fh.stream_id))
    }
    when fh.type is {
        FRAME_HEADERS | FRAME_CONTINUATION => {
            if fh.flags.has(FLAG_HEADERS_END_HEADERS) {
                fr.last_header_stream = 0
            } else {
                fr.last_header_stream = fh.stream_id
            }
        }
    }
    return nil
}

// A DataFrame conveys arbitrary, variable-length sequences of octets
// associated with a stream.
// See https://httpwg.org/specs/rfc7540.html#rfc.section.6.1
export struct DataFrame {
    export FrameHeader,
    data_field: [byte],
}

export function (f: &DataFrame).stream_ended() -> boolean {
    return f.FrameHeader.flags.has(FLAG_DATA_END_STREAM)
}

// Data returns the frame's data octets, not including any padding
// size byte or padding suffix bytes.
// The caller must not retain the returned memory past the next
// call to ReadFrame.
export function (f: &DataFrame).data() -> [byte] {
    f.check_valid()
    return f.data_field
}

function parse_data_frame(fc: &FrameCache, fh: FrameHeader, count_error: (string) -> unit, mutable payload: [byte]) -> (Frame, Error) {
    if fh.stream_id == 0 {
        count_error("frame_data_stream_0")
        return (nil, ConnError { code: ERR_CODE_PROTOCOL, reason: "DATA frame with stream ID 0" })
    }
    let mutable f = fc.get_data_frame()
    f.FrameHeader = fh
    let mutable pad_size: byte = 0
    if fh.flags.has(FLAG_DATA_PADDED) {
        let mutable err: Error = nil
        (payload, pad_size, err) = read_byte(payload)
        if err != nil {
            count_error("frame_data_pad_byte_short")
            return (nil, err)
        }
    }
    if (pad_size as integer) > payload.length() {
        count_error("frame_data_pad_too_big")
        return (nil, ConnError { code: ERR_CODE_PROTOCOL, reason: "pad size larger than data payload" })
    }
    f.data_field = payload[..<payload.length() - (pad_size as integer)]
    return (f, nil)
}

let err_stream_id = errors::new("invalid stream ID")
let err_dep_stream_id = errors::new("invalid dependent stream ID")
let err_pad_length = errors::new("pad length too large")
let err_pad_bytes = errors::new("padding bytes must all be zeros unless AllowIllegalWrites is enabled")

function valid_stream_id_or_zero(stream_id: uint32) -> boolean {
    return (stream_id & (1 << 31)) == 0
}

function valid_stream_id(stream_id: uint32) -> boolean {
    return (stream_id != 0) and ((stream_id & (1 << 31)) == 0)
}

// WriteData writes a DATA frame.
//
// It will perform exactly one Write to the underlying Writer.
// It is the caller's responsibility not to violate the maximum frame size
// and to not call other Write methods concurrently.
export function (f: &Framer).write_data(stream_id: uint32, end_stream: boolean, data: [byte]) -> Error {
    return f.write_data_padded(stream_id, end_stream, data, nil)
}

// WriteDataPadded writes a DATA frame with optional padding.
//
// If pad is nil, the padding bit is not sent.
// The length of pad must not exceed 255 bytes.
// The bytes of pad must all be zero, unless f.AllowIllegalWrites is set.
//
// It will perform exactly one Write to the underlying Writer.
// It is the caller's responsibility not to violate the maximum frame size
// and to not call other Write methods concurrently.
export function (f: &Framer).write_data_padded(stream_id: uint32, end_stream: boolean, data: [byte], pad: [byte]) -> Error {
    {
        let err = f.start_write_data_padded(stream_id, end_stream, data, pad)
        if err != nil {
            return err
        }
    }
    return f.end_write()
}

// startWriteDataPadded is WriteDataPadded, but only writes the frame to the Framer's internal buffer.
// The caller should call endWrite to flush the frame to the underlying writer.
function (mutable f: &Framer).start_write_data_padded(stream_id: uint32, end_stream: boolean, data: [byte], pad: [byte]) -> Error {
    if not valid_stream_id(stream_id) and not f.allow_illegal_writes {
        return err_stream_id
    }
    if pad.length() > 0 {
        if pad.length() > 255 {
            return err_pad_length
        }
        if not f.allow_illegal_writes {
            for b in pad {
                if b != 0 {
                    return err_pad_bytes
                }
            }
        }
    }
    let mutable flags: Flags = 0
    if end_stream {
        flags |= FLAG_DATA_END_STREAM
    }
    if pad != nil {
        flags |= FLAG_DATA_PADDED
    }
    f.start_write(FRAME_DATA, flags, stream_id)
    if pad != nil {
        f.wbuf = f.wbuf.appending((pad.length() as byte))
    }
    f.wbuf = f.wbuf.extend(data)
    f.wbuf = f.wbuf.extend(pad)
    return nil
}

// A SettingsFrame conveys configuration parameters that affect how
// endpoints communicate, such as preferences and constraints on peer
// behavior.
//
// See https://httpwg.org/specs/rfc7540.html#SETTINGS
export struct SettingsFrame {
    export FrameHeader,
    p: [byte],
}

function parse_settings_frame(_: &FrameCache, fh: FrameHeader, count_error: (string) -> unit, p: [byte]) -> (Frame, Error) {
    if fh.flags.has(FLAG_SETTINGS_ACK) and (fh.length > 0) {
        count_error("frame_settings_ack_with_length")
        return (nil, (ERR_CODE_FRAME_SIZE as ConnectionError))
    }
    if fh.stream_id != 0 {
        count_error("frame_settings_has_stream")
        return (nil, (ERR_CODE_PROTOCOL as ConnectionError))
    }
    if (p.length() % 6) != 0 {
        count_error("frame_settings_mod_6")
        return (nil, (ERR_CODE_FRAME_SIZE as ConnectionError))
    }
    let f = &SettingsFrame { FrameHeader: fh, p: p }
    {
        let (v, ok) = f.value(SETTING_INITIAL_WINDOW_SIZE)
        if ok and (v > ((1 << 31) - 1)) {
            count_error("frame_settings_window_size_too_big")
            return (nil, (ERR_CODE_FLOW_CONTROL as ConnectionError))
        }
    }
    return (f, nil)
}

export function (f: &SettingsFrame).is_ack() -> boolean {
    return f.FrameHeader.flags.has(FLAG_SETTINGS_ACK)
}

export function (f: &SettingsFrame).value(id: SettingID) -> (uint32, boolean) {
    f.check_valid()
    {
        let mutable i = 0
        while i < f.num_settings() {
            {
                let s = f.setting(i)
                if s.id == id {
                    return (s.val, true)
                }
            }
            i += 1
        }
    }
    return (0, false)
}

// Setting returns the setting from the frame at the given 0-based index.
// The index must be >= 0 and less than f.NumSettings().
export function (f: &SettingsFrame).setting(i: integer) -> Setting {
    let buf = f.p
    return Setting { id: (binary::big_endian.uint16(buf[i * 6..<(i * 6) + 2]) as SettingID), val: binary::big_endian.uint32(buf[(i * 6) + 2..<(i * 6) + 6]) }
}

export function (f: &SettingsFrame).num_settings() -> integer {
    return f.p.length() / 6
}

// HasDuplicates reports whether f contains any duplicate setting IDs.
export function (f: &SettingsFrame).has_duplicates() -> boolean {
    let num = f.num_settings()
    if num == 0 {
        return false
    }
    if num < 10 {
        {
            let mutable i = 0
            while i < num {
                let idi = f.setting(i).id
                {
                    let mutable j = i + 1
                    while j < num {
                        let idj = f.setting(j).id
                        if idi == idj {
                            return true
                        }
                        j += 1
                    }
                }
                i += 1
            }
        }
        return false
    }
    let mutable seen = ({SettingID: boolean})::new()
    {
        let mutable i_1 = 0
        while i_1 < num {
            let id = f.setting(i_1).id
            if seen[id] {
                return true
            }
            seen[id] = true
            i_1 += 1
        }
    }
    return false
}

// ForeachSetting runs fn for each setting.
// It stops and returns the first error.
export function (f: &SettingsFrame).foreach_setting(fn: (Setting) -> Error) -> Error {
    f.check_valid()
    {
        let mutable i = 0
        while i < f.num_settings() {
            {
                let err = fn(f.setting(i))
                if err != nil {
                    return err
                }
            }
            i += 1
        }
    }
    return nil
}

// WriteSettings writes a SETTINGS frame with zero or more settings
// specified and the ACK bit not set.
//
// It will perform exactly one Write to the underlying Writer.
// It is the caller's responsibility to not call other Write methods concurrently.
export function (f: &Framer).write_settings(settings: [Setting]...) -> Error {
    f.start_write(FRAME_SETTINGS, 0, 0)
    for s in settings {
        f.write_uint16((s.id as uint16))
        f.write_uint32(s.val)
    }
    return f.end_write()
}

// WriteSettingsAck writes an empty SETTINGS frame with the ACK bit set.
//
// It will perform exactly one Write to the underlying Writer.
// It is the caller's responsibility to not call other Write methods concurrently.
export function (f: &Framer).write_settings_ack() -> Error {
    f.start_write(FRAME_SETTINGS, FLAG_SETTINGS_ACK, 0)
    return f.end_write()
}

// A PingFrame is a mechanism for measuring a minimal round trip time
// from the sender, as well as determining whether an idle connection
// is still functional.
// See https://httpwg.org/specs/rfc7540.html#rfc.section.6.7
export struct PingFrame {
    export FrameHeader,
    export data: [byte; 8] `json:"Data" xml:"Data,xdefault"`,
}

export function (f: &PingFrame).is_ack() -> boolean {
    return f.flags.has(FLAG_PING_ACK)
}

function parse_ping_frame(_: &FrameCache, fh: FrameHeader, count_error: (string) -> unit, payload: [byte]) -> (Frame, Error) {
    if payload.length() != 8 {
        count_error("frame_ping_length")
        return (nil, (ERR_CODE_FRAME_SIZE as ConnectionError))
    }
    if fh.stream_id != 0 {
        count_error("frame_ping_has_stream")
        return (nil, (ERR_CODE_PROTOCOL as ConnectionError))
    }
    let f = &PingFrame { FrameHeader: fh }
    f.data[..].copy_from(payload)
    return (f, nil)
}

export function (f: &Framer).write_ping(ack: boolean, data: [byte; 8]) -> Error {
    let mutable flags: Flags = 0
    if ack {
        flags = FLAG_PING_ACK
    }
    f.start_write(FRAME_PING, flags, 0)
    f.write_bytes(data[..])
    return f.end_write()
}

// A GoAwayFrame informs the remote peer to stop creating streams on this connection.
// See https://httpwg.org/specs/rfc7540.html#rfc.section.6.8
export struct GoAwayFrame {
    export FrameHeader,
    export last_stream_id: uint32 `json:"LastStreamID" xml:"LastStreamID,xdefault"`,
    export err_code: ErrCode `json:"ErrCode" xml:"ErrCode,xdefault"`,
    debug_data_field: [byte],
}

// DebugData returns any debug data in the GOAWAY frame. Its contents
// are not defined.
// The caller must not retain the returned memory past the next
// call to ReadFrame.
export function (f: &GoAwayFrame).debug_data() -> [byte] {
    f.check_valid()
    return f.debug_data_field
}

function parse_go_away_frame(_: &FrameCache, fh: FrameHeader, count_error: (string) -> unit, p: [byte]) -> (Frame, Error) {
    if fh.stream_id != 0 {
        count_error("frame_goaway_has_stream")
        return (nil, (ERR_CODE_PROTOCOL as ConnectionError))
    }
    if p.length() < 8 {
        count_error("frame_goaway_short")
        return (nil, (ERR_CODE_FRAME_SIZE as ConnectionError))
    }
    return (&GoAwayFrame { FrameHeader: fh, last_stream_id: binary::big_endian.uint32(p[..<4]) & ((1 << 31) - 1), err_code: (binary::big_endian.uint32(p[4..<8]) as ErrCode), debug_data_field: p[8..] }, nil)
}

export function (f: &Framer).write_go_away(max_stream_id: uint32, code: ErrCode, debug_data: [byte]) -> Error {
    f.start_write(FRAME_GO_AWAY, 0, 0)
    f.write_uint32(max_stream_id & ((1 << 31) - 1))
    f.write_uint32((code as uint32))
    f.write_bytes(debug_data)
    return f.end_write()
}

// An UnknownFrame is the frame type returned when the frame type is unknown
// or no specific frame type parser exists.
export struct UnknownFrame {
    export FrameHeader,
    p: [byte],
}

// Payload returns the frame's payload (after the header).  It is not
// valid to call this method after a subsequent call to
// Framer.ReadFrame, nor is it valid to retain the returned slice.
// The memory is owned by the Framer and is invalidated when the next
// frame is read.
export function (f: &UnknownFrame).payload() -> [byte] {
    f.check_valid()
    return f.p
}

function parse_unknown_frame(_: &FrameCache, fh: FrameHeader, count_error: (string) -> unit, p: [byte]) -> (Frame, Error) {
    return (&UnknownFrame { FrameHeader: fh, p: p }, nil)
}

// A WindowUpdateFrame is used to implement flow control.
// See https://httpwg.org/specs/rfc7540.html#rfc.section.6.9
export struct WindowUpdateFrame {
    export FrameHeader,
    export increment: uint32 `json:"Increment" xml:"Increment,xdefault"`,
}

function parse_window_update_frame(_: &FrameCache, fh: FrameHeader, count_error: (string) -> unit, p: [byte]) -> (Frame, Error) {
    if p.length() != 4 {
        count_error("frame_windowupdate_bad_len")
        return (nil, (ERR_CODE_FRAME_SIZE as ConnectionError))
    }
    let inc = binary::big_endian.uint32(p[..<4]) & 0x7fffffff
    if inc == 0 {
        if fh.stream_id == 0 {
            count_error("frame_windowupdate_zero_inc_conn")
            return (nil, (ERR_CODE_PROTOCOL as ConnectionError))
        }
        count_error("frame_windowupdate_zero_inc_stream")
        return (nil, stream_error(fh.stream_id, ERR_CODE_PROTOCOL))
    }
    return (&WindowUpdateFrame { FrameHeader: fh, increment: inc }, nil)
}

// WriteWindowUpdate writes a WINDOW_UPDATE frame.
// The increment value must be between 1 and 2,147,483,647, inclusive.
// If the Stream ID is zero, the window update applies to the
// connection as a whole.
export function (f: &Framer).write_window_update(stream_id: uint32, incr: uint32) -> Error {
    if ((incr < 1) or (incr > 2147483647)) and not f.allow_illegal_writes {
        return errors::new("illegal window increment value")
    }
    f.start_write(FRAME_WINDOW_UPDATE, 0, stream_id)
    f.write_uint32(incr)
    return f.end_write()
}

// A HeadersFrame is used to open a stream and additionally carries a
// header block fragment.
export struct HeadersFrame {
    export FrameHeader,
    export priority: PriorityParam `json:"Priority" xml:"Priority,xdefault"`,
    header_frag_buf: [byte],
}

export function (f: &HeadersFrame).header_block_fragment() -> [byte] {
    f.check_valid()
    return f.header_frag_buf
}

export function (f: &HeadersFrame).headers_ended() -> boolean {
    return f.FrameHeader.flags.has(FLAG_HEADERS_END_HEADERS)
}

export function (f: &HeadersFrame).stream_ended() -> boolean {
    return f.FrameHeader.flags.has(FLAG_HEADERS_END_STREAM)
}

export function (f: &HeadersFrame).has_priority() -> boolean {
    return f.FrameHeader.flags.has(FLAG_HEADERS_PRIORITY)
}

function parse_headers_frame(_: &FrameCache, fh: FrameHeader, count_error: (string) -> unit, mutable p: [byte]) -> (Frame, Error) {
    let mutable err: Error = nil
    _ = err
    let mutable hf = &HeadersFrame { FrameHeader: fh }
    if fh.stream_id == 0 {
        count_error("frame_headers_zero_stream")
        return (nil, ConnError { code: ERR_CODE_PROTOCOL, reason: "HEADERS frame with stream ID 0" })
    }
    let mutable pad_length: uint8 = 0
    if fh.flags.has(FLAG_HEADERS_PADDED) {
        {
            (p, pad_length, err) = read_byte(p)
            if err != nil {
                count_error("frame_headers_pad_short")
                return (nil, err)
            }
        }
    }
    if fh.flags.has(FLAG_HEADERS_PRIORITY) {
        let mutable v: uint32 = 0
        (p, v, err) = read_uint32(p)
        if err != nil {
            count_error("frame_headers_prio_short")
            return (nil, err)
        }
        hf.priority.stream_dep = v & 0x7fffffff
        hf.priority.exclusive = (v != hf.priority.stream_dep)
        (p, hf.priority.weight, err) = read_byte(p)
        if err != nil {
            count_error("frame_headers_prio_weight_short")
            return (nil, err)
        }
    }
    if (p.length() - (pad_length as integer)) < 0 {
        count_error("frame_headers_pad_too_big")
        return (nil, stream_error(fh.stream_id, ERR_CODE_PROTOCOL))
    }
    hf.header_frag_buf = p[..<p.length() - (pad_length as integer)]
    return (hf, nil)
}

// HeadersFrameParam are the parameters for writing a HEADERS frame.
export struct HeadersFrameParam {
    export stream_id: uint32 `json:"StreamID" xml:"StreamID,xdefault"`,
    export block_fragment: [byte] `json:"BlockFragment" xml:"BlockFragment,xdefault"`,
    export end_stream: boolean `json:"EndStream" xml:"EndStream,xdefault"`,
    export end_headers: boolean `json:"EndHeaders" xml:"EndHeaders,xdefault"`,
    export pad_length: uint8 `json:"PadLength" xml:"PadLength,xdefault"`,
    export priority: PriorityParam `json:"Priority" xml:"Priority,xdefault"`,
}

// WriteHeaders writes a single HEADERS frame.
//
// This is a low-level header writing method. Encoding headers and
// splitting them into any necessary CONTINUATION frames is handled
// elsewhere.
//
// It will perform exactly one Write to the underlying Writer.
// It is the caller's responsibility to not call other Write methods concurrently.
export function (mutable f: &Framer).write_headers(p: HeadersFrameParam) -> Error {
    if not valid_stream_id(p.stream_id) and not f.allow_illegal_writes {
        return err_stream_id
    }
    let mutable flags: Flags = 0
    if p.pad_length != 0 {
        flags |= FLAG_HEADERS_PADDED
    }
    if p.end_stream {
        flags |= FLAG_HEADERS_END_STREAM
    }
    if p.end_headers {
        flags |= FLAG_HEADERS_END_HEADERS
    }
    if not p.priority.is_zero() {
        flags |= FLAG_HEADERS_PRIORITY
    }
    f.start_write(FRAME_HEADERS, flags, p.stream_id)
    if p.pad_length != 0 {
        f.write_byte(p.pad_length)
    }
    if not p.priority.is_zero() {
        let mutable v = p.priority.stream_dep
        if not valid_stream_id_or_zero(v) and not f.allow_illegal_writes {
            return err_dep_stream_id
        }
        if p.priority.exclusive {
            v |= 1 << 31
        }
        f.write_uint32(v)
        f.write_byte(p.priority.weight)
    }
    f.wbuf = f.wbuf.extend(p.block_fragment)
    f.wbuf = f.wbuf.extend(pad_zeros[..<p.pad_length])
    return f.end_write()
}

// A PriorityFrame specifies the sender-advised priority of a stream.
// See https://httpwg.org/specs/rfc7540.html#rfc.section.6.3
export struct PriorityFrame {
    export FrameHeader,
    export PriorityParam,
}

// defaultRFC9218Priority determines what priority we should use as the default
// value.
//
// According to RFC 9218, by default, streams should be given an urgency of 3
// and should be non-incremental. However, making streams non-incremental by
// default would be a huge change to our historical behavior where we would
// round-robin writes across streams. When streams are non-incremental, we
// would process streams of the same urgency one-by-one to completion instead.
//
// To avoid such a sudden change which might break some HTTP/2 users, this
// function allows the caller to specify whether they can actually use the
// default value as specified in RFC 9218. If not, this function will return a
// priority value where streams are incremental by default instead: effectively
// a round-robin between stream of the same urgency.
//
// As an example, a server might not be able to use the RFC 9218 default value
// when it's not sure that the client it is serving is aware of RFC 9218.
function default_rfc9218_priority(can_use_default: boolean) -> PriorityParam {
    if can_use_default {
        return PriorityParam { urgency: 3, incremental: 0 }
    }
    return PriorityParam { urgency: 3, incremental: 1 }
}

// PriorityParam are the stream prioritization parameters.
export struct PriorityParam {
    export stream_dep: uint32 `json:"StreamDep" xml:"StreamDep,xdefault"`,
    export exclusive: boolean `json:"Exclusive" xml:"Exclusive,xdefault"`,
    export weight: uint8 `json:"Weight" xml:"Weight,xdefault"`,
    urgency: uint8,
    incremental: uint8,
}

export function (p: PriorityParam).is_zero() -> boolean {
    return p == PriorityParam {}
}

function parse_priority_frame(_: &FrameCache, fh: FrameHeader, count_error: (string) -> unit, payload: [byte]) -> (Frame, Error) {
    if fh.stream_id == 0 {
        count_error("frame_priority_zero_stream")
        return (nil, ConnError { code: ERR_CODE_PROTOCOL, reason: "PRIORITY frame with stream ID 0" })
    }
    if payload.length() != 5 {
        count_error("frame_priority_bad_length")
        return (nil, ConnError { code: ERR_CODE_FRAME_SIZE, reason: fmt::sprintf("PRIORITY frame payload size was %d; want 5", payload.length()) })
    }
    let v = binary::big_endian.uint32(payload[..<4])
    let stream_id = v & 0x7fffffff
    return (&PriorityFrame { FrameHeader: fh, PriorityParam: PriorityParam { weight: payload[4], stream_dep: stream_id, exclusive: stream_id != v } }, nil)
}

// WritePriority writes a PRIORITY frame.
//
// It will perform exactly one Write to the underlying Writer.
// It is the caller's responsibility to not call other Write methods concurrently.
export function (f: &Framer).write_priority(stream_id: uint32, p: PriorityParam) -> Error {
    if not valid_stream_id(stream_id) and not f.allow_illegal_writes {
        return err_stream_id
    }
    if not valid_stream_id_or_zero(p.stream_dep) {
        return err_dep_stream_id
    }
    f.start_write(FRAME_PRIORITY, 0, stream_id)
    let mutable v = p.stream_dep
    if p.exclusive {
        v |= 1 << 31
    }
    f.write_uint32(v)
    f.write_byte(p.weight)
    return f.end_write()
}

// PriorityUpdateFrame is a PRIORITY_UPDATE frame as described in
// https://www.rfc-editor.org/rfc/rfc9218.html#name-the-priority_update-frame.
export struct PriorityUpdateFrame {
    export FrameHeader,
    export priority: string `json:"Priority" xml:"Priority,xdefault"`,
    export prioritized_stream_id: uint32 `json:"PrioritizedStreamID" xml:"PrioritizedStreamID,xdefault"`,
}

function parse_rfc9218_priority(s: string, can_use_default: boolean) -> (PriorityParam, boolean) {
    let mutable p: PriorityParam = PriorityParam {}
    _ = p
    let mutable ok: boolean = false
    _ = ok
    p = default_rfc9218_priority(can_use_default)
    ok = httpsfv::parse_dictionary(s, function(key: string, val: string, _: string) {
        when key is {
            "u" => {
                {
                    let (u, ok_1) = httpsfv::parse_integer(val)
                    if ok_1 and (u >= 0) and (u <= 7) {
                        p.urgency = (u as uint8)
                    }
                }
            }
            "i" => {
                {
                    let (i, ok_2) = httpsfv::parse_boolean(val)
                    if ok_2 {
                        if i {
                            p.incremental = 1
                        } else {
                            p.incremental = 0
                        }
                    }
                }
            }
        }
    })
    if not ok {
        return (default_rfc9218_priority(can_use_default), ok)
    }
    return (p, true)
}

function parse_priority_update_frame(_: &FrameCache, fh: FrameHeader, count_error: (string) -> unit, payload: [byte]) -> (Frame, Error) {
    if fh.stream_id != 0 {
        count_error("frame_priority_update_non_zero_stream")
        return (nil, ConnError { code: ERR_CODE_PROTOCOL, reason: "PRIORITY_UPDATE frame with non-zero stream ID" })
    }
    if payload.length() < 4 {
        count_error("frame_priority_update_bad_length")
        return (nil, ConnError { code: ERR_CODE_FRAME_SIZE, reason: fmt::sprintf("PRIORITY_UPDATE frame payload size was %d; want at least 4", payload.length()) })
    }
    let v = binary::big_endian.uint32(payload[..<4])
    let stream_id = v & 0x7fffffff
    if stream_id == 0 {
        count_error("frame_priority_update_prioritizing_zero_stream")
        return (nil, ConnError { code: ERR_CODE_PROTOCOL, reason: "PRIORITY_UPDATE frame with prioritized stream ID of zero" })
    }
    return (&PriorityUpdateFrame { FrameHeader: fh, prioritized_stream_id: stream_id, priority: (payload[4..] as string) }, nil)
}

// WritePriorityUpdate writes a PRIORITY_UPDATE frame.
//
// It will perform exactly one Write to the underlying Writer.
// It is the caller's responsibility to not call other Write methods concurrently.
export function (f: &Framer).write_priority_update(stream_id: uint32, priority: string) -> Error {
    if not valid_stream_id(stream_id) and not f.allow_illegal_writes {
        return err_stream_id
    }
    f.start_write(FRAME_PRIORITY_UPDATE, 0, 0)
    f.write_uint32(stream_id)
    f.write_bytes((priority as [byte]))
    return f.end_write()
}

// A RSTStreamFrame allows for abnormal termination of a stream.
// See https://httpwg.org/specs/rfc7540.html#rfc.section.6.4
export struct RSTStreamFrame {
    export FrameHeader,
    export err_code: ErrCode `json:"ErrCode" xml:"ErrCode,xdefault"`,
}

function parse_rst_stream_frame(_: &FrameCache, fh: FrameHeader, count_error: (string) -> unit, p: [byte]) -> (Frame, Error) {
    if p.length() != 4 {
        count_error("frame_rststream_bad_len")
        return (nil, (ERR_CODE_FRAME_SIZE as ConnectionError))
    }
    if fh.stream_id == 0 {
        count_error("frame_rststream_zero_stream")
        return (nil, (ERR_CODE_PROTOCOL as ConnectionError))
    }
    return (&RSTStreamFrame { FrameHeader: fh, err_code: (binary::big_endian.uint32(p[..<4]) as ErrCode) }, nil)
}

// WriteRSTStream writes a RST_STREAM frame.
//
// It will perform exactly one Write to the underlying Writer.
// It is the caller's responsibility to not call other Write methods concurrently.
export function (f: &Framer).write_rst_stream(stream_id: uint32, code: ErrCode) -> Error {
    if not valid_stream_id(stream_id) and not f.allow_illegal_writes {
        return err_stream_id
    }
    f.start_write(FRAME_RST_STREAM, 0, stream_id)
    f.write_uint32((code as uint32))
    return f.end_write()
}

// A ContinuationFrame is used to continue a sequence of header block fragments.
// See https://httpwg.org/specs/rfc7540.html#rfc.section.6.10
export struct ContinuationFrame {
    export FrameHeader,
    header_frag_buf: [byte],
}

function parse_continuation_frame(_: &FrameCache, fh: FrameHeader, count_error: (string) -> unit, p: [byte]) -> (Frame, Error) {
    if fh.stream_id == 0 {
        count_error("frame_continuation_zero_stream")
        return (nil, ConnError { code: ERR_CODE_PROTOCOL, reason: "CONTINUATION frame with stream ID 0" })
    }
    return (&ContinuationFrame { FrameHeader: fh, header_frag_buf: p }, nil)
}

export function (f: &ContinuationFrame).header_block_fragment() -> [byte] {
    f.check_valid()
    return f.header_frag_buf
}

export function (f: &ContinuationFrame).headers_ended() -> boolean {
    return f.FrameHeader.flags.has(FLAG_CONTINUATION_END_HEADERS)
}

// WriteContinuation writes a CONTINUATION frame.
//
// It will perform exactly one Write to the underlying Writer.
// It is the caller's responsibility to not call other Write methods concurrently.
export function (mutable f: &Framer).write_continuation(stream_id: uint32, end_headers: boolean, header_block_fragment: [byte]) -> Error {
    if not valid_stream_id(stream_id) and not f.allow_illegal_writes {
        return err_stream_id
    }
    let mutable flags: Flags = 0
    if end_headers {
        flags |= FLAG_CONTINUATION_END_HEADERS
    }
    f.start_write(FRAME_CONTINUATION, flags, stream_id)
    f.wbuf = f.wbuf.extend(header_block_fragment)
    return f.end_write()
}

// A PushPromiseFrame is used to initiate a server stream.
// See https://httpwg.org/specs/rfc7540.html#rfc.section.6.6
export struct PushPromiseFrame {
    export FrameHeader,
    export promise_id: uint32 `json:"PromiseID" xml:"PromiseID,xdefault"`,
    header_frag_buf: [byte],
}

export function (f: &PushPromiseFrame).header_block_fragment() -> [byte] {
    f.check_valid()
    return f.header_frag_buf
}

export function (f: &PushPromiseFrame).headers_ended() -> boolean {
    return f.FrameHeader.flags.has(FLAG_PUSH_PROMISE_END_HEADERS)
}

function parse_push_promise(_: &FrameCache, fh: FrameHeader, count_error: (string) -> unit, mutable p: [byte]) -> (Frame, Error) {
    let mutable err: Error = nil
    _ = err
    let mutable pp = &PushPromiseFrame { FrameHeader: fh }
    if pp.stream_id == 0 {
        count_error("frame_pushpromise_zero_stream")
        return (nil, (ERR_CODE_PROTOCOL as ConnectionError))
    }
    let mutable pad_length: uint8 = 0
    if fh.flags.has(FLAG_PUSH_PROMISE_PADDED) {
        {
            (p, pad_length, err) = read_byte(p)
            if err != nil {
                count_error("frame_pushpromise_pad_short")
                return (nil, err)
            }
        }
    }
    (p, pp.promise_id, err) = read_uint32(p)
    if err != nil {
        count_error("frame_pushpromise_promiseid_short")
        return (nil, err)
    }
    pp.promise_id = pp.promise_id & ((1 << 31) - 1)
    if (pad_length as integer) > p.length() {
        count_error("frame_pushpromise_pad_too_big")
        return (nil, (ERR_CODE_PROTOCOL as ConnectionError))
    }
    pp.header_frag_buf = p[..<p.length() - (pad_length as integer)]
    return (pp, nil)
}

// PushPromiseParam are the parameters for writing a PUSH_PROMISE frame.
export struct PushPromiseParam {
    export stream_id: uint32 `json:"StreamID" xml:"StreamID,xdefault"`,
    export promise_id: uint32 `json:"PromiseID" xml:"PromiseID,xdefault"`,
    export block_fragment: [byte] `json:"BlockFragment" xml:"BlockFragment,xdefault"`,
    export end_headers: boolean `json:"EndHeaders" xml:"EndHeaders,xdefault"`,
    export pad_length: uint8 `json:"PadLength" xml:"PadLength,xdefault"`,
}

// WritePushPromise writes a single PushPromise Frame.
//
// As with Header Frames, This is the low level call for writing
// individual frames. Continuation frames are handled elsewhere.
//
// It will perform exactly one Write to the underlying Writer.
// It is the caller's responsibility to not call other Write methods concurrently.
export function (mutable f: &Framer).write_push_promise(p: PushPromiseParam) -> Error {
    if not valid_stream_id(p.stream_id) and not f.allow_illegal_writes {
        return err_stream_id
    }
    let mutable flags: Flags = 0
    if p.pad_length != 0 {
        flags |= FLAG_PUSH_PROMISE_PADDED
    }
    if p.end_headers {
        flags |= FLAG_PUSH_PROMISE_END_HEADERS
    }
    f.start_write(FRAME_PUSH_PROMISE, flags, p.stream_id)
    if p.pad_length != 0 {
        f.write_byte(p.pad_length)
    }
    if not valid_stream_id(p.promise_id) and not f.allow_illegal_writes {
        return err_stream_id
    }
    f.write_uint32(p.promise_id)
    f.wbuf = f.wbuf.extend(p.block_fragment)
    f.wbuf = f.wbuf.extend(pad_zeros[..<p.pad_length])
    return f.end_write()
}

// WriteRawFrame writes a raw frame. This can be used to write
// extension frames unknown to this package.
export function (f: &Framer).write_raw_frame(t: FrameType, flags: Flags, stream_id: uint32, payload: [byte]) -> Error {
    f.start_write(t, flags, stream_id)
    f.write_bytes(payload)
    return f.end_write()
}

function read_byte(p: [byte]) -> ([byte], byte, Error) {
    if p.length() == 0 {
        return (nil, 0, io::err_unexpected_eof)
    }
    return (p[1..], p[0], nil)
}

function read_uint32(p: [byte]) -> ([byte], uint32, Error) {
    if p.length() < 4 {
        return (nil, 0, io::err_unexpected_eof)
    }
    return (p[4..], binary::big_endian.uint32(p[..<4]), nil)
}

interface StreamEnder {
    function stream_ended() -> boolean
}

interface HeadersEnder {
    function headers_ended() -> boolean
}

interface HeadersOrContinuation extends HeadersEnder {
    function header_block_fragment() -> [byte]
}

// A MetaHeadersFrame is the representation of one HEADERS frame and
// zero or more contiguous CONTINUATION frames and the decoding of
// their HPACK-encoded contents.
//
// This type of frame does not appear on the wire and is only returned
// by the Framer when Framer.ReadMetaHeaders is set.
export struct MetaHeadersFrame {
    export &HeadersFrame,
    export fields: [hpack::HeaderField] `json:"Fields" xml:"Fields,xdefault"`,
    export truncated: boolean `json:"Truncated" xml:"Truncated,xdefault"`,
}

// PseudoValue returns the given pseudo header field's value.
// The provided pseudo field should not contain the leading colon.
export function (mh: &MetaHeadersFrame).pseudo_value(pseudo: string) -> string {
    for hf in mh.fields {
        if not hf.is_pseudo() {
            return ""
        }
        if hf.name[1..] == pseudo {
            return hf.value
        }
    }
    return ""
}

// RegularFields returns the regular (non-pseudo) header fields of mh.
// The caller does not own the returned slice.
export function (mh: &MetaHeadersFrame).regular_fields() -> [hpack::HeaderField] {
    for (i, hf) in mh.fields {
        if not hf.is_pseudo() {
            return mh.fields[i..]
        }
    }
    return nil
}

// PseudoFields returns the pseudo header fields of mh.
// The caller does not own the returned slice.
export function (mh: &MetaHeadersFrame).pseudo_fields() -> [hpack::HeaderField] {
    for (i, hf) in mh.fields {
        if not hf.is_pseudo() {
            return mh.fields[..<i]
        }
    }
    return mh.fields
}

function (mh: &MetaHeadersFrame).rfc9218_priority(mutable priority_aware: boolean) -> (PriorityParam, boolean, boolean) {
    let mutable p: PriorityParam = PriorityParam {}
    _ = p
    let mutable has_intermediary: boolean = false
    _ = has_intermediary
    let mutable s: string = ""
    for field in mh.fields {
        if field.name == "priority" {
            s = field.value
            priority_aware = true
        }
        if slices::contains(([string]) { "via", "forwarded", "x-forwarded-for" }, field.name) {
            has_intermediary = true
        }
    }
    (p, _) = parse_rfc9218_priority(s, priority_aware and not has_intermediary)
    return (p, priority_aware, has_intermediary)
}

function (mh: &MetaHeadersFrame).check_pseudos() -> Error {
    let mutable is_request: boolean = false
    let mutable is_response: boolean = false
    let pf = mh.pseudo_fields()
    for (i, hf) in pf {
        when hf.name is {
            ":method" | ":path" | ":scheme" | ":authority" | ":protocol" => {
                is_request = true
            }
            ":status" => {
                is_response = true
            }
            _ => {
                return (hf.name as PseudoHeaderError)
            }
        }
        for hf2 in pf[..<i] {
            if hf.name == hf2.name {
                return (hf.name as DuplicatePseudoHeaderError)
            }
        }
    }
    if is_request and is_response {
        return err_mix_pseudo_header_types
    }
    return nil
}

function (fr: &Framer).max_header_string_len() -> integer {
    let v = (fr.max_header_list_size_1() as integer)
    if v < 0 {
        return 0
    }
    return v
}

// readMetaFrame returns 0 or more CONTINUATION frames from fr and
// merge them into the provided hf and returns a MetaHeadersFrame
// with the decoded hpack values.
function (mutable fr: &Framer).read_meta_frame(hf: &HeadersFrame) -> (Frame, Error) {
    if fr.allow_illegal_reads {
        return (nil, errors::new("illegal use of AllowIllegalReads with ReadMetaHeaders"))
    }
    let mutable mh = &MetaHeadersFrame { HeadersFrame: hf }
    let mutable headers_remain_size = fr.max_header_list_size_1()
    let mutable trailers_remain_size = fr.max_header_list_size_1()
    let mutable saw_regular: boolean = false
    let mutable invalid: Error = nil
    let hdec = fr.read_meta_headers
    hdec.set_emit_enabled(true)
    hdec.set_max_string_length(fr.max_header_string_len())
    hdec.set_emit_func(function(hf_1: hpack::HeaderField) {
        if verbose_logs and fr.log_reads {
            fr.debug_read_loggerf("http2: decoded hpack field %+v", hf_1)
        }
        if not httpguts::valid_header_field_value(hf_1.value) {
            invalid = (hf_1.name as HeaderFieldValueError)
        }
        let is_pseudo = strings::has_prefix(hf_1.name, ":")
        if is_pseudo {
            if saw_regular {
                invalid = err_pseudo_after_regular
            }
        } else {
            saw_regular = true
            if not valid_wire_header_field_name(hf_1.name) {
                invalid = (hf_1.name as HeaderFieldNameError)
            }
        }
        if invalid != nil {
            hdec.set_emit_enabled(false)
            return
        }
        let mutable remain_size: &uint32 = nil
        let mutable size: uint32 = 0
        if hf_1.name == "trailer" {
            remain_size = &trailers_remain_size
            let field_count = strings::count(hf_1.value, ",") + 1
            size = (((hf_1.value.length() - field_count) + 1) as uint32) + ((field_count as uint32) * hpack::HeaderField {}.size())
        } else {
            remain_size = &headers_remain_size
            size = hf_1.size()
        }
        if size > *remain_size {
            hdec.set_emit_enabled(false)
            mh.truncated = true
            headers_remain_size = 0
            trailers_remain_size = 0
            return
        }
        *remain_size -= size
        mh.fields = mh.fields.appending(hf_1)
    })
    defer hdec.set_emit_func(function(hf_2: hpack::HeaderField) {
    })
    let mutable hc: HeadersOrContinuation = hf
    loop {
        let frag = hc.header_block_fragment()
        if (frag.length() as int64) > (2 * ((headers_remain_size + trailers_remain_size) as int64)) {
            if verbose_logs {
                log::printf("http2: header list too large")
            }
            return (mh, (ERR_CODE_PROTOCOL as ConnectionError))
        }
        if invalid != nil {
            if verbose_logs {
                log::printf("http2: invalid header: %v", invalid)
            }
            return (mh, (ERR_CODE_PROTOCOL as ConnectionError))
        }
        {
            let (_, err) = hdec.write(frag)
            if err != nil {
                return (mh, (ERR_CODE_COMPRESSION as ConnectionError))
            }
        }
        if hc.headers_ended() {
            break
        }
        {
            let (f, err_1) = fr.read_frame()
            if err_1 != nil {
                return (nil, err_1)
            } else {
                hc = assert_as<&ContinuationFrame>(f)
            }
        }
    }
    mh.HeadersFrame.header_frag_buf = nil
    mh.HeadersFrame.invalidate()
    {
        let err_2 = hdec.close()
        if err_2 != nil {
            return (mh, (ERR_CODE_COMPRESSION as ConnectionError))
        }
    }
    if invalid != nil {
        fr.err_detail = invalid
        if verbose_logs {
            log::printf("http2: invalid header: %v", invalid)
        }
        return (nil, StreamError { stream_id: mh.stream_id, code: ERR_CODE_PROTOCOL, cause: invalid })
    }
    {
        let err_3 = mh.check_pseudos()
        if err_3 != nil {
            fr.err_detail = err_3
            if verbose_logs {
                log::printf("http2: invalid pseudo headers: %v", err_3)
            }
            return (nil, StreamError { stream_id: mh.stream_id, code: ERR_CODE_PROTOCOL, cause: err_3 })
        }
    }
    return (mh, nil)
}

function summarize_frame(f: Frame) -> string {
    let buf: bytes::Buffer = bytes::Buffer {}
    f.header().write_debug(&buf)
    when f is {
        &SettingsFrame as f_1 => {
            let mutable n = 0
            f_1.foreach_setting(function(s: Setting) -> Error {
                n += 1
                if n == 1 {
                    buf.write_string(", settings:")
                }
                fmt::fprintf(&buf, " %v=%v,", s.id, s.val)
                return nil
            })
            if n > 0 {
                buf.truncate(buf.len() - 1)
            }
        }
        &DataFrame as f_1 => {
            let mutable data = f_1.data()
            const MAX = 256
            if data.length() > MAX {
                data = data[..<MAX]
            }
            fmt::fprintf(&buf, " data=%q", data)
            if f_1.data().length() > MAX {
                fmt::fprintf(&buf, " (%d bytes omitted)", f_1.data().length() - MAX)
            }
        }
        &WindowUpdateFrame as f_1 => {
            if f_1.stream_id == 0 {
                buf.write_string(" (conn)")
            }
            fmt::fprintf(&buf, " incr=%v", f_1.increment)
        }
        &PingFrame as f_1 => {
            fmt::fprintf(&buf, " ping=%q", f_1.data[..])
        }
        &GoAwayFrame as f_1 => {
            fmt::fprintf(&buf, " LastStreamID=%v ErrCode=%v Debug=%q", f_1.last_stream_id, f_1.err_code, f_1.debug_data_field)
        }
        &RSTStreamFrame as f_1 => {
            fmt::fprintf(&buf, " ErrCode=%v", f_1.err_code)
        }
    }
    return buf.string()
}
