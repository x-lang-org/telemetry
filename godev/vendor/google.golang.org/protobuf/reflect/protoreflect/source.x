// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module protoreflect

import strconv

// SourceLocations is a list of source locations.
export interface SourceLocations extends DoNotImplement {
    function len() -> integer
    function get(integer) -> SourceLocation
    function by_path(path: SourcePath) -> SourceLocation
    function by_descriptor(desc: Descriptor) -> SourceLocation
}

// SourceLocation describes a source location and
// corresponds with the google.protobuf.SourceCodeInfo.Location message.
export struct SourceLocation {
    export path: SourcePath `json:"Path" xml:"Path,xdefault"`,
    export start_line: integer `json:"StartLine" xml:"StartLine,xdefault"`,
    export start_column: integer `json:"StartColumn" xml:"StartColumn,xdefault"`,
    export end_line: integer `json:"EndLine" xml:"EndLine,xdefault"`,
    export end_column: integer `json:"EndColumn" xml:"EndColumn,xdefault"`,
    export leading_detached_comments: [string] `json:"LeadingDetachedComments" xml:"LeadingDetachedComments,xdefault"`,
    export leading_comments: string `json:"LeadingComments" xml:"LeadingComments,xdefault"`,
    export trailing_comments: string `json:"TrailingComments" xml:"TrailingComments,xdefault"`,
    export next: integer `json:"Next" xml:"Next,xdefault"`,
}

// SourcePath identifies part of a file descriptor for a source location.
// The SourcePath is a sequence of either field numbers or indexes into
// a repeated field that form a path starting from the root file descriptor.
//
// See google.protobuf.SourceCodeInfo.Location.path.
export type SourcePath = [int32]

// Equal reports whether p1 equals p2.
export function (p1: SourcePath).equal(p2: SourcePath) -> boolean {
    if p1.length() != p2.length() {
        return false
    }
    for i in 0..<p1.length() {
        if p1[i] != p2[i] {
            return false
        }
    }
    return true
}

// String formats the path in a humanly readable manner.
// The output is guaranteed to be deterministic,
// making it suitable for use as a key into a Go map.
// It is not guaranteed to be stable as the exact output could change
// in a future version of this module.
//
// Example output:
//
//	.message_type[6].nested_type[15].field[3]
export function (p: SourcePath).string() -> string {
    let mutable b = p.append_file_descriptor_proto(nil)
    for i in p {
        b = b.appending('.')
        b = strconv::append_int(b, (i as int64), 10)
    }
    return (b as string)
}

type AppendFunc = (&SourcePath, [byte]) -> [byte]

function (p: &SourcePath).append_singular_field(mutable b: [byte], name: string, f: AppendFunc) -> [byte] {
    if (*p).length() == 0 {
        return b
    }
    b = b.appending('.')
    b = b.extend(name)
    *p = (*p)[1..]
    if f != nil {
        b = f(p, b)
    }
    return b
}

function (p: &SourcePath).append_repeated_field(mutable b: [byte], name: string, f: AppendFunc) -> [byte] {
    b = p.append_singular_field(b, name, nil)
    if ((*p).length() == 0) or ((*p)[0] < 0) {
        return b
    }
    b = b.appending('[')
    b = strconv::append_uint(b, ((*p)[0] as uint64), 10)
    b = b.appending(']')
    *p = (*p)[1..]
    if f != nil {
        b = f(p, b)
    }
    return b
}
