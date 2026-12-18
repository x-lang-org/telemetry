// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module http2

import bytes
import fmt
import log
import net.http
import net.url
import "golang.org/x/net/http/httpguts"
import "golang.org/x/net/http2/hpack"
import "golang.org/x/net/internal/httpcommon"

// writeFramer is implemented by any type that is used to write frames.
interface WriteFramer {
    private function write_frame(WriteContext) -> Error
    private function stays_within_buffer(size: integer) -> boolean
}

// writeContext is the interface needed by the various frame writer
// types below. All the writeFrame methods below are scheduled via the
// frame writing scheduler (see writeScheduler in writesched.go).
//
// This interface is implemented by *serverConn.
//
// TODO: decide whether to a) use this in the client code (which didn't
// end up using this yet, because it has a simpler design, not
// currently implementing priorities), or b) delete this and
// make the server code a bit more concrete.
interface WriteContext {
    function framer() -> &Framer
    function flush() -> Error
    function close_conn() -> Error
    function header_encoder() -> (&hpack::Encoder, &bytes::Buffer)
}

// writeEndsStream reports whether w writes a frame that will transition
// the stream to a half-closed local state. This returns false for RST_STREAM,
// which closes the entire stream (not just the local half).
function write_ends_stream(w: WriteFramer) -> boolean {
    when w is {
        &WriteData as v => {
            return v.end_stream
        }
        &WriteResHeaders as v => {
            return v.end_stream
        }
        nil => {
            panic("writeEndsStream called on nil writeFramer")
        }
    }
    return false
}

struct FlushFrameWriter {
}

function (self_recv: FlushFrameWriter).write_frame(ctx: WriteContext) -> Error {
    return ctx.flush()
}

function (self_recv: FlushFrameWriter).stays_within_buffer(max_1: integer) -> boolean {
    return false
}

type WriteSettings = [Setting]

function (s: WriteSettings).stays_within_buffer(max_1: integer) -> boolean {
    const SETTING_SIZE = 6
    return (FRAME_HEADER_LEN + (SETTING_SIZE * s.length())) <= max_1
}

function (s: WriteSettings).write_frame(ctx: WriteContext) -> Error {
    return ctx.framer().write_settings((s as [Setting])...)
}

struct WriteGoAway {
    max_stream_id: uint32,
    code: ErrCode,
}

function (p: &WriteGoAway).write_frame(ctx: WriteContext) -> Error {
    let err = ctx.framer().write_go_away(p.max_stream_id, p.code, nil)
    ctx.flush()
    return err
}

function (self_recv: &WriteGoAway).stays_within_buffer(max_1: integer) -> boolean {
    return false
}

struct WriteData {
    stream_id: uint32,
    p: [byte],
    end_stream: boolean,
}

export function (w: &WriteData).string() -> string {
    return fmt::sprintf("writeData(stream=%d, p=%d, endStream=%v)", w.stream_id, w.p.length(), w.end_stream)
}

function (w: &WriteData).write_frame(ctx: WriteContext) -> Error {
    return ctx.framer().write_data(w.stream_id, w.end_stream, w.p)
}

function (w: &WriteData).stays_within_buffer(max_1: integer) -> boolean {
    return (FRAME_HEADER_LEN + w.p.length()) <= max_1
}

// handlerPanicRST is the message sent from handler goroutines when
// the handler panics.
struct HandlerPanicRST {
    export stream_id: uint32 `json:"StreamID" xml:"StreamID,xdefault"`,
}

function (hp: HandlerPanicRST).write_frame(ctx: WriteContext) -> Error {
    return ctx.framer().write_rst_stream(hp.stream_id, ERR_CODE_INTERNAL)
}

function (hp: HandlerPanicRST).stays_within_buffer(max_1: integer) -> boolean {
    return (FRAME_HEADER_LEN + 4) <= max_1
}

function (se: StreamError).write_frame(ctx: WriteContext) -> Error {
    return ctx.framer().write_rst_stream(se.stream_id, se.code)
}

function (se: StreamError).stays_within_buffer(max_1: integer) -> boolean {
    return (FRAME_HEADER_LEN + 4) <= max_1
}

struct WritePing {
    data: [byte; 8],
}

function (w: WritePing).write_frame(ctx: WriteContext) -> Error {
    return ctx.framer().write_ping(false, w.data)
}

function (w: WritePing).stays_within_buffer(max_1: integer) -> boolean {
    return (FRAME_HEADER_LEN + w.data.length()) <= max_1
}

struct WritePingAck {
    pf: &PingFrame,
}

function (w: WritePingAck).write_frame(ctx: WriteContext) -> Error {
    return ctx.framer().write_ping(true, w.pf.data)
}

function (w: WritePingAck).stays_within_buffer(max_1: integer) -> boolean {
    return (FRAME_HEADER_LEN + w.pf.data.length()) <= max_1
}

struct WriteSettingsAck {
}

function (self_recv: WriteSettingsAck).write_frame(ctx: WriteContext) -> Error {
    return ctx.framer().write_settings_ack()
}

function (self_recv: WriteSettingsAck).stays_within_buffer(max_1: integer) -> boolean {
    return FRAME_HEADER_LEN <= max_1
}

// splitHeaderBlock splits headerBlock into fragments so that each fragment fits
// in a single frame, then calls fn for each fragment. firstFrag/lastFrag are true
// for the first/last fragment, respectively.
function split_header_block(ctx: WriteContext, mutable header_block: [byte], fn: (ctx: WriteContext, frag: [byte], first_frag: boolean, last_frag: boolean) -> Error) -> Error {
    const MAX_FRAME_SIZE_1 = 16384
    let mutable first = true
    while header_block.length() > 0 {
        let mutable frag = header_block
        if frag.length() > MAX_FRAME_SIZE_1 {
            frag = frag[..<MAX_FRAME_SIZE_1]
        }
        header_block = header_block[frag.length()..]
        {
            let err = fn(ctx, frag, first, header_block.length() == 0)
            if err != nil {
                return err
            }
        }
        first = false
    }
    return nil
}

// writeResHeaders is a request to write a HEADERS and 0+ CONTINUATION frames
// for HTTP response headers or trailers from a server handler.
struct WriteResHeaders {
    stream_id: uint32,
    http_res_code: integer,
    h: http::Header,
    trailers: [string],
    end_stream: boolean,
    date: string,
    content_type: string,
    content_length: string,
}

function enc_kv(enc: &hpack::Encoder, k: string, v: string) {
    if verbose_logs {
        log::printf("http2: server encoding header %q = %q", k, v)
    }
    enc.write_field(hpack::HeaderField { name: k, value: v })
}

function (w: &WriteResHeaders).stays_within_buffer(max_1: integer) -> boolean {
    return false
}

function (w: &WriteResHeaders).write_frame(ctx: WriteContext) -> Error {
    let (enc, buf) = ctx.header_encoder()
    buf.reset()
    if w.http_res_code != 0 {
        enc_kv(enc, ":status", http_code_string(w.http_res_code))
    }
    encode_headers(enc, w.h, w.trailers)
    if w.content_type != "" {
        enc_kv(enc, "content-type", w.content_type)
    }
    if w.content_length != "" {
        enc_kv(enc, "content-length", w.content_length)
    }
    if w.date != "" {
        enc_kv(enc, "date", w.date)
    }
    let header_block = buf.bytes()
    if (header_block.length() == 0) and (w.trailers == nil) {
        panic("unexpected empty hpack")
    }
    return split_header_block(ctx, header_block, w.write_header_block)
}

function (w: &WriteResHeaders).write_header_block(ctx: WriteContext, frag: [byte], first_frag: boolean, last_frag: boolean) -> Error {
    if first_frag {
        return ctx.framer().write_headers(HeadersFrameParam { stream_id: w.stream_id, block_fragment: frag, end_stream: w.end_stream, end_headers: last_frag })
    } else {
        return ctx.framer().write_continuation(w.stream_id, last_frag, frag)
    }
}

// writePushPromise is a request to write a PUSH_PROMISE and 0+ CONTINUATION frames.
struct WritePushPromise {
    stream_id: uint32,
    method: string,
    url: &url::URL,
    h: http::Header,
    allocate_promised_id: () -> (uint32, Error),
    promised_id: uint32,
}

function (w: &WritePushPromise).stays_within_buffer(max_1: integer) -> boolean {
    return false
}

function (w: &WritePushPromise).write_frame(ctx: WriteContext) -> Error {
    let (enc, buf) = ctx.header_encoder()
    buf.reset()
    enc_kv(enc, ":method", w.method)
    enc_kv(enc, ":scheme", w.url.scheme)
    enc_kv(enc, ":authority", w.url.host)
    enc_kv(enc, ":path", w.url.request_uri())
    encode_headers(enc, w.h, nil)
    let header_block = buf.bytes()
    if header_block.length() == 0 {
        panic("unexpected empty hpack")
    }
    return split_header_block(ctx, header_block, w.write_header_block)
}

function (w: &WritePushPromise).write_header_block(ctx: WriteContext, frag: [byte], first_frag: boolean, last_frag: boolean) -> Error {
    if first_frag {
        return ctx.framer().write_push_promise(PushPromiseParam { stream_id: w.stream_id, promise_id: w.promised_id, block_fragment: frag, end_headers: last_frag })
    } else {
        return ctx.framer().write_continuation(w.stream_id, last_frag, frag)
    }
}

struct Write100ContinueHeadersFrame {
    stream_id: uint32,
}

function (w: Write100ContinueHeadersFrame).write_frame(ctx: WriteContext) -> Error {
    let (enc, buf) = ctx.header_encoder()
    buf.reset()
    enc_kv(enc, ":status", "100")
    return ctx.framer().write_headers(HeadersFrameParam { stream_id: w.stream_id, block_fragment: buf.bytes(), end_stream: false, end_headers: true })
}

function (w: Write100ContinueHeadersFrame).stays_within_buffer(max_1: integer) -> boolean {
    return (9 + (2 * (":status".length() + "100".length()))) <= max_1
}

struct WriteWindowUpdate {
    stream_id: uint32,
    n: uint32,
}

function (wu: WriteWindowUpdate).stays_within_buffer(max_1: integer) -> boolean {
    return (FRAME_HEADER_LEN + 4) <= max_1
}

function (wu: WriteWindowUpdate).write_frame(ctx: WriteContext) -> Error {
    return ctx.framer().write_window_update(wu.stream_id, wu.n)
}

// encodeHeaders encodes an http.Header. If keys is not nil, then (k, h[k])
// is encoded only if k is in keys.
function encode_headers(enc: &hpack::Encoder, h: http::Header, mutable keys: [string]) {
    if keys == nil {
        let sorter = assert_as<&Sorter>(sorter_pool.get())
        defer sorter_pool.put(sorter)
        keys = sorter.keys(h)
    }
    for k in keys {
        let vv = h[k]
        let (k_1, ascii) = httpcommon::lower_header(k)
        if not ascii {
            continue
        }
        if not valid_wire_header_field_name(k_1) {
            continue
        }
        let is_te = k_1 == "transfer-encoding"
        for v in vv {
            if not httpguts::valid_header_field_value(v) {
                continue
            }
            if is_te and (v != "trailers") {
                continue
            }
            enc_kv(enc, k_1, v)
        }
    }
}
