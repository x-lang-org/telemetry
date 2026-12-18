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

// Package grpclog defines logging for grpc.
//
// In the default logger, severity level can be set by environment variable
// GRPC_GO_LOG_SEVERITY_LEVEL, verbosity level can be set by
// GRPC_GO_LOG_VERBOSITY_LEVEL.

module grpclog

import os
import "google.golang.org/grpc/grpclog/internal"

function init() {
    set_logger_v2(new_logger_v2_1())
}

// V reports whether verbosity level l is at least the requested verbose level.
export function v(l: integer) -> boolean {
    return internal::logger_v2_impl.v(l)
}

// Info logs to the INFO log.
export function info(args: [any]...) {
    internal::logger_v2_impl.info(args...)
}

// Infof logs to the INFO log. Arguments are handled in the manner of fmt.Printf.
export function infof(format: string, args: [any]...) {
    internal::logger_v2_impl.infof(format, args...)
}

// Infoln logs to the INFO log. Arguments are handled in the manner of fmt.Println.
export function infoln(args: [any]...) {
    internal::logger_v2_impl.infoln(args...)
}

// Warning logs to the WARNING log.
export function warning(args: [any]...) {
    internal::logger_v2_impl.warning(args...)
}

// Warningf logs to the WARNING log. Arguments are handled in the manner of fmt.Printf.
export function warningf(format: string, args: [any]...) {
    internal::logger_v2_impl.warningf(format, args...)
}

// Warningln logs to the WARNING log. Arguments are handled in the manner of fmt.Println.
export function warningln(args: [any]...) {
    internal::logger_v2_impl.warningln(args...)
}

// Error logs to the ERROR log.
export function error_val(args: [any]...) {
    internal::logger_v2_impl.error(args...)
}

// Errorf logs to the ERROR log. Arguments are handled in the manner of fmt.Printf.
export function errorf(format: string, args: [any]...) {
    internal::logger_v2_impl.errorf(format, args...)
}

// Errorln logs to the ERROR log. Arguments are handled in the manner of fmt.Println.
export function errorln(args: [any]...) {
    internal::logger_v2_impl.errorln(args...)
}

// Fatal logs to the FATAL log. Arguments are handled in the manner of fmt.Print.
// It calls os.Exit() with exit code 1.
export function fatal(args: [any]...) {
    internal::logger_v2_impl.fatal(args...)
    os::exit(1)
}

// Fatalf logs to the FATAL log. Arguments are handled in the manner of fmt.Printf.
// It calls os.Exit() with exit code 1.
export function fatalf(format: string, args: [any]...) {
    internal::logger_v2_impl.fatalf(format, args...)
    os::exit(1)
}

// Fatalln logs to the FATAL log. Arguments are handled in the manner of fmt.Println.
// It calls os.Exit() with exit code 1.
export function fatalln(args: [any]...) {
    internal::logger_v2_impl.fatalln(args...)
    os::exit(1)
}

// Print prints to the logger. Arguments are handled in the manner of fmt.Print.
//
// Deprecated: use Info.
export function print(args: [any]...) {
    internal::logger_v2_impl.info(args...)
}

// Printf prints to the logger. Arguments are handled in the manner of fmt.Printf.
//
// Deprecated: use Infof.
export function printf(format: string, args: [any]...) {
    internal::logger_v2_impl.infof(format, args...)
}

// Println prints to the logger. Arguments are handled in the manner of fmt.Println.
//
// Deprecated: use Infoln.
export function println(args: [any]...) {
    internal::logger_v2_impl.infoln(args...)
}

// InfoDepth logs to the INFO log at the specified depth.
//
// # Experimental
//
// Notice: This API is EXPERIMENTAL and may be changed or removed in a
// later release.
export function info_depth(depth: integer, args: [any]...) {
    if internal::depth_logger_v2_impl != nil {
        internal::depth_logger_v2_impl.info_depth(depth, args...)
    } else {
        internal::logger_v2_impl.infoln(args...)
    }
}

// WarningDepth logs to the WARNING log at the specified depth.
//
// # Experimental
//
// Notice: This API is EXPERIMENTAL and may be changed or removed in a
// later release.
export function warning_depth(depth: integer, args: [any]...) {
    if internal::depth_logger_v2_impl != nil {
        internal::depth_logger_v2_impl.warning_depth(depth, args...)
    } else {
        internal::logger_v2_impl.warningln(args...)
    }
}

// ErrorDepth logs to the ERROR log at the specified depth.
//
// # Experimental
//
// Notice: This API is EXPERIMENTAL and may be changed or removed in a
// later release.
export function error_depth(depth: integer, args: [any]...) {
    if internal::depth_logger_v2_impl != nil {
        internal::depth_logger_v2_impl.error_depth(depth, args...)
    } else {
        internal::logger_v2_impl.errorln(args...)
    }
}

// FatalDepth logs to the FATAL log at the specified depth.
//
// # Experimental
//
// Notice: This API is EXPERIMENTAL and may be changed or removed in a
// later release.
export function fatal_depth(depth: integer, args: [any]...) {
    if internal::depth_logger_v2_impl != nil {
        internal::depth_logger_v2_impl.fatal_depth(depth, args...)
    } else {
        internal::logger_v2_impl.fatalln(args...)
    }
    os::exit(1)
}
