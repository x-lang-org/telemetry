//x:build !appengine

// This file encapsulates usage of unsafe.
// xxhash_safe.go contains the safe implementations.

module xxhash

import unsafe

// Sum64String computes the 64-bit xxHash digest of s with a zero seed.
// It may be faster than Sum64([]byte(s)) by avoiding a copy.
export function sum64_string(s: string) -> uint64 {
    let b = *(((&SliceHeader { s: s, cap: s.length() }) as unsafe::Pointer) as (&[byte]))
    return sum64(b)
}

// WriteString adds more data to d. It always returns len(s), nil.
// It may be faster than Write([]byte(s)) by avoiding a copy.
export function (d: &Digest).write_string(s: string) -> (integer, Error) {
    d.write(*(((&SliceHeader { s: s, cap: s.length() }) as unsafe::Pointer) as (&[byte])))
    return (s.length(), nil)
}

// sliceHeader is similar to reflect.SliceHeader, but it assumes that the layout
// of the first two words is the same as the layout of a string.
struct SliceHeader {
    s: string,
    cap: integer,
}
