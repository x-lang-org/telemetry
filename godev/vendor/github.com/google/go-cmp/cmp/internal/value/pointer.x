// Copyright 2018, The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module value

import reflect
import unsafe

// Pointer is an opaque typed pointer and is guaranteed to be comparable.
export struct Pointer {
    p: unsafe::Pointer,
    t: reflect::Type,
}

// PointerOf returns a Pointer from v, which must be a
// reflect.Ptr, reflect.Slice, or reflect.Map.
export function pointer_of(v: reflect::Value) -> Pointer {
    return Pointer { p: (v.pointer() as unsafe::Pointer), t: v.type() }
}

// IsNil reports whether the pointer is nil.
export function (p: Pointer).is_nil() -> boolean {
    return p.p == nil
}

// Uintptr returns the pointer as a uintptr.
export function (p: Pointer).uintptr() -> uintptr {
    return (p.p as uintptr)
}
