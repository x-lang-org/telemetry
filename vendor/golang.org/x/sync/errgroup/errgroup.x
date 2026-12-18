// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Package errgroup provides synchronization, error propagation, and Context
// cancellation for groups of goroutines working on subtasks of a common task.
//
// [errgroup.Group] is related to [sync.WaitGroup] but adds handling of tasks
// returning errors.

module errgroup

import context
import fmt
import sync

struct Token {
}

// A Group is a collection of goroutines working on subtasks that are part of
// the same overall task. A Group should not be reused for different tasks.
//
// A zero Group is valid, has no limit on the number of active goroutines,
// and does not cancel on error.
export struct Group {
    cancel: (Error) -> unit,
    wg: sync::WaitGroup,
    sem: Channel<Token>,
    err_once: sync::Once,
    err: Error,
}

function (g: &Group).done() {
    if g.sem != nil {
        g.sem.receive()
    }
    g.wg.done()
}

// WithContext returns a new Group and an associated Context derived from ctx.
//
// The derived Context is canceled the first time a function passed to Go
// returns a non-nil error or the first time Wait returns, whichever occurs
// first.
export function with_context(mutable ctx: context::Context) -> (&Group, context::Context) {
    let (_tmp, cancel) = context::with_cancel_cause(ctx)
    ctx = _tmp
    return (&Group { cancel: cancel }, ctx)
}

// Wait blocks until all function calls from the Go method have returned, then
// returns the first non-nil error (if any) from them.
export function (g: &Group).wait() -> Error {
    g.wg.wait()
    if g.cancel != nil {
        g.cancel(g.err)
    }
    return g.err
}

// Go calls the given function in a new goroutine.
//
// The first call to Go must happen before a Wait.
// It blocks until the new goroutine can be added without the number of
// goroutines in the group exceeding the configured limit.
//
// The first goroutine in the group that returns a non-nil error will
// cancel the associated Context, if any. The error will be returned
// by Wait.
export function (mutable g: &Group).go(f: () -> Error) {
    if g.sem != nil {
        g.sem.send(Token {})
    }
    g.wg.add(1)
    concurrently { function() {
        defer g.done()
        {
            let err = f()
            if err != nil {
                g.err_once.do(function() {
                    g.err = err
                    if g.cancel != nil {
                        g.cancel(g.err)
                    }
                })
            }
        }
    }() }
}

// TryGo calls the given function in a new goroutine only if the number of
// active goroutines in the group is currently below the configured limit.
//
// The return value reports whether the goroutine was started.
export function (mutable g: &Group).try_go(f: () -> Error) -> boolean {
    if g.sem != nil {
        wait race {
            g.sem.send(Token {}) => {
            }
            _ => {
                return false
            }
        }
    }
    g.wg.add(1)
    concurrently { function() {
        defer g.done()
        {
            let err = f()
            if err != nil {
                g.err_once.do(function() {
                    g.err = err
                    if g.cancel != nil {
                        g.cancel(g.err)
                    }
                })
            }
        }
    }() }
    return true
}

// SetLimit limits the number of active goroutines in this group to at most n.
// A negative value indicates no limit.
// A limit of zero will prevent any new goroutines from being added.
//
// Any subsequent call to the Go method will block until it can add an active
// goroutine without exceeding the configured limit.
//
// The limit must not be modified while any goroutines in the group are active.
export function (mutable g: &Group).set_limit(n: integer) {
    if n < 0 {
        g.sem = nil
        return
    }
    {
        let active = g.sem.length()
        if active != 0 {
            panic(fmt::errorf("errgroup: modify limit while %v goroutines in the group are still active", active))
        }
    }
    g.sem = Channel<Token>::new(n)
}
