// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module proto

import bytes
import compress.gzip
import fmt
import io.ioutil
import reflect
import strings
import sync
import "google.golang.org/protobuf/reflect/protodesc"
import "google.golang.org/protobuf/reflect/protoreflect"
import "google.golang.org/protobuf/reflect/protoregistry"
import "google.golang.org/protobuf/runtime/protoimpl"

// filePath is the path to the proto source file.
alias FilePath = string

// fileDescGZIP is the compressed contents of the encoded FileDescriptorProto.
alias FileDescGZIP = [byte]

let mutable file_cache: sync::Map

// RegisterFile is called from generated code to register the compressed
// FileDescriptorProto with the file path for a proto source file.
//
// Deprecated: Use protoregistry.GlobalFiles.RegisterFile instead.
export function register_file(s: FilePath, d: FileDescGZIP) {
    let (zr, mutable err) = gzip::new_reader(bytes::new_reader(d))
    if err != nil {
        panic(fmt::sprintf("proto: invalid compressed file descriptor: %v", err))
    }
    let (b, _tmp) = ioutil::read_all(zr)
    err = _tmp
    if err != nil {
        panic(fmt::sprintf("proto: invalid compressed file descriptor: %v", err))
    }
    protoimpl::DescBuilder { raw_descriptor: b }.build()
    file_cache.store(s, d)
}

// FileDescriptor returns the compressed FileDescriptorProto given the file path
// for a proto source file. It returns nil if not found.
//
// Deprecated: Use protoregistry.GlobalFiles.FindFileByPath instead.
export function file_descriptor(s: FilePath) -> FileDescGZIP {
    {
        let (v, ok) = file_cache.load(s)
        if ok {
            return assert_as<FileDescGZIP>(v)
        }
    }
    let mutable b: [byte] = nil
    {
        let (fd, _) = protoregistry::global_files.find_file_by_path(s)
        if fd != nil {
            (b, _) = marshal(protodesc::to_file_descriptor_proto(fd))
        }
    }
    if b.length() > 0 {
        let (v_1, _) = file_cache.load_or_store(s, protoimpl::x.compress_gzip(b))
        return assert_as<FileDescGZIP>(v_1)
    }
    return nil
}

// enumName is the name of an enum. For historical reasons, the enum name is
// neither the full Go name nor the full protobuf name of the enum.
// The name is the dot-separated combination of just the proto package that the
// enum is declared within followed by the Go type name of the generated enum.
alias EnumName = string

// enumsByName maps enum values by name to their numeric counterpart.
alias EnumsByName = {string: int32}

// enumsByNumber maps enum values by number to their name counterpart.
alias EnumsByNumber = {int32: string}

let mutable enum_cache: sync::Map

let mutable num_files_cache: sync::Map

// RegisterEnum is called from the generated code to register the mapping of
// enum value names to enum numbers for the enum identified by s.
//
// Deprecated: Use protoregistry.GlobalTypes.RegisterEnum instead.
export function register_enum(s: EnumName, _: EnumsByNumber, m: EnumsByName) {
    {
        let (_, ok) = enum_cache.load(s)
        if ok {
            panic("proto: duplicate enum registered: " + s)
        }
    }
    enum_cache.store(s, m)
}

// EnumValueMap returns the mapping from enum value names to enum numbers for
// the enum of the given name. It returns nil if not found.
//
// Deprecated: Use protoregistry.GlobalTypes.FindEnumByName instead.
export function enum_value_map(s: EnumName) -> EnumsByName {
    {
        let (v, ok) = enum_cache.load(s)
        if ok {
            return assert_as<EnumsByName>(v)
        }
    }
    let mutable proto_pkg: protoreflect::FullName = ""
    {
        let mutable i = strings::last_index_byte(s, '.')
        if i >= 0 {
            proto_pkg = (s[..<i] as protoreflect::FullName)
        }
    }
    let (v_1, _) = num_files_cache.load(proto_pkg)
    let (mutable num_files, _) = try_as<integer>(v_1)
    if protoregistry::global_files.num_files_by_package(proto_pkg) == num_files {
        return nil
    }
    num_files = 0
    protoregistry::global_files.range_files_by_package(proto_pkg, function(fd: protoreflect::FileDescriptor) -> boolean {
        walk_enums(fd, function(ed: protoreflect::EnumDescriptor) {
            let name = protoimpl::x.legacy_enum_name(ed)
            {
                let (_, ok_1) = enum_cache.load(name)
                if not ok_1 {
                    let mutable m = EnumsByName::new()
                    let evs = ed.values()
                    {
                        let mutable i_1 = evs.len() - 1
                        while i_1 >= 0 {
                            let ev = evs.get(i_1)
                            m[(ev.name() as string)] = (ev.number() as int32)
                            i_1 -= 1
                        }
                    }
                    enum_cache.load_or_store(name, m)
                }
            }
        })
        num_files += 1
        return true
    })
    num_files_cache.store(proto_pkg, num_files)
    {
        let (v_2, ok_2) = enum_cache.load(s)
        if ok_2 {
            return assert_as<EnumsByName>(v_2)
        }
    }
    return nil
}

// walkEnums recursively walks all enums declared in d.
function walk_enums(d: interface { function enums() -> protoreflect::EnumDescriptors; function messages() -> protoreflect::MessageDescriptors }, f: (protoreflect::EnumDescriptor) -> unit) {
    let eds = d.enums()
    {
        let mutable i = eds.len() - 1
        while i >= 0 {
            f(eds.get(i))
            i -= 1
        }
    }
    let mds = d.messages()
    {
        let mutable i_1 = mds.len() - 1
        while i_1 >= 0 {
            walk_enums(mds.get(i_1), f)
            i_1 -= 1
        }
    }
}

// messageName is the full name of protobuf message.
alias MessageName = string

let mutable message_type_cache: sync::Map

// RegisterType is called from generated code to register the message Go type
// for a message of the given name.
//
// Deprecated: Use protoregistry.GlobalTypes.RegisterMessage instead.
export function register_type(m: Message, s: MessageName) {
    let mt = protoimpl::x.legacy_message_type_of(m, (s as protoreflect::FullName))
    {
        let err = protoregistry::global_types.register_message(mt)
        if err != nil {
            panic(err)
        }
    }
    message_type_cache.store(s, reflect::type_of(m))
}

// RegisterMapType is called from generated code to register the Go map type
// for a protobuf message representing a map entry.
//
// Deprecated: Do not use.
export function register_map_type(m: any, s: MessageName) {
    let t = reflect::type_of(m)
    if t.kind() != reflect::MAP {
        panic(fmt::sprintf("invalid map kind: %v", t))
    }
    {
        let (_, ok) = message_type_cache.load(s)
        if ok {
            panic(fmt::errorf("proto: duplicate proto message registered: %s", s))
        }
    }
    message_type_cache.store(s, t)
}

// MessageType returns the message type for a named message.
// It returns nil if not found.
//
// Deprecated: Use protoregistry.GlobalTypes.FindMessageByName instead.
export function message_type(s: MessageName) -> reflect::Type {
    {
        let (v, ok) = message_type_cache.load(s)
        if ok {
            return assert_as<reflect::Type>(v)
        }
    }
    let mutable t: reflect::Type = nil
    {
        let (mt, _) = protoregistry::global_types.find_message_by_name((s as protoreflect::FullName))
        if mt != nil {
            t = message_go_type(mt)
        }
    }
    if t == nil {
        let (d, _) = protoregistry::global_files.find_descriptor_by_name((s as protoreflect::FullName))
        {
            let (md, _) = try_as<protoreflect::MessageDescriptor>(d)
            if (md != nil) and md.is_map_entry() {
                let kt = go_type_for_field(md.fields().by_number(1))
                let vt = go_type_for_field(md.fields().by_number(2))
                t = reflect::map_of(kt, vt)
            }
        }
    }
    if t != nil {
        let (v_1, _) = message_type_cache.load_or_store(s, t)
        return assert_as<reflect::Type>(v_1)
    }
    return nil
}

function go_type_for_field(fd: protoreflect::FieldDescriptor) -> reflect::Type {
    {
        let k = fd.kind()
        when k is {
            protoreflect::ENUM_KIND => {
                {
                    let (et, _) = protoregistry::global_types.find_enum_by_name(fd.enum().full_name())
                    if et != nil {
                        return enum_go_type(et)
                    }
                }
                return reflect::type_of((0 as protoreflect::EnumNumber))
            }
            protoreflect::MESSAGE_KIND | protoreflect::GROUP_KIND => {
                {
                    let (mt, _) = protoregistry::global_types.find_message_by_name(fd.message().full_name())
                    if mt != nil {
                        return message_go_type(mt)
                    }
                }
                return reflect::type_of((nil as (&protoreflect::Message))).elem()
            }
            _ => {
                return reflect::type_of(fd.default().interface())
            }
        }
    }
}

function enum_go_type(et: protoreflect::EnumType) -> reflect::Type {
    return reflect::type_of(et.new(0))
}

function message_go_type(mt: protoreflect::MessageType) -> reflect::Type {
    return reflect::type_of(message_v1(mt.zero().interface()))
}

// MessageName returns the full protobuf name for the given message type.
//
// Deprecated: Use protoreflect.MessageDescriptor.FullName instead.
export function message_name(m: Message) -> MessageName {
    if m == nil {
        return ""
    }
    {
        let (m_1, ok) = try_as<interface { function xxx_message_name() -> MessageName }>(m)
        if ok {
            return m_1.xxx_message_name()
        }
    }
    return (protoimpl::x.message_descriptor_of(m).full_name() as MessageName)
}

// RegisterExtension is called from the generated code to register
// the extension descriptor.
//
// Deprecated: Use protoregistry.GlobalTypes.RegisterExtension instead.
export function register_extension(d: &ExtensionDesc) {
    {
        let err = protoregistry::global_types.register_extension(d)
        if err != nil {
            panic(err)
        }
    }
}

alias ExtensionsByNumber = {int32: &ExtensionDesc}

let mutable extension_cache: sync::Map

// RegisteredExtensions returns a map of the registered extensions for the
// provided protobuf message, indexed by the extension field number.
//
// Deprecated: Use protoregistry.GlobalTypes.RangeExtensionsByMessage instead.
export function registered_extensions(m: Message) -> ExtensionsByNumber {
    let s = message_name(m)
    let (v, _) = extension_cache.load(s)
    let (mutable xs, _) = try_as<ExtensionsByNumber>(v)
    if protoregistry::global_types.num_extensions_by_message((s as protoreflect::FullName)) == xs.length() {
        return xs
    }
    xs = ExtensionsByNumber::new()
    protoregistry::global_types.range_extensions_by_message((s as protoreflect::FullName), function(xt: protoreflect::ExtensionType) -> boolean {
        {
            let (xd, ok) = try_as<&ExtensionDesc>(xt)
            if ok {
                xs[(xt.type_descriptor().number() as int32)] = xd
            } else {
            }
        }
        return true
    })
    extension_cache.store(s, xs)
    return xs
}
