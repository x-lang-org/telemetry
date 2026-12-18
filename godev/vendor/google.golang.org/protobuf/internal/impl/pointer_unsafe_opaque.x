// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module impl

import sync.atomic
import unsafe

export function (p: Pointer_1).atomic_get_pointer() -> Pointer_1 {
    return Pointer_1 { p: atomic::load_pointer((p.p as (&unsafe::Pointer))) }
}

export function (p: Pointer_1).atomic_set_pointer(v: Pointer_1) {
    atomic::store_pointer((p.p as (&unsafe::Pointer)), v.p)
}

export function (p: Pointer_1).atomic_set_nil_pointer() {
    atomic::store_pointer((p.p as (&unsafe::Pointer)), (nil as unsafe::Pointer))
}

export function (p: Pointer_1).atomic_set_pointer_if_nil(v: Pointer_1) -> Pointer_1 {
    if atomic::compare_and_swap_pointer((p.p as (&unsafe::Pointer)), (nil as unsafe::Pointer), v.p) {
        return v
    }
    return Pointer_1 { p: atomic::load_pointer((p.p as (&unsafe::Pointer))) }
}

struct AtomicV1MessageInfo {
    p: Pointer,
}

export function (mi: &AtomicV1MessageInfo).get() -> Pointer {
    return (atomic::load_pointer(((&mi.p) as (&unsafe::Pointer))) as Pointer)
}

export function (mi: &AtomicV1MessageInfo).set_if_nil(p: Pointer) -> Pointer {
    if atomic::compare_and_swap_pointer(((&mi.p) as (&unsafe::Pointer)), nil, (p as unsafe::Pointer)) {
        return p
    }
    return mi.get()
}
