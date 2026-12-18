// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Package configtest provides a helper for testing using a local proxy
// containing a fake upload config.

module configtest

import encoding.json
import fmt
import os.exec
import path.filepath
import testing
import "golang.org/x/telemetry/internal/configstore"
import "golang.org/x/telemetry/internal/proxy"
import "golang.org/x/telemetry/internal/telemetry"

// LocalProxyEnv writes a proxy directory for the given upload config, and
// returns a go environment to use for fetching that config from a local
// file-based proxy.
//
// This environment should be passed to [configstore.Download].
export function local_proxy_env(t: &testing::T, cfg: &telemetry::UploadConfig, version: string) -> [string] {
    t.helper()
    let dir = t.temp_dir()
    let (encoded, mutable err) = json::marshal(cfg)
    if err != nil {
        t.fatalf("marshaling config failed: %v", err)
    }
    let dir_path = fmt::sprintf("%v@%v/", configstore::MODULE_PATH, version)
    let files = ({string: [byte]}) { dir_path + "go.mod": (("module " + configstore::MODULE_PATH + "\n\ngo 1.20\n") as [byte]), dir_path + "config.json": encoded }
    let (proxy_uri, _tmp) = proxy::write_proxy(filepath::join(dir, "proxy"), files)
    err = _tmp
    if err != nil {
        t.fatalf("writing proxy failed: %v", err)
    }
    let env = ([string]) { "GOPROXY=" + proxy_uri, "GONOSUMDB=*", "GOMODCACHE=" + filepath::join(dir, "modcache") }
    t.cleanup(function() {
        let mutable cmd = exec::command("go", "clean", "-modcache")
        cmd.env = cmd.environ().extend(env)
        let (out, err_1) = cmd.combined_output()
        if err_1 != nil {
            t.errorf("go clean -modcache failed: %v\n%s", err_1, out)
        }
    })
    return env
}
