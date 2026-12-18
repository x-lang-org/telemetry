// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module proto

import "google.golang.org/protobuf/encoding/protowire"
import "google.golang.org/protobuf/internal/encoding/messageset"
import "google.golang.org/protobuf/reflect/protoreflect"
import "google.golang.org/protobuf/runtime/protoiface"

// Size returns the size in bytes of the wire-format encoding of m.
//
// Note that Size might return more bytes than Marshal will write in the case of
// lazily decoded messages that arrive in non-minimal wire format: see
// https://protobuf.dev/reference/go/size/ for more details.
export function size(m: Message) -> integer {
    return MarshalOptions {}.size(m)
}

// Size returns the size in bytes of the wire-format encoding of m.
//
// Note that Size might return more bytes than Marshal will write in the case of
// lazily decoded messages that arrive in non-minimal wire format: see
// https://protobuf.dev/reference/go/size/ for more details.
export function (o: MarshalOptions).size(m: Message) -> integer {
    if m == nil {
        return 0
    }
    return o.size_1(m.proto_reflect())
}

// size is a centralized function that all size operations go through.
// For profiling purposes, avoid changing the name of this function or
// introducing other code paths for size that do not go through this.
function (o: MarshalOptions).size_1(m: protoreflect::Message) -> integer {
    let methods = proto_methods(m)
    if (methods != nil) and (methods.size != nil) {
        let out = methods.size(protoiface::SizeInput { message: m, flags: o.flags() })
        return out.size
    }
    if (methods != nil) and (methods.marshal != nil) {
        let (out_1, _) = methods.marshal(protoiface::MarshalInput { message: m, flags: o.flags() })
        return out_1.buf.length()
    }
    return o.size_message_slow(m)
}

function (o: MarshalOptions).size_message_slow(m: protoreflect::Message) -> integer {
    let mutable size_1: integer = 0
    _ = size_1
    if messageset::is_message_set(m.descriptor()) {
        return o.size_message_set(m)
    }
    m.range(function(fd: protoreflect::FieldDescriptor, v: protoreflect::Value) -> boolean {
        size_1 += o.size_field(fd, v)
        return true
    })
    size_1 += m.get_unknown().length()
    return size_1
}

function (o: MarshalOptions).size_field(fd: protoreflect::FieldDescriptor, value: protoreflect::Value) -> integer {
    let num = fd.number()
    when {
        fd.is_list() => {
            return o.size_list(num, fd, value.list())
        }
        fd.is_map() => {
            return o.size_map(num, fd, value.map())
        }
        _ => {
            return protowire::size_tag(num) + o.size_singular(num, fd.kind(), value)
        }
    }
}

function (o: MarshalOptions).size_list(num: protowire::Number, fd: protoreflect::FieldDescriptor, list: protoreflect::List) -> integer {
    let mutable size_1: integer = 0
    _ = size_1
    let size_tag = protowire::size_tag(num)
    if fd.is_packed() and (list.len() > 0) {
        let mutable content = 0
        {
            let (mutable i, llen) = (0, list.len())
            while i < llen {
                content += o.size_singular(num, fd.kind(), list.get(i))
                i += 1
            }
        }
        return size_tag + protowire::size_bytes(content)
    }
    {
        let (mutable i_1, llen_1) = (0, list.len())
        while i_1 < llen_1 {
            size_1 += size_tag + o.size_singular(num, fd.kind(), list.get(i_1))
            i_1 += 1
        }
    }
    return size_1
}

function (o: MarshalOptions).size_map(num: protowire::Number, fd: protoreflect::FieldDescriptor, mapv: protoreflect::Map) -> integer {
    let mutable size_1: integer = 0
    _ = size_1
    let size_tag = protowire::size_tag(num)
    mapv.range(function(key: protoreflect::MapKey, value: protoreflect::Value) -> boolean {
        size_1 += size_tag
        size_1 += protowire::size_bytes(o.size_field(fd.map_key(), key.value()) + o.size_field(fd.map_value(), value))
        return true
    })
    return size_1
}
