module js_lexer

import fmt
import strconv
import strings
import unicode.utf8
import "github.com/evanw/esbuild/internal/ast"
import "github.com/evanw/esbuild/internal/config"
import "github.com/evanw/esbuild/internal/helpers"
import "github.com/evanw/esbuild/internal/js_ast"
import "github.com/evanw/esbuild/internal/logger"

export type T = uint8

// If you add a new token, remember to add it to "tokenToString" too
export const T_END_OF_FILE: T = 0
export const T_SYNTAX_ERROR: T = 1
// "#!/usr/bin/env node"
export const T_HASHBANG: T = 2
// Literals
export const T_NO_SUBSTITUTION_TEMPLATE_LITERAL: T = 3
export const T_NUMERIC_LITERAL: T = 4
export const T_STRING_LITERAL: T = 5
export const T_BIG_INTEGER_LITERAL: T = 6
// Pseudo-literals
export const T_TEMPLATE_HEAD: T = 7
export const T_TEMPLATE_MIDDLE: T = 8
export const T_TEMPLATE_TAIL: T = 9
// Punctuation
export const T_AMPERSAND: T = 10
export const T_AMPERSAND_AMPERSAND: T = 11
export const T_ASTERISK: T = 12
export const T_ASTERISK_ASTERISK: T = 13
export const T_AT: T = 14
export const T_BAR: T = 15
export const T_BAR_BAR: T = 16
export const T_CARET: T = 17
export const T_CLOSE_BRACE: T = 18
export const T_CLOSE_BRACKET: T = 19
export const T_CLOSE_PAREN: T = 20
export const T_COLON: T = 21
export const T_COMMA: T = 22
export const T_DOT: T = 23
export const T_DOT_DOT_DOT: T = 24
export const T_EQUALS_EQUALS: T = 25
export const T_EQUALS_EQUALS_EQUALS: T = 26
export const T_EQUALS_GREATER_THAN: T = 27
export const T_EXCLAMATION: T = 28
export const T_EXCLAMATION_EQUALS: T = 29
export const T_EXCLAMATION_EQUALS_EQUALS: T = 30
export const T_GREATER_THAN: T = 31
export const T_GREATER_THAN_EQUALS: T = 32
export const T_GREATER_THAN_GREATER_THAN: T = 33
export const T_GREATER_THAN_GREATER_THAN_GREATER_THAN: T = 34
export const T_LESS_THAN: T = 35
export const T_LESS_THAN_EQUALS: T = 36
export const T_LESS_THAN_LESS_THAN: T = 37
export const T_MINUS: T = 38
export const T_MINUS_MINUS: T = 39
export const T_OPEN_BRACE: T = 40
export const T_OPEN_BRACKET: T = 41
export const T_OPEN_PAREN: T = 42
export const T_PERCENT: T = 43
export const T_PLUS: T = 44
export const T_PLUS_PLUS: T = 45
export const T_QUESTION: T = 46
export const T_QUESTION_DOT: T = 47
export const T_QUESTION_QUESTION: T = 48
export const T_SEMICOLON: T = 49
export const T_SLASH: T = 50
export const T_TILDE: T = 51
// Assignments (keep in sync with IsAssign() below)
export const T_AMPERSAND_AMPERSAND_EQUALS: T = 52
export const T_AMPERSAND_EQUALS: T = 53
export const T_ASTERISK_ASTERISK_EQUALS: T = 54
export const T_ASTERISK_EQUALS: T = 55
export const T_BAR_BAR_EQUALS: T = 56
export const T_BAR_EQUALS: T = 57
export const T_CARET_EQUALS: T = 58
export const T_EQUALS: T = 59
export const T_GREATER_THAN_GREATER_THAN_EQUALS: T = 60
export const T_GREATER_THAN_GREATER_THAN_GREATER_THAN_EQUALS: T = 61
export const T_LESS_THAN_LESS_THAN_EQUALS: T = 62
export const T_MINUS_EQUALS: T = 63
export const T_PERCENT_EQUALS: T = 64
export const T_PLUS_EQUALS: T = 65
export const T_QUESTION_QUESTION_EQUALS: T = 66
export const T_SLASH_EQUALS: T = 67
// Class-private fields and methods
export const T_PRIVATE_IDENTIFIER: T = 68
// Identifiers
export const T_IDENTIFIER: T = 69
export const T_ESCAPED_KEYWORD: T = 70
// Reserved words
export const T_BREAK: T = 71
export const T_CASE: T = 72
export const T_CATCH: T = 73
export const T_CLASS: T = 74
export const T_CONST: T = 75
export const T_CONTINUE: T = 76
export const T_DEBUGGER: T = 77
export const T_DEFAULT: T = 78
export const T_DELETE: T = 79
export const T_DO: T = 80
export const T_ELSE: T = 81
export const T_ENUM: T = 82
export const T_EXPORT: T = 83
export const T_EXTENDS: T = 84
export const T_FALSE: T = 85
export const T_FINALLY: T = 86
export const T_FOR: T = 87
export const T_FUNCTION: T = 88
export const T_IF: T = 89
export const T_IMPORT: T = 90
export const T_IN: T = 91
export const T_INSTANCEOF: T = 92
export const T_NEW: T = 93
export const T_NULL: T = 94
export const T_RETURN: T = 95
export const T_SUPER: T = 96
export const T_SWITCH: T = 97
export const T_THIS: T = 98
export const T_THROW: T = 99
export const T_TRUE: T = 100
export const T_TRY: T = 101
export const T_TYPEOF: T = 102
export const T_VAR: T = 103
export const T_VOID: T = 104
export const T_WHILE: T = 105
export const T_WITH: T = 106

export function (t: T).is_assign() -> boolean {
    return (t >= T_AMPERSAND_AMPERSAND_EQUALS) and (t <= T_SLASH_EQUALS)
}

export let keywords = ({string: T}) { "break": T_BREAK, "case": T_CASE, "catch": T_CATCH, "class": T_CLASS, "const": T_CONST, "continue": T_CONTINUE, "debugger": T_DEBUGGER, "default": T_DEFAULT, "delete": T_DELETE, "do": T_DO, "else": T_ELSE, "enum": T_ENUM, "export": T_EXPORT, "extends": T_EXTENDS, "false": T_FALSE, "finally": T_FINALLY, "for": T_FOR, "function": T_FUNCTION, "if": T_IF, "import": T_IMPORT, "in": T_IN, "instanceof": T_INSTANCEOF, "new": T_NEW, "null": T_NULL, "return": T_RETURN, "super": T_SUPER, "switch": T_SWITCH, "this": T_THIS, "throw": T_THROW, "true": T_TRUE, "try": T_TRY, "typeof": T_TYPEOF, "var": T_VAR, "void": T_VOID, "while": T_WHILE, "with": T_WITH }

export let strict_mode_reserved_words = ({string: boolean}) { "implements": true, "interface": true, "let": true, "package": true, "private": true, "protected": true, "public": true, "static": true, "yield": true }

// This represents a string that is maybe a substring of the current file's
// "source.Contents" string. The point of doing this is that if it is a
// substring (the common case), then we can represent it more efficiently.
//
// For compactness and performance, the JS AST represents identifiers as a
// symbol reference instead of as a string. However, we need to track the
// string between the first pass and the second pass because the string is only
// resolved to a symbol in the second pass. To avoid allocating extra memory
// to store the string, we instead use an index+length slice of the original JS
// source code. That index is what "Start" represents here. The length is just
// "len(String)".
//
// Set "Start" to invalid (the zero value) if "String" is not a substring of
// "source.Contents". This is the case for escaped identifiers. For example,
// the identifier "fo\u006f" would be "MaybeSubstring{String: "foo"}". It's
// critical that any code changing the "String" also set "Start" to the zero
// value, which is best done by just overwriting the whole "MaybeSubstring".
//
// The substring range used to be recovered automatically from the string but
// that relied on the Go "unsafe" package which can hypothetically break under
// certain Go compiler optimization passes, so it has been removed and replaced
// with this more error-prone approach that doesn't use "unsafe".
export struct MaybeSubstring {
    export string: string `json:"String" xml:"String,xdefault"`,
    export start: ast::Index32 `json:"Start" xml:"Start,xdefault"`,
}

export struct Lexer {
    export legal_comments_before_token: [logger::Range] `json:"LegalCommentsBeforeToken" xml:"LegalCommentsBeforeToken,xdefault"`,
    export comments_before_token: [logger::Range] `json:"CommentsBeforeToken" xml:"CommentsBeforeToken,xdefault"`,
    export all_comments: [logger::Range] `json:"AllComments" xml:"AllComments,xdefault"`,
    export identifier: MaybeSubstring `json:"Identifier" xml:"Identifier,xdefault"`,
    log: logger::Log,
    source: logger::Source,
    export jsx_factory_pragma_comment: logger::Span `json:"JSXFactoryPragmaComment" xml:"JSXFactoryPragmaComment,xdefault"`,
    export jsx_fragment_pragma_comment: logger::Span `json:"JSXFragmentPragmaComment" xml:"JSXFragmentPragmaComment,xdefault"`,
    export jsx_runtime_pragma_comment: logger::Span `json:"JSXRuntimePragmaComment" xml:"JSXRuntimePragmaComment,xdefault"`,
    export jsx_import_source_pragma_comment: logger::Span `json:"JSXImportSourcePragmaComment" xml:"JSXImportSourcePragmaComment,xdefault"`,
    export source_mapping_url: logger::Span `json:"SourceMappingURL" xml:"SourceMappingURL,xdefault"`,
    export bad_arrow_in_tsx_suggestion: string `json:"BadArrowInTSXSuggestion" xml:"BadArrowInTSXSuggestion,xdefault"`,
    decoded_string_literal_or_nil: [uint16],
    encoded_string_literal_text: string,
    error_suffix: string,
    tracker: logger::LineColumnTracker,
    encoded_string_literal_start: integer,
    export number: float `json:"Number" xml:"Number,xdefault"`,
    current: integer,
    start: integer,
    end: integer,
    export approximate_newline_count: integer `json:"ApproximateNewlineCount" xml:"ApproximateNewlineCount,xdefault"`,
    export could_be_bad_arrow_in_tsx: integer `json:"CouldBeBadArrowInTSX" xml:"CouldBeBadArrowInTSX,xdefault"`,
    export bad_arrow_in_tsx_range: logger::Range `json:"BadArrowInTSXRange" xml:"BadArrowInTSXRange,xdefault"`,
    export legacy_octal_loc: logger::Loc `json:"LegacyOctalLoc" xml:"LegacyOctalLoc,xdefault"`,
    export await_keyword_loc: logger::Loc `json:"AwaitKeywordLoc" xml:"AwaitKeywordLoc,xdefault"`,
    export fn_or_arrow_start_loc: logger::Loc `json:"FnOrArrowStartLoc" xml:"FnOrArrowStartLoc,xdefault"`,
    export previous_backslash_quote_in_jsx: logger::Range `json:"PreviousBackslashQuoteInJSX" xml:"PreviousBackslashQuoteInJSX,xdefault"`,
    export legacy_html_comment_range: logger::Range `json:"LegacyHTMLCommentRange" xml:"LegacyHTMLCommentRange,xdefault"`,
    code_point: character,
    prev_error_loc: logger::Loc,
    json: JSONFlavor,
    export token: T `json:"Token" xml:"Token,xdefault"`,
    ts: config::TSOptions,
    export has_newline_before: boolean `json:"HasNewlineBefore" xml:"HasNewlineBefore,xdefault"`,
    export has_pure_comment_before: boolean `json:"HasPureCommentBefore" xml:"HasPureCommentBefore,xdefault"`,
    export is_legacy_octal_literal: boolean `json:"IsLegacyOctalLiteral" xml:"IsLegacyOctalLiteral,xdefault"`,
    export prev_token_was_await_keyword: boolean `json:"PrevTokenWasAwaitKeyword" xml:"PrevTokenWasAwaitKeyword,xdefault"`,
    rescan_close_brace_as_template_token_field: boolean,
    for_global_name: boolean,
    export is_log_disabled: boolean `json:"IsLogDisabled" xml:"IsLogDisabled,xdefault"`,
}

export struct LexerPanic {
}

export function new_lexer(log: logger::Log, source: logger::Source, ts: config::TSOptions) -> Lexer {
    let lexer = Lexer { log: log, source: source, tracker: logger::make_line_column_tracker(&source), prev_error_loc: logger::Loc { start: -1 }, fn_or_arrow_start_loc: logger::Loc { start: -1 }, ts: ts, json: NOT_JSON }
    lexer.step()
    lexer.next()
    return lexer
}

export function new_lexer_global_name(log: logger::Log, source: logger::Source) -> Lexer {
    let lexer = Lexer { log: log, source: source, tracker: logger::make_line_column_tracker(&source), prev_error_loc: logger::Loc { start: -1 }, fn_or_arrow_start_loc: logger::Loc { start: -1 }, for_global_name: true, json: NOT_JSON }
    lexer.step()
    lexer.next()
    return lexer
}

export type JSONFlavor = uint8

// Specification: https://json.org/
export const JSON: JSONFlavor = 0
// TypeScript's JSON superset is not documented but appears to allow:
// - Comments: https://github.com/microsoft/TypeScript/issues/4987
// - Trailing commas
// - Full JS number syntax
export const TS_CONFIG_JSON: JSONFlavor = 1
// This is used by the JavaScript lexer
export const NOT_JSON: JSONFlavor = 2

export function new_lexer_json(log: logger::Log, source: logger::Source, json: JSONFlavor, error_suffix: string) -> Lexer {
    let lexer = Lexer { log: log, source: source, tracker: logger::make_line_column_tracker(&source), prev_error_loc: logger::Loc { start: -1 }, fn_or_arrow_start_loc: logger::Loc { start: -1 }, error_suffix: error_suffix, json: json }
    lexer.step()
    lexer.next()
    return lexer
}

export function (lexer: &Lexer).loc() -> logger::Loc {
    return logger::Loc { start: (lexer.start as int32) }
}

export function (lexer: &Lexer).range() -> logger::Range {
    return logger::Range { loc: logger::Loc { start: (lexer.start as int32) }, len: ((lexer.end - lexer.start) as int32) }
}

export function (lexer: &Lexer).raw() -> string {
    return lexer.source.contents[lexer.start..<lexer.end]
}

function (lexer: &Lexer).raw_identifier() -> MaybeSubstring {
    return MaybeSubstring { string: lexer.raw(), start: ast::make_index32((lexer.start as uint32)) }
}

export function (mutable lexer: &Lexer).string_literal() -> [uint16] {
    if lexer.decoded_string_literal_or_nil == nil {
        {
            let (decoded, ok, end) = lexer.try_to_decode_escape_sequences(lexer.encoded_string_literal_start, lexer.encoded_string_literal_text, true)
            if not ok {
                lexer.end = end
                lexer.syntax_error()
            } else {
                lexer.decoded_string_literal_or_nil = decoded
            }
        }
    }
    return lexer.decoded_string_literal_or_nil
}

export function (lexer: &Lexer).cooked_and_raw_template_contents() -> ([uint16], string) {
    let mutable raw: string = ""
    when lexer.token is {
        T_NO_SUBSTITUTION_TEMPLATE_LITERAL | T_TEMPLATE_TAIL => {
            raw = lexer.source.contents[lexer.start + 1..<lexer.end - 1]
        }
        T_TEMPLATE_HEAD | T_TEMPLATE_MIDDLE => {
            raw = lexer.source.contents[lexer.start + 1..<lexer.end - 2]
        }
    }
    if strings::index_byte(raw, '\r') != -1 {
        let mutable bytes = (raw as [byte])
        let mutable end = 0
        let mutable i = 0
        while i < bytes.length() {
            let mutable c = bytes[i]
            i += 1
            if c == '\r' {
                if (i < bytes.length()) and (bytes[i] == '\n') {
                    i += 1
                }
                c = '\n'
            }
            bytes[end] = c
            end += 1
        }
        raw = (bytes[..<end] as string)
    }
    let (cooked, _, _) = lexer.try_to_decode_escape_sequences(lexer.start + 1, raw, false)
    return (cooked, raw)
}

export function (lexer: &Lexer).is_identifier_or_keyword() -> boolean {
    return lexer.token >= T_IDENTIFIER
}

export function (lexer: &Lexer).is_contextual_keyword(text: string) -> boolean {
    return (lexer.token == T_IDENTIFIER) and (lexer.raw() == text)
}

export function (lexer: &Lexer).expect_contextual_keyword(text: string) {
    if not lexer.is_contextual_keyword(text) {
        lexer.expected_string(fmt::sprintf("%q", text))
    }
    lexer.next()
}

export function (lexer: &Lexer).syntax_error() {
    let loc = logger::Loc { start: (lexer.end as int32) }
    let mutable message = "Unexpected end of file"
    if lexer.end < lexer.source.contents.length() {
        let (c, _) = utf8::decode_rune_in_string(lexer.source.contents[lexer.end..])
        if c < 0x20 {
            message = fmt::sprintf("Syntax error \"\\x%02X\"", c)
        } else if c >= 0x80 {
            message = fmt::sprintf("Syntax error \"\\u{%x}\"", c)
        } else if c != '"' {
            message = fmt::sprintf("Syntax error \"%c\"", c)
        } else {
            message = "Syntax error '\"'"
        }
    }
    lexer.add_range_error(logger::Range { loc: loc }, message)
    panic(LexerPanic {})
}

export function (lexer: &Lexer).expected_string(text: string) {
    if lexer.prev_token_was_await_keyword {
        let mutable notes: [logger::MsgData] = nil
        if lexer.fn_or_arrow_start_loc.start != -1 {
            let mutable note = lexer.tracker.msg_data(logger::Range { loc: lexer.fn_or_arrow_start_loc }, "Consider adding the \"async\" keyword here:")
            note.location.suggestion = "async"
            notes = ([logger::MsgData]) { note }
        }
        lexer.add_range_error_with_notes(range_of_identifier(lexer.source, lexer.await_keyword_loc), "\"await\" can only be used inside an \"async\" function", notes)
        panic(LexerPanic {})
    }
    let mutable found = fmt::sprintf("%q", lexer.raw())
    if lexer.start == lexer.source.contents.length() {
        found = "end of file"
    }
    let mutable suggestion = ""
    if strings::has_prefix(text, "\"") and strings::has_suffix(text, "\"") {
        suggestion = text[1..<text.length() - 1]
    }
    lexer.add_range_error_with_suggestion(lexer.range(), fmt::sprintf("Expected %s%s but found %s", text, lexer.error_suffix, found), suggestion)
    panic(LexerPanic {})
}

export function (lexer: &Lexer).expected(token: T) {
    {
        let (text, ok) = token_to_string[token]
        if ok {
            lexer.expected_string(text)
        } else {
            lexer.unexpected()
        }
    }
}

export function (lexer: &Lexer).unexpected() {
    let mutable found = fmt::sprintf("%q", lexer.raw())
    if lexer.start == lexer.source.contents.length() {
        found = "end of file"
    }
    lexer.add_range_error(lexer.range(), fmt::sprintf("Unexpected %s%s", found, lexer.error_suffix))
    panic(LexerPanic {})
}

export function (lexer: &Lexer).expect(token: T) {
    if lexer.token != token {
        lexer.expected(token)
    }
    lexer.next()
}

export function (lexer: &Lexer).expect_or_insert_semicolon() {
    if (lexer.token == T_SEMICOLON) or (not lexer.has_newline_before and (lexer.token != T_CLOSE_BRACE) and (lexer.token != T_END_OF_FILE)) {
        lexer.expect(T_SEMICOLON)
    }
}

// This parses a single "<" token. If that is the first part of a longer token,
// this function splits off the first "<" and leaves the remainder of the
// current token as another, smaller token. For example, "<<=" becomes "<=".
export function (mutable lexer: &Lexer).expect_less_than(is_inside_jsx_element: boolean) {
    when lexer.token is {
        T_LESS_THAN => {
            if is_inside_jsx_element {
                lexer.next_inside_jsx_element()
            } else {
                lexer.next()
            }
        }
        T_LESS_THAN_EQUALS => {
            lexer.token = T_EQUALS
            lexer.start += 1
            lexer.maybe_expand_equals()
        }
        T_LESS_THAN_LESS_THAN => {
            lexer.token = T_LESS_THAN
            lexer.start += 1
        }
        T_LESS_THAN_LESS_THAN_EQUALS => {
            lexer.token = T_LESS_THAN_EQUALS
            lexer.start += 1
        }
        _ => {
            lexer.expected(T_LESS_THAN)
        }
    }
}

// This parses a single ">" token. If that is the first part of a longer token,
// this function splits off the first ">" and leaves the remainder of the
// current token as another, smaller token. For example, ">>=" becomes ">=".
export function (mutable lexer: &Lexer).expect_greater_than(is_inside_jsx_element: boolean) {
    when lexer.token is {
        T_GREATER_THAN => {
            if is_inside_jsx_element {
                lexer.next_inside_jsx_element()
            } else {
                lexer.next()
            }
        }
        T_GREATER_THAN_EQUALS => {
            lexer.token = T_EQUALS
            lexer.start += 1
            lexer.maybe_expand_equals()
        }
        T_GREATER_THAN_GREATER_THAN => {
            lexer.token = T_GREATER_THAN
            lexer.start += 1
        }
        T_GREATER_THAN_GREATER_THAN_EQUALS => {
            lexer.token = T_GREATER_THAN_EQUALS
            lexer.start += 1
        }
        T_GREATER_THAN_GREATER_THAN_GREATER_THAN => {
            lexer.token = T_GREATER_THAN_GREATER_THAN
            lexer.start += 1
        }
        T_GREATER_THAN_GREATER_THAN_GREATER_THAN_EQUALS => {
            lexer.token = T_GREATER_THAN_GREATER_THAN_EQUALS
            lexer.start += 1
        }
        _ => {
            lexer.expected(T_GREATER_THAN)
        }
    }
}

function (mutable lexer: &Lexer).maybe_expand_equals() {
    when lexer.code_point is {
        '>' => {
            lexer.token = T_EQUALS_GREATER_THAN
            lexer.step()
        }
        '=' => {
            lexer.token = T_EQUALS_EQUALS
            lexer.step()
            if lexer.token == '=' {
                lexer.token = T_EQUALS_EQUALS_EQUALS
                lexer.step()
            }
        }
    }
}

export function range_of_identifier(source: logger::Source, loc: logger::Loc) -> logger::Range {
    let text = source.contents[loc.start..]
    if text.length() == 0 {
        return logger::Range { loc: loc, len: 0 }
    }
    let mutable i = 0
    let (mutable c, _) = utf8::decode_rune_in_string(text[i..])
    if c == '#' {
        i += 1
        (c, _) = utf8::decode_rune_in_string(text[i..])
    }
    if js_ast::is_identifier_start(c) or (c == '\\') {
        while i < text.length() {
            let (c2, width2) = utf8::decode_rune_in_string(text[i..])
            if c2 == '\\' {
                i += width2
                if ((i + 2) < text.length()) and (text[i] == 'u') and (text[i + 1] == '{') {
                    i += 2
                    while i < text.length() {
                        if text[i] == '}' {
                            i += 1
                            break
                        }
                        i += 1
                    }
                }
            } else if not js_ast::is_identifier_continue(c2) {
                return logger::Range { loc: loc, len: (i as int32) }
            } else {
                i += width2
            }
        }
    }
    return source.range_of_string(loc)
}

export function range_of_import_assertion(source: logger::Source, assertion: ast::AssertEntry) -> logger::Range {
    let loc = range_of_identifier(source, assertion.key_loc).loc
    return logger::Range { loc: loc, len: source.range_of_string(assertion.value_loc).end() - loc.start }
}

export function (lexer: &Lexer).expect_jsx_element_child(token: T) {
    if lexer.token != token {
        lexer.expected(token)
    }
    lexer.next_jsx_element_child()
}

export function (mutable lexer: &Lexer).next_jsx_element_child() {
    lexer.has_newline_before = false
    let original_start = lexer.end
    loop {
        lexer.start = lexer.end
        lexer.token = 0
        when lexer.code_point is {
            -1 => {
                lexer.token = T_END_OF_FILE
            }
            '{' => {
                lexer.step()
                lexer.token = T_OPEN_BRACE
            }
            '<' => {
                lexer.step()
                lexer.token = T_LESS_THAN
            }
            _ => {
                let mutable needs_fixing = false
                label 'string_literal:
                loop {
                    when lexer.code_point is {
                        -1 | '{' | '<' => {
                            break 'string_literal
                        }
                        '&' | '\r' | '\n' | '\u2028' | '\u2029' => {
                            needs_fixing = true
                            lexer.step()
                        }
                        '}' | '>' => {
                            let mutable replacement: string = ""
                            if lexer.code_point == '}' {
                                replacement = "{'}'}"
                            } else {
                                replacement = "{'>'}"
                            }
                            let mutable msg = logger::Msg { kind: logger::ERROR, data: lexer.tracker.msg_data(logger::Range { loc: logger::Loc { start: (lexer.end as int32) }, len: 1 }, fmt::sprintf("The character \"%c\" is not valid inside a JSX element", lexer.code_point)) }
                            if (lexer.could_be_bad_arrow_in_tsx > 0) and (lexer.code_point == '>') and (lexer.source.contents[lexer.end - 1] == '=') {
                                msg.notes = ([logger::MsgData]) { lexer.tracker.msg_data(lexer.bad_arrow_in_tsx_range, "TypeScript's TSX syntax interprets arrow functions with a single generic type parameter as an opening JSX element. " + "If you want it to be interpreted as an arrow function instead, you need to add a trailing comma after the type parameter to disambiguate:") }
                                msg.notes[0].location.suggestion = lexer.bad_arrow_in_tsx_suggestion
                            } else {
                                msg.notes = ([logger::MsgData]) { logger::MsgData { text: fmt::sprintf("Did you mean to escape it as %q instead?", replacement) } }
                                msg.data.location.suggestion = replacement
                                if not lexer.ts.parse {
                                    msg.kind = logger::WARNING
                                }
                            }
                            lexer.log.add_msg(msg)
                            lexer.step()
                        }
                        _ => {
                            if lexer.code_point >= 0x80 {
                                needs_fixing = true
                            }
                            lexer.step()
                        }
                    }
                }
                lexer.token = T_STRING_LITERAL
                let text = lexer.source.contents[original_start..<lexer.end]
                if needs_fixing {
                    lexer.decoded_string_literal_or_nil = fix_whitespace_and_decode_jsx_entities(text)
                    if lexer.decoded_string_literal_or_nil.length() == 0 {
                        lexer.has_newline_before = true
                        continue
                    }
                } else {
                    let n = text.length()
                    let mutable copy_1 = ([uint16])::with_length(n)
                    {
                        let mutable i = 0
                        while i < n {
                            copy_1[i] = (text[i] as uint16)
                            i += 1
                        }
                    }
                    lexer.decoded_string_literal_or_nil = copy_1
                }
            }
        }
        break
    }
}

export function (lexer: &Lexer).expect_inside_jsx_element(token: T) {
    if lexer.token != token {
        lexer.expected(token)
    }
    lexer.next_inside_jsx_element()
}

export function (mutable lexer: &Lexer).next_inside_jsx_element() {
    lexer.has_newline_before = false
    loop {
        lexer.start = lexer.end
        lexer.token = 0
        when lexer.code_point is {
            -1 => {
                lexer.token = T_END_OF_FILE
            }
            '\r' | '\n' | '\u2028' | '\u2029' => {
                lexer.step()
                lexer.has_newline_before = true
                continue
            }
            '\t' | ' ' => {
                lexer.step()
                continue
            }
            '.' => {
                lexer.step()
                lexer.token = T_DOT
            }
            ':' => {
                lexer.step()
                lexer.token = T_COLON
            }
            '=' => {
                lexer.step()
                lexer.token = T_EQUALS
            }
            '{' => {
                lexer.step()
                lexer.token = T_OPEN_BRACE
            }
            '}' => {
                lexer.step()
                lexer.token = T_CLOSE_BRACE
            }
            '<' => {
                lexer.step()
                lexer.token = T_LESS_THAN
            }
            '>' => {
                lexer.step()
                lexer.token = T_GREATER_THAN
            }
            '/' => {
                lexer.step()
                when lexer.code_point is {
                    '/' => {
                        label 'single_line_comment:
                        loop {
                            lexer.step()
                            when lexer.code_point is {
                                '\r' | '\n' | '\u2028' | '\u2029' => {
                                    break 'single_line_comment
                                }
                                -1 => {
                                    break 'single_line_comment
                                }
                            }
                        }
                        continue
                    }
                    '*' => {
                        lexer.step()
                        let start_range = lexer.range()
                        label 'multi_line_comment:
                        loop {
                            when lexer.code_point is {
                                '*' => {
                                    lexer.step()
                                    if lexer.code_point == '/' {
                                        lexer.step()
                                        break 'multi_line_comment
                                    }
                                }
                                '\r' | '\n' | '\u2028' | '\u2029' => {
                                    lexer.step()
                                    lexer.has_newline_before = true
                                }
                                -1 => {
                                    lexer.start = lexer.end
                                    lexer.add_range_error_with_notes(logger::Range { loc: lexer.loc() }, "Expected \"*/\" to terminate multi-line comment", ([logger::MsgData]) { lexer.tracker.msg_data(start_range, "The multi-line comment starts here:") })
                                    panic(LexerPanic {})
                                }
                                _ => {
                                    lexer.step()
                                }
                            }
                        }
                        continue
                    }
                    _ => {
                        lexer.token = T_SLASH
                    }
                }
            }
            '\'' | '"' => {
                let mutable backslash: logger::Range = logger::Range {}
                let quote = lexer.code_point
                let mutable needs_decode = false
                lexer.step()
                label 'string_literal:
                loop {
                    when lexer.code_point is {
                        -1 => {
                            lexer.syntax_error()
                        }
                        '&' => {
                            needs_decode = true
                            lexer.step()
                        }
                        '\\' => {
                            backslash = logger::Range { loc: logger::Loc { start: (lexer.end as int32) }, len: 1 }
                            lexer.step()
                            continue
                        }
                        quote => {
                            if backslash.len > 0 {
                                backslash.len += 1
                                lexer.previous_backslash_quote_in_jsx = backslash
                            }
                            lexer.step()
                            break 'string_literal
                        }
                        _ => {
                            if lexer.code_point >= 0x80 {
                                needs_decode = true
                            }
                            lexer.step()
                        }
                    }
                    backslash = logger::Range {}
                }
                lexer.token = T_STRING_LITERAL
                let text = lexer.source.contents[lexer.start + 1..<lexer.end - 1]
                if needs_decode {
                    lexer.decoded_string_literal_or_nil = decode_jsx_entities(([uint16])::with_length(0), text)
                } else {
                    let n = text.length()
                    let mutable copy_1 = ([uint16])::with_length(n)
                    {
                        let mutable i = 0
                        while i < n {
                            copy_1[i] = (text[i] as uint16)
                            i += 1
                        }
                    }
                    lexer.decoded_string_literal_or_nil = copy_1
                }
            }
            _ => {
                if js_ast::is_whitespace(lexer.code_point) {
                    lexer.step()
                    continue
                }
                if js_ast::is_identifier_start(lexer.code_point) {
                    lexer.step()
                    while js_ast::is_identifier_continue(lexer.code_point) or (lexer.code_point == '-') {
                        lexer.step()
                    }
                    lexer.identifier = lexer.raw_identifier()
                    lexer.token = T_IDENTIFIER
                    break
                }
                lexer.end = lexer.current
                lexer.token = T_SYNTAX_ERROR
            }
        }
        return
    }
}

export function (mutable lexer: &Lexer).next() {
    lexer.has_newline_before = lexer.end == 0
    lexer.has_pure_comment_before = false
    lexer.prev_token_was_await_keyword = false
    lexer.legal_comments_before_token = lexer.legal_comments_before_token[..<0]
    lexer.comments_before_token = lexer.comments_before_token[..<0]
    loop {
        lexer.start = lexer.end
        lexer.token = 0
        when lexer.code_point is {
            -1 => {
                lexer.token = T_END_OF_FILE
            }
            '#' => {
                if (lexer.start == 0) and strings::has_prefix(lexer.source.contents, "#!") {
                    lexer.token = T_HASHBANG
                    label 'hashbang:
                    loop {
                        lexer.step()
                        when lexer.code_point is {
                            '\r' | '\n' | '\u2028' | '\u2029' => {
                                break 'hashbang
                            }
                            -1 => {
                                break 'hashbang
                            }
                        }
                    }
                    lexer.identifier = lexer.raw_identifier()
                } else {
                    lexer.step()
                    if lexer.code_point == '\\' {
                        (lexer.identifier, _) = lexer.scan_identifier_with_escapes(PRIVATE_IDENTIFIER)
                    } else {
                        if not js_ast::is_identifier_start(lexer.code_point) {
                            lexer.syntax_error()
                        }
                        lexer.step()
                        while js_ast::is_identifier_continue(lexer.code_point) {
                            lexer.step()
                        }
                        if lexer.code_point == '\\' {
                            (lexer.identifier, _) = lexer.scan_identifier_with_escapes(PRIVATE_IDENTIFIER)
                        } else {
                            lexer.identifier = lexer.raw_identifier()
                        }
                    }
                    lexer.token = T_PRIVATE_IDENTIFIER
                }
            }
            '\r' | '\n' | '\u2028' | '\u2029' => {
                lexer.step()
                lexer.has_newline_before = true
                continue
            }
            '\t' | ' ' => {
                lexer.step()
                continue
            }
            '(' => {
                lexer.step()
                lexer.token = T_OPEN_PAREN
            }
            ')' => {
                lexer.step()
                lexer.token = T_CLOSE_PAREN
            }
            '[' => {
                lexer.step()
                lexer.token = T_OPEN_BRACKET
            }
            ']' => {
                lexer.step()
                lexer.token = T_CLOSE_BRACKET
            }
            '{' => {
                lexer.step()
                lexer.token = T_OPEN_BRACE
            }
            '}' => {
                lexer.step()
                lexer.token = T_CLOSE_BRACE
            }
            ',' => {
                lexer.step()
                lexer.token = T_COMMA
            }
            ':' => {
                lexer.step()
                lexer.token = T_COLON
            }
            ';' => {
                lexer.step()
                lexer.token = T_SEMICOLON
            }
            '@' => {
                lexer.step()
                lexer.token = T_AT
            }
            '~' => {
                lexer.step()
                lexer.token = T_TILDE
            }
            '?' => {
                lexer.step()
                when lexer.code_point is {
                    '?' => {
                        lexer.step()
                        when lexer.code_point is {
                            '=' => {
                                lexer.step()
                                lexer.token = T_QUESTION_QUESTION_EQUALS
                            }
                            _ => {
                                lexer.token = T_QUESTION_QUESTION
                            }
                        }
                    }
                    '.' => {
                        lexer.token = T_QUESTION
                        let current = lexer.current
                        let contents = lexer.source.contents
                        if current < contents.length() {
                            let c = contents[current]
                            if (c < '0') or (c > '9') {
                                lexer.step()
                                lexer.token = T_QUESTION_DOT
                            }
                        }
                    }
                    _ => {
                        lexer.token = T_QUESTION
                    }
                }
            }
            '%' => {
                lexer.step()
                when lexer.code_point is {
                    '=' => {
                        lexer.step()
                        lexer.token = T_PERCENT_EQUALS
                    }
                    _ => {
                        lexer.token = T_PERCENT
                    }
                }
            }
            '&' => {
                lexer.step()
                when lexer.code_point is {
                    '=' => {
                        lexer.step()
                        lexer.token = T_AMPERSAND_EQUALS
                    }
                    '&' => {
                        lexer.step()
                        when lexer.code_point is {
                            '=' => {
                                lexer.step()
                                lexer.token = T_AMPERSAND_AMPERSAND_EQUALS
                            }
                            _ => {
                                lexer.token = T_AMPERSAND_AMPERSAND
                            }
                        }
                    }
                    _ => {
                        lexer.token = T_AMPERSAND
                    }
                }
            }
            '|' => {
                lexer.step()
                when lexer.code_point is {
                    '=' => {
                        lexer.step()
                        lexer.token = T_BAR_EQUALS
                    }
                    '|' => {
                        lexer.step()
                        when lexer.code_point is {
                            '=' => {
                                lexer.step()
                                lexer.token = T_BAR_BAR_EQUALS
                            }
                            _ => {
                                lexer.token = T_BAR_BAR
                            }
                        }
                    }
                    _ => {
                        lexer.token = T_BAR
                    }
                }
            }
            '^' => {
                lexer.step()
                when lexer.code_point is {
                    '=' => {
                        lexer.step()
                        lexer.token = T_CARET_EQUALS
                    }
                    _ => {
                        lexer.token = T_CARET
                    }
                }
            }
            '+' => {
                lexer.step()
                when lexer.code_point is {
                    '=' => {
                        lexer.step()
                        lexer.token = T_PLUS_EQUALS
                    }
                    '+' => {
                        lexer.step()
                        lexer.token = T_PLUS_PLUS
                    }
                    _ => {
                        lexer.token = T_PLUS
                    }
                }
            }
            '-' => {
                lexer.step()
                when lexer.code_point is {
                    '=' => {
                        lexer.step()
                        lexer.token = T_MINUS_EQUALS
                    }
                    '-' => {
                        lexer.step()
                        if (lexer.code_point == '>') and lexer.has_newline_before {
                            lexer.step()
                            lexer.legacy_html_comment_range = lexer.range()
                            lexer.log.add_id(logger::MSG_ID_JS_HTML_COMMENT_IN_JS, logger::WARNING, &lexer.tracker, lexer.range(), "Treating \"-->\" as the start of a legacy HTML single-line comment")
                            label 'single_line_html_close_comment:
                            loop {
                                when lexer.code_point is {
                                    '\r' | '\n' | '\u2028' | '\u2029' => {
                                        break 'single_line_html_close_comment
                                    }
                                    -1 => {
                                        break 'single_line_html_close_comment
                                    }
                                }
                                lexer.step()
                            }
                            continue
                        }
                        lexer.token = T_MINUS_MINUS
                    }
                    _ => {
                        lexer.token = T_MINUS
                        if (lexer.json == JSON) and (lexer.code_point != '.') and ((lexer.code_point < '0') or (lexer.code_point > '9')) {
                            lexer.unexpected()
                        }
                    }
                }
            }
            '*' => {
                lexer.step()
                when lexer.code_point is {
                    '=' => {
                        lexer.step()
                        lexer.token = T_ASTERISK_EQUALS
                    }
                    '*' => {
                        lexer.step()
                        when lexer.code_point is {
                            '=' => {
                                lexer.step()
                                lexer.token = T_ASTERISK_ASTERISK_EQUALS
                            }
                            _ => {
                                lexer.token = T_ASTERISK_ASTERISK
                            }
                        }
                    }
                    _ => {
                        lexer.token = T_ASTERISK
                    }
                }
            }
            '/' => {
                lexer.step()
                if lexer.for_global_name {
                    lexer.token = T_SLASH
                    break
                }
                when lexer.code_point is {
                    '=' => {
                        lexer.step()
                        lexer.token = T_SLASH_EQUALS
                    }
                    '/' => {
                        label 'single_line_comment:
                        loop {
                            lexer.step()
                            when lexer.code_point is {
                                '\r' | '\n' | '\u2028' | '\u2029' => {
                                    break 'single_line_comment
                                }
                                -1 => {
                                    break 'single_line_comment
                                }
                            }
                        }
                        if lexer.json == JSON {
                            lexer.add_range_error(lexer.range(), "JSON does not support comments")
                        }
                        lexer.scan_comment_text()
                        continue
                    }
                    '*' => {
                        lexer.step()
                        let start_range = lexer.range()
                        label 'multi_line_comment:
                        loop {
                            when lexer.code_point is {
                                '*' => {
                                    lexer.step()
                                    if lexer.code_point == '/' {
                                        lexer.step()
                                        break 'multi_line_comment
                                    }
                                }
                                '\r' | '\n' | '\u2028' | '\u2029' => {
                                    lexer.step()
                                    lexer.has_newline_before = true
                                }
                                -1 => {
                                    lexer.start = lexer.end
                                    lexer.add_range_error_with_notes(logger::Range { loc: lexer.loc() }, "Expected \"*/\" to terminate multi-line comment", ([logger::MsgData]) { lexer.tracker.msg_data(start_range, "The multi-line comment starts here:") })
                                    panic(LexerPanic {})
                                }
                                _ => {
                                    lexer.step()
                                }
                            }
                        }
                        if lexer.json == JSON {
                            lexer.add_range_error(lexer.range(), "JSON does not support comments")
                        }
                        lexer.scan_comment_text()
                        continue
                    }
                    _ => {
                        lexer.token = T_SLASH
                    }
                }
            }
            '=' => {
                lexer.step()
                when lexer.code_point is {
                    '>' => {
                        lexer.step()
                        lexer.token = T_EQUALS_GREATER_THAN
                    }
                    '=' => {
                        lexer.step()
                        when lexer.code_point is {
                            '=' => {
                                lexer.step()
                                lexer.token = T_EQUALS_EQUALS_EQUALS
                            }
                            _ => {
                                lexer.token = T_EQUALS_EQUALS
                            }
                        }
                    }
                    _ => {
                        lexer.token = T_EQUALS
                    }
                }
            }
            '<' => {
                lexer.step()
                when lexer.code_point is {
                    '=' => {
                        lexer.step()
                        lexer.token = T_LESS_THAN_EQUALS
                    }
                    '<' => {
                        lexer.step()
                        when lexer.code_point is {
                            '=' => {
                                lexer.step()
                                lexer.token = T_LESS_THAN_LESS_THAN_EQUALS
                            }
                            _ => {
                                lexer.token = T_LESS_THAN_LESS_THAN
                            }
                        }
                    }
                    '!' => {
                        if strings::has_prefix(lexer.source.contents[lexer.start..], "<!--") {
                            lexer.step()
                            lexer.step()
                            lexer.step()
                            lexer.legacy_html_comment_range = lexer.range()
                            lexer.log.add_id(logger::MSG_ID_JS_HTML_COMMENT_IN_JS, logger::WARNING, &lexer.tracker, lexer.range(), "Treating \"<!--\" as the start of a legacy HTML single-line comment")
                            label 'single_line_html_open_comment:
                            loop {
                                when lexer.code_point is {
                                    '\r' | '\n' | '\u2028' | '\u2029' => {
                                        break 'single_line_html_open_comment
                                    }
                                    -1 => {
                                        break 'single_line_html_open_comment
                                    }
                                }
                                lexer.step()
                            }
                            continue
                        }
                        lexer.token = T_LESS_THAN
                    }
                    _ => {
                        lexer.token = T_LESS_THAN
                    }
                }
            }
            '>' => {
                lexer.step()
                when lexer.code_point is {
                    '=' => {
                        lexer.step()
                        lexer.token = T_GREATER_THAN_EQUALS
                    }
                    '>' => {
                        lexer.step()
                        when lexer.code_point is {
                            '=' => {
                                lexer.step()
                                lexer.token = T_GREATER_THAN_GREATER_THAN_EQUALS
                            }
                            '>' => {
                                lexer.step()
                                when lexer.code_point is {
                                    '=' => {
                                        lexer.step()
                                        lexer.token = T_GREATER_THAN_GREATER_THAN_GREATER_THAN_EQUALS
                                    }
                                    _ => {
                                        lexer.token = T_GREATER_THAN_GREATER_THAN_GREATER_THAN
                                    }
                                }
                            }
                            _ => {
                                lexer.token = T_GREATER_THAN_GREATER_THAN
                            }
                        }
                    }
                    _ => {
                        lexer.token = T_GREATER_THAN
                    }
                }
            }
            '!' => {
                lexer.step()
                when lexer.code_point is {
                    '=' => {
                        lexer.step()
                        when lexer.code_point is {
                            '=' => {
                                lexer.step()
                                lexer.token = T_EXCLAMATION_EQUALS_EQUALS
                            }
                            _ => {
                                lexer.token = T_EXCLAMATION_EQUALS
                            }
                        }
                    }
                    _ => {
                        lexer.token = T_EXCLAMATION
                    }
                }
            }
            '\'' | '"' | '`' => {
                let quote = lexer.code_point
                let mutable needs_slow_path = false
                let mutable suffix_len = 1
                if quote != '`' {
                    lexer.token = T_STRING_LITERAL
                } else if lexer.rescan_close_brace_as_template_token_field {
                    lexer.token = T_TEMPLATE_TAIL
                } else {
                    lexer.token = T_NO_SUBSTITUTION_TEMPLATE_LITERAL
                }
                lexer.step()
                label 'string_literal:
                loop {
                    when lexer.code_point is {
                        '\\' => {
                            needs_slow_path = true
                            lexer.step()
                            if (lexer.code_point == '\r') and (lexer.json != JSON) {
                                lexer.step()
                                if lexer.code_point == '\n' {
                                    lexer.step()
                                }
                                continue
                            }
                        }
                        -1 => {
                            lexer.add_range_error(logger::Range { loc: logger::Loc { start: (lexer.end as int32) } }, "Unterminated string literal")
                            panic(LexerPanic {})
                        }
                        '\r' => {
                            if quote != '`' {
                                lexer.add_range_error(logger::Range { loc: logger::Loc { start: (lexer.end as int32) } }, "Unterminated string literal")
                                panic(LexerPanic {})
                            }
                            needs_slow_path = true
                        }
                        '\n' => {
                            if quote != '`' {
                                lexer.add_range_error(logger::Range { loc: logger::Loc { start: (lexer.end as int32) } }, "Unterminated string literal")
                                panic(LexerPanic {})
                            }
                        }
                        '$' => {
                            if quote == '`' {
                                lexer.step()
                                if lexer.code_point == '{' {
                                    suffix_len = 2
                                    lexer.step()
                                    if lexer.rescan_close_brace_as_template_token_field {
                                        lexer.token = T_TEMPLATE_MIDDLE
                                    } else {
                                        lexer.token = T_TEMPLATE_HEAD
                                    }
                                    break 'string_literal
                                }
                                continue 'string_literal
                            }
                        }
                        quote => {
                            lexer.step()
                            break 'string_literal
                        }
                        _ => {
                            if lexer.code_point >= 0x80 {
                                needs_slow_path = true
                            } else if (lexer.json == JSON) and (lexer.code_point < 0x20) {
                                lexer.syntax_error()
                            }
                        }
                    }
                    lexer.step()
                }
                let text = lexer.source.contents[lexer.start + 1..<lexer.end - suffix_len]
                if needs_slow_path {
                    lexer.decoded_string_literal_or_nil = nil
                    lexer.encoded_string_literal_start = lexer.start + 1
                    lexer.encoded_string_literal_text = text
                } else {
                    let n = text.length()
                    let mutable copy_1 = ([uint16])::with_length(n)
                    {
                        let mutable i = 0
                        while i < n {
                            copy_1[i] = (text[i] as uint16)
                            i += 1
                        }
                    }
                    lexer.decoded_string_literal_or_nil = copy_1
                }
                if (quote == '\'') and ((lexer.json == JSON) or (lexer.json == TS_CONFIG_JSON)) {
                    lexer.add_range_error(lexer.range(), "JSON strings must use double quotes")
                }
            }
            '_' | '$' | 'a' | 'b' | 'c' | 'd' | 'e' | 'f' | 'g' | 'h' | 'i' | 'j' | 'k' | 'l' | 'm' | 'n' | 'o' | 'p' | 'q' | 'r' | 's' | 't' | 'u' | 'v' | 'w' | 'x' | 'y' | 'z' | 'A' | 'B' | 'C' | 'D' | 'E' | 'F' | 'G' | 'H' | 'I' | 'J' | 'K' | 'L' | 'M' | 'N' | 'O' | 'P' | 'Q' | 'R' | 'S' | 'T' | 'U' | 'V' | 'W' | 'X' | 'Y' | 'Z' => {
                let contents_1 = lexer.source.contents
                let n_1 = contents_1.length()
                let mutable i_1 = lexer.current
                while i_1 < n_1 {
                    let c_1 = contents_1[i_1]
                    if ((c_1 < 'a') or (c_1 > 'z')) and ((c_1 < 'A') or (c_1 > 'Z')) and ((c_1 < '0') or (c_1 > '9')) and (c_1 != '_') and (c_1 != '$') {
                        break
                    }
                    i_1 += 1
                }
                lexer.current = i_1
                lexer.step()
                if lexer.code_point >= 0x80 {
                    while js_ast::is_identifier_continue(lexer.code_point) {
                        lexer.step()
                    }
                }
                if lexer.code_point == '\\' {
                    (lexer.identifier, lexer.token) = lexer.scan_identifier_with_escapes(NORMAL_IDENTIFIER)
                    break
                }
                lexer.identifier = lexer.raw_identifier()
                lexer.token = keywords[lexer.raw()]
                if lexer.token == 0 {
                    lexer.token = T_IDENTIFIER
                }
            }
            '\\' => {
                (lexer.identifier, lexer.token) = lexer.scan_identifier_with_escapes(NORMAL_IDENTIFIER)
            }
            '.' | '0' | '1' | '2' | '3' | '4' | '5' | '6' | '7' | '8' | '9' => {
                lexer.parse_numeric_literal_or_dot()
            }
            _ => {
                if js_ast::is_whitespace(lexer.code_point) {
                    lexer.step()
                    continue
                }
                if js_ast::is_identifier_start(lexer.code_point) {
                    lexer.step()
                    while js_ast::is_identifier_continue(lexer.code_point) {
                        lexer.step()
                    }
                    if lexer.code_point == '\\' {
                        (lexer.identifier, lexer.token) = lexer.scan_identifier_with_escapes(NORMAL_IDENTIFIER)
                    } else {
                        lexer.token = T_IDENTIFIER
                        lexer.identifier = lexer.raw_identifier()
                    }
                    break
                }
                lexer.end = lexer.current
                lexer.token = T_SYNTAX_ERROR
            }
        }
        return
    }
}

type IdentifierKind = uint8

const NORMAL_IDENTIFIER: IdentifierKind = 0
const PRIVATE_IDENTIFIER: IdentifierKind = 1

// This is an edge case that doesn't really exist in the wild, so it doesn't
// need to be as fast as possible.
function (mutable lexer: &Lexer).scan_identifier_with_escapes(kind: IdentifierKind) -> (MaybeSubstring, T) {
    loop {
        if lexer.code_point == '\\' {
            lexer.step()
            if lexer.code_point != 'u' {
                lexer.syntax_error()
            }
            lexer.step()
            if lexer.code_point == '{' {
                lexer.step()
                while lexer.code_point != '}' {
                    when lexer.code_point is {
                        '0' | '1' | '2' | '3' | '4' | '5' | '6' | '7' | '8' | '9' | 'a' | 'b' | 'c' | 'd' | 'e' | 'f' | 'A' | 'B' | 'C' | 'D' | 'E' | 'F' => {
                            lexer.step()
                        }
                        _ => {
                            lexer.syntax_error()
                        }
                    }
                }
                lexer.step()
            } else {
                {
                    let mutable j = 0
                    while j < 4 {
                        when lexer.code_point is {
                            '0' | '1' | '2' | '3' | '4' | '5' | '6' | '7' | '8' | '9' | 'a' | 'b' | 'c' | 'd' | 'e' | 'f' | 'A' | 'B' | 'C' | 'D' | 'E' | 'F' => {
                                lexer.step()
                            }
                            _ => {
                                lexer.syntax_error()
                            }
                        }
                        j += 1
                    }
                }
            }
            continue
        }
        if not js_ast::is_identifier_continue(lexer.code_point) {
            break
        }
        lexer.step()
    }
    let (decoded, ok, end) = lexer.try_to_decode_escape_sequences(lexer.start, lexer.raw(), true)
    if not ok {
        lexer.end = end
        lexer.syntax_error()
    }
    let text = (helpers::utf16_to_string(decoded) as string)
    let mutable identifier = text
    if kind == PRIVATE_IDENTIFIER {
        identifier = identifier[1..]
    }
    if not js_ast::is_identifier(identifier) {
        lexer.add_range_error(logger::Range { loc: logger::Loc { start: (lexer.start as int32) }, len: ((lexer.end - lexer.start) as int32) }, fmt::sprintf("Invalid identifier: %q", text))
    }
    if keywords[text] != 0 {
        return (MaybeSubstring { string: text }, T_ESCAPED_KEYWORD)
    } else {
        return (MaybeSubstring { string: text }, T_IDENTIFIER)
    }
}

function (mutable lexer: &Lexer).parse_numeric_literal_or_dot() {
    let first = lexer.code_point
    lexer.step()
    if (first == '.') and ((lexer.code_point < '0') or (lexer.code_point > '9')) {
        if (lexer.code_point == '.') and (lexer.current < lexer.source.contents.length()) and (lexer.source.contents[lexer.current] == '.') {
            lexer.step()
            lexer.step()
            lexer.token = T_DOT_DOT_DOT
            return
        }
        lexer.token = T_DOT
        return
    }
    let mutable underscore_count = 0
    let mutable last_underscore_end = 0
    let mutable has_dot_or_exponent = first == '.'
    let mutable is_missing_digit_after_dot = false
    let mutable base = 0.0
    lexer.is_legacy_octal_literal = false
    lexer.token = T_NUMERIC_LITERAL
    if first == '0' {
        when lexer.code_point is {
            'b' | 'B' => {
                base = 2
            }
            'o' | 'O' => {
                base = 8
            }
            'x' | 'X' => {
                base = 16
            }
            '0' | '1' | '2' | '3' | '4' | '5' | '6' | '7' | '_' => {
                base = 8
                lexer.is_legacy_octal_literal = true
            }
            '8' | '9' => {
                lexer.is_legacy_octal_literal = true
            }
        }
    }
    if base != 0 {
        let mutable is_first = true
        let mutable is_invalid_legacy_octal_literal = false
        lexer.number = 0
        if not lexer.is_legacy_octal_literal {
            lexer.step()
        }
        label 'integer_literal:
        loop {
            when lexer.code_point is {
                '_' => {
                    if (last_underscore_end > 0) and (lexer.end == (last_underscore_end + 1)) {
                        lexer.syntax_error()
                    }
                    if is_first or lexer.is_legacy_octal_literal {
                        lexer.syntax_error()
                    }
                    last_underscore_end = lexer.end
                    underscore_count += 1
                }
                '0' | '1' => {
                    lexer.number = (lexer.number * base) + ((lexer.code_point - '0') as float)
                }
                '2' | '3' | '4' | '5' | '6' | '7' => {
                    if base == 2 {
                        lexer.syntax_error()
                    }
                    lexer.number = (lexer.number * base) + ((lexer.code_point - '0') as float)
                }
                '8' | '9' => {
                    if lexer.is_legacy_octal_literal {
                        is_invalid_legacy_octal_literal = true
                    } else if base < 10 {
                        lexer.syntax_error()
                    }
                    lexer.number = (lexer.number * base) + ((lexer.code_point - '0') as float)
                }
                'A' | 'B' | 'C' | 'D' | 'E' | 'F' => {
                    if base != 16 {
                        lexer.syntax_error()
                    }
                    lexer.number = (lexer.number * base) + (((lexer.code_point + 10) - 'A') as float)
                }
                'a' | 'b' | 'c' | 'd' | 'e' | 'f' => {
                    if base != 16 {
                        lexer.syntax_error()
                    }
                    lexer.number = (lexer.number * base) + (((lexer.code_point + 10) - 'a') as float)
                }
                _ => {
                    if is_first {
                        lexer.syntax_error()
                    }
                    break 'integer_literal
                }
            }
            lexer.step()
            is_first = false
        }
        let is_big_integer_literal = (lexer.code_point == 'n') and not has_dot_or_exponent
        if is_big_integer_literal or is_invalid_legacy_octal_literal {
            let mutable text = lexer.raw_identifier()
            if is_big_integer_literal and lexer.is_legacy_octal_literal {
                lexer.syntax_error()
            }
            if underscore_count > 0 {
                let mutable bytes = ([byte])::with_capacity(text.string.length() - underscore_count)
                {
                    let mutable i = 0
                    while i < text.string.length() {
                        let c = text.string[i]
                        if c != '_' {
                            bytes = bytes.appending(c)
                        }
                        i += 1
                    }
                }
                text = MaybeSubstring { string: (bytes as string) }
            }
            if is_big_integer_literal {
                lexer.identifier = text
            } else if is_invalid_legacy_octal_literal {
                let (value, _) = strconv::parse_float(text.string, 64)
                lexer.number = value
            }
        }
    } else {
        let mutable is_invalid_legacy_octal_literal_1 = (first == '0') and ((lexer.code_point == '8') or (lexer.code_point == '9'))
        loop {
            if (lexer.code_point < '0') or (lexer.code_point > '9') {
                if lexer.code_point != '_' {
                    break
                }
                if (last_underscore_end > 0) and (lexer.end == (last_underscore_end + 1)) {
                    lexer.syntax_error()
                }
                if is_invalid_legacy_octal_literal_1 {
                    lexer.syntax_error()
                }
                last_underscore_end = lexer.end
                underscore_count += 1
            }
            lexer.step()
        }
        if (first != '.') and (lexer.code_point == '.') {
            if (last_underscore_end > 0) and (lexer.end == (last_underscore_end + 1)) {
                lexer.end -= 1
                lexer.syntax_error()
            }
            has_dot_or_exponent = true
            lexer.step()
            if lexer.code_point == '_' {
                lexer.syntax_error()
            }
            is_missing_digit_after_dot = true
            loop {
                if (lexer.code_point >= '0') and (lexer.code_point <= '9') {
                    is_missing_digit_after_dot = false
                } else {
                    if lexer.code_point != '_' {
                        break
                    }
                    if (last_underscore_end > 0) and (lexer.end == (last_underscore_end + 1)) {
                        lexer.syntax_error()
                    }
                    last_underscore_end = lexer.end
                    underscore_count += 1
                }
                lexer.step()
            }
        }
        if (lexer.code_point == 'e') or (lexer.code_point == 'E') {
            if (last_underscore_end > 0) and (lexer.end == (last_underscore_end + 1)) {
                lexer.end -= 1
                lexer.syntax_error()
            }
            has_dot_or_exponent = true
            lexer.step()
            if (lexer.code_point == '+') or (lexer.code_point == '-') {
                lexer.step()
            }
            if (lexer.code_point < '0') or (lexer.code_point > '9') {
                lexer.syntax_error()
            }
            loop {
                if (lexer.code_point < '0') or (lexer.code_point > '9') {
                    if lexer.code_point != '_' {
                        break
                    }
                    if (last_underscore_end > 0) and (lexer.end == (last_underscore_end + 1)) {
                        lexer.syntax_error()
                    }
                    last_underscore_end = lexer.end
                    underscore_count += 1
                }
                lexer.step()
            }
        }
        let mutable text_1 = lexer.raw_identifier()
        if underscore_count > 0 {
            let mutable bytes_1 = ([byte])::with_capacity(text_1.string.length() - underscore_count)
            {
                let mutable i_1 = 0
                while i_1 < text_1.string.length() {
                    let c_1 = text_1.string[i_1]
                    if c_1 != '_' {
                        bytes_1 = bytes_1.appending(c_1)
                    }
                    i_1 += 1
                }
            }
            text_1 = MaybeSubstring { string: (bytes_1 as string) }
        }
        if (lexer.code_point == 'n') and not has_dot_or_exponent {
            if (text_1.string.length() > 1) and (first == '0') {
                lexer.syntax_error()
            }
            lexer.identifier = text_1
        } else if not has_dot_or_exponent and ((lexer.end - lexer.start) < 10) {
            let mutable number: uint32 = 0
            for c_2 in text_1.string {
                number = (number * 10) + ((c_2 - '0') as uint32)
            }
            lexer.number = (number as float)
        } else {
            let (value_1, _) = strconv::parse_float(text_1.string, 64)
            lexer.number = value_1
        }
    }
    if (last_underscore_end > 0) and (lexer.end == (last_underscore_end + 1)) {
        lexer.end -= 1
        lexer.syntax_error()
    }
    if (lexer.code_point == 'n') and not has_dot_or_exponent {
        lexer.token = T_BIG_INTEGER_LITERAL
        lexer.step()
    }
    if js_ast::is_identifier_start(lexer.code_point) {
        lexer.syntax_error()
    }
    if (lexer.json == JSON) and ((first == '.') or (base != 0) or (underscore_count > 0) or is_missing_digit_after_dot) {
        lexer.unexpected()
    }
}

export function (lexer: &Lexer).scan_reg_exp() {
    let validate_and_step = function() {
        if lexer.code_point == '\\' {
            lexer.step()
        }
        when lexer.code_point is {
            -1 | '\r' | '\n' | 0x2028 | 0x2029 => {
                lexer.add_range_error(logger::Range { loc: logger::Loc { start: (lexer.end as int32) } }, "Unterminated regular expression")
                panic(LexerPanic {})
            }
            _ => {
                lexer.step()
            }
        }
    }
    loop {
        when lexer.code_point is {
            '/' => {
                lexer.step()
                let mutable bits = (0 as uint32)
                while js_ast::is_identifier_continue(lexer.code_point) {
                    when lexer.code_point is {
                        'd' | 'g' | 'i' | 'm' | 's' | 'u' | 'v' | 'y' => {
                            let bit = (1 as uint32) << ((lexer.code_point - 'a') as uint32)
                            if (bit & bits) != 0 {
                                let mutable r1 = logger::Range { loc: logger::Loc { start: (lexer.start as int32) }, len: 1 }
                                let r2 = logger::Range { loc: logger::Loc { start: (lexer.end as int32) }, len: 1 }
                                while (r1.loc.start < r2.loc.start) and (lexer.source.contents[r1.loc.start] != (lexer.code_point as byte)) {
                                    r1.loc.start += 1
                                }
                                lexer.log.add_error_with_notes(&lexer.tracker, r2, fmt::sprintf("Duplicate flag \"%c\" in regular expression", lexer.code_point), ([logger::MsgData]) { lexer.tracker.msg_data(r1, fmt::sprintf("The first \"%c\" was here:", lexer.code_point)) })
                            } else {
                                bits |= bit
                            }
                            lexer.step()
                        }
                        _ => {
                            lexer.syntax_error()
                        }
                    }
                }
                return
            }
            '[' => {
                lexer.step()
                while lexer.code_point != ']' {
                    validate_and_step()
                }
                lexer.step()
            }
            _ => {
                validate_and_step()
            }
        }
    }
}

function decode_jsx_entities(mutable decoded: [uint16], text: string) -> [uint16] {
    let mutable i = 0
    while i < text.length() {
        let (mutable c, width) = utf8::decode_rune_in_string(text[i..])
        i += width
        if c == '&' {
            let length = strings::index_byte(text[i..], ';')
            if length > 0 {
                let entity = text[i..<i + length]
                if entity[0] == '#' {
                    let mutable number = entity[1..]
                    let mutable base = 10
                    if (number.length() > 1) and (number[0] == 'x') {
                        number = number[1..]
                        base = 16
                    }
                    {
                        let (value, err) = strconv::parse_int(number, base, 32)
                        if err == nil {
                            c = (value as character)
                            i += length + 1
                        }
                    }
                } else {
                    {
                        let (value_1, ok) = jsx_entity[entity]
                        if ok {
                            c = value_1
                            i += length + 1
                        }
                    }
                }
            }
        }
        if c <= 0xFFFF {
            decoded = decoded.appending((c as uint16))
        } else {
            c -= 0x10000
            decoded = decoded.appending_all([((0xD800 + ((c >> 10) & 0x3FF)) as uint16), ((0xDC00 + (c & 0x3FF)) as uint16)])
        }
    }
    return decoded
}

function fix_whitespace_and_decode_jsx_entities(text: string) -> [uint16] {
    let mutable after_last_non_whitespace = -1
    let mutable decoded = ([uint16])::with_length(0)
    let mutable i = 0
    let mutable first_non_whitespace = 0
    while i < text.length() {
        let (c, width) = utf8::decode_rune_in_string(text[i..])
        when c is {
            '\r' | '\n' | '\u2028' | '\u2029' => {
                if (first_non_whitespace != -1) and (after_last_non_whitespace != -1) {
                    if decoded.length() > 0 {
                        decoded = decoded.appending(' ')
                    }
                    decoded = decode_jsx_entities(decoded, text[first_non_whitespace..<after_last_non_whitespace])
                }
                first_non_whitespace = -1
            }
            '\t' | ' ' => {
            }
            _ => {
                if not js_ast::is_whitespace(c) {
                    after_last_non_whitespace = i + width
                    if first_non_whitespace == -1 {
                        first_non_whitespace = i
                    }
                }
            }
        }
        i += width
    }
    if first_non_whitespace != -1 {
        if decoded.length() > 0 {
            decoded = decoded.appending(' ')
        }
        decoded = decode_jsx_entities(decoded, text[first_non_whitespace..])
    }
    return decoded
}

// If this fails, this returns "nil, false, end" where "end" is the value to
// store to "lexer.end" before calling "lexer.SyntaxError()" if relevant
function (mutable lexer: &Lexer).try_to_decode_escape_sequences(start: integer, text: string, report_errors: boolean) -> ([uint16], boolean, integer) {
    let mutable decoded = ([uint16])::with_length(0)
    let mutable i = 0
    while i < text.length() {
        let (mutable c, width) = utf8::decode_rune_in_string(text[i..])
        i += width
        when c is {
            '\r' => {
                if (i < text.length()) and (text[i] == '\n') {
                    i += 1
                }
                decoded = decoded.appending('\n')
                continue
            }
            '\\' => {
                let (c2, width2) = utf8::decode_rune_in_string(text[i..])
                i += width2
                when c2 is {
                    'b' => {
                        decoded = decoded.appending('\b')
                        continue
                    }
                    'f' => {
                        decoded = decoded.appending('\f')
                        continue
                    }
                    'n' => {
                        decoded = decoded.appending('\n')
                        continue
                    }
                    'r' => {
                        decoded = decoded.appending('\r')
                        continue
                    }
                    't' => {
                        decoded = decoded.appending('\t')
                        continue
                    }
                    'v' => {
                        if lexer.json == JSON {
                            return (nil, false, (start + i) - width2)
                        }
                        decoded = decoded.appending('\v')
                        continue
                    }
                    '0' | '1' | '2' | '3' | '4' | '5' | '6' | '7' => {
                        let octal_start = i - 2
                        if lexer.json == JSON {
                            return (nil, false, (start + i) - width2)
                        }
                        let mutable is_bad = false
                        let mutable value = c2 - '0'
                        let (mutable c3, mutable width3) = utf8::decode_rune_in_string(text[i..])
                        when c3 is {
                            '0' | '1' | '2' | '3' | '4' | '5' | '6' | '7' => {
                                value = ((value * 8) + c3) - '0'
                                i += width3
                                let (c4, width4) = utf8::decode_rune_in_string(text[i..])
                                when c4 is {
                                    '0' | '1' | '2' | '3' | '4' | '5' | '6' | '7' => {
                                        let temp = ((value * 8) + c4) - '0'
                                        if temp < 256 {
                                            value = temp
                                            i += width4
                                        }
                                    }
                                    '8' | '9' => {
                                        is_bad = true
                                    }
                                }
                            }
                            '8' | '9' => {
                                is_bad = true
                            }
                        }
                        c = value
                        if is_bad or (text[octal_start..<i] != "\\0") {
                            lexer.legacy_octal_loc = logger::Loc { start: ((start + octal_start) as int32) }
                        }
                    }
                    '8' | '9' => {
                        c = c2
                        lexer.legacy_octal_loc = logger::Loc { start: (((start + i) - 2) as int32) }
                    }
                    'x' => {
                        if lexer.json == JSON {
                            return (nil, false, (start + i) - width2)
                        }
                        let mutable value_1 = '\000'
                        {
                            let mutable j = 0
                            while j < 2 {
                                let (mutable c3_1, mutable width3_1) = utf8::decode_rune_in_string(text[i..])
                                i += width3_1
                                when c3_1 is {
                                    '0' | '1' | '2' | '3' | '4' | '5' | '6' | '7' | '8' | '9' => {
                                        value_1 = (value_1 * 16) | (c3_1 - '0')
                                    }
                                    'a' | 'b' | 'c' | 'd' | 'e' | 'f' => {
                                        value_1 = (value_1 * 16) | ((c3_1 + 10) - 'a')
                                    }
                                    'A' | 'B' | 'C' | 'D' | 'E' | 'F' => {
                                        value_1 = (value_1 * 16) | ((c3_1 + 10) - 'A')
                                    }
                                    _ => {
                                        return (nil, false, (start + i) - width3_1)
                                    }
                                }
                                j += 1
                            }
                        }
                        c = value_1
                    }
                    'u' => {
                        let mutable value_2 = '\000'
                        let (mutable c3_2, mutable width3_2) = utf8::decode_rune_in_string(text[i..])
                        i += width3_2
                        if c3_2 == '{' {
                            if lexer.json == JSON {
                                return (nil, false, (start + i) - width2)
                            }
                            let hex_start = i - width - width2 - width3_2
                            let mutable is_first = true
                            let mutable is_out_of_range = false
                            label 'variable_length:
                            loop {
                                (c3_2, width3_2) = utf8::decode_rune_in_string(text[i..])
                                i += width3_2
                                when c3_2 is {
                                    '0' | '1' | '2' | '3' | '4' | '5' | '6' | '7' | '8' | '9' => {
                                        value_2 = (value_2 * 16) | (c3_2 - '0')
                                    }
                                    'a' | 'b' | 'c' | 'd' | 'e' | 'f' => {
                                        value_2 = (value_2 * 16) | ((c3_2 + 10) - 'a')
                                    }
                                    'A' | 'B' | 'C' | 'D' | 'E' | 'F' => {
                                        value_2 = (value_2 * 16) | ((c3_2 + 10) - 'A')
                                    }
                                    '}' => {
                                        if is_first {
                                            return (nil, false, (start + i) - width3_2)
                                        }
                                        break 'variable_length
                                    }
                                    _ => {
                                        return (nil, false, (start + i) - width3_2)
                                    }
                                }
                                if value_2 > utf8::MAX_RUNE {
                                    is_out_of_range = true
                                }
                                is_first = false
                            }
                            if is_out_of_range and report_errors {
                                lexer.add_range_error(logger::Range { loc: logger::Loc { start: ((start + hex_start) as int32) }, len: ((i - hex_start) as int32) }, "Unicode escape sequence is out of range")
                                panic(LexerPanic {})
                            }
                        } else {
                            {
                                let mutable j_1 = 0
                                while j_1 < 4 {
                                    when c3_2 is {
                                        '0' | '1' | '2' | '3' | '4' | '5' | '6' | '7' | '8' | '9' => {
                                            value_2 = (value_2 * 16) | (c3_2 - '0')
                                        }
                                        'a' | 'b' | 'c' | 'd' | 'e' | 'f' => {
                                            value_2 = (value_2 * 16) | ((c3_2 + 10) - 'a')
                                        }
                                        'A' | 'B' | 'C' | 'D' | 'E' | 'F' => {
                                            value_2 = (value_2 * 16) | ((c3_2 + 10) - 'A')
                                        }
                                        _ => {
                                            return (nil, false, (start + i) - width3_2)
                                        }
                                    }
                                    if j_1 < 3 {
                                        (c3_2, width3_2) = utf8::decode_rune_in_string(text[i..])
                                        i += width3_2
                                    }
                                    j_1 += 1
                                }
                            }
                        }
                        c = value_2
                    }
                    '\r' => {
                        if lexer.json == JSON {
                            return (nil, false, (start + i) - width2)
                        }
                        if (i < text.length()) and (text[i] == '\n') {
                            i += 1
                        }
                        continue
                    }
                    '\n' | '\u2028' | '\u2029' => {
                        if lexer.json == JSON {
                            return (nil, false, (start + i) - width2)
                        }
                        continue
                    }
                    _ => {
                        if lexer.json == JSON {
                            when c2 is {
                                '"' | '\\' | '/' => {
                                }
                                _ => {
                                    return (nil, false, (start + i) - width2)
                                }
                            }
                        }
                        c = c2
                    }
                }
            }
        }
        if c <= 0xFFFF {
            decoded = decoded.appending((c as uint16))
        } else {
            c -= 0x10000
            decoded = decoded.appending_all([((0xD800 + ((c >> 10) & 0x3FF)) as uint16), ((0xDC00 + (c & 0x3FF)) as uint16)])
        }
    }
    return (decoded, true, 0)
}

export function (mutable lexer: &Lexer).rescan_close_brace_as_template_token() {
    if lexer.token != T_CLOSE_BRACE {
        lexer.expected(T_CLOSE_BRACE)
    }
    lexer.rescan_close_brace_as_template_token_field = true
    lexer.code_point = '`'
    lexer.current = lexer.end
    lexer.end -= 1
    lexer.next()
    lexer.rescan_close_brace_as_template_token_field = false
}

function (mutable lexer: &Lexer).step() {
    let (mutable code_point, width) = utf8::decode_rune_in_string(lexer.source.contents[lexer.current..])
    if width == 0 {
        code_point = -1
    }
    if code_point == '\n' {
        lexer.approximate_newline_count += 1
    }
    lexer.code_point = code_point
    lexer.end = lexer.current
    lexer.current += width
}

function (mutable lexer: &Lexer).add_range_error(r: logger::Range, text: string) {
    if r.loc == lexer.prev_error_loc {
        return
    }
    lexer.prev_error_loc = r.loc
    if not lexer.is_log_disabled {
        lexer.log.add_error(&lexer.tracker, r, text)
    }
}

function (mutable lexer: &Lexer).add_range_error_with_suggestion(r: logger::Range, text: string, suggestion: string) {
    if r.loc == lexer.prev_error_loc {
        return
    }
    lexer.prev_error_loc = r.loc
    if not lexer.is_log_disabled {
        let mutable data = lexer.tracker.msg_data(r, text)
        data.location.suggestion = suggestion
        lexer.log.add_msg(logger::Msg { kind: logger::ERROR, data: data })
    }
}

export function (mutable lexer: &Lexer).add_range_error_with_notes(r: logger::Range, text: string, notes: [logger::MsgData]) {
    if r.loc == lexer.prev_error_loc {
        return
    }
    lexer.prev_error_loc = r.loc
    if not lexer.is_log_disabled {
        lexer.log.add_error_with_notes(&lexer.tracker, r, text, notes)
    }
}

function has_prefix_with_word_boundary(text: string, prefix: string) -> boolean {
    let t = text.length()
    let p = prefix.length()
    if (t >= p) and (text[0..<p] == prefix) {
        if t == p {
            return true
        }
        let (c, _) = utf8::decode_rune_in_string(text[p..])
        if not js_ast::is_identifier_continue(c) {
            return true
        }
    }
    return false
}

type PragmaArg = uint8

const PRAGMA_NO_SPACE_FIRST: PragmaArg = 0
const PRAGMA_SKIP_SPACE_FIRST: PragmaArg = 1

function scan_for_pragma_arg(kind: PragmaArg, mutable start: integer, pragma: string, mutable text: string) -> (logger::Span, boolean) {
    text = text[pragma.length()..]
    start += pragma.length()
    if text == "" {
        return (logger::Span {}, false)
    }
    let (mutable c, mutable width) = utf8::decode_rune_in_string(text)
    if kind == PRAGMA_SKIP_SPACE_FIRST {
        if not js_ast::is_whitespace(c) {
            return (logger::Span {}, false)
        }
        while js_ast::is_whitespace(c) {
            text = text[width..]
            start += width
            if text == "" {
                return (logger::Span {}, false)
            }
            (c, width) = utf8::decode_rune_in_string(text)
        }
    }
    let mutable i = 0
    while not js_ast::is_whitespace(c) {
        i += width
        if i >= text.length() {
            break
        }
        (c, width) = utf8::decode_rune_in_string(text[i..])
        if js_ast::is_whitespace(c) {
            break
        }
    }
    return (logger::Span { text: text[..<i], range: logger::Range { loc: logger::Loc { start: (start as int32) }, len: (i as int32) } }, true)
}

function is_upper_ascii(c: byte) -> boolean {
    return (c >= 'A') and (c <= 'Z')
}

function is_letter_ascii(c: byte) -> boolean {
    return ((c >= 'a') and (c <= 'z')) or ((c >= 'A') and (c <= 'Z'))
}

function (mutable lexer: &Lexer).scan_comment_text() {
    let text = lexer.source.contents[lexer.start..<lexer.end]
    let mutable has_legal_annotation = (text.length() > 2) and (text[2] == '!')
    let is_multi_line_comment = text[1] == '*'
    let mutable omit_from_general_comment_preservation = false
    lexer.all_comments = lexer.all_comments.appending(lexer.range())
    let mutable end_of_comment_text = text.length()
    if is_multi_line_comment {
        end_of_comment_text -= 2
    }
    {
        let (mutable i, n) = (0, text.length())
        while i < n {
            when text[i] is {
                '#' => {
                    let rest = text[i + 1..<end_of_comment_text]
                    if has_prefix_with_word_boundary(rest, "__PURE__") {
                        omit_from_general_comment_preservation = true
                        lexer.has_pure_comment_before = true
                    } else if (i == 2) and strings::has_prefix(rest, " sourceMappingURL=") {
                        {
                            let (arg, ok) = scan_for_pragma_arg(PRAGMA_NO_SPACE_FIRST, lexer.start + i + 1, " sourceMappingURL=", rest)
                            if ok {
                                omit_from_general_comment_preservation = true
                                lexer.source_mapping_url = arg
                            }
                        }
                    }
                }
                '@' => {
                    let rest_1 = text[i + 1..<end_of_comment_text]
                    if has_prefix_with_word_boundary(rest_1, "__PURE__") {
                        omit_from_general_comment_preservation = true
                        lexer.has_pure_comment_before = true
                    } else if has_prefix_with_word_boundary(rest_1, "preserve") or has_prefix_with_word_boundary(rest_1, "license") {
                        has_legal_annotation = true
                    } else if has_prefix_with_word_boundary(rest_1, "jsx") {
                        {
                            let (arg_1, ok_1) = scan_for_pragma_arg(PRAGMA_SKIP_SPACE_FIRST, lexer.start + i + 1, "jsx", rest_1)
                            if ok_1 {
                                lexer.jsx_factory_pragma_comment = arg_1
                            }
                        }
                    } else if has_prefix_with_word_boundary(rest_1, "jsxFrag") {
                        {
                            let (arg_2, ok_2) = scan_for_pragma_arg(PRAGMA_SKIP_SPACE_FIRST, lexer.start + i + 1, "jsxFrag", rest_1)
                            if ok_2 {
                                lexer.jsx_fragment_pragma_comment = arg_2
                            }
                        }
                    } else if has_prefix_with_word_boundary(rest_1, "jsxRuntime") {
                        {
                            let (arg_3, ok_3) = scan_for_pragma_arg(PRAGMA_SKIP_SPACE_FIRST, lexer.start + i + 1, "jsxRuntime", rest_1)
                            if ok_3 {
                                lexer.jsx_runtime_pragma_comment = arg_3
                            }
                        }
                    } else if has_prefix_with_word_boundary(rest_1, "jsxImportSource") {
                        {
                            let (arg_4, ok_4) = scan_for_pragma_arg(PRAGMA_SKIP_SPACE_FIRST, lexer.start + i + 1, "jsxImportSource", rest_1)
                            if ok_4 {
                                lexer.jsx_import_source_pragma_comment = arg_4
                            }
                        }
                    } else if (i == 2) and strings::has_prefix(rest_1, " sourceMappingURL=") {
                        {
                            let (arg_5, ok_5) = scan_for_pragma_arg(PRAGMA_NO_SPACE_FIRST, lexer.start + i + 1, " sourceMappingURL=", rest_1)
                            if ok_5 {
                                omit_from_general_comment_preservation = true
                                lexer.source_mapping_url = arg_5
                            }
                        }
                    }
                }
            }
            i += 1
        }
    }
    if has_legal_annotation {
        lexer.legal_comments_before_token = lexer.legal_comments_before_token.appending(lexer.range())
    }
    if not omit_from_general_comment_preservation {
        lexer.comments_before_token = lexer.comments_before_token.appending(lexer.range())
    }
}
