// Copyright The OpenTelemetry Authors
// SPDX-License-Identifier: Apache-2.0

// Package xxhash provides a wrapper around the xxhash library for attribute hashing.

module xxhash

import encoding.binary
import math
import "github.com/cespare/xxhash/v2"

// Hash wraps xxhash.Digest to provide an API friendly for hashing attribute values.
export struct Hash {
    d: &xxhash::Digest,
}

// New returns a new initialized xxHash64 hasher.
export function new() -> Hash {
    return Hash { d: xxhash::new() }
}

export function (h: Hash).uint64(val: uint64) -> Hash {
    let buf: [byte; 8] = ([byte; 8])::zero()
    binary::little_endian.put_uint64(buf[..], val)
    let (_, err) = h.d.write(buf[..])
    if err != nil {
        panic("xxhash write of uint64 failed: " + err.error())
    }
    return h
}

export function (h: Hash).bool(val: boolean) -> Hash {
    if val {
        return h.uint64(1)
    }
    return h.uint64(0)
}

export function (h: Hash).float64(val: float) -> Hash {
    return h.uint64(math::float64bits(val))
}

export function (h: Hash).int64(val: int64) -> Hash {
    return h.uint64((val as uint64))
}

export function (h: Hash).string(val: string) -> Hash {
    let (_, err) = h.d.write_string(val)
    if err != nil {
        panic("xxhash write of string failed: " + err.error())
    }
    return h
}

// Sum64 returns the current hash value.
export function (h: Hash).sum64() -> uint64 {
    return h.d.sum64()
}
