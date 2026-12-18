// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module http2

import context
import net.http

export function (cc: &ClientConn).round_trip(req: &http::Request) -> (&http::Response, Error) {
    return cc.round_trip_1(req)
}

// SetDoNotReuse marks cc as not reusable for future HTTP requests.
export function (cc: &ClientConn).set_do_not_reuse() {
    cc.set_do_not_reuse_1()
}

// CanTakeNewRequest reports whether the connection can take a new request,
// meaning it has not been closed or received or sent a GOAWAY.
//
// If the caller is going to immediately make a new request on this
// connection, use ReserveNewRequest instead.
export function (cc: &ClientConn).can_take_new_request() -> boolean {
    return cc.can_take_new_request_1()
}

// ReserveNewRequest is like CanTakeNewRequest but also reserves a
// concurrent stream in cc. The reservation is decremented on the
// next call to RoundTrip.
export function (cc: &ClientConn).reserve_new_request() -> boolean {
    return cc.reserve_new_request_1()
}

// State returns a snapshot of cc's state.
export function (cc: &ClientConn).state() -> ClientConnState {
    return cc.state_1()
}

// Shutdown gracefully closes the client connection, waiting for running streams to complete.
export function (cc: &ClientConn).shutdown(ctx: context::Context) -> Error {
    return cc.shutdown_1(ctx)
}

// Close closes the client connection immediately.
//
// In-flight requests are interrupted. For a graceful shutdown, use Shutdown instead.
export function (cc: &ClientConn).close() -> Error {
    return cc.close_1()
}

// Ping sends a PING frame to the server and waits for the ack.
export function (cc: &ClientConn).ping(ctx: context::Context) -> Error {
    return cc.ping_1(ctx)
}
