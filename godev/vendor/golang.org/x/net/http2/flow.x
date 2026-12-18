// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Flow control

module http2

// inflowMinRefresh is the minimum number of bytes we'll send for a
// flow control window update.
const INFLOW_MIN_REFRESH = 4 << 10

// maxFlowWindow is the maximum size of a flow control window.
const MAX_FLOW_WINDOW = (1 << 31) - 1

// inflow accounts for an inbound flow control window.
// It tracks both the latest window sent to the peer (used for enforcement)
// and the accumulated unsent window.
struct Inflow {
    avail: int32,
    unsent: int32,
}

// init sets the initial window.
function (mutable f: &Inflow).init_1(n: int32) {
    f.avail = n
}

// add adds n bytes to the window, with a maximum window size of max,
// indicating that the peer can now send us more data.
// For example, the user read from a {Request,Response} body and consumed
// some of the buffered data, so the peer can now send more.
// It returns the number of bytes to send in a WINDOW_UPDATE frame to the peer.
// Window updates are accumulated and sent when the unsent capacity
// is at least inflowMinRefresh or will at least double the peer's available window.
function (mutable f: &Inflow).add(n: integer) -> int32 {
    if n < 0 {
        panic("negative update")
    }
    let unsent = (f.unsent as int64) + (n as int64)
    const MAX_WINDOW = (1 << 31) - 1
    if (unsent + (f.avail as int64)) > MAX_WINDOW {
        panic("flow control update exceeds maximum window size")
    }
    f.unsent = (unsent as int32)
    if (f.unsent < INFLOW_MIN_REFRESH) and (f.unsent < f.avail) {
        return 0
    }
    f.avail += f.unsent
    f.unsent = 0
    return (unsent as int32)
}

// take attempts to take n bytes from the peer's flow control window.
// It reports whether the window has available capacity.
function (mutable f: &Inflow).take(n: uint32) -> boolean {
    if n > (f.avail as uint32) {
        return false
    }
    f.avail -= (n as int32)
    return true
}

// takeInflows attempts to take n bytes from two inflows,
// typically connection-level and stream-level flows.
// It reports whether both windows have available capacity.
function take_inflows(mutable f1: &Inflow, mutable f2: &Inflow, n: uint32) -> boolean {
    if (n > (f1.avail as uint32)) or (n > (f2.avail as uint32)) {
        return false
    }
    f1.avail -= (n as int32)
    f2.avail -= (n as int32)
    return true
}

// connOutflow is connection-level outbound flow control.
struct ConnOutflow {
    initial: int32,
    n: int32,
    flow_err: boolean,
}

function (mutable f: &ConnOutflow).init_1() {
    f.initial = INITIAL_WINDOW_SIZE
    f.n = INITIAL_WINDOW_SIZE
}

function (mutable f: &ConnOutflow).change_initial_window_size(size: int64) -> boolean {
    if size > MAX_FLOW_WINDOW {
        f.flow_err = true
        return false
    }
    f.initial = (size as int32)
    return true
}

function (mutable f: &ConnOutflow).add(n: int32) -> boolean {
    let sum = (f.n as int64) + (n as int64)
    if sum > MAX_FLOW_WINDOW {
        f.flow_err = true
        return false
    }
    f.n += n
    return true
}

// outflow is the stream-level outbound flow control window's size.
struct Outflow {
    _: Incomparable,
    delta: int32,
    conn: &ConnOutflow,
}

function (mutable f: &Outflow).available_1() -> (int32, boolean) {
    if f.conn == nil {
        return (MAX_FLOW_WINDOW, true)
    }
    if f.conn.flow_err {
        return (0, false)
    }
    let n = (f.conn.initial as int64) + (f.delta as int64)
    if n > MAX_FLOW_WINDOW {
        f.conn.flow_err = true
        return (0, false)
    }
    return (min((n as int32), f.conn.n), true)
}

function (mutable f: &Outflow).take(n: int32) {
    if f.conn == nil {
        return
    }
    let (avail, _) = f.available_1()
    if n > avail {
        panic("internal error: took too much")
    }
    f.delta -= n
    f.conn.n -= n
}

// add adds n bytes (positive or negative) to the flow control window.
// It returns false if the sum would exceed 2^31-1.
function (mutable f: &Outflow).add(n: int32) -> boolean {
    if f.conn == nil {
        return true
    }
    let avail = (f.conn.initial as int64) + (f.delta as int64)
    if avail > MAX_FLOW_WINDOW {
        f.conn.flow_err = true
        return false
    }
    if (avail + (n as int64)) > MAX_FLOW_WINDOW {
        return false
    }
    f.delta += n
    return true
}
