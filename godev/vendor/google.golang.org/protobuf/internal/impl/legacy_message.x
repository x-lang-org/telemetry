// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module impl

import fmt
import reflect
import strings
import sync
import "google.golang.org/protobuf/internal/descopts"
import "google.golang.org/protobuf/internal/encoding/tag" as ptag
import "google.golang.org/protobuf/internal/errors"
import "google.golang.org/protobuf/internal/filedesc"
import "google.golang.org/protobuf/internal/strs"
import "google.golang.org/protobuf/reflect/protoreflect"
import "google.golang.org/protobuf/runtime/protoiface"

// legacyWrapMessage wraps v as a protoreflect.Message,
// where v must be a *struct kind and not implement the v2 API already.
function legacy_wrap_message(v: reflect::Value) -> protoreflect::Message {
    let t = v.type()
    if (t.kind() != reflect::PTR) or (t.elem().kind() != reflect::STRUCT) {
        return AberrantMessage { v: v }
    }
    let mt = legacy_load_message_info(t, "")
    return mt.message_of(v.interface())
}

// legacyLoadMessageType dynamically loads a protoreflect.Type for t,
// where t must be not implement the v2 API already.
// The provided name is used if it cannot be determined from the message.
function legacy_load_message_type(t: reflect::Type, name: protoreflect::FullName) -> protoreflect::MessageType {
    if (t.kind() != reflect::PTR) or (t.elem().kind() != reflect::STRUCT) {
        return AberrantMessageType { t: t }
    }
    return legacy_load_message_info(t, name)
}

let mutable legacy_message_type_cache: sync::Map

// legacyLoadMessageInfo dynamically loads a *MessageInfo for t,
// where t must be a *struct kind and not implement the v2 API already.
// The provided name is used if it cannot be determined from the message.
function legacy_load_message_info(t: reflect::Type, name: protoreflect::FullName) -> &MessageInfo {
    {
        let (mt, ok) = legacy_message_type_cache.load(t)
        if ok {
            return assert_as<&MessageInfo>(mt)
        }
    }
    let mutable mi = &MessageInfo { desc: legacy_load_message_desc_1(t, name), go_reflect_type: t }
    let mutable has_marshal: boolean = false
    let mutable has_unmarshal: boolean = false
    let v = reflect::zero(t).interface()
    {
        (_, has_marshal) = assert_as<LegacyMarshaler>(v)
        if has_marshal {
            mi.methods.marshal = legacy_marshal
            mi.methods.flags |= protoiface::SUPPORT_MARSHAL_DETERMINISTIC
        }
    }
    {
        (_, has_unmarshal) = assert_as<LegacyUnmarshaler>(v)
        if has_unmarshal {
            mi.methods.unmarshal = legacy_unmarshal
        }
    }
    {
        let (_, has_merge) = try_as<LegacyMerger>(v)
        if has_merge or (has_marshal and has_unmarshal) {
            mi.methods.merge = legacy_merge
        }
    }
    {
        let (mutable mi_1, ok_1) = legacy_message_type_cache.load_or_store(t, mi)
        if ok_1 {
            return assert_as<&MessageInfo>(mi_1)
        }
    }
    return mi
}

let mutable legacy_message_desc_cache: sync::Map

// LegacyLoadMessageDesc returns an MessageDescriptor derived from the Go type,
// which should be a *struct kind and must not implement the v2 API already.
//
// This is exported for testing purposes.
export function legacy_load_message_desc(t: reflect::Type) -> protoreflect::MessageDescriptor {
    return legacy_load_message_desc_1(t, "")
}

function legacy_load_message_desc_1(t: reflect::Type, name: protoreflect::FullName) -> protoreflect::MessageDescriptor {
    {
        let (mi, ok) = legacy_message_desc_cache.load(t)
        if ok {
            return assert_as<protoreflect::MessageDescriptor>(mi)
        }
    }
    let mv = reflect::zero(t).interface()
    {
        let (_, ok_1) = try_as<protoreflect::ProtoMessage>(mv)
        if ok_1 {
            panic(fmt::sprintf("%v already implements proto.Message", t))
        }
    }
    let (md_v1, ok_2) = try_as<MessageV1>(mv)
    if not ok_2 {
        return aberrant_load_message_desc(t, name)
    }
    let (b, idxs) = function() -> ([byte], [integer]) {
        defer function() {
            recover()
        }()
        return md_v1.descriptor()
    }()
    if b == nil {
        return aberrant_load_message_desc(t, name)
    }
    if t.elem().kind() == reflect::STRUCT {
        {
            let nfield = t.elem().num_field()
            if nfield > 0 {
                let mutable has_proto_field = false
                {
                    let mutable i = 0
                    while i < nfield {
                        let f = t.elem().field(i)
                        if (f.tag.get("protobuf") != "") or (f.tag.get("protobuf_oneof") != "") or strings::has_prefix(f.name, "XXX_") {
                            has_proto_field = true
                            break
                        }
                        i += 1
                    }
                }
                if not has_proto_field {
                    return aberrant_load_message_desc(t, name)
                }
            }
        }
    }
    let mutable md = legacy_load_file_desc(b).messages().get(idxs[0])
    for i_1 in idxs[1..] {
        md = md.messages().get(i_1)
    }
    if (name != "") and (md.full_name() != name) {
        panic(fmt::sprintf("mismatching message name: got %v, want %v", md.full_name(), name))
    }
    {
        let (mutable md_1, ok_3) = legacy_message_desc_cache.load_or_store(t, md)
        if ok_3 {
            return assert_as<protoreflect::MessageDescriptor>(md_1)
        }
    }
    return md
}

let mutable aberrant_message_desc_lock: sync::Mutex
let mutable aberrant_message_desc_cache: {reflect::Type: protoreflect::MessageDescriptor}

// aberrantLoadMessageDesc returns an MessageDescriptor derived from the Go type,
// which must not implement protoreflect.ProtoMessage or messageV1.
//
// This is a best-effort derivation of the message descriptor using the protobuf
// tags on the struct fields.
function aberrant_load_message_desc(t: reflect::Type, name: protoreflect::FullName) -> protoreflect::MessageDescriptor {
    aberrant_message_desc_lock.lock()
    defer aberrant_message_desc_lock.unlock()
    if aberrant_message_desc_cache == nil {
        aberrant_message_desc_cache = ({reflect::Type: protoreflect::MessageDescriptor})::new()
    }
    return aberrant_load_message_desc_reentrant(t, name)
}

function aberrant_load_message_desc_reentrant(t: reflect::Type, name: protoreflect::FullName) -> protoreflect::MessageDescriptor {
    {
        let (mutable md, ok) = aberrant_message_desc_cache[t]
        if ok {
            return md
        }
    }
    let mutable md_1 = &filedesc::Message { l2: &filedesc::MessageL2 {} }
    md_1.l0.full_name = aberrant_derive_message_name(t, name)
    md_1.l0.parent_file = filedesc::surrogate_proto2
    aberrant_message_desc_cache[t] = md_1
    if (t.kind() != reflect::PTR) or (t.elem().kind() != reflect::STRUCT) {
        return md_1
    }
    {
        let mutable i = 0
        while i < t.elem().num_field() {
            let f = t.elem().field(i)
            {
                let tag = f.tag.get("protobuf")
                if tag != "" {
                    when f.type.kind() is {
                        reflect::BOOL | reflect::INT32 | reflect::INT64 | reflect::UINT32 | reflect::UINT64 | reflect::FLOAT32 | reflect::FLOAT64 | reflect::STRING => {
                            md_1.l0.parent_file = filedesc::surrogate_proto3
                        }
                    }
                    for s in strings::split(tag, ",") {
                        if s == "proto3" {
                            md_1.l0.parent_file = filedesc::surrogate_proto3
                        }
                    }
                }
            }
            i += 1
        }
    }
    md_1.l1.edition_features = md_1.l0.parent_file.l1.edition_features
    let mutable oneof_wrappers: [reflect::Type] = nil
    let mutable methods = ([reflect::Method])::with_capacity(2)
    {
        let (m, ok_1) = t.method_by_name("xxx_oneof_funcs")
        if ok_1 {
            methods = methods.appending(m)
        }
    }
    {
        let (m_1, ok_2) = t.method_by_name("xxx_oneof_wrappers")
        if ok_2 {
            methods = methods.appending(m_1)
        }
    }
    for fn in methods {
        for v in fn.func.call(([reflect::Value]) { reflect::zero(fn.type.in(0)) }) {
            {
                let (vs, ok_3) = try_as<[any]>(v.interface())
                if ok_3 {
                    for v_1 in vs {
                        oneof_wrappers = oneof_wrappers.appending(reflect::type_of(v_1))
                    }
                }
            }
        }
    }
    {
        let (fn_1, ok_4) = t.method_by_name("extension_range_array")
        if ok_4 {
            let vs_1 = fn_1.func.call(([reflect::Value]) { reflect::zero(fn_1.type.in(0)) })[0]
            {
                let mutable i_1 = 0
                while i_1 < vs_1.len() {
                    let v_2 = vs_1.index(i_1)
                    md_1.l2.extension_ranges.list = md_1.l2.extension_ranges.list.appending(([protoreflect::FieldNumber; 2]) { (v_2.field_by_name("start").int() as protoreflect::FieldNumber), ((v_2.field_by_name("end").int() + 1) as protoreflect::FieldNumber) })
                    md_1.l2.extension_range_options = md_1.l2.extension_range_options.appending(nil)
                    i_1 += 1
                }
            }
        }
    }
    {
        let mutable i_2 = 0
        while i_2 < t.elem().num_field() {
            let f_1 = t.elem().field(i_2)
            {
                let tag_1 = f_1.tag.get("protobuf")
                if tag_1 != "" {
                    let tag_key = f_1.tag.get("protobuf_key")
                    let tag_val = f_1.tag.get("protobuf_val")
                    aberrant_append_field(md_1, f_1.type, tag_1, tag_key, tag_val)
                }
            }
            {
                let tag_2 = f_1.tag.get("protobuf_oneof")
                if tag_2 != "" {
                    let n = md_1.l2.oneofs.list.length()
                    md_1.l2.oneofs.list = md_1.l2.oneofs.list.appending(filedesc::Oneof {})
                    let mutable od = &md_1.l2.oneofs.list[n]
                    od.l0.full_name = md_1.full_name().append((tag_2 as protoreflect::Name))
                    od.l0.parent_file = md_1.l0.parent_file
                    od.l1.edition_features = md_1.l1.edition_features
                    od.l0.parent = md_1
                    od.l0.index = n
                    for t_1 in oneof_wrappers {
                        if t_1.implements(f_1.type) {
                            let f_2 = t_1.elem().field(0)
                            {
                                let tag_3 = f_2.tag.get("protobuf")
                                if tag_3 != "" {
                                    aberrant_append_field(md_1, f_2.type, tag_3, "", "")
                                    let mutable fd = &md_1.l2.fields.list[md_1.l2.fields.list.length() - 1]
                                    fd.l1.containing_oneof = od
                                    fd.l1.edition_features = od.l1.edition_features
                                    od.l1.fields.list = od.l1.fields.list.appending(fd)
                                }
                            }
                        }
                    }
                }
            }
            i_2 += 1
        }
    }
    return md_1
}

function aberrant_derive_message_name(mutable t: reflect::Type, mutable name: protoreflect::FullName) -> protoreflect::FullName {
    if name.is_valid() {
        return name
    }
    function() {
        defer function() {
            recover()
        }()
        {
            let (m, ok) = try_as<interface { function xxx_message_name() -> string }>(reflect::zero(t).interface())
            if ok {
                name = (m.xxx_message_name() as protoreflect::FullName)
            }
        }
    }()
    if name.is_valid() {
        return name
    }
    if t.kind() == reflect::PTR {
        t = t.elem()
    }
    return aberrant_derive_full_name(t)
}

function aberrant_append_field(mutable md: &filedesc::Message, go_type: reflect::Type, tag: string, tag_key: string, tag_val: string) {
    let mutable t = go_type
    let is_optional = (t.kind() == reflect::PTR) and (t.elem().kind() != reflect::STRUCT)
    let is_repeated = (t.kind() == reflect::SLICE) and (t.elem().kind() != reflect::UINT8)
    if is_optional or is_repeated {
        t = t.elem()
    }
    let mutable fd = assert_as<&filedesc::Field>(ptag::unmarshal(tag, t, PlaceholderEnumValues {}))
    let n = md.l2.fields.list.length()
    md.l2.fields.list = md.l2.fields.list.appending(*fd)
    fd = &md.l2.fields.list[n]
    fd.l0.full_name = md.full_name().append(fd.name())
    fd.l0.parent_file = md.l0.parent_file
    fd.l0.parent = md
    fd.l0.index = n
    if fd.l1.edition_features.is_packed {
        fd.l1.options = function() -> protoreflect::ProtoMessage {
            let opts = descopts::field.proto_reflect().new()
            if fd.l1.edition_features.is_packed {
                opts.set(opts.descriptor().fields().by_name("packed"), protoreflect::value_of_bool(fd.l1.edition_features.is_packed))
            }
            return opts.interface()
        }
    }
    if (fd.enum() == nil) and (fd.kind() == protoreflect::ENUM_KIND) {
        when reflect::zero(t).interface() is {
            protoreflect::Enum as v => {
                fd.l1.enum = v.descriptor()
            }
            _ => {
                fd.l1.enum = legacy_load_enum_desc(t)
            }
        }
    }
    if (fd.message() == nil) and ((fd.kind() == protoreflect::MESSAGE_KIND) or (fd.kind() == protoreflect::GROUP_KIND)) {
        when reflect::zero(t).interface() is {
            protoreflect::ProtoMessage as v_1 => {
                fd.l1.message = v_1.proto_reflect().descriptor()
            }
            MessageV1 => {
                fd.l1.message = legacy_load_message_desc(t)
            }
            _ => {
                if t.kind() == reflect::MAP {
                    let n_1 = md.l1.messages.list.length()
                    md.l1.messages.list = md.l1.messages.list.appending(filedesc::Message { l2: &filedesc::MessageL2 {} })
                    let mutable md2 = &md.l1.messages.list[n_1]
                    md2.l0.full_name = md.full_name().append((strs::map_entry_name((fd.name() as string)) as protoreflect::Name))
                    md2.l0.parent_file = md.l0.parent_file
                    md2.l0.parent = md
                    md2.l0.index = n_1
                    md2.l1.edition_features = md.l1.edition_features
                    md2.l1.is_map_entry = true
                    md2.l2.options = function() -> protoreflect::ProtoMessage {
                        let opts_1 = descopts::message.proto_reflect().new()
                        opts_1.set(opts_1.descriptor().fields().by_name("map_entry"), protoreflect::value_of_bool(true))
                        return opts_1.interface()
                    }
                    aberrant_append_field(md2, t.key(), tag_key, "", "")
                    aberrant_append_field(md2, t.elem(), tag_val, "", "")
                    fd.l1.message = md2
                    break
                }
                fd.l1.message = aberrant_load_message_desc_reentrant(t, "")
            }
        }
    }
}

struct PlaceholderEnumValues {
    export protoreflect::EnumValueDescriptors,
}

export function (self_recv: PlaceholderEnumValues).by_number(n: protoreflect::EnumNumber) -> protoreflect::EnumValueDescriptor {
    return ((fmt::sprintf("UNKNOWN_%d", n) as protoreflect::FullName) as filedesc::PlaceholderEnumValue)
}

// legacyMarshaler is the proto.Marshaler interface superseded by protoiface.Methoder.
interface LegacyMarshaler {
    function marshal() -> ([byte], Error)
}

// legacyUnmarshaler is the proto.Unmarshaler interface superseded by protoiface.Methoder.
interface LegacyUnmarshaler {
    function unmarshal([byte]) -> Error
}

// legacyMerger is the proto.Merger interface superseded by protoiface.Methoder.
interface LegacyMerger {
    function merge(protoiface::MessageV1)
}

let aberrant_proto_methods = &protoiface::Methods { marshal: legacy_marshal, unmarshal: legacy_unmarshal, merge: legacy_merge, flags: protoiface::SUPPORT_MARSHAL_DETERMINISTIC }

function legacy_marshal(in: protoiface::MarshalInput) -> (protoiface::MarshalOutput, Error) {
    let v = assert_as<Unwrapper>(in.message).proto_unwrap()
    let (marshaler, ok) = try_as<LegacyMarshaler>(v)
    if not ok {
        return (protoiface::MarshalOutput {}, errors::new("%T does not implement Marshal", v))
    }
    let (mutable out, err) = marshaler.marshal()
    if in.buf != nil {
        out = in.buf.extend(out)
    }
    return (protoiface::MarshalOutput { buf: out }, err)
}

function legacy_unmarshal(in: protoiface::UnmarshalInput) -> (protoiface::UnmarshalOutput, Error) {
    let v = assert_as<Unwrapper>(in.message).proto_unwrap()
    let (unmarshaler, ok) = try_as<LegacyUnmarshaler>(v)
    if not ok {
        return (protoiface::UnmarshalOutput {}, errors::new("%T does not implement Unmarshal", v))
    }
    return (protoiface::UnmarshalOutput {}, unmarshaler.unmarshal(in.buf))
}

function legacy_merge(in: protoiface::MergeInput) -> protoiface::MergeOutput {
    let mutable dstv = assert_as<Unwrapper>(in.destination).proto_unwrap()
    let (merger, mutable ok) = try_as<LegacyMerger>(dstv)
    if ok {
        merger.merge(Export {}.proto_message_v1_of(in.source))
        return protoiface::MergeOutput { flags: protoiface::MERGE_COMPLETE }
    }
    let srcv = assert_as<Unwrapper>(in.source).proto_unwrap()
    let (marshaler, _tmp) = try_as<LegacyMarshaler>(srcv)
    ok = _tmp
    if not ok {
        return protoiface::MergeOutput {}
    }
    dstv = assert_as<Unwrapper>(in.destination).proto_unwrap()
    let (unmarshaler, _tmp_1) = try_as<LegacyUnmarshaler>(dstv)
    ok = _tmp_1
    if not ok {
        return protoiface::MergeOutput {}
    }
    if not in.source.is_valid() {
        return protoiface::MergeOutput { flags: protoiface::MERGE_COMPLETE }
    }
    let (b, mutable err) = marshaler.marshal()
    if err != nil {
        return protoiface::MergeOutput {}
    }
    err = unmarshaler.unmarshal(b)
    if err != nil {
        return protoiface::MergeOutput {}
    }
    return protoiface::MergeOutput { flags: protoiface::MERGE_COMPLETE }
}

// aberrantMessageType implements MessageType for all types other than pointer-to-struct.
struct AberrantMessageType {
    t: reflect::Type,
}

export function (mt: AberrantMessageType).new() -> protoreflect::Message {
    if mt.t.kind() == reflect::PTR {
        return AberrantMessage { v: reflect::new(mt.t.elem()) }
    }
    return AberrantMessage { v: reflect::zero(mt.t) }
}

export function (mt: AberrantMessageType).zero() -> protoreflect::Message {
    return AberrantMessage { v: reflect::zero(mt.t) }
}

export function (mt: AberrantMessageType).go_type() -> reflect::Type {
    return mt.t
}

export function (mt: AberrantMessageType).descriptor() -> protoreflect::MessageDescriptor {
    return legacy_load_message_desc(mt.t)
}

// aberrantMessage implements Message for all types other than pointer-to-struct.
//
// When the underlying type implements legacyMarshaler or legacyUnmarshaler,
// the aberrant Message can be marshaled or unmarshaled. Otherwise, there is
// not much that can be done with values of this type.
struct AberrantMessage {
    v: reflect::Value,
}

// Reset implements the v1 proto.Message.Reset method.
export function (m: AberrantMessage).reset() {
    {
        let (mr, ok) = try_as<interface { function reset() }>(m.v.interface())
        if ok {
            mr.reset()
            return
        }
    }
    if (m.v.kind() == reflect::PTR) and not m.v.is_nil() {
        m.v.elem().set(reflect::zero(m.v.type().elem()))
    }
}

export function (m: AberrantMessage).proto_reflect() -> protoreflect::Message {
    return m
}

export function (m: AberrantMessage).descriptor() -> protoreflect::MessageDescriptor {
    return legacy_load_message_desc(m.v.type())
}

export function (m: AberrantMessage).type() -> protoreflect::MessageType {
    return AberrantMessageType { t: m.v.type() }
}

export function (m: AberrantMessage).new() -> protoreflect::Message {
    if m.v.type().kind() == reflect::PTR {
        return AberrantMessage { v: reflect::new(m.v.type().elem()) }
    }
    return AberrantMessage { v: reflect::zero(m.v.type()) }
}

export function (m: AberrantMessage).interface() -> protoreflect::ProtoMessage {
    return m
}

export function (m: AberrantMessage).range(f: (protoreflect::FieldDescriptor, protoreflect::Value) -> boolean) {
    return
}

export function (m: AberrantMessage).has(_: protoreflect::FieldDescriptor) -> boolean {
    return false
}

export function (m: AberrantMessage).clear(_: protoreflect::FieldDescriptor) {
    panic("invalid Message.Clear on " + (m.descriptor().full_name() as string))
}

export function (m: AberrantMessage).get(fd: protoreflect::FieldDescriptor) -> protoreflect::Value {
    if fd.default().is_valid() {
        return fd.default()
    }
    panic("invalid Message.Get on " + (m.descriptor().full_name() as string))
}

export function (m: AberrantMessage).set(_: protoreflect::FieldDescriptor, _: protoreflect::Value) {
    panic("invalid Message.Set on " + (m.descriptor().full_name() as string))
}

export function (m: AberrantMessage).mutable(_: protoreflect::FieldDescriptor) -> protoreflect::Value {
    panic("invalid Message.Mutable on " + (m.descriptor().full_name() as string))
}

export function (m: AberrantMessage).new_field(_: protoreflect::FieldDescriptor) -> protoreflect::Value {
    panic("invalid Message.NewField on " + (m.descriptor().full_name() as string))
}

export function (m: AberrantMessage).which_oneof(_: protoreflect::OneofDescriptor) -> protoreflect::FieldDescriptor {
    panic("invalid Message.WhichOneof descriptor on " + (m.descriptor().full_name() as string))
}

export function (m: AberrantMessage).get_unknown() -> protoreflect::RawFields {
    return nil
}

export function (m: AberrantMessage).set_unknown(_: protoreflect::RawFields) {
}

export function (m: AberrantMessage).is_valid() -> boolean {
    if m.v.kind() == reflect::PTR {
        return not m.v.is_nil()
    }
    return false
}

export function (m: AberrantMessage).proto_methods() -> &protoiface::Methods {
    return aberrant_proto_methods
}

function (m: AberrantMessage).proto_unwrap() -> any {
    return m.v.interface()
}
