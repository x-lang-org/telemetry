// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Package browser provides utilities for interacting with users' browsers.
// This is a copy of the go project's src/cmd/internal/browser.

module browser

import os
import os.exec
import runtime
import time

// Commands returns a list of possible commands to use to open a url.
export function commands() -> [[string]] {
    let mutable cmds: [[string]] = nil
    {
        let exe = os::getenv("BROWSER")
        if exe != "" {
            cmds = cmds.appending(([string]) { exe })
        }
    }
    when runtime::GOOS is {
        "darwin" => {
            cmds = cmds.appending(([string]) { "/usr/bin/open" })
        }
        "windows" => {
            cmds = cmds.appending(([string]) { "cmd", "/c", "start" })
        }
        _ => {
            if os::getenv("DISPLAY") != "" {
                cmds = cmds.appending(([string]) { "xdg-open" })
            }
        }
    }
    cmds = cmds.appending_all([([string]) { "chrome" }, ([string]) { "google-chrome" }, ([string]) { "chromium" }, ([string]) { "firefox" }])
    return cmds
}

// Open tries to open url in a browser and reports whether it succeeded.
export function open(url: string) -> boolean {
    for args in commands() {
        let cmd = exec::command(args[0], args[1..].appending(url)...)
        if (cmd.start() == nil) and appears_successful(cmd, 3 * time::SECOND) {
            return true
        }
    }
    return false
}

// appearsSuccessful reports whether the command appears to have run successfully.
// If the command runs longer than the timeout, it's deemed successful.
// If the command runs within the timeout, it's deemed successful if it exited cleanly.
function appears_successful(cmd: &exec::Cmd, timeout: time::Duration) -> boolean {
    let mutable errc = Channel<Error>::new(1)
    concurrently { function() {
        errc.send(cmd.wait())
    }() }
    wait race {
        time::after(timeout).receive() => {
            return true
        }
        let err = errc.receive() => {
            return err == nil
        }
    }
}
