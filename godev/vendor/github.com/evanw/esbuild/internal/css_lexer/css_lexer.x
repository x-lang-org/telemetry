module css_lexer

import strings
import unicode.utf8
import "github.com/evanw/esbuild/internal/logger"

export type T = uint8

const EOF = -1

export const T_END_OF_FILE: T = 0
export const T_AT_KEYWORD: T = 1
export const T_UNTERMINATED_STRING: T = 2
export const T_BAD_URL: T = 3
export const TCDC: T = 4
export const TCDO: T = 5
export const T_CLOSE_BRACE: T = 6
export const T_CLOSE_BRACKET: T = 7
export const T_CLOSE_PAREN: T = 8
export const T_COLON: T = 9
export const T_COMMA: T = 10
export const T_DELIM: T = 11
export const T_DELIM_AMPERSAND: T = 12
export const T_DELIM_ASTERISK: T = 13
export const T_DELIM_BAR: T = 14
export const T_DELIM_CARET: T = 15
export const T_DELIM_DOLLAR: T = 16
export const T_DELIM_DOT: T = 17
export const T_DELIM_EQUALS: T = 18
export const T_DELIM_EXCLAMATION: T = 19
export const T_DELIM_GREATER_THAN: T = 20
export const T_DELIM_MINUS: T = 21
export const T_DELIM_PLUS: T = 22
export const T_DELIM_SLASH: T = 23
export const T_DELIM_TILDE: T = 24
export const T_DIMENSION: T = 25
export const T_FUNCTION: T = 26
export const T_HASH: T = 27
export const T_IDENT: T = 28
export const T_NUMBER: T = 29
export const T_OPEN_BRACE: T = 30
export const T_OPEN_BRACKET: T = 31
export const T_OPEN_PAREN: T = 32
export const T_PERCENTAGE: T = 33
export const T_SEMICOLON: T = 34
export const T_STRING: T = 35
export const TURL: T = 36
export const T_WHITESPACE: T = 37

let token_to_string = ([string]) { "end of file", "@-keyword", "bad string token", "bad URL token", "\"-->\"", "\"<!--\"", "\"}\"", "\"]\"", "\")\"", "\":\"", "\",\"", "delimiter", "\"&\"", "\"*\"", "\"|\"", "\"^\"", "\"$\"", "\".\"", "\"=\"", "\"!\"", "\">\"", "\"-\"", "\"+\"", "\"/\"", "\"~\"", "dimension", "function token", "hash token", "identifier", "number", "\"{\"", "\"[\"", "\"(\"", "percentage", "\";\"", "string token", "URL token", "whitespace" }

export function (t: T).string() -> string {
    return token_to_string[t]
}

export function (t: T).is_numeric() -> boolean {
    return (t == T_NUMBER) or (t == T_PERCENTAGE) or (t == T_DIMENSION)
}

export type TokenFlags = uint8

export const IS_ID: TokenFlags = 1 << 0
export const DID_WARN_ABOUT_SINGLE_LINE_COMMENT: TokenFlags = 1 << 1

// This token struct is designed to be memory-efficient. It just references a
// range in the input file instead of directly containing the substring of text
// since a range takes up less memory than a string.
export struct Token {
    export range: logger::Range `json:"Range" xml:"Range,xdefault"`,
    export unit_offset: uint16 `json:"UnitOffset" xml:"UnitOffset,xdefault"`,
    export kind: T `json:"Kind" xml:"Kind,xdefault"`,
    export flags: TokenFlags `json:"Flags" xml:"Flags,xdefault"`,
}

export function (token: Token).decoded_text(contents: string) -> string {
    let raw = contents[token.range.loc.start..<token.range.end()]
    when token.kind is {
        T_IDENT | T_DIMENSION => {
            return decode_escapes_in_token(raw)
        }
        T_AT_KEYWORD | T_HASH => {
            return decode_escapes_in_token(raw[1..])
        }
        T_FUNCTION => {
            return decode_escapes_in_token(raw[..<raw.length() - 1])
        }
        T_STRING => {
            return decode_escapes_in_token(raw[1..<raw.length() - 1])
        }
        TURL => {
            let mutable start = 4
            let mutable end = raw.length() - 1
            while (start < end) and is_whitespace((raw[start] as character)) {
                start += 1
            }
            while (start < end) and is_whitespace((raw[end - 1] as character)) {
                end -= 1
            }
            return decode_escapes_in_token(raw[start..<end])
        }
    }
    return raw
}

struct Lexer {
    log: logger::Log,
    source: logger::Source,
    legal_comments_before: [Comment],
    source_mapping_url: logger::Span,
    tracker: logger::LineColumnTracker,
    approximate_newline_count: integer,
    current: integer,
    old_single_line_comment_end: logger::Loc,
    code_point: character,
    export token: Token `json:"Token" xml:"Token,xdefault"`,
}

export struct Comment {
    export text: string `json:"Text" xml:"Text,xdefault"`,
    export loc: logger::Loc `json:"Loc" xml:"Loc,xdefault"`,
    export token_index_after: uint32 `json:"TokenIndexAfter" xml:"TokenIndexAfter,xdefault"`,
}

export struct TokenizeResult {
    export tokens: [Token] `json:"Tokens" xml:"Tokens,xdefault"`,
    export legal_comments: [Comment] `json:"LegalComments" xml:"LegalComments,xdefault"`,
    export source_map_comment: logger::Span `json:"SourceMapComment" xml:"SourceMapComment,xdefault"`,
    export approximate_line_count: int32 `json:"ApproximateLineCount" xml:"ApproximateLineCount,xdefault"`,
}

export function tokenize(log: logger::Log, source: logger::Source) -> TokenizeResult {
    let mutable lexer = Lexer { log: log, source: source, tracker: logger::make_line_column_tracker(&source) }
    lexer.step()
    if lexer.code_point == '\uFEFF' {
        lexer.step()
    }
    lexer.next()
    let mutable tokens: [Token] = nil
    let mutable comments: [Comment] = nil
    while lexer.token.kind != T_END_OF_FILE {
        if lexer.legal_comments_before != nil {
            for comment in lexer.legal_comments_before {
                comment.token_index_after = (tokens.length() as uint32)
                comments = comments.appending(comment)
            }
            lexer.legal_comments_before = nil
        }
        tokens = tokens.appending(lexer.token)
        lexer.next()
    }
    if lexer.legal_comments_before != nil {
        for comment_1 in lexer.legal_comments_before {
            comment_1.token_index_after = (tokens.length() as uint32)
            comments = comments.appending(comment_1)
        }
        lexer.legal_comments_before = nil
    }
    return TokenizeResult { tokens: tokens, legal_comments: comments, approximate_line_count: (lexer.approximate_newline_count as int32) + 1, source_map_comment: lexer.source_mapping_url }
}

function (mutable lexer: &Lexer).step() {
    let (mutable code_point, width) = utf8::decode_rune_in_string(lexer.source.contents[lexer.current..])
    if width == 0 {
        code_point = EOF
    }
    if code_point == '\n' {
        lexer.approximate_newline_count += 1
    }
    lexer.code_point = code_point
    lexer.token.range.len = (lexer.current as int32) - lexer.token.range.loc.start
    lexer.current += width
}

function (mutable lexer: &Lexer).next() {
    loop {
        lexer.token = Token { range: logger::Range { loc: logger::Loc { start: lexer.token.range.end() } } }
        when lexer.code_point is {
            EOF => {
                lexer.token.kind = T_END_OF_FILE
            }
            '/' => {
                lexer.step()
                when lexer.code_point is {
                    '*' => {
                        lexer.step()
                        lexer.consume_to_end_of_multi_line_comment(lexer.token.range)
                        continue
                    }
                    '/' => {
                        let loc = lexer.token.range.loc
                        if loc.start >= lexer.old_single_line_comment_end.start {
                            let contents = lexer.source.contents
                            let mutable end = lexer.current
                            while (end < contents.length()) and not is_newline((contents[end] as character)) {
                                end += 1
                            }
                            lexer.log.add_id(logger::MSG_ID_CSS_JS_COMMENT_IN_CSS, logger::WARNING, &lexer.tracker, logger::Range { loc: loc, len: 2 }, "Comments in CSS use \"/* ... */\" instead of \"//\"")
                            lexer.old_single_line_comment_end.start = (end as int32)
                            lexer.token.flags |= DID_WARN_ABOUT_SINGLE_LINE_COMMENT
                        }
                    }
                }
                lexer.token.kind = T_DELIM_SLASH
            }
            ' ' | '\t' | '\n' | '\r' | '\f' => {
                lexer.step()
                loop {
                    if is_whitespace(lexer.code_point) {
                        lexer.step()
                    } else if (lexer.code_point == '/') and (lexer.current < lexer.source.contents.length()) and (lexer.source.contents[lexer.current] == '*') {
                        let start_range = logger::Range { loc: logger::Loc { start: lexer.token.range.end() }, len: 2 }
                        lexer.step()
                        lexer.step()
                        lexer.consume_to_end_of_multi_line_comment(start_range)
                    } else {
                        break
                    }
                }
                lexer.token.kind = T_WHITESPACE
            }
            '"' | '\'' => {
                lexer.token.kind = lexer.consume_string()
            }
            '#' => {
                lexer.step()
                if is_name_continue(lexer.code_point) or lexer.is_valid_escape() {
                    lexer.token.kind = T_HASH
                    if lexer.would_start_identifier() {
                        lexer.token.flags |= IS_ID
                    }
                    lexer.consume_name()
                } else {
                    lexer.token.kind = T_DELIM
                }
            }
            '(' => {
                lexer.step()
                lexer.token.kind = T_OPEN_PAREN
            }
            ')' => {
                lexer.step()
                lexer.token.kind = T_CLOSE_PAREN
            }
            '[' => {
                lexer.step()
                lexer.token.kind = T_OPEN_BRACKET
            }
            ']' => {
                lexer.step()
                lexer.token.kind = T_CLOSE_BRACKET
            }
            '{' => {
                lexer.step()
                lexer.token.kind = T_OPEN_BRACE
            }
            '}' => {
                lexer.step()
                lexer.token.kind = T_CLOSE_BRACE
            }
            ',' => {
                lexer.step()
                lexer.token.kind = T_COMMA
            }
            ':' => {
                lexer.step()
                lexer.token.kind = T_COLON
            }
            ';' => {
                lexer.step()
                lexer.token.kind = T_SEMICOLON
            }
            '+' => {
                if lexer.would_start_number() {
                    lexer.token.kind = lexer.consume_numeric()
                } else {
                    lexer.step()
                    lexer.token.kind = T_DELIM_PLUS
                }
            }
            '.' => {
                if lexer.would_start_number() {
                    lexer.token.kind = lexer.consume_numeric()
                } else {
                    lexer.step()
                    lexer.token.kind = T_DELIM_DOT
                }
            }
            '-' => {
                if lexer.would_start_number() {
                    lexer.token.kind = lexer.consume_numeric()
                } else if ((lexer.current + 2) <= lexer.source.contents.length()) and (lexer.source.contents[lexer.current..<lexer.current + 2] == "->") {
                    lexer.step()
                    lexer.step()
                    lexer.step()
                    lexer.token.kind = TCDC
                } else if lexer.would_start_identifier() {
                    lexer.token.kind = lexer.consume_ident_like()
                } else {
                    lexer.step()
                    lexer.token.kind = T_DELIM_MINUS
                }
            }
            '<' => {
                if ((lexer.current + 3) <= lexer.source.contents.length()) and (lexer.source.contents[lexer.current..<lexer.current + 3] == "!--") {
                    lexer.step()
                    lexer.step()
                    lexer.step()
                    lexer.step()
                    lexer.token.kind = TCDO
                } else {
                    lexer.step()
                    lexer.token.kind = T_DELIM
                }
            }
            '@' => {
                lexer.step()
                if lexer.would_start_identifier() {
                    lexer.consume_name()
                    lexer.token.kind = T_AT_KEYWORD
                } else {
                    lexer.token.kind = T_DELIM
                }
            }
            '\\' => {
                if lexer.is_valid_escape() {
                    lexer.token.kind = lexer.consume_ident_like()
                } else {
                    lexer.step()
                    lexer.log.add_error(&lexer.tracker, lexer.token.range, "Invalid escape")
                    lexer.token.kind = T_DELIM
                }
            }
            '0' | '1' | '2' | '3' | '4' | '5' | '6' | '7' | '8' | '9' => {
                lexer.token.kind = lexer.consume_numeric()
            }
            '>' => {
                lexer.step()
                lexer.token.kind = T_DELIM_GREATER_THAN
            }
            '~' => {
                lexer.step()
                lexer.token.kind = T_DELIM_TILDE
            }
            '&' => {
                lexer.step()
                lexer.token.kind = T_DELIM_AMPERSAND
            }
            '*' => {
                lexer.step()
                lexer.token.kind = T_DELIM_ASTERISK
            }
            '|' => {
                lexer.step()
                lexer.token.kind = T_DELIM_BAR
            }
            '!' => {
                lexer.step()
                lexer.token.kind = T_DELIM_EXCLAMATION
            }
            '=' => {
                lexer.step()
                lexer.token.kind = T_DELIM_EQUALS
            }
            '^' => {
                lexer.step()
                lexer.token.kind = T_DELIM_CARET
            }
            '$' => {
                lexer.step()
                lexer.token.kind = T_DELIM_DOLLAR
            }
            _ => {
                if is_name_start(lexer.code_point) {
                    lexer.token.kind = lexer.consume_ident_like()
                } else {
                    lexer.step()
                    lexer.token.kind = T_DELIM
                }
            }
        }
        return
    }
}

function (mutable lexer: &Lexer).consume_to_end_of_multi_line_comment(start_range: logger::Range) {
    let mutable start_of_source_mapping_url = 0
    let mutable is_legal_comment = false
    when lexer.code_point is {
        '#' | '@' => {
            if strings::has_prefix(lexer.source.contents[lexer.current..], " sourceMappingURL=") {
                start_of_source_mapping_url = lexer.current + " sourceMappingURL=".length()
            }
        }
        '!' => {
            is_legal_comment = true
        }
    }
    loop {
        when lexer.code_point is {
            '*' => {
                let end_of_source_mapping_url = lexer.current - 1
                lexer.step()
                if lexer.code_point == '/' {
                    let comment_end = lexer.current
                    lexer.step()
                    if start_of_source_mapping_url != 0 {
                        let mutable r = logger::Range { loc: logger::Loc { start: (start_of_source_mapping_url as int32) } }
                        let mutable text = lexer.source.contents[start_of_source_mapping_url..<end_of_source_mapping_url]
                        while ((r.len as integer) < text.length()) and not is_whitespace((text[r.len] as character)) {
                            r.len += 1
                        }
                        lexer.source_mapping_url = logger::Span { text: text[..<r.len], range: r }
                    }
                    {
                        let mutable text_1 = lexer.source.contents[start_range.loc.start..<comment_end]
                        if is_legal_comment or contains_at_preserve_or_at_license(text_1) {
                            text_1 = lexer.source.comment_text_without_indent(logger::Range { loc: start_range.loc, len: (comment_end as int32) - start_range.loc.start })
                            lexer.legal_comments_before = lexer.legal_comments_before.appending(Comment { loc: start_range.loc, text: text_1 })
                        }
                    }
                    return
                }
            }
            EOF => {
                lexer.log.add_error_with_notes(&lexer.tracker, logger::Range { loc: logger::Loc { start: lexer.token.range.end() } }, "Expected \"*/\" to terminate multi-line comment", ([logger::MsgData]) { lexer.tracker.msg_data(start_range, "The multi-line comment starts here:") })
                return
            }
            _ => {
                lexer.step()
            }
        }
    }
}

function contains_at_preserve_or_at_license(text: string) -> boolean {
    for (i, c) in text {
        if (c == '@') and (strings::has_prefix(text[i + 1..], "preserve") or strings::has_prefix(text[i + 1..], "license")) {
            return true
        }
    }
    return false
}

function (lexer: &Lexer).is_valid_escape() -> boolean {
    if lexer.code_point != '\\' {
        return false
    }
    let (c, _) = utf8::decode_rune_in_string(lexer.source.contents[lexer.current..])
    return not is_newline(c)
}

function (lexer: &Lexer).would_start_identifier() -> boolean {
    if is_name_start(lexer.code_point) {
        return true
    }
    if lexer.code_point == '-' {
        let (c, width) = utf8::decode_rune_in_string(lexer.source.contents[lexer.current..])
        if (c == utf8::RUNE_ERROR) and (width <= 1) {
            return false
        }
        if is_name_start(c) or (c == '-') {
            return true
        }
        if c == '\\' {
            let (c2, _) = utf8::decode_rune_in_string(lexer.source.contents[lexer.current + width..])
            return not is_newline(c2)
        }
        return false
    }
    return lexer.is_valid_escape()
}

export function would_start_identifier_without_escapes(text: string) -> boolean {
    let (c, width) = utf8::decode_rune_in_string(text)
    if (c == utf8::RUNE_ERROR) and (width <= 1) {
        return false
    }
    if is_name_start(c) {
        return true
    }
    if c == '-' {
        let (c2, width2) = utf8::decode_rune_in_string(text[width..])
        if (c2 == utf8::RUNE_ERROR) and (width2 <= 1) {
            return false
        }
        if is_name_start(c2) or (c2 == '-') {
            return true
        }
    }
    return false
}

function (lexer: &Lexer).would_start_number() -> boolean {
    if (lexer.code_point >= '0') and (lexer.code_point <= '9') {
        return true
    } else if lexer.code_point == '.' {
        let contents = lexer.source.contents
        if lexer.current < contents.length() {
            let mutable c = contents[lexer.current]
            return (c >= '0') and (c <= '9')
        }
    } else if (lexer.code_point == '+') or (lexer.code_point == '-') {
        let contents_1 = lexer.source.contents
        let n = contents_1.length()
        if lexer.current < n {
            let mutable c_1 = contents_1[lexer.current]
            if (c_1 >= '0') and (c_1 <= '9') {
                return true
            }
            if (c_1 == '.') and ((lexer.current + 1) < n) {
                c_1 = contents_1[lexer.current + 1]
                return (c_1 >= '0') and (c_1 <= '9')
            }
        }
    }
    return false
}

// Note: This function is hot in profiles
function (mutable lexer: &Lexer).consume_name() -> string {
    let contents = lexer.source.contents
    if is_name_continue(lexer.code_point) {
        let n = contents.length()
        let mutable i = lexer.current
        while (i < n) and is_name_continue((contents[i] as character)) {
            i += 1
        }
        lexer.current = i
        lexer.step()
    }
    let raw = contents[lexer.token.range.loc.start..<lexer.token.range.end()]
    if not lexer.is_valid_escape() {
        return raw
    }
    let sb = strings::Builder {}
    sb.write_string(raw)
    sb.write_rune(lexer.consume_escape())
    loop {
        if is_name_continue(lexer.code_point) {
            sb.write_rune(lexer.code_point)
            lexer.step()
        } else if lexer.is_valid_escape() {
            sb.write_rune(lexer.consume_escape())
        } else {
            break
        }
    }
    return sb.string()
}

function (lexer: &Lexer).consume_escape() -> character {
    lexer.step()
    let c = lexer.code_point
    {
        let (mutable hex, ok) = is_hex(c)
        if ok {
            lexer.step()
            {
                let mutable i = 0
                while i < 5 {
                    {
                        let (next, ok_1) = is_hex(lexer.code_point)
                        if ok_1 {
                            lexer.step()
                            hex = (hex * 16) + next
                        } else {
                            break
                        }
                    }
                    i += 1
                }
            }
            if is_whitespace(lexer.code_point) {
                lexer.step()
            }
            if (hex == 0) or ((hex >= 0xD800) and (hex <= 0xDFFF)) or (hex > 0x10FFFF) {
                return utf8::RUNE_ERROR
            }
            return (hex as character)
        }
    }
    if c == EOF {
        return utf8::RUNE_ERROR
    }
    lexer.step()
    return c
}

function (lexer: &Lexer).consume_ident_like() -> T {
    let name = lexer.consume_name()
    if lexer.code_point == '(' {
        lexer.step()
        if name.length() == 3 {
            let (u, r, l) = (name[0], name[1], name[2])
            if ((u == 'u') or (u == 'U')) and ((r == 'r') or (r == 'R')) and ((l == 'l') or (l == 'L')) {
                while is_whitespace(lexer.code_point) {
                    lexer.step()
                }
                if (lexer.code_point != '"') and (lexer.code_point != '\'') {
                    return lexer.consume_url()
                }
            }
        }
        return T_FUNCTION
    }
    return T_IDENT
}

function (lexer: &Lexer).consume_url() -> T {
    label 'valid_url:
    loop {
        when lexer.code_point is {
            ')' => {
                lexer.step()
                return TURL
            }
            EOF => {
                let loc = logger::Loc { start: lexer.token.range.end() }
                lexer.log.add_error(&lexer.tracker, logger::Range { loc: loc }, "Expected \")\" to end URL token")
                return T_BAD_URL
            }
            ' ' | '\t' | '\n' | '\r' | '\f' => {
                lexer.step()
                while is_whitespace(lexer.code_point) {
                    lexer.step()
                }
                if lexer.code_point != ')' {
                    let loc_1 = logger::Loc { start: lexer.token.range.end() }
                    lexer.log.add_error(&lexer.tracker, logger::Range { loc: loc_1 }, "Expected \")\" to end URL token")
                    break 'valid_url
                }
                lexer.step()
                return TURL
            }
            '"' | '\'' | '(' => {
                let r = logger::Range { loc: logger::Loc { start: lexer.token.range.end() }, len: 1 }
                lexer.log.add_error(&lexer.tracker, r, "Expected \")\" to end URL token")
                break 'valid_url
            }
            '\\' => {
                if not lexer.is_valid_escape() {
                    let r_1 = logger::Range { loc: logger::Loc { start: lexer.token.range.end() }, len: 1 }
                    lexer.log.add_error(&lexer.tracker, r_1, "Invalid escape")
                    break 'valid_url
                }
                lexer.consume_escape()
            }
            _ => {
                if is_non_printable(lexer.code_point) {
                    let r_2 = logger::Range { loc: logger::Loc { start: lexer.token.range.end() }, len: 1 }
                    lexer.log.add_error(&lexer.tracker, r_2, "Unexpected non-printable character in URL token")
                }
                lexer.step()
            }
        }
    }
    loop {
        when lexer.code_point is {
            ')' | EOF => {
                lexer.step()
                return T_BAD_URL
            }
            '\\' => {
                if lexer.is_valid_escape() {
                    lexer.consume_escape()
                }
            }
        }
        lexer.step()
    }
}

function (lexer: &Lexer).consume_string() -> T {
    let quote = lexer.code_point
    lexer.step()
    loop {
        when lexer.code_point is {
            '\\' => {
                lexer.step()
                if lexer.code_point == '\r' {
                    lexer.step()
                    if lexer.code_point == '\n' {
                        lexer.step()
                    }
                    continue
                }
            }
            EOF | '\n' | '\r' | '\f' => {
                lexer.log.add_id(logger::MSG_ID_CSS_CSS_SYNTAX_ERROR, logger::WARNING, &lexer.tracker, logger::Range { loc: logger::Loc { start: lexer.token.range.end() } }, "Unterminated string token")
                return T_UNTERMINATED_STRING
            }
            quote => {
                lexer.step()
                return T_STRING
            }
        }
        lexer.step()
    }
}

function (mutable lexer: &Lexer).consume_numeric() -> T {
    if (lexer.code_point == '+') or (lexer.code_point == '-') {
        lexer.step()
    }
    while (lexer.code_point >= '0') and (lexer.code_point <= '9') {
        lexer.step()
    }
    if lexer.code_point == '.' {
        lexer.step()
        while (lexer.code_point >= '0') and (lexer.code_point <= '9') {
            lexer.step()
        }
    }
    if (lexer.code_point == 'e') or (lexer.code_point == 'E') {
        let contents = lexer.source.contents
        if lexer.current < contents.length() {
            let mutable c = contents[lexer.current]
            if ((c == '+') or (c == '-')) and ((lexer.current + 1) < contents.length()) {
                c = contents[lexer.current + 1]
            }
            if (c >= '0') and (c <= '9') {
                lexer.step()
                if (lexer.code_point == '+') or (lexer.code_point == '-') {
                    lexer.step()
                }
                while (lexer.code_point >= '0') and (lexer.code_point <= '9') {
                    lexer.step()
                }
            }
        }
    }
    if lexer.would_start_identifier() {
        lexer.token.unit_offset = (lexer.token.range.len as uint16)
        lexer.consume_name()
        return T_DIMENSION
    }
    if lexer.code_point == '%' {
        lexer.step()
        return T_PERCENTAGE
    }
    return T_NUMBER
}

export function is_name_start(c: character) -> boolean {
    return ((c >= 'a') and (c <= 'z')) or ((c >= 'A') and (c <= 'Z')) or (c == '_') or (c >= 0x80) or (c == '\x00')
}

export function is_name_continue(c: character) -> boolean {
    return is_name_start(c) or ((c >= '0') and (c <= '9')) or (c == '-')
}

function is_newline(c: character) -> boolean {
    when c is {
        '\n' | '\r' | '\f' => {
            return true
        }
    }
    return false
}

function is_whitespace(c: character) -> boolean {
    when c is {
        ' ' | '\t' | '\n' | '\r' | '\f' => {
            return true
        }
    }
    return false
}

function is_hex(c: character) -> (integer, boolean) {
    if (c >= '0') and (c <= '9') {
        return (((c - '0') as integer), true)
    }
    if (c >= 'a') and (c <= 'f') {
        return (((c + (10 - 'a')) as integer), true)
    }
    if (c >= 'A') and (c <= 'F') {
        return (((c + (10 - 'A')) as integer), true)
    }
    return (0, false)
}

function is_non_printable(c: character) -> boolean {
    return (c <= 0x08) or (c == 0x0B) or ((c >= 0x0E) and (c <= 0x1F)) or (c == 0x7F)
}

function decode_escapes_in_token(mutable inner: string) -> string {
    let mutable i = 0
    while i < inner.length() {
        {
            let mutable c = inner[i]
            if (c == '\\') or (c == '\x00') {
                break
            }
        }
        i += 1
    }
    if i == inner.length() {
        return inner
    }
    let sb = strings::Builder {}
    sb.write_string(inner[..<i])
    inner = inner[i..]
    while inner.length() > 0 {
        let (mutable c_1, mutable width) = utf8::decode_rune_in_string(inner)
        inner = inner[width..]
        if c_1 != '\\' {
            if c_1 == '\x00' {
                c_1 = utf8::RUNE_ERROR
            }
            sb.write_rune(c_1)
            continue
        }
        if inner.length() == 0 {
            sb.write_rune(utf8::RUNE_ERROR)
            continue
        }
        (c_1, width) = utf8::decode_rune_in_string(inner)
        inner = inner[width..]
        let (mutable hex, ok) = is_hex(c_1)
        if not ok {
            if (c_1 == '\n') or (c_1 == '\f') {
                continue
            }
            if c_1 == '\r' {
                (c_1, width) = utf8::decode_rune_in_string(inner)
                if c_1 == '\n' {
                    inner = inner[width..]
                }
                continue
            }
            sb.write_rune(c_1)
            continue
        }
        {
            let mutable i_1 = 0
            while (i_1 < 5) and (inner.length() > 0) {
                (c_1, width) = utf8::decode_rune_in_string(inner)
                {
                    let (next, ok_1) = is_hex(c_1)
                    if ok_1 {
                        inner = inner[width..]
                        hex = (hex * 16) + next
                    } else {
                        break
                    }
                }
                i_1 += 1
            }
        }
        if inner.length() > 0 {
            (c_1, width) = utf8::decode_rune_in_string(inner)
            if is_whitespace(c_1) {
                inner = inner[width..]
            }
        }
        if (hex == 0) or ((hex >= 0xD800) and (hex <= 0xDFFF)) or (hex > 0x10FFFF) {
            sb.write_rune(utf8::RUNE_ERROR)
            continue
        }
        sb.write_rune((hex as character))
    }
    return sb.string()
}
