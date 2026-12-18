/*
 *
 * Copyright 2024 gRPC authors.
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

module mem

import fmt
import "google.golang.org/grpc/internal"
import "google.golang.org/grpc/internal/mem"

// BufferPool is a pool of buffers that can be shared and reused, resulting in
// decreased memory allocation.
export interface BufferPool {
    function get(length: integer) -> &[byte]
    function put(&[byte])
}

let default_buffer_pool_size_exponents = ([uint8]) { 8, 12, 14, 15, 20 }
let mutable default_buffer_pool_1: BufferPool

function init() {
    let mutable err: Error = nil
    (default_buffer_pool_1, err) = new_binary_tiered_buffer_pool(default_buffer_pool_size_exponents...)
    if err != nil {
        panic(fmt::sprintf("Failed to create default buffer pool: %v", err))
    }
    internal::set_default_buffer_pool = function(pool: BufferPool) {
        default_buffer_pool_1 = pool
    }
}

// DefaultBufferPool returns the current default buffer pool. It is a BufferPool
// created with NewBufferPool that uses a set of default sizes optimized for
// expected workflows.
export function default_buffer_pool() -> BufferPool {
    return default_buffer_pool_1
}

// NewTieredBufferPool returns a BufferPool implementation that uses multiple
// underlying pools of the given pool sizes.
export function new_tiered_buffer_pool(pool_sizes: [integer]...) -> BufferPool {
    return mem::new_tiered_buffer_pool(pool_sizes...)
}

// NewBinaryTieredBufferPool returns a BufferPool backed by multiple sub-pools.
// This structure enables O(1) lookup time for Get and Put operations.
//
// The arguments provided are the exponents for the buffer capacities (powers
// of 2), not the raw byte sizes. For example, to create a pool of 16KB buffers
// (2^14 bytes), pass 14 as the argument.
export function new_binary_tiered_buffer_pool(power_of_two_exponents: [uint8]...) -> (BufferPool, Error) {
    return mem::new_binary_tiered_buffer_pool(power_of_two_exponents...)
}

// NopBufferPool is a buffer pool that returns new buffers without pooling.
export struct NopBufferPool {
    export mem::NopBufferPool,
}

let _: BufferPool = NopBufferPool {}
