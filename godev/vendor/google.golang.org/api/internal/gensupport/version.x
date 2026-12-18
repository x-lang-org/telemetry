// Copyright 2020 Google LLC. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module gensupport

import runtime
import strings
import unicode

// GoVersion returns the Go runtime version. The returned string
// has no whitespace.
export function go_version() -> string {
    return go_version_1
}

let go_version_1 = go_ver(runtime::version())

const DEVEL_PREFIX = "devel +"

function go_ver(mutable s: string) -> string {
    if strings::has_prefix(s, DEVEL_PREFIX) {
        s = s[DEVEL_PREFIX.length()..]
        {
            let p = strings::index_func(s, unicode::is_space)
            if p >= 0 {
                s = s[..<p]
            }
        }
        return s
    }
    if strings::has_prefix(s, "go1") {
        s = s[2..]
        let mutable prerelease: string = ""
        {
            let p_1 = strings::index_func(s, not_semver_rune)
            if p_1 >= 0 {
                (s, prerelease) = (s[..<p_1], s[p_1..])
            }
        }
        if strings::has_suffix(s, ".") {
            s += "0"
        } else if strings::count(s, ".") < 2 {
            s += ".0"
        }
        if prerelease != "" {
            s += "-" + prerelease
        }
        return s
    }
    return ""
}

function not_semver_rune(r: character) -> boolean {
    return not strings::contains_rune("0123456789.", r)
}
