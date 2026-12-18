/*
 *
 * Copyright 2023 gRPC authors.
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

// Package idle contains a component for managing idleness (entering and exiting)
// based on RPC activity.

module idle

import math
import sync
import sync.atomic
import time

// For overriding in unit tests.
let time_after_func = function(d: time::Duration, f: () -> unit) -> &time::Timer {
    return time::after_func(d, f)
}

// ClientConn is the functionality provided by grpc.ClientConn to enter and exit
// from idle mode.
export interface ClientConn {
    function exit_idle_mode()
    function enter_idle_mode()
}

// Manager implements idleness detection and calls the ClientConn to enter/exit
// idle mode when appropriate. Must be created by NewManager.
export struct Manager {
    last_call_end_time: int64,
    active_calls_count: int32,
    active_since_last_timer_check: int32,
    closed: int32,
    cc: ClientConn,
    timeout: time::Duration,
    idle_mu: sync::RWMutex,
    actually_idle: boolean,
    timer: &time::Timer,
}

// NewManager creates a new idleness manager implementation for the
// given idle timeout.  It begins in idle mode.
export function new_manager(cc: ClientConn, timeout: time::Duration) -> &Manager {
    return &Manager { cc: cc, timeout: timeout, actually_idle: true, active_calls_count: -math::MAX_INT32 }
}

// resetIdleTimerLocked resets the idle timer to the given duration.  Called
// when exiting idle mode or when the timer fires and we need to reset it.
function (mutable m: &Manager).reset_idle_timer_locked(d: time::Duration) {
    if m.is_closed() or (m.timeout == 0) or m.actually_idle {
        return
    }
    if m.timer != nil {
        m.timer.stop()
    }
    m.timer = time_after_func(d, m.handle_idle_timeout)
}

function (m: &Manager).reset_idle_timer(d: time::Duration) {
    m.idle_mu.lock()
    defer m.idle_mu.unlock()
    m.reset_idle_timer_locked(d)
}

// handleIdleTimeout is the timer callback that is invoked upon expiry of the
// configured idle timeout. The channel is considered inactive if there are no
// ongoing calls and no RPC activity since the last time the timer fired.
function (m: &Manager).handle_idle_timeout() {
    if m.is_closed() {
        return
    }
    if atomic::load_int32(&m.active_calls_count) > 0 {
        m.reset_idle_timer(m.timeout)
        return
    }
    if atomic::load_int32(&m.active_since_last_timer_check) == 1 {
        atomic::store_int32(&m.active_since_last_timer_check, 0)
        m.reset_idle_timer(((atomic::load_int64(&m.last_call_end_time) - time::now().unix_nano()) as time::Duration) + m.timeout)
        return
    }
    if m.try_enter_idle_mode(true) {
        return
    }
    m.reset_idle_timer(m.timeout)
}

// Return value indicates whether or not the channel moved to idle mode.
//
// Holds idleMu which ensures mutual exclusion with exitIdleMode.
function (mutable m: &Manager).try_enter_idle_mode(check_activity: boolean) -> boolean {
    if not atomic::compare_and_swap_int32(&m.active_calls_count, 0, -math::MAX_INT32) {
        return false
    }
    m.idle_mu.lock()
    defer m.idle_mu.unlock()
    if atomic::load_int32(&m.active_calls_count) != -math::MAX_INT32 {
        atomic::add_int32(&m.active_calls_count, math::MAX_INT32)
        return false
    }
    if check_activity and (atomic::load_int32(&m.active_since_last_timer_check) == 1) {
        atomic::add_int32(&m.active_calls_count, math::MAX_INT32)
        return false
    }
    m.cc.enter_idle_mode()
    m.actually_idle = true
    return true
}

// EnterIdleModeForTesting instructs the channel to enter idle mode.
export function (m: &Manager).enter_idle_mode_for_testing() {
    m.try_enter_idle_mode(false)
}

// OnCallBegin is invoked at the start of every RPC.
export function (m: &Manager).on_call_begin() {
    if m.is_closed() {
        return
    }
    if atomic::add_int32(&m.active_calls_count, 1) > 0 {
        atomic::store_int32(&m.active_since_last_timer_check, 1)
        return
    }
    m.exit_idle_mode()
    atomic::store_int32(&m.active_since_last_timer_check, 1)
}

// ExitIdleMode instructs m to call the ClientConn's ExitIdleMode and update its
// internal state.
export function (mutable m: &Manager).exit_idle_mode() {
    m.idle_mu.lock()
    defer m.idle_mu.unlock()
    if m.is_closed() or not m.actually_idle {
        return
    }
    m.cc.exit_idle_mode()
    atomic::add_int32(&m.active_calls_count, math::MAX_INT32)
    m.actually_idle = false
    m.reset_idle_timer_locked(m.timeout)
}

// UnsafeSetNotIdle instructs the Manager to update its internal state to
// reflect the reality that the channel is no longer in IDLE mode.
//
// N.B. This method is intended only for internal use by the gRPC client
// when it exits IDLE mode **manually** from `Dial`. The callsite must ensure:
//   - The channel was **actually in IDLE mode** immediately prior to the call.
//   - There is **no concurrent activity** that could cause the channel to exit
//     IDLE mode *naturally* at the same time.
export function (mutable m: &Manager).unsafe_set_not_idle() {
    m.idle_mu.lock()
    defer m.idle_mu.unlock()
    atomic::add_int32(&m.active_calls_count, math::MAX_INT32)
    m.actually_idle = false
    m.reset_idle_timer_locked(m.timeout)
}

// OnCallEnd is invoked at the end of every RPC.
export function (m: &Manager).on_call_end() {
    if m.is_closed() {
        return
    }
    atomic::store_int64(&m.last_call_end_time, time::now().unix_nano())
    atomic::add_int32(&m.active_calls_count, -1)
}

function (m: &Manager).is_closed() -> boolean {
    return atomic::load_int32(&m.closed) == 1
}

// Close stops the timer associated with the Manager, if it exists.
export function (mutable m: &Manager).close() {
    atomic::store_int32(&m.closed, 1)
    m.idle_mu.lock()
    if m.timer != nil {
        m.timer.stop()
        m.timer = nil
    }
    m.idle_mu.unlock()
}
