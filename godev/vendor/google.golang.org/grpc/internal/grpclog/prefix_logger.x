/*
 *
 * Copyright 2020 gRPC authors.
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

// Package grpclog provides logging functionality for internal gRPC packages,
// outside of the functionality provided by the external `grpclog` package.

module grpclog

import fmt
import "google.golang.org/grpc/grpclog"

// PrefixLogger does logging with a prefix.
//
// Logging method on a nil logs without any prefix.
export struct PrefixLogger {
    logger: grpclog::DepthLoggerV2,
    prefix: string,
}

// Infof does info logging.
export function (pl: &PrefixLogger).infof(mutable format: string, args: [any]...) {
    if pl != nil {
        format = pl.prefix + format
        pl.logger.info_depth(1, fmt::sprintf(format, args...))
        return
    }
    grpclog::info_depth(1, fmt::sprintf(format, args...))
}

// Warningf does warning logging.
export function (pl: &PrefixLogger).warningf(mutable format: string, args: [any]...) {
    if pl != nil {
        format = pl.prefix + format
        pl.logger.warning_depth(1, fmt::sprintf(format, args...))
        return
    }
    grpclog::warning_depth(1, fmt::sprintf(format, args...))
}

// Errorf does error logging.
export function (pl: &PrefixLogger).errorf(mutable format: string, args: [any]...) {
    if pl != nil {
        format = pl.prefix + format
        pl.logger.error_depth(1, fmt::sprintf(format, args...))
        return
    }
    grpclog::error_depth(1, fmt::sprintf(format, args...))
}

// V reports whether verbosity level l is at least the requested verbose level.
export function (pl: &PrefixLogger).v(l: integer) -> boolean {
    if pl != nil {
        return pl.logger.v(l)
    }
    return true
}

// NewPrefixLogger creates a prefix logger with the given prefix.
export function new_prefix_logger(logger: grpclog::DepthLoggerV2, prefix: string) -> &PrefixLogger {
    return &PrefixLogger { logger: logger, prefix: prefix }
}
