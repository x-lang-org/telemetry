// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module impl

import math
import sort
import sync.atomic
import "google.golang.org/protobuf/internal/flags"
import "google.golang.org/protobuf/internal/protolazy"
import "google.golang.org/protobuf/proto"
import "google.golang.org/protobuf/runtime/protoiface" as piface

struct MarshalOptions {
    flags: piface::MarshalInputFlags,
}

export function (o: MarshalOptions).options() -> proto::MarshalOptions {
    return proto::MarshalOptions { allow_partial: true, deterministic: o.deterministic(), use_cached_size: o.use_cached_size() }
}

export function (o: MarshalOptions).deterministic() -> boolean {
    return (o.flags & piface::MARSHAL_DETERMINISTIC) != 0
}

export function (o: MarshalOptions).use_cached_size() -> boolean {
    return (o.flags & piface::MARSHAL_USE_CACHED_SIZE) != 0
}

// size is protoreflect.Methods.Size.
function (mi: &MessageInfo).size(in: piface::SizeInput) -> piface::SizeOutput {
    let mutable p: Pointer_1 = Pointer_1 {}
    {
        let (ms, ok) = try_as<&MessageState_1>(in.message)
        if ok {
            p = ms.pointer()
        } else {
            p = assert_as<&MessageReflectWrapper>(in.message).pointer()
        }
    }
    let size = mi.size_pointer(p, MarshalOptions { flags: in.flags })
    return piface::SizeOutput { size: size }
}

function (mi: &MessageInfo).size_pointer(p: Pointer_1, opts: MarshalOptions) -> integer {
    mi.init_1()
    if p.is_nil() {
        return 0
    }
    if opts.use_cached_size() and mi.sizecache_offset.is_valid() {
        {
            let size_1 = atomic::load_int32(p.apply(mi.sizecache_offset).int32())
            if size_1 > 0 {
                return ((size_1 - 1) as integer)
            }
        }
    }
    return mi.size_pointer_slow(p, opts)
}

function (mi: &MessageInfo).size_pointer_slow(p: Pointer_1, opts: MarshalOptions) -> integer {
    let mutable size: integer = 0
    _ = size
    if flags::PROTO_LEGACY and mi.is_message_set {
        size = size_message_set(mi, p, opts)
        if mi.sizecache_offset.is_valid() {
            atomic::store_int32(p.apply(mi.sizecache_offset).int32(), ((size + 1) as int32))
        }
        return size
    }
    if mi.extension_offset.is_valid() {
        let e = p.apply(mi.extension_offset).extensions()
        size += mi.size_extensions(e, opts)
    }
    let mutable lazy: &&protolazy::XXX_lazyUnmarshalInfo = nil
    let mutable presence: Presence = Presence {}
    if mi.presence_offset.is_valid() {
        presence = p.apply(mi.presence_offset).presence_info()
        if mi.lazy_offset.is_valid() {
            lazy = p.apply(mi.lazy_offset).lazy_info_ptr()
        }
    }
    for f in mi.ordered_coder_fields {
        if f.funcs.size == nil {
            continue
        }
        let fptr = p.apply(f.offset)
        if f.presence_index != NO_PRESENCE {
            if not presence.present(f.presence_index) {
                continue
            }
            if f.is_lazy and fptr.atomic_get_pointer().is_nil() {
                if lazy_fields(opts) {
                    size += (*lazy).size_field((f.num as uint32))
                    continue
                } else {
                    mi.lazy_unmarshal(p, f.num)
                }
            }
            size += f.funcs.size(fptr, f, opts)
            continue
        }
        if f.is_pointer and fptr.elem().is_nil() {
            continue
        }
        size += f.funcs.size(fptr, f, opts)
    }
    if mi.unknown_offset.is_valid() {
        {
            let u = mi.get_unknown_bytes(p)
            if u != nil {
                size += (*u).length()
            }
        }
    }
    if mi.sizecache_offset.is_valid() {
        if size > (math::MAX_INT32 - 1) {
            atomic::store_int32(p.apply(mi.sizecache_offset).int32(), 0)
        } else {
            atomic::store_int32(p.apply(mi.sizecache_offset).int32(), ((size + 1) as int32))
        }
    }
    return size
}

// marshal is protoreflect.Methods.Marshal.
function (mi: &MessageInfo).marshal_1(in: piface::MarshalInput) -> (piface::MarshalOutput, Error) {
    let mutable err: Error = nil
    _ = err
    let mutable p: Pointer_1 = Pointer_1 {}
    {
        let (ms, ok) = try_as<&MessageState_1>(in.message)
        if ok {
            p = ms.pointer()
        } else {
            p = assert_as<&MessageReflectWrapper>(in.message).pointer()
        }
    }
    let (b, _tmp) = mi.marshal_append_pointer(in.buf, p, MarshalOptions { flags: in.flags })
    err = _tmp
    return (piface::MarshalOutput { buf: b }, err)
}

function (mi: &MessageInfo).marshal_append_pointer(mutable b: [byte], p: Pointer_1, opts: MarshalOptions) -> ([byte], Error) {
    mi.init_1()
    if p.is_nil() {
        return (b, nil)
    }
    if flags::PROTO_LEGACY and mi.is_message_set {
        return marshal_message_set(mi, b, p, opts)
    }
    let mutable err: Error = nil
    if mi.extension_offset.is_valid() {
        let e = p.apply(mi.extension_offset).extensions()
        (b, err) = mi.append_extensions(b, e, opts)
        if err != nil {
            return (b, err)
        }
    }
    let mutable lazy: &&protolazy::XXX_lazyUnmarshalInfo = nil
    let mutable presence: Presence = Presence {}
    if mi.presence_offset.is_valid() {
        presence = p.apply(mi.presence_offset).presence_info()
        if mi.lazy_offset.is_valid() {
            lazy = p.apply(mi.lazy_offset).lazy_info_ptr()
        }
    }
    for f in mi.ordered_coder_fields {
        if f.funcs.marshal == nil {
            continue
        }
        let fptr = p.apply(f.offset)
        if f.presence_index != NO_PRESENCE {
            if not presence.present(f.presence_index) {
                continue
            }
            if f.is_lazy {
                if f.is_pointer and fptr.atomic_get_pointer().is_nil() {
                    if lazy_fields(opts) {
                        (b, _) = (*lazy).append_field(b, (f.num as uint32))
                        continue
                    } else {
                        mi.lazy_unmarshal(p, f.num)
                    }
                }
                (b, err) = f.funcs.marshal(b, fptr, f, opts)
                if err != nil {
                    return (b, err)
                }
                continue
            } else if f.is_pointer and fptr.elem().is_nil() {
                continue
            }
            (b, err) = f.funcs.marshal(b, fptr, f, opts)
            if err != nil {
                return (b, err)
            }
            continue
        }
        if f.is_pointer and fptr.elem().is_nil() {
            continue
        }
        (b, err) = f.funcs.marshal(b, fptr, f, opts)
        if err != nil {
            return (b, err)
        }
    }
    if mi.unknown_offset.is_valid() and not mi.is_message_set {
        {
            let u = mi.get_unknown_bytes(p)
            if u != nil {
                b = b.extend((*u))
            }
        }
    }
    return (b, nil)
}

// fullyLazyExtensions returns true if we should attempt to keep extensions lazy over size and marshal.
function fully_lazy_extensions(opts: MarshalOptions) -> boolean {
    return (opts.flags & piface::MARSHAL_DETERMINISTIC) == 0
}

// lazyFields returns true if we should attempt to keep fields lazy over size and marshal.
function lazy_fields(opts: MarshalOptions) -> boolean {
    return (opts.flags & piface::MARSHAL_DETERMINISTIC) == 0
}

function (mi: &MessageInfo).size_extensions(ext: &{int32: ExtensionField}, opts: MarshalOptions) -> integer {
    let mutable n: integer = 0
    _ = n
    if ext == nil {
        return 0
    }
    for (_, x) in (*ext) {
        let xi = get_extension_field_info(x.type())
        if xi.funcs.size == nil {
            continue
        }
        if fully_lazy_extensions(opts) {
            {
                let lb = x.lazy_buffer()
                if lb != nil {
                    n += lb.length()
                    continue
                }
            }
        }
        n += xi.funcs.size(x.value(), xi.tagsize, opts)
    }
    return n
}

function (mi: &MessageInfo).append_extensions(mutable b: [byte], ext: &{int32: ExtensionField}, opts: MarshalOptions) -> ([byte], Error) {
    if ext == nil {
        return (b, nil)
    }
    when (*ext).length() is {
        0 => {
            return (b, nil)
        }
        1 => {
            let mutable err: Error = nil
            for (_, x) in (*ext) {
                let xi = get_extension_field_info(x.type())
                if fully_lazy_extensions(opts) {
                    {
                        let lb = x.lazy_buffer()
                        if lb != nil {
                            b = b.extend(lb)
                            continue
                        }
                    }
                }
                (b, err) = xi.funcs.marshal(b, x.value(), xi.wiretag, opts)
            }
            return (b, err)
        }
        _ => {
            let mutable keys = ([integer])::with_capacity((*ext).length())
            for (k, _) in (*ext) {
                keys = keys.appending((k as integer))
            }
            sort::ints(keys)
            let mutable err_1: Error = nil
            for k_1 in keys {
                let x_1 = (*ext)[(k_1 as int32)]
                let xi_1 = get_extension_field_info(x_1.type())
                if fully_lazy_extensions(opts) {
                    {
                        let lb_1 = x_1.lazy_buffer()
                        if lb_1 != nil {
                            b = b.extend(lb_1)
                            continue
                        }
                    }
                }
                (b, err_1) = xi_1.funcs.marshal(b, x_1.value(), xi_1.wiretag, opts)
                if err_1 != nil {
                    return (b, err_1)
                }
            }
            return (b, nil)
        }
    }
}
