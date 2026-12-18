// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module xerrors

import bytes
import fmt
import io
import reflect
import strconv

// FormatError calls the FormatError method of f with an errors.Printer
// configured according to s and verb, and writes the result to s.
export function format_error(f: Formatter, s: fmt::State, verb: character) {
    let mutable sep = " "
    let mutable p = &State { State: s }
    let mutable direct = true
    let mutable err: Error = f
    when verb is {
        'v' => {
            if s.flag('#') {
                {
                    let (stringer, ok) = try_as<fmt::GoStringer>(err)
                    if ok {
                        io::write_string(&p.buf, stringer.go_string())
                        jump 'exit
                    }
                }
            } else if s.flag('+') {
                p.print_detail = true
                sep = "\n  - "
            }
        }
        's' => {
        }
        'q' | 'x' | 'X' => {
            direct = false
        }
        _ => {
            p.buf.write_string("%!")
            p.buf.write_rune(verb)
            p.buf.write_byte('(')
            when {
                (err != nil) => {
                    p.buf.write_string(reflect::type_of(f).string())
                }
                _ => {
                    p.buf.write_string("<nil>")
                }
            }
            p.buf.write_byte(')')
            io::copy(s, &p.buf)
            return
        }
    }
    label 'loop_:
    loop {
        when err is {
            Formatter as v => {
                err = v.format_error((p as (&Printer_1)))
            }
            fmt::Formatter as v => {
                v.format(p, 'v')
                break 'loop_
            }
            _ => {
                let v = err
                io::write_string(&p.buf, v.error())
                break 'loop_
            }
        }
        if err == nil {
            break
        }
        if p.need_colon or not p.print_detail {
            p.buf.write_byte(':')
            p.need_colon = false
        }
        p.buf.write_string(sep)
        p.in_detail = false
        p.need_newline = false
    }
    label 'exit:
    let (width, ok_w) = s.width()
    let (prec, ok_p) = s.precision()
    if not direct or (ok_w and (width > 0)) or ok_p {
        let mutable format = ([byte]) { '%' }
        if s.flag('-') {
            format = format.appending('-')
        }
        if s.flag('+') {
            format = format.appending('+')
        }
        if s.flag(' ') {
            format = format.appending(' ')
        }
        if ok_w {
            format = strconv::append_int(format, (width as int64), 10)
        }
        if ok_p {
            format = format.appending('.')
            format = strconv::append_int(format, (prec as int64), 10)
        }
        format = format.extend((verb as string))
        fmt::fprintf(s, (format as string), p.buf.string())
    } else {
        io::copy(s, &p.buf)
    }
}

let detail_sep = ("\n    " as [byte])

// state tracks error printing state. It implements fmt.State.
struct State {
    export State: fmt::State,
    buf: bytes::Buffer,
    print_detail: boolean,
    in_detail: boolean,
    need_colon: boolean,
    need_newline: boolean,
}

export function (recv_target: State).flag(c: integer) -> boolean {
    return recv_target.State.flag(c)
}

export function (recv_target: State).precision() -> (integer, boolean) {
    return recv_target.State.precision()
}

export function (recv_target: State).width() -> (integer, boolean) {
    return recv_target.State.width()
}

export function (mutable s: &State).write(mutable b: [byte]) -> (integer, Error) {
    if s.print_detail {
        if b.length() == 0 {
            return (0, nil)
        }
        if s.in_detail and s.need_colon {
            s.need_newline = true
            if b[0] == '\n' {
                b = b[1..]
            }
        }
        let mutable k = 0
        for (i, c) in b {
            if s.need_newline {
                if s.in_detail and s.need_colon {
                    s.buf.write_byte(':')
                    s.need_colon = false
                }
                s.buf.write(detail_sep)
                s.need_newline = false
            }
            if c == '\n' {
                s.buf.write(b[k..<i])
                k = i + 1
                s.need_newline = true
            }
        }
        s.buf.write(b[k..])
        if not s.in_detail {
            s.need_colon = true
        }
    } else if not s.in_detail {
        s.buf.write(b)
    }
    return (b.length(), nil)
}

// printer wraps a state to implement an xerrors.Printer.
type Printer_1 = State

export function (s: &Printer_1).print(args: [any]...) {
    if not s.in_detail or s.print_detail {
        fmt::fprint((s as (&State)), args...)
    }
}

export function (s: &Printer_1).printf(format: string, args: [any]...) {
    if not s.in_detail or s.print_detail {
        fmt::fprintf((s as (&State)), format, args...)
    }
}

export function (mutable s: &Printer_1).detail() -> boolean {
    s.in_detail = true
    return s.print_detail
}
