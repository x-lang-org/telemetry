// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Package slices defines various functions useful with slices of any type.

module slices

import cmp
import slices

// Equal reports whether two slices are equal: the same length and all
// elements equal. If the lengths are different, Equal returns false.
// Otherwise, the elements are compared in increasing index order, and the
// comparison stops at the first unequal pair.
// Floating point NaNs are not considered equal.
//
//x:fix inline
export function equal<S: [E], E: Comparable>(s1: S, s2: S) -> boolean {
    return slices::equal(s1, s2)
}

// EqualFunc reports whether two slices are equal using an equality
// function on each pair of elements. If the lengths are different,
// EqualFunc returns false. Otherwise, the elements are compared in
// increasing index order, and the comparison stops at the first index
// for which eq returns false.
//
//x:fix inline
export function equal_func<S1: [E1], S2: [E2], E1, E2>(s1: S1, s2: S2, eq: (E1, E2) -> boolean) -> boolean {
    return slices::equal_func(s1, s2, eq)
}

// Compare compares the elements of s1 and s2, using [cmp.Compare] on each pair
// of elements. The elements are compared sequentially, starting at index 0,
// until one element is not equal to the other.
// The result of comparing the first non-matching elements is returned.
// If both slices are equal until one of them ends, the shorter slice is
// considered less than the longer one.
// The result is 0 if s1 == s2, -1 if s1 < s2, and +1 if s1 > s2.
//
//x:fix inline
export function compare<S: [E], E: cmp::Ordered>(s1: S, s2: S) -> integer {
    return slices::compare(s1, s2)
}

// CompareFunc is like [Compare] but uses a custom comparison function on each
// pair of elements.
// The result is the first non-zero result of cmp; if cmp always
// returns 0 the result is 0 if len(s1) == len(s2), -1 if len(s1) < len(s2),
// and +1 if len(s1) > len(s2).
//
//x:fix inline
export function compare_func<S1: [E1], S2: [E2], E1, E2>(s1: S1, s2: S2, cmp_1: (E1, E2) -> integer) -> integer {
    return slices::compare_func(s1, s2, cmp_1)
}

// Index returns the index of the first occurrence of v in s,
// or -1 if not present.
//
//x:fix inline
export function index<S: [E], E: Comparable>(s: S, v: E) -> integer {
    return slices::index(s, v)
}

// IndexFunc returns the first index i satisfying f(s[i]),
// or -1 if none do.
//
//x:fix inline
export function index_func<S: [E], E>(s: S, f: (E) -> boolean) -> integer {
    return slices::index_func(s, f)
}

// Contains reports whether v is present in s.
//
//x:fix inline
export function contains<S: [E], E: Comparable>(s: S, v: E) -> boolean {
    return slices::contains(s, v)
}

// ContainsFunc reports whether at least one
// element e of s satisfies f(e).
//
//x:fix inline
export function contains_func<S: [E], E>(s: S, f: (E) -> boolean) -> boolean {
    return slices::contains_func(s, f)
}

// Insert inserts the values v... into s at index i,
// returning the modified slice.
// The elements at s[i:] are shifted up to make room.
// In the returned slice r, r[i] == v[0],
// and r[i+len(v)] == value originally at r[i].
// Insert panics if i is out of range.
// This function is O(len(s) + len(v)).
//
//x:fix inline
export function insert<S: [E], E>(s: S, i: integer, v: [E]...) -> S {
    return slices::insert(s, i, v...)
}

// Delete removes the elements s[i:j] from s, returning the modified slice.
// Delete panics if j > len(s) or s[i:j] is not a valid slice of s.
// Delete is O(len(s)-i), so if many items must be deleted, it is better to
// make a single call deleting them all together than to delete one at a time.
// Delete zeroes the elements s[len(s)-(j-i):len(s)].
//
//x:fix inline
export function delete<S: [E], E>(s: S, i: integer, j: integer) -> S {
    return slices::delete(s, i, j)
}

// DeleteFunc removes any elements from s for which del returns true,
// returning the modified slice.
// DeleteFunc zeroes the elements between the new length and the original length.
//
//x:fix inline
export function delete_func<S: [E], E>(s: S, del: (E) -> boolean) -> S {
    return slices::delete_func(s, del)
}

// Replace replaces the elements s[i:j] by the given v, and returns the
// modified slice. Replace panics if s[i:j] is not a valid slice of s.
// When len(v) < (j-i), Replace zeroes the elements between the new length and the original length.
//
//x:fix inline
export function replace<S: [E], E>(s: S, i: integer, j: integer, v: [E]...) -> S {
    return slices::replace(s, i, j, v...)
}

// Clone returns a copy of the slice.
// The elements are copied using assignment, so this is a shallow clone.
//
//x:fix inline
export function clone<S: [E], E>(s: S) -> S {
    return slices::clone(s)
}

// Compact replaces consecutive runs of equal elements with a single copy.
// This is like the uniq command found on Unix.
// Compact modifies the contents of the slice s and returns the modified slice,
// which may have a smaller length.
// Compact zeroes the elements between the new length and the original length.
//
//x:fix inline
export function compact<S: [E], E: Comparable>(s: S) -> S {
    return slices::compact(s)
}

// CompactFunc is like [Compact] but uses an equality function to compare elements.
// For runs of elements that compare equal, CompactFunc keeps the first one.
// CompactFunc zeroes the elements between the new length and the original length.
//
//x:fix inline
export function compact_func<S: [E], E>(s: S, eq: (E, E) -> boolean) -> S {
    return slices::compact_func(s, eq)
}

// Grow increases the slice's capacity, if necessary, to guarantee space for
// another n elements. After Grow(n), at least n elements can be appended
// to the slice without another allocation. If n is negative or too large to
// allocate the memory, Grow panics.
//
//x:fix inline
export function grow<S: [E], E>(s: S, n: integer) -> S {
    return slices::grow(s, n)
}

// Clip removes unused capacity from the slice, returning s[:len(s):len(s)].
//
//x:fix inline
export function clip<S: [E], E>(s: S) -> S {
    return slices::clip(s)
}

// Reverse reverses the elements of the slice in place.
//
//x:fix inline
export function reverse<S: [E], E>(s: S) {
    slices::reverse(s)
}
