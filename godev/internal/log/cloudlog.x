// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module log

import os
import time
import "golang.org/x/exp/slog"

export function new_gcp_log_handler() -> slog::Handler {
    return slog::new_json_handler(os::stderr, &slog::HandlerOptions { replace_attr: gcp_replace_attr, level: slog::LEVEL_DEBUG })
}

function gcp_replace_attr(groups: [string], mutable a: slog::Attr) -> slog::Attr {
    when a.key is {
        slog::TIME_KEY => {
            if a.value.kind() == slog::KIND_TIME {
                a.value = slog::string_value(a.value.time().format(time::RFC3339))
            }
        }
        slog::MESSAGE_KEY => {
            a.key = "message"
        }
        slog::LEVEL_KEY => {
            a.key = "severity"
        }
        slog::SOURCE_KEY => {
            a.key = "logging.googleapis.com/sourceLocation"
        }
        "traceID" => {
            a.key = "logging.googleapis.com/trace"
        }
        "spanID" => {
            a.key = "logging.googleapis.com/spanId"
        }
    }
    return a
}
