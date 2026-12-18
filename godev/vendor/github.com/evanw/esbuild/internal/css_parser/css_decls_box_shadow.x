module css_parser

import "github.com/evanw/esbuild/internal/css_ast"
import "github.com/evanw/esbuild/internal/css_lexer"

function (p: &Parser).mangle_box_shadow(mutable tokens: [css_ast::Token]) -> [css_ast::Token] {
    let mutable inset_count = 0
    let mutable color_count = 0
    let mutable numbers_begin = 0
    let mutable numbers_count = 0
    let mutable numbers_done = false
    let mutable found_unexpected_token = false
    for (i, t) in tokens {
        if (t.kind == css_lexer::T_NUMBER) or (t.kind == css_lexer::T_DIMENSION) {
            if numbers_done {
                found_unexpected_token = true
            }
            if t.turn_length_into_number_if_zero() {
                tokens[i] = t
            }
            if numbers_count == 0 {
                numbers_begin = i
            }
            numbers_count += 1
        } else {
            if numbers_count != 0 {
                numbers_done = true
            }
            {
                let (hex, ok) = parse_color(t)
                if ok {
                    color_count += 1
                    tokens[i] = p.mangle_color(t, hex)
                } else if (t.kind == css_lexer::T_IDENT) and (t.text == "inset") {
                    inset_count += 1
                } else {
                    found_unexpected_token = true
                }
            }
        }
    }
    if (inset_count <= 1) and (color_count <= 1) and (numbers_count > 2) and (numbers_count <= 4) and not found_unexpected_token {
        let numbers_end = numbers_begin + numbers_count
        while (numbers_count > 2) and tokens[(numbers_begin + numbers_count) - 1].is_zero() {
            numbers_count -= 1
        }
        tokens = tokens[..<numbers_begin + numbers_count].extend(tokens[numbers_end..])
    }
    for i_1 in 0..<tokens.length() {
        let mutable whitespace: css_ast::WhitespaceFlags = 0
        if (i_1 > 0) or not p.options.minify_whitespace {
            whitespace |= css_ast::WHITESPACE_BEFORE
        }
        if (i_1 + 1) < tokens.length() {
            whitespace |= css_ast::WHITESPACE_AFTER
        }
        tokens[i_1].whitespace = whitespace
    }
    return tokens
}

function (p: &Parser).mangle_box_shadows(mutable tokens: [css_ast::Token]) -> [css_ast::Token] {
    let n = tokens.length()
    let mutable end = 0
    let mutable i = 0
    while i < n {
        let mutable comma = i
        while (comma < n) and (tokens[comma].kind != css_lexer::T_COMMA) {
            comma += 1
        }
        end += tokens[end..].copy_from(p.mangle_box_shadow(tokens[i..<comma]))
        if comma < n {
            tokens[end] = tokens[comma]
            end += 1
            comma += 1
        }
        i = comma
    }
    return tokens[..<end]
}
