// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Helper code for parsing a protocol buffer

module protolazy

import errors
import fmt
import io
import "google.golang.org/protobuf/encoding/protowire"

// BufferReader is a structure encapsulating a protobuf and a current position
export struct BufferReader {
    export buf: [byte] `json:"Buf" xml:"Buf,xdefault"`,
    export pos: integer `json:"Pos" xml:"Pos,xdefault"`,
}

// NewBufferReader creates a new BufferRead from a protobuf
export function new_buffer_reader(buf: [byte]) -> BufferReader {
    return BufferReader { buf: buf, pos: 0 }
}

let err_out_of_bounds = errors::new("protobuf decoding: out of bounds")

let err_overflow = errors::new("proto: integer overflow")

export function (mutable b: &BufferReader).decode_varint_slow() -> (uint64, Error) {
    let mutable x: uint64 = 0
    _ = x
    let mutable err: Error = nil
    _ = err
    let mutable i = b.pos
    let l = b.buf.length()
    {
        let mutable shift = (0 as uint)
        while shift < 64 {
            if i >= l {
                err = io::err_unexpected_eof
                return (x, err)
            }
            let v = b.buf[i]
            i += 1
            x |= ((v as uint64) & 0x7F) << shift
            if v < 0x80 {
                b.pos = i
                return (x, err)
            }
            shift += 7
        }
    }
    err = err_overflow
    return (x, err)
}

// decodeVarint decodes a varint at the current position
export function (mutable b: &BufferReader).decode_varint() -> (uint64, Error) {
    let mutable x: uint64 = 0
    _ = x
    let mutable i = b.pos
    let buf = b.buf
    if i >= buf.length() {
        return (0, io::err_unexpected_eof)
    } else if buf[i] < 0x80 {
        b.pos += 1
        return ((buf[i] as uint64), nil)
    } else if (buf.length() - i) < 10 {
        return b.decode_varint_slow()
    }
    let mutable v: uint64 = 0
    x = (buf[i] as uint64) & 127
    i += 1
    v = (buf[i] as uint64)
    i += 1
    x |= (v & 127) << 7
    if v < 128 {
        jump 'done
    }
    v = (buf[i] as uint64)
    i += 1
    x |= (v & 127) << 14
    if v < 128 {
        jump 'done
    }
    v = (buf[i] as uint64)
    i += 1
    x |= (v & 127) << 21
    if v < 128 {
        jump 'done
    }
    v = (buf[i] as uint64)
    i += 1
    x |= (v & 127) << 28
    if v < 128 {
        jump 'done
    }
    v = (buf[i] as uint64)
    i += 1
    x |= (v & 127) << 35
    if v < 128 {
        jump 'done
    }
    v = (buf[i] as uint64)
    i += 1
    x |= (v & 127) << 42
    if v < 128 {
        jump 'done
    }
    v = (buf[i] as uint64)
    i += 1
    x |= (v & 127) << 49
    if v < 128 {
        jump 'done
    }
    v = (buf[i] as uint64)
    i += 1
    x |= (v & 127) << 56
    if v < 128 {
        jump 'done
    }
    v = (buf[i] as uint64)
    i += 1
    x |= (v & 127) << 63
    if v < 128 {
        jump 'done
    }
    return (0, err_overflow)
    label 'done:
    b.pos = i
    return (x, nil)
}

// decodeVarint32 decodes a varint32 at the current position
export function (mutable b: &BufferReader).decode_varint32() -> (uint32, Error) {
    let mutable x: uint32 = 0
    _ = x
    let mutable i = b.pos
    let buf = b.buf
    if i >= buf.length() {
        return (0, io::err_unexpected_eof)
    } else if buf[i] < 0x80 {
        b.pos += 1
        return ((buf[i] as uint32), nil)
    } else if (buf.length() - i) < 5 {
        let (mutable v, err_1) = b.decode_varint_slow()
        return ((v as uint32), err_1)
    }
    let mutable v_1: uint32 = 0
    x = (buf[i] as uint32) & 127
    i += 1
    v_1 = (buf[i] as uint32)
    i += 1
    x |= (v_1 & 127) << 7
    if v_1 < 128 {
        jump 'done
    }
    v_1 = (buf[i] as uint32)
    i += 1
    x |= (v_1 & 127) << 14
    if v_1 < 128 {
        jump 'done
    }
    v_1 = (buf[i] as uint32)
    i += 1
    x |= (v_1 & 127) << 21
    if v_1 < 128 {
        jump 'done
    }
    v_1 = (buf[i] as uint32)
    i += 1
    x |= (v_1 & 127) << 28
    if v_1 < 128 {
        jump 'done
    }
    return (0, err_overflow)
    label 'done:
    b.pos = i
    return (x, nil)
}

// skipValue skips a value in the protobuf, based on the specified tag
export function (b: &BufferReader).skip_value(tag: uint32) -> Error {
    let mutable err: Error = nil
    _ = err
    let wire_type = tag & 0x7
    when (wire_type as protowire::Type) is {
        protowire::VARINT_TYPE => {
            err = b.skip_varint()
        }
        protowire::FIXED64_TYPE => {
            err = b.skip_fixed64()
        }
        protowire::BYTES_TYPE => {
            let mutable n: uint32 = 0
            (n, err) = b.decode_varint32()
            if err == nil {
                err = b.skip((n as integer))
            }
        }
        protowire::START_GROUP_TYPE => {
            err = b.skip_group(tag)
        }
        protowire::FIXED32_TYPE => {
            err = b.skip_fixed32()
        }
        _ => {
            err = fmt::errorf("Unexpected wire type (%d)", wire_type)
        }
    }
    return err
}

// skipGroup skips a group with the specified tag.  It executes efficiently using a tag stack
export function (b: &BufferReader).skip_group(mutable tag: uint32) -> Error {
    let mutable err: Error = nil
    _ = err
    let mutable tag_stack = ([uint32])::with_capacity(16)
    tag_stack = tag_stack.appending(tag)
    let mutable n: uint32 = 0
    while tag_stack.length() > 0 {
        (tag, err) = b.decode_varint32()
        if err != nil {
            return err
        }
        when ((tag & 0x7) as protowire::Type) is {
            protowire::VARINT_TYPE => {
                err = b.skip_varint()
            }
            protowire::FIXED64_TYPE => {
                err = b.skip(8)
            }
            protowire::BYTES_TYPE => {
                (n, err) = b.decode_varint32()
                if err == nil {
                    err = b.skip((n as integer))
                }
            }
            protowire::START_GROUP_TYPE => {
                tag_stack = tag_stack.appending(tag)
            }
            protowire::FIXED32_TYPE => {
                err = b.skip_fixed32()
            }
            protowire::END_GROUP_TYPE => {
                if proto_field_number(tag_stack[tag_stack.length() - 1]) == proto_field_number(tag) {
                    tag_stack = tag_stack[..<tag_stack.length() - 1]
                } else {
                    err = fmt::errorf("end group tag %d does not match begin group tag %d at pos %d", proto_field_number(tag), proto_field_number(tag_stack[tag_stack.length() - 1]), b.pos)
                }
            }
        }
        if err != nil {
            return err
        }
    }
    return nil
}

// skipVarint effiently skips a varint
export function (mutable b: &BufferReader).skip_varint() -> Error {
    let mutable i = b.pos
    if (b.buf.length() - i) < 10 {
        {
            let (_, err_1) = b.decode_varint_slow()
            if err_1 != nil {
                return err_1
            }
        }
        return nil
    }
    if b.buf[i] < 0x80 {
        jump 'out
    }
    i += 1
    if b.buf[i] < 0x80 {
        jump 'out
    }
    i += 1
    if b.buf[i] < 0x80 {
        jump 'out
    }
    i += 1
    if b.buf[i] < 0x80 {
        jump 'out
    }
    i += 1
    if b.buf[i] < 0x80 {
        jump 'out
    }
    i += 1
    if b.buf[i] < 0x80 {
        jump 'out
    }
    i += 1
    if b.buf[i] < 0x80 {
        jump 'out
    }
    i += 1
    if b.buf[i] < 0x80 {
        jump 'out
    }
    i += 1
    if b.buf[i] < 0x80 {
        jump 'out
    }
    i += 1
    if b.buf[i] < 0x80 {
        jump 'out
    }
    return err_overflow
    label 'out:
    b.pos = i + 1
    return nil
}

// skip skips the specified number of bytes
export function (mutable b: &BufferReader).skip(n: integer) -> Error {
    if b.buf.length() < (b.pos + n) {
        return io::err_unexpected_eof
    }
    b.pos += n
    return nil
}

// skipFixed64 skips a fixed64
export function (b: &BufferReader).skip_fixed64() -> Error {
    return b.skip(8)
}

// skipFixed32 skips a fixed32
export function (b: &BufferReader).skip_fixed32() -> Error {
    return b.skip(4)
}

// skipBytes skips a set of bytes
export function (b: &BufferReader).skip_bytes() -> Error {
    let mutable err: Error = nil
    _ = err
    let (n, _tmp) = b.decode_varint32()
    err = _tmp
    if err != nil {
        return err
    }
    return b.skip((n as integer))
}

// Done returns whether we are at the end of the protobuf
export function (b: &BufferReader).done() -> boolean {
    return b.pos == b.buf.length()
}

// Remaining returns how many bytes remain
export function (b: &BufferReader).remaining() -> integer {
    return b.buf.length() - b.pos
}
