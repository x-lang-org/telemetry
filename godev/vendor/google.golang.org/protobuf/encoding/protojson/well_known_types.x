// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module protojson

import bytes
import fmt
import math
import strconv
import strings
import time
import "google.golang.org/protobuf/internal/encoding/json"
import "google.golang.org/protobuf/internal/errors"
import "google.golang.org/protobuf/internal/genid"
import "google.golang.org/protobuf/internal/strs"
import "google.golang.org/protobuf/proto"
import "google.golang.org/protobuf/reflect/protoreflect"

type MarshalFunc = (Encoder, protoreflect::Message) -> Error

// wellKnownTypeMarshaler returns a marshal function if the message type
// has specialized serialization behavior. It returns nil otherwise.
function well_known_type_marshaler(name: protoreflect::FullName) -> MarshalFunc {
    if name.parent() == genid::GOOGLE_PROTOBUF_PACKAGE {
        when name.name() is {
            genid::ANY_MESSAGE_NAME => {
                return Encoder.marshal_any
            }
            genid::TIMESTAMP_MESSAGE_NAME => {
                return Encoder.marshal_timestamp
            }
            genid::DURATION_MESSAGE_NAME => {
                return Encoder.marshal_duration
            }
            genid::BOOL_VALUE_MESSAGE_NAME | genid::INT32_VALUE_MESSAGE_NAME | genid::INT64_VALUE_MESSAGE_NAME | genid::U_INT32_VALUE_MESSAGE_NAME | genid::U_INT64_VALUE_MESSAGE_NAME | genid::FLOAT_VALUE_MESSAGE_NAME | genid::DOUBLE_VALUE_MESSAGE_NAME | genid::STRING_VALUE_MESSAGE_NAME | genid::BYTES_VALUE_MESSAGE_NAME => {
                return Encoder.marshal_wrapper_type
            }
            genid::STRUCT_MESSAGE_NAME => {
                return Encoder.marshal_struct
            }
            genid::LIST_VALUE_MESSAGE_NAME => {
                return Encoder.marshal_list_value
            }
            genid::VALUE_MESSAGE_NAME => {
                return Encoder.marshal_known_value
            }
            genid::FIELD_MASK_MESSAGE_NAME => {
                return Encoder.marshal_field_mask
            }
            genid::EMPTY_MESSAGE_NAME => {
                return nil
            }
        }
    }
    return nil
}

type UnmarshalFunc = (Decoder, protoreflect::Message) -> Error

// wellKnownTypeUnmarshaler returns a unmarshal function if the message type
// has specialized serialization behavior. It returns nil otherwise.
function well_known_type_unmarshaler(name: protoreflect::FullName) -> UnmarshalFunc {
    if name.parent() == genid::GOOGLE_PROTOBUF_PACKAGE {
        when name.name() is {
            genid::ANY_MESSAGE_NAME => {
                return Decoder.unmarshal_any
            }
            genid::TIMESTAMP_MESSAGE_NAME => {
                return Decoder.unmarshal_timestamp
            }
            genid::DURATION_MESSAGE_NAME => {
                return Decoder.unmarshal_duration
            }
            genid::BOOL_VALUE_MESSAGE_NAME | genid::INT32_VALUE_MESSAGE_NAME | genid::INT64_VALUE_MESSAGE_NAME | genid::U_INT32_VALUE_MESSAGE_NAME | genid::U_INT64_VALUE_MESSAGE_NAME | genid::FLOAT_VALUE_MESSAGE_NAME | genid::DOUBLE_VALUE_MESSAGE_NAME | genid::STRING_VALUE_MESSAGE_NAME | genid::BYTES_VALUE_MESSAGE_NAME => {
                return Decoder.unmarshal_wrapper_type
            }
            genid::STRUCT_MESSAGE_NAME => {
                return Decoder.unmarshal_struct
            }
            genid::LIST_VALUE_MESSAGE_NAME => {
                return Decoder.unmarshal_list_value
            }
            genid::VALUE_MESSAGE_NAME => {
                return Decoder.unmarshal_known_value
            }
            genid::FIELD_MASK_MESSAGE_NAME => {
                return Decoder.unmarshal_field_mask
            }
            genid::EMPTY_MESSAGE_NAME => {
                return Decoder.unmarshal_empty
            }
        }
    }
    return nil
}

function (e: Encoder).marshal_any(m: protoreflect::Message) -> Error {
    let fds = m.descriptor().fields()
    let fd_type = fds.by_number(genid::ANY_TYPE_URL_FIELD_NUMBER)
    let fd_value = fds.by_number(genid::ANY_VALUE_FIELD_NUMBER)
    if not m.has(fd_type) {
        if not m.has(fd_value) {
            e.start_object()
            e.end_object()
            return nil
        } else {
            return errors::new("%s: %v is not set", genid::ANY_MESSAGE_FULLNAME, genid::ANY_TYPE_URL_FIELD_NAME)
        }
    }
    let type_val = m.get(fd_type)
    let value_val = m.get(fd_value)
    let type_url = type_val.string()
    let (emt, mutable err) = e.opts.resolver.find_message_by_url(type_url)
    if err != nil {
        return errors::new("%s: unable to resolve %q: %v", genid::ANY_MESSAGE_FULLNAME, type_url, err)
    }
    let em = emt.new()
    err = proto::UnmarshalOptions { allow_partial: true, resolver: e.opts.resolver }.unmarshal(value_val.bytes(), em.interface())
    if err != nil {
        return errors::new("%s: unable to unmarshal %q: %v", genid::ANY_MESSAGE_FULLNAME, type_url, err)
    }
    {
        let marshal_1 = well_known_type_marshaler(emt.descriptor().full_name())
        if marshal_1 != nil {
            e.start_object()
            defer e.end_object()
            e.write_name("@type")
            {
                let mutable err_1 = e.write_string(type_url)
                if err_1 != nil {
                    return err_1
                }
            }
            e.write_name("value")
            return marshal_1(e, em)
        }
    }
    {
        let mutable err_2 = e.marshal_message(em, type_url)
        if err_2 != nil {
            return err_2
        }
    }
    return nil
}

function (d: Decoder).unmarshal_any(m: protoreflect::Message) -> Error {
    let (start, mutable err) = d.peek()
    if err != nil {
        return err
    }
    if start.kind() != json::OBJECT_OPEN {
        return d.unexpected_token_error(start)
    }
    let dec = Decoder { Decoder: d.clone(), opts: UnmarshalOptions { recursion_limit: d.opts.recursion_limit } }
    let (tok, _tmp) = find_type_url(dec)
    err = _tmp
    when err is {
        err_empty_object => {
            d.read()
            d.read()
            return nil
        }
        err_missing_type => {
            if d.opts.discard_unknown {
                return d.skip_json_value()
            }
            return d.new_error(start.pos(), err.error())
        }
        _ => {
            if err != nil {
                return err
            }
        }
    }
    let type_url = tok.parsed_string()
    let (emt, _tmp_1) = d.opts.resolver.find_message_by_url(type_url)
    err = _tmp_1
    if err != nil {
        return d.new_error(tok.pos(), "unable to resolve %v: %q", tok.raw_string(), err)
    }
    let em = emt.new()
    {
        let unmarshal_1 = well_known_type_unmarshaler(emt.descriptor().full_name())
        if unmarshal_1 != nil {
            {
                let mutable err_1 = d.unmarshal_any_value(unmarshal_1, em)
                if err_1 != nil {
                    return err_1
                }
            }
        } else {
            {
                let mutable err_2 = d.unmarshal_message(em, true)
                if err_2 != nil {
                    return err_2
                }
            }
        }
    }
    let (b, _tmp_2) = proto::MarshalOptions { allow_partial: true, deterministic: true }.marshal(em.interface())
    err = _tmp_2
    if err != nil {
        return d.new_error(start.pos(), "error in marshaling Any.value field: %v", err)
    }
    let fds = m.descriptor().fields()
    let fd_type = fds.by_number(genid::ANY_TYPE_URL_FIELD_NUMBER)
    let fd_value = fds.by_number(genid::ANY_VALUE_FIELD_NUMBER)
    m.set(fd_type, protoreflect::value_of_string(type_url))
    m.set(fd_value, protoreflect::value_of_bytes(b))
    return nil
}

let err_empty_object = fmt::errorf("empty object")

let err_missing_type = fmt::errorf("missing \"@type\" field")

// findTypeURL returns the token for the "@type" field value from the given
// JSON bytes. It is expected that the given bytes start with json.ObjectOpen.
// It returns errEmptyObject if the JSON object is empty or errMissingType if
// @type field does not exist. It returns other error if the @type field is not
// valid or other decoding issues.
function find_type_url(d: Decoder) -> (json::Token, Error) {
    let mutable type_url: string = ""
    let mutable type_tok: json::Token = json::Token {}
    let mutable num_fields = 0
    d.read()
    label 'loop_:
    loop {
        let (tok, err) = d.read()
        if err != nil {
            return (json::Token {}, err)
        }
        when tok.kind() is {
            json::OBJECT_CLOSE => {
                if type_url == "" {
                    if num_fields > 0 {
                        return (json::Token {}, err_missing_type)
                    }
                    return (json::Token {}, err_empty_object)
                }
                break 'loop_
            }
            json::NAME => {
                num_fields += 1
                if tok.name() != "@type" {
                    {
                        let err_1 = d.skip_json_value()
                        if err_1 != nil {
                            return (json::Token {}, err_1)
                        }
                    }
                    continue
                }
                if type_url != "" {
                    return (json::Token {}, d.new_error(tok.pos(), "duplicate \"@type\" field"))
                }
                let (tok_1, err_2) = d.read()
                if err_2 != nil {
                    return (json::Token {}, err_2)
                }
                if tok_1.kind() != json::STRING {
                    return (json::Token {}, d.new_error(tok_1.pos(), "@type field value is not a string: %v", tok_1.raw_string()))
                }
                type_url = tok_1.parsed_string()
                if type_url == "" {
                    return (json::Token {}, d.new_error(tok_1.pos(), "@type field contains empty value"))
                }
                type_tok = tok_1
            }
        }
    }
    return (type_tok, nil)
}

// skipJSONValue parses a JSON value (null, boolean, string, number, object and
// array) in order to advance the read to the next JSON value. It relies on
// the decoder returning an error if the types are not in valid sequence.
function (d: Decoder).skip_json_value() -> Error {
    let mutable open: integer = 0
    loop {
        let (tok, err) = d.read()
        if err != nil {
            return err
        }
        when tok.kind() is {
            json::OBJECT_CLOSE | json::ARRAY_CLOSE => {
                open -= 1
            }
            json::OBJECT_OPEN | json::ARRAY_OPEN => {
                open += 1
                if open > d.opts.recursion_limit {
                    return errors::new("exceeded max recursion depth")
                }
            }
            json::EOF => {
                return errors::new("unexpected EOF")
            }
        }
        if open == 0 {
            return nil
        }
    }
}

// unmarshalAnyValue unmarshals the given custom-type message from the JSON
// object's "value" field.
function (d: Decoder).unmarshal_any_value(unmarshal_1: UnmarshalFunc, m: protoreflect::Message) -> Error {
    d.read()
    let mutable found: boolean = false
    loop {
        let (tok, err) = d.read()
        if err != nil {
            return err
        }
        when tok.kind() is {
            json::OBJECT_CLOSE => {
                if not found {
                    if m.descriptor().full_name() != genid::EMPTY_MESSAGE_FULLNAME {
                        return d.new_error(tok.pos(), "missing \"value\" field")
                    }
                }
                return nil
            }
            json::NAME => {
                when tok.name() is {
                    "@type" => {
                        d.read()
                    }
                    "value" => {
                        if found {
                            return d.new_error(tok.pos(), "duplicate \"value\" field")
                        }
                        {
                            let err_1 = unmarshal_1(d, m)
                            if err_1 != nil {
                                return err_1
                            }
                        }
                        found = true
                    }
                    _ => {
                        if d.opts.discard_unknown {
                            {
                                let err_2 = d.skip_json_value()
                                if err_2 != nil {
                                    return err_2
                                }
                            }
                            continue
                        }
                        return d.new_error(tok.pos(), "unknown field %v", tok.raw_string())
                    }
                }
            }
        }
    }
}

function (e: Encoder).marshal_wrapper_type(m: protoreflect::Message) -> Error {
    let fd = m.descriptor().fields().by_number(genid::WRAPPER_VALUE_VALUE_FIELD_NUMBER)
    let val = m.get(fd)
    return e.marshal_singular(val, fd)
}

function (d: Decoder).unmarshal_wrapper_type(m: protoreflect::Message) -> Error {
    let fd = m.descriptor().fields().by_number(genid::WRAPPER_VALUE_VALUE_FIELD_NUMBER)
    let (val, err) = d.unmarshal_scalar(fd)
    if err != nil {
        return err
    }
    m.set(fd, val)
    return nil
}

function (e: Encoder).marshal_empty(_: protoreflect::Message) -> Error {
    e.start_object()
    e.end_object()
    return nil
}

function (d: Decoder).unmarshal_empty(_: protoreflect::Message) -> Error {
    let (tok, err) = d.read()
    if err != nil {
        return err
    }
    if tok.kind() != json::OBJECT_OPEN {
        return d.unexpected_token_error(tok)
    }
    loop {
        let (tok_1, err_1) = d.read()
        if err_1 != nil {
            return err_1
        }
        when tok_1.kind() is {
            json::OBJECT_CLOSE => {
                return nil
            }
            json::NAME => {
                if d.opts.discard_unknown {
                    {
                        let err_2 = d.skip_json_value()
                        if err_2 != nil {
                            return err_2
                        }
                    }
                    continue
                }
                return d.new_error(tok_1.pos(), "unknown field %v", tok_1.raw_string())
            }
            _ => {
                return d.unexpected_token_error(tok_1)
            }
        }
    }
}

function (e: Encoder).marshal_struct(m: protoreflect::Message) -> Error {
    let fd = m.descriptor().fields().by_number(genid::STRUCT_FIELDS_FIELD_NUMBER)
    return e.marshal_map(m.get(fd).map(), fd)
}

function (d: Decoder).unmarshal_struct(m: protoreflect::Message) -> Error {
    let fd = m.descriptor().fields().by_number(genid::STRUCT_FIELDS_FIELD_NUMBER)
    return d.unmarshal_map(m.mutable(fd).map(), fd)
}

function (e: Encoder).marshal_list_value(m: protoreflect::Message) -> Error {
    let fd = m.descriptor().fields().by_number(genid::LIST_VALUE_VALUES_FIELD_NUMBER)
    return e.marshal_list(m.get(fd).list(), fd)
}

function (d: Decoder).unmarshal_list_value(m: protoreflect::Message) -> Error {
    let fd = m.descriptor().fields().by_number(genid::LIST_VALUE_VALUES_FIELD_NUMBER)
    return d.unmarshal_list(m.mutable(fd).list(), fd)
}

function (e: Encoder).marshal_known_value(m: protoreflect::Message) -> Error {
    let od = m.descriptor().oneofs().by_name(genid::VALUE_KIND_ONEOF_NAME)
    let fd = m.which_oneof(od)
    if fd == nil {
        return errors::new("%s: none of the oneof fields is set", genid::VALUE_MESSAGE_FULLNAME)
    }
    if fd.number() == genid::VALUE_NUMBER_VALUE_FIELD_NUMBER {
        {
            let v = m.get(fd).float()
            if math::is_nan(v) or math::is_inf(v, 0) {
                return errors::new("%s: invalid %v value", genid::VALUE_NUMBER_VALUE_FIELD_FULLNAME, v)
            }
        }
    }
    return e.marshal_singular(m.get(fd), fd)
}

function (d: Decoder).unmarshal_known_value(m: protoreflect::Message) -> Error {
    let (tok, err) = d.peek()
    if err != nil {
        return err
    }
    let mutable fd: protoreflect::FieldDescriptor = nil
    let mutable val: protoreflect::Value = protoreflect::Value {}
    when tok.kind() is {
        json::NULL => {
            d.read()
            fd = m.descriptor().fields().by_number(genid::VALUE_NULL_VALUE_FIELD_NUMBER)
            val = protoreflect::value_of_enum(0)
        }
        json::BOOL => {
            let (tok_1, err_1) = d.read()
            if err_1 != nil {
                return err_1
            }
            fd = m.descriptor().fields().by_number(genid::VALUE_BOOL_VALUE_FIELD_NUMBER)
            val = protoreflect::value_of_bool(tok_1.bool())
        }
        json::NUMBER => {
            let (tok_2, err_2) = d.read()
            if err_2 != nil {
                return err_2
            }
            fd = m.descriptor().fields().by_number(genid::VALUE_NUMBER_VALUE_FIELD_NUMBER)
            let mutable ok: boolean = false
            (val, ok) = unmarshal_float(tok_2, 64)
            if not ok {
                return d.new_error(tok_2.pos(), "invalid %v: %v", genid::VALUE_MESSAGE_FULLNAME, tok_2.raw_string())
            }
        }
        json::STRING => {
            let (tok_3, err_3) = d.read()
            if err_3 != nil {
                return err_3
            }
            fd = m.descriptor().fields().by_number(genid::VALUE_STRING_VALUE_FIELD_NUMBER)
            val = protoreflect::value_of_string(tok_3.parsed_string())
        }
        json::OBJECT_OPEN => {
            fd = m.descriptor().fields().by_number(genid::VALUE_STRUCT_VALUE_FIELD_NUMBER)
            val = m.new_field(fd)
            {
                let err_4 = d.unmarshal_struct(val.message())
                if err_4 != nil {
                    return err_4
                }
            }
        }
        json::ARRAY_OPEN => {
            fd = m.descriptor().fields().by_number(genid::VALUE_LIST_VALUE_FIELD_NUMBER)
            val = m.new_field(fd)
            {
                let err_5 = d.unmarshal_list_value(val.message())
                if err_5 != nil {
                    return err_5
                }
            }
        }
        _ => {
            return d.new_error(tok.pos(), "invalid %v: %v", genid::VALUE_MESSAGE_FULLNAME, tok.raw_string())
        }
    }
    m.set(fd, val)
    return nil
}

const SECONDS_IN_NANOS = 999999999
const MAX_SECONDS_IN_DURATION = 315576000000

function (e: Encoder).marshal_duration(m: protoreflect::Message) -> Error {
    let fds = m.descriptor().fields()
    let fd_seconds = fds.by_number(genid::DURATION_SECONDS_FIELD_NUMBER)
    let fd_nanos = fds.by_number(genid::DURATION_NANOS_FIELD_NUMBER)
    let secs_val = m.get(fd_seconds)
    let nanos_val = m.get(fd_nanos)
    let mutable secs = secs_val.int()
    let mutable nanos = nanos_val.int()
    if (secs < -MAX_SECONDS_IN_DURATION) or (secs > MAX_SECONDS_IN_DURATION) {
        return errors::new("%s: seconds out of range %v", genid::DURATION_MESSAGE_FULLNAME, secs)
    }
    if (nanos < -SECONDS_IN_NANOS) or (nanos > SECONDS_IN_NANOS) {
        return errors::new("%s: nanos out of range %v", genid::DURATION_MESSAGE_FULLNAME, nanos)
    }
    if ((secs > 0) and (nanos < 0)) or ((secs < 0) and (nanos > 0)) {
        return errors::new("%s: signs of seconds and nanos do not match", genid::DURATION_MESSAGE_FULLNAME)
    }
    let mutable sign: string = ""
    if (secs < 0) or (nanos < 0) {
        (sign, secs, nanos) = ("-", -1 * secs, -1 * nanos)
    }
    let mutable x = fmt::sprintf("%s%d.%09d", sign, secs, nanos)
    x = strings::trim_suffix(x, "000")
    x = strings::trim_suffix(x, "000")
    x = strings::trim_suffix(x, ".000")
    e.write_string(x + "s")
    return nil
}

function (d: Decoder).unmarshal_duration(m: protoreflect::Message) -> Error {
    let (tok, err) = d.read()
    if err != nil {
        return err
    }
    if tok.kind() != json::STRING {
        return d.unexpected_token_error(tok)
    }
    let (secs, nanos, ok) = parse_duration(tok.parsed_string())
    if not ok {
        return d.new_error(tok.pos(), "invalid %v value %v", genid::DURATION_MESSAGE_FULLNAME, tok.raw_string())
    }
    if (secs < -MAX_SECONDS_IN_DURATION) or (secs > MAX_SECONDS_IN_DURATION) {
        return d.new_error(tok.pos(), "%v value out of range: %v", genid::DURATION_MESSAGE_FULLNAME, tok.raw_string())
    }
    let fds = m.descriptor().fields()
    let fd_seconds = fds.by_number(genid::DURATION_SECONDS_FIELD_NUMBER)
    let fd_nanos = fds.by_number(genid::DURATION_NANOS_FIELD_NUMBER)
    m.set(fd_seconds, protoreflect::value_of_int64(secs))
    m.set(fd_nanos, protoreflect::value_of_int32(nanos))
    return nil
}

// parseDuration parses the given input string for seconds and nanoseconds value
// for the Duration JSON format. The format is a decimal number with a suffix
// 's'. It can have optional plus/minus sign. There needs to be at least an
// integer or fractional part. Fractional part is limited to 9 digits only for
// nanoseconds precision, regardless of whether there are trailing zero digits.
// Example values are 1s, 0.1s, 1.s, .1s, +1s, -1s, -.1s.
function parse_duration(input: string) -> (int64, int32, boolean) {
    let mutable b = (input as [byte])
    let size = b.length()
    if size < 2 {
        return (0, 0, false)
    }
    if b[size - 1] != 's' {
        return (0, 0, false)
    }
    b = b[..<size - 1]
    let mutable neg: boolean = false
    when b[0] is {
        '-' => {
            neg = true
            b = b[1..]
        }
        '+' => {
            b = b[1..]
        }
    }
    if b.length() == 0 {
        return (0, 0, false)
    }
    let mutable intp: [byte] = nil
    when {
        (b[0] == '0') => {
            b = b[1..]
        }
        (('1' <= b[0]) and (b[0] <= '9')) => {
            intp = b[0..]
            b = b[1..]
            let mutable n = 1
            while (b.length() > 0) and ('0' <= b[0]) and (b[0] <= '9') {
                n += 1
                b = b[1..]
            }
            intp = intp[..<n]
        }
        (b[0] == '.') => {
        }
        _ => {
            return (0, 0, false)
        }
    }
    let mutable has_frac = false
    let mutable frac: [byte; 9] = ([byte; 9])::zero()
    if b.length() > 0 {
        if b[0] != '.' {
            return (0, 0, false)
        }
        b = b[1..]
        let mutable n_1 = 0
        while (b.length() > 0) and (n_1 < 9) and ('0' <= b[0]) and (b[0] <= '9') {
            frac[n_1] = b[0]
            n_1 += 1
            b = b[1..]
        }
        if b.length() > 0 {
            return (0, 0, false)
        }
        {
            let mutable i = n_1
            while i < 9 {
                frac[i] = '0'
                i += 1
            }
        }
        has_frac = true
    }
    let mutable secs: int64 = 0
    if intp.length() > 0 {
        let mutable err: Error = nil
        (secs, err) = strconv::parse_int((intp as string), 10, 64)
        if err != nil {
            return (0, 0, false)
        }
    }
    let mutable nanos: int64 = 0
    if has_frac {
        let nanob = bytes::trim_left(frac[..], "0")
        if nanob.length() > 0 {
            let mutable err_1: Error = nil
            (nanos, err_1) = strconv::parse_int((nanob as string), 10, 32)
            if err_1 != nil {
                return (0, 0, false)
            }
        }
    }
    if neg {
        if secs > 0 {
            secs = -secs
        }
        if nanos > 0 {
            nanos = -nanos
        }
    }
    return (secs, (nanos as int32), true)
}

const MAX_TIMESTAMP_SECONDS = 253402300799
const MIN_TIMESTAMP_SECONDS = -62135596800

function (e: Encoder).marshal_timestamp(m: protoreflect::Message) -> Error {
    let fds = m.descriptor().fields()
    let fd_seconds = fds.by_number(genid::TIMESTAMP_SECONDS_FIELD_NUMBER)
    let fd_nanos = fds.by_number(genid::TIMESTAMP_NANOS_FIELD_NUMBER)
    let secs_val = m.get(fd_seconds)
    let nanos_val = m.get(fd_nanos)
    let secs = secs_val.int()
    let nanos = nanos_val.int()
    if (secs < MIN_TIMESTAMP_SECONDS) or (secs > MAX_TIMESTAMP_SECONDS) {
        return errors::new("%s: seconds out of range %v", genid::TIMESTAMP_MESSAGE_FULLNAME, secs)
    }
    if (nanos < 0) or (nanos > SECONDS_IN_NANOS) {
        return errors::new("%s: nanos out of range %v", genid::TIMESTAMP_MESSAGE_FULLNAME, nanos)
    }
    let t = time::unix(secs, nanos).utc()
    let mutable x = t.format("2006-01-02T15:04:05.000000000")
    x = strings::trim_suffix(x, "000")
    x = strings::trim_suffix(x, "000")
    x = strings::trim_suffix(x, ".000")
    e.write_string(x + "Z")
    return nil
}

function (d: Decoder).unmarshal_timestamp(m: protoreflect::Message) -> Error {
    let (tok, mutable err) = d.read()
    if err != nil {
        return err
    }
    if tok.kind() != json::STRING {
        return d.unexpected_token_error(tok)
    }
    let s = tok.parsed_string()
    let (t, _tmp) = time::parse(time::RFC3339_NANO, s)
    err = _tmp
    if err != nil {
        return d.new_error(tok.pos(), "invalid %v value %v", genid::TIMESTAMP_MESSAGE_FULLNAME, tok.raw_string())
    }
    let secs = t.unix()
    if (secs < MIN_TIMESTAMP_SECONDS) or (secs > MAX_TIMESTAMP_SECONDS) {
        return d.new_error(tok.pos(), "%v value out of range: %v", genid::TIMESTAMP_MESSAGE_FULLNAME, tok.raw_string())
    }
    let i = strings::last_index_byte(s, '.')
    let j = strings::last_index_any(s, "Z-+")
    if (i >= 0) and (j >= i) and ((j - i) > ".999999999".length()) {
        return d.new_error(tok.pos(), "invalid %v value %v", genid::TIMESTAMP_MESSAGE_FULLNAME, tok.raw_string())
    }
    let fds = m.descriptor().fields()
    let fd_seconds = fds.by_number(genid::TIMESTAMP_SECONDS_FIELD_NUMBER)
    let fd_nanos = fds.by_number(genid::TIMESTAMP_NANOS_FIELD_NUMBER)
    m.set(fd_seconds, protoreflect::value_of_int64(secs))
    m.set(fd_nanos, protoreflect::value_of_int32((t.nanosecond() as int32)))
    return nil
}

function (e: Encoder).marshal_field_mask(m: protoreflect::Message) -> Error {
    let fd = m.descriptor().fields().by_number(genid::FIELD_MASK_PATHS_FIELD_NUMBER)
    let list = m.get(fd).list()
    let mutable paths = ([string])::with_capacity(list.len())
    {
        let mutable i = 0
        while i < list.len() {
            let s = list.get(i).string()
            if not (s as protoreflect::FullName).is_valid() {
                return errors::new("%s contains invalid path: %q", genid::FIELD_MASK_PATHS_FIELD_FULLNAME, s)
            }
            let cc = strs::json_camel_case(s)
            if s != strs::json_snake_case(cc) {
                return errors::new("%s contains irreversible value %q", genid::FIELD_MASK_PATHS_FIELD_FULLNAME, s)
            }
            paths = paths.appending(cc)
            i += 1
        }
    }
    e.write_string(strings::join(paths, ","))
    return nil
}

function (d: Decoder).unmarshal_field_mask(m: protoreflect::Message) -> Error {
    let (tok, err) = d.read()
    if err != nil {
        return err
    }
    if tok.kind() != json::STRING {
        return d.unexpected_token_error(tok)
    }
    let str = strings::trim_space(tok.parsed_string())
    if str == "" {
        return nil
    }
    let paths = strings::split(str, ",")
    let fd = m.descriptor().fields().by_number(genid::FIELD_MASK_PATHS_FIELD_NUMBER)
    let list = m.mutable(fd).list()
    for s0 in paths {
        let s = strs::json_snake_case(s0)
        if strings::contains(s0, "_") or not (s as protoreflect::FullName).is_valid() {
            return d.new_error(tok.pos(), "%v contains invalid path: %q", genid::FIELD_MASK_PATHS_FIELD_FULLNAME, s0)
        }
        list.append(protoreflect::value_of_string(s))
    }
    return nil
}
