// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module uritemplates

// Expand parses then expands a URI template with a set of values to produce
// the resultant URI. Two forms of the result are returned: one with all the
// elements escaped, and one with the elements unescaped.
export function expand(path: string, values: {string: string}) -> (string, string, Error) {
    let mutable escaped: string = ""
    _ = escaped
    let mutable unescaped: string = ""
    _ = unescaped
    let mutable err: Error = nil
    _ = err
    let (template, _tmp) = parse(path)
    err = _tmp
    if err != nil {
        return ("", "", err)
    }
    (escaped, unescaped) = template.expand(values)
    return (escaped, unescaped, nil)
}
