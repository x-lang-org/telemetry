// Copyright The OpenTelemetry Authors
// SPDX-License-Identifier: Apache-2.0

module attribute

// Filter supports removing certain attributes from attribute sets. When
// the filter returns true, the attribute will be kept in the filtered
// attribute set. When the filter returns false, the attribute is excluded
// from the filtered attribute set, and the attribute instead appears in
// the removed list of excluded attributes.
export type Filter = (KeyValue) -> boolean

// NewAllowKeysFilter returns a Filter that only allows attributes with one of
// the provided keys.
//
// If keys is empty a deny-all filter is returned.
export function new_allow_keys_filter(keys: [Key]...) -> Filter {
    if keys.length() == 0 {
        return function(_: KeyValue) -> boolean {
            return false
        }
    }
    let mutable allowed = ({Key: struct {}})::with_capacity(keys.length())
    for k in keys {
        allowed[k] = struct {} {}
    }
    return function(kv: KeyValue) -> boolean {
        let (_, ok) = allowed[kv.key]
        return ok
    }
}

// NewDenyKeysFilter returns a Filter that only allows attributes
// that do not have one of the provided keys.
//
// If keys is empty an allow-all filter is returned.
export function new_deny_keys_filter(keys: [Key]...) -> Filter {
    if keys.length() == 0 {
        return function(_: KeyValue) -> boolean {
            return true
        }
    }
    let mutable forbid = ({Key: struct {}})::with_capacity(keys.length())
    for k in keys {
        forbid[k] = struct {} {}
    }
    return function(kv: KeyValue) -> boolean {
        let (_, ok) = forbid[kv.key]
        return not ok
    }
}
