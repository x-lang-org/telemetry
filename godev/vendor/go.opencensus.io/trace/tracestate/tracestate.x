// Copyright 2018, OpenCensus Authors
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

// Package tracestate implements support for the Tracestate header of the
// W3C TraceContext propagation format.

module tracestate

import fmt
import regexp

const KEY_MAX_SIZE = 256
const VALUE_MAX_SIZE = 256
const MAX_KEY_VALUE_PAIRS = 32

const KEY_WITHOUT_VENDOR_FORMAT = "[a-z][_0-9a-z\\-\\*\\/]{0,255}"
const KEY_WITH_VENDOR_FORMAT = "[a-z][_0-9a-z\\-\\*\\/]{0,240}@[a-z][_0-9a-z\\-\\*\\/]{0,13}"
const KEY_FORMAT = "(" + KEY_WITHOUT_VENDOR_FORMAT + ")|(" + KEY_WITH_VENDOR_FORMAT + ")"
const VALUE_FORMAT = "[\\x20-\\x2b\\x2d-\\x3c\\x3e-\\x7e]{0,255}[\\x21-\\x2b\\x2d-\\x3c\\x3e-\\x7e]"

let key_validation_reg_exp = regexp::must_compile("^(" + KEY_FORMAT + ")$")

let value_validation_reg_exp = regexp::must_compile("^(" + VALUE_FORMAT + ")$")

// Tracestate represents tracing-system specific context in a list of key-value pairs. Tracestate allows different
// vendors propagate additional information and inter-operate with their legacy Id formats.
export struct Tracestate {
    entries_field: [Entry],
}

// Entry represents one key-value pair in a list of key-value pair of Tracestate.
export struct Entry {
    export key: string `json:"Key" xml:"Key,xdefault"`,
    export value: string `json:"Value" xml:"Value,xdefault"`,
}

// Entries returns a slice of Entry.
export function (ts: &Tracestate).entries() -> [Entry] {
    if ts == nil {
        return nil
    }
    return ts.entries_field
}

function (mutable ts: &Tracestate).remove(key: string) -> &Entry {
    for (index, entry) in ts.entries_field {
        if entry.key == key {
            ts.entries_field = ts.entries_field[..<index].extend(ts.entries_field[index + 1..])
            return &entry
        }
    }
    return nil
}

function (mutable ts: &Tracestate).add(entries: [Entry]) -> Error {
    for entry in entries {
        ts.remove(entry.key)
    }
    if (ts.entries_field.length() + entries.length()) > MAX_KEY_VALUE_PAIRS {
        return fmt::errorf("adding %d key-value pairs to current %d pairs exceeds the limit of %d", entries.length(), ts.entries_field.length(), MAX_KEY_VALUE_PAIRS)
    }
    ts.entries_field = entries.extend(ts.entries_field)
    return nil
}

function is_valid(entry: Entry) -> boolean {
    return key_validation_reg_exp.match_string(entry.key) and value_validation_reg_exp.match_string(entry.value)
}

function contains_duplicate_key(entries: [Entry]...) -> (string, boolean) {
    let mutable key_map = ({string: integer})::new()
    for entry in entries {
        {
            let (_, ok) = key_map[entry.key]
            if ok {
                return (entry.key, true)
            }
        }
        key_map[entry.key] = 1
    }
    return ("", false)
}

function are_entries_valid(entries: [Entry]...) -> (&Entry, boolean) {
    for entry in entries {
        if not is_valid(entry) {
            return (&entry, false)
        }
    }
    return (nil, true)
}

// New creates a Tracestate object from a parent and/or entries (key-value pair).
// Entries from the parent are copied if present. The entries passed to this function
// are inserted in front of those copied from the parent. If an entry copied from the
// parent contains the same key as one of the entry in entries then the entry copied
// from the parent is removed. See add func.
//
// An error is returned with nil Tracestate if
//  1. one or more entry in entries is invalid.
//  2. two or more entries in the input entries have the same key.
//  3. the number of entries combined from the parent and the input entries exceeds maxKeyValuePairs.
//     (duplicate entry is counted only once).
export function new(parent: &Tracestate, entries: [Entry]...) -> (&Tracestate, Error) {
    if (parent == nil) and (entries.length() == 0) {
        return (nil, nil)
    }
    {
        let (entry, ok) = are_entries_valid(entries...)
        if not ok {
            return (nil, fmt::errorf("key-value pair {%s, %s} is invalid", entry.key, entry.value))
        }
    }
    {
        let (key, duplicate) = contains_duplicate_key(entries...)
        if duplicate {
            return (nil, fmt::errorf("contains duplicate keys (%s)", key))
        }
    }
    let mutable tracestate = Tracestate {}
    if (parent != nil) and (parent.entries_field.length() > 0) {
        tracestate.entries_field = ([Entry])::with_length(0).extend(parent.entries_field)
    }
    let err = tracestate.add(entries)
    if err != nil {
        return (nil, err)
    }
    return (&tracestate, nil)
}
