// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module json

import bytes
import fmt
import io
import regexp
import unicode.utf8
import "google.golang.org/protobuf/internal/errors"

// call specifies which Decoder method was invoked.
type Call = uint8

const READ_CALL: Call = 0
const PEEK_CALL: Call = 1

const UNEXPECTED_FMT = "unexpected token %s"

// ErrUnexpectedEOF means that EOF was encountered in the middle of the input.
export let err_unexpected_eof = errors::new("%v", io::err_unexpected_eof)

// Decoder is a token-based JSON decoder.
export struct Decoder {
    last_call: Call,
    last_token: Token,
    last_err: Error,
    open_stack: [Kind],
    orig: [byte],
    in: [byte],
}

// NewDecoder returns a Decoder to read the given []byte.
export function new_decoder(b: [byte]) -> &Decoder {
    return &Decoder { orig: b, in: b }
}

// Peek looks ahead and returns the next token kind without advancing a read.
export function (mutable d: &Decoder).peek() -> (Token, Error) {
    defer function() {
        d.last_call = PEEK_CALL
    }()
    if d.last_call == READ_CALL {
        (d.last_token, d.last_err) = d.read()
    }
    return (d.last_token, d.last_err)
}

// Read returns the next JSON token.
// It will return an error if there is no valid token.
export function (mutable d: &Decoder).read() -> (Token, Error) {
    const SCALAR_1 = NULL | BOOL | NUMBER | STRING
    defer function() {
        d.last_call = READ_CALL
    }()
    if d.last_call == PEEK_CALL {
        return (d.last_token, d.last_err)
    }
    let (mutable tok, err) = d.parse_next()
    if err != nil {
        return (Token {}, err)
    }
    when tok.kind_field is {
        EOF => {
            if (d.open_stack.length() != 0) or (((d.last_token.kind_field & SCALAR_1) | OBJECT_CLOSE | ARRAY_CLOSE) == 0) {
                return (Token {}, err_unexpected_eof)
            }
        }
        NULL => {
            if not d.is_value_next() {
                return (Token {}, d.new_syntax_error(tok.pos_field, UNEXPECTED_FMT, tok.raw_string()))
            }
        }
        BOOL | NUMBER => {
            if not d.is_value_next() {
                return (Token {}, d.new_syntax_error(tok.pos_field, UNEXPECTED_FMT, tok.raw_string()))
            }
        }
        STRING => {
            if d.is_value_next() {
                break
            }
            if (d.last_token.kind_field & (OBJECT_OPEN | COMMA)) == 0 {
                return (Token {}, d.new_syntax_error(tok.pos_field, UNEXPECTED_FMT, tok.raw_string()))
            }
            if d.in.length() == 0 {
                return (Token {}, err_unexpected_eof)
            }
            {
                let c = d.in[0]
                if c != ':' {
                    return (Token {}, d.new_syntax_error(d.curr_pos(), "unexpected character %s, missing \":\" after field name", (c as string)))
                }
            }
            tok.kind_field = NAME
            d.consume(1)
        }
        OBJECT_OPEN | ARRAY_OPEN => {
            if not d.is_value_next() {
                return (Token {}, d.new_syntax_error(tok.pos_field, UNEXPECTED_FMT, tok.raw_string()))
            }
            d.open_stack = d.open_stack.appending(tok.kind_field)
        }
        OBJECT_CLOSE => {
            if (d.open_stack.length() == 0) or ((d.last_token.kind_field & (NAME | COMMA)) != 0) or (d.open_stack[d.open_stack.length() - 1] != OBJECT_OPEN) {
                return (Token {}, d.new_syntax_error(tok.pos_field, UNEXPECTED_FMT, tok.raw_string()))
            }
            d.open_stack = d.open_stack[..<d.open_stack.length() - 1]
        }
        ARRAY_CLOSE => {
            if (d.open_stack.length() == 0) or (d.last_token.kind_field == COMMA) or (d.open_stack[d.open_stack.length() - 1] != ARRAY_OPEN) {
                return (Token {}, d.new_syntax_error(tok.pos_field, UNEXPECTED_FMT, tok.raw_string()))
            }
            d.open_stack = d.open_stack[..<d.open_stack.length() - 1]
        }
        COMMA => {
            if (d.open_stack.length() == 0) or ((d.last_token.kind_field & (SCALAR_1 | OBJECT_CLOSE | ARRAY_CLOSE)) == 0) {
                return (Token {}, d.new_syntax_error(tok.pos_field, UNEXPECTED_FMT, tok.raw_string()))
            }
        }
    }
    d.last_token = tok
    if d.last_token.kind_field == COMMA {
        return d.read()
    }
    return (tok, nil)
}

// Any sequence that looks like a non-delimiter (for error reporting).
let err_regexp = regexp::must_compile("^([-+._a-zA-Z0-9]{1,32}|.)")

// parseNext parses for the next JSON token. It returns a Token object for
// different types, except for Name. It does not handle whether the next token
// is in a valid sequence or not.
function (d: &Decoder).parse_next() -> (Token, Error) {
    d.consume(0)
    let in = d.in
    if in.length() == 0 {
        return (d.consume_token(EOF, 0), nil)
    }
    when in[0] is {
        'n' => {
            {
                let n = match_with_delim("null", in)
                if n != 0 {
                    return (d.consume_token(NULL, n), nil)
                }
            }
        }
        't' => {
            {
                let n_1 = match_with_delim("true", in)
                if n_1 != 0 {
                    return (d.consume_bool_token(true, n_1), nil)
                }
            }
        }
        'f' => {
            {
                let n_2 = match_with_delim("false", in)
                if n_2 != 0 {
                    return (d.consume_bool_token(false, n_2), nil)
                }
            }
        }
        '-' | '0' | '1' | '2' | '3' | '4' | '5' | '6' | '7' | '8' | '9' => {
            {
                let (n_3, ok) = parse_number(in)
                if ok {
                    return (d.consume_token(NUMBER, n_3), nil)
                }
            }
        }
        '"' => {
            let (s, n_4, err) = d.parse_string(in)
            if err != nil {
                return (Token {}, err)
            }
            return (d.consume_string_token(s, n_4), nil)
        }
        '{' => {
            return (d.consume_token(OBJECT_OPEN, 1), nil)
        }
        '}' => {
            return (d.consume_token(OBJECT_CLOSE, 1), nil)
        }
        '[' => {
            return (d.consume_token(ARRAY_OPEN, 1), nil)
        }
        ']' => {
            return (d.consume_token(ARRAY_CLOSE, 1), nil)
        }
        ',' => {
            return (d.consume_token(COMMA, 1), nil)
        }
    }
    return (Token {}, d.new_syntax_error(d.curr_pos(), "invalid value %s", err_regexp.find(in)))
}

// newSyntaxError returns an error with line and column information useful for
// syntax errors.
function (d: &Decoder).new_syntax_error(pos: integer, f: string, x: [any]...) -> Error {
    let e = errors::new(f, x...)
    let (line, column) = d.position(pos)
    return errors::new("syntax error (line %d:%d): %v", line, column, e)
}

// Position returns line and column number of given index of the original input.
// It will panic if index is out of range.
export function (d: &Decoder).position(idx: integer) -> (integer, integer) {
    let mutable line: integer = 0
    _ = line
    let mutable column: integer = 0
    _ = column
    let mutable b = d.orig[..<idx]
    line = bytes::count(b, ("\n" as [byte])) + 1
    {
        let i = bytes::last_index_byte(b, '\n')
        if i >= 0 {
            b = b[i + 1..]
        }
    }
    column = utf8::rune_count(b) + 1
    return (line, column)
}

// currPos returns the current index position of d.in from d.orig.
function (d: &Decoder).curr_pos() -> integer {
    return d.orig.length() - d.in.length()
}

// matchWithDelim matches s with the input b and verifies that the match
// terminates with a delimiter of some form (e.g., r"[^-+_.a-zA-Z0-9]").
// As a special case, EOF is considered a delimiter. It returns the length of s
// if there is a match, else 0.
function match_with_delim(s: string, b: [byte]) -> integer {
    if not bytes::has_prefix(b, (s as [byte])) {
        return 0
    }
    let n = s.length()
    if (n < b.length()) and is_not_delim(b[n]) {
        return 0
    }
    return n
}

// isNotDelim returns true if given byte is a not delimiter character.
function is_not_delim(c: byte) -> boolean {
    return ((c == '-') or (c == '+') or (c == '.') or (c == '_') or (('a' <= c) and (c <= 'z')) or (('A' <= c) and (c <= 'Z')) or (('0' <= c) and (c <= '9')))
}

// consume consumes n bytes of input and any subsequent whitespace.
function (mutable d: &Decoder).consume(n: integer) {
    d.in = d.in[n..]
    while d.in.length() > 0 {
        when d.in[0] is {
            ' ' | '\n' | '\r' | '\t' => {
                d.in = d.in[1..]
            }
            _ => {
                return
            }
        }
    }
}

// isValueNext returns true if next type should be a JSON value: Null,
// Number, String or Bool.
function (d: &Decoder).is_value_next() -> boolean {
    if d.open_stack.length() == 0 {
        return d.last_token.kind_field == 0
    }
    let start = d.open_stack[d.open_stack.length() - 1]
    when start is {
        OBJECT_OPEN => {
            return (d.last_token.kind_field & NAME) != 0
        }
        ARRAY_OPEN => {
            return (d.last_token.kind_field & (ARRAY_OPEN | COMMA)) != 0
        }
    }
    panic(fmt::sprintf("unreachable logic in Decoder.isValueNext, lastToken.kind: %v, openStack: %v", d.last_token.kind_field, start))
}

// consumeToken constructs a Token for given Kind with raw value derived from
// current d.in and given size, and consumes the given size-length of it.
function (d: &Decoder).consume_token(kind: Kind, size: integer) -> Token {
    let tok = Token { kind_field: kind, raw: d.in[..<size], pos_field: d.orig.length() - d.in.length() }
    d.consume(size)
    return tok
}

// consumeBoolToken constructs a Token for a Bool kind with raw value derived from
// current d.in and given size.
function (d: &Decoder).consume_bool_token(b: boolean, size: integer) -> Token {
    let tok = Token { kind_field: BOOL, raw: d.in[..<size], pos_field: d.orig.length() - d.in.length(), boo: b }
    d.consume(size)
    return tok
}

// consumeStringToken constructs a Token for a String kind with raw value derived
// from current d.in and given size.
function (d: &Decoder).consume_string_token(s: string, size: integer) -> Token {
    let tok = Token { kind_field: STRING, raw: d.in[..<size], pos_field: d.orig.length() - d.in.length(), str: s }
    d.consume(size)
    return tok
}

// Clone returns a copy of the Decoder for use in reading ahead the next JSON
// object, array or other values without affecting current Decoder.
export function (d: &Decoder).clone() -> &Decoder {
    let mutable ret = *d
    ret.open_stack = (nil as [Kind]).extend(ret.open_stack)
    return &ret
}
