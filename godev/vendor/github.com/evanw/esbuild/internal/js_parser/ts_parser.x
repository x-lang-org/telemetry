// This file contains code for parsing TypeScript syntax. The parser just skips
// over type expressions as if they are whitespace and doesn't bother generating
// an AST because nothing uses type information.

module js_parser

import fmt
import strings
import "github.com/evanw/esbuild/internal/compat"
import "github.com/evanw/esbuild/internal/helpers"
import "github.com/evanw/esbuild/internal/js_ast"
import "github.com/evanw/esbuild/internal/js_lexer"
import "github.com/evanw/esbuild/internal/logger"

function (p: &Parser).skip_type_script_binding() {
    when p.lexer.token is {
        js_lexer::T_IDENTIFIER | js_lexer::T_THIS => {
            p.lexer.next()
        }
        js_lexer::T_OPEN_BRACKET => {
            p.lexer.next()
            while p.lexer.token == js_lexer::T_COMMA {
                p.lexer.next()
            }
            while p.lexer.token != js_lexer::T_CLOSE_BRACKET {
                if p.lexer.token == js_lexer::T_DOT_DOT_DOT {
                    p.lexer.next()
                }
                p.skip_type_script_binding()
                if p.lexer.token != js_lexer::T_COMMA {
                    break
                }
                p.lexer.next()
            }
            p.lexer.expect(js_lexer::T_CLOSE_BRACKET)
        }
        js_lexer::T_OPEN_BRACE => {
            p.lexer.next()
            while p.lexer.token != js_lexer::T_CLOSE_BRACE {
                let mutable found_identifier = false
                when p.lexer.token is {
                    js_lexer::T_DOT_DOT_DOT => {
                        p.lexer.next()
                        if p.lexer.token != js_lexer::T_IDENTIFIER {
                            p.lexer.unexpected()
                        }
                        found_identifier = true
                        p.lexer.next()
                    }
                    js_lexer::T_IDENTIFIER => {
                        found_identifier = true
                        p.lexer.next()
                    }
                    js_lexer::T_STRING_LITERAL | js_lexer::T_NUMERIC_LITERAL => {
                        p.lexer.next()
                    }
                    _ => {
                        if p.lexer.is_identifier_or_keyword() {
                            p.lexer.next()
                        } else {
                            p.lexer.unexpected()
                        }
                    }
                }
                if (p.lexer.token == js_lexer::T_COLON) or not found_identifier {
                    p.lexer.expect(js_lexer::T_COLON)
                    p.skip_type_script_binding()
                }
                if p.lexer.token != js_lexer::T_COMMA {
                    break
                }
                p.lexer.next()
            }
            p.lexer.expect(js_lexer::T_CLOSE_BRACE)
        }
        _ => {
            p.lexer.unexpected()
        }
    }
}

function (p: &Parser).skip_type_script_fn_args() {
    p.lexer.expect(js_lexer::T_OPEN_PAREN)
    while p.lexer.token != js_lexer::T_CLOSE_PAREN {
        if p.lexer.token == js_lexer::T_DOT_DOT_DOT {
            p.lexer.next()
        }
        p.skip_type_script_binding()
        if p.lexer.token == js_lexer::T_QUESTION {
            p.lexer.next()
        }
        if p.lexer.token == js_lexer::T_COLON {
            p.lexer.next()
            p.skip_type_script_type(js_ast::L_LOWEST)
        }
        if p.lexer.token != js_lexer::T_COMMA {
            break
        }
        p.lexer.next()
    }
    p.lexer.expect(js_lexer::T_CLOSE_PAREN)
}

// This is a spot where the TypeScript grammar is highly ambiguous. Here are
// some cases that are valid:
//
//	let x = (y: any): (() => {}) => { };
//	let x = (y: any): () => {} => { };
//	let x = (y: any): (y) => {} => { };
//	let x = (y: any): (y[]) => {};
//	let x = (y: any): (a | b) => {};
//
// Here are some cases that aren't valid:
//
//	let x = (y: any): (y) => {};
//	let x = (y: any): (y) => {return 0};
//	let x = (y: any): asserts y is (y) => {};
function (p: &Parser).skip_type_script_paren_or_fn_type() {
    if p.try_skip_type_script_arrow_args_with_backtracking() {
        p.skip_type_script_return_type()
    } else {
        p.lexer.expect(js_lexer::T_OPEN_PAREN)
        p.skip_type_script_type(js_ast::L_LOWEST)
        p.lexer.expect(js_lexer::T_CLOSE_PAREN)
    }
}

function (p: &Parser).skip_type_script_return_type() {
    p.skip_type_script_type_with_flags(js_ast::L_LOWEST, IS_RETURN_TYPE_FLAG)
}

function (p: &Parser).skip_type_script_type(level: js_ast::L) {
    p.skip_type_script_type_with_flags(level, 0)
}

type SkipTypeFlags = uint8

const IS_RETURN_TYPE_FLAG: SkipTypeFlags = 1 << 0
const IS_INDEX_SIGNATURE_FLAG: SkipTypeFlags = 1 << 1
const ALLOW_TUPLE_LABELS_FLAG: SkipTypeFlags = 1 << 2
const DISALLOW_CONDITIONAL_TYPES_FLAG: SkipTypeFlags = 1 << 3

function (flags: SkipTypeFlags).has(flag: SkipTypeFlags) -> boolean {
    return (flags & flag) != 0
}

type TsTypeIdentifierKind = uint8

const TS_TYPE_IDENTIFIER_NORMAL: TsTypeIdentifierKind = 0
const TS_TYPE_IDENTIFIER_UNIQUE: TsTypeIdentifierKind = 1
const TS_TYPE_IDENTIFIER_ABSTRACT: TsTypeIdentifierKind = 2
const TS_TYPE_IDENTIFIER_ASSERTS: TsTypeIdentifierKind = 3
const TS_TYPE_IDENTIFIER_PREFIX: TsTypeIdentifierKind = 4
const TS_TYPE_IDENTIFIER_PRIMITIVE: TsTypeIdentifierKind = 5
const TS_TYPE_IDENTIFIER_INFER: TsTypeIdentifierKind = 6

// Use a map to improve lookup speed
let ts_type_identifier_map = ({string: TsTypeIdentifierKind}) { "unique": TS_TYPE_IDENTIFIER_UNIQUE, "abstract": TS_TYPE_IDENTIFIER_ABSTRACT, "asserts": TS_TYPE_IDENTIFIER_ASSERTS, "keyof": TS_TYPE_IDENTIFIER_PREFIX, "readonly": TS_TYPE_IDENTIFIER_PREFIX, "any": TS_TYPE_IDENTIFIER_PRIMITIVE, "never": TS_TYPE_IDENTIFIER_PRIMITIVE, "unknown": TS_TYPE_IDENTIFIER_PRIMITIVE, "undefined": TS_TYPE_IDENTIFIER_PRIMITIVE, "object": TS_TYPE_IDENTIFIER_PRIMITIVE, "number": TS_TYPE_IDENTIFIER_PRIMITIVE, "string": TS_TYPE_IDENTIFIER_PRIMITIVE, "boolean": TS_TYPE_IDENTIFIER_PRIMITIVE, "bigint": TS_TYPE_IDENTIFIER_PRIMITIVE, "symbol": TS_TYPE_IDENTIFIER_PRIMITIVE, "infer": TS_TYPE_IDENTIFIER_INFER }

function (p: &Parser).skip_type_script_type_with_flags(level: js_ast::L, flags: SkipTypeFlags) {
    label 'loop_:
    loop {
        when p.lexer.token is {
            js_lexer::T_NUMERIC_LITERAL | js_lexer::T_BIG_INTEGER_LITERAL | js_lexer::T_STRING_LITERAL | js_lexer::T_NO_SUBSTITUTION_TEMPLATE_LITERAL | js_lexer::T_TRUE | js_lexer::T_FALSE | js_lexer::T_NULL | js_lexer::T_VOID => {
                p.lexer.next()
            }
            js_lexer::T_CONST => {
                let r = p.lexer.range()
                p.lexer.next()
                if flags.has(ALLOW_TUPLE_LABELS_FLAG) and (p.lexer.token == js_lexer::T_COLON) {
                    p.log.add_error(&p.tracker, r, "Unexpected \"const\"")
                }
            }
            js_lexer::T_THIS => {
                p.lexer.next()
                if p.lexer.is_contextual_keyword("is") and not p.lexer.has_newline_before {
                    p.lexer.next()
                    p.skip_type_script_type(js_ast::L_LOWEST)
                    return
                }
            }
            js_lexer::T_MINUS => {
                p.lexer.next()
                if p.lexer.token == js_lexer::T_BIG_INTEGER_LITERAL {
                    p.lexer.next()
                } else {
                    p.lexer.expect(js_lexer::T_NUMERIC_LITERAL)
                }
            }
            js_lexer::T_AMPERSAND => {
            }
            js_lexer::T_BAR => {
                p.lexer.next()
                continue
            }
            js_lexer::T_IMPORT => {
                p.lexer.next()
                if flags.has(ALLOW_TUPLE_LABELS_FLAG) and (p.lexer.token == js_lexer::T_COLON) {
                    return
                }
                p.lexer.expect(js_lexer::T_OPEN_PAREN)
                p.lexer.expect(js_lexer::T_STRING_LITERAL)
                if p.lexer.token == js_lexer::T_COMMA {
                    p.lexer.next()
                    p.skip_type_script_object_type()
                    if p.lexer.token == js_lexer::T_COMMA {
                        p.lexer.next()
                    }
                }
                p.lexer.expect(js_lexer::T_CLOSE_PAREN)
            }
            js_lexer::T_NEW => {
                p.lexer.next()
                if flags.has(ALLOW_TUPLE_LABELS_FLAG) and (p.lexer.token == js_lexer::T_COLON) {
                    return
                }
                p.skip_type_script_type_parameters(ALLOW_CONST_MODIFIER)
                p.skip_type_script_paren_or_fn_type()
            }
            js_lexer::T_LESS_THAN => {
                p.skip_type_script_type_parameters(ALLOW_CONST_MODIFIER)
                p.skip_type_script_paren_or_fn_type()
            }
            js_lexer::T_OPEN_PAREN => {
                p.skip_type_script_paren_or_fn_type()
            }
            js_lexer::T_IDENTIFIER => {
                let kind = ts_type_identifier_map[p.lexer.identifier.string]
                let mutable check_type_parameters = true
                when kind is {
                    TS_TYPE_IDENTIFIER_PREFIX => {
                        p.lexer.next()
                        if ((p.lexer.token != js_lexer::T_COLON) and (p.lexer.token != js_lexer::T_IN)) or (not flags.has(IS_INDEX_SIGNATURE_FLAG) and not flags.has(ALLOW_TUPLE_LABELS_FLAG)) {
                            p.skip_type_script_type(js_ast::L_PREFIX)
                        }
                        break 'loop_
                    }
                    TS_TYPE_IDENTIFIER_INFER => {
                        p.lexer.next()
                        if ((p.lexer.token != js_lexer::T_COLON) and (p.lexer.token != js_lexer::T_IN)) or (not flags.has(IS_INDEX_SIGNATURE_FLAG) and not flags.has(ALLOW_TUPLE_LABELS_FLAG)) {
                            p.lexer.expect(js_lexer::T_IDENTIFIER)
                            if p.lexer.token == js_lexer::T_EXTENDS {
                                p.try_skip_type_script_constraint_of_infer_type_with_backtracking(flags)
                            }
                        }
                        break 'loop_
                    }
                    TS_TYPE_IDENTIFIER_UNIQUE => {
                        p.lexer.next()
                        if p.lexer.is_contextual_keyword("symbol") {
                            p.lexer.next()
                            break 'loop_
                        }
                    }
                    TS_TYPE_IDENTIFIER_ABSTRACT => {
                        p.lexer.next()
                        if p.lexer.token == js_lexer::T_NEW {
                            continue
                        }
                    }
                    TS_TYPE_IDENTIFIER_ASSERTS => {
                        p.lexer.next()
                        if flags.has(IS_RETURN_TYPE_FLAG) and not p.lexer.has_newline_before and ((p.lexer.token == js_lexer::T_IDENTIFIER) or (p.lexer.token == js_lexer::T_THIS)) {
                            p.lexer.next()
                        }
                    }
                    TS_TYPE_IDENTIFIER_PRIMITIVE => {
                        p.lexer.next()
                        check_type_parameters = false
                    }
                    _ => {
                        p.lexer.next()
                    }
                }
                if p.lexer.is_contextual_keyword("is") and not p.lexer.has_newline_before {
                    p.lexer.next()
                    p.skip_type_script_type(js_ast::L_LOWEST)
                    return
                }
                if check_type_parameters and not p.lexer.has_newline_before {
                    p.skip_type_script_type_arguments(SkipTypeScriptTypeArgumentsOpts {})
                }
            }
            js_lexer::T_TYPEOF => {
                p.lexer.next()
                if flags.has(ALLOW_TUPLE_LABELS_FLAG) and (p.lexer.token == js_lexer::T_COLON) {
                    return
                }
                if p.lexer.token == js_lexer::T_IMPORT {
                    continue
                } else {
                    if not p.lexer.is_identifier_or_keyword() {
                        p.lexer.expected(js_lexer::T_IDENTIFIER)
                    }
                    p.lexer.next()
                    while p.lexer.token == js_lexer::T_DOT {
                        p.lexer.next()
                        if not p.lexer.is_identifier_or_keyword() and (p.lexer.token != js_lexer::T_PRIVATE_IDENTIFIER) {
                            p.lexer.expected(js_lexer::T_IDENTIFIER)
                        }
                        p.lexer.next()
                    }
                    if not p.lexer.has_newline_before {
                        p.skip_type_script_type_arguments(SkipTypeScriptTypeArgumentsOpts {})
                    }
                }
            }
            js_lexer::T_OPEN_BRACKET => {
                p.lexer.next()
                while p.lexer.token != js_lexer::T_CLOSE_BRACKET {
                    if p.lexer.token == js_lexer::T_DOT_DOT_DOT {
                        p.lexer.next()
                    }
                    p.skip_type_script_type_with_flags(js_ast::L_LOWEST, ALLOW_TUPLE_LABELS_FLAG)
                    if p.lexer.token == js_lexer::T_QUESTION {
                        p.lexer.next()
                    }
                    if p.lexer.token == js_lexer::T_COLON {
                        p.lexer.next()
                        p.skip_type_script_type(js_ast::L_LOWEST)
                    }
                    if p.lexer.token != js_lexer::T_COMMA {
                        break
                    }
                    p.lexer.next()
                }
                p.lexer.expect(js_lexer::T_CLOSE_BRACKET)
            }
            js_lexer::T_OPEN_BRACE => {
                p.skip_type_script_object_type()
            }
            js_lexer::T_TEMPLATE_HEAD => {
                loop {
                    p.lexer.next()
                    p.skip_type_script_type(js_ast::L_LOWEST)
                    p.lexer.rescan_close_brace_as_template_token()
                    if p.lexer.token == js_lexer::T_TEMPLATE_TAIL {
                        p.lexer.next()
                        break
                    }
                }
            }
            _ => {
                if flags.has(ALLOW_TUPLE_LABELS_FLAG) and p.lexer.is_identifier_or_keyword() {
                    if p.lexer.token != js_lexer::T_FUNCTION {
                        p.log.add_error(&p.tracker, p.lexer.range(), fmt::sprintf("Unexpected %q", p.lexer.raw()))
                    }
                    p.lexer.next()
                    if p.lexer.token != js_lexer::T_COLON {
                        p.lexer.expect(js_lexer::T_COLON)
                    }
                    return
                }
                p.lexer.unexpected()
            }
        }
        break
    }
    loop {
        when p.lexer.token is {
            js_lexer::T_BAR => {
                if level >= js_ast::L_BITWISE_OR {
                    return
                }
                p.lexer.next()
                p.skip_type_script_type(js_ast::L_BITWISE_OR)
            }
            js_lexer::T_AMPERSAND => {
                if level >= js_ast::L_BITWISE_AND {
                    return
                }
                p.lexer.next()
                p.skip_type_script_type(js_ast::L_BITWISE_AND)
            }
            js_lexer::T_EXCLAMATION => {
                if p.lexer.has_newline_before {
                    return
                }
                p.lexer.next()
            }
            js_lexer::T_DOT => {
                p.lexer.next()
                if not p.lexer.is_identifier_or_keyword() {
                    p.lexer.expect(js_lexer::T_IDENTIFIER)
                }
                p.lexer.next()
                if not p.lexer.has_newline_before {
                    p.skip_type_script_type_arguments(SkipTypeScriptTypeArgumentsOpts {})
                }
            }
            js_lexer::T_OPEN_BRACKET => {
                if p.lexer.has_newline_before {
                    return
                }
                p.lexer.next()
                if p.lexer.token != js_lexer::T_CLOSE_BRACKET {
                    p.skip_type_script_type(js_ast::L_LOWEST)
                }
                p.lexer.expect(js_lexer::T_CLOSE_BRACKET)
            }
            js_lexer::T_EXTENDS => {
                if p.lexer.has_newline_before or flags.has(DISALLOW_CONDITIONAL_TYPES_FLAG) {
                    return
                }
                p.lexer.next()
                p.skip_type_script_type_with_flags(js_ast::L_LOWEST, DISALLOW_CONDITIONAL_TYPES_FLAG)
                p.lexer.expect(js_lexer::T_QUESTION)
                p.skip_type_script_type(js_ast::L_LOWEST)
                p.lexer.expect(js_lexer::T_COLON)
                p.skip_type_script_type(js_ast::L_LOWEST)
            }
            _ => {
                return
            }
        }
    }
}

function (p: &Parser).skip_type_script_object_type() {
    p.lexer.expect(js_lexer::T_OPEN_BRACE)
    while p.lexer.token != js_lexer::T_CLOSE_BRACE {
        if (p.lexer.token == js_lexer::T_PLUS) or (p.lexer.token == js_lexer::T_MINUS) {
            p.lexer.next()
        }
        let mutable found_key = false
        while p.lexer.is_identifier_or_keyword() or (p.lexer.token == js_lexer::T_STRING_LITERAL) or (p.lexer.token == js_lexer::T_NUMERIC_LITERAL) {
            p.lexer.next()
            found_key = true
        }
        if p.lexer.token == js_lexer::T_OPEN_BRACKET {
            p.lexer.next()
            p.skip_type_script_type_with_flags(js_ast::L_LOWEST, IS_INDEX_SIGNATURE_FLAG)
            if p.lexer.token == js_lexer::T_COLON {
                p.lexer.next()
                p.skip_type_script_type(js_ast::L_LOWEST)
            } else if p.lexer.token == js_lexer::T_IN {
                p.lexer.next()
                p.skip_type_script_type(js_ast::L_LOWEST)
                if p.lexer.is_contextual_keyword("as") {
                    p.lexer.next()
                    p.skip_type_script_type(js_ast::L_LOWEST)
                }
            }
            p.lexer.expect(js_lexer::T_CLOSE_BRACKET)
            if (p.lexer.token == js_lexer::T_PLUS) or (p.lexer.token == js_lexer::T_MINUS) {
                p.lexer.next()
            }
            found_key = true
        }
        if found_key and ((p.lexer.token == js_lexer::T_QUESTION) or (p.lexer.token == js_lexer::T_EXCLAMATION)) {
            p.lexer.next()
        }
        p.skip_type_script_type_parameters(ALLOW_CONST_MODIFIER)
        when p.lexer.token is {
            js_lexer::T_COLON => {
                if not found_key {
                    p.lexer.expect(js_lexer::T_IDENTIFIER)
                }
                p.lexer.next()
                p.skip_type_script_type(js_ast::L_LOWEST)
            }
            js_lexer::T_OPEN_PAREN => {
                p.skip_type_script_fn_args()
                if p.lexer.token == js_lexer::T_COLON {
                    p.lexer.next()
                    p.skip_type_script_return_type()
                }
            }
            _ => {
                if not found_key {
                    p.lexer.unexpected()
                }
            }
        }
        when p.lexer.token is {
            js_lexer::T_CLOSE_BRACE => {
            }
            js_lexer::T_COMMA | js_lexer::T_SEMICOLON => {
                p.lexer.next()
            }
            _ => {
                if not p.lexer.has_newline_before {
                    p.lexer.unexpected()
                }
            }
        }
    }
    p.lexer.expect(js_lexer::T_CLOSE_BRACE)
}

type TypeParameterFlags = uint8

// TypeScript 4.7
const ALLOW_IN_OUT_VARIANCE_ANNOTATIONS: TypeParameterFlags = 1 << 0
// TypeScript 5.0
const ALLOW_CONST_MODIFIER: TypeParameterFlags = 1 << 1

type SkipTypeScriptTypeParametersResult = uint8

const DID_NOT_SKIP_ANYTHING: SkipTypeScriptTypeParametersResult = 0
const COULD_BE_TYPE_CAST: SkipTypeScriptTypeParametersResult = 1
const DEFINITELY_TYPE_PARAMETERS: SkipTypeScriptTypeParametersResult = 2

// This is the type parameter declarations that go with other symbol
// declarations (class, function, type, etc.)
function (p: &Parser).skip_type_script_type_parameters(flags: TypeParameterFlags) -> SkipTypeScriptTypeParametersResult {
    if p.lexer.token != js_lexer::T_LESS_THAN {
        return DID_NOT_SKIP_ANYTHING
    }
    p.lexer.next()
    let mutable result = COULD_BE_TYPE_CAST
    loop {
        let mutable has_in = false
        let mutable has_out = false
        let mutable expect_identifier = true
        let mutable invalid_modifier_range = logger::Range {}
        loop {
            if p.lexer.token == js_lexer::T_CONST {
                if (invalid_modifier_range.len == 0) and ((flags & ALLOW_CONST_MODIFIER) == 0) {
                    invalid_modifier_range = p.lexer.range()
                }
                result = DEFINITELY_TYPE_PARAMETERS
                p.lexer.next()
                expect_identifier = true
                continue
            }
            if p.lexer.token == js_lexer::T_IN {
                if (invalid_modifier_range.len == 0) and (((flags & ALLOW_IN_OUT_VARIANCE_ANNOTATIONS) == 0) or has_in or has_out) {
                    invalid_modifier_range = p.lexer.range()
                }
                p.lexer.next()
                has_in = true
                expect_identifier = true
                continue
            }
            if p.lexer.is_contextual_keyword("out") {
                let r = p.lexer.range()
                if (invalid_modifier_range.len == 0) and ((flags & ALLOW_IN_OUT_VARIANCE_ANNOTATIONS) == 0) {
                    invalid_modifier_range = r
                }
                p.lexer.next()
                if (invalid_modifier_range.len == 0) and has_out and ((p.lexer.token == js_lexer::T_IN) or (p.lexer.token == js_lexer::T_IDENTIFIER)) {
                    invalid_modifier_range = r
                }
                has_out = true
                expect_identifier = false
                continue
            }
            break
        }
        if invalid_modifier_range.len > 0 {
            p.log.add_error(&p.tracker, invalid_modifier_range, fmt::sprintf("The modifier %q is not valid here:", p.source.text_for_range(invalid_modifier_range)))
        }
        if expect_identifier or (p.lexer.token == js_lexer::T_IDENTIFIER) {
            p.lexer.expect(js_lexer::T_IDENTIFIER)
        }
        if p.lexer.token == js_lexer::T_EXTENDS {
            result = DEFINITELY_TYPE_PARAMETERS
            p.lexer.next()
            p.skip_type_script_type(js_ast::L_LOWEST)
        }
        if p.lexer.token == js_lexer::T_EQUALS {
            result = DEFINITELY_TYPE_PARAMETERS
            p.lexer.next()
            p.skip_type_script_type(js_ast::L_LOWEST)
        }
        if p.lexer.token != js_lexer::T_COMMA {
            break
        }
        p.lexer.next()
        if p.lexer.token == js_lexer::T_GREATER_THAN {
            result = DEFINITELY_TYPE_PARAMETERS
            break
        }
    }
    p.lexer.expect_greater_than(false)
    return result
}

struct SkipTypeScriptTypeArgumentsOpts {
    is_inside_jsx_element: boolean,
    is_parse_type_arguments_in_expression: boolean,
}

function (p: &Parser).skip_type_script_type_arguments(opts: SkipTypeScriptTypeArgumentsOpts) -> boolean {
    when p.lexer.token is {
        js_lexer::T_LESS_THAN | js_lexer::T_LESS_THAN_EQUALS | js_lexer::T_LESS_THAN_LESS_THAN | js_lexer::T_LESS_THAN_LESS_THAN_EQUALS => {
        }
        _ => {
            return false
        }
    }
    p.lexer.expect_less_than(false)
    loop {
        p.skip_type_script_type(js_ast::L_LOWEST)
        if p.lexer.token != js_lexer::T_COMMA {
            break
        }
        p.lexer.next()
    }
    if not opts.is_parse_type_arguments_in_expression {
        p.lexer.expect_greater_than(opts.is_inside_jsx_element)
    } else {
        if opts.is_inside_jsx_element {
            p.lexer.expect_inside_jsx_element(js_lexer::T_GREATER_THAN)
        } else {
            p.lexer.expect(js_lexer::T_GREATER_THAN)
        }
    }
    return true
}

function (mutable p: &Parser).try_skip_type_arguments_in_expression_with_backtracking() -> boolean {
    let old_lexer = p.lexer
    p.lexer.is_log_disabled = true
    defer function() {
        let r = recover()
        {
            let (_, is_lexer_panic) = try_as<js_lexer::LexerPanic>(r)
            if is_lexer_panic {
                p.lexer = old_lexer
            } else if r != nil {
                panic(r)
            }
        }
    }()
    if p.skip_type_script_type_arguments(SkipTypeScriptTypeArgumentsOpts { is_parse_type_arguments_in_expression: true }) {
        if not p.ts_can_follow_type_arguments_in_expression() {
            p.lexer.unexpected()
        }
    }
    p.lexer.is_log_disabled = old_lexer.is_log_disabled
    return true
}

function (mutable p: &Parser).try_skip_type_script_type_parameters_then_open_paren_with_backtracking() -> SkipTypeScriptTypeParametersResult {
    let old_lexer = p.lexer
    p.lexer.is_log_disabled = true
    defer function() {
        let r = recover()
        {
            let (_, is_lexer_panic) = try_as<js_lexer::LexerPanic>(r)
            if is_lexer_panic {
                p.lexer = old_lexer
            } else if r != nil {
                panic(r)
            }
        }
    }()
    let result = p.skip_type_script_type_parameters(ALLOW_CONST_MODIFIER)
    if p.lexer.token != js_lexer::T_OPEN_PAREN {
        p.lexer.unexpected()
    }
    p.lexer.is_log_disabled = old_lexer.is_log_disabled
    return result
}

function (mutable p: &Parser).try_skip_type_script_arrow_return_type_with_backtracking() -> boolean {
    let old_lexer = p.lexer
    p.lexer.is_log_disabled = true
    defer function() {
        let r = recover()
        {
            let (_, is_lexer_panic) = try_as<js_lexer::LexerPanic>(r)
            if is_lexer_panic {
                p.lexer = old_lexer
            } else if r != nil {
                panic(r)
            }
        }
    }()
    p.lexer.expect(js_lexer::T_COLON)
    p.skip_type_script_return_type()
    if p.lexer.token != js_lexer::T_EQUALS_GREATER_THAN {
        p.lexer.unexpected()
    }
    p.lexer.is_log_disabled = old_lexer.is_log_disabled
    return true
}

function (mutable p: &Parser).try_skip_type_script_arrow_args_with_backtracking() -> boolean {
    let old_lexer = p.lexer
    p.lexer.is_log_disabled = true
    defer function() {
        let r = recover()
        {
            let (_, is_lexer_panic) = try_as<js_lexer::LexerPanic>(r)
            if is_lexer_panic {
                p.lexer = old_lexer
            } else if r != nil {
                panic(r)
            }
        }
    }()
    p.skip_type_script_fn_args()
    p.lexer.expect(js_lexer::T_EQUALS_GREATER_THAN)
    p.lexer.is_log_disabled = old_lexer.is_log_disabled
    return true
}

function (mutable p: &Parser).try_skip_type_script_constraint_of_infer_type_with_backtracking(flags: SkipTypeFlags) -> boolean {
    let old_lexer = p.lexer
    p.lexer.is_log_disabled = true
    defer function() {
        let r = recover()
        {
            let (_, is_lexer_panic) = try_as<js_lexer::LexerPanic>(r)
            if is_lexer_panic {
                p.lexer = old_lexer
            } else if r != nil {
                panic(r)
            }
        }
    }()
    p.lexer.expect(js_lexer::T_EXTENDS)
    p.skip_type_script_type_with_flags(js_ast::L_PREFIX, DISALLOW_CONDITIONAL_TYPES_FLAG)
    if not flags.has(DISALLOW_CONDITIONAL_TYPES_FLAG) and (p.lexer.token == js_lexer::T_QUESTION) {
        p.lexer.unexpected()
    }
    p.lexer.is_log_disabled = old_lexer.is_log_disabled
    return true
}

// Returns true if the current less-than token is considered to be an arrow
// function under TypeScript's rules for files containing JSX syntax
function (mutable p: &Parser).is_ts_arrow_fn_jsx() -> boolean {
    let mutable is_ts_arrow_fn: boolean = false
    _ = is_ts_arrow_fn
    let old_lexer = p.lexer
    p.lexer.next()
    if p.lexer.token == js_lexer::T_CONST {
        p.lexer.next()
    }
    if p.lexer.token == js_lexer::T_IDENTIFIER {
        p.lexer.next()
        if (p.lexer.token == js_lexer::T_COMMA) or (p.lexer.token == js_lexer::T_EQUALS) {
            is_ts_arrow_fn = true
        } else if p.lexer.token == js_lexer::T_EXTENDS {
            p.lexer.next()
            is_ts_arrow_fn = (p.lexer.token != js_lexer::T_EQUALS) and (p.lexer.token != js_lexer::T_GREATER_THAN) and (p.lexer.token != js_lexer::T_SLASH)
        }
    }
    p.lexer = old_lexer
    return is_ts_arrow_fn
}

// This function is taken from the official TypeScript compiler source code:
// https://github.com/microsoft/TypeScript/blob/master/src/compiler/parser.ts
//
// This function is pretty inefficient as written, and could be collapsed into
// a single switch statement. But that would make it harder to keep this in
// sync with the TypeScript compiler's source code, so we keep doing it the
// slow way.
function (p: &Parser).ts_can_follow_type_arguments_in_expression() -> boolean {
    when p.lexer.token is {
        js_lexer::T_OPEN_PAREN | js_lexer::T_NO_SUBSTITUTION_TEMPLATE_LITERAL | js_lexer::T_TEMPLATE_HEAD => {
            return true
        }
        js_lexer::T_LESS_THAN | js_lexer::T_GREATER_THAN | js_lexer::T_PLUS | js_lexer::T_MINUS | js_lexer::T_GREATER_THAN_EQUALS | js_lexer::T_GREATER_THAN_GREATER_THAN | js_lexer::T_GREATER_THAN_GREATER_THAN_EQUALS | js_lexer::T_GREATER_THAN_GREATER_THAN_GREATER_THAN | js_lexer::T_GREATER_THAN_GREATER_THAN_GREATER_THAN_EQUALS => {
            return false
        }
    }
    return p.lexer.has_newline_before or p.ts_is_binary_operator() or not p.ts_is_start_of_expression()
}

// This function is taken from the official TypeScript compiler source code:
// https://github.com/microsoft/TypeScript/blob/master/src/compiler/parser.ts
function (p: &Parser).ts_is_binary_operator() -> boolean {
    when p.lexer.token is {
        js_lexer::T_IN => {
            return p.allow_in
        }
        js_lexer::T_QUESTION_QUESTION | js_lexer::T_BAR_BAR | js_lexer::T_AMPERSAND_AMPERSAND | js_lexer::T_BAR | js_lexer::T_CARET | js_lexer::T_AMPERSAND | js_lexer::T_EQUALS_EQUALS | js_lexer::T_EXCLAMATION_EQUALS | js_lexer::T_EQUALS_EQUALS_EQUALS | js_lexer::T_EXCLAMATION_EQUALS_EQUALS | js_lexer::T_LESS_THAN | js_lexer::T_GREATER_THAN | js_lexer::T_LESS_THAN_EQUALS | js_lexer::T_GREATER_THAN_EQUALS | js_lexer::T_INSTANCEOF | js_lexer::T_LESS_THAN_LESS_THAN | js_lexer::T_GREATER_THAN_GREATER_THAN | js_lexer::T_GREATER_THAN_GREATER_THAN_GREATER_THAN | js_lexer::T_PLUS | js_lexer::T_MINUS | js_lexer::T_ASTERISK | js_lexer::T_SLASH | js_lexer::T_PERCENT | js_lexer::T_ASTERISK_ASTERISK => {
            return true
        }
        js_lexer::T_IDENTIFIER => {
            if p.lexer.is_contextual_keyword("as") or p.lexer.is_contextual_keyword("satisfies") {
                return true
            }
        }
    }
    return false
}

// This function is taken from the official TypeScript compiler source code:
// https://github.com/microsoft/TypeScript/blob/master/src/compiler/parser.ts
function (p: &Parser).ts_is_start_of_expression() -> boolean {
    if p.ts_is_start_of_left_hand_side_expression() {
        return true
    }
    when p.lexer.token is {
        js_lexer::T_PLUS | js_lexer::T_MINUS | js_lexer::T_TILDE | js_lexer::T_EXCLAMATION | js_lexer::T_DELETE | js_lexer::T_TYPEOF | js_lexer::T_VOID | js_lexer::T_PLUS_PLUS | js_lexer::T_MINUS_MINUS | js_lexer::T_LESS_THAN | js_lexer::T_PRIVATE_IDENTIFIER | js_lexer::T_AT => {
            return true
        }
        _ => {
            if (p.lexer.token == js_lexer::T_IDENTIFIER) and ((p.lexer.identifier.string == "await") or (p.lexer.identifier.string == "yield")) {
                return true
            }
            if p.ts_is_binary_operator() {
                return true
            }
            return p.ts_is_identifier()
        }
    }
}

// This function is taken from the official TypeScript compiler source code:
// https://github.com/microsoft/TypeScript/blob/master/src/compiler/parser.ts
function (p: &Parser).ts_is_start_of_left_hand_side_expression() -> boolean {
    when p.lexer.token is {
        js_lexer::T_THIS | js_lexer::T_SUPER | js_lexer::T_NULL | js_lexer::T_TRUE | js_lexer::T_FALSE | js_lexer::T_NUMERIC_LITERAL | js_lexer::T_BIG_INTEGER_LITERAL | js_lexer::T_STRING_LITERAL | js_lexer::T_NO_SUBSTITUTION_TEMPLATE_LITERAL | js_lexer::T_TEMPLATE_HEAD | js_lexer::T_OPEN_PAREN | js_lexer::T_OPEN_BRACKET | js_lexer::T_OPEN_BRACE | js_lexer::T_FUNCTION | js_lexer::T_CLASS | js_lexer::T_NEW | js_lexer::T_SLASH | js_lexer::T_SLASH_EQUALS | js_lexer::T_IDENTIFIER => {
            return true
        }
        js_lexer::T_IMPORT => {
            return p.ts_look_ahead_next_token_is_open_paren_or_less_than_or_dot()
        }
        _ => {
            return p.ts_is_identifier()
        }
    }
}

// This function is taken from the official TypeScript compiler source code:
// https://github.com/microsoft/TypeScript/blob/master/src/compiler/parser.ts
function (mutable p: &Parser).ts_look_ahead_next_token_is_open_paren_or_less_than_or_dot() -> boolean {
    let mutable result: boolean = false
    _ = result
    let old_lexer = p.lexer
    p.lexer.next()
    result = (p.lexer.token == js_lexer::T_OPEN_PAREN) or (p.lexer.token == js_lexer::T_LESS_THAN) or (p.lexer.token == js_lexer::T_DOT)
    p.lexer = old_lexer
    return result
}

// This function is taken from the official TypeScript compiler source code:
// https://github.com/microsoft/TypeScript/blob/master/src/compiler/parser.ts
function (p: &Parser).ts_is_identifier() -> boolean {
    if p.lexer.token == js_lexer::T_IDENTIFIER {
        if (p.fn_or_arrow_data_parse.yield != ALLOW_IDENT) and (p.lexer.identifier.string == "yield") {
            return false
        }
        if (p.fn_or_arrow_data_parse.await != ALLOW_IDENT) and (p.lexer.identifier.string == "await") {
            return false
        }
        return true
    }
    return false
}

function (mutable p: &Parser).skip_type_script_interface_stmt(opts: ParseStmtOpts) {
    let name = p.lexer.identifier.string
    p.lexer.expect(js_lexer::T_IDENTIFIER)
    if opts.is_module_scope {
        p.local_type_names[name] = true
    }
    p.skip_type_script_type_parameters(ALLOW_IN_OUT_VARIANCE_ANNOTATIONS)
    if p.lexer.token == js_lexer::T_EXTENDS {
        p.lexer.next()
        loop {
            p.skip_type_script_type(js_ast::L_LOWEST)
            if p.lexer.token != js_lexer::T_COMMA {
                break
            }
            p.lexer.next()
        }
    }
    if p.lexer.is_contextual_keyword("implements") {
        p.lexer.next()
        loop {
            p.skip_type_script_type(js_ast::L_LOWEST)
            if p.lexer.token != js_lexer::T_COMMA {
                break
            }
            p.lexer.next()
        }
    }
    p.skip_type_script_object_type()
}

function (mutable p: &Parser).skip_type_script_type_stmt(opts: ParseStmtOpts) {
    if opts.is_export {
        when p.lexer.token is {
            js_lexer::T_OPEN_BRACE => {
                p.parse_export_clause()
                if p.lexer.is_contextual_keyword("from") {
                    p.lexer.next()
                    p.parse_path()
                }
                p.lexer.expect_or_insert_semicolon()
                return
            }
            js_lexer::T_ASTERISK => {
                p.lexer.next()
                if p.lexer.is_contextual_keyword("as") {
                    p.lexer.next()
                    p.parse_clause_alias("export")
                    p.lexer.next()
                }
                p.lexer.expect_contextual_keyword("from")
                p.parse_path()
                p.lexer.expect_or_insert_semicolon()
                return
            }
        }
    }
    let name = p.lexer.identifier.string
    p.lexer.expect(js_lexer::T_IDENTIFIER)
    if opts.is_module_scope {
        p.local_type_names[name] = true
    }
    p.skip_type_script_type_parameters(ALLOW_IN_OUT_VARIANCE_ANNOTATIONS)
    p.lexer.expect(js_lexer::T_EQUALS)
    p.skip_type_script_type(js_ast::L_LOWEST)
    p.lexer.expect_or_insert_semicolon()
}

function (mutable p: &Parser).parse_type_script_enum_stmt(loc: logger::Loc, opts: ParseStmtOpts) -> js_ast::Stmt {
    p.lexer.expect(js_lexer::T_ENUM)
    let name_loc = p.lexer.loc()
    let mutable name_text = p.lexer.identifier.string
    p.lexer.expect(js_lexer::T_IDENTIFIER)
    let mutable name = js_ast::LocRef { loc: name_loc, ref: js_ast::invalid_ref }
    let mutable exported_members = p.get_or_create_exported_namespace_members(name_text, opts.is_export)
    let mutable ts_namespace = &js_ast::TSNamespaceScope { exported_members: exported_members, arg_ref: js_ast::invalid_ref, is_enum_scope: true }
    let enum_member_data = &js_ast::TSNamespaceMemberNamespace { exported_members: exported_members }
    let scope_index = p.scopes_in_order.length()
    if not opts.is_type_script_declare {
        name.ref = p.declare_symbol(js_ast::SYMBOL_TS_ENUM, name_loc, name_text)
        p.push_scope_for_parse_pass(js_ast::SCOPE_ENTRY, loc)
        p.current_scope.ts_namespace = ts_namespace
        p.ref_to_ts_namespace_member_data[name.ref] = enum_member_data
    }
    p.lexer.expect(js_lexer::T_OPEN_BRACE)
    let mutable values = ([js_ast::EnumValue])::with_length(0)
    let old_fn_or_arrow_data = p.fn_or_arrow_data_parse
    p.fn_or_arrow_data_parse = FnOrArrowDataParse { is_this_disallowed: true, needs_async_loc: logger::Loc { start: -1 } }
    while p.lexer.token != js_lexer::T_CLOSE_BRACE {
        let name_range = p.lexer.range()
        let mutable value = js_ast::EnumValue { loc: name_range.loc, ref: js_ast::invalid_ref }
        let mutable name_text_1: string = ""
        if p.lexer.token == js_lexer::T_STRING_LITERAL {
            value.name = p.lexer.string_literal()
            name_text_1 = helpers::utf16_to_string(value.name)
        } else if p.lexer.is_identifier_or_keyword() {
            name_text_1 = p.lexer.identifier.string
            value.name = helpers::string_to_utf16(name_text_1)
        } else {
            p.lexer.expect(js_lexer::T_IDENTIFIER)
        }
        p.lexer.next()
        if not opts.is_type_script_declare and js_ast::is_identifier_utf16(value.name) {
            value.ref = p.declare_symbol(js_ast::SYMBOL_OTHER, value.loc, helpers::utf16_to_string(value.name))
        }
        if p.lexer.token == js_lexer::T_EQUALS {
            p.lexer.next()
            value.value_or_nil = p.parse_expr(js_ast::L_COMMA)
        }
        values = values.appending(value)
        exported_members[name_text_1] = js_ast::TSNamespaceMember { loc: value.loc, data: &js_ast::TSNamespaceMemberProperty {}, is_enum_value: true }
        if (p.lexer.token != js_lexer::T_COMMA) and (p.lexer.token != js_lexer::T_SEMICOLON) {
            if p.lexer.is_identifier_or_keyword() or (p.lexer.token == js_lexer::T_STRING_LITERAL) {
                let mutable error_loc: logger::Loc = logger::Loc {}
                let mutable error_text: string = ""
                if value.value_or_nil.data == nil {
                    error_loc = logger::Loc { start: name_range.end() }
                    error_text = fmt::sprintf("Expected \",\" after %q in enum", name_text_1)
                } else {
                    let mutable next_name: string = ""
                    if p.lexer.token == js_lexer::T_STRING_LITERAL {
                        next_name = helpers::utf16_to_string(p.lexer.string_literal())
                    } else {
                        next_name = p.lexer.identifier.string
                    }
                    error_loc = p.lexer.loc()
                    error_text = fmt::sprintf("Expected \",\" before %q in enum", next_name)
                }
                let mutable data = p.tracker.msg_data(logger::Range { loc: error_loc }, error_text)
                data.location.suggestion = ","
                p.log.add_msg(logger::Msg { kind: logger::ERROR, data: data })
                panic(js_lexer::LexerPanic {})
            }
            break
        }
        p.lexer.next()
    }
    p.fn_or_arrow_data_parse = old_fn_or_arrow_data
    if not opts.is_type_script_declare {
        {
            let (_, ok) = p.current_scope.members[name_text]
            if ok {
                ts_namespace.arg_ref = p.new_symbol(js_ast::SYMBOL_HOISTED, "_" + name_text)
                p.current_scope.generated = p.current_scope.generated.appending(ts_namespace.arg_ref)
            } else {
                ts_namespace.arg_ref = p.declare_symbol(js_ast::SYMBOL_HOISTED, name_loc, name_text)
            }
        }
        p.ref_to_ts_namespace_member_data[ts_namespace.arg_ref] = enum_member_data
        p.pop_scope()
    }
    p.lexer.expect(js_lexer::T_CLOSE_BRACE)
    if opts.is_type_script_declare {
        if opts.is_namespace_scope and opts.is_export {
            p.has_non_local_export_declare_inside_namespace = true
        }
        return js_ast::Stmt { loc: loc, data: &js_ast::STypeScript {} }
    }
    if p.scopes_in_order_for_enum == nil {
        p.scopes_in_order_for_enum = ({logger::Loc: [ScopeOrder]})::new()
    }
    p.scopes_in_order_for_enum[loc] = p.scopes_in_order[scope_index..]
    return js_ast::Stmt { loc: loc, data: &js_ast::SEnum { name: name, arg: ts_namespace.arg_ref, values: values, is_export: opts.is_export } }
}

// This assumes the caller has already parsed the "import" token
function (p: &Parser).parse_type_script_import_equals_stmt(loc: logger::Loc, opts: ParseStmtOpts, default_name_loc: logger::Loc, default_name: string) -> js_ast::Stmt {
    p.lexer.expect(js_lexer::T_EQUALS)
    let kind = p.select_local_kind(js_ast::LOCAL_CONST)
    let name = p.lexer.identifier
    let mutable value = js_ast::Expr { loc: p.lexer.loc(), data: &js_ast::EIdentifier { ref: p.store_name_in_ref(name) } }
    p.lexer.expect(js_lexer::T_IDENTIFIER)
    if (name.string == "require") and (p.lexer.token == js_lexer::T_OPEN_PAREN) {
        p.lexer.next()
        let path = js_ast::Expr { loc: p.lexer.loc(), data: &js_ast::EString { value: p.lexer.string_literal() } }
        p.lexer.expect(js_lexer::T_STRING_LITERAL)
        p.lexer.expect(js_lexer::T_CLOSE_PAREN)
        value.data = &js_ast::ECall { target: value, args: ([js_ast::Expr]) { path } }
    } else {
        while p.lexer.token == js_lexer::T_DOT {
            p.lexer.next()
            value.data = &js_ast::EDot { target: value, name: p.lexer.identifier.string, name_loc: p.lexer.loc(), can_be_removed_if_unused: true }
            p.lexer.expect(js_lexer::T_IDENTIFIER)
        }
    }
    p.lexer.expect_or_insert_semicolon()
    if opts.is_type_script_declare {
        return js_ast::Stmt { loc: loc, data: &js_ast::STypeScript {} }
    }
    let ref = p.declare_symbol(js_ast::SYMBOL_CONST, default_name_loc, default_name)
    let decls = ([js_ast::Decl]) { js_ast::Decl { binding: js_ast::Binding { loc: default_name_loc, data: &js_ast::BIdentifier { ref: ref } }, value_or_nil: value } }
    return js_ast::Stmt { loc: loc, data: &js_ast::SLocal { kind: kind, decls: decls, is_export: opts.is_export, was_ts_import_equals: true } }
}

// Generate a TypeScript namespace object for this namespace's scope. If this
// namespace is another block that is to be merged with an existing namespace,
// use that earlier namespace's object instead.
function (p: &Parser).get_or_create_exported_namespace_members(name: string, is_export: boolean) -> js_ast::TSNamespaceMembers {
    {
        let (existing_member, ok) = p.current_scope.members[name]
        if ok {
            {
                let (member_data, ok_1) = p.ref_to_ts_namespace_member_data[existing_member.ref]
                if ok_1 {
                    {
                        let (ns_member_data, ok_2) = try_as<&js_ast::TSNamespaceMemberNamespace>(member_data)
                        if ok_2 {
                            return ns_member_data.exported_members
                        }
                    }
                }
            }
        }
    }
    if is_export {
        {
            let parent_namespace = p.current_scope.ts_namespace
            if parent_namespace != nil {
                {
                    let (existing, ok_3) = parent_namespace.exported_members[name]
                    if ok_3 {
                        {
                            let (existing_1, ok_4) = try_as<&js_ast::TSNamespaceMemberNamespace>(existing.data)
                            if ok_4 {
                                return existing_1.exported_members
                            }
                        }
                    }
                }
            }
        }
    }
    return make(js_ast::TSNamespaceMembers)
}

function (mutable p: &Parser).parse_type_script_namespace_stmt(loc: logger::Loc, opts: ParseStmtOpts) -> js_ast::Stmt {
    let name_loc = p.lexer.loc()
    let name_text = p.lexer.identifier.string
    p.lexer.next()
    let mutable exported_members = p.get_or_create_exported_namespace_members(name_text, opts.is_export)
    let mutable ts_namespace = &js_ast::TSNamespaceScope { exported_members: exported_members, arg_ref: js_ast::invalid_ref }
    let ns_member_data = &js_ast::TSNamespaceMemberNamespace { exported_members: exported_members }
    let mutable name = js_ast::LocRef { loc: name_loc, ref: js_ast::invalid_ref }
    let scope_index = p.push_scope_for_parse_pass(js_ast::SCOPE_ENTRY, loc)
    p.current_scope.ts_namespace = ts_namespace
    let old_has_non_local_export_declare_inside_namespace = p.has_non_local_export_declare_inside_namespace
    let old_fn_or_arrow_data = p.fn_or_arrow_data_parse
    p.has_non_local_export_declare_inside_namespace = false
    p.fn_or_arrow_data_parse = FnOrArrowDataParse { is_this_disallowed: true, is_return_disallowed: true, needs_async_loc: logger::Loc { start: -1 } }
    let mutable stmts: [js_ast::Stmt] = nil
    if p.lexer.token == js_lexer::T_DOT {
        let dot_loc = p.lexer.loc()
        p.lexer.next()
        stmts = ([js_ast::Stmt]) { p.parse_type_script_namespace_stmt(dot_loc, ParseStmtOpts { is_export: true, is_namespace_scope: true, is_type_script_declare: opts.is_type_script_declare }) }
    } else if opts.is_type_script_declare and (p.lexer.token != js_lexer::T_OPEN_BRACE) {
        p.lexer.expect_or_insert_semicolon()
    } else {
        p.lexer.expect(js_lexer::T_OPEN_BRACE)
        stmts = p.parse_stmts_up_to(js_lexer::T_CLOSE_BRACE, ParseStmtOpts { is_namespace_scope: true, is_type_script_declare: opts.is_type_script_declare })
        p.lexer.next()
    }
    let has_non_local_export_declare_inside_namespace = p.has_non_local_export_declare_inside_namespace
    p.has_non_local_export_declare_inside_namespace = old_has_non_local_export_declare_inside_namespace
    p.fn_or_arrow_data_parse = old_fn_or_arrow_data
    for stmt in stmts {
        when stmt.data is {
            &js_ast::SFunction as s => {
                if s.is_export {
                    let mutable name_1 = p.symbols[s.fn.name.ref.inner_index].original_name
                    let member = js_ast::TSNamespaceMember { loc: s.fn.name.loc, data: &js_ast::TSNamespaceMemberProperty {} }
                    exported_members[name_1] = member
                    p.ref_to_ts_namespace_member_data[s.fn.name.ref] = member.data
                }
            }
            &js_ast::SClass as s => {
                if s.is_export {
                    let mutable name_2 = p.symbols[s.class.name.ref.inner_index].original_name
                    let member_1 = js_ast::TSNamespaceMember { loc: s.class.name.loc, data: &js_ast::TSNamespaceMemberProperty {} }
                    exported_members[name_2] = member_1
                    p.ref_to_ts_namespace_member_data[s.class.name.ref] = member_1.data
                }
            }
            &js_ast::SNamespace as s => {
                if s.is_export {
                    {
                        let (member_data, ok) = p.ref_to_ts_namespace_member_data[s.name.ref]
                        if ok {
                            {
                                let (ns_member_data_1, ok_1) = try_as<&js_ast::TSNamespaceMemberNamespace>(member_data)
                                if ok_1 {
                                    let member_2 = js_ast::TSNamespaceMember { loc: s.name.loc, data: &js_ast::TSNamespaceMemberNamespace { exported_members: ns_member_data_1.exported_members } }
                                    exported_members[p.symbols[s.name.ref.inner_index].original_name] = member_2
                                    p.ref_to_ts_namespace_member_data[s.name.ref] = member_2.data
                                }
                            }
                        }
                    }
                }
            }
            &js_ast::SEnum as s => {
                if s.is_export {
                    {
                        let (member_data_1, ok_2) = p.ref_to_ts_namespace_member_data[s.name.ref]
                        if ok_2 {
                            {
                                let (ns_member_data_2, ok_3) = try_as<&js_ast::TSNamespaceMemberNamespace>(member_data_1)
                                if ok_3 {
                                    let member_3 = js_ast::TSNamespaceMember { loc: s.name.loc, data: &js_ast::TSNamespaceMemberNamespace { exported_members: ns_member_data_2.exported_members } }
                                    exported_members[p.symbols[s.name.ref.inner_index].original_name] = member_3
                                    p.ref_to_ts_namespace_member_data[s.name.ref] = member_3.data
                                }
                            }
                        }
                    }
                }
            }
            &js_ast::SLocal as s => {
                if s.is_export {
                    p.export_decls_inside_namespace(exported_members, s.decls)
                }
            }
        }
    }
    let mutable import_equals_count = 0
    for stmt_1 in stmts {
        {
            let (local, ok_4) = try_as<&js_ast::SLocal>(stmt_1.data)
            if ok_4 and local.was_ts_import_equals and not local.is_export {
                import_equals_count += 1
            }
        }
    }
    if ((stmts.length() == import_equals_count) and not has_non_local_export_declare_inside_namespace) or opts.is_type_script_declare {
        p.pop_and_discard_scope(scope_index)
        if opts.is_module_scope {
            p.local_type_names[name_text] = true
        }
        return js_ast::Stmt { loc: loc, data: &js_ast::STypeScript {} }
    }
    if not opts.is_type_script_declare {
        {
            let (_, ok_5) = p.current_scope.members[name_text]
            if ok_5 {
                ts_namespace.arg_ref = p.new_symbol(js_ast::SYMBOL_HOISTED, "_" + name_text)
                p.current_scope.generated = p.current_scope.generated.appending(ts_namespace.arg_ref)
            } else {
                ts_namespace.arg_ref = p.declare_symbol(js_ast::SYMBOL_HOISTED, name_loc, name_text)
            }
        }
        p.ref_to_ts_namespace_member_data[ts_namespace.arg_ref] = ns_member_data
    }
    p.pop_scope()
    if not opts.is_type_script_declare {
        name.ref = p.declare_symbol(js_ast::SYMBOL_TS_NAMESPACE, name_loc, name_text)
        p.ref_to_ts_namespace_member_data[name.ref] = ns_member_data
    }
    return js_ast::Stmt { loc: loc, data: &js_ast::SNamespace { name: name, arg: ts_namespace.arg_ref, stmts: stmts, is_export: opts.is_export } }
}

function (p: &Parser).export_decls_inside_namespace(exported_members: js_ast::TSNamespaceMembers, decls: [js_ast::Decl]) {
    for decl in decls {
        p.export_binding_inside_namespace(exported_members, decl.binding)
    }
}

function (mutable p: &Parser).export_binding_inside_namespace(mutable exported_members: js_ast::TSNamespaceMembers, binding: js_ast::Binding) {
    when binding.data is {
        &js_ast::BMissing => {
        }
        &js_ast::BIdentifier as b => {
            let name = p.symbols[b.ref.inner_index].original_name
            let member = js_ast::TSNamespaceMember { loc: binding.loc, data: &js_ast::TSNamespaceMemberProperty {} }
            exported_members[name] = member
            p.ref_to_ts_namespace_member_data[b.ref] = member.data
        }
        &js_ast::BArray as b => {
            for item in b.items {
                p.export_binding_inside_namespace(exported_members, item.binding)
            }
        }
        &js_ast::BObject as b => {
            for property in b.properties {
                p.export_binding_inside_namespace(exported_members, property.value)
            }
        }
        _ => {
            panic("Internal error")
        }
    }
}

function (mutable p: &Parser).generate_closure_for_type_script_namespace_or_enum(mutable stmts: [js_ast::Stmt], stmt_loc: logger::Loc, is_export: boolean, name_loc: logger::Loc, mutable name_ref: js_ast::Ref, arg_ref: js_ast::Ref, mutable stmts_inside_closure: [js_ast::Stmt]) -> [js_ast::Stmt] {
    let mutable symbol = p.symbols[name_ref.inner_index]
    while symbol.link != js_ast::invalid_ref {
        name_ref = symbol.link
        symbol = p.symbols[name_ref.inner_index]
    }
    if ((symbol.kind == js_ast::SYMBOL_TS_NAMESPACE) or (symbol.kind == js_ast::SYMBOL_TS_ENUM)) and not p.emitted_namespace_vars[name_ref] {
        let decls = ([js_ast::Decl]) { js_ast::Decl { binding: js_ast::Binding { loc: name_loc, data: &js_ast::BIdentifier { ref: name_ref } } } }
        p.emitted_namespace_vars[name_ref] = true
        if p.current_scope == p.module_scope {
            stmts = stmts.appending(js_ast::Stmt { loc: stmt_loc, data: &js_ast::SLocal { kind: js_ast::LOCAL_VAR, decls: decls, is_export: is_export } })
        } else {
            stmts = stmts.appending(js_ast::Stmt { loc: stmt_loc, data: &js_ast::SLocal { kind: js_ast::LOCAL_LET, decls: decls } })
        }
    }
    let mutable arg_expr: js_ast::Expr = js_ast::Expr {}
    if p.options.minify_syntax and not p.options.unsupported_js_features.has(compat::LOGICAL_ASSIGNMENT) {
        if is_export and (p.enclosing_namespace_arg_ref != nil) {
            arg_expr = js_ast::assign(js_ast::Expr { loc: name_loc, data: &js_ast::EIdentifier { ref: name_ref } }, js_ast::Expr { loc: name_loc, data: &js_ast::EBinary { op: js_ast::BIN_OP_LOGICAL_OR_ASSIGN, left: js_ast::Expr { loc: name_loc, data: p.dot_or_mangled_prop_visit(js_ast::Expr { loc: name_loc, data: &js_ast::EIdentifier { ref: *p.enclosing_namespace_arg_ref } }, p.symbols[name_ref.inner_index].original_name, name_loc) }, right: js_ast::Expr { loc: name_loc, data: &js_ast::EObject {} } } })
            p.record_usage(*p.enclosing_namespace_arg_ref)
            p.record_usage(name_ref)
        } else {
            arg_expr = js_ast::Expr { loc: name_loc, data: &js_ast::EBinary { op: js_ast::BIN_OP_LOGICAL_OR_ASSIGN, left: js_ast::Expr { loc: name_loc, data: &js_ast::EIdentifier { ref: name_ref } }, right: js_ast::Expr { loc: name_loc, data: &js_ast::EObject {} } } }
            p.record_usage(name_ref)
        }
    } else {
        if is_export and (p.enclosing_namespace_arg_ref != nil) {
            let name = p.symbols[name_ref.inner_index].original_name
            arg_expr = js_ast::assign(js_ast::Expr { loc: name_loc, data: &js_ast::EIdentifier { ref: name_ref } }, js_ast::Expr { loc: name_loc, data: &js_ast::EBinary { op: js_ast::BIN_OP_LOGICAL_OR, left: js_ast::Expr { loc: name_loc, data: p.dot_or_mangled_prop_visit(js_ast::Expr { loc: name_loc, data: &js_ast::EIdentifier { ref: *p.enclosing_namespace_arg_ref } }, name, name_loc) }, right: js_ast::assign(js_ast::Expr { loc: name_loc, data: p.dot_or_mangled_prop_visit(js_ast::Expr { loc: name_loc, data: &js_ast::EIdentifier { ref: *p.enclosing_namespace_arg_ref } }, name, name_loc) }, js_ast::Expr { loc: name_loc, data: &js_ast::EObject {} }) } })
            p.record_usage(*p.enclosing_namespace_arg_ref)
            p.record_usage(*p.enclosing_namespace_arg_ref)
            p.record_usage(name_ref)
        } else {
            arg_expr = js_ast::Expr { loc: name_loc, data: &js_ast::EBinary { op: js_ast::BIN_OP_LOGICAL_OR, left: js_ast::Expr { loc: name_loc, data: &js_ast::EIdentifier { ref: name_ref } }, right: js_ast::assign(js_ast::Expr { loc: name_loc, data: &js_ast::EIdentifier { ref: name_ref } }, js_ast::Expr { loc: name_loc, data: &js_ast::EObject {} }) } }
            p.record_usage(name_ref)
            p.record_usage(name_ref)
        }
    }
    let mutable target_expr: js_ast::Expr = js_ast::Expr {}
    let args = ([js_ast::Arg]) { js_ast::Arg { binding: js_ast::Binding { loc: name_loc, data: &js_ast::BIdentifier { ref: arg_ref } } } }
    if p.options.unsupported_js_features.has(compat::ARROW) {
        target_expr = js_ast::Expr { loc: stmt_loc, data: &js_ast::EFunction { fn: js_ast::Fn { args: args, body: js_ast::FnBody { loc: stmt_loc, block: js_ast::SBlock { stmts: stmts_inside_closure } } } } }
    } else {
        if p.options.minify_syntax and (stmts_inside_closure.length() == 1) {
            {
                let (expr, ok) = try_as<&js_ast::SExpr>(stmts_inside_closure[0].data)
                if ok {
                    stmts_inside_closure[0].data = &js_ast::SReturn { value_or_nil: expr.value }
                }
            }
        }
        target_expr = js_ast::Expr { loc: stmt_loc, data: &js_ast::EArrow { args: args, body: js_ast::FnBody { loc: stmt_loc, block: js_ast::SBlock { stmts: stmts_inside_closure } }, prefer_expr: true } }
    }
    stmts = stmts.appending(js_ast::Stmt { loc: stmt_loc, data: &js_ast::SExpr { value: js_ast::Expr { loc: stmt_loc, data: &js_ast::ECall { target: target_expr, args: ([js_ast::Expr]) { arg_expr } } } } })
    return stmts
}

function (mutable p: &Parser).generate_closure_for_type_script_enum(mutable stmts: [js_ast::Stmt], stmt_loc: logger::Loc, is_export: boolean, name_loc: logger::Loc, mutable name_ref: js_ast::Ref, arg_ref: js_ast::Ref, exprs_inside_closure: [js_ast::Expr], all_values_are_pure: boolean) -> [js_ast::Stmt] {
    if p.current_scope != p.module_scope {
        let mutable stmts_inside_closure = ([js_ast::Stmt])::with_length(0)
        if exprs_inside_closure.length() > 0 {
            if p.options.minify_syntax {
                let mutable joined = js_ast::join_all_with_comma(exprs_inside_closure)
                stmts_inside_closure = stmts_inside_closure.appending(js_ast::Stmt { loc: joined.loc, data: &js_ast::SExpr { value: joined } })
            } else {
                for expr in exprs_inside_closure {
                    stmts_inside_closure = stmts_inside_closure.appending(js_ast::Stmt { loc: expr.loc, data: &js_ast::SExpr { value: expr } })
                }
            }
        }
        return p.generate_closure_for_type_script_namespace_or_enum(stmts, stmt_loc, is_export, name_loc, name_ref, arg_ref, stmts_inside_closure)
    }
    let mutable symbol = p.symbols[name_ref.inner_index]
    while symbol.link != js_ast::invalid_ref {
        name_ref = symbol.link
        symbol = p.symbols[name_ref.inner_index]
    }
    let mutable stmts_inside_closure_1 = ([js_ast::Stmt])::with_length(0)
    if exprs_inside_closure.length() > 0 {
        let arg_expr = js_ast::Expr { loc: name_loc, data: &js_ast::EIdentifier { ref: arg_ref } }
        if p.options.minify_syntax {
            let mutable joined_1 = js_ast::join_all_with_comma(exprs_inside_closure)
            joined_1 = js_ast::join_with_comma(joined_1, arg_expr)
            stmts_inside_closure_1 = stmts_inside_closure_1.appending(js_ast::Stmt { loc: joined_1.loc, data: &js_ast::SReturn { value_or_nil: joined_1 } })
        } else {
            for expr_1 in exprs_inside_closure {
                stmts_inside_closure_1 = stmts_inside_closure_1.appending(js_ast::Stmt { loc: expr_1.loc, data: &js_ast::SExpr { value: expr_1 } })
            }
            stmts_inside_closure_1 = stmts_inside_closure_1.appending(js_ast::Stmt { loc: arg_expr.loc, data: &js_ast::SReturn { value_or_nil: arg_expr } })
        }
    }
    let mutable target_expr: js_ast::Expr = js_ast::Expr {}
    let args = ([js_ast::Arg]) { js_ast::Arg { binding: js_ast::Binding { loc: name_loc, data: &js_ast::BIdentifier { ref: arg_ref } } } }
    if p.options.unsupported_js_features.has(compat::ARROW) {
        target_expr = js_ast::Expr { loc: stmt_loc, data: &js_ast::EFunction { fn: js_ast::Fn { args: args, body: js_ast::FnBody { loc: stmt_loc, block: js_ast::SBlock { stmts: stmts_inside_closure_1 } } } } }
    } else {
        target_expr = js_ast::Expr { loc: stmt_loc, data: &js_ast::EArrow { args: args, body: js_ast::FnBody { loc: stmt_loc, block: js_ast::SBlock { stmts: stmts_inside_closure_1 } }, prefer_expr: p.options.minify_syntax } }
    }
    let decls = ([js_ast::Decl]) { js_ast::Decl { binding: js_ast::Binding { loc: name_loc, data: &js_ast::BIdentifier { ref: name_ref } }, value_or_nil: js_ast::Expr { loc: stmt_loc, data: &js_ast::ECall { target: target_expr, args: ([js_ast::Expr]) { js_ast::Expr { loc: name_loc, data: &js_ast::EBinary { op: js_ast::BIN_OP_LOGICAL_OR, left: js_ast::Expr { loc: name_loc, data: &js_ast::EIdentifier { ref: name_ref } }, right: js_ast::Expr { loc: name_loc, data: &js_ast::EObject {} } } } }, can_be_unwrapped_if_unused: all_values_are_pure } } } }
    p.record_usage(name_ref)
    stmts = stmts.appending(js_ast::Stmt { loc: stmt_loc, data: &js_ast::SLocal { kind: js_ast::LOCAL_VAR, decls: decls, is_export: is_export and not p.emitted_namespace_vars[name_ref] } })
    p.emitted_namespace_vars[name_ref] = true
    return stmts
}

function (p: &Parser).wrap_inlined_enum(value: js_ast::Expr, comment: string) -> js_ast::Expr {
    if strings::contains(comment, "*/") {
        return value
    }
    return js_ast::Expr { loc: value.loc, data: &js_ast::EInlinedEnum { value: value, comment: comment } }
}
