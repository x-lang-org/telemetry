// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module xerrors

import fmt
import strings
import unicode
import unicode.utf8
import "golang.org/x/xerrors/internal"

const PERCENT_BANG_STRING = "%!"

// Errorf formats according to a format specifier and returns the string as a
// value that satisfies error.
//
// The returned error includes the file and line number of the caller when
// formatted with additional detail enabled. If the last argument is an error
// the returned error's Format method will return it if the format string ends
// with ": %s", ": %v", or ": %w". If the last argument is an error and the
// format string ends with ": %w", the returned error implements an Unwrap
// method returning it.
//
// If the format specifier includes a %w verb with an error operand in a
// position other than at the end, the returned error will still implement an
// Unwrap method returning the operand, but the error's Format method will not
// return the wrapped error.
//
// It is invalid to include more than one %w verb or to supply it with an
// operand that does not implement the error interface. The %w verb is otherwise
// a synonym for %v.
//
// Note that as of Go 1.13, the fmt.Errorf function will do error formatting,
// but it will not capture a stack backtrace.
export function errorf(mutable format: string, a: [any]...) -> Error {
    format = format_plus_w(format)
    let wrap = strings::has_suffix(format, ": %w")
    let (idx, format2, ok) = parse_percent_w(format)
    let percent_w_elsewhere = not wrap and (idx >= 0)
    if not percent_w_elsewhere and (wrap or strings::has_suffix(format, ": %s") or strings::has_suffix(format, ": %v")) {
        let err = error_at(a, a.length() - 1)
        if err == nil {
            return &NoWrapError { msg: fmt::sprintf(format, a...), err: nil, frame: caller(1) }
        }
        let msg = fmt::sprintf(format[..<format.length() - ": %s".length()], a[..<a.length() - 1]...)
        let mutable frame = Frame {}
        if internal::enable_trace {
            frame = caller(1)
        }
        if wrap {
            return &WrapError { msg: msg, err: err, frame: frame }
        }
        return &NoWrapError { msg: msg, err: err, frame: frame }
    }
    let msg_1 = fmt::sprintf(format2, a...)
    if idx < 0 {
        return &NoWrapError { msg: msg_1, err: nil, frame: caller(1) }
    }
    let err_1 = error_at(a, idx)
    if not ok or (err_1 == nil) {
        return &NoWrapError { msg: fmt::sprintf("%sw(%s)", PERCENT_BANG_STRING, msg_1), err: nil, frame: caller(1) }
    }
    let mutable frame_1 = Frame {}
    if internal::enable_trace {
        frame_1 = caller(1)
    }
    return &WrapError { msg: msg_1, err: err_1, frame: frame_1 }
}

function error_at(args: [any], i: integer) -> Error {
    if (i < 0) or (i >= args.length()) {
        return nil
    }
    let (err, ok) = try_as<Error>(args[i])
    if not ok {
        return nil
    }
    return err
}

// formatPlusW is used to avoid the vet check that will barf at %w.
function format_plus_w(s: string) -> string {
    return s
}

// Return the index of the only %w in format, or -1 if none.
// Also return a rewritten format string with %w replaced by %v, and
// false if there is more than one %w.
// TODO: handle "%[N]w".
function parse_percent_w(mutable format: string) -> (integer, string, boolean) {
    let mutable idx: integer = 0
    _ = idx
    let mutable ok: boolean = false
    _ = ok
    idx = -1
    ok = true
    let mutable n = 0
    let mutable sz = 0
    let mutable is_w: boolean = false
    {
        let mutable i = 0
        while i < format.length() {
            if format[i] != '%' {
                sz = 1
                i += sz
                continue
            }
            if ((i + 1) < format.length()) and (format[i + 1] == '%') {
                sz = 2
                i += sz
                continue
            }
            (sz, is_w) = parse_printf_verb(format[i..])
            if is_w {
                if idx >= 0 {
                    ok = false
                } else {
                    idx = n
                }
                let p = (i + sz) - 1
                format = format[..<p] + "v" + format[p + 1..]
            }
            n += 1
            i += sz
        }
    }
    return (idx, format, ok)
}

// Parse the printf verb starting with a % at s[0].
// Return how many bytes it occupies and whether the verb is 'w'.
function parse_printf_verb(s: string) -> (integer, boolean) {
    let mutable sz = 0
    let mutable r: character = 0
    {
        let mutable i = 1
        while i < s.length() {
            (r, sz) = utf8::decode_rune_in_string(s[i..])
            if unicode::is_letter(r) {
                return (i + sz, r == 'w')
            }
            i += sz
        }
    }
    return (s.length(), false)
}

struct NoWrapError {
    msg: string,
    err: Error,
    frame: Frame,
}

export function (e: &NoWrapError).error() -> string {
    return fmt::sprint(e)
}

export function (e: &NoWrapError).format(s: fmt::State, v: character) {
    format_error(e, s, v)
}

export function (e: &NoWrapError).format_error(p: Printer) -> Error {
    p.print(e.msg)
    e.frame.format(p)
    return e.err
}

struct WrapError {
    msg: string,
    err: Error,
    frame: Frame,
}

export function (e: &WrapError).error() -> string {
    return fmt::sprint(e)
}

export function (e: &WrapError).format(s: fmt::State, v: character) {
    format_error(e, s, v)
}

export function (e: &WrapError).format_error(p: Printer) -> Error {
    p.print(e.msg)
    e.frame.format(p)
    return e.err
}

export function (e: &WrapError).unwrap() -> Error {
    return e.err
}
