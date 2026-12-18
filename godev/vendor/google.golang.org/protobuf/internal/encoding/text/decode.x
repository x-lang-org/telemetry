// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module text

import bytes
import fmt
import io
import strconv
import unicode.utf8
import "google.golang.org/protobuf/internal/errors"

// Decoder is a token-based textproto decoder.
export struct Decoder {
    last_call: Call,
    last_token: Token,
    last_err: Error,
    open_stack: [byte],
    orig: [byte],
    in: [byte],
}

// NewDecoder returns a Decoder to read the given []byte.
export function new_decoder(b: [byte]) -> &Decoder {
    return &Decoder { orig: b, in: b }
}

// ErrUnexpectedEOF means that EOF was encountered in the middle of the input.
export let err_unexpected_eof = errors::new("%v", io::err_unexpected_eof)

// call specifies which Decoder method was invoked.
type Call = uint8

const READ_CALL: Call = 0
const PEEK_CALL: Call = 1

// Peek looks ahead and returns the next token and error without advancing a read.
export function (mutable d: &Decoder).peek() -> (Token, Error) {
    defer function() {
        d.last_call = PEEK_CALL
    }()
    if d.last_call == READ_CALL {
        (d.last_token, d.last_err) = d.read()
    }
    return (d.last_token, d.last_err)
}

// Read returns the next token.
// It will return an error if there is no valid token.
export function (mutable d: &Decoder).read() -> (Token, Error) {
    defer function() {
        d.last_call = READ_CALL
    }()
    if d.last_call == PEEK_CALL {
        return (d.last_token, d.last_err)
    }
    let (mutable tok, mutable err) = d.parse_next(d.last_token.kind_field)
    if err != nil {
        return (Token {}, err)
    }
    when tok.kind_field is {
        COMMA | SEMICOLON => {
            (tok, err) = d.parse_next(tok.kind_field)
            if err != nil {
                return (Token {}, err)
            }
        }
    }
    d.last_token = tok
    return (tok, nil)
}

const MISMATCHED_FMT = "mismatched close character %q"
const UNEXPECTED_FMT = "unexpected character %q"

// parseNext parses the next Token based on given last kind.
function (d: &Decoder).parse_next(last_kind: Kind) -> (Token, Error) {
    d.consume(0)
    let mutable is_eof = false
    if d.in.length() == 0 {
        is_eof = true
    }
    when last_kind is {
        EOF => {
            return (d.consume_token(EOF, 0, 0), nil)
        }
        BOF => {
            if is_eof {
                return (d.consume_token(EOF, 0, 0), nil)
            }
            return d.parse_field_name()
        }
        NAME => {
            if is_eof {
                return (Token {}, err_unexpected_eof)
            }
            {
                let ch = d.in[0]
                when ch is {
                    '{' | '<' => {
                        d.push_open_stack(ch)
                        return (d.consume_token(MESSAGE_OPEN, 1, 0), nil)
                    }
                    '[' => {
                        d.push_open_stack(ch)
                        return (d.consume_token(LIST_OPEN, 1, 0), nil)
                    }
                    _ => {
                        return d.parse_scalar()
                    }
                }
            }
        }
        SCALAR => {
            let (open_kind, close_ch) = d.current_open_kind()
            when open_kind is {
                BOF => {
                    if is_eof {
                        return (d.consume_token(EOF, 0, 0), nil)
                    }
                    when d.in[0] is {
                        ',' => {
                            return (d.consume_token(COMMA, 1, 0), nil)
                        }
                        ';' => {
                            return (d.consume_token(SEMICOLON, 1, 0), nil)
                        }
                        _ => {
                            return d.parse_field_name()
                        }
                    }
                }
                MESSAGE_OPEN => {
                    if is_eof {
                        return (Token {}, err_unexpected_eof)
                    }
                    {
                        let ch_1 = d.in[0]
                        when ch_1 is {
                            close_ch => {
                                d.pop_open_stack()
                                return (d.consume_token(MESSAGE_CLOSE, 1, 0), nil)
                            }
                            other_close_char[close_ch] => {
                                return (Token {}, d.new_syntax_error(MISMATCHED_FMT, ch_1))
                            }
                            ',' => {
                                return (d.consume_token(COMMA, 1, 0), nil)
                            }
                            ';' => {
                                return (d.consume_token(SEMICOLON, 1, 0), nil)
                            }
                            _ => {
                                return d.parse_field_name()
                            }
                        }
                    }
                }
                LIST_OPEN => {
                    if is_eof {
                        return (Token {}, err_unexpected_eof)
                    }
                    {
                        let ch_2 = d.in[0]
                        when ch_2 is {
                            ']' => {
                                d.pop_open_stack()
                                return (d.consume_token(LIST_CLOSE, 1, 0), nil)
                            }
                            ',' => {
                                return (d.consume_token(COMMA, 1, 0), nil)
                            }
                            _ => {
                                return (Token {}, d.new_syntax_error(UNEXPECTED_FMT, ch_2))
                            }
                        }
                    }
                }
            }
        }
        MESSAGE_OPEN => {
            if is_eof {
                return (Token {}, err_unexpected_eof)
            }
            let (_, close_ch_1) = d.current_open_kind()
            {
                let ch_3 = d.in[0]
                when ch_3 is {
                    close_ch_1 => {
                        d.pop_open_stack()
                        return (d.consume_token(MESSAGE_CLOSE, 1, 0), nil)
                    }
                    other_close_char[close_ch_1] => {
                        return (Token {}, d.new_syntax_error(MISMATCHED_FMT, ch_3))
                    }
                    _ => {
                        return d.parse_field_name()
                    }
                }
            }
        }
        MESSAGE_CLOSE => {
            let (open_kind_1, close_ch_2) = d.current_open_kind()
            when open_kind_1 is {
                BOF => {
                    if is_eof {
                        return (d.consume_token(EOF, 0, 0), nil)
                    }
                    {
                        let ch_4 = d.in[0]
                        when ch_4 is {
                            ',' => {
                                return (d.consume_token(COMMA, 1, 0), nil)
                            }
                            ';' => {
                                return (d.consume_token(SEMICOLON, 1, 0), nil)
                            }
                            _ => {
                                return d.parse_field_name()
                            }
                        }
                    }
                }
                MESSAGE_OPEN => {
                    if is_eof {
                        return (Token {}, err_unexpected_eof)
                    }
                    {
                        let ch_5 = d.in[0]
                        when ch_5 is {
                            close_ch_2 => {
                                d.pop_open_stack()
                                return (d.consume_token(MESSAGE_CLOSE, 1, 0), nil)
                            }
                            other_close_char[close_ch_2] => {
                                return (Token {}, d.new_syntax_error(MISMATCHED_FMT, ch_5))
                            }
                            ',' => {
                                return (d.consume_token(COMMA, 1, 0), nil)
                            }
                            ';' => {
                                return (d.consume_token(SEMICOLON, 1, 0), nil)
                            }
                            _ => {
                                return d.parse_field_name()
                            }
                        }
                    }
                }
                LIST_OPEN => {
                    if is_eof {
                        return (Token {}, err_unexpected_eof)
                    }
                    {
                        let ch_6 = d.in[0]
                        when ch_6 is {
                            close_ch_2 => {
                                d.pop_open_stack()
                                return (d.consume_token(LIST_CLOSE, 1, 0), nil)
                            }
                            ',' => {
                                return (d.consume_token(COMMA, 1, 0), nil)
                            }
                            _ => {
                                return (Token {}, d.new_syntax_error(UNEXPECTED_FMT, ch_6))
                            }
                        }
                    }
                }
            }
        }
        LIST_OPEN => {
            if is_eof {
                return (Token {}, err_unexpected_eof)
            }
            {
                let ch_7 = d.in[0]
                when ch_7 is {
                    ']' => {
                        d.pop_open_stack()
                        return (d.consume_token(LIST_CLOSE, 1, 0), nil)
                    }
                    '{' | '<' => {
                        d.push_open_stack(ch_7)
                        return (d.consume_token(MESSAGE_OPEN, 1, 0), nil)
                    }
                    _ => {
                        return d.parse_scalar()
                    }
                }
            }
        }
        LIST_CLOSE => {
            let (open_kind_2, close_ch_3) = d.current_open_kind()
            when open_kind_2 is {
                BOF => {
                    if is_eof {
                        return (d.consume_token(EOF, 0, 0), nil)
                    }
                    {
                        let ch_8 = d.in[0]
                        when ch_8 is {
                            ',' => {
                                return (d.consume_token(COMMA, 1, 0), nil)
                            }
                            ';' => {
                                return (d.consume_token(SEMICOLON, 1, 0), nil)
                            }
                            _ => {
                                return d.parse_field_name()
                            }
                        }
                    }
                }
                MESSAGE_OPEN => {
                    if is_eof {
                        return (Token {}, err_unexpected_eof)
                    }
                    {
                        let ch_9 = d.in[0]
                        when ch_9 is {
                            close_ch_3 => {
                                d.pop_open_stack()
                                return (d.consume_token(MESSAGE_CLOSE, 1, 0), nil)
                            }
                            other_close_char[close_ch_3] => {
                                return (Token {}, d.new_syntax_error(MISMATCHED_FMT, ch_9))
                            }
                            ',' => {
                                return (d.consume_token(COMMA, 1, 0), nil)
                            }
                            ';' => {
                                return (d.consume_token(SEMICOLON, 1, 0), nil)
                            }
                            _ => {
                                return d.parse_field_name()
                            }
                        }
                    }
                }
                _ => {
                }
            }
        }
        COMMA | SEMICOLON => {
            let (open_kind_3, close_ch_4) = d.current_open_kind()
            when open_kind_3 is {
                BOF => {
                    if is_eof {
                        return (d.consume_token(EOF, 0, 0), nil)
                    }
                    return d.parse_field_name()
                }
                MESSAGE_OPEN => {
                    if is_eof {
                        return (Token {}, err_unexpected_eof)
                    }
                    {
                        let ch_10 = d.in[0]
                        when ch_10 is {
                            close_ch_4 => {
                                d.pop_open_stack()
                                return (d.consume_token(MESSAGE_CLOSE, 1, 0), nil)
                            }
                            other_close_char[close_ch_4] => {
                                return (Token {}, d.new_syntax_error(MISMATCHED_FMT, ch_10))
                            }
                            _ => {
                                return d.parse_field_name()
                            }
                        }
                    }
                }
                LIST_OPEN => {
                    if last_kind == SEMICOLON {
                        break
                    }
                    if is_eof {
                        return (Token {}, err_unexpected_eof)
                    }
                    {
                        let ch_11 = d.in[0]
                        when ch_11 is {
                            '{' | '<' => {
                                d.push_open_stack(ch_11)
                                return (d.consume_token(MESSAGE_OPEN, 1, 0), nil)
                            }
                            _ => {
                                return d.parse_scalar()
                            }
                        }
                    }
                }
            }
        }
    }
    let (line, column) = d.position(d.orig.length() - d.in.length())
    panic(fmt::sprintf("Decoder.parseNext: bug at handling line %d:%d with lastKind=%v", line, column, last_kind))
}

let other_close_char = ({byte: byte}) { '}': '>', '>': '}' }

// currentOpenKind indicates whether current position is inside a message, list
// or top-level message by returning MessageOpen, ListOpen or bof respectively.
// If the returned kind is either a MessageOpen or ListOpen, it also returns the
// corresponding closing character.
function (d: &Decoder).current_open_kind() -> (Kind, byte) {
    if d.open_stack.length() == 0 {
        return (BOF, 0)
    }
    let open_ch = d.open_stack[d.open_stack.length() - 1]
    when open_ch is {
        '{' => {
            return (MESSAGE_OPEN, '}')
        }
        '<' => {
            return (MESSAGE_OPEN, '>')
        }
        '[' => {
            return (LIST_OPEN, ']')
        }
    }
    panic(fmt::sprintf("Decoder: openStack contains invalid byte %c", open_ch))
}

function (mutable d: &Decoder).push_open_stack(ch: byte) {
    d.open_stack = d.open_stack.appending(ch)
}

function (mutable d: &Decoder).pop_open_stack() {
    d.open_stack = d.open_stack[..<d.open_stack.length() - 1]
}

// parseFieldName parses field name and separator.
function (d: &Decoder).parse_field_name() -> (Token, Error) {
    let mutable tok: Token = Token {}
    let mutable err: Error = nil
    function() {
        defer function() {
            if (err == nil) and d.try_consume_char(':') {
                tok.attrs |= HAS_SEPARATOR
            }
        }()
        if d.in[0] == '[' {
            (tok, err) = d.parse_type_name()
            return
        }
        {
            let size = parse_ident(d.in, false)
            if size > 0 {
                (tok, err) = (d.consume_token(NAME, size, (IDENT_NAME as uint8)), nil)
                return
            }
        }
        {
            let num = parse_number(d.in)
            if num.size > 0 {
                let str = num.string_1(d.in)
                if not num.neg and (num.kind == NUM_DEC) {
                    {
                        let (_, err_1) = strconv::parse_int(str, 10, 32)
                        if err_1 == nil {
                            (tok, err) = (d.consume_token(NAME, num.size, (FIELD_NUMBER as uint8)), nil)
                            return
                        }
                    }
                }
                (tok, err) = (Token {}, d.new_syntax_error("invalid field number: %s", str))
                return
            }
        }
        (tok, err) = (Token {}, d.new_syntax_error("invalid field name: %s", err_id(d.in)))
        return
    }()
    return (tok, err)
}

// parseTypeName parses an Any type URL or an extension field name. The name is
// enclosed in [ and ] characters. We allow almost arbitrary type URL prefixes,
// closely following the text-format spec [1,2]. We implement "ExtensionName |
// AnyName" as follows (with some exceptions for backwards compatibility):
//
// char      = [-_a-zA-Z0-9]
// url_char  = char | [.~!$&'()*+,;=] | "%", hex, hex
//
// Ident         = char, { char }
// TypeName      = Ident, { ".", Ident } ;
// UrlPrefix     = url_char, { url_char | "/" } ;
// ExtensionName = "[", TypeName, "]" ;
// AnyName       = "[", UrlPrefix, "/", TypeName, "]" ;
//
// Additionally, we allow arbitrary whitespace and comments between [ and ].
//
// [1] https://protobuf.dev/reference/protobuf/textformat-spec/#characters
// [2] https://protobuf.dev/reference/protobuf/textformat-spec/#field-names
function (mutable d: &Decoder).parse_type_name() -> (Token, Error) {
    let mutable s = consume(d.in[1..], 0)
    if s.length() == 0 {
        return (Token {}, err_unexpected_eof)
    }
    let mutable name: [byte] = nil
    let mutable closed: boolean = false
    while (s.length() > 0) and not closed {
        when {
            (s[0] == ']') => {
                s = s[1..]
                closed = true
            }
            ((s[0] == '/') or is_type_name_char(s[0]) or is_url_extra_char(s[0])) => {
                name = name.appending(s[0])
                s = consume(s[1..], 0)
            }
            (s[0] == '%') => {
                if (s.length() < 3) or not is_hex_char(s[1]) or not is_hex_char(s[2]) {
                    return (Token {}, d.parse_type_name_error(s, 3))
                }
                name = name.appending_all([s[0], s[1], s[2]])
                s = consume(s[3..], 0)
            }
            _ => {
                return (Token {}, d.parse_type_name_error(s, 1))
            }
        }
    }
    if not closed {
        return (Token {}, err_unexpected_eof)
    }
    let mutable type_name = name
    {
        let i = bytes::last_index_byte(name, '/')
        if i != -1 {
            let url_prefix = name[..<i]
            type_name = name[i + 1..]
            if (url_prefix.length() > 0) and (url_prefix[0] == '/') {
                return (Token {}, d.parse_type_name_error(s, 0))
            }
        }
    }
    for ident in bytes::split(type_name, ([byte]) { '.' }) {
        if ident.length() == 0 {
            return (Token {}, d.parse_type_name_error(s, 0))
        }
    }
    for b in type_name {
        if (b == '%') or ((b != '.') and is_url_extra_char(b)) {
            return (Token {}, d.parse_type_name_error(s, 0))
        }
    }
    let start_pos = d.orig.length() - d.in.length()
    let end_pos = d.orig.length() - s.length()
    d.in = s
    d.consume(0)
    return (Token { kind_field: NAME, attrs: (TYPE_NAME as uint8), pos_field: start_pos, raw: d.orig[start_pos..<end_pos], str: (name as string) }, nil)
}

function (d: &Decoder).parse_type_name_error(s: [byte], num_unconsumed_chars: integer) -> Error {
    return d.new_syntax_error("invalid type URL/extension field name: %s", d.in[..<(d.in.length() - s.length()) + min(num_unconsumed_chars, s.length())])
}

function is_hex_char(b: byte) -> boolean {
    return (('0' <= b) and (b <= '9')) or (('a' <= b) and (b <= 'f')) or (('A' <= b) and (b <= 'F'))
}

function is_type_name_char(b: byte) -> boolean {
    return (b == '-') or (b == '_') or (('0' <= b) and (b <= '9')) or (('a' <= b) and (b <= 'z')) or (('A' <= b) and (b <= 'Z'))
}

// isUrlExtraChar complements isTypeNameChar with extra characters that we allow
// in URLs but not in type names. Note that '/' is not included so that it can
// be treated specially.
function is_url_extra_char(b: byte) -> boolean {
    when b is {
        '.' | '~' | '!' | '$' | '&' | '(' | ')' | '*' | '+' | ',' | ';' | '=' => {
            return true
        }
        _ => {
            return false
        }
    }
}

// parseIdent parses an unquoted proto identifier and returns size.
// If allowNeg is true, it allows '-' to be the first character in the
// identifier. This is used when parsing literal values like -infinity, etc.
// Regular expression matches an identifier: `^[_a-zA-Z][_a-zA-Z0-9]*`
function parse_ident(input: [byte], allow_neg: boolean) -> integer {
    let mutable size: integer = 0
    let mutable s = input
    if s.length() == 0 {
        return 0
    }
    if allow_neg and (s[0] == '-') {
        s = s[1..]
        size += 1
        if s.length() == 0 {
            return 0
        }
    }
    when {
        (s[0] == '_') | (('a' <= s[0]) and (s[0] <= 'z')) | (('A' <= s[0]) and (s[0] <= 'Z')) => {
            s = s[1..]
            size += 1
        }
        _ => {
            return 0
        }
    }
    while (s.length() > 0) and ((s[0] == '_') or (('a' <= s[0]) and (s[0] <= 'z')) or (('A' <= s[0]) and (s[0] <= 'Z')) or (('0' <= s[0]) and (s[0] <= '9'))) {
        s = s[1..]
        size += 1
    }
    if (s.length() > 0) and not is_delim(s[0]) {
        return 0
    }
    return size
}

// parseScalar parses for a string, literal or number value.
function (d: &Decoder).parse_scalar() -> (Token, Error) {
    if (d.in[0] == '"') or (d.in[0] == '\'') {
        return d.parse_string_value()
    }
    {
        let (tok, ok) = d.parse_literal_value()
        if ok {
            return (tok, nil)
        }
    }
    {
        let (tok_1, ok_1) = d.parse_number_value()
        if ok_1 {
            return (tok_1, nil)
        }
    }
    return (Token {}, d.new_syntax_error("invalid scalar value: %s", err_id(d.in)))
}

// parseLiteralValue parses a literal value. A literal value is used for
// bools, special floats and enums. This function simply identifies that the
// field value is a literal.
function (d: &Decoder).parse_literal_value() -> (Token, boolean) {
    let size = parse_ident(d.in, true)
    if size == 0 {
        return (Token {}, false)
    }
    return (d.consume_token(SCALAR, size, LITERAL_VALUE), true)
}

// consumeToken constructs a Token for given Kind from d.in and consumes given
// size-length from it.
function (d: &Decoder).consume_token(kind: Kind, size: integer, attrs: uint8) -> Token {
    let tok = Token { kind_field: kind, attrs: attrs, pos_field: d.orig.length() - d.in.length(), raw: d.in[..<size] }
    d.consume(size)
    return tok
}

// newSyntaxError returns a syntax error with line and column information for
// current position.
function (d: &Decoder).new_syntax_error(f: string, x: [any]...) -> Error {
    let e = errors::new(f, x...)
    let (line, column) = d.position(d.orig.length() - d.in.length())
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

function (d: &Decoder).try_consume_char(c: byte) -> boolean {
    if (d.in.length() > 0) and (d.in[0] == c) {
        d.consume(1)
        return true
    }
    return false
}

// consume consumes n bytes of input and any subsequent whitespace or comments.
function (mutable d: &Decoder).consume(n: integer) {
    d.in = consume(d.in, n)
    return
}

// consume consumes n bytes of input and any subsequent whitespace or comments.
function consume(mutable b: [byte], n: integer) -> [byte] {
    b = b[n..]
    while b.length() > 0 {
        when b[0] is {
            ' ' | '\n' | '\r' | '\t' => {
                b = b[1..]
            }
            '#' => {
                {
                    let i = bytes::index_byte(b, '\n')
                    if i >= 0 {
                        b = b[i + "\n".length()..]
                    } else {
                        b = nil
                    }
                }
            }
            _ => {
                return b
            }
        }
    }
    return b
}

// errId extracts a byte sequence that looks like an invalid ID
// (for the purposes of error reporting).
function err_id(seq: [byte]) -> [byte] {
    const MAX_LEN = 32
    {
        let mutable i = 0
        while i < seq.length() {
            if i > MAX_LEN {
                return seq[..<i].with_max_capacity(i).extend("…")
            }
            let (r, size) = utf8::decode_rune(seq[i..])
            if (r > utf8::RUNE_SELF) or ((r != '/') and is_delim((r as byte))) {
                if i == 0 {
                    i = size
                }
                return seq[..<i].with_max_capacity(i)
            }
            i += size
        }
    }
    return seq
}

// isDelim returns true if given byte is a delimiter character.
function is_delim(c: byte) -> boolean {
    return not ((c == '-') or (c == '+') or (c == '.') or (c == '_') or (('a' <= c) and (c <= 'z')) or (('A' <= c) and (c <= 'Z')) or (('0' <= c) and (c <= '9')))
}
