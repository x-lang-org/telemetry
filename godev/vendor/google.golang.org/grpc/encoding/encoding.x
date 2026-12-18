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

// Package encoding defines the interface for the compressor and codec, and
// functions to register and retrieve compressors and codecs.
//
// # Experimental
//
// Notice: This package is EXPERIMENTAL and may be changed or removed in a
// later release.

module encoding

import io
import slices
import strings
import "google.golang.org/grpc/encoding/internal"
import "google.golang.org/grpc/internal/grpcutil"

// Identity specifies the optional encoding for uncompressed streams.
// It is intended for grpc internal use only.
export const IDENTITY = "identity"

function init() {
    internal::register_compressor_for_testing = function(c: Compressor) -> () -> unit {
        let name = c.name()
        let (cur_compressor, found) = registered_compressor[name]
        register_compressor(c)
        return function() {
            if found {
                registered_compressor[name] = cur_compressor
                return
            }
            registered_compressor.remove(name)
            grpcutil::registered_compressor_names = slices::delete_func(grpcutil::registered_compressor_names, function(s: string) -> boolean {
                return s == name
            })
        }
    }
}

// Compressor is used for compressing and decompressing when sending or
// receiving messages.
export interface Compressor {
    function compress(w: io::Writer) -> (io::WriteCloser, Error)
    function decompress(r: io::Reader) -> (io::Reader, Error)
    function name() -> string
}

let mutable registered_compressor = ({string: Compressor})::new()

// RegisterCompressor registers the compressor with gRPC by its name.  It can
// be activated when sending an RPC via grpc.UseCompressor().  It will be
// automatically accessed when receiving a message based on the content coding
// header.  Servers also use it to send a response with the same encoding as
// the request.
//
// NOTE: this function must only be called during initialization time (i.e. in
// an init() function), and is not thread-safe.  If multiple Compressors are
// registered with the same name, the one registered last will take effect.
export function register_compressor(c: Compressor) {
    registered_compressor[c.name()] = c
    if not grpcutil::is_compressor_name_registered(c.name()) {
        grpcutil::registered_compressor_names = grpcutil::registered_compressor_names.appending(c.name())
    }
}

// GetCompressor returns Compressor for the given compressor name.
export function get_compressor(name: string) -> Compressor {
    return registered_compressor[name]
}

// Codec defines the interface gRPC uses to encode and decode messages.  Note
// that implementations of this interface must be thread safe; a Codec's
// methods can be called from concurrent goroutines.
export interface Codec {
    function marshal(v: any) -> ([byte], Error)
    function unmarshal(data: [byte], v: any) -> Error
    function name() -> string
}

let mutable registered_codecs = ({string: any})::new()

// RegisterCodec registers the provided Codec for use with all gRPC clients and
// servers.
//
// The Codec will be stored and looked up by result of its Name() method, which
// should match the content-subtype of the encoding handled by the Codec.  This
// is case-insensitive, and is stored and looked up as lowercase.  If the
// result of calling Name() is an empty string, RegisterCodec will panic. See
// Content-Type on
// https://github.com/grpc/grpc/blob/master/doc/PROTOCOL-HTTP2.md#requests for
// more details.
//
// NOTE: this function must only be called during initialization time (i.e. in
// an init() function), and is not thread-safe.  If multiple Codecs are
// registered with the same name, the one registered last will take effect.
export function register_codec(codec: Codec) {
    if codec == nil {
        panic("cannot register a nil Codec")
    }
    if codec.name() == "" {
        panic("cannot register Codec with empty string result for Name()")
    }
    let content_subtype = strings::to_lower(codec.name())
    registered_codecs[content_subtype] = codec
}

// GetCodec gets a registered Codec by content-subtype, or nil if no Codec is
// registered for the content-subtype.
//
// The content-subtype is expected to be lowercase.
export function get_codec(content_subtype: string) -> Codec {
    let (c, _) = try_as<Codec>(registered_codecs[content_subtype])
    return c
}
