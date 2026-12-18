// Copyright 2016 Google Inc.  All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module uuid

import io

// New creates a new random UUID or panics.  New is equivalent to
// the expression
//
//    uuid.Must(uuid.NewRandom())
export function new() -> UUID {
    return must(new_random())
}

// NewString creates a new random UUID and returns it as a string or panics.
// NewString is equivalent to the expression
//
//    uuid.New().String()
export function new_string() -> string {
    return must(new_random()).string()
}

// NewRandom returns a Random (Version 4) UUID.
//
// The strength of the UUIDs is based on the strength of the crypto/rand
// package.
//
// Uses the randomness pool if it was enabled with EnableRandPool.
//
// A note about uniqueness derived from the UUID Wikipedia entry:
//
//  Randomly generated UUIDs have 122 random bits.  One's annual risk of being
//  hit by a meteorite is estimated to be one chance in 17 billion, that
//  means the probability is about 0.00000000006 (6 × 10−11),
//  equivalent to the odds of creating a few tens of trillions of UUIDs in a
//  year and having one duplicate.
export function new_random() -> (UUID, Error) {
    if not pool_enabled {
        return new_random_from_reader(rander)
    }
    return new_random_from_pool()
}

// NewRandomFromReader returns a UUID based on bytes read from a given io.Reader.
export function new_random_from_reader(r: io::Reader) -> (UUID, Error) {
    let mutable uuid: UUID = ([byte; 16])::zero()
    let (_, err) = io::read_full(r, uuid[..])
    if err != nil {
        return (nil_, err)
    }
    uuid[6] = (uuid[6] & 0x0f) | 0x40
    uuid[8] = (uuid[8] & 0x3f) | 0x80
    return (uuid, nil)
}

function new_random_from_pool() -> (UUID, Error) {
    let mutable uuid: UUID = ([byte; 16])::zero()
    pool_mu.lock()
    if pool_pos == RAND_POOL_SIZE {
        let (_, err) = io::read_full(rander, pool[..])
        if err != nil {
            pool_mu.unlock()
            return (nil_, err)
        }
        pool_pos = 0
    }
    uuid[..].copy_from(pool[pool_pos..<(pool_pos + 16)])
    pool_pos += 16
    pool_mu.unlock()
    uuid[6] = (uuid[6] & 0x0f) | 0x40
    uuid[8] = (uuid[8] & 0x3f) | 0x80
    return (uuid, nil)
}
