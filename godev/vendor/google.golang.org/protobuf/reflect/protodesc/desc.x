// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Package protodesc provides functionality for converting
// FileDescriptorProto messages to/from [protoreflect.FileDescriptor] values.
//
// The google.protobuf.FileDescriptorProto is a protobuf message that describes
// the type information for a .proto file in a form that is easily serializable.
// The [protoreflect.FileDescriptor] is a more structured representation of
// the FileDescriptorProto message where references and remote dependencies
// can be directly followed.

module protodesc

import strings
import "google.golang.org/protobuf/internal/editionssupport"
import "google.golang.org/protobuf/internal/errors"
import "google.golang.org/protobuf/internal/filedesc"
import "google.golang.org/protobuf/internal/pragma"
import "google.golang.org/protobuf/internal/strs"
import "google.golang.org/protobuf/proto"
import "google.golang.org/protobuf/reflect/protoreflect"
import "google.golang.org/protobuf/reflect/protoregistry"
import "google.golang.org/protobuf/types/descriptorpb"

// Resolver is the resolver used by [NewFile] to resolve dependencies.
// The enums and messages provided must belong to some parent file,
// which is also registered.
//
// It is implemented by [protoregistry.Files].
export interface Resolver {
    function find_file_by_path(string) -> (protoreflect::FileDescriptor, Error)
    function find_descriptor_by_name(protoreflect::FullName) -> (protoreflect::Descriptor, Error)
}

// FileOptions configures the construction of file descriptors.
export struct FileOptions {
    export pragma::NoUnkeyedLiterals,
    export allow_unresolvable: boolean `json:"AllowUnresolvable" xml:"AllowUnresolvable,xdefault"`,
}

// NewFile creates a new [protoreflect.FileDescriptor] from the provided
// file descriptor message. See [FileOptions.New] for more information.
export function new_file(fd: &descriptorpb::FileDescriptorProto, r: Resolver) -> (protoreflect::FileDescriptor, Error) {
    return FileOptions {}.new(fd, r)
}

// NewFiles creates a new [protoregistry.Files] from the provided
// FileDescriptorSet message. See [FileOptions.NewFiles] for more information.
export function new_files(fd: &descriptorpb::FileDescriptorSet) -> (&protoregistry::Files, Error) {
    return FileOptions {}.new_files(fd)
}

// New creates a new [protoreflect.FileDescriptor] from the provided
// file descriptor message. The file must represent a valid proto file according
// to protobuf semantics. The returned descriptor is a deep copy of the input.
//
// Any imported files, enum types, or message types referenced in the file are
// resolved using the provided registry. When looking up an import file path,
// the path must be unique. The newly created file descriptor is not registered
// back into the provided file registry.
export function (o: FileOptions).new(fd: &descriptorpb::FileDescriptorProto, mutable r: Resolver) -> (protoreflect::FileDescriptor, Error) {
    if r == nil {
        r = (nil as (&protoregistry::Files))
    }
    let mutable f = &filedesc::File { l2: &filedesc::FileL2 {} }
    when fd.get_syntax() is {
        "proto2" | "" => {
            f.l1.syntax = protoreflect::PROTO2
            f.l1.edition = filedesc::EDITION_PROTO2
        }
        "proto3" => {
            f.l1.syntax = protoreflect::PROTO3
            f.l1.edition = filedesc::EDITION_PROTO3
        }
        "editions" => {
            f.l1.syntax = protoreflect::EDITIONS
            f.l1.edition = from_edition_proto(fd.get_edition())
        }
        _ => {
            return (nil, errors::new("invalid syntax: %q", fd.get_syntax()))
        }
    }
    f.l1.path = fd.get_name()
    if f.l1.path == "" {
        return (nil, errors::new("file path must be populated"))
    }
    if (f.l1.syntax == protoreflect::EDITIONS) and ((fd.get_edition() < editionssupport::MINIMUM) or (fd.get_edition() > editionssupport::MAXIMUM)) and (fd.get_edition() != descriptorpb::EDITION_EDITION_UNSTABLE) {
        if not strings::has_prefix(fd.get_name(), "cmd/protoc-gen-go/testdata/") {
            return (nil, errors::new("use of edition %v not yet supported by the Go Protobuf runtime", fd.get_edition()))
        }
    }
    f.l1.package = (fd.get_package() as protoreflect::FullName)
    if not f.l1.package.is_valid() and (f.l1.package != "") {
        return (nil, errors::new("invalid package: %q", f.l1.package))
    }
    {
        let mutable opts = fd.get_options()
        if opts != nil {
            opts = assert_as<&descriptorpb::FileOptions>(proto::clone(opts))
            f.l2.options = function() -> protoreflect::ProtoMessage {
                return opts
            }
        }
    }
    init_file_desc_from_feature_set(f, fd.get_options().get_features())
    f.l2.imports = make(filedesc::FileImports, fd.get_dependency().length())
    for i in fd.get_public_dependency() {
        if not ((0 <= i) and ((i as integer) < f.l2.imports.length())) or f.l2.imports[i].is_public {
            return (nil, errors::new("invalid or duplicate public import index: %d", i))
        }
        f.l2.imports[i].is_public = true
    }
    let mutable imps = ImportSet { f.path(): true }
    for (i_1, path) in fd.get_dependency() {
        let mutable imp = &f.l2.imports[i_1]
        let (mutable f_1, mutable err) = r.find_file_by_path(path)
        if (err == protoregistry::not_found) and o.allow_unresolvable {
            f_1 = (path as filedesc::PlaceholderFile)
        } else if err != nil {
            return (nil, errors::new("could not resolve import %q: %v", path, err))
        }
        imp.FileDescriptor = f_1
        if imps[imp.path()] {
            return (nil, errors::new("already imported %q", path))
        }
        imps[imp.path()] = true
    }
    for i_2 in 0..<fd.get_dependency().length() {
        let mutable imp_1 = &f.l2.imports[i_2]
        imps.import_public(imp_1.imports())
    }
    let mutable option_imps = ImportSet { f.path(): true }
    if fd.get_option_dependency().length() > 0 {
        let option_imports = make(filedesc::FileImports, fd.get_option_dependency().length())
        for (i_3, path_1) in fd.get_option_dependency() {
            let mutable imp_2 = &option_imports[i_3]
            let (mutable f_2, mutable err_1) = r.find_file_by_path(path_1)
            if err_1 == protoregistry::not_found {
                f_2 = (path_1 as filedesc::PlaceholderFile)
            } else if err_1 != nil {
                return (nil, errors::new("could not resolve import %q: %v", path_1, err_1))
            }
            imp_2.FileDescriptor = f_2
            if imps[imp_2.path()] or option_imps[imp_2.path()] {
                return (nil, errors::new("already imported %q", path_1))
            }
            option_imps[imp_2.path()] = true
        }
        f.l2.option_imports = function() -> protoreflect::FileImports {
            return &option_imports
        }
    }
    f.l2.locations.file = f
    for loc in fd.get_source_code_info().get_location() {
        let mutable l: protoreflect::SourceLocation = protoreflect::SourceLocation {}
        l.path = (loc.get_path() as protoreflect::SourcePath)
        let s = loc.get_span()
        when s.length() is {
            3 => {
                (l.start_line, l.start_column, l.end_line, l.end_column) = ((s[0] as integer), (s[1] as integer), (s[0] as integer), (s[2] as integer))
            }
            4 => {
                (l.start_line, l.start_column, l.end_line, l.end_column) = ((s[0] as integer), (s[1] as integer), (s[2] as integer), (s[3] as integer))
            }
            _ => {
                return (nil, errors::new("invalid span: %v", s))
            }
        }
        if false and ((l.end_line < l.start_line) or (l.start_line < 0) or (l.start_column < 0) or (l.end_column < 0) or ((l.start_line == l.end_line) and (l.end_column <= l.start_column))) {
            return (nil, errors::new("invalid span: %v", s))
        }
        l.leading_detached_comments = loc.get_leading_detached_comments()
        l.leading_comments = loc.get_leading_comments()
        l.trailing_comments = loc.get_trailing_comments()
        f.l2.locations.list = f.l2.locations.list.appending(l)
    }
    let mutable err_2: Error = nil
    let sb = &strs::Builder {}
    let r1 = make(DescsByName)
    {
        (f.l1.enums.list, err_2) = r1.init_enum_declarations(fd.get_enum_type(), f, sb)
        if err_2 != nil {
            return (nil, err_2)
        }
    }
    {
        (f.l1.messages.list, err_2) = r1.init_messages_declarations(fd.get_message_type(), f, sb)
        if err_2 != nil {
            return (nil, err_2)
        }
    }
    {
        (f.l1.extensions.list, err_2) = r1.init_extension_declarations(fd.get_extension(), f, sb)
        if err_2 != nil {
            return (nil, err_2)
        }
    }
    {
        (f.l1.services.list, err_2) = r1.init_service_declarations(fd.get_service(), f, sb)
        if err_2 != nil {
            return (nil, err_2)
        }
    }
    let r2 = &Resolver_1 { local: r1, remote: r, imports: imps, allow_unresolvable: o.allow_unresolvable }
    {
        let mutable err_3 = r2.resolve_message_dependencies(f.l1.messages.list, fd.get_message_type())
        if err_3 != nil {
            return (nil, err_3)
        }
    }
    {
        let mutable err_4 = r2.resolve_extension_dependencies(f.l1.extensions.list, fd.get_extension())
        if err_4 != nil {
            return (nil, err_4)
        }
    }
    {
        let mutable err_5 = r2.resolve_service_dependencies(f.l1.services.list, fd.get_service())
        if err_5 != nil {
            return (nil, err_5)
        }
    }
    {
        let mutable err_6 = validate_enum_declarations(f.l1.enums.list, fd.get_enum_type())
        if err_6 != nil {
            return (nil, err_6)
        }
    }
    {
        let mutable err_7 = validate_message_declarations(f, f.l1.messages.list, fd.get_message_type())
        if err_7 != nil {
            return (nil, err_7)
        }
    }
    {
        let mutable err_8 = validate_extension_declarations(f, f.l1.extensions.list, fd.get_extension())
        if err_8 != nil {
            return (nil, err_8)
        }
    }
    return (f, nil)
}

type ImportSet = {string: boolean}

function (mutable is_: ImportSet).import_public(imps: protoreflect::FileImports) {
    {
        let mutable i = 0
        while i < imps.len() {
            {
                let imp = imps.get(i)
                if imp.is_public {
                    is_[imp.path()] = true
                    is_.import_public(imp.imports())
                }
            }
            i += 1
        }
    }
}

// NewFiles creates a new [protoregistry.Files] from the provided
// FileDescriptorSet message. The descriptor set must include only
// valid files according to protobuf semantics. The returned descriptors
// are a deep copy of the input.
export function (o: FileOptions).new_files(fds: &descriptorpb::FileDescriptorSet) -> (&protoregistry::Files, Error) {
    let mutable files = ({string: &descriptorpb::FileDescriptorProto})::new()
    for fd in fds.file {
        {
            let (_, ok) = files[fd.get_name()]
            if ok {
                return (nil, errors::new("file appears multiple times: %q", fd.get_name()))
            }
        }
        files[fd.get_name()] = fd
    }
    let r = &protoregistry::Files {}
    for (_, fd_1) in files {
        {
            let err = o.add_file_deps(r, fd_1, files)
            if err != nil {
                return (nil, err)
            }
        }
    }
    return (r, nil)
}

function (o: FileOptions).add_file_deps(r: &protoregistry::Files, fd: &descriptorpb::FileDescriptorProto, mutable files: {string: &descriptorpb::FileDescriptorProto}) -> Error {
    files[fd.get_name()] = nil
    for dep in fd.dependency {
        let (depfd, ok) = files[dep]
        if depfd == nil {
            if ok {
                return errors::new("import cycle in file: %q", dep)
            }
            continue
        }
        {
            let err = o.add_file_deps(r, depfd, files)
            if err != nil {
                return err
            }
        }
    }
    files.remove(fd.get_name())
    let (f, err_1) = o.new(fd, r)
    if err_1 != nil {
        return err_1
    }
    return r.register_file(f)
}
