// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module protojson

import encoding.base64
import fmt
import math
import strconv
import strings
import "google.golang.org/protobuf/encoding/protowire"
import "google.golang.org/protobuf/internal/encoding/json"
import "google.golang.org/protobuf/internal/encoding/messageset"
import "google.golang.org/protobuf/internal/errors"
import "google.golang.org/protobuf/internal/flags"
import "google.golang.org/protobuf/internal/genid"
import "google.golang.org/protobuf/internal/pragma"
import "google.golang.org/protobuf/internal/set"
import "google.golang.org/protobuf/proto"
import "google.golang.org/protobuf/reflect/protoreflect"
import "google.golang.org/protobuf/reflect/protoregistry"

// Unmarshal reads the given []byte into the given [proto.Message].
// The provided message must be mutable (e.g., a non-nil pointer to a message).
export function unmarshal(b: [byte], m: proto::Message) -> Error {
    return UnmarshalOptions {}.unmarshal(b, m)
}

// UnmarshalOptions is a configurable JSON format parser.
export struct UnmarshalOptions {
    export pragma::NoUnkeyedLiterals,
    export allow_partial: boolean `json:"AllowPartial" xml:"AllowPartial,xdefault"`,
    export discard_unknown: boolean `json:"DiscardUnknown" xml:"DiscardUnknown,xdefault"`,
    export resolver: interface { protoregistry::MessageTypeResolver; protoregistry::ExtensionTypeResolver } `json:"Resolver" xml:"Resolver,xdefault"`,
    export recursion_limit: integer `json:"RecursionLimit" xml:"RecursionLimit,xdefault"`,
}

// Unmarshal reads the given []byte and populates the given [proto.Message]
// using options in the UnmarshalOptions object.
// It will clear the message first before setting the fields.
// If it returns an error, the given message may be partially set.
// The provided message must be mutable (e.g., a non-nil pointer to a message).
export function (o: UnmarshalOptions).unmarshal(b: [byte], m: proto::Message) -> Error {
    return o.unmarshal_1(b, m)
}

// unmarshal is a centralized function that all unmarshal operations go through.
// For profiling purposes, avoid changing the name of this function or
// introducing other code paths for unmarshal that do not go through this.
function (mutable o: UnmarshalOptions).unmarshal_1(b: [byte], m: proto::Message) -> Error {
    proto::reset(m)
    if o.resolver == nil {
        o.resolver = protoregistry::global_types
    }
    if o.recursion_limit == 0 {
        o.recursion_limit = protowire::DEFAULT_RECURSION_LIMIT
    }
    let dec = Decoder { Decoder: json::new_decoder(b), opts: o }
    {
        let err = dec.unmarshal_message(m.proto_reflect(), false)
        if err != nil {
            return err
        }
    }
    let (tok, err_1) = dec.read()
    if err_1 != nil {
        return err_1
    }
    if tok.kind() != json::EOF {
        return dec.unexpected_token_error(tok)
    }
    if o.allow_partial {
        return nil
    }
    return proto::check_initialized(m)
}

struct Decoder {
    export &json::Decoder,
    opts: UnmarshalOptions,
}

// newError returns an error object with position info.
function (d: Decoder).new_error(pos: integer, f: string, x: [any]...) -> Error {
    let (line, column) = d.position(pos)
    let head = fmt::sprintf("(line %d:%d): ", line, column)
    return errors::new(head + f, x...)
}

// unexpectedTokenError returns a syntax error for the given unexpected token.
function (d: Decoder).unexpected_token_error(tok: json::Token) -> Error {
    return d.syntax_error(tok.pos(), "unexpected token %s", tok.raw_string())
}

// syntaxError returns a syntax error for given position.
function (d: Decoder).syntax_error(pos: integer, f: string, x: [any]...) -> Error {
    let (line, column) = d.position(pos)
    let head = fmt::sprintf("syntax error (line %d:%d): ", line, column)
    return errors::new(head + f, x...)
}

// unmarshalMessage unmarshals a message into the given protoreflect.Message.
function (mutable d: Decoder).unmarshal_message(m: protoreflect::Message, skip_type_url: boolean) -> Error {
    d.opts.recursion_limit -= 1
    if d.opts.recursion_limit < 0 {
        return errors::new("exceeded max recursion depth")
    }
    {
        let unmarshal_1 = well_known_type_unmarshaler(m.descriptor().full_name())
        if unmarshal_1 != nil {
            return unmarshal_1(d, m)
        }
    }
    let (tok, err) = d.read()
    if err != nil {
        return err
    }
    if tok.kind() != json::OBJECT_OPEN {
        return d.unexpected_token_error(tok)
    }
    let message_desc = m.descriptor()
    if not flags::PROTO_LEGACY and messageset::is_message_set(message_desc) {
        return errors::new("no support for proto1 MessageSets")
    }
    let seen_nums: set::Ints = set::Ints {}
    let seen_oneofs: set::Ints = set::Ints {}
    let field_descs = message_desc.fields()
    loop {
        let (tok_1, err_1) = d.read()
        if err_1 != nil {
            return err_1
        }
        when tok_1.kind() is {
            _ => {
                return d.unexpected_token_error(tok_1)
            }
            json::OBJECT_CLOSE => {
                return nil
            }
            json::NAME => {
            }
        }
        let name = tok_1.name()
        if skip_type_url and (name == "@type") {
            d.read()
            continue
        }
        let mutable fd: protoreflect::FieldDescriptor = nil
        if strings::has_prefix(name, "[") and strings::has_suffix(name, "]") {
            let ext_name = (name[1..<name.length() - 1] as protoreflect::FullName)
            let (ext_type, err_2) = d.opts.resolver.find_extension_by_name(ext_name)
            if (err_2 != nil) and (err_2 != protoregistry::not_found) {
                return d.new_error(tok_1.pos(), "unable to resolve %s: %v", tok_1.raw_string(), err_2)
            }
            if ext_type != nil {
                fd = ext_type.type_descriptor()
                if not message_desc.extension_ranges().has(fd.number()) or (fd.containing_message().full_name() != message_desc.full_name()) {
                    return d.new_error(tok_1.pos(), "message %v cannot be extended by %v", message_desc.full_name(), fd.full_name())
                }
            }
        } else {
            fd = field_descs.by_json_name(name)
            if fd == nil {
                fd = field_descs.by_text_name(name)
            }
        }
        if fd == nil {
            if d.opts.discard_unknown {
                {
                    let err_3 = d.skip_json_value()
                    if err_3 != nil {
                        return err_3
                    }
                }
                continue
            }
            return d.new_error(tok_1.pos(), "unknown field %v", tok_1.raw_string())
        }
        let num = (fd.number() as uint64)
        if seen_nums.has(num) {
            return d.new_error(tok_1.pos(), "duplicate field %v", tok_1.raw_string())
        }
        seen_nums.set(num)
        {
            let (tok_2, _) = d.peek()
            if (tok_2.kind() == json::NULL) and not is_known_value(fd) and not is_null_value(fd) {
                d.read()
                continue
            }
        }
        when {
            fd.is_list() => {
                let list = m.mutable(fd).list()
                {
                    let err_4 = d.unmarshal_list(list, fd)
                    if err_4 != nil {
                        return err_4
                    }
                }
            }
            fd.is_map() => {
                let mmap = m.mutable(fd).map()
                {
                    let err_5 = d.unmarshal_map(mmap, fd)
                    if err_5 != nil {
                        return err_5
                    }
                }
            }
            _ => {
                {
                    let od = fd.containing_oneof()
                    if od != nil {
                        let idx = (od.index() as uint64)
                        if seen_oneofs.has(idx) {
                            return d.new_error(tok_1.pos(), "error parsing %s, oneof %v is already set", tok_1.raw_string(), od.full_name())
                        }
                        seen_oneofs.set(idx)
                    }
                }
                {
                    let err_6 = d.unmarshal_singular(m, fd)
                    if err_6 != nil {
                        return err_6
                    }
                }
            }
        }
    }
}

function is_known_value(fd: protoreflect::FieldDescriptor) -> boolean {
    let md = fd.message()
    return (md != nil) and (md.full_name() == genid::VALUE_MESSAGE_FULLNAME)
}

function is_null_value(fd: protoreflect::FieldDescriptor) -> boolean {
    let ed = fd.enum()
    return (ed != nil) and (ed.full_name() == genid::NULL_VALUE_ENUM_FULLNAME)
}

// unmarshalSingular unmarshals to the non-repeated field specified
// by the given FieldDescriptor.
function (d: Decoder).unmarshal_singular(m: protoreflect::Message, fd: protoreflect::FieldDescriptor) -> Error {
    let mutable val: protoreflect::Value = protoreflect::Value {}
    let mutable err: Error = nil
    when fd.kind() is {
        protoreflect::MESSAGE_KIND | protoreflect::GROUP_KIND => {
            val = m.new_field(fd)
            err = d.unmarshal_message(val.message(), false)
        }
        _ => {
            (val, err) = d.unmarshal_scalar(fd)
        }
    }
    if err != nil {
        return err
    }
    if val.is_valid() {
        m.set(fd, val)
    }
    return nil
}

// unmarshalScalar unmarshals to a scalar/enum protoreflect.Value specified by
// the given FieldDescriptor.
function (d: Decoder).unmarshal_scalar(fd: protoreflect::FieldDescriptor) -> (protoreflect::Value, Error) {
    const B32: integer = 32
    const B64: integer = 64
    let (tok, err) = d.read()
    if err != nil {
        return (protoreflect::Value {}, err)
    }
    let kind = fd.kind()
    when kind is {
        protoreflect::BOOL_KIND => {
            if tok.kind() == json::BOOL {
                return (protoreflect::value_of_bool(tok.bool()), nil)
            }
        }
        protoreflect::INT32_KIND | protoreflect::SINT32_KIND | protoreflect::SFIXED32_KIND => {
            {
                let (v, ok) = unmarshal_int(tok, B32)
                if ok {
                    return (v, nil)
                }
            }
        }
        protoreflect::INT64_KIND | protoreflect::SINT64_KIND | protoreflect::SFIXED64_KIND => {
            {
                let (v_1, ok_1) = unmarshal_int(tok, B64)
                if ok_1 {
                    return (v_1, nil)
                }
            }
        }
        protoreflect::UINT32_KIND | protoreflect::FIXED32_KIND => {
            {
                let (v_2, ok_2) = unmarshal_uint(tok, B32)
                if ok_2 {
                    return (v_2, nil)
                }
            }
        }
        protoreflect::UINT64_KIND | protoreflect::FIXED64_KIND => {
            {
                let (v_3, ok_3) = unmarshal_uint(tok, B64)
                if ok_3 {
                    return (v_3, nil)
                }
            }
        }
        protoreflect::FLOAT_KIND => {
            {
                let (v_4, ok_4) = unmarshal_float(tok, B32)
                if ok_4 {
                    return (v_4, nil)
                }
            }
        }
        protoreflect::DOUBLE_KIND => {
            {
                let (v_5, ok_5) = unmarshal_float(tok, B64)
                if ok_5 {
                    return (v_5, nil)
                }
            }
        }
        protoreflect::STRING_KIND => {
            if tok.kind() == json::STRING {
                return (protoreflect::value_of_string(tok.parsed_string()), nil)
            }
        }
        protoreflect::BYTES_KIND => {
            {
                let (v_6, ok_6) = unmarshal_bytes(tok)
                if ok_6 {
                    return (v_6, nil)
                }
            }
        }
        protoreflect::ENUM_KIND => {
            {
                let (v_7, ok_7) = unmarshal_enum(tok, fd, d.opts.discard_unknown)
                if ok_7 {
                    return (v_7, nil)
                }
            }
        }
        _ => {
            panic(fmt::sprintf("unmarshalScalar: invalid scalar kind %v", kind))
        }
    }
    return (protoreflect::Value {}, d.new_error(tok.pos(), "invalid value for %v field %v: %v", kind, fd.json_name(), tok.raw_string()))
}

function unmarshal_int(tok: json::Token, bit_size: integer) -> (protoreflect::Value, boolean) {
    when tok.kind() is {
        json::NUMBER => {
            return get_int(tok, bit_size)
        }
        json::STRING => {
            let s = strings::trim_space(tok.parsed_string())
            if s.length() != tok.parsed_string().length() {
                return (protoreflect::Value {}, false)
            }
            let dec = json::new_decoder((s as [byte]))
            let (tok_1, err) = dec.read()
            if err != nil {
                return (protoreflect::Value {}, false)
            }
            {
                let (next, err_1) = dec.read()
                if (err_1 != nil) or (next.kind() != json::EOF) {
                    return (protoreflect::Value {}, false)
                }
            }
            return get_int(tok_1, bit_size)
        }
    }
    return (protoreflect::Value {}, false)
}

function get_int(tok: json::Token, bit_size: integer) -> (protoreflect::Value, boolean) {
    let (n, ok) = tok.int(bit_size)
    if not ok {
        return (protoreflect::Value {}, false)
    }
    if bit_size == 32 {
        return (protoreflect::value_of_int32((n as int32)), true)
    }
    return (protoreflect::value_of_int64(n), true)
}

function unmarshal_uint(tok: json::Token, bit_size: integer) -> (protoreflect::Value, boolean) {
    when tok.kind() is {
        json::NUMBER => {
            return get_uint(tok, bit_size)
        }
        json::STRING => {
            let s = strings::trim_space(tok.parsed_string())
            if s.length() != tok.parsed_string().length() {
                return (protoreflect::Value {}, false)
            }
            let dec = json::new_decoder((s as [byte]))
            let (tok_1, err) = dec.read()
            if err != nil {
                return (protoreflect::Value {}, false)
            }
            {
                let (next, err_1) = dec.read()
                if (err_1 != nil) or (next.kind() != json::EOF) {
                    return (protoreflect::Value {}, false)
                }
            }
            return get_uint(tok_1, bit_size)
        }
    }
    return (protoreflect::Value {}, false)
}

function get_uint(tok: json::Token, bit_size: integer) -> (protoreflect::Value, boolean) {
    let (n, ok) = tok.uint(bit_size)
    if not ok {
        return (protoreflect::Value {}, false)
    }
    if bit_size == 32 {
        return (protoreflect::value_of_uint32((n as uint32)), true)
    }
    return (protoreflect::value_of_uint64(n), true)
}

function unmarshal_float(tok: json::Token, bit_size: integer) -> (protoreflect::Value, boolean) {
    when tok.kind() is {
        json::NUMBER => {
            return get_float(tok, bit_size)
        }
        json::STRING => {
            let s = tok.parsed_string()
            when s is {
                "NaN" => {
                    if bit_size == 32 {
                        return (protoreflect::value_of_float32((math::nan() as float32)), true)
                    }
                    return (protoreflect::value_of_float64(math::nan()), true)
                }
                "Infinity" => {
                    if bit_size == 32 {
                        return (protoreflect::value_of_float32((math::inf(+1) as float32)), true)
                    }
                    return (protoreflect::value_of_float64(math::inf(+1)), true)
                }
                "-Infinity" => {
                    if bit_size == 32 {
                        return (protoreflect::value_of_float32((math::inf(-1) as float32)), true)
                    }
                    return (protoreflect::value_of_float64(math::inf(-1)), true)
                }
            }
            if s.length() != strings::trim_space(s).length() {
                return (protoreflect::Value {}, false)
            }
            let dec = json::new_decoder((s as [byte]))
            let (tok_1, err) = dec.read()
            if err != nil {
                return (protoreflect::Value {}, false)
            }
            {
                let (next, err_1) = dec.read()
                if (err_1 != nil) or (next.kind() != json::EOF) {
                    return (protoreflect::Value {}, false)
                }
            }
            return get_float(tok_1, bit_size)
        }
    }
    return (protoreflect::Value {}, false)
}

function get_float(tok: json::Token, bit_size: integer) -> (protoreflect::Value, boolean) {
    let (n, ok) = tok.float(bit_size)
    if not ok {
        return (protoreflect::Value {}, false)
    }
    if bit_size == 32 {
        return (protoreflect::value_of_float32((n as float32)), true)
    }
    return (protoreflect::value_of_float64(n), true)
}

function unmarshal_bytes(tok: json::Token) -> (protoreflect::Value, boolean) {
    if tok.kind() != json::STRING {
        return (protoreflect::Value {}, false)
    }
    let s = tok.parsed_string()
    let mutable enc = base64::std_encoding
    if strings::contains_any(s, "-_") {
        enc = base64::url_encoding
    }
    if (s.length() % 4) != 0 {
        enc = enc.with_padding(base64::NO_PADDING)
    }
    let (b, err) = enc.decode_string(s)
    if err != nil {
        return (protoreflect::Value {}, false)
    }
    return (protoreflect::value_of_bytes(b), true)
}

function unmarshal_enum(tok: json::Token, fd: protoreflect::FieldDescriptor, discard_unknown: boolean) -> (protoreflect::Value, boolean) {
    when tok.kind() is {
        json::STRING => {
            let s = tok.parsed_string()
            {
                let enum_val = fd.enum().values().by_name((s as protoreflect::Name))
                if enum_val != nil {
                    return (protoreflect::value_of_enum(enum_val.number()), true)
                }
            }
            if discard_unknown {
                return (protoreflect::Value {}, true)
            }
        }
        json::NUMBER => {
            {
                let (n, ok) = tok.int(32)
                if ok {
                    return (protoreflect::value_of_enum((n as protoreflect::EnumNumber)), true)
                }
            }
        }
        json::NULL => {
            if is_null_value(fd) {
                return (protoreflect::value_of_enum(0), true)
            }
        }
    }
    return (protoreflect::Value {}, false)
}

function (d: Decoder).unmarshal_list(list: protoreflect::List, fd: protoreflect::FieldDescriptor) -> Error {
    let (tok, mutable err) = d.read()
    if err != nil {
        return err
    }
    if tok.kind() != json::ARRAY_OPEN {
        return d.unexpected_token_error(tok)
    }
    when fd.kind() is {
        protoreflect::MESSAGE_KIND | protoreflect::GROUP_KIND => {
            loop {
                let (tok_1, mutable err_1) = d.peek()
                if err_1 != nil {
                    return err_1
                }
                if tok_1.kind() == json::ARRAY_CLOSE {
                    d.read()
                    return nil
                }
                let val = list.new_element()
                {
                    let mutable err_2 = d.unmarshal_message(val.message(), false)
                    if err_2 != nil {
                        return err_2
                    }
                }
                list.append(val)
            }
        }
        _ => {
            loop {
                let (tok_2, mutable err_3) = d.peek()
                if err_3 != nil {
                    return err_3
                }
                if tok_2.kind() == json::ARRAY_CLOSE {
                    d.read()
                    return nil
                }
                let (val_1, _tmp) = d.unmarshal_scalar(fd)
                err_3 = _tmp
                if err_3 != nil {
                    return err_3
                }
                if val_1.is_valid() {
                    list.append(val_1)
                }
            }
        }
    }
    return nil
}

function (d: Decoder).unmarshal_map(mmap: protoreflect::Map, fd: protoreflect::FieldDescriptor) -> Error {
    let (tok, mutable err) = d.read()
    if err != nil {
        return err
    }
    if tok.kind() != json::OBJECT_OPEN {
        return d.unexpected_token_error(tok)
    }
    let mutable unmarshal_map_value: () -> (protoreflect::Value, Error) = nil
    when fd.map_value().kind() is {
        protoreflect::MESSAGE_KIND | protoreflect::GROUP_KIND => {
            unmarshal_map_value = function() -> (protoreflect::Value, Error) {
                let val = mmap.new_value()
                {
                    let err_1 = d.unmarshal_message(val.message(), false)
                    if err_1 != nil {
                        return (protoreflect::Value {}, err_1)
                    }
                }
                return (val, nil)
            }
        }
        _ => {
            unmarshal_map_value = function() -> (protoreflect::Value, Error) {
                return d.unmarshal_scalar(fd.map_value())
            }
        }
    }
    label 'loop_:
    loop {
        let (tok_1, mutable err_2) = d.read()
        if err_2 != nil {
            return err_2
        }
        when tok_1.kind() is {
            _ => {
                return d.unexpected_token_error(tok_1)
            }
            json::OBJECT_CLOSE => {
                break 'loop_
            }
            json::NAME => {
            }
        }
        let (pkey, _tmp) = d.unmarshal_map_key(tok_1, fd.map_key())
        err_2 = _tmp
        if err_2 != nil {
            return err_2
        }
        if mmap.has(pkey) {
            return d.new_error(tok_1.pos(), "duplicate map key %v", tok_1.raw_string())
        }
        let (pval, _tmp_1) = unmarshal_map_value()
        err_2 = _tmp_1
        if err_2 != nil {
            return err_2
        }
        if pval.is_valid() {
            mmap.set(pkey, pval)
        }
    }
    return nil
}

// unmarshalMapKey converts given token of Name kind into a protoreflect.MapKey.
// A map key type is any integral or string type.
function (d: Decoder).unmarshal_map_key(tok: json::Token, fd: protoreflect::FieldDescriptor) -> (protoreflect::MapKey, Error) {
    const B32 = 32
    const B64 = 64
    const BASE10 = 10
    let name = tok.name()
    let kind = fd.kind()
    when kind is {
        protoreflect::STRING_KIND => {
            return (protoreflect::value_of_string(name).map_key(), nil)
        }
        protoreflect::BOOL_KIND => {
            when name is {
                "true" => {
                    return (protoreflect::value_of_bool(true).map_key(), nil)
                }
                "false" => {
                    return (protoreflect::value_of_bool(false).map_key(), nil)
                }
            }
        }
        protoreflect::INT32_KIND | protoreflect::SINT32_KIND | protoreflect::SFIXED32_KIND => {
            {
                let (n, err) = strconv::parse_int(name, BASE10, B32)
                if err == nil {
                    return (protoreflect::value_of_int32((n as int32)).map_key(), nil)
                }
            }
        }
        protoreflect::INT64_KIND | protoreflect::SINT64_KIND | protoreflect::SFIXED64_KIND => {
            {
                let (n_1, err_1) = strconv::parse_int(name, BASE10, B64)
                if err_1 == nil {
                    return (protoreflect::value_of_int64((n_1 as int64)).map_key(), nil)
                }
            }
        }
        protoreflect::UINT32_KIND | protoreflect::FIXED32_KIND => {
            {
                let (n_2, err_2) = strconv::parse_uint(name, BASE10, B32)
                if err_2 == nil {
                    return (protoreflect::value_of_uint32((n_2 as uint32)).map_key(), nil)
                }
            }
        }
        protoreflect::UINT64_KIND | protoreflect::FIXED64_KIND => {
            {
                let (n_3, err_3) = strconv::parse_uint(name, BASE10, B64)
                if err_3 == nil {
                    return (protoreflect::value_of_uint64((n_3 as uint64)).map_key(), nil)
                }
            }
        }
        _ => {
            panic(fmt::sprintf("invalid kind for map key: %v", kind))
        }
    }
    return (protoreflect::MapKey {}, d.new_error(tok.pos(), "invalid value for %v key: %s", kind, tok.raw_string()))
}
