// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Package filetype provides functionality for wrapping descriptors
// with Go type information.

module filetype

import reflect
import "google.golang.org/protobuf/internal/descopts"
import "google.golang.org/protobuf/internal/filedesc"
import "google.golang.org/protobuf/internal/impl" as pimpl
import "google.golang.org/protobuf/reflect/protoreflect"
import "google.golang.org/protobuf/reflect/protoregistry"

// Builder constructs type descriptors from a raw file descriptor
// and associated Go types for each enum and message declaration.
//
// # Flattened Ordering
//
// The protobuf type system represents declarations as a tree. Certain nodes in
// the tree require us to either associate it with a concrete Go type or to
// resolve a dependency, which is information that must be provided separately
// since it cannot be derived from the file descriptor alone.
//
// However, representing a tree as Go literals is difficult to simply do in a
// space and time efficient way. Thus, we store them as a flattened list of
// objects where the serialization order from the tree-based form is important.
//
// The "flattened ordering" is defined as a tree traversal of all enum, message,
// extension, and service declarations using the following algorithm:
//
//	def VisitFileDecls(fd):
//		for e in fd.Enums:      yield e
//		for m in fd.Messages:   yield m
//		for x in fd.Extensions: yield x
//		for s in fd.Services:   yield s
//		for m in fd.Messages:   yield from VisitMessageDecls(m)
//
//	def VisitMessageDecls(md):
//		for e in md.Enums:      yield e
//		for m in md.Messages:   yield m
//		for x in md.Extensions: yield x
//		for m in md.Messages:   yield from VisitMessageDecls(m)
//
// The traversal starts at the root file descriptor and yields each direct
// declaration within each node before traversing into sub-declarations
// that children themselves may have.
export struct Builder {
    export file: filedesc::Builder `json:"File" xml:"File,xdefault"`,
    export go_types: [any] `json:"GoTypes" xml:"GoTypes,xdefault"`,
    export dependency_indexes: [int32] `json:"DependencyIndexes" xml:"DependencyIndexes,xdefault"`,
    export enum_infos: [pimpl::EnumInfo] `json:"EnumInfos" xml:"EnumInfos,xdefault"`,
    export message_infos: [pimpl::MessageInfo] `json:"MessageInfos" xml:"MessageInfos,xdefault"`,
    export extension_infos: [pimpl::ExtensionInfo] `json:"ExtensionInfos" xml:"ExtensionInfos,xdefault"`,
    export type_registry: interface { function register_message(protoreflect::MessageType) -> Error; function register_enum(protoreflect::EnumType) -> Error; function register_extension(protoreflect::ExtensionType) -> Error } `json:"TypeRegistry" xml:"TypeRegistry,xdefault"`,
}

// Out is the output of the builder.
export struct Out {
    export file: protoreflect::FileDescriptor `json:"File" xml:"File,xdefault"`,
}

export function (mutable tb: Builder).build() -> Out {
    let mutable out: Out = Out {}
    _ = out
    if tb.file.file_registry == nil {
        tb.file.file_registry = protoregistry::global_files
    }
    tb.file.file_registry = &ResolverByIndex { go_types: tb.go_types, dep_idxs: tb.dependency_indexes, FileRegistry: tb.file.file_registry }
    if tb.type_registry == nil {
        tb.type_registry = protoregistry::global_types
    }
    let fb_out = tb.file.build()
    out.file = fb_out.file
    let enum_go_types = tb.go_types[..<fb_out.enums.length()]
    if tb.enum_infos.length() != fb_out.enums.length() {
        panic("mismatching enum lengths")
    }
    if fb_out.enums.length() > 0 {
        for i in 0..<fb_out.enums.length() {
            tb.enum_infos[i] = pimpl::EnumInfo { go_reflect_type: reflect::type_of(enum_go_types[i]), desc: &fb_out.enums[i] }
            {
                let err = tb.type_registry.register_enum(&tb.enum_infos[i])
                if err != nil {
                    panic(err)
                }
            }
        }
    }
    let message_go_types = tb.go_types[fb_out.enums.length()..][..<fb_out.messages.length()]
    if tb.message_infos.length() != fb_out.messages.length() {
        panic("mismatching message lengths")
    }
    if fb_out.messages.length() > 0 {
        for i_1 in 0..<fb_out.messages.length() {
            if message_go_types[i_1] == nil {
                continue
            }
            tb.message_infos[i_1].go_reflect_type = reflect::type_of(message_go_types[i_1])
            tb.message_infos[i_1].desc = &fb_out.messages[i_1]
            {
                let err_1 = tb.type_registry.register_message(&tb.message_infos[i_1])
                if err_1 != nil {
                    panic(err_1)
                }
            }
        }
        if (out.file.path() == "google/protobuf/descriptor.proto") and (out.file.package() == "google.protobuf") {
            for i_2 in 0..<fb_out.messages.length() {
                when fb_out.messages[i_2].name() is {
                    "FileOptions" => {
                        descopts::file = assert_as<protoreflect::ProtoMessage>(message_go_types[i_2])
                    }
                    "EnumOptions" => {
                        descopts::enum = assert_as<protoreflect::ProtoMessage>(message_go_types[i_2])
                    }
                    "EnumValueOptions" => {
                        descopts::enum_value = assert_as<protoreflect::ProtoMessage>(message_go_types[i_2])
                    }
                    "MessageOptions" => {
                        descopts::message = assert_as<protoreflect::ProtoMessage>(message_go_types[i_2])
                    }
                    "FieldOptions" => {
                        descopts::field = assert_as<protoreflect::ProtoMessage>(message_go_types[i_2])
                    }
                    "OneofOptions" => {
                        descopts::oneof = assert_as<protoreflect::ProtoMessage>(message_go_types[i_2])
                    }
                    "ExtensionRangeOptions" => {
                        descopts::extension_range = assert_as<protoreflect::ProtoMessage>(message_go_types[i_2])
                    }
                    "ServiceOptions" => {
                        descopts::service = assert_as<protoreflect::ProtoMessage>(message_go_types[i_2])
                    }
                    "MethodOptions" => {
                        descopts::method = assert_as<protoreflect::ProtoMessage>(message_go_types[i_2])
                    }
                }
            }
        }
    }
    if tb.extension_infos.length() != fb_out.extensions.length() {
        panic("mismatching extension lengths")
    }
    let mutable dep_idx: int32 = 0
    for i_3 in 0..<fb_out.extensions.length() {
        const LIST_EXT_DEPS = 2
        let mutable go_type: reflect::Type = nil
        when fb_out.extensions[i_3].l1.kind is {
            protoreflect::ENUM_KIND => {
                let j = DepIdxs.get(tb.dependency_indexes, LIST_EXT_DEPS, dep_idx)
                go_type = reflect::type_of(tb.go_types[j])
                dep_idx += 1
            }
            protoreflect::MESSAGE_KIND | protoreflect::GROUP_KIND => {
                let j_1 = DepIdxs.get(tb.dependency_indexes, LIST_EXT_DEPS, dep_idx)
                go_type = reflect::type_of(tb.go_types[j_1])
                dep_idx += 1
            }
            _ => {
                go_type = go_type_for_pb_kind[fb_out.extensions[i_3].l1.kind]
            }
        }
        if fb_out.extensions[i_3].is_list() {
            go_type = reflect::slice_of(go_type)
        }
        pimpl::init_extension_info(&tb.extension_infos[i_3], &fb_out.extensions[i_3], go_type)
        {
            let err_2 = tb.type_registry.register_extension(&tb.extension_infos[i_3])
            if err_2 != nil {
                panic(err_2)
            }
        }
    }
    return out
}

let go_type_for_pb_kind = ({protoreflect::Kind: reflect::Type}) { protoreflect::BOOL_KIND: reflect::type_of((false as boolean)), protoreflect::INT32_KIND: reflect::type_of((0 as int32)), protoreflect::SINT32_KIND: reflect::type_of((0 as int32)), protoreflect::SFIXED32_KIND: reflect::type_of((0 as int32)), protoreflect::INT64_KIND: reflect::type_of((0 as int64)), protoreflect::SINT64_KIND: reflect::type_of((0 as int64)), protoreflect::SFIXED64_KIND: reflect::type_of((0 as int64)), protoreflect::UINT32_KIND: reflect::type_of((0 as uint32)), protoreflect::FIXED32_KIND: reflect::type_of((0 as uint32)), protoreflect::UINT64_KIND: reflect::type_of((0 as uint64)), protoreflect::FIXED64_KIND: reflect::type_of((0 as uint64)), protoreflect::FLOAT_KIND: reflect::type_of((0 as float32)), protoreflect::DOUBLE_KIND: reflect::type_of((0 as float)), protoreflect::STRING_KIND: reflect::type_of(("" as string)), protoreflect::BYTES_KIND: reflect::type_of((nil as [byte])) }

type DepIdxs = [int32]

// Get retrieves the jth element of the ith sub-list.
export function (x: DepIdxs).get(i: int32, j: int32) -> int32 {
    return x[x[(x.length() as int32) - i - 1] + j]
}

struct ResolverByIndex {
    go_types: [any],
    dep_idxs: DepIdxs,
    private FileRegistry,
}
interface FileRegistry {
    function find_file_by_path(string) -> (protoreflect::FileDescriptor, Error)
    function find_descriptor_by_name(protoreflect::FullName) -> (protoreflect::Descriptor, Error)
    function register_file(protoreflect::FileDescriptor) -> Error
}

export function (r: &ResolverByIndex).find_enum_by_index(i: int32, j: int32, es: [filedesc::Enum], ms: [filedesc::Message]) -> protoreflect::EnumDescriptor {
    {
        let dep_idx = (r.dep_idxs.get(i, j) as integer)
        if (dep_idx as integer) < (es.length() + ms.length()) {
            return &es[dep_idx]
        } else {
            return pimpl::Export {}.enum_descriptor_of(r.go_types[dep_idx])
        }
    }
}

export function (r: &ResolverByIndex).find_message_by_index(i: int32, j: int32, es: [filedesc::Enum], ms: [filedesc::Message]) -> protoreflect::MessageDescriptor {
    {
        let dep_idx = (r.dep_idxs.get(i, j) as integer)
        if dep_idx < (es.length() + ms.length()) {
            return &ms[dep_idx - es.length()]
        } else {
            return pimpl::Export {}.message_descriptor_of(r.go_types[dep_idx])
        }
    }
}
