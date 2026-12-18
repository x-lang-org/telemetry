// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

//x:build windows

module registry

import syscall

const REG_OPTION_NON_VOLATILE = 0
const REG_CREATED_NEW_KEY = 1
const REG_OPENED_EXISTING_KEY = 2
const ERROR_NO_MORE_ITEMS: syscall::Errno = 259

export function load_reg_load_mui_string() -> Error {
    return proc_reg_load_mui_string_w.find()
}
