// Copyright 2016 Google LLC
//
// Licensed under the Apache License, Version 2.0 (the "License");
// you may not use this file except in compliance with the License.
// You may obtain a copy of the License at
//
//      http://www.apache.org/licenses/LICENSE-2.0
//
// Unless required by applicable law or agreed to in writing, software
// distributed under the License is distributed on an "AS IS" BASIS,
// WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
// See the License for the specific language governing permissions and
// limitations under the License.

//x:generate ./update_version.sh

// Package version contains version information for Google Cloud Client
// Libraries for Go, as reported in request headers.

module version

import runtime
import strings
import unicode

// Repo is the current version of the client libraries in this
// repo. It should be a date in YYYYMMDD format.
export const REPO = "20201104"

// Go returns the Go runtime version. The returned string
// has no whitespace.
export function go() -> string {
    return go_version
}

let go_version = go_ver(runtime::version())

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
