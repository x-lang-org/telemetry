/*
 *
 * Copyright 2020 gRPC authors.
 *
 * Licensed under the Apache License, Version 2.0 (the "License");
 * you may not use this file except in compliance with the License.
 * You may obtain a copy of the License at
 *
 *     http://www.apache.org/licenses/LICENSE-2.0
 *
 * Unless required by applicable law or agreed to in writing, software
 * distributed under the License is distributed on an "AS IS" BASIS,
 * WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
 * See the License for the specific language governing permissions and
 * limitations under the License.
 *
 */

// Package metadata contains functions to set and get metadata from addresses.
//
// This package is experimental.

module metadata

import fmt
import strings
import "google.golang.org/grpc/metadata"
import "google.golang.org/grpc/resolver"

type MdKeyType = string

const MD_KEY = ("grpc.internal.address.metadata" as MdKeyType)

type MdValue = metadata::MD

export function (m: MdValue).equal(o: any) -> boolean {
    let (om, ok) = try_as<MdValue>(o)
    if not ok {
        return false
    }
    if m.length() != om.length() {
        return false
    }
    for (k, v) in m {
        let ov = om[k]
        if ov.length() != v.length() {
            return false
        }
        for (i, ve) in v {
            if ov[i] != ve {
                return false
            }
        }
    }
    return true
}

// Get returns the metadata of addr.
export function get(addr: resolver::Address) -> metadata::MD {
    let attrs = addr.attributes
    if attrs == nil {
        return nil
    }
    let (md, _) = try_as<MdValue>(attrs.value(MD_KEY))
    return (md as metadata::MD)
}

// Set sets (overrides) the metadata in addr.
//
// When a SubConn is created with this address, the RPCs sent on it will all
// have this metadata.
export function set(mutable addr: resolver::Address, md: metadata::MD) -> resolver::Address {
    addr.attributes = addr.attributes.with_value(MD_KEY, (md as MdValue))
    return addr
}

// Validate validates every pair in md with ValidatePair.
export function validate(md: metadata::MD) -> Error {
    for (k, vals) in md {
        {
            let err = validate_pair(k, vals...)
            if err != nil {
                return err
            }
        }
    }
    return nil
}

// hasNotPrintable return true if msg contains any characters which are not in %x20-%x7E
function has_not_printable(msg: string) -> boolean {
    {
        let mutable i = 0
        while i < msg.length() {
            if (msg[i] < 0x20) or (msg[i] > 0x7E) {
                return true
            }
            i += 1
        }
    }
    return false
}

// ValidateKey validates a key with the following rules (pseudo-headers are
// skipped):
// - the key must contain one or more characters.
// - the characters in the key must be in [0-9 a-z _ - .].
export function validate_key(key: string) -> Error {
    if key == "" {
        return fmt::errorf("there is an empty key in the header")
    }
    if key[0] == ':' {
        return nil
    }
    {
        let mutable i = 0
        while i < key.length() {
            let r = key[i]
            if not ((r >= 'a') and (r <= 'z')) and not ((r >= '0') and (r <= '9')) and (r != '.') and (r != '-') and (r != '_') {
                return fmt::errorf("header key %q contains illegal characters not in [0-9a-z-_.]", key)
            }
            i += 1
        }
    }
    return nil
}

// ValidatePair validates a key-value pair with the following rules
// (pseudo-header are skipped):
//   - the key must contain one or more characters.
//   - the characters in the key must be in [0-9 a-z _ - .].
//   - if the key ends with a "-bin" suffix, no validation of the corresponding
//     value is performed.
//   - the characters in every value must be printable (in [%x20-%x7E]).
export function validate_pair(key: string, vals: [string]...) -> Error {
    {
        let err = validate_key(key)
        if err != nil {
            return err
        }
    }
    if strings::has_suffix(key, "-bin") {
        return nil
    }
    for val in vals {
        if has_not_printable(val) {
            return fmt::errorf("header key %q contains value with non-printable ASCII characters", key)
        }
    }
    return nil
}
