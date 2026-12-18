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

module tag

import errors

const MAX_KEY_LENGTH = 255
// valid are restricted to US-ASCII subset (range 0x20 (' ') to 0x7e ('~')).
const VALID_KEY_VALUE_MIN = 32
const VALID_KEY_VALUE_MAX = 126

let err_invalid_key_name = errors::new("invalid key name: only ASCII characters accepted; max length must be 255 characters")
let err_invalid_value = errors::new("invalid value: only ASCII characters accepted; max length must be 255 characters")

function check_key_name(name: string) -> boolean {
    if name.length() == 0 {
        return false
    }
    if name.length() > MAX_KEY_LENGTH {
        return false
    }
    return is_ascii(name)
}

function is_ascii(s: string) -> boolean {
    for c in s {
        if (c < VALID_KEY_VALUE_MIN) or (c > VALID_KEY_VALUE_MAX) {
            return false
        }
    }
    return true
}

function check_value(v: string) -> boolean {
    if v.length() > MAX_KEY_LENGTH {
        return false
    }
    return is_ascii(v)
}
