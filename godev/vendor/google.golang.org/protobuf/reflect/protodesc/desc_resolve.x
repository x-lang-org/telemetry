// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module protodesc

import "google.golang.org/protobuf/internal/encoding/defval"
import "google.golang.org/protobuf/internal/errors"
import "google.golang.org/protobuf/internal/filedesc"
import "google.golang.org/protobuf/reflect/protoreflect"
import "google.golang.org/protobuf/reflect/protoregistry"
import "google.golang.org/protobuf/types/descriptorpb"

// resolver is a wrapper around a local registry of declarations within the file
// and the remote resolver. The remote resolver is restricted to only return
// descriptors that have been imported.
struct Resolver_1 {
    local: DescsByName,
    remote: Resolver,
    imports: ImportSet,
    allow_unresolvable: boolean,
}

function (r: &Resolver_1).resolve_message_dependencies(ms: [filedesc::Message], mds: [&descriptorpb::DescriptorProto]) -> Error {
    let mutable err: Error = nil
    _ = err
    for (i, md) in mds {
        let mutable m = &ms[i]
        for (j, fd) in md.get_field() {
            let mutable f = &m.l2.fields.list[j]
            if f.l1.cardinality == protoreflect::REQUIRED {
                m.l2.required_numbers.list = m.l2.required_numbers.list.appending(f.l1.number)
            }
            if fd.oneof_index != nil {
                let k = (fd.get_oneof_index() as integer)
                if not ((0 <= k) and (k < md.get_oneof_decl().length())) {
                    return errors::new("message field %q has an invalid oneof index: %d", f.full_name(), k)
                }
                let mutable o = &m.l2.oneofs.list[k]
                f.l1.containing_oneof = o
                o.l1.fields.list = o.l1.fields.list.appending(f)
            }
            {
                (f.l1.kind, f.l1.enum, f.l1.message, err) = r.find_target(f.kind(), f.parent().full_name(), (fd.get_type_name() as PartialName))
                if err != nil {
                    return errors::new("message field %q cannot resolve type: %v", f.full_name(), err)
                }
            }
            if (f.l1.kind == protoreflect::GROUP_KIND) and (f.is_map() or f.is_map_entry()) {
                f.l1.kind = protoreflect::MESSAGE_KIND
            }
            if fd.default_value != nil {
                let (v, ev, mutable err_1) = unmarshal_default(fd.get_default_value(), f, r.allow_unresolvable)
                if err_1 != nil {
                    return errors::new("message field %q has invalid default: %v", f.full_name(), err_1)
                }
                f.l1.default = filedesc::default_value(v, ev)
            }
        }
        {
            let mutable err_2 = r.resolve_message_dependencies(m.l1.messages.list, md.get_nested_type())
            if err_2 != nil {
                return err_2
            }
        }
        {
            let mutable err_3 = r.resolve_extension_dependencies(m.l1.extensions.list, md.get_extension())
            if err_3 != nil {
                return err_3
            }
        }
    }
    return nil
}

function (r: &Resolver_1).resolve_extension_dependencies(xs: [filedesc::Extension], xds: [&descriptorpb::FieldDescriptorProto]) -> Error {
    let mutable err: Error = nil
    _ = err
    for (i, xd) in xds {
        let mutable x = &xs[i]
        {
            (x.l1.extendee, err) = r.find_message_descriptor(x.parent().full_name(), (xd.get_extendee() as PartialName))
            if err != nil {
                return errors::new("extension field %q cannot resolve extendee: %v", x.full_name(), err)
            }
        }
        {
            (x.l1.kind, x.l2.enum, x.l2.message, err) = r.find_target(x.kind(), x.parent().full_name(), (xd.get_type_name() as PartialName))
            if err != nil {
                return errors::new("extension field %q cannot resolve type: %v", x.full_name(), err)
            }
        }
        if xd.default_value != nil {
            let (v, ev, mutable err_1) = unmarshal_default(xd.get_default_value(), x, r.allow_unresolvable)
            if err_1 != nil {
                return errors::new("extension field %q has invalid default: %v", x.full_name(), err_1)
            }
            x.l2.default = filedesc::default_value(v, ev)
        }
    }
    return nil
}

function (r: &Resolver_1).resolve_service_dependencies(ss: [filedesc::Service], sds: [&descriptorpb::ServiceDescriptorProto]) -> Error {
    let mutable err: Error = nil
    _ = err
    for (i, sd) in sds {
        let s = &ss[i]
        for (j, md) in sd.get_method() {
            let mutable m = &s.l2.methods.list[j]
            (m.l1.input, err) = r.find_message_descriptor(m.parent().full_name(), (md.get_input_type() as PartialName))
            if err != nil {
                return errors::new("service method %q cannot resolve input: %v", m.full_name(), err)
            }
            (m.l1.output, err) = r.find_message_descriptor(s.full_name(), (md.get_output_type() as PartialName))
            if err != nil {
                return errors::new("service method %q cannot resolve output: %v", m.full_name(), err)
            }
        }
    }
    return nil
}

// findTarget finds an enum or message descriptor if k is an enum, message,
// group, or unknown. If unknown, and the name could be resolved, the kind
// returned kind is set based on the type of the resolved descriptor.
function (r: &Resolver_1).find_target(k: protoreflect::Kind, scope: protoreflect::FullName, ref: PartialName) -> (protoreflect::Kind, protoreflect::EnumDescriptor, protoreflect::MessageDescriptor, Error) {
    when k is {
        protoreflect::ENUM_KIND => {
            let (ed, err) = r.find_enum_descriptor(scope, ref)
            if err != nil {
                return (0, nil, nil, err)
            }
            return (k, ed, nil, nil)
        }
        protoreflect::MESSAGE_KIND | protoreflect::GROUP_KIND => {
            let (md, err_1) = r.find_message_descriptor(scope, ref)
            if err_1 != nil {
                return (0, nil, nil, err_1)
            }
            return (k, nil, md, nil)
        }
        0 => {
            let (d, err_2) = r.find_descriptor(scope, ref)
            if (err_2 == protoregistry::not_found) and r.allow_unresolvable {
                return (k, (ref.full_name() as filedesc::PlaceholderEnum), (ref.full_name() as filedesc::PlaceholderMessage), nil)
            } else if err_2 == protoregistry::not_found {
                return (0, nil, nil, errors::new("%q not found", ref.full_name()))
            } else if err_2 != nil {
                return (0, nil, nil, err_2)
            }
            when d is {
                protoreflect::EnumDescriptor as d_1 => {
                    return (protoreflect::ENUM_KIND, d_1, nil, nil)
                }
                protoreflect::MessageDescriptor as d_1 => {
                    return (protoreflect::MESSAGE_KIND, nil, d_1, nil)
                }
                _ => {
                    return (0, nil, nil, errors::new("unknown kind"))
                }
            }
        }
        _ => {
            if ref != "" {
                return (0, nil, nil, errors::new("target name cannot be specified for %v", k))
            }
            if not k.is_valid() {
                return (0, nil, nil, errors::new("invalid kind: %d", k))
            }
            return (k, nil, nil, nil)
        }
    }
}

// findDescriptor finds the descriptor by name,
// which may be a relative name within some scope.
//
// Suppose the scope was "fizz.buzz" and the reference was "Foo.Bar",
// then the following full names are searched:
//   - fizz.buzz.Foo.Bar
//   - fizz.Foo.Bar
//   - Foo.Bar
function (r: &Resolver_1).find_descriptor(mutable scope: protoreflect::FullName, mutable ref: PartialName) -> (protoreflect::Descriptor, Error) {
    if not ref.is_valid() {
        return (nil, errors::new("invalid name reference: %q", ref))
    }
    if ref.is_full() {
        (scope, ref) = ("", ref[1..])
    }
    let mutable found_but_not_imported: protoreflect::Descriptor = nil
    loop {
        let mutable s = (ref as protoreflect::FullName)
        if scope != "" {
            s = scope + "." + s
        }
        {
            let (d, ok) = r.local[s]
            if ok {
                return (d, nil)
            }
        }
        let (d_1, err) = r.remote.find_descriptor_by_name(s)
        if err == nil {
            if r.imports[d_1.parent_file().path()] {
                return (d_1, nil)
            }
            found_but_not_imported = d_1
        } else if err != protoregistry::not_found {
            return (nil, errors::wrap(err, "%q", s))
        }
        if scope == "" {
            {
                let d_2 = found_but_not_imported
                if d_2 != nil {
                    return (nil, errors::new("resolved %q, but %q is not imported", d_2.full_name(), d_2.parent_file().path()))
                }
            }
            return (nil, protoregistry::not_found)
        }
        scope = scope.parent()
    }
}

function (r: &Resolver_1).find_enum_descriptor(scope: protoreflect::FullName, ref: PartialName) -> (protoreflect::EnumDescriptor, Error) {
    let (d, err) = r.find_descriptor(scope, ref)
    if (err == protoregistry::not_found) and r.allow_unresolvable {
        return ((ref.full_name() as filedesc::PlaceholderEnum), nil)
    } else if err == protoregistry::not_found {
        return (nil, errors::new("%q not found", ref.full_name()))
    } else if err != nil {
        return (nil, err)
    }
    let (ed, ok) = try_as<protoreflect::EnumDescriptor>(d)
    if not ok {
        return (nil, errors::new("resolved %q, but it is not an enum", d.full_name()))
    }
    return (ed, nil)
}

function (r: &Resolver_1).find_message_descriptor(scope: protoreflect::FullName, ref: PartialName) -> (protoreflect::MessageDescriptor, Error) {
    let (d, err) = r.find_descriptor(scope, ref)
    if (err == protoregistry::not_found) and r.allow_unresolvable {
        return ((ref.full_name() as filedesc::PlaceholderMessage), nil)
    } else if err == protoregistry::not_found {
        return (nil, errors::new("%q not found", ref.full_name()))
    } else if err != nil {
        return (nil, err)
    }
    let (md, ok) = try_as<protoreflect::MessageDescriptor>(d)
    if not ok {
        return (nil, errors::new("resolved %q, but it is not an message", d.full_name()))
    }
    return (md, nil)
}

// partialName is the partial name. A leading dot means that the name is full,
// otherwise the name is relative to some current scope.
// See google.protobuf.FieldDescriptorProto.type_name.
type PartialName = string

export function (s: PartialName).is_full() -> boolean {
    return (s.length() > 0) and (s[0] == '.')
}

export function (s: PartialName).is_valid() -> boolean {
    if s.is_full() {
        return (s[1..] as protoreflect::FullName).is_valid()
    }
    return (s as protoreflect::FullName).is_valid()
}

const UNKNOWN_PREFIX = "*."

// FullName converts the partial name to a full name on a best-effort basis.
// If relative, it creates an invalid full name, using a "*." prefix
// to indicate that the start of the full name is unknown.
export function (s: PartialName).full_name() -> protoreflect::FullName {
    if s.is_full() {
        return (s[1..] as protoreflect::FullName)
    }
    return ((UNKNOWN_PREFIX + s) as protoreflect::FullName)
}

function unmarshal_default(s: string, fd: protoreflect::FieldDescriptor, allow_unresolvable: boolean) -> (protoreflect::Value, protoreflect::EnumValueDescriptor, Error) {
    let mutable evs: protoreflect::EnumValueDescriptors = nil
    if fd.enum() != nil {
        evs = fd.enum().values()
    }
    let (mutable v, mutable ev, err) = defval::unmarshal(s, fd.kind(), evs, defval::DESCRIPTOR)
    if (err != nil) and allow_unresolvable and (evs != nil) and (s as protoreflect::Name).is_valid() {
        v = protoreflect::value_of_enum(0)
        if evs.len() > 0 {
            v = protoreflect::value_of_enum(evs.get(0).number())
        }
        ev = (fd.enum().full_name().parent().append((s as protoreflect::Name)) as filedesc::PlaceholderEnumValue)
    } else if err != nil {
        return (v, ev, err)
    }
    if not fd.has_presence() {
        return (v, ev, errors::new("cannot be specified with implicit field presence"))
    }
    if (fd.kind() == protoreflect::MESSAGE_KIND) or (fd.kind() == protoreflect::GROUP_KIND) or (fd.cardinality() == protoreflect::REPEATED) {
        return (v, ev, errors::new("cannot be specified on composite types"))
    }
    return (v, ev, nil)
}
