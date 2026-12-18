// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

//x:build go1.19 && !go1.20

module slog

import reflect
import unsafe

type Stringptr = unsafe::Pointer
type Groupptr = unsafe::Pointer

// StringValue returns a new Value for a string.
export function string_value(value: string) -> Value {
    let hdr = (((&value) as unsafe::Pointer) as (&reflect::StringHeader))
    return Value { num: (hdr.len as uint64), any_field: (hdr.data as Stringptr) }
}

function (v: Value).str() -> string {
    let s: string = ""
    let mutable hdr = (((&s) as unsafe::Pointer) as (&reflect::StringHeader))
    hdr.data = (assert_as<Stringptr>(v.any_field) as uintptr)
    hdr.len = (v.num as integer)
    return s
}

// String returns Value's value as a string, formatted like fmt.Sprint. Unlike
// the methods Int64, Float64, and so on, which panic if v is of the
// wrong kind, String never panics.
export function (v: Value).string() -> string {
    {
        let (sp, ok) = try_as<Stringptr>(v.any_field)
        if ok {
            let s: string = ""
            let mutable hdr = (((&s) as unsafe::Pointer) as (&reflect::StringHeader))
            hdr.data = (sp as uintptr)
            hdr.len = (v.num as integer)
            return s
        }
    }
    return (v.append(nil) as string)
}

// GroupValue returns a new Value for a list of Attrs.
// The caller must not subsequently mutate the argument slice.
export function group_value(as_: [Attr]...) -> Value {
    let hdr = (((&as_) as unsafe::Pointer) as (&reflect::SliceHeader))
    return Value { num: (hdr.len as uint64), any_field: (hdr.data as Groupptr) }
}
