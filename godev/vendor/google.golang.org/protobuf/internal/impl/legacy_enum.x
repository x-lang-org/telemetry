// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module impl

import fmt
import reflect
import strings
import sync
import "google.golang.org/protobuf/internal/filedesc"
import "google.golang.org/protobuf/internal/strs"
import "google.golang.org/protobuf/reflect/protoreflect"

// legacyEnumName returns the name of enums used in legacy code.
// It is neither the protobuf full name nor the qualified Go name,
// but rather an odd hybrid of both.
function legacy_enum_name(ed: protoreflect::EnumDescriptor) -> string {
    let mutable proto_pkg: string = ""
    let mutable enum_name = (ed.full_name() as string)
    {
        let fd = ed.parent_file()
        if fd != nil {
            proto_pkg = (fd.package() as string)
            enum_name = strings::trim_prefix(enum_name, proto_pkg + ".")
        }
    }
    if proto_pkg == "" {
        return strs::go_camel_case(enum_name)
    }
    return proto_pkg + "." + strs::go_camel_case(enum_name)
}

// legacyWrapEnum wraps v as a protoreflect.Enum,
// where v must be a int32 kind and not implement the v2 API already.
function legacy_wrap_enum(v: reflect::Value) -> protoreflect::Enum {
    let et = legacy_load_enum_type(v.type())
    return et.new((v.int() as protoreflect::EnumNumber))
}

let mutable legacy_enum_type_cache: sync::Map

// legacyLoadEnumType dynamically loads a protoreflect.EnumType for t,
// where t must be an int32 kind and not implement the v2 API already.
function legacy_load_enum_type(t: reflect::Type) -> protoreflect::EnumType {
    {
        let (mutable et, ok) = legacy_enum_type_cache.load(t)
        if ok {
            return assert_as<protoreflect::EnumType>(et)
        }
    }
    let mutable et_1: protoreflect::EnumType = nil
    let ed = legacy_load_enum_desc(t)
    et_1 = &LegacyEnumType { desc: ed, go_type: t }
    {
        let (mutable et_2, ok_1) = legacy_enum_type_cache.load_or_store(t, et_1)
        if ok_1 {
            return assert_as<protoreflect::EnumType>(et_2)
        }
    }
    return et_1
}

struct LegacyEnumType {
    desc: protoreflect::EnumDescriptor,
    go_type: reflect::Type,
    m: sync::Map,
}

export function (t: &LegacyEnumType).new(n: protoreflect::EnumNumber) -> protoreflect::Enum {
    {
        let (e, ok) = t.m.load(n)
        if ok {
            return assert_as<protoreflect::Enum>(e)
        }
    }
    let e_1 = &LegacyEnumWrapper { num: n, pb_typ: t, go_typ: t.go_type }
    t.m.store(n, e_1)
    return e_1
}

export function (t: &LegacyEnumType).descriptor() -> protoreflect::EnumDescriptor {
    return t.desc
}

struct LegacyEnumWrapper {
    num: protoreflect::EnumNumber,
    pb_typ: protoreflect::EnumType,
    go_typ: reflect::Type,
}

export function (e: &LegacyEnumWrapper).descriptor() -> protoreflect::EnumDescriptor {
    return e.pb_typ.descriptor()
}

export function (e: &LegacyEnumWrapper).type() -> protoreflect::EnumType {
    return e.pb_typ
}

export function (e: &LegacyEnumWrapper).number() -> protoreflect::EnumNumber {
    return e.num
}

export function (e: &LegacyEnumWrapper).proto_reflect() -> protoreflect::Enum {
    return e
}

function (e: &LegacyEnumWrapper).proto_unwrap() -> any {
    let v = reflect::new(e.go_typ).elem()
    v.set_int((e.num as int64))
    return v.interface()
}

let _: protoreflect::Enum = (nil as (&LegacyEnumWrapper))
let _: Unwrapper = (nil as (&LegacyEnumWrapper))

let mutable legacy_enum_desc_cache: sync::Map

// LegacyLoadEnumDesc returns an EnumDescriptor derived from the Go type,
// which must be an int32 kind and not implement the v2 API already.
//
// This is exported for testing purposes.
export function legacy_load_enum_desc(t: reflect::Type) -> protoreflect::EnumDescriptor {
    {
        let (mutable ed, ok) = legacy_enum_desc_cache.load(t)
        if ok {
            return assert_as<protoreflect::EnumDescriptor>(ed)
        }
    }
    let ev = reflect::zero(t).interface()
    {
        let (_, ok_1) = try_as<protoreflect::Enum>(ev)
        if ok_1 {
            panic(fmt::sprintf("%v already implements proto.Enum", t))
        }
    }
    let (ed_v1, ok_2) = try_as<EnumV1>(ev)
    if not ok_2 {
        return aberrant_load_enum_desc(t)
    }
    let (b, idxs) = ed_v1.enum_descriptor()
    let mutable ed_1: protoreflect::EnumDescriptor = nil
    if idxs.length() == 1 {
        ed_1 = legacy_load_file_desc(b).enums().get(idxs[0])
    } else {
        let mutable md = legacy_load_file_desc(b).messages().get(idxs[0])
        for i in idxs[1..<idxs.length() - 1] {
            md = md.messages().get(i)
        }
        ed_1 = md.enums().get(idxs[idxs.length() - 1])
    }
    {
        let (mutable ed_2, ok_3) = legacy_enum_desc_cache.load_or_store(t, ed_1)
        if ok_3 {
            return assert_as<protoreflect::EnumDescriptor>(ed_2)
        }
    }
    return ed_1
}

let mutable aberrant_enum_desc_cache: sync::Map

// aberrantLoadEnumDesc returns an EnumDescriptor derived from the Go type,
// which must not implement protoreflect.Enum or enumV1.
//
// If the type does not implement enumV1, then there is no reliable
// way to derive the original protobuf type information.
// We are unable to use the global enum registry since it is
// unfortunately keyed by the protobuf full name, which we also do not know.
// Thus, this produces some bogus enum descriptor based on the Go type name.
function aberrant_load_enum_desc(t: reflect::Type) -> protoreflect::EnumDescriptor {
    {
        let (mutable ed, ok) = aberrant_enum_desc_cache.load(t)
        if ok {
            return assert_as<protoreflect::EnumDescriptor>(ed)
        }
    }
    let mutable ed_1 = &filedesc::Enum { l2: &filedesc::EnumL2 {} }
    ed_1.l0.full_name = aberrant_derive_full_name(t)
    ed_1.l0.parent_file = filedesc::surrogate_proto3
    ed_1.l1.edition_features = ed_1.l0.parent_file.l1.edition_features
    ed_1.l2.values.list = ed_1.l2.values.list.appending(filedesc::EnumValue {})
    let mutable vd = &ed_1.l2.values.list[0]
    vd.l0.full_name = ed_1.l0.full_name + "_UNKNOWN"
    vd.l0.parent_file = ed_1.l0.parent_file
    vd.l0.parent = ed_1
    {
        let (mutable ed_2, ok_1) = aberrant_enum_desc_cache.load_or_store(t, ed_1)
        if ok_1 {
            return assert_as<protoreflect::EnumDescriptor>(ed_2)
        }
    }
    return ed_1
}

// AberrantDeriveFullName derives a fully qualified protobuf name for the given Go type
// The provided name is not guaranteed to be stable nor universally unique.
// It should be sufficiently unique within a program.
//
// This is exported for testing purposes.
export function aberrant_derive_full_name(t: reflect::Type) -> protoreflect::FullName {
    let sanitize = function(r: character) -> character {
        when {
            (r == '/') => {
                return '.'
            }
            (('a' <= r) and (r <= 'z')) | (('A' <= r) and (r <= 'Z')) | (('0' <= r) and (r <= '9')) => {
                return r
            }
            _ => {
                return '_'
            }
        }
    }
    let prefix = strings::map(sanitize, t.pkg_path())
    let mutable suffix = strings::map(sanitize, t.name())
    if suffix == "" {
        suffix = fmt::sprintf("UnknownX%X", reflect::value_of(t).pointer())
    }
    let mutable ss = strings::split(prefix, ".").appending(suffix)
    for (i, s) in ss {
        if (s == "") or (('0' <= s[0]) and (s[0] <= '9')) {
            ss[i] = "x" + s
        }
    }
    return (strings::join(ss, ".") as protoreflect::FullName)
}
