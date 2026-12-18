// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module slices

import cmp
import slices

// Sort sorts a slice of any ordered type in ascending order.
// When sorting floating-point numbers, NaNs are ordered before other values.
//
//x:fix inline
export function sort<S: [E], E: cmp::Ordered>(x: S) {
    slices::sort(x)
}

// SortFunc sorts the slice x in ascending order as determined by the cmp
// function. This sort is not guaranteed to be stable.
// cmp(a, b) should return a negative number when a < b, a positive number when
// a > b and zero when a == b or when a is not comparable to b in the sense
// of the formal definition of Strict Weak Ordering.
//
// SortFunc requires that cmp is a strict weak ordering.
// See https://en.wikipedia.org/wiki/Weak_ordering#Strict_weak_orderings.
// To indicate 'uncomparable', return 0 from the function.
//
//x:fix inline
export function sort_func<S: [E], E>(x: S, cmp_1: (a: E, b: E) -> integer) {
    slices::sort_func(x, cmp_1)
}

// SortStableFunc sorts the slice x while keeping the original order of equal
// elements, using cmp to compare elements in the same way as [SortFunc].
//
//x:fix inline
export function sort_stable_func<S: [E], E>(x: S, cmp_1: (a: E, b: E) -> integer) {
    slices::sort_stable_func(x, cmp_1)
}

// IsSorted reports whether x is sorted in ascending order.
//
//x:fix inline
export function is_sorted<S: [E], E: cmp::Ordered>(x: S) -> boolean {
    return slices::is_sorted(x)
}

// IsSortedFunc reports whether x is sorted in ascending order, with cmp as the
// comparison function as defined by [SortFunc].
//
//x:fix inline
export function is_sorted_func<S: [E], E>(x: S, cmp_1: (a: E, b: E) -> integer) -> boolean {
    return slices::is_sorted_func(x, cmp_1)
}

// Min returns the minimal value in x. It panics if x is empty.
// For floating-point numbers, Min propagates NaNs (any NaN value in x
// forces the output to be NaN).
//
//x:fix inline
export function min<S: [E], E: cmp::Ordered>(x: S) -> E {
    return slices::min(x)
}

// MinFunc returns the minimal value in x, using cmp to compare elements.
// It panics if x is empty. If there is more than one minimal element
// according to the cmp function, MinFunc returns the first one.
//
//x:fix inline
export function min_func<S: [E], E>(x: S, cmp_1: (a: E, b: E) -> integer) -> E {
    return slices::min_func(x, cmp_1)
}

// Max returns the maximal value in x. It panics if x is empty.
// For floating-point E, Max propagates NaNs (any NaN value in x
// forces the output to be NaN).
//
//x:fix inline
export function max<S: [E], E: cmp::Ordered>(x: S) -> E {
    return slices::max(x)
}

// MaxFunc returns the maximal value in x, using cmp to compare elements.
// It panics if x is empty. If there is more than one maximal element
// according to the cmp function, MaxFunc returns the first one.
//
//x:fix inline
export function max_func<S: [E], E>(x: S, cmp_1: (a: E, b: E) -> integer) -> E {
    return slices::max_func(x, cmp_1)
}

// BinarySearch searches for target in a sorted slice and returns the position
// where target is found, or the position where target would appear in the
// sort order; it also returns a bool saying whether the target is really found
// in the slice. The slice must be sorted in increasing order.
//
//x:fix inline
export function binary_search<S: [E], E: cmp::Ordered>(x: S, target: E) -> (integer, boolean) {
    return slices::binary_search(x, target)
}

// BinarySearchFunc works like [BinarySearch], but uses a custom comparison
// function. The slice must be sorted in increasing order, where "increasing"
// is defined by cmp. cmp should return 0 if the slice element matches
// the target, a negative number if the slice element precedes the target,
// or a positive number if the slice element follows the target.
// cmp must implement the same ordering as the slice, such that if
// cmp(a, t) < 0 and cmp(b, t) >= 0, then a must precede b in the slice.
//
//x:fix inline
export function binary_search_func<S: [E], E, T>(x: S, target: T, cmp_1: (E, T) -> integer) -> (integer, boolean) {
    return slices::binary_search_func(x, target, cmp_1)
}
