// Copyright 2022 The Go Authors.  All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

//x:build (js && wasm) || wasip1 || plan9

module mmap

import io
import os

// mmapFile on other systems doesn't mmap the file. It just reads everything.
function mmap_file(f: &os::File) -> (&Data, Error) {
    let (b, err) = io::read_all(f)
    if err != nil {
        return (nil, err)
    }
    return (&Data { f: f, data: b, windows: nil }, nil)
}

function munmap_file(_: &Data) -> Error {
    return nil
}
