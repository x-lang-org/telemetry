// Copyright 2017, OpenCensus Authors
//
// Licensed under the Apache License, Version 2.0 (the "License");
// you may not use this file except in compliance with the License.
// You may obtain a copy of the License at
//
//     http://www.apache.org/licenses/LICENSE-2.0
//
// Unless required by applicable law or agreed to in writing, software
// distributed under the License is distributed on an "AS IS" BASIS,
// WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
// See the License for the specific language governing permissions and
// limitations under the License.
//

// Package tagencoding contains the tag encoding
// used interally by the stats collector.

module tagencoding

// Values represent the encoded buffer for the values.
export struct Values {
    export buffer: [byte] `json:"Buffer" xml:"Buffer,xdefault"`,
    export write_index: integer `json:"WriteIndex" xml:"WriteIndex,xdefault"`,
    export read_index: integer `json:"ReadIndex" xml:"ReadIndex,xdefault"`,
}

function (mutable vb: &Values).grow_if_required(expected: integer) {
    if (vb.buffer.length() - vb.write_index) < expected {
        let tmp = ([byte])::with_length((2 * (vb.buffer.length() + 1)) + expected)
        tmp.copy_from(vb.buffer)
        vb.buffer = tmp
    }
}

// WriteValue is the helper method to encode Values from map[Key][]byte.
export function (mutable vb: &Values).write_value(v: [byte]) {
    let length = v.length() & 0xff
    vb.grow_if_required(1 + length)
    vb.buffer[vb.write_index] = (length as byte)
    vb.write_index += 1
    if length == 0 {
        return
    }
    vb.buffer[vb.write_index..].copy_from(v[..<length])
    vb.write_index += length
}

// ReadValue is the helper method to decode Values to a map[Key][]byte.
export function (mutable vb: &Values).read_value() -> [byte] {
    let length = (vb.buffer[vb.read_index] as integer)
    vb.read_index += 1
    if length == 0 {
        return nil
    }
    let v = ([byte])::with_length(length)
    let end_idx = vb.read_index + length
    v.copy_from(vb.buffer[vb.read_index..<end_idx])
    vb.read_index = end_idx
    return v
}

// Bytes returns a reference to already written bytes in the Buffer.
export function (vb: &Values).bytes() -> [byte] {
    return vb.buffer[..<vb.write_index]
}
