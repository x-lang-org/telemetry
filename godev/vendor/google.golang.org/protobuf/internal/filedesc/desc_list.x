// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module filedesc

import fmt
import math
import sort
import sync
import "google.golang.org/protobuf/internal/genid"
import "google.golang.org/protobuf/encoding/protowire"
import "google.golang.org/protobuf/internal/descfmt"
import "google.golang.org/protobuf/internal/errors"
import "google.golang.org/protobuf/internal/pragma"
import "google.golang.org/protobuf/reflect/protoreflect"

export type FileImports = [protoreflect::FileImport]

export function (p: &FileImports).len() -> integer {
    return (*p).length()
}

export function (p: &FileImports).get(i: integer) -> protoreflect::FileImport {
    return (*p)[i]
}

export function (p: &FileImports).format(s: fmt::State, r: character) {
    descfmt::format_list(s, r, p)
}

export function (p: &FileImports).proto_internal(_: pragma::DoNotImplement) {
}

export struct Names {
    export list: [protoreflect::Name] `json:"List" xml:"List,xdefault"`,
    once: sync::Once,
    has_field: {protoreflect::Name: integer},
}

export function (p: &Names).len() -> integer {
    return p.list.length()
}

export function (p: &Names).get(i: integer) -> protoreflect::Name {
    return p.list[i]
}

export function (p: &Names).has(s: protoreflect::Name) -> boolean {
    return p.lazy_init().has_field[s] > 0
}

export function (p: &Names).format(s: fmt::State, r: character) {
    descfmt::format_list(s, r, p)
}

export function (p: &Names).proto_internal(_: pragma::DoNotImplement) {
}

function (mutable p: &Names).lazy_init() -> &Names {
    p.once.do(function() {
        if p.list.length() > 0 {
            p.has_field = ({protoreflect::Name: integer})::with_capacity(p.list.length())
            for s in p.list {
                p.has_field[s] = p.has_field[s] + 1
            }
        }
    })
    return p
}

// CheckValid reports any errors with the set of names with an error message
// that completes the sentence: "ranges is invalid because it has ..."
export function (p: &Names).check_valid() -> Error {
    for (s, n) in p.lazy_init().has_field {
        when {
            (n > 1) => {
                return errors::new("duplicate name: %q", s)
            }
            (false and not s.is_valid()) => {
                return errors::new("invalid name: %q", s)
            }
        }
    }
    return nil
}

export struct EnumRanges {
    export list: [[protoreflect::EnumNumber; 2]] `json:"List" xml:"List,xdefault"`,
    once: sync::Once,
    sorted: [[protoreflect::EnumNumber; 2]],
}

export function (p: &EnumRanges).len() -> integer {
    return p.list.length()
}

export function (p: &EnumRanges).get(i: integer) -> [protoreflect::EnumNumber; 2] {
    return p.list[i]
}

export function (p: &EnumRanges).has(n: protoreflect::EnumNumber) -> boolean {
    {
        let mutable ls = p.lazy_init().sorted
        while ls.length() > 0 {
            let i = ls.length() / 2
            {
                let r = (ls[i] as EnumRange)
                when {
                    (n < r.start()) => {
                        ls = ls[..<i]
                    }
                    (n > r.end()) => {
                        ls = ls[i + 1..]
                    }
                    _ => {
                        return true
                    }
                }
            }
        }
    }
    return false
}

export function (p: &EnumRanges).format(s: fmt::State, r: character) {
    descfmt::format_list(s, r, p)
}

export function (p: &EnumRanges).proto_internal(_: pragma::DoNotImplement) {
}

function (mutable p: &EnumRanges).lazy_init() -> &EnumRanges {
    p.once.do(function() {
        p.sorted = p.sorted.extend(p.list)
        sort::slice(p.sorted, function(i: integer, j: integer) -> boolean {
            return p.sorted[i][0] < p.sorted[j][0]
        })
    })
    return p
}

// CheckValid reports any errors with the set of names with an error message
// that completes the sentence: "ranges is invalid because it has ..."
export function (p: &EnumRanges).check_valid() -> Error {
    let mutable rp: EnumRange = ([protoreflect::EnumNumber; 2])::zero()
    for (i, r) in p.lazy_init().sorted {
        let r_1 = (r as EnumRange)
        when {
            not (r_1.start() <= r_1.end()) => {
                return errors::new("invalid range: %v", r_1)
            }
            (not (rp.end() < r_1.start()) and (i > 0)) => {
                return errors::new("overlapping ranges: %v with %v", rp, r_1)
            }
        }
        rp = r_1
    }
    return nil
}

type EnumRange = [protoreflect::EnumNumber; 2]

export function (r: EnumRange).start() -> protoreflect::EnumNumber {
    return r[0]
}

export function (r: EnumRange).end() -> protoreflect::EnumNumber {
    return r[1]
}

export function (r: EnumRange).string() -> string {
    if r.start() == r.end() {
        return fmt::sprintf("%d", r.start())
    }
    return fmt::sprintf("%d to %d", r.start(), r.end())
}

export struct FieldRanges {
    export list: [[protoreflect::FieldNumber; 2]] `json:"List" xml:"List,xdefault"`,
    once: sync::Once,
    sorted: [[protoreflect::FieldNumber; 2]],
}

export function (p: &FieldRanges).len() -> integer {
    return p.list.length()
}

export function (p: &FieldRanges).get(i: integer) -> [protoreflect::FieldNumber; 2] {
    return p.list[i]
}

export function (p: &FieldRanges).has(n: protoreflect::FieldNumber) -> boolean {
    {
        let mutable ls = p.lazy_init().sorted
        while ls.length() > 0 {
            let i = ls.length() / 2
            {
                let r = (ls[i] as FieldRange)
                when {
                    (n < r.start()) => {
                        ls = ls[..<i]
                    }
                    (n > r.end()) => {
                        ls = ls[i + 1..]
                    }
                    _ => {
                        return true
                    }
                }
            }
        }
    }
    return false
}

export function (p: &FieldRanges).format(s: fmt::State, r: character) {
    descfmt::format_list(s, r, p)
}

export function (p: &FieldRanges).proto_internal(_: pragma::DoNotImplement) {
}

function (mutable p: &FieldRanges).lazy_init() -> &FieldRanges {
    p.once.do(function() {
        p.sorted = p.sorted.extend(p.list)
        sort::slice(p.sorted, function(i: integer, j: integer) -> boolean {
            return p.sorted[i][0] < p.sorted[j][0]
        })
    })
    return p
}

// CheckValid reports any errors with the set of ranges with an error message
// that completes the sentence: "ranges is invalid because it has ..."
export function (p: &FieldRanges).check_valid(is_message_set: boolean) -> Error {
    let mutable rp: FieldRange = ([protoreflect::FieldNumber; 2])::zero()
    for (i, r) in p.lazy_init().sorted {
        let r_1 = (r as FieldRange)
        when {
            not is_valid_field_number(r_1.start(), is_message_set) => {
                return errors::new("invalid field number: %d", r_1.start())
            }
            not is_valid_field_number(r_1.end(), is_message_set) => {
                return errors::new("invalid field number: %d", r_1.end())
            }
            not (r_1.start() <= r_1.end()) => {
                return errors::new("invalid range: %v", r_1)
            }
            (not (rp.end() < r_1.start()) and (i > 0)) => {
                return errors::new("overlapping ranges: %v with %v", rp, r_1)
            }
        }
        rp = r_1
    }
    return nil
}

// isValidFieldNumber reports whether the field number is valid.
// Unlike the FieldNumber.IsValid method, it allows ranges that cover the
// reserved number range.
function is_valid_field_number(n: protoreflect::FieldNumber, is_message_set: boolean) -> boolean {
    return (protowire::MIN_VALID_NUMBER <= n) and ((n <= protowire::MAX_VALID_NUMBER) or is_message_set)
}

// CheckOverlap reports an error if p and q overlap.
export function (p: &FieldRanges).check_overlap(q: &FieldRanges) -> Error {
    let rps = p.lazy_init().sorted
    let rqs = q.lazy_init().sorted
    {
        let (mutable pi, mutable qi) = (0, 0)
        while (pi < rps.length()) and (qi < rqs.length()) {
            let rp = (rps[pi] as FieldRange)
            let rq = (rqs[qi] as FieldRange)
            if not ((rp.end() < rq.start()) or (rq.end() < rp.start())) {
                return errors::new("overlapping ranges: %v with %v", rp, rq)
            }
            if rp.start() < rq.start() {
                pi += 1
            } else {
                qi += 1
            }
        }
    }
    return nil
}

type FieldRange = [protoreflect::FieldNumber; 2]

export function (r: FieldRange).start() -> protoreflect::FieldNumber {
    return r[0]
}

export function (r: FieldRange).end() -> protoreflect::FieldNumber {
    return r[1] - 1
}

export function (r: FieldRange).string() -> string {
    if r.start() == r.end() {
        return fmt::sprintf("%d", r.start())
    }
    return fmt::sprintf("%d to %d", r.start(), r.end())
}

export struct FieldNumbers {
    export list: [protoreflect::FieldNumber] `json:"List" xml:"List,xdefault"`,
    once: sync::Once,
    has_field: {protoreflect::FieldNumber: struct {}},
}

export function (p: &FieldNumbers).len() -> integer {
    return p.list.length()
}

export function (p: &FieldNumbers).get(i: integer) -> protoreflect::FieldNumber {
    return p.list[i]
}

export function (mutable p: &FieldNumbers).has(n: protoreflect::FieldNumber) -> boolean {
    p.once.do(function() {
        if p.list.length() > 0 {
            p.has_field = ({protoreflect::FieldNumber: struct {}})::with_capacity(p.list.length())
            for n_1 in p.list {
                p.has_field[n_1] = struct {} {}
            }
        }
    })
    let (_, ok) = p.has_field[n]
    return ok
}

export function (p: &FieldNumbers).format(s: fmt::State, r: character) {
    descfmt::format_list(s, r, p)
}

export function (p: &FieldNumbers).proto_internal(_: pragma::DoNotImplement) {
}

export struct OneofFields {
    export list: [protoreflect::FieldDescriptor] `json:"List" xml:"List,xdefault"`,
    once: sync::Once,
    by_name_field: {protoreflect::Name: protoreflect::FieldDescriptor},
    by_json: {string: protoreflect::FieldDescriptor},
    by_text: {string: protoreflect::FieldDescriptor},
    by_num: {protoreflect::FieldNumber: protoreflect::FieldDescriptor},
}

export function (p: &OneofFields).len() -> integer {
    return p.list.length()
}

export function (p: &OneofFields).get(i: integer) -> protoreflect::FieldDescriptor {
    return p.list[i]
}

export function (p: &OneofFields).by_name(s: protoreflect::Name) -> protoreflect::FieldDescriptor {
    return p.lazy_init().by_name_field[s]
}

export function (p: &OneofFields).by_json_name(s: string) -> protoreflect::FieldDescriptor {
    return p.lazy_init().by_json[s]
}

export function (p: &OneofFields).by_text_name(s: string) -> protoreflect::FieldDescriptor {
    return p.lazy_init().by_text[s]
}

export function (p: &OneofFields).by_number(n: protoreflect::FieldNumber) -> protoreflect::FieldDescriptor {
    return p.lazy_init().by_num[n]
}

export function (p: &OneofFields).format(s: fmt::State, r: character) {
    descfmt::format_list(s, r, p)
}

export function (p: &OneofFields).proto_internal(_: pragma::DoNotImplement) {
}

function (mutable p: &OneofFields).lazy_init() -> &OneofFields {
    p.once.do(function() {
        if p.list.length() > 0 {
            p.by_name_field = ({protoreflect::Name: protoreflect::FieldDescriptor})::with_capacity(p.list.length())
            p.by_json = ({string: protoreflect::FieldDescriptor})::with_capacity(p.list.length())
            p.by_text = ({string: protoreflect::FieldDescriptor})::with_capacity(p.list.length())
            p.by_num = ({protoreflect::FieldNumber: protoreflect::FieldDescriptor})::with_capacity(p.list.length())
            for f in p.list {
                p.by_name_field[f.name()] = f
                p.by_json[f.json_name()] = f
                p.by_text[f.text_name()] = f
                p.by_num[f.number()] = f
            }
        }
    })
    return p
}

export struct SourceLocations {
    export list: [protoreflect::SourceLocation] `json:"List" xml:"List,xdefault"`,
    export file: protoreflect::FileDescriptor `json:"File" xml:"File,xdefault"`,
    once: sync::Once,
    by_path_field: {PathKey: integer},
}

export function (p: &SourceLocations).len() -> integer {
    return p.list.length()
}

export function (p: &SourceLocations).get(i: integer) -> protoreflect::SourceLocation {
    return p.lazy_init().list[i]
}

function (p: &SourceLocations).by_key(k: PathKey) -> protoreflect::SourceLocation {
    {
        let (i, ok) = p.lazy_init().by_path_field[k]
        if ok {
            return p.list[i]
        }
    }
    return protoreflect::SourceLocation {}
}

export function (p: &SourceLocations).by_path(path: protoreflect::SourcePath) -> protoreflect::SourceLocation {
    return p.by_key(new_path_key(path))
}

export function (p: &SourceLocations).by_descriptor(mutable desc: protoreflect::Descriptor) -> protoreflect::SourceLocation {
    if (p.file != nil) and (desc != nil) and (p.file != desc.parent_file()) {
        return protoreflect::SourceLocation {}
    }
    let path_arr: [int32; 16] = ([int32; 16])::zero()
    let mutable path = path_arr[..<0]
    loop {
        when desc is {
            protoreflect::FileDescriptor => {
                {
                    let (mutable i, mutable j) = (0, path.length() - 1)
                    while i < j {
                        (path[i], path[j]) = (path[j], path[i])
                        (i, j) = (i + 1, j - 1)
                    }
                }
                return p.by_key(new_path_key(path))
            }
            protoreflect::MessageDescriptor => {
                path = path.appending((desc.index() as int32))
                desc = desc.parent()
                when desc is {
                    protoreflect::FileDescriptor => {
                        path = path.appending((genid::FILE_DESCRIPTOR_PROTO_MESSAGE_TYPE_FIELD_NUMBER as int32))
                    }
                    protoreflect::MessageDescriptor => {
                        path = path.appending((genid::DESCRIPTOR_PROTO_NESTED_TYPE_FIELD_NUMBER as int32))
                    }
                    _ => {
                        return protoreflect::SourceLocation {}
                    }
                }
            }
            protoreflect::FieldDescriptor => {
                let is_extension = assert_as<protoreflect::FieldDescriptor>(desc).is_extension()
                path = path.appending((desc.index() as int32))
                desc = desc.parent()
                if is_extension {
                    when desc is {
                        protoreflect::FileDescriptor => {
                            path = path.appending((genid::FILE_DESCRIPTOR_PROTO_EXTENSION_FIELD_NUMBER as int32))
                        }
                        protoreflect::MessageDescriptor => {
                            path = path.appending((genid::DESCRIPTOR_PROTO_EXTENSION_FIELD_NUMBER as int32))
                        }
                        _ => {
                            return protoreflect::SourceLocation {}
                        }
                    }
                } else {
                    when desc is {
                        protoreflect::MessageDescriptor => {
                            path = path.appending((genid::DESCRIPTOR_PROTO_FIELD_FIELD_NUMBER as int32))
                        }
                        _ => {
                            return protoreflect::SourceLocation {}
                        }
                    }
                }
            }
            protoreflect::OneofDescriptor => {
                path = path.appending((desc.index() as int32))
                desc = desc.parent()
                when desc is {
                    protoreflect::MessageDescriptor => {
                        path = path.appending((genid::DESCRIPTOR_PROTO_ONEOF_DECL_FIELD_NUMBER as int32))
                    }
                    _ => {
                        return protoreflect::SourceLocation {}
                    }
                }
            }
            protoreflect::EnumDescriptor => {
                path = path.appending((desc.index() as int32))
                desc = desc.parent()
                when desc is {
                    protoreflect::FileDescriptor => {
                        path = path.appending((genid::FILE_DESCRIPTOR_PROTO_ENUM_TYPE_FIELD_NUMBER as int32))
                    }
                    protoreflect::MessageDescriptor => {
                        path = path.appending((genid::DESCRIPTOR_PROTO_ENUM_TYPE_FIELD_NUMBER as int32))
                    }
                    _ => {
                        return protoreflect::SourceLocation {}
                    }
                }
            }
            protoreflect::EnumValueDescriptor => {
                path = path.appending((desc.index() as int32))
                desc = desc.parent()
                when desc is {
                    protoreflect::EnumDescriptor => {
                        path = path.appending((genid::ENUM_DESCRIPTOR_PROTO_VALUE_FIELD_NUMBER as int32))
                    }
                    _ => {
                        return protoreflect::SourceLocation {}
                    }
                }
            }
            protoreflect::ServiceDescriptor => {
                path = path.appending((desc.index() as int32))
                desc = desc.parent()
                when desc is {
                    protoreflect::FileDescriptor => {
                        path = path.appending((genid::FILE_DESCRIPTOR_PROTO_SERVICE_FIELD_NUMBER as int32))
                    }
                    _ => {
                        return protoreflect::SourceLocation {}
                    }
                }
            }
            protoreflect::MethodDescriptor => {
                path = path.appending((desc.index() as int32))
                desc = desc.parent()
                when desc is {
                    protoreflect::ServiceDescriptor => {
                        path = path.appending((genid::SERVICE_DESCRIPTOR_PROTO_METHOD_FIELD_NUMBER as int32))
                    }
                    _ => {
                        return protoreflect::SourceLocation {}
                    }
                }
            }
            _ => {
                return protoreflect::SourceLocation {}
            }
        }
    }
}

function (mutable p: &SourceLocations).lazy_init() -> &SourceLocations {
    p.once.do(function() {
        if p.list.length() > 0 {
            let mutable path_idxs = ({PathKey: [integer]})::with_capacity(p.list.length())
            for (i, l) in p.list {
                let k = new_path_key(l.path)
                path_idxs[k] = path_idxs[k].appending(i)
            }
            p.by_path_field = ({PathKey: integer})::with_capacity(p.list.length())
            for (k_1, idxs) in path_idxs {
                {
                    let mutable i_1 = 0
                    while i_1 < (idxs.length() - 1) {
                        p.list[idxs[i_1]].next = idxs[i_1 + 1]
                        i_1 += 1
                    }
                }
                p.list[idxs[idxs.length() - 1]].next = 0
                p.by_path_field[k_1] = idxs[0]
            }
        }
    })
    return p
}

export function (p: &SourceLocations).proto_internal(_: pragma::DoNotImplement) {
}

// pathKey is a comparable representation of protoreflect.SourcePath.
struct PathKey {
    arr: [uint8; 16],
    str: string,
}

function new_path_key(p: protoreflect::SourcePath) -> PathKey {
    let mutable k: PathKey = PathKey {}
    _ = k
    if p.length() < k.arr.length() {
        for (i, ps) in p {
            if (ps < 0) or (math::MAX_UINT8 <= ps) {
                return PathKey { str: p.string() }
            }
            k.arr[i] = (ps as uint8)
        }
        k.arr[k.arr.length() - 1] = (p.length() as uint8)
        return k
    }
    return PathKey { str: p.string() }
}
