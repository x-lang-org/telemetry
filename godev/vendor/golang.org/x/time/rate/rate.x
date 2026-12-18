// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Package rate provides a rate limiter.

module rate

import context
import fmt
import math
import sync
import time

// Limit defines the maximum frequency of some events.
// Limit is represented as number of events per second.
// A zero Limit allows no events.
export type Limit = float

// Inf is the infinite rate limit; it allows all events (even if burst is zero).
export const INF = (math::MAX_FLOAT64 as Limit)

// Every converts a minimum time interval between events to a Limit.
export function every(interval: time::Duration) -> Limit {
    if interval <= 0 {
        return INF
    }
    return 1 / (interval.seconds() as Limit)
}

// A Limiter controls how frequently events are allowed to happen.
// It implements a "token bucket" of size b, initially full and refilled
// at rate r tokens per second.
// Informally, in any large enough time interval, the Limiter limits the
// rate to r tokens per second, with a maximum burst size of b events.
// As a special case, if r == Inf (the infinite rate), b is ignored.
// See https://en.wikipedia.org/wiki/Token_bucket for more about token buckets.
//
// The zero value is a valid Limiter, but it will reject all events.
// Use NewLimiter to create non-zero Limiters.
//
// Limiter has three main methods, Allow, Reserve, and Wait.
// Most callers should use Wait.
//
// Each of the three methods consumes a single token.
// They differ in their behavior when no token is available.
// If no token is available, Allow returns false.
// If no token is available, Reserve returns a reservation for a future token
// and the amount of time the caller must wait before using it.
// If no token is available, Wait blocks until one can be obtained
// or its associated context.Context is canceled.
//
// The methods AllowN, ReserveN, and WaitN consume n tokens.
//
// Limiter is safe for simultaneous use by multiple goroutines.
export struct Limiter {
    mu: sync::Mutex,
    limit_field: Limit,
    burst_field: integer,
    tokens_field: float,
    last: time::Time,
    last_event: time::Time,
}

// Limit returns the maximum overall event rate.
export function (lim: &Limiter).limit() -> Limit {
    lim.mu.lock()
    defer lim.mu.unlock()
    return lim.limit_field
}

// Burst returns the maximum burst size. Burst is the maximum number of tokens
// that can be consumed in a single call to Allow, Reserve, or Wait, so higher
// Burst values allow more events to happen at once.
// A zero Burst allows no events, unless limit == Inf.
export function (lim: &Limiter).burst() -> integer {
    lim.mu.lock()
    defer lim.mu.unlock()
    return lim.burst_field
}

// TokensAt returns the number of tokens available at time t.
export function (lim: &Limiter).tokens_at(t: time::Time) -> float {
    lim.mu.lock()
    let tokens = lim.advance(t)
    lim.mu.unlock()
    return tokens
}

// Tokens returns the number of tokens available now.
export function (lim: &Limiter).tokens() -> float {
    return lim.tokens_at(time::now())
}

// NewLimiter returns a new Limiter that allows events up to rate r and permits
// bursts of at most b tokens.
export function new_limiter(r: Limit, b: integer) -> &Limiter {
    return &Limiter { limit_field: r, burst_field: b, tokens_field: (b as float) }
}

// Allow reports whether an event may happen now.
export function (lim: &Limiter).allow() -> boolean {
    return lim.allow_n(time::now(), 1)
}

// AllowN reports whether n events may happen at time t.
// Use this method if you intend to drop / skip events that exceed the rate limit.
// Otherwise use Reserve or Wait.
export function (lim: &Limiter).allow_n(t: time::Time, n: integer) -> boolean {
    return lim.reserve_n_1(t, n, 0).ok_field
}

// A Reservation holds information about events that are permitted by a Limiter to happen after a delay.
// A Reservation may be canceled, which may enable the Limiter to permit additional events.
export struct Reservation {
    ok_field: boolean,
    lim: &Limiter,
    tokens: integer,
    time_to_act: time::Time,
    limit: Limit,
}

// OK returns whether the limiter can provide the requested number of tokens
// within the maximum wait time.  If OK is false, Delay returns InfDuration, and
// Cancel does nothing.
export function (r: &Reservation).ok() -> boolean {
    return r.ok_field
}

// Delay is shorthand for DelayFrom(time.Now()).
export function (r: &Reservation).delay() -> time::Duration {
    return r.delay_from(time::now())
}

// InfDuration is the duration returned by Delay when a Reservation is not OK.
export const INF_DURATION = (math::MAX_INT64 as time::Duration)

// DelayFrom returns the duration for which the reservation holder must wait
// before taking the reserved action.  Zero duration means act immediately.
// InfDuration means the limiter cannot grant the tokens requested in this
// Reservation within the maximum wait time.
export function (r: &Reservation).delay_from(t: time::Time) -> time::Duration {
    if not r.ok_field {
        return INF_DURATION
    }
    let delay = r.time_to_act.sub(t)
    if delay < 0 {
        return 0
    }
    return delay
}

// Cancel is shorthand for CancelAt(time.Now()).
export function (r: &Reservation).cancel() {
    r.cancel_at(time::now())
}

// CancelAt indicates that the reservation holder will not perform the reserved action
// and reverses the effects of this Reservation on the rate limit as much as possible,
// considering that other reservations may have already been made.
export function (mutable r: &Reservation).cancel_at(t: time::Time) {
    if not r.ok_field {
        return
    }
    r.lim.mu.lock()
    defer r.lim.mu.unlock()
    if (r.lim.limit_field == INF) or (r.tokens == 0) or r.time_to_act.before(t) {
        return
    }
    let restore_tokens = (r.tokens as float) - r.limit.tokens_from_duration(r.lim.last_event.sub(r.time_to_act))
    if restore_tokens <= 0 {
        return
    }
    let mutable tokens = r.lim.advance(t)
    tokens += restore_tokens
    {
        let burst = (r.lim.burst_field as float)
        if tokens > burst {
            tokens = burst
        }
    }
    r.lim.last = t
    r.lim.tokens_field = tokens
    if r.time_to_act.equal(r.lim.last_event) {
        let prev_event = r.time_to_act.add(r.limit.duration_from_tokens(((-r.tokens) as float)))
        if not prev_event.before(t) {
            r.lim.last_event = prev_event
        }
    }
}

// Reserve is shorthand for ReserveN(time.Now(), 1).
export function (lim: &Limiter).reserve() -> &Reservation {
    return lim.reserve_n(time::now(), 1)
}

// ReserveN returns a Reservation that indicates how long the caller must wait before n events happen.
// The Limiter takes this Reservation into account when allowing future events.
// The returned Reservation’s OK() method returns false if n exceeds the Limiter's burst size.
// Usage example:
//
//	r := lim.ReserveN(time.Now(), 1)
//	if !r.OK() {
//	  // Not allowed to act! Did you remember to set lim.burst to be > 0 ?
//	  return
//	}
//	time.Sleep(r.Delay())
//	Act()
//
// Use this method if you wish to wait and slow down in accordance with the rate limit without dropping events.
// If you need to respect a deadline or cancel the delay, use Wait instead.
// To drop or skip events exceeding rate limit, use Allow instead.
export function (lim: &Limiter).reserve_n(t: time::Time, n: integer) -> &Reservation {
    let r = lim.reserve_n_1(t, n, INF_DURATION)
    return &r
}

// Wait is shorthand for WaitN(ctx, 1).
export function (lim: &Limiter).wait(ctx: context::Context) -> Error {
    return lim.wait_n(ctx, 1)
}

// WaitN blocks until lim permits n events to happen.
// It returns an error if n exceeds the Limiter's burst size, the Context is
// canceled, or the expected wait time exceeds the Context's Deadline.
// The burst limit is ignored if the rate limit is Inf.
export function (lim: &Limiter).wait_n(ctx: context::Context, n: integer) -> Error {
    let new_timer = function(d: time::Duration) -> (Channel<time::Time>, () -> boolean, () -> unit) {
        let timer = time::new_timer(d)
        return (timer.c, timer.stop, function() {
        })
    }
    return lim.wait_1(ctx, n, time::now(), new_timer)
}

// wait is the internal implementation of WaitN.
function (lim: &Limiter).wait_1(ctx: context::Context, n: integer, t: time::Time, new_timer: (d: time::Duration) -> (Channel<time::Time>, () -> boolean, () -> unit)) -> Error {
    lim.mu.lock()
    let burst = lim.burst_field
    let limit = lim.limit_field
    lim.mu.unlock()
    if (n > burst) and (limit != INF) {
        return fmt::errorf("rate: Wait(n=%d) exceeds limiter's burst %d", n, burst)
    }
    wait race {
        ctx.done().receive() => {
            return ctx.err()
        }
        _ => {
        }
    }
    let mutable wait_limit = INF_DURATION
    {
        let (deadline, ok) = ctx.deadline()
        if ok {
            wait_limit = deadline.sub(t)
        }
    }
    let r = lim.reserve_n_1(t, n, wait_limit)
    if not r.ok_field {
        return fmt::errorf("rate: Wait(n=%d) would exceed context deadline", n)
    }
    let delay = r.delay_from(t)
    if delay == 0 {
        return nil
    }
    let (ch, stop, advance) = new_timer(delay)
    defer stop()
    advance()
    wait race {
        ch.receive() => {
            return nil
        }
        ctx.done().receive() => {
            r.cancel()
            return ctx.err()
        }
    }
}

// SetLimit is shorthand for SetLimitAt(time.Now(), newLimit).
export function (lim: &Limiter).set_limit(new_limit: Limit) {
    lim.set_limit_at(time::now(), new_limit)
}

// SetLimitAt sets a new Limit for the limiter. The new Limit, and Burst, may be violated
// or underutilized by those which reserved (using Reserve or Wait) but did not yet act
// before SetLimitAt was called.
export function (mutable lim: &Limiter).set_limit_at(t: time::Time, new_limit: Limit) {
    lim.mu.lock()
    defer lim.mu.unlock()
    let tokens = lim.advance(t)
    lim.last = t
    lim.tokens_field = tokens
    lim.limit_field = new_limit
}

// SetBurst is shorthand for SetBurstAt(time.Now(), newBurst).
export function (lim: &Limiter).set_burst(new_burst: integer) {
    lim.set_burst_at(time::now(), new_burst)
}

// SetBurstAt sets a new burst size for the limiter.
export function (mutable lim: &Limiter).set_burst_at(t: time::Time, new_burst: integer) {
    lim.mu.lock()
    defer lim.mu.unlock()
    let tokens = lim.advance(t)
    lim.last = t
    lim.tokens_field = tokens
    lim.burst_field = new_burst
}

// reserveN is a helper method for AllowN, ReserveN, and WaitN.
// maxFutureReserve specifies the maximum reservation wait duration allowed.
// reserveN returns Reservation, not *Reservation, to avoid allocation in AllowN and WaitN.
function (mutable lim: &Limiter).reserve_n_1(t: time::Time, n: integer, max_future_reserve: time::Duration) -> Reservation {
    lim.mu.lock()
    defer lim.mu.unlock()
    if lim.limit_field == INF {
        return Reservation { ok_field: true, lim: lim, tokens: n, time_to_act: t }
    }
    let mutable tokens = lim.advance(t)
    tokens -= (n as float)
    let mutable wait_duration: time::Duration = 0
    if tokens < 0 {
        wait_duration = lim.limit_field.duration_from_tokens(-tokens)
    }
    let ok = (n <= lim.burst_field) and (wait_duration <= max_future_reserve)
    let mutable r = Reservation { ok_field: ok, lim: lim, limit: lim.limit_field }
    if ok {
        r.tokens = n
        r.time_to_act = t.add(wait_duration)
        lim.last = t
        lim.tokens_field = tokens
        lim.last_event = r.time_to_act
    }
    return r
}

// advance calculates and returns an updated number of tokens for lim
// resulting from the passage of time.
// lim is not changed.
// advance requires that lim.mu is held.
function (lim: &Limiter).advance(t: time::Time) -> float {
    let mutable last = lim.last
    if t.before(last) {
        last = t
    }
    let elapsed = t.sub(last)
    let delta = lim.limit_field.tokens_from_duration(elapsed)
    let mutable tokens = lim.tokens_field + delta
    {
        let burst = (lim.burst_field as float)
        if tokens > burst {
            tokens = burst
        }
    }
    return tokens
}

// durationFromTokens is a unit conversion function from the number of tokens to the duration
// of time it takes to accumulate them at a rate of limit tokens per second.
function (limit: Limit).duration_from_tokens(tokens: float) -> time::Duration {
    if limit <= 0 {
        return INF_DURATION
    }
    let duration = (tokens / (limit as float)) * (time::SECOND as float)
    if duration > (math::MAX_INT64 as float) {
        return INF_DURATION
    }
    return (duration as time::Duration)
}

// tokensFromDuration is a unit conversion function from a time duration to the number of tokens
// which could be accumulated during that duration at a rate of limit tokens per second.
function (limit: Limit).tokens_from_duration(d: time::Duration) -> float {
    if limit <= 0 {
        return 0
    }
    return d.seconds() * (limit as float)
}
