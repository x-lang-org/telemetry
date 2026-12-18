// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module protoreflect

import unsafe
import "google.golang.org/protobuf/internal/pragma"

struct IfaceHeader {
    _: [any; 0],
    export type: unsafe::Pointer `json:"Type" xml:"Type,xdefault"`,
    export data: unsafe::Pointer `json:"Data" xml:"Data,xdefault"`,
}

let nil_type = type_of(nil)
let bool_type = type_of(*new(boolean))
let int32_type = type_of(*new(int32))
let int64_type = type_of(*new(int64))
let uint32_type = type_of(*new(uint32))
let uint64_type = type_of(*new(uint64))
let float32_type = type_of(*new(float32))
let float64_type = type_of(*new(float))
let string_type = type_of(*new(string))
let bytes_type = type_of(*(function() -> &[byte] { let mutable v: [byte] = nil; return &v })())
let enum_type = type_of(*new(EnumNumber))

// typeOf returns a pointer to the Go type information.
// The pointer is comparable and equal if and only if the types are identical.
function type_of(t: any) -> unsafe::Pointer {
    return (((&t) as unsafe::Pointer) as (&IfaceHeader)).type
}

// value is a union where only one type can be represented at a time.
// The struct is 24B large on 64-bit systems and requires the minimum storage
// necessary to represent each possible type.
//
// The Go GC needs to be able to scan variables containing pointers.
// As such, pointers and non-pointers cannot be intermixed.
struct Value_1 {
    export pragma::DoNotCompare,
    typ: unsafe::Pointer,
    ptr: unsafe::Pointer,
    num: uint64,
}

function value_of_string_1(v: string) -> Value {
    return Value { typ: string_type, ptr: (unsafe::string_data(v) as unsafe::Pointer), num: (v.length() as uint64) }
}

function value_of_bytes_1(v: [byte]) -> Value {
    return Value { typ: bytes_type, ptr: (unsafe::slice_data(v) as unsafe::Pointer), num: (v.length() as uint64) }
}

function value_of_iface(v: any) -> Value {
    let p = (((&v) as unsafe::Pointer) as (&IfaceHeader))
    return Value { typ: p.type, ptr: p.data }
}

function (v: Value).get_string() -> string {
    return unsafe::string((v.ptr as (&byte)), v.num)
}

function (v: Value).get_bytes() -> [byte] {
    return unsafe::slice((v.ptr as (&byte)), v.num)
}

function (v: Value).get_iface() -> any {
    let mutable x: any = nil
    _ = x
    *(((&x) as unsafe::Pointer) as (&IfaceHeader)) = IfaceHeader { type: v.typ, data: v.ptr }
    return x
}
