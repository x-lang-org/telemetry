// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Package protoregistry provides data structures to register and lookup
// protobuf descriptor types.
//
// The [Files] registry contains file descriptors and provides the ability
// to iterate over the files or lookup a specific descriptor within the files.
// [Files] only contains protobuf descriptors and has no understanding of Go
// type information that may be associated with each descriptor.
//
// The [Types] registry contains descriptor types for which there is a known
// Go type associated with that descriptor. It provides the ability to iterate
// over the registered types or lookup a type by name.

module protoregistry

import fmt
import os
import strings
import sync
import "google.golang.org/protobuf/internal/encoding/messageset"
import "google.golang.org/protobuf/internal/errors"
import "google.golang.org/protobuf/internal/flags"
import "google.golang.org/protobuf/reflect/protoreflect"

// conflictPolicy configures the policy for handling registration conflicts.
//
// It can be over-written at compile time with a linker-initialized variable:
//
//	go build -ldflags "-X google.golang.org/protobuf/reflect/protoregistry.conflictPolicy=warn"
//
// It can be over-written at program execution with an environment variable:
//
//	GOLANG_PROTOBUF_REGISTRATION_CONFLICT=warn ./main
//
// Neither of the above are covered by the compatibility promise and
// may be removed in a future release of this module.
let conflict_policy = "panic"

// ignoreConflict reports whether to ignore a registration conflict
// given the descriptor being registered and the error.
// It is a variable so that the behavior is easily overridden in another file.
let ignore_conflict = function(d: protoreflect::Descriptor, err: Error) -> boolean {
    const ENV = "GOLANG_PROTOBUF_REGISTRATION_CONFLICT"
    const FAQ = "https://protobuf.dev/reference/go/faq#namespace-conflict"
    let mutable policy = conflict_policy
    {
        let v = os::getenv(ENV)
        if v != "" {
            policy = v
        }
    }
    when policy is {
        "panic" => {
            panic(fmt::sprintf("%v\nSee %v\n", err, FAQ))
        }
        "warn" => {
            fmt::fprintf(os::stderr, "WARNING: %v\nSee %v\n\n", err, FAQ)
            return true
        }
        "ignore" => {
            return true
        }
        _ => {
            panic("invalid " + ENV + " value: " + os::getenv(ENV))
        }
    }
}

let mutable global_mutex: sync::RWMutex

// GlobalFiles is a global registry of file descriptors.
export let global_files: &Files = &Files {}

// GlobalTypes is the registry used by default for type lookups
// unless a local registry is provided by the user.
export let global_types: &Types = &Types {}

// NotFound is a sentinel error value to indicate that the type was not found.
//
// Since registry lookup can happen in the critical performance path, resolvers
// must return this exact error value, not an error wrapping it.
export let not_found = errors::new("not found")

// Files is a registry for looking up or iterating over files and the
// descriptors contained within them.
// The Find and Range methods are safe for concurrent use.
export struct Files {
    descs_by_name: {protoreflect::FullName: any},
    files_by_path: {string: [protoreflect::FileDescriptor]},
    num_files_field: integer,
}

struct PackageDescriptor {
    files: [protoreflect::FileDescriptor],
}

// RegisterFile registers the provided file descriptor.
//
// If any descriptor within the file conflicts with the descriptor of any
// previously registered file (e.g., two enums with the same full name),
// then the file is not registered and an error is returned.
//
// It is permitted for multiple files to have the same file path.
export function (mutable r: &Files).register_file(file: protoreflect::FileDescriptor) -> Error {
    if r == global_files {
        global_mutex.lock()
        defer global_mutex.unlock()
    }
    if r.descs_by_name == nil {
        r.descs_by_name = ({protoreflect::FullName: any}) { "": &PackageDescriptor {} }
        r.files_by_path = ({string: [protoreflect::FileDescriptor]})::new()
    }
    let path = file.path()
    {
        let prev = r.files_by_path[path]
        if prev.length() > 0 {
            r.check_gen_proto_conflict(path)
            let mutable err = errors::new("file %q is already registered", file.path())
            err = amend_error_with_caller(err, prev[0], file)
            if not ((r == global_files) and ignore_conflict(file, err)) {
                return err
            }
        }
    }
    {
        let mutable name = file.package()
        while name != "" {
            {
                let prev_1 = r.descs_by_name[name]
                when prev_1 is {
                    nil | &PackageDescriptor => {
                    }
                    _ => {
                        let mutable err_1 = errors::new("file %q has a package name conflict over %v", file.path(), name)
                        err_1 = amend_error_with_caller(err_1, prev_1, file)
                        if (r == global_files) and ignore_conflict(file, err_1) {
                            err_1 = nil
                        }
                        return err_1
                    }
                }
            }
            name = name.parent()
        }
    }
    let mutable err_2: Error = nil
    let mutable has_conflict: boolean = false
    range_top_level_descriptors(file, function(d: protoreflect::Descriptor) {
        {
            let prev_2 = r.descs_by_name[d.full_name()]
            if prev_2 != nil {
                has_conflict = true
                err_2 = errors::new("file %q has a name conflict over %v", file.path(), d.full_name())
                err_2 = amend_error_with_caller(err_2, prev_2, file)
                if (r == global_files) and ignore_conflict(d, err_2) {
                    err_2 = nil
                }
            }
        }
    })
    if has_conflict {
        return err_2
    }
    {
        let mutable name_1 = file.package()
        while name_1 != "" {
            if r.descs_by_name[name_1] == nil {
                r.descs_by_name[name_1] = &PackageDescriptor {}
            }
            name_1 = name_1.parent()
        }
    }
    let mutable p = assert_as<&PackageDescriptor>(r.descs_by_name[file.package()])
    p.files = p.files.appending(file)
    range_top_level_descriptors(file, function(d_1: protoreflect::Descriptor) {
        r.descs_by_name[d_1.full_name()] = d_1
    })
    r.files_by_path[path] = r.files_by_path[path].appending(file)
    r.num_files_field += 1
    return nil
}

// Several well-known types were hosted in the google.golang.org/genproto module
// but were later moved to this module. To avoid a weak dependency on the
// genproto module (and its relatively large set of transitive dependencies),
// we rely on a registration conflict to determine whether the genproto version
// is too old (i.e., does not contain aliases to the new type declarations).
function (r: &Files).check_gen_proto_conflict(path: string) {
    if r != global_files {
        return
    }
    let mutable prev_path: string = ""
    const PREV_MODULE = "google.golang.org/genproto"
    const PREV_VERSION = "cb27e3aa (May 26th, 2020)"
    when path is {
        "google/protobuf/field_mask.proto" => {
            prev_path = PREV_MODULE + "/protobuf/field_mask"
        }
        "google/protobuf/api.proto" => {
            prev_path = PREV_MODULE + "/protobuf/api"
        }
        "google/protobuf/type.proto" => {
            prev_path = PREV_MODULE + "/protobuf/ptype"
        }
        "google/protobuf/source_context.proto" => {
            prev_path = PREV_MODULE + "/protobuf/source_context"
        }
        _ => {
            return
        }
    }
    let mutable pkg_name = strings::trim_suffix(strings::trim_prefix(path, "google/protobuf/"), ".proto")
    pkg_name = strings::replace(pkg_name, "_", "", -1) + "pb"
    let curr_path = "google.golang.org/protobuf/types/known/" + pkg_name
    panic(fmt::sprintf("" + "duplicate registration of %q\n" + "\n" + "The generated definition for this file has moved:\n" + "\tfrom: %q\n" + "\tto:   %q\n" + "A dependency on the %q module must\n" + "be at version %v or higher.\n" + "\n" + "Upgrade the dependency by running:\n" + "\tgo get -u %v\n", path, prev_path, curr_path, PREV_MODULE, PREV_VERSION, prev_path))
}

// FindDescriptorByName looks up a descriptor by the full name.
//
// This returns (nil, [NotFound]) if not found.
export function (r: &Files).find_descriptor_by_name(name: protoreflect::FullName) -> (protoreflect::Descriptor, Error) {
    if r == nil {
        return (nil, not_found)
    }
    if r == global_files {
        global_mutex.r_lock()
        defer global_mutex.r_unlock()
    }
    let mutable prefix = name
    let mutable suffix = ("" as NameSuffix)
    while prefix != "" {
        {
            let (d, ok) = r.descs_by_name[prefix]
            if ok {
                when d is {
                    protoreflect::EnumDescriptor as d_1 => {
                        if d_1.full_name() == name {
                            return (d_1, nil)
                        }
                    }
                    protoreflect::EnumValueDescriptor as d_1 => {
                        if d_1.full_name() == name {
                            return (d_1, nil)
                        }
                    }
                    protoreflect::MessageDescriptor as d_1 => {
                        if d_1.full_name() == name {
                            return (d_1, nil)
                        }
                        {
                            let d_2 = find_descriptor_in_message(d_1, suffix)
                            if (d_2 != nil) and (d_2.full_name() == name) {
                                return (d_2, nil)
                            }
                        }
                    }
                    protoreflect::ExtensionDescriptor as d_1 => {
                        if d_1.full_name() == name {
                            return (d_1, nil)
                        }
                    }
                    protoreflect::ServiceDescriptor as d_1 => {
                        if d_1.full_name() == name {
                            return (d_1, nil)
                        }
                        {
                            let d_3 = d_1.methods().by_name(suffix.pop())
                            if (d_3 != nil) and (d_3.full_name() == name) {
                                return (d_3, nil)
                            }
                        }
                    }
                }
                return (nil, not_found)
            }
        }
        prefix = prefix.parent()
        suffix = (name[prefix.length() + ".".length()..] as NameSuffix)
    }
    return (nil, not_found)
}

function find_descriptor_in_message(md: protoreflect::MessageDescriptor, suffix: NameSuffix) -> protoreflect::Descriptor {
    let name = suffix.pop()
    if suffix == "" {
        {
            let ed = md.enums().by_name(name)
            if ed != nil {
                return ed
            }
        }
        {
            let mutable i = md.enums().len() - 1
            while i >= 0 {
                {
                    let vd = md.enums().get(i).values().by_name(name)
                    if vd != nil {
                        return vd
                    }
                }
                i -= 1
            }
        }
        {
            let xd = md.extensions().by_name(name)
            if xd != nil {
                return xd
            }
        }
        {
            let fd = md.fields().by_name(name)
            if fd != nil {
                return fd
            }
        }
        {
            let od = md.oneofs().by_name(name)
            if od != nil {
                return od
            }
        }
    }
    {
        let md_1 = md.messages().by_name(name)
        if md_1 != nil {
            if suffix == "" {
                return md_1
            }
            return find_descriptor_in_message(md_1, suffix)
        }
    }
    return nil
}

type NameSuffix = string

export function (s: &NameSuffix).pop() -> protoreflect::Name {
    let mutable name: protoreflect::Name = ""
    _ = name
    {
        let i = strings::index_byte(((*s) as string), '.')
        if i >= 0 {
            (name, *s) = (((*s)[..<i] as protoreflect::Name), (*s)[i + 1..])
        } else {
            (name, *s) = (((*s) as protoreflect::Name), "")
        }
    }
    return name
}

// FindFileByPath looks up a file by the path.
//
// This returns (nil, [NotFound]) if not found.
// This returns an error if multiple files have the same path.
export function (r: &Files).find_file_by_path(path: string) -> (protoreflect::FileDescriptor, Error) {
    if r == nil {
        return (nil, not_found)
    }
    if r == global_files {
        global_mutex.r_lock()
        defer global_mutex.r_unlock()
    }
    let fds = r.files_by_path[path]
    when fds.length() is {
        0 => {
            return (nil, not_found)
        }
        1 => {
            return (fds[0], nil)
        }
        _ => {
            return (nil, errors::new("multiple files named %q", path))
        }
    }
}

// NumFiles reports the number of registered files,
// including duplicate files with the same name.
export function (r: &Files).num_files() -> integer {
    if r == nil {
        return 0
    }
    if r == global_files {
        global_mutex.r_lock()
        defer global_mutex.r_unlock()
    }
    return r.num_files_field
}

// RangeFiles iterates over all registered files while f returns true.
// If multiple files have the same name, RangeFiles iterates over all of them.
// The iteration order is undefined.
export function (r: &Files).range_files(f: (protoreflect::FileDescriptor) -> boolean) {
    if r == nil {
        return
    }
    if r == global_files {
        global_mutex.r_lock()
        defer global_mutex.r_unlock()
    }
    for (_, files) in r.files_by_path {
        for file in files {
            if not f(file) {
                return
            }
        }
    }
}

// NumFilesByPackage reports the number of registered files in a proto package.
export function (r: &Files).num_files_by_package(name: protoreflect::FullName) -> integer {
    if r == nil {
        return 0
    }
    if r == global_files {
        global_mutex.r_lock()
        defer global_mutex.r_unlock()
    }
    let (p, ok) = try_as<&PackageDescriptor>(r.descs_by_name[name])
    if not ok {
        return 0
    }
    return p.files.length()
}

// RangeFilesByPackage iterates over all registered files in a given proto package
// while f returns true. The iteration order is undefined.
export function (r: &Files).range_files_by_package(name: protoreflect::FullName, f: (protoreflect::FileDescriptor) -> boolean) {
    if r == nil {
        return
    }
    if r == global_files {
        global_mutex.r_lock()
        defer global_mutex.r_unlock()
    }
    let (p, ok) = try_as<&PackageDescriptor>(r.descs_by_name[name])
    if not ok {
        return
    }
    for file in p.files {
        if not f(file) {
            return
        }
    }
}

// rangeTopLevelDescriptors iterates over all top-level descriptors in a file
// which will be directly entered into the registry.
function range_top_level_descriptors(fd: protoreflect::FileDescriptor, f: (protoreflect::Descriptor) -> unit) {
    let eds = fd.enums()
    {
        let mutable i = eds.len() - 1
        while i >= 0 {
            f(eds.get(i))
            let vds = eds.get(i).values()
            {
                let mutable i_1 = vds.len() - 1
                while i_1 >= 0 {
                    f(vds.get(i_1))
                    i_1 -= 1
                }
            }
            i -= 1
        }
    }
    let mds = fd.messages()
    {
        let mutable i_2 = mds.len() - 1
        while i_2 >= 0 {
            f(mds.get(i_2))
            i_2 -= 1
        }
    }
    let xds = fd.extensions()
    {
        let mutable i_3 = xds.len() - 1
        while i_3 >= 0 {
            f(xds.get(i_3))
            i_3 -= 1
        }
    }
    let sds = fd.services()
    {
        let mutable i_4 = sds.len() - 1
        while i_4 >= 0 {
            f(sds.get(i_4))
            i_4 -= 1
        }
    }
}

// MessageTypeResolver is an interface for looking up messages.
//
// A compliant implementation must deterministically return the same type
// if no error is encountered.
//
// The [Types] type implements this interface.
export interface MessageTypeResolver {
    function find_message_by_name(message: protoreflect::FullName) -> (protoreflect::MessageType, Error)
    function find_message_by_url(url: string) -> (protoreflect::MessageType, Error)
}

// ExtensionTypeResolver is an interface for looking up extensions.
//
// A compliant implementation must deterministically return the same type
// if no error is encountered.
//
// The [Types] type implements this interface.
export interface ExtensionTypeResolver {
    function find_extension_by_name(field: protoreflect::FullName) -> (protoreflect::ExtensionType, Error)
    function find_extension_by_number(message: protoreflect::FullName, field: protoreflect::FieldNumber) -> (protoreflect::ExtensionType, Error)
}

let _: MessageTypeResolver = (nil as (&Types))
let _: ExtensionTypeResolver = (nil as (&Types))

// Types is a registry for looking up or iterating over descriptor types.
// The Find and Range methods are safe for concurrent use.
export struct Types {
    types_by_name: TypesByName,
    extensions_by_message: ExtensionsByMessage,
    num_enums_field: integer,
    num_messages_field: integer,
    num_extensions_field: integer,
}

type TypesByName = {protoreflect::FullName: any}
type ExtensionsByMessage = {protoreflect::FullName: ExtensionsByNumber}
type ExtensionsByNumber = {protoreflect::FieldNumber: protoreflect::ExtensionType}

// RegisterMessage registers the provided message type.
//
// If a naming conflict occurs, the type is not registered and an error is returned.
export function (mutable r: &Types).register_message(mt: protoreflect::MessageType) -> Error {
    let md = mt.descriptor()
    if r == global_types {
        global_mutex.lock()
        defer global_mutex.unlock()
    }
    {
        let err = r.register("message", md, mt)
        if err != nil {
            return err
        }
    }
    r.num_messages_field += 1
    return nil
}

// RegisterEnum registers the provided enum type.
//
// If a naming conflict occurs, the type is not registered and an error is returned.
export function (mutable r: &Types).register_enum(et: protoreflect::EnumType) -> Error {
    let ed = et.descriptor()
    if r == global_types {
        global_mutex.lock()
        defer global_mutex.unlock()
    }
    {
        let err = r.register("enum", ed, et)
        if err != nil {
            return err
        }
    }
    r.num_enums_field += 1
    return nil
}

// RegisterExtension registers the provided extension type.
//
// If a naming conflict occurs, the type is not registered and an error is returned.
export function (mutable r: &Types).register_extension(xt: protoreflect::ExtensionType) -> Error {
    let xd = xt.type_descriptor()
    if r == global_types {
        global_mutex.lock()
        defer global_mutex.unlock()
    }
    let field = xd.number()
    let message = xd.containing_message().full_name()
    {
        let prev = r.extensions_by_message[message][field]
        if prev != nil {
            let mutable err = errors::new("extension number %d is already registered on message %v", field, message)
            err = amend_error_with_caller(err, prev, xt)
            if not ((r == global_types) and ignore_conflict(xd, err)) {
                return err
            }
        }
    }
    {
        let mutable err_1 = r.register("extension", xd, xt)
        if err_1 != nil {
            return err_1
        }
    }
    if r.extensions_by_message == nil {
        r.extensions_by_message = make(ExtensionsByMessage)
    }
    if r.extensions_by_message[message] == nil {
        r.extensions_by_message[message] = make(ExtensionsByNumber)
    }
    r.extensions_by_message[message][field] = xt
    r.num_extensions_field += 1
    return nil
}

function (mutable r: &Types).register(kind: string, desc: protoreflect::Descriptor, typ: any) -> Error {
    let name = desc.full_name()
    let prev = r.types_by_name[name]
    if prev != nil {
        let mutable err = errors::new("%v %v is already registered", kind, name)
        err = amend_error_with_caller(err, prev, typ)
        if not ((r == global_types) and ignore_conflict(desc, err)) {
            return err
        }
    }
    if r.types_by_name == nil {
        r.types_by_name = make(TypesByName)
    }
    r.types_by_name[name] = typ
    return nil
}

// FindEnumByName looks up an enum by its full name.
// E.g., "google.protobuf.Field.Kind".
//
// This returns (nil, [NotFound]) if not found.
export function (r: &Types).find_enum_by_name(enum: protoreflect::FullName) -> (protoreflect::EnumType, Error) {
    if r == nil {
        return (nil, not_found)
    }
    if r == global_types {
        global_mutex.r_lock()
        defer global_mutex.r_unlock()
    }
    {
        let v = r.types_by_name[enum]
        if v != nil {
            {
                let (et, _) = try_as<protoreflect::EnumType>(v)
                if et != nil {
                    return (et, nil)
                }
            }
            return (nil, errors::new("found wrong type: got %v, want enum", type_name(v)))
        }
    }
    return (nil, not_found)
}

// FindMessageByName looks up a message by its full name,
// e.g. "google.protobuf.Any".
//
// This returns (nil, [NotFound]) if not found.
export function (r: &Types).find_message_by_name(message: protoreflect::FullName) -> (protoreflect::MessageType, Error) {
    if r == nil {
        return (nil, not_found)
    }
    if r == global_types {
        global_mutex.r_lock()
        defer global_mutex.r_unlock()
    }
    {
        let v = r.types_by_name[message]
        if v != nil {
            {
                let (mt, _) = try_as<protoreflect::MessageType>(v)
                if mt != nil {
                    return (mt, nil)
                }
            }
            return (nil, errors::new("found wrong type: got %v, want message", type_name(v)))
        }
    }
    return (nil, not_found)
}

// FindMessageByURL looks up a message by a URL identifier.
// See documentation on google.protobuf.Any.type_url for the URL format.
//
// This returns (nil, [NotFound]) if not found.
export function (r: &Types).find_message_by_url(url: string) -> (protoreflect::MessageType, Error) {
    if r == nil {
        return (nil, not_found)
    }
    if r == global_types {
        global_mutex.r_lock()
        defer global_mutex.r_unlock()
    }
    let mutable message = (url as protoreflect::FullName)
    {
        let i = strings::last_index_byte(url, '/')
        if i >= 0 {
            message = message[i + "/".length()..]
        }
    }
    {
        let v = r.types_by_name[message]
        if v != nil {
            {
                let (mt, _) = try_as<protoreflect::MessageType>(v)
                if mt != nil {
                    return (mt, nil)
                }
            }
            return (nil, errors::new("found wrong type: got %v, want message", type_name(v)))
        }
    }
    return (nil, not_found)
}

// FindExtensionByName looks up a extension field by the field's full name.
// Note that this is the full name of the field as determined by
// where the extension is declared and is unrelated to the full name of the
// message being extended.
//
// This returns (nil, [NotFound]) if not found.
export function (r: &Types).find_extension_by_name(field: protoreflect::FullName) -> (protoreflect::ExtensionType, Error) {
    if r == nil {
        return (nil, not_found)
    }
    if r == global_types {
        global_mutex.r_lock()
        defer global_mutex.r_unlock()
    }
    {
        let v = r.types_by_name[field]
        if v != nil {
            {
                let (xt, _) = try_as<protoreflect::ExtensionType>(v)
                if xt != nil {
                    return (xt, nil)
                }
            }
            if flags::PROTO_LEGACY {
                {
                    let (_, ok) = try_as<protoreflect::MessageType>(v)
                    if ok {
                        let field_1 = field.append(messageset::EXTENSION_NAME)
                        {
                            let v_1 = r.types_by_name[field_1]
                            if v_1 != nil {
                                {
                                    let (xt_1, _) = try_as<protoreflect::ExtensionType>(v_1)
                                    if xt_1 != nil {
                                        if messageset::is_message_set_extension(xt_1.type_descriptor()) {
                                            return (xt_1, nil)
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
            return (nil, errors::new("found wrong type: got %v, want extension", type_name(v)))
        }
    }
    return (nil, not_found)
}

// FindExtensionByNumber looks up a extension field by the field number
// within some parent message, identified by full name.
//
// This returns (nil, [NotFound]) if not found.
export function (r: &Types).find_extension_by_number(message: protoreflect::FullName, field: protoreflect::FieldNumber) -> (protoreflect::ExtensionType, Error) {
    if r == nil {
        return (nil, not_found)
    }
    if r == global_types {
        global_mutex.r_lock()
        defer global_mutex.r_unlock()
    }
    {
        let (xt, ok) = r.extensions_by_message[message][field]
        if ok {
            return (xt, nil)
        }
    }
    return (nil, not_found)
}

// NumEnums reports the number of registered enums.
export function (r: &Types).num_enums() -> integer {
    if r == nil {
        return 0
    }
    if r == global_types {
        global_mutex.r_lock()
        defer global_mutex.r_unlock()
    }
    return r.num_enums_field
}

// RangeEnums iterates over all registered enums while f returns true.
// Iteration order is undefined.
export function (r: &Types).range_enums(f: (protoreflect::EnumType) -> boolean) {
    if r == nil {
        return
    }
    if r == global_types {
        global_mutex.r_lock()
        defer global_mutex.r_unlock()
    }
    for (_, typ) in r.types_by_name {
        {
            let (et, ok) = try_as<protoreflect::EnumType>(typ)
            if ok {
                if not f(et) {
                    return
                }
            }
        }
    }
}

// NumMessages reports the number of registered messages.
export function (r: &Types).num_messages() -> integer {
    if r == nil {
        return 0
    }
    if r == global_types {
        global_mutex.r_lock()
        defer global_mutex.r_unlock()
    }
    return r.num_messages_field
}

// RangeMessages iterates over all registered messages while f returns true.
// Iteration order is undefined.
export function (r: &Types).range_messages(f: (protoreflect::MessageType) -> boolean) {
    if r == nil {
        return
    }
    if r == global_types {
        global_mutex.r_lock()
        defer global_mutex.r_unlock()
    }
    for (_, typ) in r.types_by_name {
        {
            let (mt, ok) = try_as<protoreflect::MessageType>(typ)
            if ok {
                if not f(mt) {
                    return
                }
            }
        }
    }
}

// NumExtensions reports the number of registered extensions.
export function (r: &Types).num_extensions() -> integer {
    if r == nil {
        return 0
    }
    if r == global_types {
        global_mutex.r_lock()
        defer global_mutex.r_unlock()
    }
    return r.num_extensions_field
}

// RangeExtensions iterates over all registered extensions while f returns true.
// Iteration order is undefined.
export function (r: &Types).range_extensions(f: (protoreflect::ExtensionType) -> boolean) {
    if r == nil {
        return
    }
    if r == global_types {
        global_mutex.r_lock()
        defer global_mutex.r_unlock()
    }
    for (_, typ) in r.types_by_name {
        {
            let (xt, ok) = try_as<protoreflect::ExtensionType>(typ)
            if ok {
                if not f(xt) {
                    return
                }
            }
        }
    }
}

// NumExtensionsByMessage reports the number of registered extensions for
// a given message type.
export function (r: &Types).num_extensions_by_message(message: protoreflect::FullName) -> integer {
    if r == nil {
        return 0
    }
    if r == global_types {
        global_mutex.r_lock()
        defer global_mutex.r_unlock()
    }
    return r.extensions_by_message[message].length()
}

// RangeExtensionsByMessage iterates over all registered extensions filtered
// by a given message type while f returns true. Iteration order is undefined.
export function (r: &Types).range_extensions_by_message(message: protoreflect::FullName, f: (protoreflect::ExtensionType) -> boolean) {
    if r == nil {
        return
    }
    if r == global_types {
        global_mutex.r_lock()
        defer global_mutex.r_unlock()
    }
    for (_, xt) in r.extensions_by_message[message] {
        if not f(xt) {
            return
        }
    }
}

function type_name(t: any) -> string {
    when t is {
        protoreflect::EnumType => {
            return "enum"
        }
        protoreflect::MessageType => {
            return "message"
        }
        protoreflect::ExtensionType => {
            return "extension"
        }
        _ => {
            return fmt::sprintf("%T", t)
        }
    }
}

function amend_error_with_caller(err: Error, prev: any, curr: any) -> Error {
    let prev_pkg = go_package(prev)
    let curr_pkg = go_package(curr)
    if (prev_pkg == "") or (curr_pkg == "") or (prev_pkg == curr_pkg) {
        return err
    }
    return errors::new("%s\n\tpreviously from: %q\n\tcurrently from:  %q", err, prev_pkg, curr_pkg)
}

function go_package(mutable v: any) -> string {
    when v is {
        protoreflect::EnumType as d => {
            v = d.descriptor()
        }
        protoreflect::MessageType as d => {
            v = d.descriptor()
        }
        protoreflect::ExtensionType as d => {
            v = d.type_descriptor()
        }
    }
    {
        let (d_1, ok) = try_as<protoreflect::Descriptor>(v)
        if ok {
            v = d_1.parent_file()
        }
    }
    {
        let (d_2, ok_1) = try_as<interface { function go_package_path() -> string }>(v)
        if ok_1 {
            return d_2.go_package_path()
        }
    }
    return ""
}
