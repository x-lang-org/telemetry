//x:build go1.21

/*
Copyright 2023 The logr Authors.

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

module logr

import context
import log.slog
import runtime
import time

let _: LogSink = &SlogSink_1 {}
let _: CallDepthLogSink = &SlogSink_1 {}
let _: Underlier = &SlogSink_1 {}

// Underlier is implemented by the LogSink returned by NewFromLogHandler.
export interface Underlier {
    function get_underlying() -> slog::Handler
}

// nameKey is used to log the `WithName` values as an additional attribute.
const NAME_KEY = "logger"
// errKey is used to log the error parameter of Error as an additional attribute.
const ERR_KEY = "err"

struct SlogSink_1 {
    call_depth: integer,
    name: string,
    handler: slog::Handler,
}

export function (mutable l: &SlogSink_1).init(info: RuntimeInfo) {
    l.call_depth = info.call_depth
}

export function (l: &SlogSink_1).get_underlying() -> slog::Handler {
    return l.handler
}

export function (l: &SlogSink_1).with_call_depth(depth: integer) -> LogSink {
    let mutable new_logger = *l
    new_logger.call_depth += depth
    return &new_logger
}

export function (l: &SlogSink_1).enabled(level: integer) -> boolean {
    return l.handler.enabled(context::background(), ((-level) as slog::Level))
}

export function (l: &SlogSink_1).info(level: integer, msg: string, kv_list: [any]...) {
    l.log(nil, msg, ((-level) as slog::Level), kv_list...)
}

export function (l: &SlogSink_1).error(err: Error, msg: string, kv_list: [any]...) {
    l.log(err, msg, slog::LEVEL_ERROR, kv_list...)
}

function (l: &SlogSink_1).log(err: Error, msg: string, level: slog::Level, kv_list: [any]...) {
    let pcs: [uintptr; 1] = ([uintptr; 1])::zero()
    runtime::callers(3 + l.call_depth, pcs[..])
    let record = slog::new_record(time::now(), level, msg, pcs[0])
    if l.name != "" {
        record.add_attrs(slog::string_val(NAME_KEY, l.name))
    }
    if err != nil {
        record.add_attrs(slog::any_val(ERR_KEY, err))
    }
    record.add(kv_list...)
    _ = l.handler.handle(context::background(), record)
}

export function (mutable l: SlogSink_1).with_name(name: string) -> LogSink {
    if l.name != "" {
        l.name += "/"
    }
    l.name += name
    return &l
}

export function (mutable l: SlogSink_1).with_values(kv_list: [any]...) -> LogSink {
    l.handler = l.handler.with_attrs(kv_list_to_attrs(kv_list...))
    return &l
}

function kv_list_to_attrs(kv_list: [any]...) -> [slog::Attr] {
    let record = slog::new_record(time::Time {}, 0, "", 0)
    record.add(kv_list...)
    let mutable attrs = ([slog::Attr])::with_capacity(record.num_attrs())
    record.attrs(function(attr: slog::Attr) -> boolean {
        attrs = attrs.appending(attr)
        return true
    })
    return attrs
}
