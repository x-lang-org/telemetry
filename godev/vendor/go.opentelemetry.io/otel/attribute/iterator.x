// Copyright The OpenTelemetry Authors
// SPDX-License-Identifier: Apache-2.0

module attribute

// Iterator allows iterating over the set of attributes in order, sorted by
// key.
export struct Iterator {
    storage: &Set,
    idx: integer,
}

// MergeIterator supports iterating over two sets of attributes while
// eliminating duplicate values from the combined set. The first iterator
// value takes precedence.
export struct MergeIterator {
    one: OneIterator,
    two: OneIterator,
    current: KeyValue,
}

struct OneIterator {
    iter: Iterator,
    done: boolean,
    attr: KeyValue,
}

// Next moves the iterator to the next position.
// Next reports whether there are more attributes.
export function (mutable i: &Iterator).next() -> boolean {
    i.idx += 1
    return i.idx < i.len()
}

// Label returns current KeyValue. Must be called only after Next returns
// true.
//
// Deprecated: Use Attribute instead.
export function (i: &Iterator).label() -> KeyValue {
    return i.attribute()
}

// Attribute returns the current KeyValue of the Iterator. It must be called
// only after Next returns true.
export function (i: &Iterator).attribute() -> KeyValue {
    let (kv, _) = i.storage.get(i.idx)
    return kv
}

// IndexedLabel returns current index and attribute. Must be called only
// after Next returns true.
//
// Deprecated: Use IndexedAttribute instead.
export function (i: &Iterator).indexed_label() -> (integer, KeyValue) {
    return (i.idx, i.attribute())
}

// IndexedAttribute returns current index and attribute. Must be called only
// after Next returns true.
export function (i: &Iterator).indexed_attribute() -> (integer, KeyValue) {
    return (i.idx, i.attribute())
}

// Len returns a number of attributes in the iterated set.
export function (i: &Iterator).len() -> integer {
    return i.storage.len()
}

// ToSlice is a convenience function that creates a slice of attributes from
// the passed iterator. The iterator is set up to start from the beginning
// before creating the slice.
export function (mutable i: &Iterator).to_slice() -> [KeyValue] {
    let l = i.len()
    if l == 0 {
        return nil
    }
    i.idx = -1
    let mutable slice_1 = ([KeyValue])::with_capacity(l)
    while i.next() {
        slice_1 = slice_1.appending(i.attribute())
    }
    return slice_1
}

// NewMergeIterator returns a MergeIterator for merging two attribute sets.
// Duplicates are resolved by taking the value from the first set.
export function new_merge_iterator(s1: &Set, s2: &Set) -> MergeIterator {
    let mi = MergeIterator { one: make_one(s1.iter()), two: make_one(s2.iter()) }
    return mi
}

function make_one(iter: Iterator) -> OneIterator {
    let oi = OneIterator { iter: iter }
    oi.advance()
    return oi
}

function (mutable oi: &OneIterator).advance() {
    {
        oi.done = not oi.iter.next()
        if not oi.done {
            oi.attr = oi.iter.attribute()
        }
    }
}

// Next moves the iterator to the next position.
// Next reports whether there is another attribute available.
export function (mutable m: &MergeIterator).next() -> boolean {
    if m.one.done and m.two.done {
        return false
    }
    if m.one.done {
        m.current = m.two.attr
        m.two.advance()
        return true
    }
    if m.two.done {
        m.current = m.one.attr
        m.one.advance()
        return true
    }
    if m.one.attr.key == m.two.attr.key {
        m.current = m.one.attr
        m.one.advance()
        m.two.advance()
        return true
    }
    if m.one.attr.key < m.two.attr.key {
        m.current = m.one.attr
        m.one.advance()
        return true
    }
    m.current = m.two.attr
    m.two.advance()
    return true
}

// Label returns the current value after Next() returns true.
//
// Deprecated: Use Attribute instead.
export function (m: &MergeIterator).label() -> KeyValue {
    return m.current
}

// Attribute returns the current value after Next() returns true.
export function (m: &MergeIterator).attribute() -> KeyValue {
    return m.current
}
