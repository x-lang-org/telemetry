// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Package defval marshals and unmarshals textual forms of default values.
//
// This package handles both the form historically used in Go struct field tags
// and also the form used by google.protobuf.FieldDescriptorProto.default_value
// since they differ in superficial ways.

module defval

import fmt
import math
import strconv
import "google.golang.org/protobuf/internal/encoding/text" as ptext
import "google.golang.org/protobuf/internal/errors"
import "google.golang.org/protobuf/reflect/protoreflect"

// Format is the serialization format used to represent the default value.
export type Format = integer

const _: Format = 0
// Descriptor uses the serialization format that protoc uses with the
// google.protobuf.FieldDescriptorProto.default_value field.
export const DESCRIPTOR: Format = 1
// GoTag uses the historical serialization format in Go struct field tags.
export const GO_TAG: Format = 2

// Unmarshal deserializes the default string s according to the given kind k.
// When k is an enum, a list of enum value descriptors must be provided.
export function unmarshal(s: string, k: protoreflect::Kind, evs: protoreflect::EnumValueDescriptors, f: Format) -> (protoreflect::Value, protoreflect::EnumValueDescriptor, Error) {
    when k is {
        protoreflect::BOOL_KIND => {
            if f == GO_TAG {
                when s is {
                    "1" => {
                        return (protoreflect::value_of_bool(true), nil, nil)
                    }
                    "0" => {
                        return (protoreflect::value_of_bool(false), nil, nil)
                    }
                }
            } else {
                when s is {
                    "true" => {
                        return (protoreflect::value_of_bool(true), nil, nil)
                    }
                    "false" => {
                        return (protoreflect::value_of_bool(false), nil, nil)
                    }
                }
            }
        }
        protoreflect::ENUM_KIND => {
            if f == GO_TAG {
                {
                    let (n, mutable err) = strconv::parse_int(s, 10, 32)
                    if err == nil {
                        {
                            let ev = evs.by_number((n as protoreflect::EnumNumber))
                            if ev != nil {
                                return (protoreflect::value_of_enum(ev.number()), ev, nil)
                            }
                        }
                    }
                }
            } else {
                let ev_1 = evs.by_name((s as protoreflect::Name))
                if ev_1 != nil {
                    return (protoreflect::value_of_enum(ev_1.number()), ev_1, nil)
                }
            }
        }
        protoreflect::INT32_KIND | protoreflect::SINT32_KIND | protoreflect::SFIXED32_KIND => {
            {
                let (mutable v, mutable err_1) = strconv::parse_int(s, 0, 32)
                if err_1 == nil {
                    return (protoreflect::value_of_int32((v as int32)), nil, nil)
                }
            }
        }
        protoreflect::INT64_KIND | protoreflect::SINT64_KIND | protoreflect::SFIXED64_KIND => {
            {
                let (mutable v_1, mutable err_2) = strconv::parse_int(s, 0, 64)
                if err_2 == nil {
                    return (protoreflect::value_of_int64((v_1 as int64)), nil, nil)
                }
            }
        }
        protoreflect::UINT32_KIND | protoreflect::FIXED32_KIND => {
            {
                let (mutable v_2, mutable err_3) = strconv::parse_uint(s, 0, 32)
                if err_3 == nil {
                    return (protoreflect::value_of_uint32((v_2 as uint32)), nil, nil)
                }
            }
        }
        protoreflect::UINT64_KIND | protoreflect::FIXED64_KIND => {
            {
                let (mutable v_3, mutable err_4) = strconv::parse_uint(s, 0, 64)
                if err_4 == nil {
                    return (protoreflect::value_of_uint64((v_3 as uint64)), nil, nil)
                }
            }
        }
        protoreflect::FLOAT_KIND | protoreflect::DOUBLE_KIND => {
            let mutable v_4: float = 0.0
            let mutable err_5: Error = nil
            when s is {
                "-inf" => {
                    v_4 = math::inf(-1)
                }
                "inf" => {
                    v_4 = math::inf(+1)
                }
                "nan" => {
                    v_4 = math::nan()
                }
                _ => {
                    (v_4, err_5) = strconv::parse_float(s, 64)
                }
            }
            if err_5 == nil {
                if k == protoreflect::FLOAT_KIND {
                    return (protoreflect::value_of_float32((v_4 as float32)), nil, nil)
                } else {
                    return (protoreflect::value_of_float64((v_4 as float)), nil, nil)
                }
            }
        }
        protoreflect::STRING_KIND => {
            return (protoreflect::value_of_string(s), nil, nil)
        }
        protoreflect::BYTES_KIND => {
            {
                let (b, ok) = unmarshal_bytes(s)
                if ok {
                    return (protoreflect::value_of_bytes(b), nil, nil)
                }
            }
        }
    }
    return (protoreflect::Value {}, nil, errors::new("could not parse value for %v: %q", k, s))
}

// Marshal serializes v as the default string according to the given kind k.
// When specifying the Descriptor format for an enum kind, the associated
// enum value descriptor must be provided.
export function marshal(v: protoreflect::Value, ev: protoreflect::EnumValueDescriptor, k: protoreflect::Kind, f: Format) -> (string, Error) {
    when k is {
        protoreflect::BOOL_KIND => {
            if f == GO_TAG {
                if v.bool() {
                    return ("1", nil)
                } else {
                    return ("0", nil)
                }
            } else {
                if v.bool() {
                    return ("true", nil)
                } else {
                    return ("false", nil)
                }
            }
        }
        protoreflect::ENUM_KIND => {
            if f == GO_TAG {
                return (strconv::format_int((v.enum() as int64), 10), nil)
            } else {
                return ((ev.name() as string), nil)
            }
        }
        protoreflect::INT32_KIND | protoreflect::SINT32_KIND | protoreflect::SFIXED32_KIND | protoreflect::INT64_KIND | protoreflect::SINT64_KIND | protoreflect::SFIXED64_KIND => {
            return (strconv::format_int(v.int(), 10), nil)
        }
        protoreflect::UINT32_KIND | protoreflect::FIXED32_KIND | protoreflect::UINT64_KIND | protoreflect::FIXED64_KIND => {
            return (strconv::format_uint(v.uint(), 10), nil)
        }
        protoreflect::FLOAT_KIND | protoreflect::DOUBLE_KIND => {
            let f_1 = v.float()
            when {
                math::is_inf(f_1, -1) => {
                    return ("-inf", nil)
                }
                math::is_inf(f_1, +1) => {
                    return ("inf", nil)
                }
                math::is_nan(f_1) => {
                    return ("nan", nil)
                }
                _ => {
                    if k == protoreflect::FLOAT_KIND {
                        return (strconv::format_float(f_1, 'g', -1, 32), nil)
                    } else {
                        return (strconv::format_float(f_1, 'g', -1, 64), nil)
                    }
                }
            }
        }
        protoreflect::STRING_KIND => {
            return (v.string(), nil)
        }
        protoreflect::BYTES_KIND => {
            {
                let (s, ok) = marshal_bytes(v.bytes())
                if ok {
                    return (s, nil)
                }
            }
        }
    }
    return ("", errors::new("could not format value for %v: %v", k, v))
}

// unmarshalBytes deserializes bytes by applying C unescaping.
function unmarshal_bytes(s: string) -> ([byte], boolean) {
    let (v, err) = ptext::unmarshal_string("\"" + s + "\"")
    if err != nil {
        return (nil, false)
    }
    return ((v as [byte]), true)
}

// marshalBytes serializes bytes by using C escaping.
// To match the exact output of protoc, this is identical to the
// CEscape function in strutil.cc of the protoc source code.
function marshal_bytes(b: [byte]) -> (string, boolean) {
    let mutable s: [byte] = nil
    for c in b {
        when c is {
            '\n' => {
                s = s.extend("\\n")
            }
            '\r' => {
                s = s.extend("\\r")
            }
            '\t' => {
                s = s.extend("\\t")
            }
            '"' => {
                s = s.extend("\\\"")
            }
            '\'' => {
                s = s.extend("\\'")
            }
            '\\' => {
                s = s.extend("\\\\")
            }
            _ => {
                {
                    let printable_ascii = (c >= 0x20) and (c <= 0x7e)
                    if printable_ascii {
                        s = s.appending(c)
                    } else {
                        s = s.extend(fmt::sprintf("\\%03o", c))
                    }
                }
            }
        }
    }
    return ((s as string), true)
}
