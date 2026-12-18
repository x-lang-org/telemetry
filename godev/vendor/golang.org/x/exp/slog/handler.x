// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module slog

import context
import fmt
import io
import reflect
import strconv
import sync
import time as time_pkg
import "golang.org/x/exp/slices"
import "golang.org/x/exp/slog/internal/buffer"

// A Handler handles log records produced by a Logger..
//
// A typical handler may print log records to standard error,
// or write them to a file or database, or perhaps augment them
// with additional attributes and pass them on to another handler.
//
// Any of the Handler's methods may be called concurrently with itself
// or with other methods. It is the responsibility of the Handler to
// manage this concurrency.
//
// Users of the slog package should not invoke Handler methods directly.
// They should use the methods of [Logger] instead.
export interface Handler {
    function enabled(context::Context, Level) -> boolean
    function handle(context::Context, Record) -> Error
    function with_attrs(attrs: [Attr]) -> Handler
    function with_group(name: string) -> Handler
}

struct DefaultHandler {
    ch: &CommonHandler,
    output: (calldepth: integer, message: string) -> Error,
}

function new_default_handler(output: (integer, string) -> Error) -> &DefaultHandler {
    return &DefaultHandler { ch: &CommonHandler { json: false }, output: output }
}

export function (self_recv: &DefaultHandler).enabled(_: context::Context, l: Level) -> boolean {
    return l >= LEVEL_INFO
}

// Collect the level, attributes and message in a string and
// write it with the default log.Logger.
// Let the log.Logger handle time and file/line.
export function (h: &DefaultHandler).handle(ctx: context::Context, r: Record) -> Error {
    let buf = buffer::new()
    buf.write_string(r.level.string())
    buf.write_byte(' ')
    buf.write_string(r.message)
    let state = h.ch.new_handle_state(buf, true, " ", nil)
    defer state.free()
    state.append_non_built_ins(r)
    return h.output(4, buf.string())
}

export function (h: &DefaultHandler).with_attrs(as_: [Attr]) -> Handler {
    return &DefaultHandler { ch: h.ch.with_attrs_1(as_), output: h.output }
}

export function (h: &DefaultHandler).with_group(name: string) -> Handler {
    return &DefaultHandler { ch: h.ch.with_group_1(name), output: h.output }
}

// HandlerOptions are options for a TextHandler or JSONHandler.
// A zero HandlerOptions consists entirely of default values.
export struct HandlerOptions {
    export add_source: boolean `json:"AddSource" xml:"AddSource,xdefault"`,
    export level: Leveler `json:"Level" xml:"Level,xdefault"`,
    export replace_attr: (groups: [string], a: Attr) -> Attr `json:"ReplaceAttr" xml:"ReplaceAttr,xdefault"`,
}

// Keys for "built-in" attributes.
// TimeKey is the key used by the built-in handlers for the time
// when the log method is called. The associated Value is a [time.Time].
export const TIME_KEY = "time"
// LevelKey is the key used by the built-in handlers for the level
// of the log call. The associated value is a [Level].
export const LEVEL_KEY = "level"
// MessageKey is the key used by the built-in handlers for the
// message of the log call. The associated value is a string.
export const MESSAGE_KEY = "msg"
// SourceKey is the key used by the built-in handlers for the source file
// and line of the log call. The associated value is a string.
export const SOURCE_KEY = "source"

struct CommonHandler {
    json: boolean,
    opts: HandlerOptions,
    preformatted_attrs: [byte],
    group_prefix: string,
    groups: [string],
    n_open_groups: integer,
    mu: sync::Mutex,
    w: io::Writer,
}

function (h: &CommonHandler).clone_1() -> &CommonHandler {
    return &CommonHandler { json: h.json, opts: h.opts, preformatted_attrs: slices::clip(h.preformatted_attrs), group_prefix: h.group_prefix, groups: slices::clip(h.groups), n_open_groups: h.n_open_groups, w: h.w }
}

// enabled reports whether l is greater than or equal to the
// minimum level.
function (h: &CommonHandler).enabled_1(l: Level) -> boolean {
    let mutable min_level = LEVEL_INFO
    if h.opts.level != nil {
        min_level = h.opts.level.level()
    }
    return l >= min_level
}

function (h: &CommonHandler).with_attrs_1(as_: [Attr]) -> &CommonHandler {
    let mutable h2 = h.clone_1()
    let prefix = buffer::new()
    defer prefix.free()
    prefix.write_string(h.group_prefix)
    let mutable state = h2.new_handle_state(((&h2.preformatted_attrs) as (&buffer::Buffer)), false, "", prefix)
    defer state.free()
    if h2.preformatted_attrs.length() > 0 {
        state.sep = h.attr_sep()
    }
    state.open_groups()
    for a in as_ {
        state.append_attr(a)
    }
    h2.group_prefix = state.prefix.string()
    h2.n_open_groups = h2.groups.length()
    return h2
}

function (h: &CommonHandler).with_group_1(name: string) -> &CommonHandler {
    if name == "" {
        return h
    }
    let mutable h2 = h.clone_1()
    h2.groups = h2.groups.appending(name)
    return h2
}

function (h: &CommonHandler).handle_1(r: Record) -> Error {
    let mutable state = h.new_handle_state(buffer::new(), true, "", nil)
    defer state.free()
    if h.json {
        state.buf.write_byte('{')
    }
    let state_groups = state.groups
    state.groups = nil
    let rep = h.opts.replace_attr
    if not r.time.is_zero() {
        let mutable key = TIME_KEY
        let val = r.time.round(0)
        if rep == nil {
            state.append_key(key)
            state.append_time(val)
        } else {
            state.append_attr(time(key, val))
        }
    }
    let mutable key_1 = LEVEL_KEY
    let val_1 = r.level
    if rep == nil {
        state.append_key(key_1)
        state.append_string(val_1.string())
    } else {
        state.append_attr(any_val(key_1, val_1))
    }
    if h.opts.add_source {
        state.append_attr(any_val(SOURCE_KEY, r.source()))
    }
    key_1 = MESSAGE_KEY
    let msg = r.message
    if rep == nil {
        state.append_key(key_1)
        state.append_string(msg)
    } else {
        state.append_attr(string_val(key_1, msg))
    }
    state.groups = state_groups
    state.append_non_built_ins(r)
    state.buf.write_byte('\n')
    h.mu.lock()
    defer h.mu.unlock()
    let (_, err) = h.w.write(*state.buf)
    return err
}

function (mutable s: &HandleState).append_non_built_ins(r: Record) {
    if s.h.preformatted_attrs.length() > 0 {
        s.buf.write_string(s.sep)
        s.buf.write(s.h.preformatted_attrs)
        s.sep = s.h.attr_sep()
    }
    s.prefix = buffer::new()
    defer s.prefix.free()
    s.prefix.write_string(s.h.group_prefix)
    s.open_groups()
    r.attrs(function(a: Attr) -> boolean {
        s.append_attr(a)
        return true
    })
    if s.h.json {
        for _ in s.h.groups {
            s.buf.write_byte('}')
        }
        s.buf.write_byte('}')
    }
}

// attrSep returns the separator between attributes.
function (h: &CommonHandler).attr_sep() -> string {
    if h.json {
        return ","
    }
    return " "
}

// handleState holds state for a single call to commonHandler.handle.
// The initial value of sep determines whether to emit a separator
// before the next key, after which it stays true.
struct HandleState {
    h: &CommonHandler,
    buf: &buffer::Buffer,
    free_buf: boolean,
    sep: string,
    prefix: &buffer::Buffer,
    groups: &[string],
}

let group_pool = sync::Pool { new: function() -> any {
    let s = ([string])::with_capacity(10)
    return &s
} }

function (h: &CommonHandler).new_handle_state(buf: &buffer::Buffer, free_buf: boolean, sep: string, prefix: &buffer::Buffer) -> HandleState {
    let mutable s = HandleState { h: h, buf: buf, free_buf: free_buf, sep: sep, prefix: prefix }
    if h.opts.replace_attr != nil {
        s.groups = assert_as<&[string]>(group_pool.get())
        *s.groups = (*s.groups).extend(h.groups[..<h.n_open_groups])
    }
    return s
}

function (s: &HandleState).free() {
    if s.free_buf {
        s.buf.free()
    }
    {
        let gs = s.groups
        if gs != nil {
            *gs = (*gs)[..<0]
            group_pool.put(gs)
        }
    }
}

function (s: &HandleState).open_groups() {
    for n in s.h.groups[s.h.n_open_groups..] {
        s.open_group(n)
    }
}

// Separator for group names and keys.
const KEY_COMPONENT_SEP = '.'

// openGroup starts a new group of attributes
// with the given name.
function (mutable s: &HandleState).open_group(name: string) {
    if s.h.json {
        s.append_key(name)
        s.buf.write_byte('{')
        s.sep = ""
    } else {
        s.prefix.write_string(name)
        s.prefix.write_byte(KEY_COMPONENT_SEP)
    }
    if s.groups != nil {
        *s.groups = (*s.groups).appending(name)
    }
}

// closeGroup ends the group with the given name.
function (mutable s: &HandleState).close_group(name: string) {
    if s.h.json {
        s.buf.write_byte('}')
    } else {
        (*s.prefix) = (*s.prefix)[..<(*s.prefix).length() - name.length() - 1]
    }
    s.sep = s.h.attr_sep()
    if s.groups != nil {
        *s.groups = (*s.groups)[..<(*s.groups).length() - 1]
    }
}

// appendAttr appends the Attr's key and value using app.
// It handles replacement and checking for an empty key.
// after replacement).
function (s: &HandleState).append_attr(mutable a: Attr) {
    {
        let rep = s.h.opts.replace_attr
        if (rep != nil) and (a.value.kind() != KIND_GROUP) {
            let mutable gs: [string] = nil
            if s.groups != nil {
                gs = *s.groups
            }
            a.value = a.value.resolve()
            a = rep(gs, a)
        }
    }
    a.value = a.value.resolve()
    if a.is_empty() {
        return
    }
    {
        let v = a.value
        if v.kind() == KIND_ANY {
            {
                let (src, ok) = try_as<&Source>(v.any())
                if ok {
                    if s.h.json {
                        a.value = src.group_1()
                    } else {
                        a.value = string_value(fmt::sprintf("%s:%d", src.file, src.line))
                    }
                }
            }
        }
    }
    if a.value.kind() == KIND_GROUP {
        let attrs = a.value.group()
        if attrs.length() > 0 {
            if a.key != "" {
                s.open_group(a.key)
            }
            for aa in attrs {
                s.append_attr(aa)
            }
            if a.key != "" {
                s.close_group(a.key)
            }
        }
    } else {
        s.append_key(a.key)
        s.append_value(a.value)
    }
}

function (s: &HandleState).append_error(err: Error) {
    s.append_string(fmt::sprintf("!ERROR:%v", err))
}

function (mutable s: &HandleState).append_key(key: string) {
    s.buf.write_string(s.sep)
    if s.prefix != nil {
        s.append_string(((*s.prefix) as string) + key)
    } else {
        s.append_string(key)
    }
    if s.h.json {
        s.buf.write_byte(':')
    } else {
        s.buf.write_byte('=')
    }
    s.sep = s.h.attr_sep()
}

function (s: &HandleState).append_string(str: string) {
    if s.h.json {
        s.buf.write_byte('"')
        *s.buf = append_escaped_json_string(*s.buf, str)
        s.buf.write_byte('"')
    } else {
        if needs_quoting(str) {
            *s.buf = strconv::append_quote(*s.buf, str)
        } else {
            s.buf.write_string(str)
        }
    }
}

function (s: &HandleState).append_value(v: Value) {
    defer function() {
        {
            let r = recover()
            if r != nil {
                {
                    let v_1 = reflect::value_of(v.any_field)
                    if (v_1.kind() == reflect::POINTER) and v_1.is_nil() {
                        s.append_string("<nil>")
                        return
                    }
                }
                s.append_string(fmt::sprintf("!PANIC: %v", r))
            }
        }
    }()
    let mutable err: Error = nil
    if s.h.json {
        err = append_json_value(s, v)
    } else {
        err = append_text_value(s, v)
    }
    if err != nil {
        s.append_error(err)
    }
}

function (s: &HandleState).append_time(t: time_pkg::Time) {
    if s.h.json {
        append_json_time(s, t)
    } else {
        write_time_rfc3339_millis(s.buf, t)
    }
}

// This takes half the time of Time.AppendFormat.
function write_time_rfc3339_millis(buf: &buffer::Buffer, t: time_pkg::Time) {
    let (year, month, day) = t.date()
    buf.write_pos_int_width(year, 4)
    buf.write_byte('-')
    buf.write_pos_int_width((month as integer), 2)
    buf.write_byte('-')
    buf.write_pos_int_width(day, 2)
    buf.write_byte('T')
    let (hour, min_1, sec) = t.clock()
    buf.write_pos_int_width(hour, 2)
    buf.write_byte(':')
    buf.write_pos_int_width(min_1, 2)
    buf.write_byte(':')
    buf.write_pos_int_width(sec, 2)
    let ns = t.nanosecond()
    buf.write_byte('.')
    buf.write_pos_int_width(ns / 1e6, 3)
    let (_, offset_seconds) = t.zone()
    if offset_seconds == 0 {
        buf.write_byte('Z')
    } else {
        let mutable offset_minutes = offset_seconds / 60
        if offset_minutes < 0 {
            buf.write_byte('-')
            offset_minutes = -offset_minutes
        } else {
            buf.write_byte('+')
        }
        buf.write_pos_int_width(offset_minutes / 60, 2)
        buf.write_byte(':')
        buf.write_pos_int_width(offset_minutes % 60, 2)
    }
}
