// Copyright 2016 Google Inc.  All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module uuid

import fmt

// MarshalText implements encoding.TextMarshaler.
export function (uuid: UUID).marshal_text() -> ([byte], Error) {
    let js: [byte; 36] = ([byte; 36])::zero()
    encode_hex(js[..], uuid)
    return (js[..], nil)
}

// UnmarshalText implements encoding.TextUnmarshaler.
export function (uuid: &UUID).unmarshal_text(data: [byte]) -> Error {
    let (id, err) = parse_bytes(data)
    if err != nil {
        return err
    }
    *uuid = id
    return nil
}

// MarshalBinary implements encoding.BinaryMarshaler.
export function (uuid: UUID).marshal_binary() -> ([byte], Error) {
    return (uuid[..], nil)
}

// UnmarshalBinary implements encoding.BinaryUnmarshaler.
export function (uuid: &UUID).unmarshal_binary(data: [byte]) -> Error {
    if data.length() != 16 {
        return fmt::errorf("invalid UUID (got %d bytes)", data.length())
    }
    uuid[..].copy_from(data)
    return nil
}
