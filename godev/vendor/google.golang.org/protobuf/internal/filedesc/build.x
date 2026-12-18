// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Package filedesc provides functionality for constructing descriptors.
//
// The types in this package implement interfaces in the protoreflect package
// related to protobuf descripriptors.

module filedesc

import "google.golang.org/protobuf/encoding/protowire"
import "google.golang.org/protobuf/internal/genid"
import "google.golang.org/protobuf/reflect/protoreflect"
import "google.golang.org/protobuf/reflect/protoregistry"

// Builder construct a protoreflect.FileDescriptor from the raw descriptor.
export struct Builder {
    export go_package_path: string `json:"GoPackagePath" xml:"GoPackagePath,xdefault"`,
    export raw_descriptor: [byte] `json:"RawDescriptor" xml:"RawDescriptor,xdefault"`,
    export num_enums: int32 `json:"NumEnums" xml:"NumEnums,xdefault"`,
    export num_messages: int32 `json:"NumMessages" xml:"NumMessages,xdefault"`,
    export num_extensions: int32 `json:"NumExtensions" xml:"NumExtensions,xdefault"`,
    export num_services: int32 `json:"NumServices" xml:"NumServices,xdefault"`,
    export type_resolver: protoregistry::ExtensionTypeResolver `json:"TypeResolver" xml:"TypeResolver,xdefault"`,
    export file_registry: interface { function find_file_by_path(string) -> (protoreflect::FileDescriptor, Error); function find_descriptor_by_name(protoreflect::FullName) -> (protoreflect::Descriptor, Error); function register_file(protoreflect::FileDescriptor) -> Error } `json:"FileRegistry" xml:"FileRegistry,xdefault"`,
}

// resolverByIndex is an interface Builder.FileRegistry may implement.
// If so, it permits looking up an enum or message dependency based on the
// sub-list and element index into filetype.Builder.DependencyIndexes.
interface ResolverByIndex {
    function find_enum_by_index(int32, int32, [Enum], [Message]) -> protoreflect::EnumDescriptor
    function find_message_by_index(int32, int32, [Enum], [Message]) -> protoreflect::MessageDescriptor
}

// Indexes of each sub-list in filetype.Builder.DependencyIndexes.
const LIST_FIELD_DEPS: int32 = 0
const LIST_EXT_TARGETS: int32 = 1
const LIST_EXT_DEPS: int32 = 2
const LIST_METH_IN_DEPS: int32 = 3
const LIST_METH_OUT_DEPS: int32 = 4

// Out is the output of the Builder.
export struct Out {
    export file: protoreflect::FileDescriptor `json:"File" xml:"File,xdefault"`,
    export enums: [Enum] `json:"Enums" xml:"Enums,xdefault"`,
    export messages: [Message] `json:"Messages" xml:"Messages,xdefault"`,
    export extensions: [Extension] `json:"Extensions" xml:"Extensions,xdefault"`,
    export services: [Service] `json:"Services" xml:"Services,xdefault"`,
}

// Build constructs a FileDescriptor given the parameters set in Builder.
// It assumes that the inputs are well-formed and panics if any inconsistencies
// are encountered.
//
// If NumEnums+NumMessages+NumExtensions+NumServices is zero,
// then Build automatically derives them from the raw descriptor.
export function (mutable db: Builder).build() -> Out {
    let mutable out: Out = Out {}
    _ = out
    if (db.num_enums + db.num_messages + db.num_extensions + db.num_services) == 0 {
        db.unmarshal_counts(db.raw_descriptor, true)
    }
    if db.type_resolver == nil {
        db.type_resolver = protoregistry::global_types
    }
    if db.file_registry == nil {
        db.file_registry = protoregistry::global_files
    }
    let fd = new_raw_file(db)
    out.file = fd
    out.enums = fd.all_enums
    out.messages = fd.all_messages
    out.extensions = fd.all_extensions
    out.services = fd.all_services
    {
        let err = db.file_registry.register_file(fd)
        if err != nil {
            panic(err)
        }
    }
    return out
}

// unmarshalCounts counts the number of enum, message, extension, and service
// declarations in the raw message, which is either a FileDescriptorProto
// or a MessageDescriptorProto depending on whether isFile is set.
function (mutable db: &Builder).unmarshal_counts(mutable b: [byte], is_file: boolean) {
    while b.length() > 0 {
        let (num, typ, n) = protowire::consume_tag(b)
        b = b[n..]
        when typ is {
            protowire::BYTES_TYPE => {
                let (v, m) = protowire::consume_bytes(b)
                b = b[m..]
                if is_file {
                    when num is {
                        genid::FILE_DESCRIPTOR_PROTO_ENUM_TYPE_FIELD_NUMBER => {
                            db.num_enums += 1
                        }
                        genid::FILE_DESCRIPTOR_PROTO_MESSAGE_TYPE_FIELD_NUMBER => {
                            db.unmarshal_counts(v, false)
                            db.num_messages += 1
                        }
                        genid::FILE_DESCRIPTOR_PROTO_EXTENSION_FIELD_NUMBER => {
                            db.num_extensions += 1
                        }
                        genid::FILE_DESCRIPTOR_PROTO_SERVICE_FIELD_NUMBER => {
                            db.num_services += 1
                        }
                    }
                } else {
                    when num is {
                        genid::DESCRIPTOR_PROTO_ENUM_TYPE_FIELD_NUMBER => {
                            db.num_enums += 1
                        }
                        genid::DESCRIPTOR_PROTO_NESTED_TYPE_FIELD_NUMBER => {
                            db.unmarshal_counts(v, false)
                            db.num_messages += 1
                        }
                        genid::DESCRIPTOR_PROTO_EXTENSION_FIELD_NUMBER => {
                            db.num_extensions += 1
                        }
                    }
                }
            }
            _ => {
                let m_1 = protowire::consume_field_value(num, typ, b)
                b = b[m_1..]
            }
        }
    }
}
