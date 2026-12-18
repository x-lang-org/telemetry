// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module content

import embed
import log
import os
import os.exec
import path.filepath
import runtime

//x:embed *
export let mutable fs: embed::FS

// RunESBuild runs esbuild for all content directories.
// If watch is set, RunESBuild instructs esbuild to watch the content
// directories, and runs esbuild in a separate goroutine.
export function run_es_build(watch: boolean) {
    let (_, file, _, _) = runtime::caller(0)
    let cur_dir = filepath::dir(file)
    let cmd_dir = filepath::join(cur_dir, "..", "..", "godev", "devtools", "cmd", "esbuild")
    for dir in ([string]) { "gotelemetryview", "shared", "telemetrygodev" } {
        let d = filepath::join(cur_dir, dir)
        let mutable args = ([string]) { "run", ".", "--outdir", filepath::join(d, "static") }
        if watch {
            args = args.appending_all(["--watch", d])
        }
        args = args.appending(d)
        let mutable cmd = exec::command("go", args...)
        cmd.dir = cmd_dir
        cmd.stderr = os::stderr
        cmd.stdout = os::stdout
        {
            let err = cmd.start()
            if err != nil {
                log::fatal(err)
            }
        }
        if watch {
            concurrently { function() {
                {
                    let err_1 = cmd.wait()
                    if err_1 != nil {
                        log::fatal(err_1)
                    }
                }
            }() }
        } else {
            {
                let err_2 = cmd.wait()
                if err_2 != nil {
                    log::fatal(err_2)
                }
            }
        }
    }
}
