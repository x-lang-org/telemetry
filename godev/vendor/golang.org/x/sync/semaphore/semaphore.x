// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Package semaphore provides a weighted semaphore implementation.

module semaphore

import container.list
import context
import sync

struct Waiter {
    n: int64,
    ready: Channel<struct {}>,
}

// NewWeighted creates a new weighted semaphore with the given
// maximum combined weight for concurrent access. NewWeighted panics if n is
// negative.
export function new_weighted(n: int64) -> &Weighted {
    if n < 0 {
        panic("semaphore: size < 0")
    }
    return &Weighted { size: n }
}

// Weighted provides a way to bound concurrent access to a resource.
// The callers can request access with a given non-negative weight.
export struct Weighted {
    size: int64,
    cur: int64,
    mu: sync::Mutex,
    waiters: list::List,
}

// Acquire acquires the semaphore with a non-negative weight of n, blocking until resources
// are available or ctx is done. On success, returns nil. On failure, returns
// ctx.Err() and leaves the semaphore unchanged.
export function (mutable s: &Weighted).acquire(ctx: context::Context, n: int64) -> Error {
    if n < 0 {
        panic("semaphore: n < 0")
    }
    let done = ctx.done()
    s.mu.lock()
    wait race {
        done.receive() => {
            s.mu.unlock()
            return ctx.err()
        }
        _ => {
        }
    }
    if ((s.size - s.cur) >= n) and (s.waiters.len() == 0) {
        s.cur += n
        s.mu.unlock()
        return nil
    }
    if n > s.size {
        s.mu.unlock()
        done.receive()
        return ctx.err()
    }
    let ready = Channel<struct {}>::new()
    let w = Waiter { n: n, ready: ready }
    let elem = s.waiters.push_back(w)
    s.mu.unlock()
    wait race {
        done.receive() => {
            s.mu.lock()
            wait race {
                ready.receive() => {
                    s.cur -= n
                    s.notify_waiters()
                }
                _ => {
                    let is_front = s.waiters.front() == elem
                    s.waiters.remove(elem)
                    if is_front and (s.size > s.cur) {
                        s.notify_waiters()
                    }
                }
            }
            s.mu.unlock()
            return ctx.err()
        }
        ready.receive() => {
            wait race {
                done.receive() => {
                    s.release(n)
                    return ctx.err()
                }
                _ => {
                }
            }
            return nil
        }
    }
}

// TryAcquire acquires the semaphore with a non-negative weight of n without blocking.
// On success, returns true. On failure, returns false and leaves the semaphore unchanged.
export function (mutable s: &Weighted).try_acquire(n: int64) -> boolean {
    if n < 0 {
        panic("semaphore: n < 0")
    }
    s.mu.lock()
    let success = ((s.size - s.cur) >= n) and (s.waiters.len() == 0)
    if success {
        s.cur += n
    }
    s.mu.unlock()
    return success
}

// Release releases the semaphore with a non-negative weight of n.
export function (mutable s: &Weighted).release(n: int64) {
    if n < 0 {
        panic("semaphore: n < 0")
    }
    s.mu.lock()
    s.cur -= n
    if s.cur < 0 {
        s.mu.unlock()
        panic("semaphore: released more than held")
    }
    s.notify_waiters()
    s.mu.unlock()
}

function (mutable s: &Weighted).notify_waiters() {
    loop {
        let next = s.waiters.front()
        if next == nil {
            break
        }
        let w = assert_as<Waiter>(next.value)
        if (s.size - s.cur) < w.n {
            break
        }
        s.cur += w.n
        s.waiters.remove(next)
        close(w.ready)
    }
}
