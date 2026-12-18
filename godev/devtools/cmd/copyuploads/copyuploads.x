// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// The copyuploads command copies uploads from GCS to the local filesystem
// storage, for use with local development of the worker.
//
// By default, this command copies the last 3 days of uploads from
// telemetry.go.dev to the local filesystem bucket local-telemetry-uploaded, at
// which point this data will be available when running ./godev/cmd/worker with
// no arguments.
//
// See --help for more details.

module main

import bytes
import context
import encoding.json
import flag
import fmt
import io
import log
import net.http
import os
import path
import time
import "golang.org/x/telemetry/godev/internal/config"
import "golang.org/x/telemetry/godev/internal/storage"

let days_back = flag::int_val("days_back", 3, "The number of days back to copy")
let verbose = flag::bool_val("v", false, "If set, enable verbose logging.")

function main() {
    flag::parse()
    let cfg = config::new_config()
    let ctx = context::background()
    let (fs, err) = storage::new_fs_bucket(ctx, cfg.local_storage, "local-telemetry-uploaded")
    if err != nil {
        log::fatal(err)
    }
    let start = time::now()
    for day_offset in 0..<*days_back {
        let date = start.add_date(0, 0, -day_offset - 1)
        let date_string = date.format(time::DATE_ONLY)
        let (by_file, err_1) = download_data(date_string)
        if err_1 != nil {
            log::fatalf("Downloading data for %s: %v", date_string, err_1)
        }
        for (name, content) in by_file {
            let dest = fs.object(path::join(date_string, name))
            {
                let (_, err_2) = os::stat(assert_as<&storage::FSObject>(dest).filename())
                if err_2 == nil {
                    if *verbose {
                        log::printf("Skipping existing object %s", name)
                    }
                    continue
                }
            }
            if *verbose {
                log::printf("Starting copying object %s", name)
            }
            let (w, err_3) = dest.new_writer(ctx)
            if err_3 != nil {
                log::fatal(err_3)
            }
            {
                let (_, err_4) = io::copy(w, bytes::new_reader(content))
                if err_4 != nil {
                    log::fatal(err_4)
                }
            }
        }
    }
}

// downloadData downloads the merged telemetry data for the given date string
// (which must be in time.DateOnly format), and splits it back into individual
// uploaded files, keyed by their original name (<X>.json).
function download_data(date_string: string) -> ({string: [byte]}, Error) {
    let url = fmt::sprintf("https://storage.googleapis.com/prod-telemetry-merged/%s.json", date_string)
    let (resp, mutable err) = http::get(url)
    if err != nil {
        return (nil, err)
    }
    defer resp.body.close()
    if resp.status_code != 200 {
        return (nil, fmt::errorf("downloading %s failed with status %d", url, resp.status_code))
    }
    let (data, _tmp) = io::read_all(resp.body)
    err = _tmp
    if err != nil {
        return (nil, err)
    }
    let mutable by_file = ({string: [byte]})::new()
    for line in bytes::split(data, ("\n" as [byte])) {
        line = bytes::trim_space(line)
        if line.length() == 0 {
            continue
        }
        let x: struct { export x: float `json:"X" xml:"X,xdefault"` } = struct { export x: float `json:"X" xml:"X,xdefault"` } {}
        {
            let mutable err_1 = json::unmarshal(line, &x)
            if err_1 != nil {
                return (nil, err_1)
            }
        }
        let file = fmt::sprintf("%g.json", x.x)
        by_file[file] = line.appending('\n')
    }
    return (by_file, nil)
}
