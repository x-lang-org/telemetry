// Copyright 2013 Joshua Tacoma. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Package uritemplates is a level 3 implementation of RFC 6570 (URI
// Template, http://tools.ietf.org/html/rfc6570).
// uritemplates does not support composite values (in Go: slices or maps)
// and so does not qualify as a level 4 implementation.

module uritemplates

import bytes
import errors
import regexp
import strconv
import strings

let unreserved = regexp::must_compile("[^A-Za-z0-9\\-._~]")
let reserved = regexp::must_compile("[^A-Za-z0-9\\-._~:/?#[\\]@!$&'()*+,;=]")
let validname = regexp::must_compile("^([A-Za-z0-9_\\.]|%[0-9A-Fa-f][0-9A-Fa-f])+$")
let hex = ("0123456789ABCDEF" as [byte])

function pct_encode(src: [byte]) -> [byte] {
    let dst = ([byte])::with_length(src.length() * 3)
    for (i, b) in src {
        let mutable buf = dst[i * 3..<(i * 3) + 3]
        buf[0] = 0x25
        buf[1] = hex[b / 16]
        buf[2] = hex[b % 16]
    }
    return dst
}

// pairWriter is a convenience struct which allows escaped and unescaped
// versions of the template to be written in parallel.
struct PairWriter {
    escaped_field: bytes::Buffer,
    unescaped_field: bytes::Buffer,
}

// Write writes the provided string directly without any escaping.
export function (w: &PairWriter).write(s: string) {
    w.escaped_field.write_string(s)
    w.unescaped_field.write_string(s)
}

// Escape writes the provided string, escaping the string for the
// escaped output.
export function (w: &PairWriter).escape(s: string, allow_reserved: boolean) {
    w.unescaped_field.write_string(s)
    if allow_reserved {
        w.escaped_field.write(reserved.replace_all_func((s as [byte]), pct_encode))
    } else {
        w.escaped_field.write(unreserved.replace_all_func((s as [byte]), pct_encode))
    }
}

// Escaped returns the escaped string.
export function (w: &PairWriter).escaped() -> string {
    return w.escaped_field.string()
}

// Unescaped returns the unescaped string.
export function (w: &PairWriter).unescaped() -> string {
    return w.unescaped_field.string()
}

// A uriTemplate is a parsed representation of a URI template.
struct UriTemplate {
    raw: string,
    parts: [TemplatePart],
}

// parse parses a URI template string into a uriTemplate object.
function parse(raw_template: string) -> (&UriTemplate, Error) {
    let split = strings::split(raw_template, "{")
    let mutable parts = ([TemplatePart])::with_length((split.length() * 2) - 1)
    for (i, s) in split {
        if i == 0 {
            if strings::contains(s, "}") {
                return (nil, errors::new("unexpected }"))
            }
            parts[i].raw = s
            continue
        }
        let subsplit = strings::split(s, "}")
        if subsplit.length() != 2 {
            return (nil, errors::new("malformed template"))
        }
        let expression = subsplit[0]
        let mutable err: Error = nil
        (parts[(i * 2) - 1], err) = parse_expression(expression)
        if err != nil {
            return (nil, err)
        }
        parts[i * 2].raw = subsplit[1]
    }
    return (&UriTemplate { raw: raw_template, parts: parts }, nil)
}

struct TemplatePart {
    raw: string,
    terms: [TemplateTerm],
    first: string,
    sep: string,
    named: boolean,
    ifemp: string,
    allow_reserved: boolean,
}

struct TemplateTerm {
    name: string,
    explode: boolean,
    truncate: integer,
}

function parse_expression(mutable expression: string) -> (TemplatePart, Error) {
    let mutable result: TemplatePart = TemplatePart {}
    _ = result
    let mutable err: Error = nil
    _ = err
    when expression[0] is {
        '+' => {
            result.sep = ","
            result.allow_reserved = true
            expression = expression[1..]
        }
        '.' => {
            result.first = "."
            result.sep = "."
            expression = expression[1..]
        }
        '/' => {
            result.first = "/"
            result.sep = "/"
            expression = expression[1..]
        }
        ';' => {
            result.first = ";"
            result.sep = ";"
            result.named = true
            expression = expression[1..]
        }
        '?' => {
            result.first = "?"
            result.sep = "&"
            result.named = true
            result.ifemp = "="
            expression = expression[1..]
        }
        '&' => {
            result.first = "&"
            result.sep = "&"
            result.named = true
            result.ifemp = "="
            expression = expression[1..]
        }
        '#' => {
            result.first = "#"
            result.sep = ","
            result.allow_reserved = true
            expression = expression[1..]
        }
        _ => {
            result.sep = ","
        }
    }
    let rawterms = strings::split(expression, ",")
    result.terms = ([TemplateTerm])::with_length(rawterms.length())
    for (i, raw) in rawterms {
        (result.terms[i], err) = parse_term(raw)
        if err != nil {
            break
        }
    }
    return (result, err)
}

function parse_term(mutable term: string) -> (TemplateTerm, Error) {
    let mutable result: TemplateTerm = TemplateTerm {}
    _ = result
    let mutable err: Error = nil
    _ = err
    if strings::has_suffix(term, "*") {
        result.explode = true
        term = term[..<term.length() - 1]
    }
    let split = strings::split(term, ":")
    if split.length() == 1 {
        result.name = term
    } else if split.length() == 2 {
        result.name = split[0]
        let mutable parsed: int64 = 0
        (parsed, err) = strconv::parse_int(split[1], 10, 0)
        result.truncate = (parsed as integer)
    } else {
        err = errors::new("multiple colons in same term")
    }
    if not validname.match_string(result.name) {
        err = errors::new("not a valid name: " + result.name)
    }
    if result.explode and (result.truncate > 0) {
        err = errors::new("both explode and prefix modifiers on same term")
    }
    return (result, err)
}

// Expand expands a URI template with a set of values to produce the
// resultant URI. Two forms of the result are returned: one with all the
// elements escaped, and one with the elements unescaped.
export function (t: &UriTemplate).expand(values: {string: string}) -> (string, string) {
    let w: PairWriter = PairWriter {}
    for p in t.parts {
        p.expand_1(&w, values)
    }
    return (w.escaped(), w.unescaped())
}

function (tp: &TemplatePart).expand_1(w: &PairWriter, values: {string: string}) {
    if tp.raw.length() > 0 {
        w.write(tp.raw)
        return
    }
    let mutable first = true
    for term in tp.terms {
        let (value, exists) = values[term.name]
        if not exists {
            continue
        }
        if first {
            w.write(tp.first)
            first = false
        } else {
            w.write(tp.sep)
        }
        tp.expand_string(w, term, value)
    }
}

function (tp: &TemplatePart).expand_name(w: &PairWriter, name: string, empty: boolean) {
    if tp.named {
        w.write(name)
        if empty {
            w.write(tp.ifemp)
        } else {
            w.write("=")
        }
    }
}

function (tp: &TemplatePart).expand_string(w: &PairWriter, t: TemplateTerm, mutable s: string) {
    if (s.length() > t.truncate) and (t.truncate > 0) {
        s = s[..<t.truncate]
    }
    tp.expand_name(w, t.name, s.length() == 0)
    w.escape(s, tp.allow_reserved)
}
