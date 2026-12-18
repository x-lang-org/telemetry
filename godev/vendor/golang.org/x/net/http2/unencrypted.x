// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module http2

import crypto.tls
import errors
import net

const NEXT_PROTO_UNENCRYPTED_HTTP2 = "unencrypted_http2"

// unencryptedNetConnFromTLSConn retrieves a net.Conn wrapped in a *tls.Conn.
//
// TLSNextProto functions accept a *tls.Conn.
//
// When passing an unencrypted HTTP/2 connection to a TLSNextProto function,
// we pass a *tls.Conn with an underlying net.Conn containing the unencrypted connection.
// To be extra careful about mistakes (accidentally dropping TLS encryption in a place
// where we want it), the tls.Conn contains a net.Conn with an UnencryptedNetConn method
// that returns the actual connection we want to use.
function unencrypted_net_conn_from_tls_conn(tc: &tls::Conn) -> (net::Conn, Error) {
    let (conner, ok) = try_as<interface { function unencrypted_net_conn() -> net::Conn }>(tc.net_conn())
    if not ok {
        return (nil, errors::new("http2: TLS conn unexpectedly found in unencrypted handoff"))
    }
    return (conner.unencrypted_net_conn(), nil)
}
