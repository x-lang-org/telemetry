// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module slog

import context
import log as log_pkg
import runtime
import sync.atomic
import time as time_pkg
import "golang.org/x/exp/slog/internal"

let mutable default_logger: atomic::Value

function init() {
    default_logger.store(new(new_default_handler(log_pkg::output)))
}

// Default returns the default Logger.
export function default() -> &Logger {
    return assert_as<&Logger>(default_logger.load())
}

// SetDefault makes l the default Logger.
// After this call, output from the log package's default Logger
// (as with [log.Print], etc.) will be logged at LevelInfo using l's Handler.
export function set_default(l: &Logger) {
    default_logger.store(l)
    {
        let (_, ok) = try_as<&DefaultHandler>(l.handler())
        if not ok {
            let capture_pc = (log_pkg::flags() & (log_pkg::LSHORTFILE | log_pkg::LLONGFILE)) != 0
            log_pkg::set_output(&HandlerWriter { h: l.handler(), level: LEVEL_INFO, capture_pc: capture_pc })
            log_pkg::set_flags(0)
        }
    }
}

// handlerWriter is an io.Writer that calls a Handler.
// It is used to link the default log.Logger to the default slog.Logger.
struct HandlerWriter {
    h: Handler,
    level: Level,
    capture_pc: boolean,
}

export function (w: &HandlerWriter).write(mutable buf: [byte]) -> (integer, Error) {
    if not w.h.enabled(context::background(), w.level) {
        return (0, nil)
    }
    let mutable pc: uintptr = 0
    if not internal::ignore_pc and w.capture_pc {
        let pcs: [uintptr; 1] = ([uintptr; 1])::zero()
        runtime::callers(4, pcs[..])
        pc = pcs[0]
    }
    let orig_len = buf.length()
    if (buf.length() > 0) and (buf[buf.length() - 1] == '\n') {
        buf = buf[..<buf.length() - 1]
    }
    let r = new_record(time_pkg::now(), w.level, (buf as string), pc)
    return (orig_len, w.h.handle(context::background(), r))
}

// A Logger records structured information about each call to its
// Log, Debug, Info, Warn, and Error methods.
// For each call, it creates a Record and passes it to a Handler.
//
// To create a new Logger, call [New] or a Logger method
// that begins "With".
export struct Logger {
    handler_field: Handler,
}

function (l: &Logger).clone_1() -> &Logger {
    let c = *l
    return &c
}

// Handler returns l's Handler.
export function (l: &Logger).handler() -> Handler {
    return l.handler_field
}

// With returns a new Logger that includes the given arguments, converted to
// Attrs as in [Logger.Log].
// The Attrs will be added to each output from the Logger.
// The new Logger shares the old Logger's context.
// The new Logger's handler is the result of calling WithAttrs on the receiver's
// handler.
export function (l: &Logger).with(args: [any]...) -> &Logger {
    let mutable c = l.clone_1()
    c.handler_field = l.handler_field.with_attrs(args_to_attr_slice(args))
    return c
}

// WithGroup returns a new Logger that starts a group. The keys of all
// attributes added to the Logger will be qualified by the given name.
// (How that qualification happens depends on the [Handler.WithGroup]
// method of the Logger's Handler.)
// The new Logger shares the old Logger's context.
//
// The new Logger's handler is the result of calling WithGroup on the receiver's
// handler.
export function (l: &Logger).with_group(name: string) -> &Logger {
    let mutable c = l.clone_1()
    c.handler_field = l.handler_field.with_group(name)
    return c
}

// New creates a new Logger with the given non-nil Handler and a nil context.
export function new(h: Handler) -> &Logger {
    if h == nil {
        panic("nil Handler")
    }
    return &Logger { handler_field: h }
}

// With calls Logger.With on the default logger.
export function with(args: [any]...) -> &Logger {
    return default().with(args...)
}

// Enabled reports whether l emits log records at the given context and level.
export function (l: &Logger).enabled(mutable ctx: context::Context, level: Level) -> boolean {
    if ctx == nil {
        ctx = context::background()
    }
    return l.handler().enabled(ctx, level)
}

// NewLogLogger returns a new log.Logger such that each call to its Output method
// dispatches a Record to the specified handler. The logger acts as a bridge from
// the older log API to newer structured logging handlers.
export function new_log_logger(h: Handler, level: Level) -> &log_pkg::Logger {
    return log_pkg::new(&HandlerWriter { h: h, level: level, capture_pc: true }, "", 0)
}

// Log emits a log record with the current time and the given level and message.
// The Record's Attrs consist of the Logger's attributes followed by
// the Attrs specified by args.
//
// The attribute arguments are processed as follows:
//   - If an argument is an Attr, it is used as is.
//   - If an argument is a string and this is not the last argument,
//     the following argument is treated as the value and the two are combined
//     into an Attr.
//   - Otherwise, the argument is treated as a value with key "!BADKEY".
export function (l: &Logger).log(ctx: context::Context, level: Level, msg: string, args: [any]...) {
    l.log_1(ctx, level, msg, args...)
}

// LogAttrs is a more efficient version of [Logger.Log] that accepts only Attrs.
export function (l: &Logger).log_attrs(ctx: context::Context, level: Level, msg: string, attrs: [Attr]...) {
    l.log_attrs_1(ctx, level, msg, attrs...)
}

// Debug logs at LevelDebug.
export function (l: &Logger).debug(msg: string, args: [any]...) {
    l.log_1(nil, LEVEL_DEBUG, msg, args...)
}

// DebugContext logs at LevelDebug with the given context.
export function (l: &Logger).debug_context(ctx: context::Context, msg: string, args: [any]...) {
    l.log_1(ctx, LEVEL_DEBUG, msg, args...)
}

// DebugCtx logs at LevelDebug with the given context.
// Deprecated: Use Logger.DebugContext.
export function (l: &Logger).debug_ctx(ctx: context::Context, msg: string, args: [any]...) {
    l.log_1(ctx, LEVEL_DEBUG, msg, args...)
}

// Info logs at LevelInfo.
export function (l: &Logger).info(msg: string, args: [any]...) {
    l.log_1(nil, LEVEL_INFO, msg, args...)
}

// InfoContext logs at LevelInfo with the given context.
export function (l: &Logger).info_context(ctx: context::Context, msg: string, args: [any]...) {
    l.log_1(ctx, LEVEL_INFO, msg, args...)
}

// InfoCtx logs at LevelInfo with the given context.
// Deprecated: Use Logger.InfoContext.
export function (l: &Logger).info_ctx(ctx: context::Context, msg: string, args: [any]...) {
    l.log_1(ctx, LEVEL_INFO, msg, args...)
}

// Warn logs at LevelWarn.
export function (l: &Logger).warn(msg: string, args: [any]...) {
    l.log_1(nil, LEVEL_WARN, msg, args...)
}

// WarnContext logs at LevelWarn with the given context.
export function (l: &Logger).warn_context(ctx: context::Context, msg: string, args: [any]...) {
    l.log_1(ctx, LEVEL_WARN, msg, args...)
}

// WarnCtx logs at LevelWarn with the given context.
// Deprecated: Use Logger.WarnContext.
export function (l: &Logger).warn_ctx(ctx: context::Context, msg: string, args: [any]...) {
    l.log_1(ctx, LEVEL_WARN, msg, args...)
}

// Error logs at LevelError.
export function (l: &Logger).error(msg: string, args: [any]...) {
    l.log_1(nil, LEVEL_ERROR, msg, args...)
}

// ErrorContext logs at LevelError with the given context.
export function (l: &Logger).error_context(ctx: context::Context, msg: string, args: [any]...) {
    l.log_1(ctx, LEVEL_ERROR, msg, args...)
}

// ErrorCtx logs at LevelError with the given context.
// Deprecated: Use Logger.ErrorContext.
export function (l: &Logger).error_ctx(ctx: context::Context, msg: string, args: [any]...) {
    l.log_1(ctx, LEVEL_ERROR, msg, args...)
}

// log is the low-level logging method for methods that take ...any.
// It must always be called directly by an exported logging method
// or function, because it uses a fixed call depth to obtain the pc.
function (l: &Logger).log_1(mutable ctx: context::Context, level: Level, msg: string, args: [any]...) {
    if not l.enabled(ctx, level) {
        return
    }
    let mutable pc: uintptr = 0
    if not internal::ignore_pc {
        let pcs: [uintptr; 1] = ([uintptr; 1])::zero()
        runtime::callers(3, pcs[..])
        pc = pcs[0]
    }
    let r = new_record(time_pkg::now(), level, msg, pc)
    r.add(args...)
    if ctx == nil {
        ctx = context::background()
    }
    _ = l.handler().handle(ctx, r)
}

// logAttrs is like [Logger.log], but for methods that take ...Attr.
function (l: &Logger).log_attrs_1(mutable ctx: context::Context, level: Level, msg: string, attrs: [Attr]...) {
    if not l.enabled(ctx, level) {
        return
    }
    let mutable pc: uintptr = 0
    if not internal::ignore_pc {
        let pcs: [uintptr; 1] = ([uintptr; 1])::zero()
        runtime::callers(3, pcs[..])
        pc = pcs[0]
    }
    let r = new_record(time_pkg::now(), level, msg, pc)
    r.add_attrs(attrs...)
    if ctx == nil {
        ctx = context::background()
    }
    _ = l.handler().handle(ctx, r)
}

// Debug calls Logger.Debug on the default logger.
export function debug(msg: string, args: [any]...) {
    default().log_1(nil, LEVEL_DEBUG, msg, args...)
}

// DebugContext calls Logger.DebugContext on the default logger.
export function debug_context(ctx: context::Context, msg: string, args: [any]...) {
    default().log_1(ctx, LEVEL_DEBUG, msg, args...)
}

// Info calls Logger.Info on the default logger.
export function info(msg: string, args: [any]...) {
    default().log_1(nil, LEVEL_INFO, msg, args...)
}

// InfoContext calls Logger.InfoContext on the default logger.
export function info_context(ctx: context::Context, msg: string, args: [any]...) {
    default().log_1(ctx, LEVEL_INFO, msg, args...)
}

// Warn calls Logger.Warn on the default logger.
export function warn(msg: string, args: [any]...) {
    default().log_1(nil, LEVEL_WARN, msg, args...)
}

// WarnContext calls Logger.WarnContext on the default logger.
export function warn_context(ctx: context::Context, msg: string, args: [any]...) {
    default().log_1(ctx, LEVEL_WARN, msg, args...)
}

// Error calls Logger.Error on the default logger.
export function error_val(msg: string, args: [any]...) {
    default().log_1(nil, LEVEL_ERROR, msg, args...)
}

// ErrorContext calls Logger.ErrorContext on the default logger.
export function error_context(ctx: context::Context, msg: string, args: [any]...) {
    default().log_1(ctx, LEVEL_ERROR, msg, args...)
}

// DebugCtx calls Logger.DebugContext on the default logger.
// Deprecated: call DebugContext.
export function debug_ctx(ctx: context::Context, msg: string, args: [any]...) {
    default().log_1(ctx, LEVEL_DEBUG, msg, args...)
}

// InfoCtx calls Logger.InfoContext on the default logger.
// Deprecated: call InfoContext.
export function info_ctx(ctx: context::Context, msg: string, args: [any]...) {
    default().log_1(ctx, LEVEL_INFO, msg, args...)
}

// WarnCtx calls Logger.WarnContext on the default logger.
// Deprecated: call WarnContext.
export function warn_ctx(ctx: context::Context, msg: string, args: [any]...) {
    default().log_1(ctx, LEVEL_WARN, msg, args...)
}

// ErrorCtx calls Logger.ErrorContext on the default logger.
// Deprecated: call ErrorContext.
export function error_ctx(ctx: context::Context, msg: string, args: [any]...) {
    default().log_1(ctx, LEVEL_ERROR, msg, args...)
}

// Log calls Logger.Log on the default logger.
export function log(ctx: context::Context, level: Level, msg: string, args: [any]...) {
    default().log_1(ctx, level, msg, args...)
}

// LogAttrs calls Logger.LogAttrs on the default logger.
export function log_attrs(ctx: context::Context, level: Level, msg: string, attrs: [Attr]...) {
    default().log_attrs_1(ctx, level, msg, attrs...)
}
