module css_parser

import strconv
import strings
import "github.com/evanw/esbuild/internal/css_ast"
import "github.com/evanw/esbuild/internal/css_lexer"

// Specification: https://drafts.csswg.org/css-fonts/#font-prop
// [ <font-style> || <font-variant-css2> || <font-weight> || <font-stretch-css3> ]? <font-size> [ / <line-height> ]? <font-family>
function (p: &Parser).mangle_font(tokens: [css_ast::Token]) -> [css_ast::Token] {
    let mutable result: [css_ast::Token] = nil
    let mutable pos = 0
    while pos < tokens.length() {
        let token = tokens[pos]
        if is_font_size(token) {
            break
        }
        when token.kind is {
            css_lexer::T_IDENT => {
                when strings::to_lower(token.text) is {
                    "normal" => {
                        pos += 1
                        continue
                    }
                    "italic" => {
                    }
                    "oblique" => {
                        if ((pos + 1) < tokens.length()) and tokens[pos + 1].is_angle() {
                            result = result.appending_all([token, tokens[pos + 1]])
                            pos += 1
                            pos += 1
                            continue
                        }
                    }
                    "small-caps" => {
                    }
                    "bold" | "bolder" | "lighter" => {
                        result = result.appending(p.mangle_font_weight(token))
                        pos += 1
                        continue
                    }
                    "ultra-condensed" | "extra-condensed" | "condensed" | "semi-condensed" | "semi-expanded" | "expanded" | "extra-expanded" | "ultra-expanded" => {
                    }
                    _ => {
                        return tokens
                    }
                }
                result = result.appending(token)
            }
            css_lexer::T_NUMBER => {
                {
                    let (value, err) = strconv::parse_float(token.text, 64)
                    if (err != nil) or (value < 1) or (value > 1000) {
                        return tokens
                    }
                }
                result = result.appending(token)
            }
            _ => {
                return tokens
            }
        }
        pos += 1
    }
    if pos == tokens.length() {
        return tokens
    }
    result = result.appending(tokens[pos])
    pos += 1
    if (pos < tokens.length()) and (tokens[pos].kind == css_lexer::T_DELIM_SLASH) {
        if (pos + 1) == tokens.length() {
            return tokens
        }
        result = result.appending_all([tokens[pos], tokens[pos + 1]])
        pos += 2
        if p.options.minify_whitespace {
            result[result.length() - 3].whitespace &= ~css_ast::WHITESPACE_AFTER
            result[result.length() - 2].whitespace = 0
            result[result.length() - 1].whitespace &= ~css_ast::WHITESPACE_BEFORE
        }
    }
    {
        let (family, ok) = p.mangle_font_family(tokens[pos..])
        if ok {
            return result.extend(family)
        }
    }
    return tokens
}

let font_size_keywords = ({string: boolean}) { "xx-small": true, "x-small": true, "small": true, "medium": true, "large": true, "x-large": true, "xx-large": true, "xxx-large": true, "larger": true, "smaller": true }

// Specification: https://drafts.csswg.org/css-fonts/#font-size-prop
function is_font_size(token: css_ast::Token) -> boolean {
    if (token.kind == css_lexer::T_DIMENSION) or (token.kind == css_lexer::T_PERCENTAGE) {
        return true
    }
    if token.kind == css_lexer::T_IDENT {
        let (_, ok) = font_size_keywords[strings::to_lower(token.text)]
        return ok
    }
    return false
}
