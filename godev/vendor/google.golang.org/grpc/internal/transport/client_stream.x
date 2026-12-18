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

import fmt
import sync.atomic
import "golang.org/x/net/http2"
import "google.golang.org/grpc/mem"
import "google.golang.org/grpc/metadata"
import "google.golang.org/grpc/stats"
import "google.golang.org/grpc/status"

// nonGRPCDataMaxLen is the maximum length of nonGRPCDataBuf.
//
// NOTE: If changed this value, you MUST update the corresponding test in:
//   - /test/end2end_test.go:TestHTTPServerSendsNonGRPCHeaderSurfaceFurtherData
const NON_GRPC_DATA_MAX_LEN = 1024

// ClientStream implements streaming functionality for a gRPC client.
export struct ClientStream {
    export Stream,
    ct: &Http2Client,
    done_field: Channel<struct {}>,
    header_chan: Channel<struct {}>,
    header_field: metadata::MD,
    status_field: &status::Status,
    header_valid: boolean,
    non_grpc_status: &status::Status,
    non_grpc_data_buf: [byte],
    no_headers: boolean,
    header_chan_closed: uint32,
    bytes_received_field: atomic::Bool,
    unprocessed_field: atomic::Bool,
    stats_handler: stats::Handler,
}

function (mutable s: &ClientStream).start_non_grpc_data_collection(st: &status::Status) {
    s.non_grpc_status = st
    s.non_grpc_data_buf = ([byte])::with_capacity(NON_GRPC_DATA_MAX_LEN)
}

// finalizeNonGRPCStatus builds the terminal status by appending the collected
// response body to the original non-gRPC status message.
function (s: &ClientStream).finalize_non_grpc_status() -> &status::Status {
    let msg = fmt::sprintf("%s\ndata: %q", s.non_grpc_status.message(), s.non_grpc_data_buf)
    return status::new(s.non_grpc_status.code(), msg)
}

// handleNonGRPCData collects non-gRPC body from the given data frame.
// It returns non-nil value when the stream should be closed with it.
function (mutable s: &ClientStream).handle_non_grpc_data(f: &ParsedDataFrame) -> &status::Status {
    let n = min(f.data.len(), NON_GRPC_DATA_MAX_LEN - s.non_grpc_data_buf.length())
    s.non_grpc_data_buf = s.non_grpc_data_buf.extend(f.data.read_only_data()[0..<n])
    if (s.non_grpc_data_buf.length() >= NON_GRPC_DATA_MAX_LEN) or f.stream_ended() {
        return s.finalize_non_grpc_status()
    }
    return nil
}

// Read reads an n byte message from the input stream.
export function (s: &ClientStream).read(n: integer) -> (mem::BufferSlice, Error) {
    let (b, err) = s.Stream.read_1(n)
    if err == nil {
        s.ct.incr_msg_recv()
    }
    return (b, err)
}

// Close closes the stream and propagates err to any readers.
export function (s: &ClientStream).close(err: Error) {
    let mutable rst: boolean = false
    let mutable rst_code: http2::ErrCode = 0
    if err != nil {
        rst = true
        rst_code = http2::ERR_CODE_CANCEL
    }
    s.ct.close_stream(s, err, rst, rst_code, status::convert(err), nil, false)
}

// Write writes the hdr and data bytes to the output stream.
export function (s: &ClientStream).write(hdr: [byte], data: mem::BufferSlice, opts: &WriteOptions) -> Error {
    return s.ct.write_1(s, hdr, data, opts)
}

// BytesReceived indicates whether any bytes have been received on this stream.
export function (s: &ClientStream).bytes_received() -> boolean {
    return s.bytes_received_field.load()
}

// Unprocessed indicates whether the server did not process this stream --
// i.e. it sent a refused stream or GOAWAY including this stream ID.
export function (s: &ClientStream).unprocessed() -> boolean {
    return s.unprocessed_field.load()
}

function (s: &ClientStream).wait_on_header() {
    wait race {
        s.ctx.done().receive() => {
            s.close(context_err(s.ctx.err()))
            s.header_chan.receive()
        }
        s.header_chan.receive() => {
        }
    }
}

// RecvCompress returns the compression algorithm applied to the inbound
// message. It is empty string if there is no compression applied.
export function (s: &ClientStream).recv_compress() -> string {
    s.wait_on_header()
    return s.Stream.recv_compress
}

// Done returns a channel which is closed when it receives the final status
// from the server.
export function (s: &ClientStream).done() -> Channel<struct {}> {
    return s.done_field
}

// Header returns the header metadata of the stream. Acquires the key-value
// pairs of header metadata once it is available. It blocks until i) the
// metadata is ready or ii) there is no header metadata or iii) the stream is
// canceled/expired.
export function (s: &ClientStream).header() -> (metadata::MD, Error) {
    s.wait_on_header()
    if not s.header_valid or s.no_headers {
        return (nil, s.status_field.err())
    }
    return (s.header_field.copy(), nil)
}

// TrailersOnly blocks until a header or trailers-only frame is received and
// then returns true if the stream was trailers-only.  If the stream ends
// before headers are received, returns true, nil.
export function (s: &ClientStream).trailers_only() -> boolean {
    s.wait_on_header()
    return s.no_headers
}

// Status returns the status received from the server.
// Status can be read safely only after the stream has ended,
// that is, after Done() is closed.
export function (s: &ClientStream).status() -> &status::Status {
    return s.status_field
}

function (s: &ClientStream).request_read(n: integer) {
    s.ct.adjust_window(s, (n as uint32))
}

function (s: &ClientStream).update_window(n: integer) {
    s.ct.update_window(s, (n as uint32))
}
