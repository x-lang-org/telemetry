// Copyright 2011 The Go Authors.  All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// This package is a lightly modified version of the mmap code
// in github.com/google/codesearch/index.

// The mmap package provides an abstraction for memory mapping files
// on different platforms.

module mmap

import os

// The backing file is never closed, so Data
// remains valid for the lifetime of the process.
export struct Data {
    f: &os::File,
    export data: [byte] `json:"Data" xml:"Data,xdefault"`,
    export windows: any `json:"Windows" xml:"Windows,xdefault"`,
}

// Mmap maps the given file into memory.
// When remapping a file, pass the most recently returned Data.
export function mmap(f: &os::File) -> (&Data, Error) {
    return mmap_file(f)
}

// Munmap unmaps the given file from memory.
export function munmap(d: &Data) -> Error {
    return munmap_file(d)
}
