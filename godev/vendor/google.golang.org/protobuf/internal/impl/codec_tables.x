// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module impl

import fmt
import reflect
import "google.golang.org/protobuf/encoding/protowire"
import "google.golang.org/protobuf/internal/strs"
import "google.golang.org/protobuf/reflect/protoreflect"

// pointerCoderFuncs is a set of pointer encoding functions.
struct PointerCoderFuncs {
    mi: &MessageInfo,
    size: (p: Pointer_1, f: &CoderFieldInfo, opts: MarshalOptions) -> integer,
    marshal: (b: [byte], p: Pointer_1, f: &CoderFieldInfo, opts: MarshalOptions) -> ([byte], Error),
    unmarshal: (b: [byte], p: Pointer_1, wtyp: protowire::Type, f: &CoderFieldInfo, opts: UnmarshalOptions) -> (UnmarshalOutput, Error),
    is_init: (p: Pointer_1, f: &CoderFieldInfo) -> Error,
    merge: (dst: Pointer_1, src: Pointer_1, f: &CoderFieldInfo, opts: MergeOptions) -> unit,
}

// valueCoderFuncs is a set of protoreflect.Value encoding functions.
struct ValueCoderFuncs {
    size: (v: protoreflect::Value, tagsize: integer, opts: MarshalOptions) -> integer,
    marshal: (b: [byte], v: protoreflect::Value, wiretag: uint64, opts: MarshalOptions) -> ([byte], Error),
    unmarshal: (b: [byte], v: protoreflect::Value, num: protowire::Number, wtyp: protowire::Type, opts: UnmarshalOptions) -> (protoreflect::Value, UnmarshalOutput, Error),
    is_init: (v: protoreflect::Value) -> Error,
    merge: (dst: protoreflect::Value, src: protoreflect::Value, opts: MergeOptions) -> protoreflect::Value,
}

// fieldCoder returns pointer functions for a field, used for operating on
// struct fields.
function field_coder(fd: protoreflect::FieldDescriptor, ft: reflect::Type) -> (&MessageInfo, PointerCoderFuncs) {
    when {
        fd.is_map() => {
            return encoder_funcs_for_map(fd, ft)
        }
        ((fd.cardinality() == protoreflect::REPEATED) and not fd.is_packed()) => {
            if ft.kind() != reflect::SLICE {
                break
            }
            let ft_1 = ft.elem()
            when fd.kind() is {
                protoreflect::BOOL_KIND => {
                    if ft_1.kind() == reflect::BOOL {
                        return (nil, coder_bool_slice)
                    }
                }
                protoreflect::ENUM_KIND => {
                    if ft_1.kind() == reflect::INT32 {
                        return (nil, coder_enum_slice)
                    }
                }
                protoreflect::INT32_KIND => {
                    if ft_1.kind() == reflect::INT32 {
                        return (nil, coder_int32_slice)
                    }
                }
                protoreflect::SINT32_KIND => {
                    if ft_1.kind() == reflect::INT32 {
                        return (nil, coder_sint32_slice)
                    }
                }
                protoreflect::UINT32_KIND => {
                    if ft_1.kind() == reflect::UINT32 {
                        return (nil, coder_uint32_slice)
                    }
                }
                protoreflect::INT64_KIND => {
                    if ft_1.kind() == reflect::INT64 {
                        return (nil, coder_int64_slice)
                    }
                }
                protoreflect::SINT64_KIND => {
                    if ft_1.kind() == reflect::INT64 {
                        return (nil, coder_sint64_slice)
                    }
                }
                protoreflect::UINT64_KIND => {
                    if ft_1.kind() == reflect::UINT64 {
                        return (nil, coder_uint64_slice)
                    }
                }
                protoreflect::SFIXED32_KIND => {
                    if ft_1.kind() == reflect::INT32 {
                        return (nil, coder_sfixed32_slice)
                    }
                }
                protoreflect::FIXED32_KIND => {
                    if ft_1.kind() == reflect::UINT32 {
                        return (nil, coder_fixed32_slice)
                    }
                }
                protoreflect::FLOAT_KIND => {
                    if ft_1.kind() == reflect::FLOAT32 {
                        return (nil, coder_float_slice)
                    }
                }
                protoreflect::SFIXED64_KIND => {
                    if ft_1.kind() == reflect::INT64 {
                        return (nil, coder_sfixed64_slice)
                    }
                }
                protoreflect::FIXED64_KIND => {
                    if ft_1.kind() == reflect::UINT64 {
                        return (nil, coder_fixed64_slice)
                    }
                }
                protoreflect::DOUBLE_KIND => {
                    if ft_1.kind() == reflect::FLOAT64 {
                        return (nil, coder_double_slice)
                    }
                }
                protoreflect::STRING_KIND => {
                    if (ft_1.kind() == reflect::STRING) and strs::enforce_utf8(fd) {
                        return (nil, coder_string_slice_validate_utf8)
                    }
                    if ft_1.kind() == reflect::STRING {
                        return (nil, coder_string_slice)
                    }
                    if (ft_1.kind() == reflect::SLICE) and (ft_1.elem().kind() == reflect::UINT8) and strs::enforce_utf8(fd) {
                        return (nil, coder_bytes_slice_validate_utf8)
                    }
                    if (ft_1.kind() == reflect::SLICE) and (ft_1.elem().kind() == reflect::UINT8) {
                        return (nil, coder_bytes_slice)
                    }
                }
                protoreflect::BYTES_KIND => {
                    if ft_1.kind() == reflect::STRING {
                        return (nil, coder_string_slice)
                    }
                    if (ft_1.kind() == reflect::SLICE) and (ft_1.elem().kind() == reflect::UINT8) {
                        return (nil, coder_bytes_slice)
                    }
                }
                protoreflect::MESSAGE_KIND => {
                    return (get_message_info(ft_1), make_message_slice_field_coder(fd, ft_1))
                }
                protoreflect::GROUP_KIND => {
                    return (get_message_info(ft_1), make_group_slice_field_coder(fd, ft_1))
                }
            }
        }
        ((fd.cardinality() == protoreflect::REPEATED) and fd.is_packed()) => {
            if ft.kind() != reflect::SLICE {
                break
            }
            let ft_2 = ft.elem()
            when fd.kind() is {
                protoreflect::BOOL_KIND => {
                    if ft_2.kind() == reflect::BOOL {
                        return (nil, coder_bool_packed_slice)
                    }
                }
                protoreflect::ENUM_KIND => {
                    if ft_2.kind() == reflect::INT32 {
                        return (nil, coder_enum_packed_slice)
                    }
                }
                protoreflect::INT32_KIND => {
                    if ft_2.kind() == reflect::INT32 {
                        return (nil, coder_int32_packed_slice)
                    }
                }
                protoreflect::SINT32_KIND => {
                    if ft_2.kind() == reflect::INT32 {
                        return (nil, coder_sint32_packed_slice)
                    }
                }
                protoreflect::UINT32_KIND => {
                    if ft_2.kind() == reflect::UINT32 {
                        return (nil, coder_uint32_packed_slice)
                    }
                }
                protoreflect::INT64_KIND => {
                    if ft_2.kind() == reflect::INT64 {
                        return (nil, coder_int64_packed_slice)
                    }
                }
                protoreflect::SINT64_KIND => {
                    if ft_2.kind() == reflect::INT64 {
                        return (nil, coder_sint64_packed_slice)
                    }
                }
                protoreflect::UINT64_KIND => {
                    if ft_2.kind() == reflect::UINT64 {
                        return (nil, coder_uint64_packed_slice)
                    }
                }
                protoreflect::SFIXED32_KIND => {
                    if ft_2.kind() == reflect::INT32 {
                        return (nil, coder_sfixed32_packed_slice)
                    }
                }
                protoreflect::FIXED32_KIND => {
                    if ft_2.kind() == reflect::UINT32 {
                        return (nil, coder_fixed32_packed_slice)
                    }
                }
                protoreflect::FLOAT_KIND => {
                    if ft_2.kind() == reflect::FLOAT32 {
                        return (nil, coder_float_packed_slice)
                    }
                }
                protoreflect::SFIXED64_KIND => {
                    if ft_2.kind() == reflect::INT64 {
                        return (nil, coder_sfixed64_packed_slice)
                    }
                }
                protoreflect::FIXED64_KIND => {
                    if ft_2.kind() == reflect::UINT64 {
                        return (nil, coder_fixed64_packed_slice)
                    }
                }
                protoreflect::DOUBLE_KIND => {
                    if ft_2.kind() == reflect::FLOAT64 {
                        return (nil, coder_double_packed_slice)
                    }
                }
            }
        }
        (fd.kind() == protoreflect::MESSAGE_KIND) => {
            return (get_message_info(ft), make_message_field_coder(fd, ft))
        }
        (fd.kind() == protoreflect::GROUP_KIND) => {
            return (get_message_info(ft), make_group_field_coder(fd, ft))
        }
        (not fd.has_presence() and (fd.containing_oneof() == nil)) => {
            when fd.kind() is {
                protoreflect::BOOL_KIND => {
                    if ft.kind() == reflect::BOOL {
                        return (nil, coder_bool_no_zero)
                    }
                }
                protoreflect::ENUM_KIND => {
                    if ft.kind() == reflect::INT32 {
                        return (nil, coder_enum_no_zero)
                    }
                }
                protoreflect::INT32_KIND => {
                    if ft.kind() == reflect::INT32 {
                        return (nil, coder_int32_no_zero)
                    }
                }
                protoreflect::SINT32_KIND => {
                    if ft.kind() == reflect::INT32 {
                        return (nil, coder_sint32_no_zero)
                    }
                }
                protoreflect::UINT32_KIND => {
                    if ft.kind() == reflect::UINT32 {
                        return (nil, coder_uint32_no_zero)
                    }
                }
                protoreflect::INT64_KIND => {
                    if ft.kind() == reflect::INT64 {
                        return (nil, coder_int64_no_zero)
                    }
                }
                protoreflect::SINT64_KIND => {
                    if ft.kind() == reflect::INT64 {
                        return (nil, coder_sint64_no_zero)
                    }
                }
                protoreflect::UINT64_KIND => {
                    if ft.kind() == reflect::UINT64 {
                        return (nil, coder_uint64_no_zero)
                    }
                }
                protoreflect::SFIXED32_KIND => {
                    if ft.kind() == reflect::INT32 {
                        return (nil, coder_sfixed32_no_zero)
                    }
                }
                protoreflect::FIXED32_KIND => {
                    if ft.kind() == reflect::UINT32 {
                        return (nil, coder_fixed32_no_zero)
                    }
                }
                protoreflect::FLOAT_KIND => {
                    if ft.kind() == reflect::FLOAT32 {
                        return (nil, coder_float_no_zero)
                    }
                }
                protoreflect::SFIXED64_KIND => {
                    if ft.kind() == reflect::INT64 {
                        return (nil, coder_sfixed64_no_zero)
                    }
                }
                protoreflect::FIXED64_KIND => {
                    if ft.kind() == reflect::UINT64 {
                        return (nil, coder_fixed64_no_zero)
                    }
                }
                protoreflect::DOUBLE_KIND => {
                    if ft.kind() == reflect::FLOAT64 {
                        return (nil, coder_double_no_zero)
                    }
                }
                protoreflect::STRING_KIND => {
                    if (ft.kind() == reflect::STRING) and strs::enforce_utf8(fd) {
                        return (nil, coder_string_no_zero_validate_utf8)
                    }
                    if ft.kind() == reflect::STRING {
                        return (nil, coder_string_no_zero)
                    }
                    if (ft.kind() == reflect::SLICE) and (ft.elem().kind() == reflect::UINT8) and strs::enforce_utf8(fd) {
                        return (nil, coder_bytes_no_zero_validate_utf8)
                    }
                    if (ft.kind() == reflect::SLICE) and (ft.elem().kind() == reflect::UINT8) {
                        return (nil, coder_bytes_no_zero)
                    }
                }
                protoreflect::BYTES_KIND => {
                    if ft.kind() == reflect::STRING {
                        return (nil, coder_string_no_zero)
                    }
                    if (ft.kind() == reflect::SLICE) and (ft.elem().kind() == reflect::UINT8) {
                        return (nil, coder_bytes_no_zero)
                    }
                }
            }
        }
        (ft.kind() == reflect::PTR) => {
            let ft_3 = ft.elem()
            when fd.kind() is {
                protoreflect::BOOL_KIND => {
                    if ft_3.kind() == reflect::BOOL {
                        return (nil, coder_bool_ptr)
                    }
                }
                protoreflect::ENUM_KIND => {
                    if ft_3.kind() == reflect::INT32 {
                        return (nil, coder_enum_ptr)
                    }
                }
                protoreflect::INT32_KIND => {
                    if ft_3.kind() == reflect::INT32 {
                        return (nil, coder_int32_ptr)
                    }
                }
                protoreflect::SINT32_KIND => {
                    if ft_3.kind() == reflect::INT32 {
                        return (nil, coder_sint32_ptr)
                    }
                }
                protoreflect::UINT32_KIND => {
                    if ft_3.kind() == reflect::UINT32 {
                        return (nil, coder_uint32_ptr)
                    }
                }
                protoreflect::INT64_KIND => {
                    if ft_3.kind() == reflect::INT64 {
                        return (nil, coder_int64_ptr)
                    }
                }
                protoreflect::SINT64_KIND => {
                    if ft_3.kind() == reflect::INT64 {
                        return (nil, coder_sint64_ptr)
                    }
                }
                protoreflect::UINT64_KIND => {
                    if ft_3.kind() == reflect::UINT64 {
                        return (nil, coder_uint64_ptr)
                    }
                }
                protoreflect::SFIXED32_KIND => {
                    if ft_3.kind() == reflect::INT32 {
                        return (nil, coder_sfixed32_ptr)
                    }
                }
                protoreflect::FIXED32_KIND => {
                    if ft_3.kind() == reflect::UINT32 {
                        return (nil, coder_fixed32_ptr)
                    }
                }
                protoreflect::FLOAT_KIND => {
                    if ft_3.kind() == reflect::FLOAT32 {
                        return (nil, coder_float_ptr)
                    }
                }
                protoreflect::SFIXED64_KIND => {
                    if ft_3.kind() == reflect::INT64 {
                        return (nil, coder_sfixed64_ptr)
                    }
                }
                protoreflect::FIXED64_KIND => {
                    if ft_3.kind() == reflect::UINT64 {
                        return (nil, coder_fixed64_ptr)
                    }
                }
                protoreflect::DOUBLE_KIND => {
                    if ft_3.kind() == reflect::FLOAT64 {
                        return (nil, coder_double_ptr)
                    }
                }
                protoreflect::STRING_KIND => {
                    if (ft_3.kind() == reflect::STRING) and strs::enforce_utf8(fd) {
                        return (nil, coder_string_ptr_validate_utf8)
                    }
                    if ft_3.kind() == reflect::STRING {
                        return (nil, coder_string_ptr)
                    }
                }
                protoreflect::BYTES_KIND => {
                    if ft_3.kind() == reflect::STRING {
                        return (nil, coder_string_ptr)
                    }
                }
            }
        }
        _ => {
            when fd.kind() is {
                protoreflect::BOOL_KIND => {
                    if ft.kind() == reflect::BOOL {
                        return (nil, coder_bool)
                    }
                }
                protoreflect::ENUM_KIND => {
                    if ft.kind() == reflect::INT32 {
                        return (nil, coder_enum)
                    }
                }
                protoreflect::INT32_KIND => {
                    if ft.kind() == reflect::INT32 {
                        return (nil, coder_int32)
                    }
                }
                protoreflect::SINT32_KIND => {
                    if ft.kind() == reflect::INT32 {
                        return (nil, coder_sint32)
                    }
                }
                protoreflect::UINT32_KIND => {
                    if ft.kind() == reflect::UINT32 {
                        return (nil, coder_uint32)
                    }
                }
                protoreflect::INT64_KIND => {
                    if ft.kind() == reflect::INT64 {
                        return (nil, coder_int64)
                    }
                }
                protoreflect::SINT64_KIND => {
                    if ft.kind() == reflect::INT64 {
                        return (nil, coder_sint64)
                    }
                }
                protoreflect::UINT64_KIND => {
                    if ft.kind() == reflect::UINT64 {
                        return (nil, coder_uint64)
                    }
                }
                protoreflect::SFIXED32_KIND => {
                    if ft.kind() == reflect::INT32 {
                        return (nil, coder_sfixed32)
                    }
                }
                protoreflect::FIXED32_KIND => {
                    if ft.kind() == reflect::UINT32 {
                        return (nil, coder_fixed32)
                    }
                }
                protoreflect::FLOAT_KIND => {
                    if ft.kind() == reflect::FLOAT32 {
                        return (nil, coder_float)
                    }
                }
                protoreflect::SFIXED64_KIND => {
                    if ft.kind() == reflect::INT64 {
                        return (nil, coder_sfixed64)
                    }
                }
                protoreflect::FIXED64_KIND => {
                    if ft.kind() == reflect::UINT64 {
                        return (nil, coder_fixed64)
                    }
                }
                protoreflect::DOUBLE_KIND => {
                    if ft.kind() == reflect::FLOAT64 {
                        return (nil, coder_double)
                    }
                }
                protoreflect::STRING_KIND => {
                    if (ft.kind() == reflect::STRING) and strs::enforce_utf8(fd) {
                        return (nil, coder_string_validate_utf8)
                    }
                    if ft.kind() == reflect::STRING {
                        return (nil, coder_string)
                    }
                    if (ft.kind() == reflect::SLICE) and (ft.elem().kind() == reflect::UINT8) and strs::enforce_utf8(fd) {
                        return (nil, coder_bytes_validate_utf8)
                    }
                    if (ft.kind() == reflect::SLICE) and (ft.elem().kind() == reflect::UINT8) {
                        return (nil, coder_bytes)
                    }
                }
                protoreflect::BYTES_KIND => {
                    if ft.kind() == reflect::STRING {
                        return (nil, coder_string)
                    }
                    if (ft.kind() == reflect::SLICE) and (ft.elem().kind() == reflect::UINT8) {
                        return (nil, coder_bytes)
                    }
                }
            }
        }
    }
    panic(fmt::sprintf("invalid type: no encoder for %v %v %v/%v", fd.full_name(), fd.cardinality(), fd.kind(), ft))
}

// encoderFuncsForValue returns value functions for a field, used for
// extension values and map encoding.
function encoder_funcs_for_value(fd: protoreflect::FieldDescriptor) -> ValueCoderFuncs {
    when {
        ((fd.cardinality() == protoreflect::REPEATED) and not fd.is_packed()) => {
            when fd.kind() is {
                protoreflect::BOOL_KIND => {
                    return coder_bool_slice_value
                }
                protoreflect::ENUM_KIND => {
                    return coder_enum_slice_value
                }
                protoreflect::INT32_KIND => {
                    return coder_int32_slice_value
                }
                protoreflect::SINT32_KIND => {
                    return coder_sint32_slice_value
                }
                protoreflect::UINT32_KIND => {
                    return coder_uint32_slice_value
                }
                protoreflect::INT64_KIND => {
                    return coder_int64_slice_value
                }
                protoreflect::SINT64_KIND => {
                    return coder_sint64_slice_value
                }
                protoreflect::UINT64_KIND => {
                    return coder_uint64_slice_value
                }
                protoreflect::SFIXED32_KIND => {
                    return coder_sfixed32_slice_value
                }
                protoreflect::FIXED32_KIND => {
                    return coder_fixed32_slice_value
                }
                protoreflect::FLOAT_KIND => {
                    return coder_float_slice_value
                }
                protoreflect::SFIXED64_KIND => {
                    return coder_sfixed64_slice_value
                }
                protoreflect::FIXED64_KIND => {
                    return coder_fixed64_slice_value
                }
                protoreflect::DOUBLE_KIND => {
                    return coder_double_slice_value
                }
                protoreflect::STRING_KIND => {
                    return coder_string_slice_value
                }
                protoreflect::BYTES_KIND => {
                    return coder_bytes_slice_value
                }
                protoreflect::MESSAGE_KIND => {
                    return coder_message_slice_value
                }
                protoreflect::GROUP_KIND => {
                    return coder_group_slice_value
                }
            }
        }
        ((fd.cardinality() == protoreflect::REPEATED) and fd.is_packed()) => {
            when fd.kind() is {
                protoreflect::BOOL_KIND => {
                    return coder_bool_packed_slice_value
                }
                protoreflect::ENUM_KIND => {
                    return coder_enum_packed_slice_value
                }
                protoreflect::INT32_KIND => {
                    return coder_int32_packed_slice_value
                }
                protoreflect::SINT32_KIND => {
                    return coder_sint32_packed_slice_value
                }
                protoreflect::UINT32_KIND => {
                    return coder_uint32_packed_slice_value
                }
                protoreflect::INT64_KIND => {
                    return coder_int64_packed_slice_value
                }
                protoreflect::SINT64_KIND => {
                    return coder_sint64_packed_slice_value
                }
                protoreflect::UINT64_KIND => {
                    return coder_uint64_packed_slice_value
                }
                protoreflect::SFIXED32_KIND => {
                    return coder_sfixed32_packed_slice_value
                }
                protoreflect::FIXED32_KIND => {
                    return coder_fixed32_packed_slice_value
                }
                protoreflect::FLOAT_KIND => {
                    return coder_float_packed_slice_value
                }
                protoreflect::SFIXED64_KIND => {
                    return coder_sfixed64_packed_slice_value
                }
                protoreflect::FIXED64_KIND => {
                    return coder_fixed64_packed_slice_value
                }
                protoreflect::DOUBLE_KIND => {
                    return coder_double_packed_slice_value
                }
            }
        }
        _ => {
            when fd.kind() is {
                _ => {
                }
                protoreflect::BOOL_KIND => {
                    return coder_bool_value
                }
                protoreflect::ENUM_KIND => {
                    return coder_enum_value
                }
                protoreflect::INT32_KIND => {
                    return coder_int32_value
                }
                protoreflect::SINT32_KIND => {
                    return coder_sint32_value
                }
                protoreflect::UINT32_KIND => {
                    return coder_uint32_value
                }
                protoreflect::INT64_KIND => {
                    return coder_int64_value
                }
                protoreflect::SINT64_KIND => {
                    return coder_sint64_value
                }
                protoreflect::UINT64_KIND => {
                    return coder_uint64_value
                }
                protoreflect::SFIXED32_KIND => {
                    return coder_sfixed32_value
                }
                protoreflect::FIXED32_KIND => {
                    return coder_fixed32_value
                }
                protoreflect::FLOAT_KIND => {
                    return coder_float_value
                }
                protoreflect::SFIXED64_KIND => {
                    return coder_sfixed64_value
                }
                protoreflect::FIXED64_KIND => {
                    return coder_fixed64_value
                }
                protoreflect::DOUBLE_KIND => {
                    return coder_double_value
                }
                protoreflect::STRING_KIND => {
                    if strs::enforce_utf8(fd) {
                        return coder_string_value_validate_utf8
                    }
                    return coder_string_value
                }
                protoreflect::BYTES_KIND => {
                    return coder_bytes_value
                }
                protoreflect::MESSAGE_KIND => {
                    return coder_message_value
                }
                protoreflect::GROUP_KIND => {
                    return coder_group_value
                }
            }
        }
    }
    panic(fmt::sprintf("invalid field: no encoder for %v %v %v", fd.full_name(), fd.cardinality(), fd.kind()))
}
