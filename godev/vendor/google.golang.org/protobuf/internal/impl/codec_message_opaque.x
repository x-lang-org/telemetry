// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module impl

import fmt
import reflect
import sort
import "google.golang.org/protobuf/encoding/protowire"
import "google.golang.org/protobuf/internal/encoding/messageset"
import "google.golang.org/protobuf/internal/filedesc"
import "google.golang.org/protobuf/internal/order"
import "google.golang.org/protobuf/reflect/protoreflect"
import "google.golang.org/protobuf/runtime/protoiface" as piface

function (mutable mi: &MessageInfo).make_opaque_coder_methods(t: reflect::Type, si: OpaqueStructInfo) {
    mi.sizecache_offset = si.sizecache_offset
    mi.unknown_offset = si.unknown_offset
    mi.unknown_ptr_kind = si.unknown_type.kind() == reflect::PTR
    mi.extension_offset = si.extension_offset
    mi.lazy_offset = si.lazy_offset
    mi.presence_offset = si.presence_offset
    mi.coder_fields = ({protowire::Number: &CoderFieldInfo})::new()
    let fields = mi.desc.fields()
    {
        let mutable i = 0
        while i < fields.len() {
            let fd = fields.get(i)
            let mutable fs = si.fields_by_number[fd.number()]
            if (fd.containing_oneof() != nil) and not fd.containing_oneof().is_synthetic() {
                fs = si.oneofs_by_name[fd.containing_oneof().name()]
            }
            let ft = fs.type
            let mutable wiretag: uint64 = 0
            if not fd.is_packed() {
                wiretag = protowire::encode_tag(fd.number(), wire_types[fd.kind()])
            } else {
                wiretag = protowire::encode_tag(fd.number(), protowire::BYTES_TYPE)
            }
            let mutable field_offset: Offset = 0
            let mutable funcs: PointerCoderFuncs = PointerCoderFuncs {}
            let mutable child_message: &MessageInfo = nil
            when {
                ((fd.containing_oneof() != nil) and not fd.containing_oneof().is_synthetic()) => {
                    field_offset = offset_of(fs)
                }
                ((fd.message() != nil) and not fd.is_map()) => {
                    field_offset = offset_of(fs)
                    if fd.is_list() {
                        (child_message, funcs) = make_opaque_repeated_message_field_coder(fd, ft)
                    } else {
                        (child_message, funcs) = make_opaque_message_field_coder(fd, ft)
                    }
                }
                _ => {
                    field_offset = offset_of(fs)
                    (child_message, funcs) = field_coder(fd, ft)
                }
            }
            let mutable cf = &CoderFieldInfo { num: fd.number(), offset: field_offset, wiretag: wiretag, ft: ft, tagsize: protowire::size_varint(wiretag), funcs: funcs, mi: child_message, validation: new_field_validation_info(mi, si.StructInfo, fd, ft), is_pointer: ((fd.cardinality() == protoreflect::REPEATED) or (fd.kind() == protoreflect::MESSAGE_KIND) or (fd.kind() == protoreflect::GROUP_KIND)), is_required: fd.cardinality() == protoreflect::REQUIRED, presence_index: NO_PRESENCE }
            let mutable has_presence: boolean = false
            (has_presence, cf.is_lazy) = filedesc::use_presence_for_field(fd)
            if has_presence {
                (cf.presence_index, mi.presence_size) = presence_index(mi.desc, fd)
            }
            mi.ordered_coder_fields = mi.ordered_coder_fields.appending(cf)
            mi.coder_fields[cf.num] = cf
            i += 1
        }
    }
    {
        let (mutable i_1, oneofs) = (0, mi.desc.oneofs())
        while i_1 < oneofs.len() {
            {
                let od = oneofs.get(i_1)
                if not od.is_synthetic() {
                    mi.init_oneof_field_coders(od, si.StructInfo)
                }
            }
            i_1 += 1
        }
    }
    if messageset::is_message_set(mi.desc) {
        if not mi.extension_offset.is_valid() {
            panic(fmt::sprintf("%v: MessageSet with no extensions field", mi.desc.full_name()))
        }
        if not mi.unknown_offset.is_valid() {
            panic(fmt::sprintf("%v: MessageSet with no unknown field", mi.desc.full_name()))
        }
        mi.is_message_set = true
    }
    sort::slice(mi.ordered_coder_fields, function(i_2: integer, j: integer) -> boolean {
        return mi.ordered_coder_fields[i_2].num < mi.ordered_coder_fields[j].num
    })
    let mutable max_dense: protoreflect::FieldNumber = 0
    for cf_1 in mi.ordered_coder_fields {
        if (cf_1.num >= 16) and (cf_1.num >= (2 * max_dense)) {
            break
        }
        max_dense = cf_1.num
    }
    mi.dense_coder_fields = ([&CoderFieldInfo])::with_length(max_dense + 1)
    for cf_2 in mi.ordered_coder_fields {
        if (cf_2.num as integer) > mi.dense_coder_fields.length() {
            break
        }
        mi.dense_coder_fields[cf_2.num] = cf_2
    }
    if mi.desc.oneofs().len() > 0 {
        sort::slice(mi.ordered_coder_fields, function(i_3: integer, j_1: integer) -> boolean {
            let fi = fields.by_number(mi.ordered_coder_fields[i_3].num)
            let fj = fields.by_number(mi.ordered_coder_fields[j_1].num)
            return order::legacy_field_order(fi, fj)
        })
    }
    mi.needs_init_check = needs_init_check(mi.desc)
    if (mi.methods.marshal == nil) and (mi.methods.size == nil) {
        mi.methods.flags |= piface::SUPPORT_MARSHAL_DETERMINISTIC
        mi.methods.marshal = mi.marshal_1
        mi.methods.size = mi.size
    }
    if mi.methods.unmarshal == nil {
        mi.methods.flags |= piface::SUPPORT_UNMARSHAL_DISCARD_UNKNOWN
        mi.methods.unmarshal = mi.unmarshal_1
    }
    if mi.methods.check_initialized == nil {
        mi.methods.check_initialized = mi.check_initialized
    }
    if mi.methods.merge == nil {
        mi.methods.merge = mi.merge_1
    }
    if mi.methods.equal == nil {
        mi.methods.equal = equal
    }
}
