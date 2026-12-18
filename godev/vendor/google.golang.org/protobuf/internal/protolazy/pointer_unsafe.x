// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module protolazy

import sync.atomic
import unsafe

function atomic_load_index(p: &&[IndexEntry]) -> &[IndexEntry] {
    return (atomic::load_pointer(((p as unsafe::Pointer) as (&unsafe::Pointer))) as (&[IndexEntry]))
}

function atomic_store_index(p: &&[IndexEntry], v: &[IndexEntry]) {
    atomic::store_pointer(((p as unsafe::Pointer) as (&unsafe::Pointer)), (v as unsafe::Pointer))
}
