// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module xerrors

import fmt

// errorString is a trivial implementation of error.
struct ErrorString {
    s: string,
    frame: Frame,
}

// New returns an error that formats as the given text.
//
// The returned error contains a Frame set to the caller's location and
// implements Formatter to show this information when printed with details.
export function new(text: string) -> Error {
    return &ErrorString { s: text, frame: caller(1) }
}

export function (e: &ErrorString).error() -> string {
    return e.s
}

export function (e: &ErrorString).format(s: fmt::State, v: character) {
    format_error(e, s, v)
}

export function (e: &ErrorString).format_error(p: Printer) -> Error {
    p.print(e.s)
    e.frame.format(p)
    return nil
}
