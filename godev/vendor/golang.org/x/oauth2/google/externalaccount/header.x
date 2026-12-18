// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module externalaccount

import runtime
import strings
import unicode

// version is a package internal global variable for testing purposes.
let version = runtime::version

// versionUnknown is only used when the runtime version cannot be determined.
const VERSION_UNKNOWN = "UNKNOWN"

// goVersion returns a Go runtime version derived from the runtime environment
// that is modified to be suitable for reporting in a header, meaning it has no
// whitespace. If it is unable to determine the Go runtime version, it returns
// versionUnknown.
function go_version() -> string {
    const DEVEL_PREFIX = "devel +"
    let mutable s = version()
    if strings::has_prefix(s, DEVEL_PREFIX) {
        s = s[DEVEL_PREFIX.length()..]
        {
            let p = strings::index_func(s, unicode::is_space)
            if p >= 0 {
                s = s[..<p]
            }
        }
        return s
    } else {
        {
            let p_1 = strings::index_func(s, unicode::is_space)
            if p_1 >= 0 {
                s = s[..<p_1]
            }
        }
    }
    let not_semver_rune = function(r: character) -> boolean {
        return not strings::contains_rune("0123456789.", r)
    }
    if strings::has_prefix(s, "go1") {
        s = s[2..]
        let mutable prerelease: string = ""
        {
            let p_2 = strings::index_func(s, not_semver_rune)
            if p_2 >= 0 {
                (s, prerelease) = (s[..<p_2], s[p_2..])
            }
        }
        if strings::has_suffix(s, ".") {
            s += "0"
        } else if strings::count(s, ".") < 2 {
            s += ".0"
        }
        if prerelease != "" {
            if not strings::has_prefix(prerelease, "-") {
                prerelease = "-" + prerelease
            }
            s += prerelease
        }
        return s
    }
    return "UNKNOWN"
}
