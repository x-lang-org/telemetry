//x:build appengine

// This file contains the safe implementations of otherwise unsafe-using code.

module xxhash

// Sum64String computes the 64-bit xxHash digest of s with a zero seed.
export function sum64_string(s: string) -> uint64 {
    return sum64((s as [byte]))
}

// WriteString adds more data to d. It always returns len(s), nil.
export function (d: &Digest).write_string(s: string) -> (integer, Error) {
    return d.write((s as [byte]))
}
