// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

//x:build go1.26

module http2

import net.http

function http2_config_strict_max_concurrent_requests(h2: &http::HTTP2Config) -> boolean {
    return h2.strict_max_concurrent_requests
}
