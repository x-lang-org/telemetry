// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module proto

import fmt
import reflect
import strconv
import strings
import sync
import "google.golang.org/protobuf/reflect/protoreflect"
import "google.golang.org/protobuf/runtime/protoimpl"

// StructProperties represents protocol buffer type information for a
// generated protobuf message in the open-struct API.
//
// Deprecated: Do not use.
export struct StructProperties {
    export prop: [&Properties] `json:"Prop" xml:"Prop,xdefault"`,
    export oneof_types: {string: &OneofProperties} `json:"OneofTypes" xml:"OneofTypes,xdefault"`,
}

// Properties represents the type information for a protobuf message field.
//
// Deprecated: Do not use.
export struct Properties {
    export name: string `json:"Name" xml:"Name,xdefault"`,
    export orig_name: string `json:"OrigName" xml:"OrigName,xdefault"`,
    export json_name: string `json:"JSONName" xml:"JSONName,xdefault"`,
    export enum: string `json:"Enum" xml:"Enum,xdefault"`,
    export weak: string `json:"Weak" xml:"Weak,xdefault"`,
    export wire: string `json:"Wire" xml:"Wire,xdefault"`,
    export wire_type: integer `json:"WireType" xml:"WireType,xdefault"`,
    export tag: integer `json:"Tag" xml:"Tag,xdefault"`,
    export required: boolean `json:"Required" xml:"Required,xdefault"`,
    export optional: boolean `json:"Optional" xml:"Optional,xdefault"`,
    export repeated: boolean `json:"Repeated" xml:"Repeated,xdefault"`,
    export packed: boolean `json:"Packed" xml:"Packed,xdefault"`,
    export proto3: boolean `json:"Proto3" xml:"Proto3,xdefault"`,
    export oneof: boolean `json:"Oneof" xml:"Oneof,xdefault"`,
    export default: string `json:"Default" xml:"Default,xdefault"`,
    export has_default: boolean `json:"HasDefault" xml:"HasDefault,xdefault"`,
    export map_key_prop: &Properties `json:"MapKeyProp" xml:"MapKeyProp,xdefault"`,
    export map_val_prop: &Properties `json:"MapValProp" xml:"MapValProp,xdefault"`,
}

// OneofProperties represents the type information for a protobuf oneof.
//
// Deprecated: Do not use.
export struct OneofProperties {
    export type: reflect::Type `json:"Type" xml:"Type,xdefault"`,
    export field: integer `json:"Field" xml:"Field,xdefault"`,
    export prop: &Properties `json:"Prop" xml:"Prop,xdefault"`,
}

// String formats the properties in the protobuf struct field tag style.
export function (p: &Properties).string() -> string {
    let mutable s = p.wire
    s += "," + strconv::itoa(p.tag)
    if p.required {
        s += ",req"
    }
    if p.optional {
        s += ",opt"
    }
    if p.repeated {
        s += ",rep"
    }
    if p.packed {
        s += ",packed"
    }
    s += ",name=" + p.orig_name
    if p.json_name != "" {
        s += ",json=" + p.json_name
    }
    if p.enum.length() > 0 {
        s += ",enum=" + p.enum
    }
    if p.weak.length() > 0 {
        s += ",weak=" + p.weak
    }
    if p.proto3 {
        s += ",proto3"
    }
    if p.oneof {
        s += ",oneof"
    }
    if p.has_default {
        s += ",def=" + p.default
    }
    return s
}

// Parse populates p by parsing a string in the protobuf struct field tag style.
export function (mutable p: &Properties).parse(mutable tag: string) {
    while tag.length() > 0 {
        let mutable i = strings::index_byte(tag, ',')
        if i < 0 {
            i = tag.length()
        }
        {
            let s = tag[..<i]
            when {
                strings::has_prefix(s, "name=") => {
                    p.orig_name = s["name=".length()..]
                }
                strings::has_prefix(s, "json=") => {
                    p.json_name = s["json=".length()..]
                }
                strings::has_prefix(s, "enum=") => {
                    p.enum = s["enum=".length()..]
                }
                strings::has_prefix(s, "weak=") => {
                    p.weak = s["weak=".length()..]
                }
                (strings::trim(s, "0123456789") == "") => {
                    let (n, _) = strconv::parse_uint(s, 10, 32)
                    p.tag = (n as integer)
                }
                (s == "opt") => {
                    p.optional = true
                }
                (s == "req") => {
                    p.required = true
                }
                (s == "rep") => {
                    p.repeated = true
                }
                ((s == "varint") or (s == "zigzag32") or (s == "zigzag64")) => {
                    p.wire = s
                    p.wire_type = WIRE_VARINT
                }
                (s == "fixed32") => {
                    p.wire = s
                    p.wire_type = WIRE_FIXED32
                }
                (s == "fixed64") => {
                    p.wire = s
                    p.wire_type = WIRE_FIXED64
                }
                (s == "bytes") => {
                    p.wire = s
                    p.wire_type = WIRE_BYTES
                }
                (s == "group") => {
                    p.wire = s
                    p.wire_type = WIRE_START_GROUP
                }
                (s == "packed") => {
                    p.packed = true
                }
                (s == "proto3") => {
                    p.proto3 = true
                }
                (s == "oneof") => {
                    p.oneof = true
                }
                strings::has_prefix(s, "def=") => {
                    p.has_default = true
                    (p.default, i) = (tag["def=".length()..], tag.length())
                }
            }
        }
        tag = strings::trim_prefix(tag[i..], ",")
    }
}

// Init populates the properties from a protocol buffer struct tag.
//
// Deprecated: Do not use.
export function (mutable p: &Properties).init(typ: reflect::Type, name: string, tag: string, f: &reflect::StructField) {
    p.name = name
    p.orig_name = name
    if tag == "" {
        return
    }
    p.parse(tag)
    if (typ != nil) and (typ.kind() == reflect::MAP) {
        p.map_key_prop = &Properties {}
        p.map_key_prop.init(nil, "Key", f.tag.get("protobuf_key"), nil)
        p.map_val_prop = &Properties {}
        p.map_val_prop.init(nil, "Value", f.tag.get("protobuf_val"), nil)
    }
}

let mutable properties_cache: sync::Map

// GetProperties returns the list of properties for the type represented by t,
// which must be a generated protocol buffer message in the open-struct API,
// where protobuf message fields are represented by exported Go struct fields.
//
// Deprecated: Use protobuf reflection instead.
export function get_properties(t: reflect::Type) -> &StructProperties {
    {
        let (p, ok) = properties_cache.load(t)
        if ok {
            return assert_as<&StructProperties>(p)
        }
    }
    let (p_1, _) = properties_cache.load_or_store(t, new_properties(t))
    return assert_as<&StructProperties>(p_1)
}

function new_properties(t: reflect::Type) -> &StructProperties {
    if t.kind() != reflect::STRUCT {
        panic(fmt::sprintf("%v is not a generated message in the open-struct API", t))
    }
    let mutable has_oneof: boolean = false
    let mutable prop = &StructProperties {}
    {
        let mutable i = 0
        while i < t.num_field() {
            let mutable p = &Properties {}
            let f = t.field(i)
            let tag_field = f.tag.get("protobuf")
            p.init(f.type, f.name, tag_field, &f)
            let tag_oneof = f.tag.get("protobuf_oneof")
            if tag_oneof != "" {
                has_oneof = true
                p.orig_name = tag_oneof
            }
            if (tag_field == "") and (tag_oneof == "") and not strings::has_prefix(p.name, "XXX_") {
                p.name = "XXX_" + p.name
                p.orig_name = "XXX_" + p.orig_name
            } else if p.weak != "" {
                p.name = p.orig_name
            }
            prop.prop = prop.prop.appending(p)
            i += 1
        }
    }
    if has_oneof {
        let mutable oneof_wrappers: [any] = nil
        {
            let (fn, ok) = reflect::ptr_to(t).method_by_name("xxx_oneof_funcs")
            if ok {
                oneof_wrappers = assert_as<[any]>(fn.func.call(([reflect::Value]) { reflect::zero(fn.type.in(0)) })[3].interface())
            }
        }
        {
            let (fn_1, ok_1) = reflect::ptr_to(t).method_by_name("xxx_oneof_wrappers")
            if ok_1 {
                oneof_wrappers = assert_as<[any]>(fn_1.func.call(([reflect::Value]) { reflect::zero(fn_1.type.in(0)) })[0].interface())
            }
        }
        {
            let (m, ok_2) = try_as<protoreflect::ProtoMessage>(reflect::zero(reflect::ptr_to(t)).interface())
            if ok_2 {
                {
                    let (m_1, ok_3) = try_as<interface { function proto_message_info() -> &protoimpl::MessageInfo }>(m.proto_reflect())
                    if ok_3 {
                        oneof_wrappers = m_1.proto_message_info().oneof_wrappers
                    }
                }
            }
        }
        prop.oneof_types = ({string: &OneofProperties})::new()
        for wrapper in oneof_wrappers {
            let mutable p_1 = &OneofProperties { type: reflect::value_of(wrapper).type(), prop: &Properties {} }
            let f_1 = p_1.type.elem().field(0)
            p_1.prop.name = f_1.name
            p_1.prop.parse(f_1.tag.get("protobuf"))
            let mutable found_oneof: boolean = false
            {
                let mutable i_1 = 0
                while (i_1 < t.num_field()) and not found_oneof {
                    if p_1.type.assignable_to(t.field(i_1).type) {
                        p_1.field = i_1
                        found_oneof = true
                    }
                    i_1 += 1
                }
            }
            if not found_oneof {
                panic(fmt::sprintf("%v is not a generated message in the open-struct API", t))
            }
            prop.oneof_types[p_1.prop.orig_name] = p_1
        }
    }
    return prop
}

export function (sp: &StructProperties).len() -> integer {
    return sp.prop.length()
}

export function (sp: &StructProperties).less(i: integer, j: integer) -> boolean {
    return false
}

export function (sp: &StructProperties).swap(i: integer, j: integer) {
    return
}
