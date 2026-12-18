// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module upload

import net.http
import reflect
import strings
import testing

// make sure we can talk to the test server
// In practice this test runs last, so is somewhat superfluous,
// but it also checks that uploads and reads from the channel are matched
export function test_simple_server(t: &testing::T) {
    let (srv, uploaded) = create_test_upload_server(t)
    let url = srv.url
    let (resp, err) = http::post(url, "text/plain", strings::new_reader("hello"))
    if err != nil {
        t.fatal(err)
    }
    if resp.status_code != http::STATUS_OK {
        t.errorf("%#v", resp.status_code)
    }
    let got = uploaded()
    let want = ([[byte]]) { ("hello" as [byte]) }
    if not reflect::deep_equal(got, want) {
        t.errorf("got %s, want %s", got, want)
    }
}

// make sure computeRandom() gets enough small values
// in case SamplingRate is as small as .001
export function test_random(t: &testing::T) {
    const N = 102400
    let mutable cnt = 0
    {
        let mutable i = 0
        while i < N {
            if compute_random() < (1.0 / 1024) {
                cnt += 1
            }
            i += 1
        }
    }
    if (cnt < 30) or (cnt > 170) {
        t.errorf("cnt %d more than 7 sigma(10) from mean(100)", cnt)
    }
}
