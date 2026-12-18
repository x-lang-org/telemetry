// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module impl

import fmt
import reflect
import sort
import "google.golang.org/protobuf/encoding/protowire"
import "google.golang.org/protobuf/internal/encoding/messageset"
import "google.golang.org/protobuf/internal/order"
import "google.golang.org/protobuf/reflect/protoreflect"
import "google.golang.org/protobuf/runtime/protoiface"

// coderMessageInfo contains per-message information used by the fast-path functions.
// This is a different type from MessageInfo to keep MessageInfo as general-purpose as
// possible.
struct CoderMessageInfo {
    methods: protoiface::Methods,
    ordered_coder_fields: [&CoderFieldInfo],
    dense_coder_fields: [&CoderFieldInfo],
    coder_fields: {protowire::Number: &CoderFieldInfo},
    sizecache_offset: Offset,
    unknown_offset: Offset,
    unknown_ptr_kind: boolean,
    extension_offset: Offset,
    needs_init_check: boolean,
    is_message_set: boolean,
    num_required_fields: uint8,
    lazy_offset: Offset,
    presence_offset: Offset,
    presence_size: PresenceSize,
}

struct CoderFieldInfo {
    funcs: PointerCoderFuncs,
    mi: &MessageInfo,
    ft: reflect::Type,
    validation: ValidationInfo,
    num: protoreflect::FieldNumber,
    offset: Offset,
    wiretag: uint64,
    tagsize: integer,
    is_pointer: boolean,
    is_required: boolean,
    is_lazy: boolean,
    presence_index: uint32,
}

const NO_PRESENCE = 0xffffffff

function (mutable mi: &MessageInfo).make_coder_methods(t: reflect::Type, si: StructInfo) {
    mi.sizecache_offset = invalid_offset
    mi.unknown_offset = invalid_offset
    mi.extension_offset = invalid_offset
    mi.lazy_offset = invalid_offset
    mi.presence_offset = si.presence_offset
    if si.sizecache_offset.is_valid() and (si.sizecache_type == sizecache_type) {
        mi.sizecache_offset = si.sizecache_offset
    }
    if si.unknown_offset.is_valid() and ((si.unknown_type == unknown_fields_a_type) or (si.unknown_type == unknown_fields_b_type)) {
        mi.unknown_offset = si.unknown_offset
        mi.unknown_ptr_kind = si.unknown_type.kind() == reflect::PTR
    }
    if si.extension_offset.is_valid() and (si.extension_type == extension_fields_type) {
        mi.extension_offset = si.extension_offset
    }
    mi.coder_fields = ({protowire::Number: &CoderFieldInfo})::new()
    let fields = mi.desc.fields()
    let prealloc_fields = ([CoderFieldInfo])::with_length(fields.len())
    {
        let mutable i = 0
        while i < fields.len() {
            let fd = fields.get(i)
            let mutable fs = si.fields_by_number[fd.number()]
            let is_oneof = (fd.containing_oneof() != nil) and not fd.containing_oneof().is_synthetic()
            if is_oneof {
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
                (ft == nil) => {
                    funcs = PointerCoderFuncs { size: function(p: Pointer_1, f: &CoderFieldInfo, opts: MarshalOptions) -> integer {
                        return 0
                    }, marshal: function(b: [byte], p_1: Pointer_1, f_1: &CoderFieldInfo, opts_1: MarshalOptions) -> ([byte], Error) {
                        return (nil, nil)
                    }, unmarshal: function(b_1: [byte], p_2: Pointer_1, wtyp: protowire::Type, f_2: &CoderFieldInfo, opts_2: UnmarshalOptions) -> (UnmarshalOutput, Error) {
                        panic("missing Go struct field for " + (fd.full_name() as string))
                    }, is_init: function(p_3: Pointer_1, f_3: &CoderFieldInfo) -> Error {
                        panic("missing Go struct field for " + (fd.full_name() as string))
                    }, merge: function(dst: Pointer_1, src: Pointer_1, f_4: &CoderFieldInfo, opts_3: MergeOptions) {
                        panic("missing Go struct field for " + (fd.full_name() as string))
                    } }
                }
                is_oneof => {
                    field_offset = offset_of(fs)
                }
                _ => {
                    field_offset = offset_of(fs)
                    (child_message, funcs) = field_coder(fd, ft)
                }
            }
            let cf = &prealloc_fields[i]
            *cf = CoderFieldInfo { num: fd.number(), offset: field_offset, wiretag: wiretag, ft: ft, tagsize: protowire::size_varint(wiretag), funcs: funcs, mi: child_message, validation: new_field_validation_info(mi, si, fd, ft), is_pointer: (fd.cardinality() == protoreflect::REPEATED) or fd.has_presence(), is_required: fd.cardinality() == protoreflect::REQUIRED, presence_index: NO_PRESENCE }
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
                    mi.init_oneof_field_coders(od, si)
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
        if (cf_2.num as integer) >= mi.dense_coder_fields.length() {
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
        mi.methods.flags |= protoiface::SUPPORT_MARSHAL_DETERMINISTIC
        mi.methods.marshal = mi.marshal_1
        mi.methods.size = mi.size
    }
    if mi.methods.unmarshal == nil {
        mi.methods.flags |= protoiface::SUPPORT_UNMARSHAL_DISCARD_UNKNOWN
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

// getUnknownBytes returns a *[]byte for the unknown fields.
// It is the caller's responsibility to check whether the pointer is nil.
// This function is specially designed to be inlineable.
function (mi: &MessageInfo).get_unknown_bytes(p: Pointer_1) -> &[byte] {
    if mi.unknown_ptr_kind {
        return *p.apply(mi.unknown_offset).bytes_ptr()
    } else {
        return p.apply(mi.unknown_offset).bytes()
    }
}

// mutableUnknownBytes returns a *[]byte for the unknown fields.
// The returned pointer is guaranteed to not be nil.
function (mi: &MessageInfo).mutable_unknown_bytes(p: Pointer_1) -> &[byte] {
    if mi.unknown_ptr_kind {
        let bp = p.apply(mi.unknown_offset).bytes_ptr()
        if *bp == nil {
            *bp = (function() -> &[byte] { let mutable v: [byte] = nil; return &v })()
        }
        return *bp
    } else {
        return p.apply(mi.unknown_offset).bytes()
    }
}
