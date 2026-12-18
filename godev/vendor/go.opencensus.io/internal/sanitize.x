// Copyright 2017, OpenCensus Authors
//
// Licensed under the Apache License, Version 2.0 (the "License");
// you may not use this file except in compliance with the License.
// You may obtain a copy of the License at
//
//     http://www.apache.org/licenses/LICENSE-2.0
//
// Unless required by applicable law or agreed to in writing, software
// distributed under the License is distributed on an "AS IS" BASIS,
// WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
// See the License for the specific language governing permissions and
// limitations under the License.

module internal

import strings
import unicode

const LABEL_KEY_SIZE_LIMIT = 100

// Sanitize returns a string that is trunacated to 100 characters if it's too
// long, and replaces non-alphanumeric characters to underscores.
export function sanitize(mutable s: string) -> string {
    if s.length() == 0 {
        return s
    }
    if s.length() > LABEL_KEY_SIZE_LIMIT {
        s = s[..<LABEL_KEY_SIZE_LIMIT]
    }
    s = strings::map(sanitize_rune, s)
    if unicode::is_digit((s[0] as character)) {
        s = "key_" + s
    }
    if s[0] == '_' {
        s = "key" + s
    }
    return s
}

// converts anything that is not a letter or digit to an underscore
function sanitize_rune(r: character) -> character {
    if unicode::is_letter(r) or unicode::is_digit(r) {
        return r
    }
    return '_'
}
