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
//

module tag

// Key represents a tag key.
export struct Key {
    name_field: string,
}

// NewKey creates or retrieves a string key identified by name.
// Calling NewKey more than once with the same name returns the same key.
export function new_key(name: string) -> (Key, Error) {
    if not check_key_name(name) {
        return (Key {}, err_invalid_key_name)
    }
    return (Key { name_field: name }, nil)
}

// MustNewKey returns a key with the given name, and panics if name is an invalid key name.
export function must_new_key(name: string) -> Key {
    let (k, err) = new_key(name)
    if err != nil {
        panic(err)
    }
    return k
}

// Name returns the name of the key.
export function (k: Key).name() -> string {
    return k.name_field
}
