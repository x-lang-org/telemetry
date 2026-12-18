// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module prototext

import fmt
import unicode.utf8
import "google.golang.org/protobuf/encoding/protowire"
import "google.golang.org/protobuf/internal/encoding/messageset"
import "google.golang.org/protobuf/internal/encoding/text"
import "google.golang.org/protobuf/internal/errors"
import "google.golang.org/protobuf/internal/flags"
import "google.golang.org/protobuf/internal/genid"
import "google.golang.org/protobuf/internal/pragma"
import "google.golang.org/protobuf/internal/set"
import "google.golang.org/protobuf/internal/strs"
import "google.golang.org/protobuf/proto"
import "google.golang.org/protobuf/reflect/protoreflect"
import "google.golang.org/protobuf/reflect/protoregistry"

// Unmarshal reads the given []byte into the given [proto.Message].
// The provided message must be mutable (e.g., a non-nil pointer to a message).
export function unmarshal(b: [byte], m: proto::Message) -> Error {
    return UnmarshalOptions {}.unmarshal(b, m)
}

// UnmarshalOptions is a configurable textproto format unmarshaler.
export struct UnmarshalOptions {
    export pragma::NoUnkeyedLiterals,
    export allow_partial: boolean `json:"AllowPartial" xml:"AllowPartial,xdefault"`,
    export discard_unknown: boolean `json:"DiscardUnknown" xml:"DiscardUnknown,xdefault"`,
    export resolver: interface { protoregistry::MessageTypeResolver; protoregistry::ExtensionTypeResolver } `json:"Resolver" xml:"Resolver,xdefault"`,
    export recursion_limit: integer `json:"RecursionLimit" xml:"RecursionLimit,xdefault"`,
}

// Unmarshal reads the given []byte and populates the given [proto.Message]
// using options in the UnmarshalOptions object.
// The provided message must be mutable (e.g., a non-nil pointer to a message).
export function (mutable o: UnmarshalOptions).unmarshal(b: [byte], m: proto::Message) -> Error {
    if o.recursion_limit == 0 {
        o.recursion_limit = protowire::DEFAULT_RECURSION_LIMIT
    }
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
    let dec = Decoder { Decoder: text::new_decoder(b), opts: o }
    {
        let err = dec.unmarshal_message(m.proto_reflect(), false)
        if err != nil {
            return err
        }
    }
    if o.allow_partial {
        return nil
    }
    return proto::check_initialized(m)
}

struct Decoder {
    export &text::Decoder,
    opts: UnmarshalOptions,
}

// newError returns an error object with position info.
function (d: Decoder).new_error(pos: integer, f: string, x: [any]...) -> Error {
    let (line, column) = d.position(pos)
    let head = fmt::sprintf("(line %d:%d): ", line, column)
    return errors::new(head + f, x...)
}

// unexpectedTokenError returns a syntax error for the given unexpected token.
function (d: Decoder).unexpected_token_error(tok: text::Token) -> Error {
    return d.syntax_error(tok.pos(), "unexpected token: %s", tok.raw_string())
}

// syntaxError returns a syntax error for given position.
function (d: Decoder).syntax_error(pos: integer, f: string, x: [any]...) -> Error {
    let (line, column) = d.position(pos)
    let head = fmt::sprintf("syntax error (line %d:%d): ", line, column)
    return errors::new(head + f, x...)
}

let err_recursion_depth = errors::new("exceeded maximum recursion depth")

// unmarshalMessage unmarshals into the given protoreflect.Message.
function (mutable d: Decoder).unmarshal_message(m: protoreflect::Message, check_delims: boolean) -> Error {
    {
        d.opts.recursion_limit -= 1
        if d.opts.recursion_limit < 0 {
            return err_recursion_depth
        }
    }
    let message_desc = m.descriptor()
    if not flags::PROTO_LEGACY and messageset::is_message_set(message_desc) {
        return errors::new("no support for proto1 MessageSets")
    }
    if message_desc.full_name() == genid::ANY_MESSAGE_FULLNAME {
        return d.unmarshal_any(m, check_delims)
    }
    if check_delims {
        let (tok, err) = d.read()
        if err != nil {
            return err
        }
        if tok.kind() != text::MESSAGE_OPEN {
            return d.unexpected_token_error(tok)
        }
    }
    let seen_nums: set::Ints = set::Ints {}
    let seen_oneofs: set::Ints = set::Ints {}
    let field_descs = message_desc.fields()
    loop {
        let (tok_1, err_1) = d.read()
        if err_1 != nil {
            return err_1
        }
        {
            let typ = tok_1.kind()
            when typ is {
                text::NAME => {
                }
                text::EOF => {
                    if check_delims {
                        return text::err_unexpected_eof
                    }
                    return nil
                }
                _ => {
                    if check_delims and (typ == text::MESSAGE_CLOSE) {
                        return nil
                    }
                    return d.unexpected_token_error(tok_1)
                }
            }
        }
        let mutable name: protoreflect::Name = ""
        let mutable fd: protoreflect::FieldDescriptor = nil
        let mutable xt: protoreflect::ExtensionType = nil
        let mutable xt_err: Error = nil
        let mutable is_field_number_name: boolean = false
        when tok_1.name_kind() is {
            text::IDENT_NAME => {
                name = (tok_1.ident_name() as protoreflect::Name)
                fd = field_descs.by_text_name((name as string))
            }
            text::TYPE_NAME => {
                (xt, xt_err) = d.opts.resolver.find_extension_by_name((tok_1.type_name() as protoreflect::FullName))
            }
            text::FIELD_NUMBER => {
                is_field_number_name = true
                let num = (tok_1.field_number() as protoreflect::FieldNumber)
                if not num.is_valid() {
                    return d.new_error(tok_1.pos(), "invalid field number: %d", num)
                }
                fd = field_descs.by_number(num)
                if fd == nil {
                    (xt, xt_err) = d.opts.resolver.find_extension_by_number(message_desc.full_name(), num)
                }
            }
        }
        if xt != nil {
            fd = xt.type_descriptor()
            if not message_desc.extension_ranges().has(fd.number()) or (fd.containing_message().full_name() != message_desc.full_name()) {
                return d.new_error(tok_1.pos(), "message %v cannot be extended by %v", message_desc.full_name(), fd.full_name())
            }
        } else if (xt_err != nil) and (xt_err != protoregistry::not_found) {
            return d.new_error(tok_1.pos(), "unable to resolve [%s]: %v", tok_1.raw_string(), xt_err)
        }
        if fd == nil {
            if d.opts.discard_unknown or message_desc.reserved_names().has(name) {
                d.skip_value()
                continue
            }
            return d.new_error(tok_1.pos(), "unknown field: %v", tok_1.raw_string())
        }
        if is_field_number_name {
            return d.new_error(tok_1.pos(), "cannot specify field by number: %v", tok_1.raw_string())
        }
        when {
            fd.is_list() => {
                let kind = fd.kind()
                if (kind != protoreflect::MESSAGE_KIND) and (kind != protoreflect::GROUP_KIND) and not tok_1.has_separator() {
                    return d.syntax_error(tok_1.pos(), "missing field separator :")
                }
                let list = m.mutable(fd).list()
                {
                    let err_2 = d.unmarshal_list(fd, list)
                    if err_2 != nil {
                        return err_2
                    }
                }
            }
            fd.is_map() => {
                let mmap = m.mutable(fd).map()
                {
                    let err_3 = d.unmarshal_map(fd, mmap)
                    if err_3 != nil {
                        return err_3
                    }
                }
            }
            _ => {
                let kind_1 = fd.kind()
                if (kind_1 != protoreflect::MESSAGE_KIND) and (kind_1 != protoreflect::GROUP_KIND) and not tok_1.has_separator() {
                    return d.syntax_error(tok_1.pos(), "missing field separator :")
                }
                {
                    let od = fd.containing_oneof()
                    if od != nil {
                        let idx = (od.index() as uint64)
                        if seen_oneofs.has(idx) {
                            return d.new_error(tok_1.pos(), "error parsing %q, oneof %v is already set", tok_1.raw_string(), od.full_name())
                        }
                        seen_oneofs.set(idx)
                    }
                }
                let num_1 = (fd.number() as uint64)
                if seen_nums.has(num_1) {
                    return d.new_error(tok_1.pos(), "non-repeated field %q is repeated", tok_1.raw_string())
                }
                {
                    let err_4 = d.unmarshal_singular(fd, m)
                    if err_4 != nil {
                        return err_4
                    }
                }
                seen_nums.set(num_1)
            }
        }
    }
    return nil
}

// unmarshalSingular unmarshals a non-repeated field value specified by the
// given FieldDescriptor.
function (d: Decoder).unmarshal_singular(fd: protoreflect::FieldDescriptor, m: protoreflect::Message) -> Error {
    let mutable val: protoreflect::Value = protoreflect::Value {}
    let mutable err: Error = nil
    when fd.kind() is {
        protoreflect::MESSAGE_KIND | protoreflect::GROUP_KIND => {
            val = m.new_field(fd)
            err = d.unmarshal_message(val.message(), true)
        }
        _ => {
            (val, err) = d.unmarshal_scalar(fd)
        }
    }
    if err == nil {
        m.set(fd, val)
    }
    return err
}

// unmarshalScalar unmarshals a scalar/enum protoreflect.Value specified by the
// given FieldDescriptor.
function (d: Decoder).unmarshal_scalar(fd: protoreflect::FieldDescriptor) -> (protoreflect::Value, Error) {
    let (tok, err) = d.read()
    if err != nil {
        return (protoreflect::Value {}, err)
    }
    if tok.kind() != text::SCALAR {
        return (protoreflect::Value {}, d.unexpected_token_error(tok))
    }
    let kind = fd.kind()
    when kind is {
        protoreflect::BOOL_KIND => {
            {
                let (b, ok) = tok.bool()
                if ok {
                    return (protoreflect::value_of_bool(b), nil)
                }
            }
        }
        protoreflect::INT32_KIND | protoreflect::SINT32_KIND | protoreflect::SFIXED32_KIND => {
            {
                let (n, ok_1) = tok.int32()
                if ok_1 {
                    return (protoreflect::value_of_int32(n), nil)
                }
            }
        }
        protoreflect::INT64_KIND | protoreflect::SINT64_KIND | protoreflect::SFIXED64_KIND => {
            {
                let (n_1, ok_2) = tok.int64()
                if ok_2 {
                    return (protoreflect::value_of_int64(n_1), nil)
                }
            }
        }
        protoreflect::UINT32_KIND | protoreflect::FIXED32_KIND => {
            {
                let (n_2, ok_3) = tok.uint32()
                if ok_3 {
                    return (protoreflect::value_of_uint32(n_2), nil)
                }
            }
        }
        protoreflect::UINT64_KIND | protoreflect::FIXED64_KIND => {
            {
                let (n_3, ok_4) = tok.uint64()
                if ok_4 {
                    return (protoreflect::value_of_uint64(n_3), nil)
                }
            }
        }
        protoreflect::FLOAT_KIND => {
            {
                let (n_4, ok_5) = tok.float32()
                if ok_5 {
                    return (protoreflect::value_of_float32(n_4), nil)
                }
            }
        }
        protoreflect::DOUBLE_KIND => {
            {
                let (n_5, ok_6) = tok.float64()
                if ok_6 {
                    return (protoreflect::value_of_float64(n_5), nil)
                }
            }
        }
        protoreflect::STRING_KIND => {
            {
                let (s, ok_7) = tok.string()
                if ok_7 {
                    if strs::enforce_utf8(fd) and not utf8::valid_string(s) {
                        return (protoreflect::Value {}, d.new_error(tok.pos(), "contains invalid UTF-8"))
                    }
                    return (protoreflect::value_of_string(s), nil)
                }
            }
        }
        protoreflect::BYTES_KIND => {
            {
                let (b_1, ok_8) = tok.string()
                if ok_8 {
                    return (protoreflect::value_of_bytes((b_1 as [byte])), nil)
                }
            }
        }
        protoreflect::ENUM_KIND => {
            {
                let (lit, ok_9) = tok.enum()
                if ok_9 {
                    {
                        let enum_val = fd.enum().values().by_name((lit as protoreflect::Name))
                        if enum_val != nil {
                            return (protoreflect::value_of_enum(enum_val.number()), nil)
                        }
                    }
                }
            }
            {
                let (num, ok_10) = tok.int32()
                if ok_10 {
                    return (protoreflect::value_of_enum((num as protoreflect::EnumNumber)), nil)
                }
            }
        }
        _ => {
            panic(fmt::sprintf("invalid scalar kind %v", kind))
        }
    }
    return (protoreflect::Value {}, d.new_error(tok.pos(), "invalid value for %v type: %v", kind, tok.raw_string()))
}

// unmarshalList unmarshals into given protoreflect.List. A list value can
// either be in [] syntax or simply just a single scalar/message value.
function (d: Decoder).unmarshal_list(fd: protoreflect::FieldDescriptor, list: protoreflect::List) -> Error {
    let (tok, err) = d.peek()
    if err != nil {
        return err
    }
    when fd.kind() is {
        protoreflect::MESSAGE_KIND | protoreflect::GROUP_KIND => {
            when tok.kind() is {
                text::LIST_OPEN => {
                    d.read()
                    loop {
                        let (tok_1, err_1) = d.peek()
                        if err_1 != nil {
                            return err_1
                        }
                        when tok_1.kind() is {
                            text::LIST_CLOSE => {
                                d.read()
                                return nil
                            }
                            text::MESSAGE_OPEN => {
                                let pval = list.new_element()
                                {
                                    let err_2 = d.unmarshal_message(pval.message(), true)
                                    if err_2 != nil {
                                        return err_2
                                    }
                                }
                                list.append(pval)
                            }
                            _ => {
                                return d.unexpected_token_error(tok_1)
                            }
                        }
                    }
                }
                text::MESSAGE_OPEN => {
                    let pval_1 = list.new_element()
                    {
                        let err_3 = d.unmarshal_message(pval_1.message(), true)
                        if err_3 != nil {
                            return err_3
                        }
                    }
                    list.append(pval_1)
                    return nil
                }
            }
        }
        _ => {
            when tok.kind() is {
                text::LIST_OPEN => {
                    d.read()
                    loop {
                        let (tok_2, err_4) = d.peek()
                        if err_4 != nil {
                            return err_4
                        }
                        when tok_2.kind() is {
                            text::LIST_CLOSE => {
                                d.read()
                                return nil
                            }
                            text::SCALAR => {
                                let (pval_2, err_5) = d.unmarshal_scalar(fd)
                                if err_5 != nil {
                                    return err_5
                                }
                                list.append(pval_2)
                            }
                            _ => {
                                return d.unexpected_token_error(tok_2)
                            }
                        }
                    }
                }
                text::SCALAR => {
                    let (pval_3, err_6) = d.unmarshal_scalar(fd)
                    if err_6 != nil {
                        return err_6
                    }
                    list.append(pval_3)
                    return nil
                }
            }
        }
    }
    return d.unexpected_token_error(tok)
}

// unmarshalMap unmarshals into given protoreflect.Map. A map value is a
// textproto message containing {key: <kvalue>, value: <mvalue>}.
function (mutable d: Decoder).unmarshal_map(fd: protoreflect::FieldDescriptor, mmap: protoreflect::Map) -> Error {
    {
        d.opts.recursion_limit -= 1
        if d.opts.recursion_limit < 0 {
            return err_recursion_depth
        }
    }
    let mutable unmarshal_map_value: () -> (protoreflect::Value, Error) = nil
    when fd.map_value().kind() is {
        protoreflect::MESSAGE_KIND | protoreflect::GROUP_KIND => {
            unmarshal_map_value = function() -> (protoreflect::Value, Error) {
                let pval = mmap.new_value()
                {
                    let err = d.unmarshal_message(pval.message(), true)
                    if err != nil {
                        return (protoreflect::Value {}, err)
                    }
                }
                return (pval, nil)
            }
        }
        _ => {
            unmarshal_map_value = function() -> (protoreflect::Value, Error) {
                return d.unmarshal_scalar(fd.map_value())
            }
        }
    }
    let (tok, err_1) = d.read()
    if err_1 != nil {
        return err_1
    }
    when tok.kind() is {
        text::MESSAGE_OPEN => {
            return d.unmarshal_map_entry(fd, mmap, unmarshal_map_value)
        }
        text::LIST_OPEN => {
            loop {
                let (tok_1, err_2) = d.read()
                if err_2 != nil {
                    return err_2
                }
                when tok_1.kind() is {
                    text::LIST_CLOSE => {
                        return nil
                    }
                    text::MESSAGE_OPEN => {
                        {
                            let err_3 = d.unmarshal_map_entry(fd, mmap, unmarshal_map_value)
                            if err_3 != nil {
                                return err_3
                            }
                        }
                    }
                    _ => {
                        return d.unexpected_token_error(tok_1)
                    }
                }
            }
        }
        _ => {
            return d.unexpected_token_error(tok)
        }
    }
}

// unmarshalMap unmarshals into given protoreflect.Map. A map value is a
// textproto message containing {key: <kvalue>, value: <mvalue>}.
function (d: Decoder).unmarshal_map_entry(fd: protoreflect::FieldDescriptor, mmap: protoreflect::Map, unmarshal_map_value: () -> (protoreflect::Value, Error)) -> Error {
    let mutable key: protoreflect::MapKey = protoreflect::MapKey {}
    let mutable pval: protoreflect::Value = protoreflect::Value {}
    label 'loop_:
    loop {
        let (tok, mutable err) = d.read()
        if err != nil {
            return err
        }
        when tok.kind() is {
            text::NAME => {
                if tok.name_kind() != text::IDENT_NAME {
                    if not d.opts.discard_unknown {
                        return d.new_error(tok.pos(), "unknown map entry field %q", tok.raw_string())
                    }
                    d.skip_value()
                    continue 'loop_
                }
            }
            text::MESSAGE_CLOSE => {
                break 'loop_
            }
            _ => {
                return d.unexpected_token_error(tok)
            }
        }
        {
            let name = (tok.ident_name() as protoreflect::Name)
            when name is {
                genid::MAP_ENTRY_KEY_FIELD_NAME => {
                    if not tok.has_separator() {
                        return d.syntax_error(tok.pos(), "missing field separator :")
                    }
                    if key.is_valid() {
                        return d.new_error(tok.pos(), "map entry %q cannot be repeated", name)
                    }
                    let (val, mutable err_1) = d.unmarshal_scalar(fd.map_key())
                    if err_1 != nil {
                        return err_1
                    }
                    key = val.map_key()
                }
                genid::MAP_ENTRY_VALUE_FIELD_NAME => {
                    {
                        let kind = fd.map_value().kind()
                        if (kind != protoreflect::MESSAGE_KIND) and (kind != protoreflect::GROUP_KIND) {
                            if not tok.has_separator() {
                                return d.syntax_error(tok.pos(), "missing field separator :")
                            }
                        }
                    }
                    if pval.is_valid() {
                        return d.new_error(tok.pos(), "map entry %q cannot be repeated", name)
                    }
                    (pval, err) = unmarshal_map_value()
                    if err != nil {
                        return err
                    }
                }
                _ => {
                    if not d.opts.discard_unknown {
                        return d.new_error(tok.pos(), "unknown map entry field %q", name)
                    }
                    d.skip_value()
                }
            }
        }
    }
    if not key.is_valid() {
        key = fd.map_key().default().map_key()
    }
    if not pval.is_valid() {
        when fd.map_value().kind() is {
            protoreflect::MESSAGE_KIND | protoreflect::GROUP_KIND => {
                pval = mmap.new_value()
            }
            _ => {
                pval = fd.map_value().default()
            }
        }
    }
    mmap.set(key, pval)
    return nil
}

// unmarshalAny unmarshals an Any textproto. It can either be in expanded form
// or non-expanded form.
function (d: Decoder).unmarshal_any(m: protoreflect::Message, check_delims: boolean) -> Error {
    let mutable type_url: string = ""
    let mutable b_value: [byte] = nil
    let mutable seen_type_url: boolean = false
    let mutable seen_value: boolean = false
    let mutable is_expanded: boolean = false
    if check_delims {
        let (tok, mutable err) = d.read()
        if err != nil {
            return err
        }
        if tok.kind() != text::MESSAGE_OPEN {
            return d.unexpected_token_error(tok)
        }
    }
    label 'loop_:
    loop {
        let (tok_1, mutable err_1) = d.read()
        if err_1 != nil {
            return err_1
        }
        {
            let typ = tok_1.kind()
            if typ != text::NAME {
                if check_delims {
                    if typ == text::MESSAGE_CLOSE {
                        break 'loop_
                    }
                } else if typ == text::EOF {
                    break 'loop_
                }
                return d.unexpected_token_error(tok_1)
            }
        }
        when tok_1.name_kind() is {
            text::IDENT_NAME => {
                if not tok_1.has_separator() {
                    return d.syntax_error(tok_1.pos(), "missing field separator :")
                }
                {
                    let name = (tok_1.ident_name() as protoreflect::Name)
                    when name is {
                        genid::ANY_TYPE_URL_FIELD_NAME => {
                            if seen_type_url {
                                return d.new_error(tok_1.pos(), "duplicate %v field", genid::ANY_TYPE_URL_FIELD_FULLNAME)
                            }
                            if is_expanded {
                                return d.new_error(tok_1.pos(), "conflict with [%s] field", type_url)
                            }
                            let (tok_2, mutable err_2) = d.read()
                            if err_2 != nil {
                                return err_2
                            }
                            let mutable ok: boolean = false
                            (type_url, ok) = tok_2.string()
                            if not ok {
                                return d.new_error(tok_2.pos(), "invalid %v field value: %v", genid::ANY_TYPE_URL_FIELD_FULLNAME, tok_2.raw_string())
                            }
                            seen_type_url = true
                        }
                        genid::ANY_VALUE_FIELD_NAME => {
                            if seen_value {
                                return d.new_error(tok_1.pos(), "duplicate %v field", genid::ANY_VALUE_FIELD_FULLNAME)
                            }
                            if is_expanded {
                                return d.new_error(tok_1.pos(), "conflict with [%s] field", type_url)
                            }
                            let (tok_3, mutable err_3) = d.read()
                            if err_3 != nil {
                                return err_3
                            }
                            let (s, mutable ok_1) = tok_3.string()
                            if not ok_1 {
                                return d.new_error(tok_3.pos(), "invalid %v field value: %v", genid::ANY_VALUE_FIELD_FULLNAME, tok_3.raw_string())
                            }
                            b_value = (s as [byte])
                            seen_value = true
                        }
                        _ => {
                            if not d.opts.discard_unknown {
                                return d.new_error(tok_1.pos(), "invalid field name %q in %v message", tok_1.raw_string(), genid::ANY_MESSAGE_FULLNAME)
                            }
                        }
                    }
                }
            }
            text::TYPE_NAME => {
                if is_expanded {
                    return d.new_error(tok_1.pos(), "cannot have more than one type")
                }
                if seen_type_url {
                    return d.new_error(tok_1.pos(), "conflict with type_url field")
                }
                type_url = tok_1.type_name()
                let mutable err_4: Error = nil
                (b_value, err_4) = d.unmarshal_expanded_any(type_url, tok_1.pos())
                if err_4 != nil {
                    return err_4
                }
                is_expanded = true
            }
            _ => {
                if not d.opts.discard_unknown {
                    return d.new_error(tok_1.pos(), "invalid field name %q in %v message", tok_1.raw_string(), genid::ANY_MESSAGE_FULLNAME)
                }
            }
        }
    }
    let fds = m.descriptor().fields()
    if type_url.length() > 0 {
        m.set(fds.by_number(genid::ANY_TYPE_URL_FIELD_NUMBER), protoreflect::value_of_string(type_url))
    }
    if b_value.length() > 0 {
        m.set(fds.by_number(genid::ANY_VALUE_FIELD_NUMBER), protoreflect::value_of_bytes(b_value))
    }
    return nil
}

function (d: Decoder).unmarshal_expanded_any(type_url: string, pos: integer) -> ([byte], Error) {
    let (mt, mutable err) = d.opts.resolver.find_message_by_url(type_url)
    if err != nil {
        return (nil, d.new_error(pos, "unable to resolve message [%v]: %v", type_url, err))
    }
    let m = mt.new()
    {
        let mutable err_1 = d.unmarshal_message(m, true)
        if err_1 != nil {
            return (nil, err_1)
        }
    }
    let (b, _tmp) = proto::MarshalOptions { allow_partial: true, deterministic: true }.marshal(m.interface())
    err = _tmp
    if err != nil {
        return (nil, d.new_error(pos, "error in marshaling message into Any.value: %v", err))
    }
    return (b, nil)
}

// skipValue makes the decoder parse a field value in order to advance the read
// to the next field. It relies on Read returning an error if the types are not
// in valid sequence.
function (d: Decoder).skip_value() -> Error {
    let (tok, err) = d.read()
    if err != nil {
        return err
    }
    when tok.kind() is {
        text::MESSAGE_OPEN => {
            return d.skip_message_value()
        }
        text::LIST_OPEN => {
            loop {
                let (tok_1, err_1) = d.read()
                if err_1 != nil {
                    return err_1
                }
                when tok_1.kind() is {
                    text::LIST_CLOSE => {
                        return nil
                    }
                    text::MESSAGE_OPEN => {
                        {
                            let err_2 = d.skip_message_value()
                            if err_2 != nil {
                                return err_2
                            }
                        }
                    }
                    _ => {
                    }
                }
            }
        }
    }
    return nil
}

// skipMessageValue makes the decoder parse and skip over all fields in a
// message. It assumes that the previous read type is MessageOpen.
function (d: Decoder).skip_message_value() -> Error {
    loop {
        let (tok, err) = d.read()
        if err != nil {
            return err
        }
        when tok.kind() is {
            text::MESSAGE_CLOSE => {
                return nil
            }
            text::NAME => {
                {
                    let err_1 = d.skip_value()
                    if err_1 != nil {
                        return err_1
                    }
                }
            }
        }
    }
}
