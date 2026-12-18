// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

//x:build go1.20

module slog

import unsafe

type Stringptr = &byte
type Groupptr = &Attr

// StringValue returns a new Value for a string.
export function string_value(value: string) -> Value {
    return Value { num: (value.length() as uint64), any_field: (unsafe::string_data(value) as Stringptr) }
}

// GroupValue returns a new Value for a list of Attrs.
// The caller must not subsequently mutate the argument slice.
export function group_value(as_: [Attr]...) -> Value {
    return Value { num: (as_.length() as uint64), any_field: (unsafe::slice_data(as_) as Groupptr) }
}

// String returns Value's value as a string, formatted like fmt.Sprint. Unlike
// the methods Int64, Float64, and so on, which panic if v is of the
// wrong kind, String never panics.
export function (v: Value).string() -> string {
    {
        let (sp, ok) = try_as<Stringptr>(v.any_field)
        if ok {
            return unsafe::string(sp, v.num)
        }
    }
    return (v.append(nil) as string)
}

function (v: Value).str() -> string {
    return unsafe::string(assert_as<Stringptr>(v.any_field), v.num)
}
