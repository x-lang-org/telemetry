// Copyright 2022, Google Inc.
// All rights reserved.
//
// Redistribution and use in source and binary forms, with or without
// modification, are permitted provided that the following conditions are
// met:
//
//     * Redistributions of source code must retain the above copyright
// notice, this list of conditions and the following disclaimer.
//     * Redistributions in binary form must reproduce the above
// copyright notice, this list of conditions and the following disclaimer
// in the documentation and/or other materials provided with the
// distribution.
//     * Neither the name of Google Inc. nor the names of its
// contributors may be used to endorse or promote products derived from
// this software without specific prior written permission.
//
// THIS SOFTWARE IS PROVIDED BY THE COPYRIGHT HOLDERS AND CONTRIBUTORS
// "AS IS" AND ANY EXPRESS OR IMPLIED WARRANTIES, INCLUDING, BUT NOT
// LIMITED TO, THE IMPLIED WARRANTIES OF MERCHANTABILITY AND FITNESS FOR
// A PARTICULAR PURPOSE ARE DISCLAIMED. IN NO EVENT SHALL THE COPYRIGHT
// OWNER OR CONTRIBUTORS BE LIABLE FOR ANY DIRECT, INDIRECT, INCIDENTAL,
// SPECIAL, EXEMPLARY, OR CONSEQUENTIAL DAMAGES (INCLUDING, BUT NOT
// LIMITED TO, PROCUREMENT OF SUBSTITUTE GOODS OR SERVICES; LOSS OF USE,
// DATA, OR PROFITS; OR BUSINESS INTERRUPTION) HOWEVER CAUSED AND ON ANY
// THEORY OF LIABILITY, WHETHER IN CONTRACT, STRICT LIABILITY, OR TORT
// (INCLUDING NEGLIGENCE OR OTHERWISE) ARISING IN ANY WAY OUT OF THE USE
// OF THIS SOFTWARE, EVEN IF ADVISED OF THE POSSIBILITY OF SUCH DAMAGE.

module gax

import encoding.json
import errors
import io
import "google.golang.org/protobuf/encoding/protojson"
import "google.golang.org/protobuf/proto"
import "google.golang.org/protobuf/reflect/protoreflect"

let array_open = ('[' as json::Delim)
let array_close = (']' as json::Delim)
let err_bad_opening = errors::new("unexpected opening token, expected '['")

// ProtoJSONStream represents a wrapper for consuming a stream of protobuf
// messages encoded using protobuf-JSON format. More information on this format
// can be found at https://developers.google.com/protocol-buffers/docs/proto3#json.
// The stream must appear as a comma-delimited, JSON array of obbjects with
// opening and closing square braces.
//
// This is for internal use only.
export struct ProtoJSONStream {
    first: boolean,
    closed: boolean,
    reader: io::ReadCloser,
    stream: &json::Decoder,
    typ: protoreflect::MessageType,
}

// NewProtoJSONStreamReader accepts a stream of bytes via an io.ReadCloser that are
// protobuf-JSON encoded protobuf messages of the given type. The ProtoJSONStream
// must be closed when done.
//
// This is for internal use only.
export function new_proto_json_stream_reader(rc: io::ReadCloser, typ: protoreflect::MessageType) -> &ProtoJSONStream {
    return &ProtoJSONStream { first: true, reader: rc, stream: json::new_decoder(rc), typ: typ }
}

// Recv decodes the next protobuf message in the stream or returns io.EOF if
// the stream is done. It is not safe to call Recv on the same stream from
// different goroutines, just like it is not safe to do so with a single gRPC
// stream. Type-cast the protobuf message returned to the type provided at
// ProtoJSONStream creation.
// Calls to Recv after calling Close will produce io.EOF.
export function (mutable s: &ProtoJSONStream).recv() -> (proto::Message, Error) {
    if s.closed {
        return (nil, io::eof)
    }
    if s.first {
        s.first = false
        {
            let (t, err) = s.stream.token()
            if err != nil {
                return (nil, err)
            } else if t != array_open {
                return (nil, err_bad_opening)
            }
        }
    }
    let raw: json::RawMessage = nil
    {
        let err_1 = s.stream.decode(&raw)
        if err_1 != nil {
            let mutable e = err_1
            {
                let (t_1, _) = s.stream.token()
                if t_1 == array_close {
                    e = io::eof
                }
            }
            return (nil, e)
        }
    }
    let m = s.typ.new().interface()
    let err_2 = protojson::unmarshal(raw, m)
    return (m, err_2)
}

// Close closes the stream so that resources are cleaned up.
export function (mutable s: &ProtoJSONStream).close() -> Error {
    s.stream = nil
    s.closed = true
    return s.reader.close()
}
