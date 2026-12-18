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

module grpcsync

import sync.atomic
import "google.golang.org/grpc/grpclog"

let logger = grpclog::component("grpcsync")

// RefCounted is a reference counted wrapper of type T. It tracks the number of
// active references and runs a cleanup when the last reference is released.
export struct RefCounted<T> {
    val: T,
    ref_count: atomic::Int32,
    on_zero: () -> unit,
}

// NewRefCounted creates a new RefCounted instance wrapping the given value with
// initial refcount of one.
//
// The value should typically be a pointer, interface, or handle rather than a
// plain value type (such as a struct or primitive value).
//
// The provided onZero callback must not be nil, and is executed exactly once
// when the reference count drops to zero.  Panics if onZero is nil.
//
// WARNING: onZero runs synchronously inside Decrement; it must not acquire
// locks held by Decrement callers.
export function new_ref_counted<T>(val: T, on_zero: () -> unit) -> &RefCounted<T> {
    if on_zero == nil {
        panic("grpcsync: onZero callback cannot be nil")
    }
    let rc = &RefCounted<T> { val: val, on_zero: on_zero }
    rc.ref_count.store(1)
    return rc
}

// Value returns the encapsulated resource.
export function (rc: &RefCounted<T>).value() -> T {
    return rc.val
}

// TryIncrement attempts to increment the reference count, returning true if
// successful. It returns false if the count has already reached 0, indicating
// the resource has been cleaned up and cannot be resurrected.
//
// WARNING: Avoid calling TryIncrement on hot paths when an active reference is
// already guaranteed by the caller; use Increment instead to bypass the
// CompareAndSwap loop overhead. TryIncrement should be reserved for speculative
// lookups (such as fetching from a cache or map) where the resource might be
// dead.
export function (rc: &RefCounted<T>).try_increment() -> boolean {
    loop {
        let count = rc.ref_count.load()
        if count <= 0 {
            return false
        }
        if rc.ref_count.compare_and_swap(count, count + 1) {
            return true
        }
    }
}

// Increment increments the reference count.
//
// WARNING: Call Increment only when there is a guarantee that an active
// reference is already present, ensuring the resource is not dead. If there is
// a possibility that the resource is dead or its reference count might have
// reached zero, call TryIncrement instead.
export function (rc: &RefCounted<T>).increment() {
    if rc.ref_count.add(1) <= 1 {
        logger.errorf("Resource already closed or dead")
    }
}

// Decrement decrements the reference count. If it drops to zero, the onZero
// callback is executed synchronously before this method returns.
export function (rc: &RefCounted<T>).decrement() {
    {
        let v = rc.ref_count.add(-1)
        if v < 0 {
            logger.errorf("Refcount cannot be negative")
        } else if v == 0 {
            rc.on_zero()
        }
    }
}
