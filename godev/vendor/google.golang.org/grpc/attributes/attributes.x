/*
 *
 * Copyright 2019 gRPC authors.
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

// Package attributes defines a generic key/value store used in various gRPC
// components.
//
// # Experimental
//
// Notice: This package is EXPERIMENTAL and may be changed or removed in a
// later release.

module attributes

import fmt
import iter
import maps
import strings

// Attributes is an immutable struct for storing and retrieving generic
// key/value pairs.  Keys must be hashable, and users should define their own
// types for keys.  Values should not be modified after they are added to an
// Attributes or if they were received from one.  If values implement 'Equal(o
// any) bool', it will be called by (*Attributes).Equal to determine whether
// two values with the same key should be considered equal.
export struct Attributes {
    parent: &Attributes,
    key: any,
    value_field: any,
}

// New returns a new Attributes containing the key/value pair.
export function new(key: any, value: any) -> &Attributes {
    return &Attributes { key: key, value_field: value }
}

// WithValue returns a new Attributes containing the previous keys and values
// and the new key/value pair.  If the same key appears multiple times, the
// last value overwrites all previous values for that key.  value should not be
// modified later.
//
// Note that Attributes do not support deletion. Avoid using untyped nil values.
// Since the Value method returns an untyped nil when a key is absent, it is
// impossible to distinguish between a missing key and a key explicitly set to
// an untyped nil. If you need to represent a value being unset, consider
// storing a specific sentinel type or a wrapper struct with a boolean field
// indicating presence.
export function (a: &Attributes).with_value(key: any, value: any) -> &Attributes {
    return &Attributes { parent: a, key: key, value_field: value }
}

// Value returns the value associated with these attributes for key, or nil if
// no value is associated with key.  The returned value should not be modified.
export function (a: &Attributes).value(key: any) -> any {
    {
        let mutable cur = a
        while cur != nil {
            if cur.key == key {
                return cur.value_field
            }
            cur = cur.parent
        }
    }
    return nil
}

// Equal returns whether a and o are equivalent.  If 'Equal(o any) bool' is
// implemented for a value in the attributes, it is called to determine if the
// value matches the one stored in the other attributes.  If Equal is not
// implemented, standard equality is used to determine if the two values are
// equal. Note that some types (e.g. maps) aren't comparable by default, so
// they must be wrapped in a struct, or in an alias type, with Equal defined.
export function (a: &Attributes).equal(o: &Attributes) -> boolean {
    if (a == nil) and (o == nil) {
        return true
    }
    if (a == nil) or (o == nil) {
        return false
    }
    if a == o {
        return true
    }
    let m = maps::collect(o.all())
    let mutable len_a = 0
    for (k, v) in a.all() {
        len_a += 1
        let (ov, ok) = m[k]
        if not ok {
            return false
        }
        {
            let (eq, ok_1) = try_as<interface { function equal(o: any) -> boolean }>(v)
            if ok_1 {
                if not eq.equal(ov) {
                    return false
                }
            } else if v != ov {
                return false
            }
        }
    }
    return len_a == m.length()
}

// String prints the attribute map. If any key or values throughout the map
// implement fmt.Stringer, it calls that method and appends.
export function (a: &Attributes).string() -> string {
    let sb: strings::Builder = strings::Builder {}
    sb.write_string("{")
    let mutable first = true
    for (k, v) in a.all() {
        if not first {
            sb.write_string(", ")
        }
        fmt::fprintf(&sb, "%q: %q ", str(k), str(v))
        first = false
    }
    sb.write_string("}")
    return sb.string()
}

function str(x: any) -> string {
    {
        let (v, ok) = try_as<fmt::Stringer>(x)
        if ok {
            return fmt::sprint(v)
        } else {
            {
                let (v_1, ok_1) = try_as<string>(x)
                if ok_1 {
                    return v_1
                }
            }
        }
    }
    return fmt::sprintf("<%p>", x)
}

// MarshalJSON helps implement the json.Marshaler interface, thereby rendering
// the Attributes correctly when printing (via pretty.JSON) structs containing
// Attributes as fields.
//
// Is it impossible to unmarshal attributes from a JSON representation and this
// method is meant only for debugging purposes.
export function (a: &Attributes).marshal_json() -> ([byte], Error) {
    return ((a.string() as [byte]), nil)
}

// all returns an iterator that yields all key-value pairs in the Attributes
// chain. If a key appears multiple times, only the most recently added value
// is yielded.
function (a: &Attributes).all() -> iter::Seq2<any, any> {
    return function(yield: (any, any) -> boolean) {
        let mutable seen = ({any: boolean})::new()
        {
            let mutable cur = a
            while cur != nil {
                if seen[cur.key] {
                    cur = cur.parent
                    continue
                }
                if not yield(cur.key, cur.value_field) {
                    return
                }
                seen[cur.key] = true
                cur = cur.parent
            }
        }
    }
}
