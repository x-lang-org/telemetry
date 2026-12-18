// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module testenv

import bytes
import os.exec
import testing

export function test_needs_go(t: &testing::T) {
    needs_go(t)
    let (mutable out, err) = exec::command("go", "version").output()
    out = bytes::trim_space(out)
    if (err != nil) or not bytes::has_prefix(out, ("go version " as [byte])) {
        t.errorf("go version failed - %v: %s", err, out)
    }
}
