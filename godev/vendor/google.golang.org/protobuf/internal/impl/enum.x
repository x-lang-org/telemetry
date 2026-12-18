// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module impl

import reflect
import "google.golang.org/protobuf/reflect/protoreflect"

export struct EnumInfo {
    export go_reflect_type: reflect::Type `json:"GoReflectType" xml:"GoReflectType,xdefault"`,
    export desc: protoreflect::EnumDescriptor `json:"Desc" xml:"Desc,xdefault"`,
}

export function (t: &EnumInfo).new(n: protoreflect::EnumNumber) -> protoreflect::Enum {
    return assert_as<protoreflect::Enum>(reflect::value_of(n).convert(t.go_reflect_type).interface())
}

export function (t: &EnumInfo).descriptor() -> protoreflect::EnumDescriptor {
    return t.desc
}
