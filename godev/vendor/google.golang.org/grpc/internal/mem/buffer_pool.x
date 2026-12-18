/*
 *
 * Copyright 2026 gRPC authors.
 *
 * Licensed under the Apache License, Version 2.0 (the "License");
 * you may not use this file except in compliance with the License.
 * You may obtain a copy of the License at
 *
 *     http://www.apache.org/licenses/LICENSE-2.0
 *
 * Unless required by applicable law or agreed to in writing, software
 * distributed under the License is distributed on an "AS IS" BASIS,
 * WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
 * See the License for the specific language governing permissions and
 * limitations under the License.
 *
 */

// Package mem provides utilities that facilitate memory reuse in byte slices
// that are used as buffers.

module mem

import fmt
import math.bits
import slices
import sort
import sync
import "google.golang.org/grpc/internal"

const GO_PAGE_SIZE = 4 * 1024

// BufferPoolingThreshold is the minimum size of a buffer that can be pooled.
// This is used to determine whether to pool buffers or allocate them directly.
export let mutable buffer_pooling_threshold = 1 << 10

function init() {
    internal::set_buffer_pooling_threshold_for_testing = function(threshold: integer) {
        buffer_pooling_threshold = threshold
    }
}

let uint_size = bits::UINT_SIZE

// bufferPool is a copy of the public bufferPool interface used to avoid
// circular dependencies.
interface BufferPool {
    function get(length: integer) -> &[byte]
    function put(&[byte])
}

// BinaryTieredBufferPool is a buffer pool that uses multiple sub-pools with
// power-of-two sizes.
export struct BinaryTieredBufferPool {
    exponent_to_next_largest_pool_map: [integer],
    exponent_to_previous_largest_pool_map: [integer],
    sized_pools: [BufferPool],
    fallback_pool: BufferPool,
    max_pool_cap: integer,
}

// NewBinaryTieredBufferPool returns a BufferPool backed by multiple sub-pools.
// This structure enables O(1) lookup time for Get and Put operations.
//
// The arguments provided are the exponents for the buffer capacities (powers
// of 2), not the raw byte sizes. For example, to create a pool of 16KB buffers
// (2^14 bytes), pass 14 as the argument.
export function new_binary_tiered_buffer_pool(power_of_two_exponents: [uint8]...) -> (&BinaryTieredBufferPool, Error) {
    return new_binary_tiered(function(size: integer) -> BufferPool {
        return new_sized_buffer_pool(size, true)
    }, &SimpleBufferPool { should_zero: true }, power_of_two_exponents...)
}

// NewDirtyBinaryTieredBufferPool returns a BufferPool backed by multiple
// sub-pools. It is similar to NewBinaryTieredBufferPool but it does not
// initialize the buffers before returning them.
export function new_dirty_binary_tiered_buffer_pool(power_of_two_exponents: [uint8]...) -> (&BinaryTieredBufferPool, Error) {
    return new_binary_tiered(function(size: integer) -> BufferPool {
        return new_sized_buffer_pool(size, false)
    }, new_dirty_simple_pool(), power_of_two_exponents...)
}

function new_binary_tiered(sized_pool_factory: (integer) -> BufferPool, fallback_pool: BufferPool, mutable power_of_two_exponents: [uint8]...) -> (&BinaryTieredBufferPool, Error) {
    slices::sort(power_of_two_exponents)
    power_of_two_exponents = slices::compact(power_of_two_exponents)
    let max_exponent = uint_size - 2
    let mutable index_of_next_largest_bit = slices::repeat(([integer]) { -1 }, max_exponent + 1)
    let mutable index_of_previous_largest_bit = slices::repeat(([integer]) { -1 }, max_exponent + 1)
    let mutable max_tier = 0
    let mutable pools = ([BufferPool])::with_capacity(power_of_two_exponents.length())
    for (i, exp) in power_of_two_exponents {
        if (exp as integer) > max_exponent {
            return (nil, fmt::errorf("mem: allocating slice of size 2^%d is not possible", exp))
        }
        let tier_size = 1 << exp
        pools = pools.appending(sized_pool_factory(tier_size))
        max_tier = max(max_tier, tier_size)
        index_of_next_largest_bit[exp] = i
        index_of_previous_largest_bit[exp] = i
    }
    {
        let mutable i_1 = max_exponent - 1
        while i_1 >= 0 {
            if index_of_next_largest_bit[i_1] == -1 {
                index_of_next_largest_bit[i_1] = index_of_next_largest_bit[i_1 + 1]
            }
            i_1 -= 1
        }
    }
    {
        let mutable i_2 = 1
        while i_2 <= max_exponent {
            if index_of_previous_largest_bit[i_2] == -1 {
                index_of_previous_largest_bit[i_2] = index_of_previous_largest_bit[i_2 - 1]
            }
            i_2 += 1
        }
    }
    return (&BinaryTieredBufferPool { exponent_to_next_largest_pool_map: index_of_next_largest_bit, exponent_to_previous_largest_pool_map: index_of_previous_largest_bit, sized_pools: pools, max_pool_cap: max_tier, fallback_pool: fallback_pool }, nil)
}

// Get returns a buffer with specified length from the pool.
export function (b: &BinaryTieredBufferPool).get(size: integer) -> &[byte] {
    return b.pool_for_get(size).get(size)
}

function (b: &BinaryTieredBufferPool).pool_for_get(size: integer) -> BufferPool {
    if (size == 0) or (size > b.max_pool_cap) {
        return b.fallback_pool
    }
    let query_size = ((size - 1) as uint)
    let pool_idx = b.exponent_to_next_largest_pool_map[bits::len(query_size)]
    return b.sized_pools[pool_idx]
}

// Put returns a buffer to the pool.
export function (b: &BinaryTieredBufferPool).put(buf: &[byte]) {
    b.pool_for_put((*buf).capacity()).put(buf)
}

function (b: &BinaryTieredBufferPool).pool_for_put(b_cap: integer) -> BufferPool {
    if b_cap == 0 {
        return NopBufferPool {}
    }
    if b_cap > b.max_pool_cap {
        return b.fallback_pool
    }
    let largest_power_of_two = bits::len((b_cap as uint)) - 1
    let pool_idx = b.exponent_to_previous_largest_pool_map[largest_power_of_two]
    if pool_idx == -1 {
        return NopBufferPool {}
    }
    return b.sized_pools[pool_idx]
}

// NopBufferPool is a buffer pool that returns new buffers without pooling.
export struct NopBufferPool {
}

// Get returns a buffer with specified length from the pool.
export function (self_recv: NopBufferPool).get(length: integer) -> &[byte] {
    let b = ([byte])::with_length(length)
    return &b
}

// Put returns a buffer to the pool.
export function (self_recv: NopBufferPool).put(_: &[byte]) {
}

// sizedBufferPool is a BufferPool implementation that is optimized for specific
// buffer sizes. For example, HTTP/2 frames within gRPC have a default max size
// of 16kb and a sizedBufferPool can be configured to only return buffers with a
// capacity of 16kb. Note that however it does not support returning larger
// buffers and in fact panics if such a buffer is requested. Because of this,
// this BufferPool implementation is not meant to be used on its own and rather
// is intended to be embedded in a TieredBufferPool such that Get is only
// invoked when the required size is smaller than or equal to defaultSize.
struct SizedBufferPool {
    pool: sync::Pool,
    default_size: integer,
    should_zero: boolean,
}

export function (p: &SizedBufferPool).get(size: integer) -> &[byte] {
    let (buf, ok) = try_as<&[byte]>(p.pool.get())
    if not ok {
        let buf_1 = ([byte])::with_length_and_capacity(size, p.default_size)
        return &buf_1
    }
    let b = *buf
    if p.should_zero {
        clear(b[..<b.capacity()])
    }
    *buf = b[..<size]
    return buf
}

export function (p: &SizedBufferPool).put(buf: &[byte]) {
    if (*buf).capacity() < p.default_size {
        return
    }
    p.pool.put(buf)
}

function new_sized_buffer_pool(size: integer, zero: boolean) -> &SizedBufferPool {
    return &SizedBufferPool { default_size: size, should_zero: zero }
}

// TieredBufferPool implements the BufferPool interface with multiple tiers of
// buffer pools for different sizes of buffers.
export struct TieredBufferPool {
    sized_pools: [&SizedBufferPool],
    fallback_pool: SimpleBufferPool,
}

// NewTieredBufferPool returns a BufferPool implementation that uses multiple
// underlying pools of the given pool sizes.
export function new_tiered_buffer_pool(pool_sizes: [integer]...) -> &TieredBufferPool {
    sort::ints(pool_sizes)
    let mutable pools = ([&SizedBufferPool])::with_length(pool_sizes.length())
    for (i, s) in pool_sizes {
        pools[i] = new_sized_buffer_pool(s, true)
    }
    return &TieredBufferPool { sized_pools: pools, fallback_pool: SimpleBufferPool { should_zero: true } }
}

// Get returns a buffer with specified length from the pool.
export function (p: &TieredBufferPool).get(size: integer) -> &[byte] {
    return p.get_pool(size).get(size)
}

// Put returns a buffer to the pool.
export function (p: &TieredBufferPool).put(buf: &[byte]) {
    p.get_pool((*buf).capacity()).put(buf)
}

function (p: &TieredBufferPool).get_pool(size: integer) -> BufferPool {
    let pool_idx = sort::search(p.sized_pools.length(), function(i: integer) -> boolean {
        return p.sized_pools[i].default_size >= size
    })
    if pool_idx == p.sized_pools.length() {
        return &p.fallback_pool
    }
    return p.sized_pools[pool_idx]
}

// SimpleBufferPool is an implementation of the mem.BufferPool interface that
// attempts to pool buffers with a sync.Pool. When Get is invoked, it tries to
// acquire a buffer from the pool but if that buffer is too small, it returns it
// to the pool and creates a new one.
export struct SimpleBufferPool {
    pool: sync::Pool,
    should_zero: boolean,
}

// NewDirtySimplePool constructs a [SimpleBufferPool]. It does not initialize
// the buffers before returning them. Callers must ensure they don't read the
// buffers before writing data to them.
export function new_dirty_simple_pool() -> &SimpleBufferPool {
    return &SimpleBufferPool { should_zero: false }
}

// Get returns a buffer with specified length from the pool.
export function (p: &SimpleBufferPool).get(size: integer) -> &[byte] {
    let (bs, ok) = try_as<&[byte]>(p.pool.get())
    if ok and ((*bs).capacity() >= size) {
        if p.should_zero {
            clear((*bs)[..<(*bs).capacity()])
        }
        *bs = (*bs)[..<size]
        return bs
    }
    if ok {
        p.pool.put(bs)
    }
    let alloc_size = ((size + GO_PAGE_SIZE) - 1) & ~(GO_PAGE_SIZE - 1)
    let b = ([byte])::with_length_and_capacity(size, alloc_size)
    return &b
}

// Put returns a buffer to the pool.
export function (p: &SimpleBufferPool).put(buf: &[byte]) {
    p.pool.put(buf)
}
