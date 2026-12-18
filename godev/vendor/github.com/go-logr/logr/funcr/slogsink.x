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

module funcr

import context
import log.slog
import "github.com/go-logr/logr"

let _: logr::SlogSink = &Fnlogger {}

const EXTRA_SLOG_SINK_DEPTH = 3

export function (l: Fnlogger).handle(_: context::Context, record: slog::Record) -> Error {
    let mutable kv_list = ([any])::with_capacity(2 * record.num_attrs())
    record.attrs(function(attr: slog::Attr) -> boolean {
        kv_list = attr_to_k_vs(attr, kv_list, l.opts.max_log_depth)
        return true
    })
    if record.level >= slog::LEVEL_ERROR {
        l.with_call_depth(EXTRA_SLOG_SINK_DEPTH).error(nil, record.message, kv_list...)
    } else {
        let level = l.level_from_slog(record.level)
        l.with_call_depth(EXTRA_SLOG_SINK_DEPTH).info(level, record.message, kv_list...)
    }
    return nil
}

export function (l: Fnlogger).with_attrs(attrs: [slog::Attr]) -> logr::SlogSink {
    let mutable kv_list = ([any])::with_capacity(2 * attrs.length())
    for attr in attrs {
        kv_list = attr_to_k_vs(attr, kv_list, l.opts.max_log_depth)
    }
    l.add_values(kv_list)
    return &l
}

export function (l: Fnlogger).with_group(name: string) -> logr::SlogSink {
    l.start_group(name)
    return &l
}

// attrToKVs appends a slog.Attr to a logr-style kvList.  It handle slog Groups
// and other details of slog.  maxDepth bounds recursion into nested groups so a
// deeply-nested slog.Group cannot exhaust the stack; it is decremented per group
// level and starts at the Formatter's MaxLogDepth (past which the formatter would
// truncate the rendering anyway).
function attr_to_k_vs(attr: slog::Attr, mutable kv_list: [any], max_depth: integer) -> [any] {
    let attr_val = attr.value.resolve()
    if attr_val.kind() == slog::KIND_GROUP {
        if max_depth <= 0 {
            if attr.key != "" {
                kv_list = kv_list.appending_all([attr.key, "<max-log-depth-exceeded>"])
            }
            return kv_list
        }
        let group_val = attr_val.group()
        let mutable grp_k_vs = ([any])::with_capacity(2 * group_val.length())
        for attr_1 in group_val {
            grp_k_vs = attr_to_k_vs(attr_1, grp_k_vs, max_depth - 1)
        }
        if attr.key == "" {
            kv_list = kv_list.extend(grp_k_vs)
        } else {
            kv_list = kv_list.appending_all([attr.key, (grp_k_vs as PseudoStruct)])
        }
    } else if attr.key != "" {
        kv_list = kv_list.appending_all([attr.key, attr_val.any()])
    }
    return kv_list
}

// levelFromSlog adjusts the level by the logger's verbosity and negates it.
// It ensures that the result is >= 0. This is necessary because the result is
// passed to a LogSink and that API did not historically document whether
// levels could be negative or what that meant.
//
// Some example usage:
//
//	logrV0 := getMyLogger()
//	logrV2 := logrV0.V(2)
//	slogV2 := slog.New(logr.ToSlogHandler(logrV2))
//	slogV2.Debug("msg") // =~ logrV2.V(4) =~ logrV0.V(6)
//	slogV2.Info("msg")  // =~  logrV2.V(0) =~ logrV0.V(2)
//	slogv2.Warn("msg")  // =~ logrV2.V(-4) =~ logrV0.V(0)
function (l: Fnlogger).level_from_slog(level: slog::Level) -> integer {
    let mutable result = -level
    if result < 0 {
        result = 0
    }
    return (result as integer)
}
