// Copyright 2020 Google LLC.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

//x:build linux

module gensupport

import syscall

function init() {
    syscall_retryable = function(err: Error) -> boolean {
        return (err == syscall::ECONNRESET) or (err == syscall::ECONNREFUSED)
    }
}
