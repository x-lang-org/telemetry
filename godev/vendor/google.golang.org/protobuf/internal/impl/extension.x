// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module impl

import reflect
import sync
import sync.atomic
import "google.golang.org/protobuf/reflect/protoreflect"
import "google.golang.org/protobuf/runtime/protoiface"

// ExtensionInfo implements ExtensionType.
//
// This type contains a number of exported fields for legacy compatibility.
// The only non-deprecated use of this type is through the methods of the
// ExtensionType interface.
export struct ExtensionInfo {
    init: uint32,
    mu: sync::Mutex,
    go_type: reflect::Type,
    desc: ExtensionTypeDescriptor,
    conv: Converter,
    info: &ExtensionFieldInfo,
    export extended_type: protoiface::MessageV1 `json:"ExtendedType" xml:"ExtendedType,xdefault"`,
    export extension_type: any `json:"ExtensionType" xml:"ExtensionType,xdefault"`,
    export field: int32 `json:"Field" xml:"Field,xdefault"`,
    export name: string `json:"Name" xml:"Name,xdefault"`,
    export tag: string `json:"Tag" xml:"Tag,xdefault"`,
    export filename: string `json:"Filename" xml:"Filename,xdefault"`,
}

// Stages of initialization: See the ExtensionInfo.init field.
const EXTENSION_INFO_UNINITIALIZED = 0
const EXTENSION_INFO_DESC_INIT = 1
const EXTENSION_INFO_FULL_INIT = 2

export function init_extension_info(mutable xi: &ExtensionInfo, xd: protoreflect::ExtensionDescriptor, go_type: reflect::Type) {
    xi.go_type = go_type
    xi.desc = ExtensionTypeDescriptor { ExtensionDescriptor: xd, xi: xi }
    xi.init = EXTENSION_INFO_DESC_INIT
}

export function (xi: &ExtensionInfo).new() -> protoreflect::Value {
    return xi.lazy_init().new()
}

export function (xi: &ExtensionInfo).zero() -> protoreflect::Value {
    return xi.lazy_init().zero()
}

export function (xi: &ExtensionInfo).value_of(v: any) -> protoreflect::Value {
    return xi.lazy_init().pb_value_of(reflect::value_of(v))
}

export function (xi: &ExtensionInfo).interface_of(v: protoreflect::Value) -> any {
    return xi.lazy_init().go_value_of(v).interface()
}

export function (xi: &ExtensionInfo).is_valid_value(v: protoreflect::Value) -> boolean {
    return xi.lazy_init().is_valid_pb(v)
}

export function (xi: &ExtensionInfo).is_valid_interface(v: any) -> boolean {
    return xi.lazy_init().is_valid_go(reflect::value_of(v))
}

export function (xi: &ExtensionInfo).type_descriptor() -> protoreflect::ExtensionTypeDescriptor {
    if atomic::load_uint32(&xi.init) < EXTENSION_INFO_DESC_INIT {
        xi.lazy_init_slow()
    }
    return &xi.desc
}

function (xi: &ExtensionInfo).lazy_init() -> Converter {
    if atomic::load_uint32(&xi.init) < EXTENSION_INFO_FULL_INIT {
        xi.lazy_init_slow()
    }
    return xi.conv
}

function (mutable xi: &ExtensionInfo).lazy_init_slow() {
    xi.mu.lock()
    defer xi.mu.unlock()
    if xi.init == EXTENSION_INFO_FULL_INIT {
        return
    }
    defer atomic::store_uint32(&xi.init, EXTENSION_INFO_FULL_INIT)
    if xi.desc.ExtensionDescriptor == nil {
        xi.init_from_legacy()
    }
    if not xi.desc.ExtensionDescriptor.is_placeholder() {
        if xi.extension_type == nil {
            xi.init_to_legacy()
        }
        xi.conv = new_converter(xi.go_type, xi.desc.ExtensionDescriptor)
        xi.info = make_extension_field_info(xi.desc.ExtensionDescriptor)
        xi.info.validation = new_validation_info(xi.desc.ExtensionDescriptor, xi.go_type)
    }
}

struct ExtensionTypeDescriptor {
    export protoreflect::ExtensionDescriptor,
    xi: &ExtensionInfo,
}

export function (xtd: &ExtensionTypeDescriptor).type() -> protoreflect::ExtensionType {
    return xtd.xi
}

export function (xtd: &ExtensionTypeDescriptor).descriptor() -> protoreflect::ExtensionDescriptor {
    return xtd.ExtensionDescriptor
}
