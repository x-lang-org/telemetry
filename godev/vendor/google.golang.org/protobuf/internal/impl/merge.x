// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module impl

import fmt
import reflect
import "google.golang.org/protobuf/proto"
import "google.golang.org/protobuf/reflect/protoreflect"
import "google.golang.org/protobuf/runtime/protoiface"

struct MergeOptions {
}

export function (o: MergeOptions).merge(dst: proto::Message, src: proto::Message) {
    proto::merge(dst, src)
}

// merge is protoreflect.Methods.Merge.
function (mi: &MessageInfo).merge_1(in: protoiface::MergeInput) -> protoiface::MergeOutput {
    let (dp, mutable ok) = mi.get_pointer(in.destination)
    if not ok {
        return protoiface::MergeOutput {}
    }
    let (sp, _tmp) = mi.get_pointer(in.source)
    ok = _tmp
    if not ok {
        return protoiface::MergeOutput {}
    }
    mi.merge_pointer(dp, sp, MergeOptions {})
    return protoiface::MergeOutput { flags: protoiface::MERGE_COMPLETE }
}

function (mi: &MessageInfo).merge_pointer(dst: Pointer_1, src: Pointer_1, opts: MergeOptions) {
    mi.init_1()
    if dst.is_nil() {
        panic(fmt::sprintf("invalid value: merging into nil message"))
    }
    if src.is_nil() {
        return
    }
    let mutable presence_src: Presence = Presence {}
    let mutable presence_dst: Presence = Presence {}
    if mi.presence_offset.is_valid() {
        presence_src = src.apply(mi.presence_offset).presence_info()
        presence_dst = dst.apply(mi.presence_offset).presence_info()
    }
    for f in mi.ordered_coder_fields {
        if f.funcs.merge == nil {
            continue
        }
        let sfptr = src.apply(f.offset)
        if f.presence_index != NO_PRESENCE {
            if not presence_src.present(f.presence_index) {
                continue
            }
            let dfptr = dst.apply(f.offset)
            if f.is_lazy {
                if sfptr.atomic_get_pointer().is_nil() {
                    mi.lazy_unmarshal(src, f.num)
                }
                if presence_dst.present(f.presence_index) and dfptr.atomic_get_pointer().is_nil() {
                    mi.lazy_unmarshal(dst, f.num)
                }
            }
            f.funcs.merge(dst.apply(f.offset), sfptr, f, opts)
            presence_dst.set_present_unatomic(f.presence_index, mi.presence_size)
            continue
        }
        if f.is_pointer and sfptr.elem().is_nil() {
            continue
        }
        f.funcs.merge(dst.apply(f.offset), sfptr, f, opts)
    }
    if mi.extension_offset.is_valid() {
        let sext = src.apply(mi.extension_offset).extensions()
        let dext = dst.apply(mi.extension_offset).extensions()
        if *dext == nil {
            *dext = ({int32: ExtensionField})::new()
        }
        for (num, sx) in (*sext) {
            let xt = sx.type()
            let xi = get_extension_field_info(xt)
            if xi.funcs.merge == nil {
                continue
            }
            let dx = (*dext)[num]
            let mutable dv: protoreflect::Value = protoreflect::Value {}
            if dx.type() == sx.type() {
                dv = dx.value()
            }
            if not dv.is_valid() and xi.unmarshal_needs_value {
                dv = xt.new()
            }
            dv = xi.funcs.merge(dv, sx.value(), opts)
            dx.set(sx.type(), dv)
            (*dext)[num] = dx
        }
    }
    if mi.unknown_offset.is_valid() {
        let su = mi.get_unknown_bytes(src)
        if (su != nil) and ((*su).length() > 0) {
            let du = mi.mutable_unknown_bytes(dst)
            *du = (*du).extend(*su)
        }
    }
}

function merge_scalar_value(dst: protoreflect::Value, src: protoreflect::Value, opts: MergeOptions) -> protoreflect::Value {
    return src
}

function merge_bytes_value(dst: protoreflect::Value, src: protoreflect::Value, opts: MergeOptions) -> protoreflect::Value {
    return protoreflect::value_of_bytes(empty_buf[..].extend(src.bytes()))
}

function merge_list_value(dst: protoreflect::Value, src: protoreflect::Value, opts: MergeOptions) -> protoreflect::Value {
    let dstl = dst.list()
    let srcl = src.list()
    {
        let (mutable i, llen) = (0, srcl.len())
        while i < llen {
            dstl.append(srcl.get(i))
            i += 1
        }
    }
    return dst
}

function merge_bytes_list_value(dst: protoreflect::Value, src: protoreflect::Value, opts: MergeOptions) -> protoreflect::Value {
    let dstl = dst.list()
    let srcl = src.list()
    {
        let (mutable i, llen) = (0, srcl.len())
        while i < llen {
            let sb = srcl.get(i).bytes()
            let db = empty_buf[..].extend(sb)
            dstl.append(protoreflect::value_of_bytes(db))
            i += 1
        }
    }
    return dst
}

function merge_message_list_value(dst: protoreflect::Value, src: protoreflect::Value, opts: MergeOptions) -> protoreflect::Value {
    let dstl = dst.list()
    let srcl = src.list()
    {
        let (mutable i, llen) = (0, srcl.len())
        while i < llen {
            let sm = srcl.get(i).message()
            let dm = proto::clone(sm.interface()).proto_reflect()
            dstl.append(protoreflect::value_of_message(dm))
            i += 1
        }
    }
    return dst
}

function merge_message_value(dst: protoreflect::Value, src: protoreflect::Value, opts: MergeOptions) -> protoreflect::Value {
    opts.merge(dst.message().interface(), src.message().interface())
    return dst
}

function merge_message(dst: Pointer_1, src: Pointer_1, f: &CoderFieldInfo, opts: MergeOptions) {
    if f.mi != nil {
        if dst.elem().is_nil() {
            dst.set_pointer(pointer_of_value(reflect::new(f.mi.go_reflect_type.elem())))
        }
        f.mi.merge_pointer(dst.elem(), src.elem(), opts)
    } else {
        let dm = dst.as_value_of(f.ft).elem()
        let sm = src.as_value_of(f.ft).elem()
        if dm.is_nil() {
            dm.set(reflect::new(f.ft.elem()))
        }
        opts.merge(as_message(dm), as_message(sm))
    }
}

function merge_message_slice(dst: Pointer_1, src: Pointer_1, f: &CoderFieldInfo, opts: MergeOptions) {
    for sp in src.pointer_slice() {
        let dm = reflect::new(f.ft.elem().elem())
        if f.mi != nil {
            f.mi.merge_pointer(pointer_of_value(dm), sp, opts)
        } else {
            opts.merge(as_message(dm), as_message(sp.as_value_of(f.ft.elem().elem())))
        }
        dst.append_pointer_slice(pointer_of_value(dm))
    }
}

function merge_bytes(dst: Pointer_1, src: Pointer_1, _: &CoderFieldInfo, _: MergeOptions) {
    *dst.bytes() = empty_buf[..].extend(*src.bytes())
}

function merge_bytes_no_zero(dst: Pointer_1, src: Pointer_1, _: &CoderFieldInfo, _: MergeOptions) {
    let v = *src.bytes()
    if v.length() > 0 {
        *dst.bytes() = empty_buf[..].extend(v)
    }
}

function merge_bytes_slice(dst: Pointer_1, src: Pointer_1, _: &CoderFieldInfo, _: MergeOptions) {
    let ds = dst.bytes_slice()
    for v in *src.bytes_slice() {
        *ds = (*ds).appending(empty_buf[..].extend(v))
    }
}
