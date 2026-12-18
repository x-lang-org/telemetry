/*
 *
 * Copyright 2017 gRPC authors.
 *
 * Licensed under the Apache License, Version 2.0 (the "License");
 * you may not use this file except in compliance with the License.
 * You may obtain a copy of the License at
 *
 *     http://www.apache.org/licenses/LICENSE-2.0
 *
 * Unless required by applicable law or agreed to in writing, software
 * distributed under the License is distributed on an "AS IS" BASIS,
 * WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
 * See the License for the specific language governing permissions and
 * limitations under the License.
 *
 */

module grpclog

import io
import os
import strconv
import strings
import "google.golang.org/grpc/grpclog/internal"

// LoggerV2 does underlying logging work for grpclog.
export type LoggerV2 = internal::LoggerV2

// SetLoggerV2 sets logger that is used in grpc to a V2 logger.
// Not mutex-protected, should be called before any gRPC functions.
export function set_logger_v2(l: LoggerV2) {
    {
        let (_, ok) = try_as<&ComponentData>(l)
        if ok {
            panic("cannot use component logger as grpclog logger")
        }
    }
    internal::logger_v2_impl = l
    (internal::depth_logger_v2_impl, _) = assert_as<internal::DepthLoggerV2>(l)
}

// NewLoggerV2 creates a loggerV2 with the provided writers.
// Fatal logs will be written to errorW, warningW, infoW, followed by exit(1).
// Error logs will be written to errorW, warningW and infoW.
// Warning logs will be written to warningW and infoW.
// Info logs will be written to infoW.
export function new_logger_v2(info_w: io::Writer, warning_w: io::Writer, error_w: io::Writer) -> LoggerV2 {
    return internal::new_logger_v2(info_w, warning_w, error_w, internal::LoggerV2Config {})
}

// NewLoggerV2WithVerbosity creates a loggerV2 with the provided writers and
// verbosity level.
export function new_logger_v2_with_verbosity(info_w: io::Writer, warning_w: io::Writer, error_w: io::Writer, v_1: integer) -> LoggerV2 {
    return internal::new_logger_v2(info_w, warning_w, error_w, internal::LoggerV2Config { verbosity: v_1 })
}

// newLoggerV2 creates a loggerV2 to be used as default logger.
// All logs are written to stderr.
function new_logger_v2_1() -> LoggerV2 {
    let mutable error_w = io::discard
    let mutable warning_w = io::discard
    let mutable info_w = io::discard
    let log_level = os::getenv("GRPC_GO_LOG_SEVERITY_LEVEL")
    when log_level is {
        "" | "ERROR" | "error" => {
            error_w = os::stderr
        }
        "WARNING" | "warning" => {
            warning_w = os::stderr
        }
        "INFO" | "info" => {
            info_w = os::stderr
        }
    }
    let mutable v_1: integer = 0
    let v_level = os::getenv("GRPC_GO_LOG_VERBOSITY_LEVEL")
    {
        let (vl, err) = strconv::atoi(v_level)
        if err == nil {
            v_1 = vl
        }
    }
    let json_format = strings::equal_fold(os::getenv("GRPC_GO_LOG_FORMATTER"), "json")
    return internal::new_logger_v2(info_w, warning_w, error_w, internal::LoggerV2Config { verbosity: v_1, format_json: json_format })
}

// DepthLoggerV2 logs at a specified call frame. If a LoggerV2 also implements
// DepthLoggerV2, the below functions will be called with the appropriate stack
// depth set for trivial functions the logger may ignore.
//
// # Experimental
//
// Notice: This type is EXPERIMENTAL and may be changed or removed in a
// later release.
export type DepthLoggerV2 = internal::DepthLoggerV2
