// Copyright The OpenTelemetry Authors
// SPDX-License-Identifier: Apache-2.0

module attribute

import cmp
import encoding.json
import reflect
import slices
import sort
import "go.opentelemetry.io/otel/attribute/internal/xxhash"

export struct Set {
    hash: uint64,
    data: any,
}
// Distinct is an identifier of a Set which is very likely to be unique.
//
// Distinct should be used as a map key instead of a Set for to provide better
// performance for map operations.
export struct Distinct {
    hash: uint64,
}
// Sortable implements sort.Interface, used for sorting KeyValue.
//
// Deprecated: This type is no longer used. It was added as a performance
// optimization for Go < 1.21 that is no longer needed (Go < 1.21 is no
// longer supported by the module).
export type Sortable = [KeyValue]

// Compile time check these types remain comparable.
let _ = is_comparable(Set {})
let _ = is_comparable(Distinct {})

function is_comparable<T: Comparable>(t: T) -> T {
    return t
}

// keyValueType is used in computeDistinctReflect.
let key_value_type = reflect::type_for<KeyValue>()
// emptyHash is the hash of an empty set.
let empty_hash = xxhash::new().sum64()
// userDefinedEmptySet is an empty set. It was mistakenly exposed to users
// as something they can assign to, so it must remain addressable and
// mutable.
//
// This is kept for backwards compatibility, but should not be used in new code.
let user_defined_empty_set = &Set { hash: empty_hash, data: ([KeyValue; 0])::zero() }
let mutable empty_set_1 = Set { hash: empty_hash, data: ([KeyValue; 0])::zero() }

// EmptySet returns a reference to a Set with no elements.
//
// This is a convenience provided for optimized calling utility.
export function empty_set() -> &Set {
    return user_defined_empty_set
}

// Valid reports whether this value refers to a valid Set.
export function (d: Distinct).valid() -> boolean {
    return d.hash != 0
}

// reflectValue abbreviates reflect.ValueOf(d).
function (l: Set).reflect_value() -> reflect::Value {
    return reflect::value_of(l.data)
}

// Len returns the number of attributes in this set.
export function (l: &Set).len() -> integer {
    if (l == nil) or (l.hash == 0) {
        return 0
    }
    return l.reflect_value().len()
}

// Get returns the KeyValue at ordered position idx in this set.
export function (l: &Set).get(idx: integer) -> (KeyValue, boolean) {
    if (l == nil) or (l.hash == 0) {
        return (KeyValue {}, false)
    }
    let value = l.reflect_value()
    if (idx >= 0) and (idx < value.len()) {
        return (assert_as<KeyValue>(value.index(idx).interface()), true)
    }
    return (KeyValue {}, false)
}

// Value returns the value of a specified key in this set.
export function (l: &Set).value(k: Key) -> (Value, boolean) {
    if (l == nil) or (l.hash == 0) {
        return (Value {}, false)
    }
    let r_value = l.reflect_value()
    let vlen = r_value.len()
    let idx_1 = sort::search(vlen, function(idx: integer) -> boolean {
        return assert_as<KeyValue>(r_value.index(idx).interface()).key >= k
    })
    if idx_1 >= vlen {
        return (Value {}, false)
    }
    let key_value = assert_as<KeyValue>(r_value.index(idx_1).interface())
    if k == key_value.key {
        return (key_value.value, true)
    }
    return (Value {}, false)
}

// HasValue reports whether a key is defined in this set.
export function (l: &Set).has_value(k: Key) -> boolean {
    if l == nil {
        return false
    }
    let (_, ok) = l.value(k)
    return ok
}

// Iter returns an iterator for visiting the attributes in this set.
export function (l: &Set).iter() -> Iterator {
    return Iterator { storage: l, idx: -1 }
}

// ToSlice returns the set of attributes belonging to this set, sorted, where
// keys appear no more than once.
export function (l: &Set).to_slice() -> [KeyValue] {
    let iter = l.iter()
    return iter.to_slice()
}

// Equivalent returns a value that may be used as a map key. Equal Distinct
// values are very likely to be equivalent attribute Sets. Distinct value of any
// attribute set with the same elements as this, where sets are made unique by
// choosing the last value in the input for any given key.
export function (l: &Set).equivalent() -> Distinct {
    if (l == nil) or (l.hash == 0) {
        return Distinct { hash: empty_set_1.hash }
    }
    return Distinct { hash: l.hash }
}

// Equals reports whether the argument set is equivalent to this set.
export function (mutable l: &Set).equals(mutable o: &Set) -> boolean {
    if l.equivalent() != o.equivalent() {
        return false
    }
    if (l == nil) or (l.hash == 0) {
        l = &empty_set_1
    }
    if (o == nil) or (o.hash == 0) {
        o = &empty_set_1
    }
    return l.data == o.data
}

// Encoded returns the encoded form of this set, according to encoder.
export function (l: &Set).encoded(encoder: Encoder) -> string {
    if (l == nil) or (encoder == nil) {
        return ""
    }
    return encoder.encode(l.iter())
}

// NewSet returns a new Set. See the documentation for
// NewSetWithSortableFiltered for more details.
//
// Except for empty sets, this method adds an additional allocation compared
// with calls that include a Sortable.
export function new_set(kvs: [KeyValue]...) -> Set {
    let (s, _) = new_set_with_filtered(kvs, nil)
    return s
}

// NewSetWithSortable returns a new Set. See the documentation for
// NewSetWithSortableFiltered for more details.
//
// This call includes a Sortable option as a memory optimization.
//
// Deprecated: Use [NewSet] instead.
export function new_set_with_sortable(kvs: [KeyValue], _: &Sortable) -> Set {
    let (s, _) = new_set_with_filtered(kvs, nil)
    return s
}

// NewSetWithFiltered returns a new Set. See the documentation for
// NewSetWithSortableFiltered for more details.
//
// This call includes a Filter to include/exclude attribute keys from the
// return value. Excluded keys are returned as a slice of attribute values.
export function new_set_with_filtered(mutable kvs: [KeyValue], filter: Filter) -> (Set, [KeyValue]) {
    if kvs.length() == 0 {
        return (empty_set_1, nil)
    }
    slices::sort_stable_func(kvs, function(a: KeyValue, b: KeyValue) -> integer {
        return cmp::compare(a.key, b.key)
    })
    let mutable position = kvs.length() - 1
    let mutable offset = position - 1
    while offset >= 0 {
        if kvs[offset].key == kvs[position].key {
            offset -= 1
            continue
        }
        position -= 1
        (kvs[offset], kvs[position]) = (kvs[position], kvs[offset])
        offset -= 1
    }
    kvs = kvs[position..]
    if filter != nil {
        {
            let div = filtered_to_front(kvs, filter)
            if div != 0 {
                return (new_set_1(kvs[div..]), kvs[..<div])
            }
        }
    }
    return (new_set_1(kvs), nil)
}

// NewSetWithSortableFiltered returns a new Set.
//
// Duplicate keys are eliminated by taking the last value.  This
// re-orders the input slice so that unique last-values are contiguous
// at the end of the slice.
//
// This ensures the following:
//
// - Last-value-wins semantics
// - Caller sees the reordering, but doesn't lose values
// - Repeated call preserve last-value wins.
//
// Note that methods are defined on Set, although this returns Set. Callers
// can avoid memory allocations by:
//
// - allocating a Sortable for use as a temporary in this method
// - allocating a Set for storing the return value of this constructor.
//
// The result maintains a cache of encoded attributes, by attribute.EncoderID.
// This value should not be copied after its first use.
//
// The second []KeyValue return value is a list of attributes that were
// excluded by the Filter (if non-nil).
//
// Deprecated: Use [NewSetWithFiltered] instead.
export function new_set_with_sortable_filtered(kvs: [KeyValue], _: &Sortable, filter: Filter) -> (Set, [KeyValue]) {
    return new_set_with_filtered(kvs, filter)
}

// filteredToFront filters slice in-place using keep function. All KeyValues that need to
// be removed are moved to the front. All KeyValues that need to be kept are
// moved (in-order) to the back. The index for the first KeyValue to be kept is
// returned.
function filtered_to_front(mutable slice_1: [KeyValue], keep: Filter) -> integer {
    let n = slice_1.length()
    let mutable j = n
    {
        let mutable i = n - 1
        while i >= 0 {
            if keep(slice_1[i]) {
                j -= 1
                (slice_1[i], slice_1[j]) = (slice_1[j], slice_1[i])
            }
            i -= 1
        }
    }
    return j
}

// Filter returns a filtered copy of this Set. See the documentation for
// NewSetWithSortableFiltered for more details.
export function (l: &Set).filter(re: Filter) -> (Set, [KeyValue]) {
    if re == nil {
        return (*l, nil)
    }
    let n = l.len()
    let mutable first = n - 1
    while first >= 0 {
        let (kv, _) = l.get(first)
        if not re(kv) {
            break
        }
        first -= 1
    }
    if first < 0 {
        return (*l, nil)
    }
    let mutable slice_1 = l.to_slice()
    if first == 0 {
        return (new_set_1(slice_1[1..]), slice_1[..<1])
    }
    let kv_1 = slice_1[first]
    slice_1[1..<first + 1].copy_from(slice_1[..<first])
    slice_1[0] = kv_1
    let div = filtered_to_front(slice_1[1..<first + 1], re) + 1
    return (new_set_1(slice_1[div..]), slice_1[..<div])
}

// newSet returns a new set based on the sorted and uniqued kvs.
function new_set_1(kvs: [KeyValue]) -> Set {
    let mutable s = Set { hash: hash_k_vs(kvs), data: compute_data_fixed(kvs) }
    if s.data == nil {
        s.data = compute_data_reflect(kvs)
    }
    return s
}

// computeDataFixed computes a Set data for small slices. It returns nil if the
// input is too large for this code path.
function compute_data_fixed(kvs: [KeyValue]) -> any {
    when kvs.length() is {
        1 => {
            return (kvs as [KeyValue; 1])
        }
        2 => {
            return (kvs as [KeyValue; 2])
        }
        3 => {
            return (kvs as [KeyValue; 3])
        }
        4 => {
            return (kvs as [KeyValue; 4])
        }
        5 => {
            return (kvs as [KeyValue; 5])
        }
        6 => {
            return (kvs as [KeyValue; 6])
        }
        7 => {
            return (kvs as [KeyValue; 7])
        }
        8 => {
            return (kvs as [KeyValue; 8])
        }
        9 => {
            return (kvs as [KeyValue; 9])
        }
        10 => {
            return (kvs as [KeyValue; 10])
        }
        _ => {
            return nil
        }
    }
}

// computeDataReflect computes a Set data using reflection, works for any size
// input.
function compute_data_reflect(kvs: [KeyValue]) -> any {
    let at = reflect::new(reflect::array_of(kvs.length(), key_value_type)).elem()
    for (i, key_value) in kvs {
        *assert_as<&KeyValue>(at.index(i).addr().interface()) = key_value
    }
    return at.interface()
}

// MarshalJSON returns the JSON encoding of the Set.
export function (l: &Set).marshal_json() -> ([byte], Error) {
    return json::marshal(l.data)
}

// MarshalLog is the marshaling function used by the logging system to represent this Set.
export function (l: Set).marshal_log() -> any {
    let mutable kvs = ({string: string})::new()
    for kv in l.to_slice() {
        kvs[(kv.key as string)] = kv.value.string()
    }
    return kvs
}

// Len implements sort.Interface.
export function (l: &Sortable).len() -> integer {
    return (*l).length()
}

// Swap implements sort.Interface.
export function (l: &Sortable).swap(i: integer, j: integer) {
    ((*l)[i], (*l)[j]) = ((*l)[j], (*l)[i])
}

// Less implements sort.Interface.
export function (l: &Sortable).less(i: integer, j: integer) -> boolean {
    return (*l)[i].key < (*l)[j].key
}
