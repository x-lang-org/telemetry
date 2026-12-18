/*
 *
 * Copyright 2014 gRPC authors.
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

module transport

import fmt
import math
import sync
import sync.atomic

// writeQuota is a soft limit on the amount of data a stream can
// schedule before some of it is written out.
struct WriteQuota {
    _: NoCopy,
    ch: Channel<struct {}>,
    done: Channel<struct {}>,
    replenish: (n: integer) -> unit,
    quota: int32,
}

// init allows a writeQuota to be initialized in-place, which is useful for
// resetting a buffer or for avoiding a heap allocation when the buffer is
// embedded in another struct.
function (mutable w: &WriteQuota).init(sz: int32, done: Channel<struct {}>) {
    w.quota = sz
    w.ch = Channel<struct {}>::new(1)
    w.done = done
    w.replenish = w.real_replenish
}

function (w: &WriteQuota).get(sz: int32) -> Error {
    loop {
        if atomic::load_int32(&w.quota) > 0 {
            atomic::add_int32(&w.quota, -sz)
            return nil
        }
        wait race {
            w.ch.receive() => {
                continue
            }
            w.done.receive() => {
                return err_stream_done
            }
        }
    }
}

function (mutable w: &WriteQuota).real_replenish(n: integer) {
    let sz = (n as int32)
    let new_quota = atomic::add_int32(&w.quota, sz)
    let previous_quota = new_quota - sz
    if (previous_quota <= 0) and (new_quota > 0) {
        wait race {
            w.ch.send(struct {} {}) => {
            }
            _ => {
            }
        }
    }
}

struct TrInFlow {
    limit: uint32,
    unacked: uint32,
    effective_window_size: uint32,
}

function (mutable f: &TrInFlow).new_limit(n: uint32) -> uint32 {
    let d = n - f.limit
    f.limit = n
    f.update_effective_window_size()
    return d
}

function (mutable f: &TrInFlow).on_data(n: uint32) -> uint32 {
    f.unacked += n
    if f.unacked < (f.limit / 4) {
        f.update_effective_window_size()
        return 0
    }
    return f.reset()
}

function (mutable f: &TrInFlow).reset() -> uint32 {
    let w = f.unacked
    f.unacked = 0
    f.update_effective_window_size()
    return w
}

function (f: &TrInFlow).update_effective_window_size() {
    atomic::store_uint32(&f.effective_window_size, f.limit - f.unacked)
}

function (f: &TrInFlow).get_size() -> uint32 {
    return atomic::load_uint32(&f.effective_window_size)
}

// inFlow deals with inbound flow control
struct InFlow {
    mu: sync::Mutex,
    limit: uint32,
    pending_data: uint32,
    pending_update: uint32,
    delta: uint32,
}

// newLimit updates the inflow window to a new value n.
// It assumes that n is always greater than the old limit.
function (mutable f: &InFlow).new_limit(n: uint32) {
    f.mu.lock()
    f.limit = n
    f.mu.unlock()
}

function (mutable f: &InFlow).maybe_adjust(mutable n: uint32) -> uint32 {
    if n > (math::MAX_INT32 as uint32) {
        n = (math::MAX_INT32 as uint32)
    }
    f.mu.lock()
    defer f.mu.unlock()
    let est_sender_quota = ((f.limit - (f.pending_data + f.pending_update)) as int32)
    let est_untransmitted_data = ((n - f.pending_data) as int32)
    if est_untransmitted_data > est_sender_quota {
        if (f.limit + n) > MAX_WINDOW_SIZE {
            f.delta = MAX_WINDOW_SIZE - f.limit
        } else {
            f.delta = n
        }
        return f.delta
    }
    return 0
}

// onData is invoked when some data frame is received. It updates pendingData.
function (mutable f: &InFlow).on_data(n: uint32) -> Error {
    f.mu.lock()
    defer f.mu.unlock()
    f.pending_data += n
    if (f.pending_data + f.pending_update) > (f.limit + f.delta) {
        let limit = f.limit
        let rcvd = f.pending_data + f.pending_update
        return fmt::errorf("received %d-bytes data exceeding the limit %d bytes", rcvd, limit)
    }
    return nil
}

// onRead is invoked when the application reads the data. It returns the window size
// to be sent to the peer.
function (mutable f: &InFlow).on_read(mutable n: uint32) -> uint32 {
    f.mu.lock()
    defer f.mu.unlock()
    if f.pending_data == 0 {
        return 0
    }
    f.pending_data -= n
    if n > f.delta {
        n -= f.delta
        f.delta = 0
    } else {
        f.delta -= n
        n = 0
    }
    f.pending_update += n
    if f.pending_update >= (f.limit / 4) {
        let wu = f.pending_update
        f.pending_update = 0
        return wu
    }
    return 0
}
