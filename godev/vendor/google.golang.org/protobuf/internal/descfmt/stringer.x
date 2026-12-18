// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Package descfmt provides functionality to format descriptors.

module descfmt

import fmt
import io
import reflect
import strconv
import strings
import "google.golang.org/protobuf/internal/detrand"
import "google.golang.org/protobuf/internal/pragma"
import "google.golang.org/protobuf/reflect/protoreflect"

interface List extends pragma::DoNotImplement {
    function len() -> integer
}

export function format_list(s: fmt::State, r: character, vs: List) {
    io::write_string(s, format_list_opt(vs, true, (r == 'v') and (s.flag('+') or s.flag('#'))))
}

function format_list_opt(vs: List, is_root: boolean, allow_multi: boolean) -> string {
    let (mutable start, mutable end) = ("[", "]")
    if is_root {
        let mutable name: string = ""
        when vs is {
            protoreflect::Names => {
                name = "Names"
            }
            protoreflect::FieldNumbers => {
                name = "FieldNumbers"
            }
            protoreflect::FieldRanges => {
                name = "FieldRanges"
            }
            protoreflect::EnumRanges => {
                name = "EnumRanges"
            }
            protoreflect::FileImports => {
                name = "FileImports"
            }
            protoreflect::Descriptor => {
                name = reflect::value_of(vs).method_by_name("get").type().out(0).name() + "s"
            }
            _ => {
                name = reflect::value_of(vs).elem().type().name()
            }
        }
        (start, end) = (name + "{", "}")
    }
    let mutable ss: [string] = nil
    when vs is {
        protoreflect::Names as vs_1 => {
            {
                let mutable i = 0
                while i < vs_1.len() {
                    ss = ss.appending(fmt::sprint(vs_1.get(i)))
                    i += 1
                }
            }
            return start + join_strings(ss, false) + end
        }
        protoreflect::FieldNumbers as vs_1 => {
            {
                let mutable i_1 = 0
                while i_1 < vs_1.len() {
                    ss = ss.appending(fmt::sprint(vs_1.get(i_1)))
                    i_1 += 1
                }
            }
            return start + join_strings(ss, false) + end
        }
        protoreflect::FieldRanges as vs_1 => {
            {
                let mutable i_2 = 0
                while i_2 < vs_1.len() {
                    let r = vs_1.get(i_2)
                    if (r[0] + 1) == r[1] {
                        ss = ss.appending(fmt::sprintf("%d", r[0]))
                    } else {
                        ss = ss.appending(fmt::sprintf("%d:%d", r[0], r[1]))
                    }
                    i_2 += 1
                }
            }
            return start + join_strings(ss, false) + end
        }
        protoreflect::EnumRanges as vs_1 => {
            {
                let mutable i_3 = 0
                while i_3 < vs_1.len() {
                    let r_1 = vs_1.get(i_3)
                    if r_1[0] == r_1[1] {
                        ss = ss.appending(fmt::sprintf("%d", r_1[0]))
                    } else {
                        ss = ss.appending(fmt::sprintf("%d:%d", r_1[0], (r_1[1] as int64) + 1))
                    }
                    i_3 += 1
                }
            }
            return start + join_strings(ss, false) + end
        }
        protoreflect::FileImports as vs_1 => {
            {
                let mutable i_4 = 0
                while i_4 < vs_1.len() {
                    let rs: Records = Records {}
                    let fi = vs_1.get(i_4)
                    let rv = reflect::value_of(fi)
                    rs.append(rv, ([AttrAndName]) { AttrAndName { attr: fi.path(), name: "Path" }, AttrAndName { attr: fi.package(), name: "Package" }, AttrAndName { attr: fi.is_public, name: "IsPublic" }, AttrAndName { attr: fi.is_weak, name: "IsWeak" } }...)
                    ss = ss.appending("{" + rs.join() + "}")
                    i_4 += 1
                }
            }
            return start + join_strings(ss, allow_multi) + end
        }
        _ => {
            let vs_1 = vs
            let (_, is_enum_value) = try_as<protoreflect::EnumValueDescriptors>(vs_1)
            {
                let mutable i_5 = 0
                while i_5 < vs_1.len() {
                    let m = reflect::value_of(vs_1).method_by_name("get")
                    let v = m.call(([reflect::Value]) { reflect::value_of(i_5) })[0].interface()
                    ss = ss.appending(format_desc_opt(assert_as<protoreflect::Descriptor>(v), false, allow_multi and not is_enum_value, nil))
                    i_5 += 1
                }
            }
            return start + join_strings(ss, allow_multi and is_enum_value) + end
        }
    }
}

struct AttrAndName {
    attr: any,
    name: string,
}

export function format_desc(s: fmt::State, r: character, t: protoreflect::Descriptor) {
    io::write_string(s, format_desc_opt(t, true, (r == 'v') and (s.flag('+') or s.flag('#')), nil))
}

export function internal_format_desc_opt_for_testing(t: protoreflect::Descriptor, is_root: boolean, allow_multi: boolean, record: (string) -> unit) -> string {
    return format_desc_opt(t, is_root, allow_multi, record)
}

function format_desc_opt(t: protoreflect::Descriptor, is_root: boolean, allow_multi: boolean, record: (string) -> unit) -> string {
    let rv = reflect::value_of(t)
    let rt = rv.method_by_name("proto_type").type().in(0)
    let (mutable start, end) = ("{", "}")
    if is_root {
        start = rt.name() + "{"
    }
    let (fd, is_file) = try_as<protoreflect::FileDescriptor>(t)
    let mutable rs = Records { allow_multi: allow_multi, record: record }
    if t.is_placeholder() {
        if is_file {
            rs.append(rv, ([AttrAndName]) { AttrAndName { attr: fd.path(), name: "Path" }, AttrAndName { attr: fd.package(), name: "Package" }, AttrAndName { attr: fd.is_placeholder(), name: "IsPlaceholder" } }...)
        } else {
            rs.append(rv, ([AttrAndName]) { AttrAndName { attr: t.full_name(), name: "FullName" }, AttrAndName { attr: t.is_placeholder(), name: "IsPlaceholder" } }...)
        }
    } else {
        when {
            is_file => {
                rs.append(rv, AttrAndName { attr: fd.syntax(), name: "Syntax" })
            }
            is_root => {
                rs.append(rv, ([AttrAndName]) { AttrAndName { attr: t.syntax(), name: "Syntax" }, AttrAndName { attr: t.full_name(), name: "FullName" } }...)
            }
            _ => {
                rs.append(rv, AttrAndName { attr: t.name(), name: "Name" })
            }
        }
        when t is {
            protoreflect::FieldDescriptor as t_1 => {
                let accessors = ([AttrAndName]) { AttrAndName { attr: t_1.number(), name: "Number" }, AttrAndName { attr: t_1.cardinality(), name: "Cardinality" }, AttrAndName { attr: t_1.kind(), name: "Kind" }, AttrAndName { attr: t_1.has_json_name(), name: "HasJSONName" }, AttrAndName { attr: t_1.json_name(), name: "JSONName" }, AttrAndName { attr: t_1.has_presence(), name: "HasPresence" }, AttrAndName { attr: t_1.is_extension(), name: "IsExtension" }, AttrAndName { attr: t_1.is_packed(), name: "IsPacked" }, AttrAndName { attr: t_1.is_weak(), name: "IsWeak" }, AttrAndName { attr: t_1.is_list(), name: "IsList" }, AttrAndName { attr: t_1.is_map(), name: "IsMap" }, AttrAndName { attr: t_1.map_key(), name: "MapKey" }, AttrAndName { attr: t_1.map_value(), name: "MapValue" }, AttrAndName { attr: t_1.has_default(), name: "HasDefault" }, AttrAndName { attr: t_1.default(), name: "Default" }, AttrAndName { attr: t_1.containing_oneof(), name: "ContainingOneof" }, AttrAndName { attr: t_1.containing_message(), name: "ContainingMessage" }, AttrAndName { attr: t_1.message(), name: "Message" }, AttrAndName { attr: t_1.enum(), name: "Enum" } }
                for s in accessors {
                    when s.name is {
                        "MapKey" => {
                            {
                                let k = t_1.map_key()
                                if k != nil {
                                    rs.recs = rs.recs.appending(([string; 2]) { "MapKey", k.kind().string() })
                                }
                            }
                        }
                        "MapValue" => {
                            {
                                let v = t_1.map_value()
                                if v != nil {
                                    when v.kind() is {
                                        protoreflect::ENUM_KIND => {
                                            rs.append_recs("MapValue", ([string; 2]) { "MapValue", (v.enum().full_name() as string) })
                                        }
                                        protoreflect::MESSAGE_KIND | protoreflect::GROUP_KIND => {
                                            rs.append_recs("MapValue", ([string; 2]) { "MapValue", (v.message().full_name() as string) })
                                        }
                                        _ => {
                                            rs.append_recs("MapValue", ([string; 2]) { "MapValue", v.kind().string() })
                                        }
                                    }
                                }
                            }
                        }
                        "ContainingOneof" => {
                            {
                                let od = t_1.containing_oneof()
                                if od != nil {
                                    rs.append_recs("ContainingOneof", ([string; 2]) { "Oneof", (od.name() as string) })
                                }
                            }
                        }
                        "ContainingMessage" => {
                            if t_1.is_extension() {
                                rs.append_recs("ContainingMessage", ([string; 2]) { "Extendee", (t_1.containing_message().full_name() as string) })
                            }
                        }
                        "Message" => {
                            if not t_1.is_map() {
                                rs.append(rv, s)
                            }
                        }
                        _ => {
                            rs.append(rv, s)
                        }
                    }
                }
            }
            protoreflect::OneofDescriptor as t_1 => {
                let mutable ss: [string] = nil
                let fs = t_1.fields()
                {
                    let mutable i = 0
                    while i < fs.len() {
                        ss = ss.appending((fs.get(i).name() as string))
                        i += 1
                    }
                }
                if ss.length() > 0 {
                    rs.append_recs("Fields", ([string; 2]) { "Fields", "[" + join_strings(ss, false) + "]" })
                }
            }
            protoreflect::FileDescriptor as t_1 => {
                rs.append(rv, ([AttrAndName]) { AttrAndName { attr: t_1.path(), name: "Path" }, AttrAndName { attr: t_1.package(), name: "Package" }, AttrAndName { attr: t_1.imports(), name: "Imports" }, AttrAndName { attr: t_1.messages(), name: "Messages" }, AttrAndName { attr: t_1.enums(), name: "Enums" }, AttrAndName { attr: t_1.extensions(), name: "Extensions" }, AttrAndName { attr: t_1.services(), name: "Services" } }...)
            }
            protoreflect::MessageDescriptor as t_1 => {
                rs.append(rv, ([AttrAndName]) { AttrAndName { attr: t_1.is_map_entry(), name: "IsMapEntry" }, AttrAndName { attr: t_1.fields(), name: "Fields" }, AttrAndName { attr: t_1.oneofs(), name: "Oneofs" }, AttrAndName { attr: t_1.reserved_names(), name: "ReservedNames" }, AttrAndName { attr: t_1.reserved_ranges(), name: "ReservedRanges" }, AttrAndName { attr: t_1.required_numbers(), name: "RequiredNumbers" }, AttrAndName { attr: t_1.extension_ranges(), name: "ExtensionRanges" }, AttrAndName { attr: t_1.messages(), name: "Messages" }, AttrAndName { attr: t_1.enums(), name: "Enums" }, AttrAndName { attr: t_1.extensions(), name: "Extensions" } }...)
            }
            protoreflect::EnumDescriptor as t_1 => {
                rs.append(rv, ([AttrAndName]) { AttrAndName { attr: t_1.values(), name: "Values" }, AttrAndName { attr: t_1.reserved_names(), name: "ReservedNames" }, AttrAndName { attr: t_1.reserved_ranges(), name: "ReservedRanges" }, AttrAndName { attr: t_1.is_closed(), name: "IsClosed" } }...)
            }
            protoreflect::EnumValueDescriptor as t_1 => {
                rs.append(rv, AttrAndName { attr: t_1.number(), name: "Number" })
            }
            protoreflect::ServiceDescriptor as t_1 => {
                rs.append(rv, AttrAndName { attr: t_1.methods(), name: "Methods" })
            }
            protoreflect::MethodDescriptor as t_1 => {
                rs.append(rv, ([AttrAndName]) { AttrAndName { attr: t_1.input(), name: "Input" }, AttrAndName { attr: t_1.output(), name: "Output" }, AttrAndName { attr: t_1.is_streaming_client(), name: "IsStreamingClient" }, AttrAndName { attr: t_1.is_streaming_server(), name: "IsStreamingServer" } }...)
            }
        }
        {
            let (m, ok) = try_as<interface { function go_type() -> reflect::Type }>(t)
            if ok {
                rs.append(rv, AttrAndName { attr: m.go_type(), name: "GoType" })
            }
        }
    }
    return start + rs.join() + end
}

struct Records {
    recs: [[string; 2]],
    allow_multi: boolean,
    record: (string) -> unit,
}

export function (mutable rs: &Records).append_recs(field_name: string, new_recs: [string; 2]) {
    if rs.record != nil {
        rs.record(field_name)
    }
    rs.recs = rs.recs.appending(new_recs)
}

export function (rs: &Records).append(v: reflect::Value, results: [AttrAndName]...) {
    for r in results {
        rs.append_attribute(v, r.name, r.attr)
    }
}

function (mutable rs: &Records).append_attribute(val: reflect::Value, name: string, attr_val: any) {
    if rs.record != nil {
        rs.record(name)
    }
    if attr_val == nil {
        return
    }
    let mutable rv = reflect::value_of(attr_val)
    {
        let (_, ok) = try_as<protoreflect::Value>(rv.interface())
        if ok {
            rv = rv.method_by_name("interface").call(nil)[0]
            if not rv.is_nil() {
                rv = rv.elem()
            }
        }
    }
    let mutable is_zero: boolean = false
    when rv.kind() is {
        reflect::INTERFACE | reflect::SLICE => {
            is_zero = rv.is_nil()
        }
        reflect::BOOL => {
            is_zero = rv.bool() == false
        }
        reflect::INT | reflect::INT8 | reflect::INT16 | reflect::INT32 | reflect::INT64 => {
            is_zero = rv.int() == 0
        }
        reflect::UINT | reflect::UINT8 | reflect::UINT16 | reflect::UINT32 | reflect::UINT64 => {
            is_zero = rv.uint() == 0
        }
        reflect::STRING => {
            is_zero = rv.string() == ""
        }
    }
    {
        let (n, ok_1) = try_as<List>(rv.interface())
        if ok_1 {
            is_zero = n.len() == 0
        }
    }
    if is_zero {
        return
    }
    let mutable s: string = ""
    let v = rv.interface()
    when v is {
        List as v_1 => {
            s = format_list_opt(v_1, false, rs.allow_multi)
        }
        protoreflect::FieldDescriptor | protoreflect::OneofDescriptor | protoreflect::EnumValueDescriptor | protoreflect::MethodDescriptor as v_1 => {
            s = (assert_as<protoreflect::Descriptor>(v_1).name() as string)
        }
        protoreflect::Descriptor as v_1 => {
            s = (v_1.full_name() as string)
        }
        string as v_1 => {
            s = strconv::quote(v_1)
        }
        [byte] as v_1 => {
            s = fmt::sprintf("%q", v_1)
        }
        _ => {
            let v_1 = v
            s = fmt::sprint(v_1)
        }
    }
    rs.recs = rs.recs.appending(([string; 2]) { name, s })
}

export function (rs: &Records).join() -> string {
    let mutable ss: [string] = nil
    if not rs.allow_multi {
        for r in rs.recs {
            ss = ss.appending(r[0] + format_colon(0) + r[1])
        }
        return join_strings(ss, false)
    }
    let mutable max_len: integer = 0
    let flush = function(i: integer) {
        for r_1 in rs.recs[ss.length()..<i] {
            ss = ss.appending(r_1[0] + format_colon(max_len - r_1[0].length()) + r_1[1])
        }
        max_len = 0
    }
    for (i_1, r_2) in rs.recs {
        {
            let is_multi = strings::contains(r_2[1], "\n")
            if is_multi {
                flush(i_1)
                ss = ss.appending(r_2[0] + format_colon(0) + strings::join(strings::split(r_2[1], "\n"), "\n\t"))
            } else if max_len < r_2[0].length() {
                max_len = r_2[0].length()
            }
        }
    }
    flush(rs.recs.length())
    return join_strings(ss, true)
}

function format_colon(padding: integer) -> string {
    if detrand::bool_val() {
        return ":" + strings::repeat(" ", 1 + padding)
    } else {
        return ":" + strings::repeat(" ", 1 + padding)
    }
}

function join_strings(ss: [string], is_multi: boolean) -> string {
    if ss.length() == 0 {
        return ""
    }
    if is_multi {
        return "\n\t" + strings::join(ss, "\n\t") + "\n"
    }
    return strings::join(ss, ", ")
}
