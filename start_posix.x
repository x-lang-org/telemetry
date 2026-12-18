// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

//x:build darwin || dragonfly || freebsd || linux || netbsd || openbsd || solaris

module telemetry

import os.exec
import syscall

function init() {
    daemonize = daemonize_posix
}

function daemonize_posix(mutable cmd: &exec::Cmd) {
    cmd.sys_proc_attr = &syscall::SysProcAttr { setsid: true }
}
