// Package xxhash implements the 64-bit variant of xxHash (XXH64) as described
// at http://cyan4973.github.io/xxHash/.

module xxhash

import encoding.binary
import errors
import math.bits

const PRIME1: uint64 = 11400714785074694791
const PRIME2: uint64 = 14029467366897019727
const PRIME3: uint64 = 1609587929392839161
const PRIME4: uint64 = 9650029242287828579
const PRIME5: uint64 = 2870177450012600261

// Store the primes in an array as well.
//
// The consts are used when possible in Go code to avoid MOVs but we need a
// contiguous array for the assembly code.
let primes = ([uint64; 5]) { PRIME1, PRIME2, PRIME3, PRIME4, PRIME5 }

// Digest implements hash.Hash64.
//
// Note that a zero-valued Digest is not ready to receive writes.
// Call Reset or create a Digest using New before calling other methods.
export struct Digest {
    v1: uint64,
    v2: uint64,
    v3: uint64,
    v4: uint64,
    total: uint64,
    mem: [byte; 32],
    n: integer,
}

// New creates a new Digest with a zero seed.
export function new() -> &Digest {
    return new_with_seed(0)
}

// NewWithSeed creates a new Digest with the given seed.
export function new_with_seed(seed: uint64) -> &Digest {
    let d: Digest = Digest {}
    d.reset_with_seed(seed)
    return &d
}

// Reset clears the Digest's state so that it can be reused.
// It uses a seed value of zero.
export function (d: &Digest).reset() {
    d.reset_with_seed(0)
}

// ResetWithSeed clears the Digest's state so that it can be reused.
// It uses the given seed to initialize the state.
export function (mutable d: &Digest).reset_with_seed(seed: uint64) {
    d.v1 = seed + PRIME1 + PRIME2
    d.v2 = seed + PRIME2
    d.v3 = seed
    d.v4 = seed - PRIME1
    d.total = 0
    d.n = 0
}

// Size always returns 8 bytes.
export function (d: &Digest).size() -> integer {
    return 8
}

// BlockSize always returns 32 bytes.
export function (d: &Digest).block_size() -> integer {
    return 32
}

// Write adds more data to d. It always returns len(b), nil.
export function (mutable d: &Digest).write(mutable b: [byte]) -> (integer, Error) {
    let mutable n: integer = 0
    _ = n
    n = b.length()
    d.total += (n as uint64)
    let memleft = d.mem[d.n & (d.mem.length() - 1)..]
    if (d.n + n) < 32 {
        memleft.copy_from(b)
        d.n += n
        return (n, nil)
    }
    if d.n > 0 {
        let c = memleft.copy_from(b)
        d.v1 = round(d.v1, u64(d.mem[0..<8]))
        d.v2 = round(d.v2, u64(d.mem[8..<16]))
        d.v3 = round(d.v3, u64(d.mem[16..<24]))
        d.v4 = round(d.v4, u64(d.mem[24..<32]))
        b = b[c..]
        d.n = 0
    }
    if b.length() >= 32 {
        let nw = write_blocks(d, b)
        b = b[nw..]
    }
    d.mem[..].copy_from(b)
    d.n = b.length()
    return (n, nil)
}

// Sum appends the current hash to b and returns the resulting slice.
export function (d: &Digest).sum(b: [byte]) -> [byte] {
    let s = d.sum64()
    return b.appending_all([((s >> 56) as byte), ((s >> 48) as byte), ((s >> 40) as byte), ((s >> 32) as byte), ((s >> 24) as byte), ((s >> 16) as byte), ((s >> 8) as byte), (s as byte)])
}

// Sum64 returns the current hash.
export function (d: &Digest).sum64() -> uint64 {
    let mutable h: uint64 = 0
    if d.total >= 32 {
        let (v1, v2, v3, v4) = (d.v1, d.v2, d.v3, d.v4)
        h = rol1(v1) + rol7(v2) + rol12(v3) + rol18(v4)
        h = merge_round(h, v1)
        h = merge_round(h, v2)
        h = merge_round(h, v3)
        h = merge_round(h, v4)
    } else {
        h = d.v3 + PRIME5
    }
    h += d.total
    let mutable b = d.mem[..<d.n & (d.mem.length() - 1)]
    while b.length() >= 8 {
        let k1 = round(0, u64(b[..<8]))
        h ^= k1
        h = (rol27(h) * PRIME1) + PRIME4
        b = b[8..]
    }
    if b.length() >= 4 {
        h ^= (u32(b[..<4]) as uint64) * PRIME1
        h = (rol23(h) * PRIME2) + PRIME3
        b = b[4..]
    }
    while b.length() > 0 {
        h ^= (b[0] as uint64) * PRIME5
        h = rol11(h) * PRIME1
        b = b[1..]
    }
    h ^= h >> 33
    h *= PRIME2
    h ^= h >> 29
    h *= PRIME3
    h ^= h >> 32
    return h
}

const MAGIC = "xxh\x06"
const MARSHALED_SIZE = MAGIC.length() + (8 * 5) + 32

// MarshalBinary implements the encoding.BinaryMarshaler interface.
export function (d: &Digest).marshal_binary() -> ([byte], Error) {
    let mutable b = ([byte])::with_capacity(MARSHALED_SIZE)
    b = b.extend(MAGIC)
    b = append_uint64(b, d.v1)
    b = append_uint64(b, d.v2)
    b = append_uint64(b, d.v3)
    b = append_uint64(b, d.v4)
    b = append_uint64(b, d.total)
    b = b.extend(d.mem[..<d.n])
    b = b[..<(b.length() + d.mem.length()) - d.n]
    return (b, nil)
}

// UnmarshalBinary implements the encoding.BinaryUnmarshaler interface.
export function (mutable d: &Digest).unmarshal_binary(mutable b: [byte]) -> Error {
    if (b.length() < MAGIC.length()) or ((b[..<MAGIC.length()] as string) != MAGIC) {
        return errors::new("xxhash: invalid hash state identifier")
    }
    if b.length() != MARSHALED_SIZE {
        return errors::new("xxhash: invalid hash state size")
    }
    b = b[MAGIC.length()..]
    (b, d.v1) = consume_uint64(b)
    (b, d.v2) = consume_uint64(b)
    (b, d.v3) = consume_uint64(b)
    (b, d.v4) = consume_uint64(b)
    (b, d.total) = consume_uint64(b)
    d.mem[..].copy_from(b)
    d.n = ((d.total % (d.mem.length() as uint64)) as integer)
    return nil
}

function append_uint64(b: [byte], x: uint64) -> [byte] {
    let a: [byte; 8] = ([byte; 8])::zero()
    binary::little_endian.put_uint64(a[..], x)
    return b.extend(a[..])
}

function consume_uint64(b: [byte]) -> ([byte], uint64) {
    let x = u64(b)
    return (b[8..], x)
}

function u64(b: [byte]) -> uint64 {
    return binary::little_endian.uint64(b)
}

function u32(b: [byte]) -> uint32 {
    return binary::little_endian.uint32(b)
}

function round(mutable acc: uint64, input: uint64) -> uint64 {
    acc += input * PRIME2
    acc = rol31(acc)
    acc *= PRIME1
    return acc
}

function merge_round(mutable acc: uint64, mutable val: uint64) -> uint64 {
    val = round(0, val)
    acc ^= val
    acc = (acc * PRIME1) + PRIME4
    return acc
}

function rol1(x: uint64) -> uint64 {
    return bits::rotate_left64(x, 1)
}

function rol7(x: uint64) -> uint64 {
    return bits::rotate_left64(x, 7)
}

function rol11(x: uint64) -> uint64 {
    return bits::rotate_left64(x, 11)
}

function rol12(x: uint64) -> uint64 {
    return bits::rotate_left64(x, 12)
}

function rol18(x: uint64) -> uint64 {
    return bits::rotate_left64(x, 18)
}

function rol23(x: uint64) -> uint64 {
    return bits::rotate_left64(x, 23)
}

function rol27(x: uint64) -> uint64 {
    return bits::rotate_left64(x, 27)
}

function rol31(x: uint64) -> uint64 {
    return bits::rotate_left64(x, 31)
}
