// Copyright 2017, The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module cmp

import reflect
import unsafe

// retrieveUnexportedField uses unsafe to forcibly retrieve any field from
// a struct such that the value has read-write permissions.
//
// The parent struct, v, must be addressable, while f must be a StructField
// describing the field to retrieve. If addr is false,
// then the returned value will be shallowed copied to be non-addressable.
function retrieve_unexported_field(v: reflect::Value, f: reflect::StructField, addr: boolean) -> reflect::Value {
    let ve = reflect::new_at(f.type, ((((v.unsafe_addr() as unsafe::Pointer) as uintptr) + f.offset) as unsafe::Pointer)).elem()
    if not addr {
        if (ve.kind() == reflect::INTERFACE) and ve.is_nil() {
            return reflect::zero(f.type)
        }
        return reflect::value_of(ve.interface()).convert(f.type)
    }
    return ve
}
