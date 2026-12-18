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

// Logger mimics golang's standard Logger as an interface.
//
// Deprecated: use LoggerV2.
export interface Logger {
    function fatal(args: [any]...)
    function fatalf(format: string, args: [any]...)
    function fatalln(args: [any]...)
    function print(args: [any]...)
    function printf(format: string, args: [any]...)
    function println(args: [any]...)
}

// LoggerWrapper wraps Logger into a LoggerV2.
export struct LoggerWrapper {
    export Logger,
}

// Info logs to INFO log. Arguments are handled in the manner of fmt.Print.
export function (l: &LoggerWrapper).info(args: [any]...) {
    l.Logger.print(args...)
}

// Infoln logs to INFO log. Arguments are handled in the manner of fmt.Println.
export function (l: &LoggerWrapper).infoln(args: [any]...) {
    l.Logger.println(args...)
}

// Infof logs to INFO log. Arguments are handled in the manner of fmt.Printf.
export function (l: &LoggerWrapper).infof(format: string, args: [any]...) {
    l.Logger.printf(format, args...)
}

// Warning logs to WARNING log. Arguments are handled in the manner of fmt.Print.
export function (l: &LoggerWrapper).warning(args: [any]...) {
    l.Logger.print(args...)
}

// Warningln logs to WARNING log. Arguments are handled in the manner of fmt.Println.
export function (l: &LoggerWrapper).warningln(args: [any]...) {
    l.Logger.println(args...)
}

// Warningf logs to WARNING log. Arguments are handled in the manner of fmt.Printf.
export function (l: &LoggerWrapper).warningf(format: string, args: [any]...) {
    l.Logger.printf(format, args...)
}

// Error logs to ERROR log. Arguments are handled in the manner of fmt.Print.
export function (l: &LoggerWrapper).error(args: [any]...) {
    l.Logger.print(args...)
}

// Errorln logs to ERROR log. Arguments are handled in the manner of fmt.Println.
export function (l: &LoggerWrapper).errorln(args: [any]...) {
    l.Logger.println(args...)
}

// Errorf logs to ERROR log. Arguments are handled in the manner of fmt.Printf.
export function (l: &LoggerWrapper).errorf(format: string, args: [any]...) {
    l.Logger.printf(format, args...)
}

// V reports whether verbosity level l is at least the requested verbose level.
export function (self_recv: &LoggerWrapper).v(_: integer) -> boolean {
    return true
}
