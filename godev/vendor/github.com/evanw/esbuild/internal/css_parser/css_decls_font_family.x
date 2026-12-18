module css_parser

import strings
import "github.com/evanw/esbuild/internal/css_ast"
import "github.com/evanw/esbuild/internal/css_lexer"

// Declaring a property to have these values explicitly specifies a particular
// defaulting behavior instead of setting the property to that identifier value.
// As specified in CSS Values and Units Level 3, all CSS properties can accept
// these values.
//
// For example, "font-family: 'inherit'" sets the font family to the font named
// "inherit" while "font-family: inherit" sets the font family to the inherited
// value.
//
// Note that other CSS specifications can define additional CSS-wide keywords,
// which we should copy here whenever new ones are created so we can quote those
// identifiers to avoid collisions with any newly-created CSS-wide keywords.
let css_wide_and_reserved_keywords = ({string: boolean}) { "initial": true, "inherit": true, "unset": true, "default": true, "revert": true, "revert-layer": true }

// Font family names that happen to be the same as a keyword value must be
// quoted to prevent confusion with the keywords with the same names. UAs must
// not consider these keywords as matching the <family-name> type.
// Specification: https://drafts.csswg.org/css-fonts/#generic-font-families
let generic_family_names = ({string: boolean}) { "serif": true, "sans-serif": true, "cursive": true, "fantasy": true, "monospace": true, "system-ui": true, "emoji": true, "math": true, "fangsong": true, "ui-serif": true, "ui-sans-serif": true, "ui-monospace": true, "ui-rounded": true }

// Specification: https://drafts.csswg.org/css-fonts/#font-family-prop
function (p: &Parser).mangle_font_family(tokens: [css_ast::Token]) -> ([css_ast::Token], boolean) {
    let (mutable result, mutable rest, mutable ok) = p.mangle_family_name_or_generic_name(nil, tokens)
    if not ok {
        return (nil, false)
    }
    while (rest.length() > 0) and (rest[0].kind == css_lexer::T_COMMA) {
        (result, rest, ok) = p.mangle_family_name_or_generic_name(result.appending(rest[0]), rest[1..])
        if not ok {
            return (nil, false)
        }
    }
    if rest.length() > 0 {
        return (nil, false)
    }
    return (result, true)
}

function (p: &Parser).mangle_family_name_or_generic_name(mutable result: [css_ast::Token], mutable tokens: [css_ast::Token]) -> ([css_ast::Token], [css_ast::Token], boolean) {
    if tokens.length() > 0 {
        let mutable t = tokens[0]
        if (t.kind == css_lexer::T_IDENT) and generic_family_names[t.text] {
            return (result.appending(t), tokens[1..], true)
        }
        if t.kind == css_lexer::T_STRING {
            let names = strings::split(t.text, " ")
            for name in names {
                if not is_valid_custom_ident(name, generic_family_names) {
                    return (result.appending(t), tokens[1..], true)
                }
            }
            for (i, name_1) in names {
                let mutable whitespace: css_ast::WhitespaceFlags = 0
                if (i != 0) or not p.options.minify_whitespace {
                    whitespace = css_ast::WHITESPACE_BEFORE
                }
                result = result.appending(css_ast::Token { kind: css_lexer::T_IDENT, text: name_1, whitespace: whitespace })
            }
            return (result, tokens[1..], true)
        }
        if t.kind == css_lexer::T_IDENT {
            loop {
                if not is_valid_custom_ident(t.text, generic_family_names) {
                    return (nil, nil, false)
                }
                result = result.appending(t)
                tokens = tokens[1..]
                if (tokens.length() == 0) or (tokens[0].kind != css_lexer::T_IDENT) {
                    break
                }
                t = tokens[0]
            }
            return (result, tokens, true)
        }
    }
    return (nil, nil, false)
}

// Specification: https://drafts.csswg.org/css-values-4/#custom-idents
function is_valid_custom_ident(text: string, predefined_keywords: {string: boolean}) -> boolean {
    let lowered_text = strings::to_lower(text)
    if predefined_keywords[lowered_text] {
        return false
    }
    if css_wide_and_reserved_keywords[lowered_text] {
        return false
    }
    if lowered_text == "" {
        return false
    }
    if not css_lexer::would_start_identifier_without_escapes(text) {
        return false
    }
    for c in text {
        if not css_lexer::is_name_continue(c) {
            return false
        }
    }
    return true
}
