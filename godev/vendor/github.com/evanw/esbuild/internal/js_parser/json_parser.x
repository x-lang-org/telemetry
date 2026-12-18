module js_parser

import fmt
import "github.com/evanw/esbuild/internal/helpers"
import "github.com/evanw/esbuild/internal/js_ast"
import "github.com/evanw/esbuild/internal/js_lexer"
import "github.com/evanw/esbuild/internal/logger"

struct JsonParser {
    log: logger::Log,
    source: logger::Source,
    tracker: logger::LineColumnTracker,
    lexer: js_lexer::Lexer,
    options: JSONOptions,
    suppress_warnings_about_weird_code: boolean,
}

function (p: &JsonParser).parse_maybe_trailing_comma(close_token: js_lexer::T) -> boolean {
    let comma_range = p.lexer.range()
    p.lexer.expect(js_lexer::T_COMMA)
    if p.lexer.token == close_token {
        if p.options.flavor == js_lexer::JSON {
            p.log.add_error(&p.tracker, comma_range, "JSON does not support trailing commas")
        }
        return false
    }
    return true
}

function (p: &JsonParser).parse_expr() -> js_ast::Expr {
    let loc = p.lexer.loc()
    when p.lexer.token is {
        js_lexer::T_FALSE => {
            p.lexer.next()
            return js_ast::Expr { loc: loc, data: &js_ast::EBoolean { value: false } }
        }
        js_lexer::T_TRUE => {
            p.lexer.next()
            return js_ast::Expr { loc: loc, data: &js_ast::EBoolean { value: true } }
        }
        js_lexer::T_NULL => {
            p.lexer.next()
            return js_ast::Expr { loc: loc, data: js_ast::e_null_shared }
        }
        js_lexer::T_STRING_LITERAL => {
            let value = p.lexer.string_literal()
            p.lexer.next()
            return js_ast::Expr { loc: loc, data: &js_ast::EString { value: value } }
        }
        js_lexer::T_NUMERIC_LITERAL => {
            let value_1 = p.lexer.number
            p.lexer.next()
            return js_ast::Expr { loc: loc, data: &js_ast::ENumber { value: value_1 } }
        }
        js_lexer::T_MINUS => {
            p.lexer.next()
            let value_2 = p.lexer.number
            p.lexer.expect(js_lexer::T_NUMERIC_LITERAL)
            return js_ast::Expr { loc: loc, data: &js_ast::ENumber { value: -value_2 } }
        }
        js_lexer::T_OPEN_BRACKET => {
            p.lexer.next()
            let mutable is_single_line = not p.lexer.has_newline_before
            let mutable items = ([js_ast::Expr])::with_length(0)
            while p.lexer.token != js_lexer::T_CLOSE_BRACKET {
                if items.length() > 0 {
                    if p.lexer.has_newline_before {
                        is_single_line = false
                    }
                    if not p.parse_maybe_trailing_comma(js_lexer::T_CLOSE_BRACKET) {
                        break
                    }
                    if p.lexer.has_newline_before {
                        is_single_line = false
                    }
                }
                let item = p.parse_expr()
                items = items.appending(item)
            }
            if p.lexer.has_newline_before {
                is_single_line = false
            }
            let close_bracket_loc = p.lexer.loc()
            p.lexer.expect(js_lexer::T_CLOSE_BRACKET)
            return js_ast::Expr { loc: loc, data: &js_ast::EArray { items: items, is_single_line: is_single_line, close_bracket_loc: close_bracket_loc } }
        }
        js_lexer::T_OPEN_BRACE => {
            p.lexer.next()
            let mutable is_single_line_1 = not p.lexer.has_newline_before
            let mutable properties = ([js_ast::Property])::with_length(0)
            let mutable duplicates = ({string: logger::Range})::new()
            while p.lexer.token != js_lexer::T_CLOSE_BRACE {
                if properties.length() > 0 {
                    if p.lexer.has_newline_before {
                        is_single_line_1 = false
                    }
                    if not p.parse_maybe_trailing_comma(js_lexer::T_CLOSE_BRACE) {
                        break
                    }
                    if p.lexer.has_newline_before {
                        is_single_line_1 = false
                    }
                }
                let key_string = p.lexer.string_literal()
                let key_range = p.lexer.range()
                let key = js_ast::Expr { loc: key_range.loc, data: &js_ast::EString { value: key_string } }
                p.lexer.expect(js_lexer::T_STRING_LITERAL)
                if not p.suppress_warnings_about_weird_code {
                    let key_text = helpers::utf16_to_string(key_string)
                    {
                        let (prev_range, ok) = duplicates[key_text]
                        if ok {
                            p.log.add_id_with_notes(logger::MSG_ID_JS_DUPLICATE_OBJECT_KEY, logger::WARNING, &p.tracker, key_range, fmt::sprintf("Duplicate key %q in object literal", key_text), ([logger::MsgData]) { p.tracker.msg_data(prev_range, fmt::sprintf("The original key %q is here:", key_text)) })
                        } else {
                            duplicates[key_text] = key_range
                        }
                    }
                }
                p.lexer.expect(js_lexer::T_COLON)
                let value_3 = p.parse_expr()
                let property = js_ast::Property { kind: js_ast::PROPERTY_NORMAL, loc: key_range.loc, key: key, value_or_nil: value_3 }
                properties = properties.appending(property)
            }
            if p.lexer.has_newline_before {
                is_single_line_1 = false
            }
            let close_brace_loc = p.lexer.loc()
            p.lexer.expect(js_lexer::T_CLOSE_BRACE)
            return js_ast::Expr { loc: loc, data: &js_ast::EObject { properties: properties, is_single_line: is_single_line_1, close_brace_loc: close_brace_loc } }
        }
        _ => {
            p.lexer.unexpected()
            return js_ast::Expr {}
        }
    }
}

export struct JSONOptions {
    export flavor: js_lexer::JSONFlavor `json:"Flavor" xml:"Flavor,xdefault"`,
    export error_suffix: string `json:"ErrorSuffix" xml:"ErrorSuffix,xdefault"`,
}

export function parse_json(log: logger::Log, source: logger::Source, mutable options: JSONOptions) -> (js_ast::Expr, boolean) {
    let mutable result: js_ast::Expr = js_ast::Expr {}
    let mutable ok: boolean = false
    function() {
        ok = true
        defer function() {
            let r = recover()
            {
                let (_, is_lexer_panic) = try_as<js_lexer::LexerPanic>(r)
                if is_lexer_panic {
                    ok = false
                } else if r != nil {
                    panic(r)
                }
            }
        }()
        if options.error_suffix == "" {
            options.error_suffix = " in JSON"
        }
        let p = &JsonParser { log: log, source: source, tracker: logger::make_line_column_tracker(&source), options: options, lexer: js_lexer::new_lexer_json(log, source, options.flavor, options.error_suffix), suppress_warnings_about_weird_code: helpers::is_inside_node_modules(source.key_path.text) }
        result = p.parse_expr()
        p.lexer.expect(js_lexer::T_END_OF_FILE)
        return
    }()
    return (result, ok)
}

function is_valid_json(value: js_ast::Expr) -> boolean {
    when value.data is {
        &js_ast::ENull | &js_ast::EBoolean | &js_ast::EString | &js_ast::ENumber => {
            return true
        }
        &js_ast::EArray as e => {
            for item in e.items {
                if not is_valid_json(item) {
                    return false
                }
            }
            return true
        }
        &js_ast::EObject as e => {
            for property in e.properties {
                if (property.kind != js_ast::PROPERTY_NORMAL) or ((property.flags & (js_ast::PROPERTY_IS_COMPUTED | js_ast::PROPERTY_IS_METHOD)) != 0) {
                    return false
                }
                {
                    let (_, ok) = try_as<&js_ast::EString>(property.key.data)
                    if not ok {
                        return false
                    }
                }
                if not is_valid_json(property.value_or_nil) {
                    return false
                }
            }
            return true
        }
    }
    return false
}
