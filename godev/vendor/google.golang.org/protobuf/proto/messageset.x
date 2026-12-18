// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module proto

import "google.golang.org/protobuf/encoding/protowire"
import "google.golang.org/protobuf/internal/encoding/messageset"
import "google.golang.org/protobuf/internal/errors"
import "google.golang.org/protobuf/internal/flags"
import "google.golang.org/protobuf/internal/order"
import "google.golang.org/protobuf/reflect/protoreflect"
import "google.golang.org/protobuf/reflect/protoregistry"

function (o: MarshalOptions).size_message_set(m: protoreflect::Message) -> integer {
    let mutable size_1: integer = 0
    _ = size_1
    m.range(function(fd: protoreflect::FieldDescriptor, v: protoreflect::Value) -> boolean {
        size_1 += messageset::size_field(fd.number())
        size_1 += protowire::size_tag(messageset::FIELD_MESSAGE)
        size_1 += protowire::size_bytes(o.size_1(v.message()))
        return true
    })
    size_1 += messageset::size_unknown(m.get_unknown())
    return size_1
}

function (o: MarshalOptions).marshal_message_set(mutable b: [byte], m: protoreflect::Message) -> ([byte], Error) {
    if not flags::PROTO_LEGACY {
        return (b, errors::new("no support for message_set_wire_format"))
    }
    let mutable field_order = order::any_field_order
    if o.deterministic {
        field_order = order::number_field_order
    }
    let mutable err: Error = nil
    order::range_fields(m, field_order, function(fd: protoreflect::FieldDescriptor, v: protoreflect::Value) -> boolean {
        (b, err) = o.marshal_message_set_field(b, fd, v)
        return err == nil
    })
    if err != nil {
        return (b, err)
    }
    return messageset::append_unknown(b, m.get_unknown())
}

function (o: MarshalOptions).marshal_message_set_field(mutable b: [byte], fd: protoreflect::FieldDescriptor, value: protoreflect::Value) -> ([byte], Error) {
    b = messageset::append_field_start(b, fd.number())
    b = protowire::append_tag(b, messageset::FIELD_MESSAGE, protowire::BYTES_TYPE)
    let calculated_size = o.size(value.message().interface())
    b = protowire::append_varint(b, (calculated_size as uint64))
    let before = b.length()
    let (_tmp, err) = o.marshal_message(b, value.message())
    b = _tmp
    if err != nil {
        return (b, err)
    }
    {
        let measured_size = b.length() - before
        if calculated_size != measured_size {
            return (nil, errors::mismatched_size_calculation(calculated_size, measured_size))
        }
    }
    b = messageset::append_field_end(b)
    return (b, nil)
}

function (o: UnmarshalOptions).unmarshal_message_set(b: [byte], m: protoreflect::Message) -> Error {
    if not flags::PROTO_LEGACY {
        return errors::new("no support for message_set_wire_format")
    }
    return messageset::unmarshal(b, false, function(num: protowire::Number, v: [byte]) -> Error {
        let err = o.unmarshal_message_set_field(m, num, v)
        if err == err_unknown {
            let mutable unknown = m.get_unknown()
            unknown = protowire::append_tag(unknown, num, protowire::BYTES_TYPE)
            unknown = protowire::append_bytes(unknown, v)
            m.set_unknown(unknown)
            return nil
        }
        return err
    })
}

function (o: UnmarshalOptions).unmarshal_message_set_field(m: protoreflect::Message, num: protowire::Number, v: [byte]) -> Error {
    let md = m.descriptor()
    if not md.extension_ranges().has(num) {
        return err_unknown
    }
    let (xt, err) = o.resolver.find_extension_by_number(md.full_name(), num)
    if err == protoregistry::not_found {
        return err_unknown
    }
    if err != nil {
        return errors::new("%v: unable to resolve extension %v: %v", md.full_name(), num, err)
    }
    let xd = xt.type_descriptor()
    {
        let err_1 = o.unmarshal_message(v, m.mutable(xd).message())
        if err_1 != nil {
            return err_1
        }
    }
    return nil
}
