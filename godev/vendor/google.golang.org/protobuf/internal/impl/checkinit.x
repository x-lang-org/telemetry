// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module impl

import sync
import "google.golang.org/protobuf/internal/errors"
import "google.golang.org/protobuf/reflect/protoreflect"
import "google.golang.org/protobuf/runtime/protoiface"

function (mi: &MessageInfo).check_initialized(in: protoiface::CheckInitializedInput) -> (protoiface::CheckInitializedOutput, Error) {
    let mutable p: Pointer_1 = Pointer_1 {}
    {
        let (ms, ok) = try_as<&MessageState_1>(in.message)
        if ok {
            p = ms.pointer()
        } else {
            p = assert_as<&MessageReflectWrapper>(in.message).pointer()
        }
    }
    return (protoiface::CheckInitializedOutput {}, mi.check_initialized_pointer(p))
}

function (mi: &MessageInfo).check_initialized_pointer(p: Pointer_1) -> Error {
    mi.init_1()
    if not mi.needs_init_check {
        return nil
    }
    if p.is_nil() {
        for f in mi.ordered_coder_fields {
            if f.is_required {
                return errors::required_not_set((mi.desc.fields().by_number(f.num).full_name() as string))
            }
        }
        return nil
    }
    let mutable presence: Presence = Presence {}
    if mi.presence_offset.is_valid() {
        presence = p.apply(mi.presence_offset).presence_info()
    }
    if mi.extension_offset.is_valid() {
        let e = p.apply(mi.extension_offset).extensions()
        {
            let err = mi.is_init_extensions(e)
            if err != nil {
                return err
            }
        }
    }
    for f_1 in mi.ordered_coder_fields {
        if not f_1.is_required and (f_1.funcs.is_init == nil) {
            continue
        }
        if f_1.presence_index != NO_PRESENCE {
            if not presence.present(f_1.presence_index) {
                if f_1.is_required {
                    return errors::required_not_set((mi.desc.fields().by_number(f_1.num).full_name() as string))
                }
                continue
            }
            if f_1.funcs.is_init != nil {
                f_1.mi.init_1()
                if f_1.mi.needs_init_check {
                    if f_1.is_lazy and p.apply(f_1.offset).atomic_get_pointer().is_nil() {
                        let lazy = *p.apply(mi.lazy_offset).lazy_info_ptr()
                        if not lazy.allowed_partial() {
                            continue
                        }
                        mi.lazy_unmarshal(p, f_1.num)
                    }
                    {
                        let err_1 = f_1.funcs.is_init(p.apply(f_1.offset), f_1)
                        if err_1 != nil {
                            return err_1
                        }
                    }
                }
            }
            continue
        }
        let fptr = p.apply(f_1.offset)
        if f_1.is_pointer and fptr.elem().is_nil() {
            if f_1.is_required {
                return errors::required_not_set((mi.desc.fields().by_number(f_1.num).full_name() as string))
            }
            continue
        }
        if f_1.funcs.is_init == nil {
            continue
        }
        {
            let err_2 = f_1.funcs.is_init(fptr, f_1)
            if err_2 != nil {
                return err_2
            }
        }
    }
    return nil
}

function (mi: &MessageInfo).is_init_extensions(ext: &{int32: ExtensionField}) -> Error {
    if ext == nil {
        return nil
    }
    for (_, x) in (*ext) {
        let ei = get_extension_field_info(x.type())
        if (ei.funcs.is_init == nil) or x.is_unexpanded_lazy() {
            continue
        }
        let v = x.value()
        if not v.is_valid() {
            continue
        }
        {
            let err = ei.funcs.is_init(v)
            if err != nil {
                return err
            }
        }
    }
    return nil
}

let mutable needs_init_check_mu: sync::Mutex
let mutable needs_init_check_map: sync::Map

// needsInitCheck reports whether a message needs to be checked for partial initialization.
//
// It returns true if the message transitively includes any required or extension fields.
function needs_init_check(md: protoreflect::MessageDescriptor) -> boolean {
    {
        let (v, ok) = needs_init_check_map.load(md)
        if ok {
            {
                let (has, ok_1) = try_as<boolean>(v)
                if ok_1 {
                    return has
                }
            }
        }
    }
    needs_init_check_mu.lock()
    defer needs_init_check_mu.unlock()
    return needs_init_check_locked(md)
}

function needs_init_check_locked(md: protoreflect::MessageDescriptor) -> boolean {
    let mutable has: boolean = false
    function() {
        {
            let (v, ok) = needs_init_check_map.load(md)
            if ok {
                let (has_1, ok_1) = try_as<boolean>(v)
                has = ok_1 and has_1
                return
            }
        }
        needs_init_check_map.store(md, struct {} {})
        defer function() {
            needs_init_check_map.store(md, has)
        }()
        if md.required_numbers().len() > 0 {
            has = true
            return
        }
        if md.extension_ranges().len() > 0 {
            has = true
            return
        }
        {
            let mutable i = 0
            while i < md.fields().len() {
                let mutable fd = md.fields().get(i)
                if fd.is_map() {
                    fd = fd.map_value()
                }
                let fmd = fd.message()
                if (fmd != nil) and needs_init_check_locked(fmd) {
                    has = true
                    return
                }
                i += 1
            }
        }
        has = false
        return
    }()
    return has
}
