/*
 *
 * Copyright 2024 gRPC authors.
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

import context
import errors
import strings
import sync
import sync.atomic
import "google.golang.org/grpc/mem"
import "google.golang.org/grpc/metadata"
import "google.golang.org/grpc/status"

// ServerStream implements streaming functionality for a gRPC server.
export struct ServerStream {
    export Stream,
    st: InternalServerTransport,
    ctx_done: Channel<struct {}>,
    cancel: () -> unit,
    client_advertised_compressors_field: string,
    hdr_mu: sync::Mutex,
    header_field: metadata::MD,
    header_sent: atomic::Bool,
    header_wire_length_field: integer,
}

// Read reads an n byte message from the input stream.
export function (s: &ServerStream).read(n: integer) -> (mem::BufferSlice, Error) {
    let (b, err) = s.Stream.read_1(n)
    if err == nil {
        s.st.incr_msg_recv()
    }
    return (b, err)
}

// SendHeader sends the header metadata for the given stream.
export function (s: &ServerStream).send_header(md: metadata::MD) -> Error {
    return s.st.write_header(s, md)
}

// Write writes the hdr and data bytes to the output stream.
export function (s: &ServerStream).write(hdr: [byte], data: mem::BufferSlice, opts: &WriteOptions) -> Error {
    return s.st.write_1(s, hdr, data, opts)
}

// WriteStatus sends the status of a stream to the client.  WriteStatus is
// the final call made on a stream and always occurs.
export function (s: &ServerStream).write_status(st: &status::Status) -> Error {
    return s.st.write_status_1(s, st)
}

// isHeaderSent indicates whether headers have been sent.
function (s: &ServerStream).is_header_sent() -> boolean {
    return s.header_sent.load()
}

// updateHeaderSent updates headerSent and returns true
// if it was already set.
function (s: &ServerStream).update_header_sent() -> boolean {
    return s.header_sent.swap(true)
}

// RecvCompress returns the compression algorithm applied to the inbound
// message. It is empty string if there is no compression applied.
export function (s: &ServerStream).recv_compress() -> string {
    return s.Stream.recv_compress
}

// SendCompress returns the send compressor name.
export function (s: &ServerStream).send_compress() -> string {
    return s.Stream.send_compress
}

// ContentSubtype returns the content-subtype for a request. For example, a
// content-subtype of "proto" will result in a content-type of
// "application/grpc+proto". This will always be lowercase.  See
// https://github.com/grpc/grpc/blob/master/doc/PROTOCOL-HTTP2.md#requests for
// more details.
export function (s: &ServerStream).content_subtype() -> string {
    return s.Stream.content_subtype
}

// SetSendCompress sets the compression algorithm to the stream.
export function (mutable s: &ServerStream).set_send_compress(name: string) -> Error {
    if s.is_header_sent() or (s.get_state() == STREAM_DONE) {
        return errors::new("transport: set send compressor called after headers sent or stream done")
    }
    s.Stream.send_compress = name
    return nil
}

// SetContext sets the context of the stream. This will be deleted once the
// stats handler callouts all move to gRPC layer.
export function (mutable s: &ServerStream).set_context(ctx: context::Context) {
    s.ctx = ctx
}

// ClientAdvertisedCompressors returns the compressor names advertised by the
// client via grpc-accept-encoding header.
export function (s: &ServerStream).client_advertised_compressors() -> [string] {
    let mutable values = strings::split(s.client_advertised_compressors_field, ",")
    for (i, v) in values {
        values[i] = strings::trim_space(v)
    }
    return values
}

// Header returns the header metadata of the stream.  It returns the out header
// after t.WriteHeader is called.  It does not block and must not be called
// until after WriteHeader.
export function (s: &ServerStream).header() -> (metadata::MD, Error) {
    return (s.header_field.copy(), nil)
}

// HeaderWireLength returns the size of the headers of the stream as received
// from the wire.
export function (s: &ServerStream).header_wire_length() -> integer {
    return s.header_wire_length_field
}

// SetHeader sets the header metadata. This can be called multiple times.
// This should not be called in parallel to other data writes.
export function (mutable s: &ServerStream).set_header(md: metadata::MD) -> Error {
    if md.len() == 0 {
        return nil
    }
    if s.is_header_sent() or (s.get_state() == STREAM_DONE) {
        return err_illegal_header_write
    }
    s.hdr_mu.lock()
    s.header_field = metadata::join(s.header_field, md)
    s.hdr_mu.unlock()
    return nil
}

// SetTrailer sets the trailer metadata which will be sent with the RPC status
// by the server. This can be called multiple times.
// This should not be called parallel to other data writes.
export function (mutable s: &ServerStream).set_trailer(md: metadata::MD) -> Error {
    if md.len() == 0 {
        return nil
    }
    if s.get_state() == STREAM_DONE {
        return err_illegal_header_write
    }
    s.hdr_mu.lock()
    s.trailer_field = metadata::join(s.trailer_field, md)
    s.hdr_mu.unlock()
    return nil
}

function (s: &ServerStream).request_read(n: integer) {
    s.st.adjust_window(s, (n as uint32))
}

function (s: &ServerStream).update_window(n: integer) {
    s.st.update_window(s, (n as uint32))
}
