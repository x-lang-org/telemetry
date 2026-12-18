// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Package configstore abstracts interaction with the telemetry config server.
// Telemetry config (golang.org/x/telemetry/config) is distributed as a go
// module containing go.mod and config.json. Programs that upload collected
// counters download the latest config using `go mod download`. This provides
// verification of downloaded configuration and cacheability.

module configstore

import bytes
import encoding.json
import fmt
import os
import os.exec
import path.filepath
import sync.atomic
import "golang.org/x/telemetry/internal/telemetry"

export const MODULE_PATH = "golang.org/x/telemetry/config"
const CONFIG_FILE_NAME = "config.json"

// needNoConsole is used on windows to set the windows.CREATE_NO_WINDOW
// creation flag.
let mutable need_no_console = function(cmd: &exec::Cmd) {
}

let mutable downloads_1: int64

// Downloads reports, for testing purposes, the number of times [Download] has
// been called.
export function downloads() -> int64 {
    return atomic::load_int64(&downloads_1)
}

// Download fetches the requested telemetry UploadConfig using "go mod
// download". If envOverlay is provided, it is appended to the environment used
// for invoking the go command.
//
// The second result is the canonical version of the requested configuration.
export function download(mutable version: string, env_overlay: [string]) -> (&telemetry::UploadConfig, string, Error) {
    atomic::add_int64(&downloads_1, 1)
    if version == "" {
        version = "latest"
    }
    let mod_ver = MODULE_PATH + "@" + version
    let stdout: bytes::Buffer = bytes::Buffer {}
    let stderr: bytes::Buffer = bytes::Buffer {}
    let mutable cmd = exec::command("go", "mod", "download", "-json", mod_ver)
    need_no_console(cmd)
    cmd.env = os::environ().extend(env_overlay)
    cmd.stdout = &stdout
    cmd.stderr = &stderr
    {
        let err = cmd.run()
        if err != nil {
            let info: struct { export error: string `json:"Error" xml:"Error,xdefault"` } = struct { export error: string `json:"Error" xml:"Error,xdefault"` } {}
            {
                let err_1 = json::unmarshal(stdout.bytes(), &info)
                if (err_1 == nil) and (info.error != "") {
                    return (nil, "", fmt::errorf("failed to download config module: %v", info.error))
                }
            }
            return (nil, "", fmt::errorf("failed to download config module: %w\n%s", err, &stderr))
        }
    }
    let info_1: struct { export dir: string `json:"Dir" xml:"Dir,xdefault"`, export version: string `json:"Version" xml:"Version,xdefault"`, export error: string `json:"Error" xml:"Error,xdefault"` } = struct { export dir: string `json:"Dir" xml:"Dir,xdefault"`, export version: string `json:"Version" xml:"Version,xdefault"`, export error: string `json:"Error" xml:"Error,xdefault"` } {}
    {
        let err_2 = json::unmarshal(stdout.bytes(), &info_1)
        if (err_2 != nil) or (info_1.dir == "") {
            return (nil, "", fmt::errorf("failed to download config module (invalid JSON): %w", err_2))
        }
    }
    let (data, err_3) = os::read_file(filepath::join(info_1.dir, CONFIG_FILE_NAME))
    if err_3 != nil {
        return (nil, "", fmt::errorf("invalid config module: %w", err_3))
    }
    let cfg = &telemetry::UploadConfig {}
    {
        let err_4 = json::unmarshal(data, cfg)
        if err_4 != nil {
            return (nil, "", fmt::errorf("invalid config: %w", err_4))
        }
    }
    return (cfg, info_1.version, nil)
}
