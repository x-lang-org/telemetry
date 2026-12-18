/*
 *
 * Copyright 2014 gRPC authors.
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

import "google.golang.org/grpc/encoding"
import "google.golang.org/grpc/encoding/proto" as _
import "google.golang.org/grpc/mem"

// baseCodec captures the new encoding.CodecV2 interface without the Name
// function, allowing it to be implemented by older Codec and encoding.Codec
// implementations. The omitted Name function is only needed for the register in
// the encoding package and is not part of the core functionality.
interface BaseCodec {
    function marshal(v: any) -> (mem::BufferSlice, Error)
    function unmarshal(data: mem::BufferSlice, v: any) -> Error
}

// getCodec returns an encoding.CodecV2 for the codec of the given name (if
// registered). Initially checks the V2 registry with encoding.GetCodecV2 and
// returns the V2 codec if it is registered. Otherwise, it checks the V1 registry
// with encoding.GetCodec and if it is registered wraps it with newCodecV1Bridge
// to turn it into an encoding.CodecV2. Returns nil otherwise.
function get_codec(name: string) -> encoding::CodecV2 {
    {
        let codec_v1 = encoding::get_codec(name)
        if codec_v1 != nil {
            return new_codec_v1_bridge(codec_v1)
        }
    }
    return encoding::get_codec_v2(name)
}

function new_codec_v0_bridge(c: Codec) -> BaseCodec {
    return CodecV0Bridge { codec: c }
}

function new_codec_v1_bridge(c: encoding::Codec) -> encoding::CodecV2 {
    return CodecV1Bridge { CodecV0Bridge: CodecV0Bridge { codec: c }, name_field: c.name() }
}

let _: BaseCodec = CodecV0Bridge {}

struct CodecV0Bridge {
    codec: interface { function marshal(v: any) -> ([byte], Error); function unmarshal(data: [byte], v: any) -> Error },
}

export function (c: CodecV0Bridge).marshal(v: any) -> (mem::BufferSlice, Error) {
    let (data, err) = c.codec.marshal(v)
    if err != nil {
        return (nil, err)
    }
    return (mem::BufferSlice { (data as mem::SliceBuffer) }, nil)
}

export function (c: CodecV0Bridge).unmarshal(data: mem::BufferSlice, v: any) -> Error {
    return c.codec.unmarshal(data.materialize(), v)
}

let _: encoding::CodecV2 = CodecV1Bridge {}

struct CodecV1Bridge {
    private CodecV0Bridge,
    name_field: string,
}

export function (c: CodecV1Bridge).name() -> string {
    return c.name_field
}

// Codec defines the interface gRPC uses to encode and decode messages.
// Note that implementations of this interface must be thread safe;
// a Codec's methods can be called from concurrent goroutines.
//
// Deprecated: use encoding.Codec instead.
export interface Codec {
    function marshal(v: any) -> ([byte], Error)
    function unmarshal(data: [byte], v: any) -> Error
    function string() -> string
}
