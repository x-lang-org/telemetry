// Copyright The OpenTelemetry Authors
// SPDX-License-Identifier: Apache-2.0

module sdk

import log.slog
import os
import strconv

// maxSpan are the span limits resolved during startup.
let max_span = new_span_limits()

struct SpanLimits {
    export attrs: integer `json:"Attrs" xml:"Attrs,xdefault"`,
    export attr_value_len: integer `json:"AttrValueLen" xml:"AttrValueLen,xdefault"`,
    export events: integer `json:"Events" xml:"Events,xdefault"`,
    export event_attrs: integer `json:"EventAttrs" xml:"EventAttrs,xdefault"`,
    export links: integer `json:"Links" xml:"Links,xdefault"`,
    export link_attrs: integer `json:"LinkAttrs" xml:"LinkAttrs,xdefault"`,
}

function new_span_limits() -> SpanLimits {
    return SpanLimits { attrs: first_env(128, "OTEL_SPAN_ATTRIBUTE_COUNT_LIMIT", "OTEL_ATTRIBUTE_COUNT_LIMIT"), attr_value_len: first_env(-1, "OTEL_SPAN_ATTRIBUTE_VALUE_LENGTH_LIMIT", "OTEL_ATTRIBUTE_VALUE_LENGTH_LIMIT"), events: first_env(128, "OTEL_SPAN_EVENT_COUNT_LIMIT"), event_attrs: first_env(128, "OTEL_EVENT_ATTRIBUTE_COUNT_LIMIT"), links: first_env(128, "OTEL_SPAN_LINK_COUNT_LIMIT"), link_attrs: first_env(128, "OTEL_LINK_ATTRIBUTE_COUNT_LIMIT") }
}

// firstEnv returns the parsed integer value of the first matching environment
// variable from keys. The defaultVal is returned if the value is not an
// integer or no match is found.
function first_env(default_val: integer, keys: [string]...) -> integer {
    for key in keys {
        let str_v = os::getenv(key)
        if str_v == "" {
            continue
        }
        let (v, err) = strconv::atoi(str_v)
        if err == nil {
            return v
        }
        slog::warn("invalid limit environment variable", "error", err, "key", key, "value", str_v)
    }
    return default_val
}
