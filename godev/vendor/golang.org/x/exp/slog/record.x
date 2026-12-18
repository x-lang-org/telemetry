// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module slog

import runtime
import time as time_pkg
import "golang.org/x/exp/slices"

const N_ATTRS_INLINE = 5

// A Record holds information about a log event.
// Copies of a Record share state.
// Do not modify a Record after handing out a copy to it.
// Use [Record.Clone] to create a copy with no shared state.
export struct Record {
    export time: time_pkg::Time `json:"Time" xml:"Time,xdefault"`,
    export message: string `json:"Message" xml:"Message,xdefault"`,
    export level: Level `json:"Level" xml:"Level,xdefault"`,
    export pc: uintptr `json:"PC" xml:"PC,xdefault"`,
    front: [Attr; N_ATTRS_INLINE],
    n_front: integer,
    back: [Attr],
}

// NewRecord creates a Record from the given arguments.
// Use [Record.AddAttrs] to add attributes to the Record.
//
// NewRecord is intended for logging APIs that want to support a [Handler] as
// a backend.
export function new_record(t: time_pkg::Time, level: Level, msg: string, pc: uintptr) -> Record {
    return Record { time: t, message: msg, level: level, pc: pc }
}

// Clone returns a copy of the record with no shared state.
// The original record and the clone can both be modified
// without interfering with each other.
export function (mutable r: Record).clone() -> Record {
    r.back = slices::clip(r.back)
    return r
}

// NumAttrs returns the number of attributes in the Record.
export function (r: Record).num_attrs() -> integer {
    return r.n_front + r.back.length()
}

// Attrs calls f on each Attr in the Record.
// Iteration stops if f returns false.
export function (r: Record).attrs(f: (Attr) -> boolean) {
    {
        let mutable i = 0
        while i < r.n_front {
            if not f(r.front[i]) {
                return
            }
            i += 1
        }
    }
    for a in r.back {
        if not f(a) {
            return
        }
    }
}

// AddAttrs appends the given Attrs to the Record's list of Attrs.
export function (mutable r: &Record).add_attrs(attrs: [Attr]...) {
    let n = r.front[r.n_front..].copy_from(attrs)
    r.n_front += n
    if r.back.capacity() > r.back.length() {
        let end = r.back[..<r.back.length() + 1][r.back.length()]
        if not end.is_empty() {
            panic("copies of a slog.Record were both modified")
        }
    }
    r.back = r.back.extend(attrs[n..])
}

// Add converts the args to Attrs as described in [Logger.Log],
// then appends the Attrs to the Record's list of Attrs.
export function (mutable r: &Record).add(mutable args: [any]...) {
    let mutable a: Attr = Attr {}
    while args.length() > 0 {
        (a, args) = args_to_attr(args)
        if r.n_front < r.front.length() {
            r.front[r.n_front] = a
            r.n_front += 1
        } else {
            if r.back == nil {
                r.back = ([Attr])::with_capacity(count_attrs(args))
            }
            r.back = r.back.appending(a)
        }
    }
}

// countAttrs returns the number of Attrs that would be created from args.
function count_attrs(args: [any]) -> integer {
    let mutable n = 0
    {
        let mutable i = 0
        while i < args.length() {
            n += 1
            {
                let (_, ok) = try_as<string>(args[i])
                if ok {
                    i += 1
                }
            }
            i += 1
        }
    }
    return n
}

const BAD_KEY = "!BADKEY"

// argsToAttr turns a prefix of the nonempty args slice into an Attr
// and returns the unconsumed portion of the slice.
// If args[0] is an Attr, it returns it.
// If args[0] is a string, it treats the first two elements as
// a key-value pair.
// Otherwise, it treats args[0] as a value with a missing key.
function args_to_attr(args: [any]) -> (Attr, [any]) {
    when args[0] is {
        string as x => {
            if args.length() == 1 {
                return (string_val(BAD_KEY, x), nil)
            }
            return (any_val(x, args[1]), args[2..])
        }
        Attr as x => {
            return (x, args[1..])
        }
        _ => {
            let x = args[0]
            return (any_val(BAD_KEY, x), args[1..])
        }
    }
}

// Source describes the location of a line of source code.
export struct Source {
    export function: string `json:"function" xml:"Function,xdefault"`,
    export file: string `json:"file" xml:"File,xdefault"`,
    export line: integer `json:"line" xml:"Line,xdefault"`,
}

// attrs returns the non-zero fields of s as a slice of attrs.
// It is similar to a LogValue method, but we don't want Source
// to implement LogValuer because it would be resolved before
// the ReplaceAttr function was called.
function (s: &Source).group_1() -> Value {
    let mutable as_: [Attr] = nil
    if s.function != "" {
        as_ = as_.appending(string_val("function", s.function))
    }
    if s.file != "" {
        as_ = as_.appending(string_val("file", s.file))
    }
    if s.line != 0 {
        as_ = as_.appending(int_val("line", s.line))
    }
    return group_value(as_...)
}

// source returns a Source for the log event.
// If the Record was created without the necessary information,
// or if the location is unavailable, it returns a non-nil *Source
// with zero fields.
function (r: Record).source() -> &Source {
    let fs = runtime::callers_frames(([uintptr]) { r.pc })
    let (f, _) = fs.next()
    return &Source { function: f.function, file: f.file, line: f.line }
}
