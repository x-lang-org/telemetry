// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module impl

import sync
import sync.atomic
import "google.golang.org/protobuf/encoding/protowire"
import "google.golang.org/protobuf/internal/errors"
import "google.golang.org/protobuf/reflect/protoreflect"

struct ExtensionFieldInfo {
    wiretag: uint64,
    tagsize: integer,
    unmarshal_needs_value: boolean,
    funcs: ValueCoderFuncs,
    validation: ValidationInfo,
}

function get_extension_field_info(xt: protoreflect::ExtensionType) -> &ExtensionFieldInfo {
    {
        let (xi, ok) = try_as<&ExtensionInfo>(xt)
        if ok {
            xi.lazy_init()
            return xi.info
        }
    }
    return make_extension_field_info(xt.type_descriptor())
}

function make_extension_field_info(xd: protoreflect::ExtensionDescriptor) -> &ExtensionFieldInfo {
    let mutable wiretag: uint64 = 0
    if not xd.is_packed() {
        wiretag = protowire::encode_tag(xd.number(), wire_types[xd.kind()])
    } else {
        wiretag = protowire::encode_tag(xd.number(), protowire::BYTES_TYPE)
    }
    let mutable e = &ExtensionFieldInfo { wiretag: wiretag, tagsize: protowire::size_varint(wiretag), funcs: encoder_funcs_for_value(xd) }
    when xd.kind() is {
        protoreflect::MESSAGE_KIND | protoreflect::GROUP_KIND | protoreflect::ENUM_KIND => {
            e.unmarshal_needs_value = true
        }
        _ => {
            if xd.cardinality() == protoreflect::REPEATED {
                e.unmarshal_needs_value = true
            }
        }
    }
    return e
}

struct LazyExtensionValue {
    atomic_once: uint32,
    mu: sync::Mutex,
    xi: &ExtensionFieldInfo,
    value: protoreflect::Value,
    b: [byte],
}

export struct ExtensionField {
    typ: protoreflect::ExtensionType,
    value_field: protoreflect::Value,
    lazy: &LazyExtensionValue,
}

function (mutable f: &ExtensionField).append_lazy_bytes(xt: protoreflect::ExtensionType, xi: &ExtensionFieldInfo, num: protowire::Number, wtyp: protowire::Type, b: [byte]) {
    if f.lazy == nil {
        f.lazy = &LazyExtensionValue { xi: xi }
    }
    f.typ = xt
    f.lazy.xi = xi
    f.lazy.b = protowire::append_tag(f.lazy.b, num, wtyp)
    f.lazy.b = f.lazy.b.extend(b)
}

function (f: &ExtensionField).can_lazy(xt: protoreflect::ExtensionType) -> boolean {
    if f.typ == nil {
        return true
    }
    if (f.typ == xt) and (f.lazy != nil) and (atomic::load_uint32(&f.lazy.atomic_once) == 0) {
        return true
    }
    return false
}

// isUnexpandedLazy returns true if the ExensionField is lazy and not
// yet expanded, which means it's present and already checked for
// initialized required fields.
function (f: &ExtensionField).is_unexpanded_lazy() -> boolean {
    return (f.lazy != nil) and (atomic::load_uint32(&f.lazy.atomic_once) == 0)
}

// lazyBuffer retrieves the buffer for a lazy extension if it's not yet expanded.
//
// The returned buffer has to be kept over whatever operation we're planning,
// as re-retrieving it will fail after the message is lazily decoded.
function (f: &ExtensionField).lazy_buffer() -> [byte] {
    if not f.is_unexpanded_lazy() {
        return nil
    }
    f.lazy.mu.lock()
    defer f.lazy.mu.unlock()
    return f.lazy.b
}

function (mutable f: &ExtensionField).lazy_init() {
    f.lazy.mu.lock()
    defer f.lazy.mu.unlock()
    if atomic::load_uint32(&f.lazy.atomic_once) == 1 {
        return
    }
    if f.lazy.xi != nil {
        let mutable b = f.lazy.b
        let mutable val = f.typ.new()
        while b.length() > 0 {
            let mutable tag: uint64 = 0
            if b[0] < 0x80 {
                tag = (b[0] as uint64)
                b = b[1..]
            } else if (b.length() >= 2) and (b[1] < 128) {
                tag = ((b[0] & 0x7f) as uint64) + ((b[1] as uint64) << 7)
                b = b[2..]
            } else {
                let mutable n: integer = 0
                (tag, n) = protowire::consume_varint(b)
                if n < 0 {
                    panic(errors::new("bad tag in lazy extension decoding"))
                }
                b = b[n..]
            }
            let num = ((tag >> 3) as protowire::Number)
            let wtyp = ((tag & 7) as protowire::Type)
            let mutable out: UnmarshalOutput = UnmarshalOutput {}
            let mutable err: Error = nil
            (val, out, err) = f.lazy.xi.funcs.unmarshal(b, val, num, wtyp, lazy_unmarshal_options)
            if err != nil {
                panic(errors::new("decode failure in lazy extension decoding: %v", err))
            }
            b = b[out.n..]
        }
        f.lazy.value = val
    } else {
        panic("No support for lazy fns for ExtensionField")
    }
    f.lazy.xi = nil
    f.lazy.b = nil
    atomic::store_uint32(&f.lazy.atomic_once, 1)
}

// Set sets the type and value of the extension field.
// This must not be called concurrently.
export function (mutable f: &ExtensionField).set(t: protoreflect::ExtensionType, v: protoreflect::Value) {
    f.typ = t
    f.value_field = v
    f.lazy = nil
}

// Value returns the value of the extension field.
// This may be called concurrently.
export function (f: &ExtensionField).value() -> protoreflect::Value {
    if f.lazy != nil {
        if atomic::load_uint32(&f.lazy.atomic_once) == 0 {
            f.lazy_init()
        }
        return f.lazy.value
    }
    return f.value_field
}

// Type returns the type of the extension field.
// This may be called concurrently.
export function (f: ExtensionField).type() -> protoreflect::ExtensionType {
    return f.typ
}

// IsSet returns whether the extension field is set.
// This may be called concurrently.
export function (f: ExtensionField).is_set() -> boolean {
    return f.typ != nil
}

// IsLazy reports whether a field is lazily encoded.
// It is exported for testing.
export function is_lazy(m: protoreflect::Message, fd: protoreflect::FieldDescriptor) -> boolean {
    let mutable mi: &MessageInfo = nil
    let mutable p: Pointer_1 = Pointer_1 {}
    when m is {
        &MessageState_1 as m_1 => {
            mi = m_1.message_info()
            p = m_1.pointer()
        }
        &MessageReflectWrapper as m_1 => {
            mi = m_1.message_info()
            p = m_1.pointer()
        }
        _ => {
            return false
        }
    }
    let (xd, mutable ok) = try_as<protoreflect::ExtensionTypeDescriptor>(fd)
    if not ok {
        return false
    }
    let xt = xd.type()
    let ext = mi.extension_map(p)
    if ext == nil {
        return false
    }
    let (f, _tmp) = (*ext)[(fd.number() as int32)]
    ok = _tmp
    if not ok {
        return false
    }
    return (f.typ == xt) and (f.lazy != nil) and (atomic::load_uint32(&f.lazy.atomic_once) == 0)
}
