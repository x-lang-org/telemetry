// Copyright The OpenTelemetry Authors
// SPDX-License-Identifier: Apache-2.0

module telemetry

// StatusCode is the status of a Span.
//
// For the semantics of status codes see
// https://github.com/open-telemetry/opentelemetry-specification/blob/main/specification/trace/api.md#set-status
export type StatusCode = int32

// StatusCodeUnset is the default status.
export const STATUS_CODE_UNSET: StatusCode = 0
// StatusCodeOK is used when the Span has been validated by an Application
// developer or Operator to have completed successfully.
export const STATUS_CODE_OK: StatusCode = 1
// StatusCodeError is used when the Span contains an error.
export const STATUS_CODE_ERROR: StatusCode = 2

let status_code_strings = ([string]) { "Unset", "OK", "Error" }

export function (s: StatusCode).string() -> string {
    if (s >= 0) and ((s as integer) < status_code_strings.length()) {
        return status_code_strings[s]
    }
    return "<unknown telemetry.StatusCode>"
}

// The Status type defines a logical error model that is suitable for different
// programming environments, including REST APIs and RPC APIs.
export struct Status {
    export message: string `json:"message,omitempty" xml:"Message,xdefault"`,
    export code: StatusCode `json:"code,omitempty" xml:"Code,xdefault"`,
}
