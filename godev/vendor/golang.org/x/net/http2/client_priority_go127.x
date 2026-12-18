// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

//x:build go1.27

module http2

import net.http

function client_priority_disabled(s: &http::Server) -> boolean {
    return s.disable_client_priority
}
