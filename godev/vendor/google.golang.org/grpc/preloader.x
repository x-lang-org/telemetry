/*
 *
 * Copyright 2019 gRPC authors.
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

module grpc

import "google.golang.org/grpc/codes"
import "google.golang.org/grpc/mem"
import "google.golang.org/grpc/status"

// PreparedMsg is responsible for creating a Marshalled and Compressed object.
//
// # Experimental
//
// Notice: This type is EXPERIMENTAL and may be changed or removed in a
// later release.
export struct PreparedMsg {
    encoded_data: mem::BufferSlice,
    hdr: [byte],
    payload: mem::BufferSlice,
    pf: PayloadFormat,
}

// Encode marshalls and compresses the message using the codec and compressor for the stream.
export function (mutable p: &PreparedMsg).encode(s: Stream, msg: any) -> Error {
    let ctx = s.context()
    let (rpc_info, ok) = rpc_info_from_context(ctx)
    if not ok {
        return status::errorf(codes::INTERNAL, "grpc: unable to get rpcInfo")
    }
    if rpc_info.preloader_info.codec == nil {
        return status::errorf(codes::INTERNAL, "grpc: rpcInfo.preloaderInfo.codec is nil")
    }
    let (data, mutable err) = encode(rpc_info.preloader_info.codec, msg)
    if err != nil {
        return err
    }
    let materialized_data = data.materialize()
    data.free()
    p.encoded_data = mem::BufferSlice { (materialized_data as mem::SliceBuffer) }
    let mutable comp_data: mem::BufferSlice = nil
    (comp_data, p.pf, err) = compress(p.encoded_data, rpc_info.preloader_info.cp, rpc_info.preloader_info.comp, mem::default_buffer_pool())
    if err != nil {
        return err
    }
    if p.pf.is_compressed() {
        let materialized_comp_data = comp_data.materialize()
        comp_data.free()
        comp_data = mem::BufferSlice { (materialized_comp_data as mem::SliceBuffer) }
    }
    (p.hdr, p.payload) = msg_header(p.encoded_data, comp_data, p.pf)
    return nil
}
