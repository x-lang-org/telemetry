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

struct SlogHandler {
    sink: LogSink,
    slog_sink: SlogSink,
    group_prefix: string,
    level_bias: slog::Level,
}

let _: slog::Handler = &SlogHandler {}

// groupSeparator is used to concatenate WithGroup names and attribute keys.
const GROUP_SEPARATOR = "."

// GetLevel is used for black box unit testing.
export function (l: &SlogHandler).get_level() -> slog::Level {
    return l.level_bias
}

export function (l: &SlogHandler).enabled(_: context::Context, level: slog::Level) -> boolean {
    return (l.sink != nil) and ((level >= slog::LEVEL_ERROR) or l.sink.enabled(l.level_from_slog(level)))
}

export function (l: &SlogHandler).handle(ctx: context::Context, mutable record: slog::Record) -> Error {
    if l.slog_sink != nil {
        if record.level < slog::LEVEL_ERROR {
            record.level -= l.level_bias
        }
        return l.slog_sink.handle(ctx, record)
    }
    let mutable kv_list = ([any])::with_capacity(2 * record.num_attrs())
    record.attrs(function(attr: slog::Attr) -> boolean {
        kv_list = attr_to_k_vs(attr, l.group_prefix, kv_list)
        return true
    })
    if record.level >= slog::LEVEL_ERROR {
        l.sink_with_call_depth().error(nil, record.message, kv_list...)
    } else {
        let level = l.level_from_slog(record.level)
        l.sink_with_call_depth().info(level, record.message, kv_list...)
    }
    return nil
}

// sinkWithCallDepth adjusts the stack unwinding so that when Error or Info
// are called by Handle, code in slog gets skipped.
//
// This offset currently (Go 1.21.0) works for calls through
// slog.New(ToSlogHandler(...)).  There's no guarantee that the call
// chain won't change. Wrapping the handler will also break unwinding. It's
// still better than not adjusting at all....
//
// This cannot be done when constructing the handler because FromSlogHandler needs
// access to the original sink without this adjustment. A second copy would
// work, but then WithAttrs would have to be called for both of them.
function (l: &SlogHandler).sink_with_call_depth() -> LogSink {
    {
        let (sink, ok) = try_as<CallDepthLogSink>(l.sink)
        if ok {
            return sink.with_call_depth(2)
        }
    }
    return l.sink
}

export function (l: &SlogHandler).with_attrs(attrs: [slog::Attr]) -> slog::Handler {
    if (l.sink == nil) or (attrs.length() == 0) {
        return l
    }
    let mutable clone = *l
    if l.slog_sink != nil {
        clone.slog_sink = l.slog_sink.with_attrs(attrs)
        clone.sink = clone.slog_sink
    } else {
        let mutable kv_list = ([any])::with_capacity(2 * attrs.length())
        for attr in attrs {
            kv_list = attr_to_k_vs(attr, l.group_prefix, kv_list)
        }
        clone.sink = l.sink.with_values(kv_list...)
    }
    return &clone
}

export function (l: &SlogHandler).with_group(name: string) -> slog::Handler {
    if l.sink == nil {
        return l
    }
    if name == "" {
        return l
    }
    let mutable clone = *l
    if l.slog_sink != nil {
        clone.slog_sink = l.slog_sink.with_group(name)
        clone.sink = clone.slog_sink
    } else {
        clone.group_prefix = add_prefix(clone.group_prefix, name)
    }
    return &clone
}

// attrToKVs appends a slog.Attr to a logr-style kvList.  It handle slog Groups
// and other details of slog.
function attr_to_k_vs(attr: slog::Attr, group_prefix: string, mutable kv_list: [any]) -> [any] {
    let attr_val = attr.value.resolve()
    if attr_val.kind() == slog::KIND_GROUP {
        let group_val = attr_val.group()
        let mutable grp_k_vs = ([any])::with_capacity(2 * group_val.length())
        let mutable prefix = group_prefix
        if attr.key != "" {
            prefix = add_prefix(group_prefix, attr.key)
        }
        for attr_1 in group_val {
            grp_k_vs = attr_to_k_vs(attr_1, prefix, grp_k_vs)
        }
        kv_list = kv_list.extend(grp_k_vs)
    } else if attr.key != "" {
        kv_list = kv_list.appending_all([add_prefix(group_prefix, attr.key), attr_val.any()])
    }
    return kv_list
}

function add_prefix(prefix: string, name: string) -> string {
    if prefix == "" {
        return name
    }
    if name == "" {
        return prefix
    }
    return prefix + GROUP_SEPARATOR + name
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
function (l: &SlogHandler).level_from_slog(level: slog::Level) -> integer {
    let mutable result = -level
    result += l.level_bias
    if result < 0 {
        result = 0
    }
    return (result as integer)
}
