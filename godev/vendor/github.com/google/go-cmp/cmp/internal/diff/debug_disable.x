// Copyright 2017, The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

//x:build !cmp_debug

module diff

let mutable debug: Debugger

struct Debugger {
}

export function (self_recv: Debugger).begin(_: integer, _: integer, f: EqualFunc, _: &EditScript, _: &EditScript) -> EqualFunc {
    return f
}

export function (self_recv: Debugger).update() {
}

export function (self_recv: Debugger).finish() {
}
