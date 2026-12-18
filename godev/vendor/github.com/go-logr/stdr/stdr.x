/*
Copyright 2019 The logr Authors.

Licensed under the Apache License, Version 2.0 (the "License");
you may not use this file except in compliance with the License.
You may obtain a copy of the License at

    http://www.apache.org/licenses/LICENSE-2.0

Unless required by applicable law or agreed to in writing, software
distributed under the License is distributed on an "AS IS" BASIS,
WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
See the License for the specific language governing permissions and
limitations under the License.
*/

// Package stdr implements github.com/go-logr/logr.Logger in terms of
// Go's standard log package.

module stdr

import log
import os
import "github.com/go-logr/logr"
import "github.com/go-logr/logr/funcr"

// The global verbosity level.  See SetVerbosity().
let mutable global_verbosity: integer

// SetVerbosity sets the global level against which all info logs will be
// compared.  If this is greater than or equal to the "V" of the logger, the
// message will be logged.  A higher value here means more logs will be written.
// The previous verbosity value is returned.  This is not concurrent-safe -
// callers must be sure to call it from only one goroutine.
export function set_verbosity(v: integer) -> integer {
    let old = global_verbosity
    global_verbosity = v
    return old
}

// New returns a logr.Logger which is implemented by Go's standard log package,
// or something like it.  If std is nil, this will use a default logger
// instead.
//
// Example: stdr.New(log.New(os.Stderr, "", log.LstdFlags|log.Lshortfile)))
export function new(std: StdLogger) -> logr::Logger {
    return new_with_options(std, Options {})
}

// NewWithOptions returns a logr.Logger which is implemented by Go's standard
// log package, or something like it.  See New for details.
export function new_with_options(mutable std: StdLogger, mutable opts: Options) -> logr::Logger {
    if std == nil {
        std = log::new(os::stderr, "", log::LSTD_FLAGS)
    }
    if opts.depth < 0 {
        opts.depth = 0
    }
    let fopts = funcr::Options { log_caller: (opts.log_caller as funcr::MessageClass) }
    let sl = &Logger { Formatter: funcr::new_formatter(fopts), std: std }
    sl.Formatter.add_call_depth(1 + opts.depth)
    return logr::new(sl)
}

// Options carries parameters which influence the way logs are generated.
export struct Options {
    export depth: integer `json:"Depth" xml:"Depth,xdefault"`,
    export log_caller: MessageClass `json:"LogCaller" xml:"LogCaller,xdefault"`,
}

// MessageClass indicates which category or categories of messages to consider.
export type MessageClass = integer

// None ignores all message classes.
export const NONE: MessageClass = 0
// All considers all message classes.
export const ALL: MessageClass = 1
// Info only considers info messages.
export const INFO: MessageClass = 2
// Error only considers error messages.
export const ERROR: MessageClass = 3

// StdLogger is the subset of the Go stdlib log.Logger API that is needed for
// this adapter.
export interface StdLogger {
    function output(calldepth: integer, logline: string) -> Error
}

struct Logger {
    export funcr::Formatter,
    std: StdLogger,
}

let _: logr::LogSink = &Logger {}

let _: logr::CallDepthLogSink = &Logger {}

export function (l: Logger).enabled(level: integer) -> boolean {
    return global_verbosity >= level
}

export function (l: Logger).info(level: integer, msg: string, kv_list: [any]...) {
    let (prefix, mutable args) = l.format_info(level, msg, kv_list)
    if prefix != "" {
        args = prefix + ": " + args
    }
    _ = l.std.output(l.Formatter.get_depth() + 1, args)
}

export function (l: Logger).error(err: Error, msg: string, kv_list: [any]...) {
    let (prefix, mutable args) = l.format_error(err, msg, kv_list)
    if prefix != "" {
        args = prefix + ": " + args
    }
    _ = l.std.output(l.Formatter.get_depth() + 1, args)
}

export function (l: Logger).with_name(name: string) -> logr::LogSink {
    l.Formatter.add_name(name)
    return &l
}

export function (l: Logger).with_values(kv_list: [any]...) -> logr::LogSink {
    l.Formatter.add_values(kv_list)
    return &l
}

export function (l: Logger).with_call_depth(depth: integer) -> logr::LogSink {
    l.Formatter.add_call_depth(depth)
    return &l
}

// Underlier exposes access to the underlying logging implementation.  Since
// callers only have a logr.Logger, they have to know which implementation is
// in use, so this interface is less of an abstraction and more of way to test
// type conversion.
export interface Underlier {
    function get_underlying() -> StdLogger
}

// GetUnderlying returns the StdLogger underneath this logger.  Since StdLogger
// is itself an interface, the result may or may not be a Go log.Logger.
export function (l: Logger).get_underlying() -> StdLogger {
    return l.std
}
