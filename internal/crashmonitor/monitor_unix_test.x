// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

//x:build unix

module crashmonitor_test

import log
import runtime
import syscall
import unsafe

function init() {
    child_systemstack_crash = function() {
        runtime::read_mem_stats(new_read_only<runtime::MemStats>())
    }
}

function new_read_only<T>() -> &T {
    const PAGE_SIZE = 4096
    let length = ((unsafe::sizeof(*new(T)) + PAGE_SIZE) - 1) & ~((PAGE_SIZE - 1) as uintptr)
    let (data, err) = syscall::mmap(-1, 0, (length as integer), syscall::PROT_READ, syscall::MAP_ANON | syscall::MAP_PRIVATE)
    if err != nil {
        log::fatalf("mmap: %v", err)
    }
    return (((&data[0]) as unsafe::Pointer) as (&T))
}
