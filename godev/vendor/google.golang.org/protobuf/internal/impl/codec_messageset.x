// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module impl

import sort
import "google.golang.org/protobuf/encoding/protowire"
import "google.golang.org/protobuf/internal/encoding/messageset"
import "google.golang.org/protobuf/internal/errors"
import "google.golang.org/protobuf/internal/flags"

function size_message_set(mi: &MessageInfo, p: Pointer_1, opts: MarshalOptions) -> integer {
    let mutable size: integer = 0
    _ = size
    if not flags::PROTO_LEGACY {
        return 0
    }
    let ext = *p.apply(mi.extension_offset).extensions()
    for (_, x) in ext {
        let xi = get_extension_field_info(x.type())
        if xi.funcs.size == nil {
            continue
        }
        let (num, _) = protowire::decode_tag(xi.wiretag)
        size += messageset::size_field(num)
        if fully_lazy_extensions(opts) {
            {
                let lb = x.lazy_buffer()
                if lb != nil {
                    size += (protowire::size_tag(messageset::FIELD_MESSAGE) + lb.length()) - xi.tagsize
                    continue
                }
            }
        }
        size += xi.funcs.size(x.value(), protowire::size_tag(messageset::FIELD_MESSAGE), opts)
    }
    {
        let u = mi.get_unknown_bytes(p)
        if u != nil {
            size += messageset::size_unknown(*u)
        }
    }
    return size
}

function marshal_message_set(mi: &MessageInfo, mutable b: [byte], p: Pointer_1, opts: MarshalOptions) -> ([byte], Error) {
    if not flags::PROTO_LEGACY {
        return (b, errors::new("no support for message_set_wire_format"))
    }
    let ext = *p.apply(mi.extension_offset).extensions()
    when ext.length() is {
        0 => {
        }
        1 => {
            for (_, x) in ext {
                let mutable err: Error = nil
                (b, err) = marshal_message_set_field(mi, b, x, opts)
                if err != nil {
                    return (b, err)
                }
            }
        }
        _ => {
            let mutable keys = ([integer])::with_capacity(ext.length())
            for (k, _) in ext {
                keys = keys.appending((k as integer))
            }
            sort::ints(keys)
            for k_1 in keys {
                let mutable err_1: Error = nil
                (b, err_1) = marshal_message_set_field(mi, b, ext[(k_1 as int32)], opts)
                if err_1 != nil {
                    return (b, err_1)
                }
            }
        }
    }
    {
        let u = mi.get_unknown_bytes(p)
        if u != nil {
            let mutable err_2: Error = nil
            (b, err_2) = messageset::append_unknown(b, *u)
            if err_2 != nil {
                return (b, err_2)
            }
        }
    }
    return (b, nil)
}

function marshal_message_set_field(mi: &MessageInfo, mutable b: [byte], x: ExtensionField, opts: MarshalOptions) -> ([byte], Error) {
    let xi = get_extension_field_info(x.type())
    let (num, _) = protowire::decode_tag(xi.wiretag)
    b = messageset::append_field_start(b, num)
    if fully_lazy_extensions(opts) {
        {
            let lb = x.lazy_buffer()
            if lb != nil {
                b = protowire::append_varint(b, protowire::encode_tag(messageset::FIELD_MESSAGE, protowire::BYTES_TYPE))
                b = b.extend(lb[xi.tagsize..])
                b = messageset::append_field_end(b)
                return (b, nil)
            }
        }
    }
    let (_tmp, err) = xi.funcs.marshal(b, x.value(), protowire::encode_tag(messageset::FIELD_MESSAGE, protowire::BYTES_TYPE), opts)
    b = _tmp
    if err != nil {
        return (b, err)
    }
    b = messageset::append_field_end(b)
    return (b, nil)
}

function unmarshal_message_set(mi: &MessageInfo, b: [byte], p: Pointer_1, opts: UnmarshalOptions) -> (UnmarshalOutput, Error) {
    let mutable out: UnmarshalOutput = UnmarshalOutput {}
    _ = out
    let mutable err: Error = nil
    _ = err
    if not flags::PROTO_LEGACY {
        return (out, errors::new("no support for message_set_wire_format"))
    }
    let ep = p.apply(mi.extension_offset).extensions()
    if *ep == nil {
        *ep = ({int32: ExtensionField})::new()
    }
    let ext = *ep
    let mutable initialized = true
    err = messageset::unmarshal(b, true, function(num: protowire::Number, v: [byte]) -> Error {
        let (o, err_1) = mi.unmarshal_extension(v, num, protowire::BYTES_TYPE, ext, opts)
        if err_1 == err_unknown {
            let u = mi.mutable_unknown_bytes(p)
            *u = protowire::append_tag(*u, num, protowire::BYTES_TYPE)
            *u = (*u).extend(v)
            return nil
        }
        if not o.initialized {
            initialized = false
        }
        return err_1
    })
    out.n = b.length()
    out.initialized = initialized
    return (out, err)
}
