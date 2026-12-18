/*
 *
 * Copyright 2024 gRPC authors.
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

module internal

import encoding.json
import fmt
import io
import log
import os

// LoggerV2 does underlying logging work for grpclog.
export interface LoggerV2 {
    function info(args: [any]...)
    function infoln(args: [any]...)
    function infof(format: string, args: [any]...)
    function warning(args: [any]...)
    function warningln(args: [any]...)
    function warningf(format: string, args: [any]...)
    function error(args: [any]...)
    function errorln(args: [any]...)
    function errorf(format: string, args: [any]...)
    function fatal(args: [any]...)
    function fatalln(args: [any]...)
    function fatalf(format: string, args: [any]...)
    function v(l: integer) -> boolean
}

// DepthLoggerV2 logs at a specified call frame. If a LoggerV2 also implements
// DepthLoggerV2, the below functions will be called with the appropriate stack
// depth set for trivial functions the logger may ignore.
//
// # Experimental
//
// Notice: This type is EXPERIMENTAL and may be changed or removed in a
// later release.
export interface DepthLoggerV2 extends LoggerV2 {
    function info_depth(depth: integer, args: [any]...)
    function warning_depth(depth: integer, args: [any]...)
    function error_depth(depth: integer, args: [any]...)
    function fatal_depth(depth: integer, args: [any]...)
}

// infoLog indicates Info severity.
const INFO_LOG: integer = 0
// warningLog indicates Warning severity.
const WARNING_LOG: integer = 1
// errorLog indicates Error severity.
const ERROR_LOG: integer = 2
// fatalLog indicates Fatal severity.
const FATAL_LOG: integer = 3

// severityName contains the string representation of each severity.
let severity_name = ([string]) { INFO_LOG: "INFO", WARNING_LOG: "WARNING", ERROR_LOG: "ERROR", FATAL_LOG: "FATAL" }

// sprintf is fmt.Sprintf.
// These vars exist to make it possible to test that expensive format calls aren't made unnecessarily.
let sprintf = fmt::sprintf

// sprint is fmt.Sprint.
// These vars exist to make it possible to test that expensive format calls aren't made unnecessarily.
let sprint = fmt::sprint

// sprintln is fmt.Sprintln.
// These vars exist to make it possible to test that expensive format calls aren't made unnecessarily.
let sprintln = fmt::sprintln

// exit is os.Exit.
// This var exists to make it possible to test functions calling os.Exit.
let exit = os::exit

// loggerT is the default logger used by grpclog.
struct LoggerT {
    m: [&log::Logger],
    v_field: integer,
    json_format: boolean,
}

function (g: &LoggerT).output(severity: integer, s: string) {
    let sev_str = severity_name[severity]
    if not g.json_format {
        g.m[severity].output(2, sev_str + ": " + s)
        return
    }
    let (b, _) = json::marshal(({string: string}) { "severity": sev_str, "message": s })
    g.m[severity].output(2, (b as string))
}

function (g: &LoggerT).printf_1(severity: integer, format: string, args: [any]...) {
    {
        let lg = g.m[severity]
        if lg.writer() == io::discard {
            return
        }
    }
    g.output(severity, sprintf(format, args...))
}

function (g: &LoggerT).print_1(severity: integer, v: [any]...) {
    {
        let lg = g.m[severity]
        if lg.writer() == io::discard {
            return
        }
    }
    g.output(severity, sprint(v...))
}

function (g: &LoggerT).println_1(severity: integer, v: [any]...) {
    {
        let lg = g.m[severity]
        if lg.writer() == io::discard {
            return
        }
    }
    g.output(severity, sprintln(v...))
}

export function (g: &LoggerT).info(args: [any]...) {
    g.print_1(INFO_LOG, args...)
}

export function (g: &LoggerT).infoln(args: [any]...) {
    g.println_1(INFO_LOG, args...)
}

export function (g: &LoggerT).infof(format: string, args: [any]...) {
    g.printf_1(INFO_LOG, format, args...)
}

export function (g: &LoggerT).warning(args: [any]...) {
    g.print_1(WARNING_LOG, args...)
}

export function (g: &LoggerT).warningln(args: [any]...) {
    g.println_1(WARNING_LOG, args...)
}

export function (g: &LoggerT).warningf(format: string, args: [any]...) {
    g.printf_1(WARNING_LOG, format, args...)
}

export function (g: &LoggerT).error(args: [any]...) {
    g.print_1(ERROR_LOG, args...)
}

export function (g: &LoggerT).errorln(args: [any]...) {
    g.println_1(ERROR_LOG, args...)
}

export function (g: &LoggerT).errorf(format: string, args: [any]...) {
    g.printf_1(ERROR_LOG, format, args...)
}

export function (g: &LoggerT).fatal(args: [any]...) {
    g.print_1(FATAL_LOG, args...)
    exit(1)
}

export function (g: &LoggerT).fatalln(args: [any]...) {
    g.println_1(FATAL_LOG, args...)
    exit(1)
}

export function (g: &LoggerT).fatalf(format: string, args: [any]...) {
    g.printf_1(FATAL_LOG, format, args...)
    exit(1)
}

export function (g: &LoggerT).v(l: integer) -> boolean {
    return l <= g.v_field
}

// LoggerV2Config configures the LoggerV2 implementation.
export struct LoggerV2Config {
    export verbosity: integer `json:"Verbosity" xml:"Verbosity,xdefault"`,
    export format_json: boolean `json:"FormatJSON" xml:"FormatJSON,xdefault"`,
}

// combineLoggers returns a combined logger for both higher & lower severity logs,
// or only one if the other is io.Discard.
//
// This uses io.Discard instead of io.MultiWriter when all loggers
// are set to io.Discard. Both this package and the standard log package have
// significant optimizations for io.Discard, which io.MultiWriter lacks (as of
// this writing).
function combine_loggers(lower: io::Writer, higher: io::Writer) -> io::Writer {
    if lower == io::discard {
        return higher
    }
    if higher == io::discard {
        return lower
    }
    return io::multi_writer(lower, higher)
}

// NewLoggerV2 creates a new LoggerV2 instance with the provided configuration.
// The infoW, warningW, and errorW writers are used to write log messages of
// different severity levels.
export function new_logger_v2(info_w: io::Writer, mutable warning_w: io::Writer, mutable error_w: io::Writer, c: LoggerV2Config) -> LoggerV2 {
    let mutable flag = log::LSTD_FLAGS
    if c.format_json {
        flag = 0
    }
    warning_w = combine_loggers(info_w, warning_w)
    error_w = combine_loggers(error_w, warning_w)
    let fatal_w = error_w
    let m = ([&log::Logger]) { log::new(info_w, "", flag), log::new(warning_w, "", flag), log::new(error_w, "", flag), log::new(fatal_w, "", flag) }
    return &LoggerT { m: m, v_field: c.verbosity, json_format: c.format_json }
}
