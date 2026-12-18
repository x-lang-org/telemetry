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

// Package proto defines the protobuf codec. Importing this package will
// register the codec.

module proto

import fmt
import "google.golang.org/grpc/encoding"
import "google.golang.org/grpc/mem"
import "google.golang.org/protobuf/proto"
import "google.golang.org/protobuf/protoadapt"

// Name is the name registered for the proto compressor.
export const NAME = "proto"

function init() {
    encoding::register_codec_v2(&CodecV2 {})
}

// codec is a CodecV2 implementation with protobuf. It is the default codec for
// gRPC.
struct CodecV2 {
}

export function (c: &CodecV2).marshal(v: any) -> (mem::BufferSlice, Error) {
    let mutable data: mem::BufferSlice = nil
    _ = data
    let vv = message_v2_of(v)
    if vv == nil {
        return (nil, fmt::errorf("proto: failed to marshal, message is %T, want proto.Message", v))
    }
    let size = proto::size(vv)
    let marshal_options = proto::MarshalOptions { use_cached_size: true }
    if mem::is_below_buffer_pooling_threshold(size) {
        let (buf, err_1) = marshal_options.marshal(vv)
        if err_1 != nil {
            return (nil, err_1)
        }
        data = data.appending((buf as mem::SliceBuffer))
    } else {
        let pool = mem::default_buffer_pool()
        let buf_1 = pool.get(size)
        {
            let (_, err_2) = marshal_options.marshal_append((*buf_1)[..<0], vv)
            if err_2 != nil {
                pool.put(buf_1)
                return (nil, err_2)
            }
        }
        data = data.appending(mem::new_buffer(buf_1, pool))
    }
    return (data, nil)
}

export function (c: &CodecV2).unmarshal(data: mem::BufferSlice, v: any) -> Error {
    let vv = message_v2_of(v)
    if vv == nil {
        return fmt::errorf("failed to unmarshal, message is %T, want proto.Message", v)
    }
    let buf = data.materialize_to_buffer(mem::default_buffer_pool())
    defer buf.free()
    return proto::unmarshal(buf.read_only_data(), vv)
}

function message_v2_of(v: any) -> proto::Message {
    when v is {
        protoadapt::MessageV1 as v_1 => {
            return protoadapt::message_v2_of(v_1)
        }
        protoadapt::MessageV2 as v_1 => {
            return v_1
        }
    }
    return nil
}

export function (c: &CodecV2).name() -> string {
    return NAME
}
