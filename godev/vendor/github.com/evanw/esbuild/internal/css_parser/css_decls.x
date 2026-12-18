module css_parser

import "github.com/evanw/esbuild/internal/compat"
import "github.com/evanw/esbuild/internal/css_ast"
import "github.com/evanw/esbuild/internal/css_lexer"

function (p: &Parser).comma_token() -> css_ast::Token {
    let mutable t = css_ast::Token { kind: css_lexer::T_COMMA, text: "," }
    if not p.options.minify_whitespace {
        t.whitespace = css_ast::WHITESPACE_AFTER
    }
    return t
}

function expand_token_quad(tokens: [css_ast::Token], allowed_ident: string) -> ([css_ast::Token; 4], boolean) {
    let mutable result: [css_ast::Token; 4] = ([css_ast::Token; 4])::zero()
    _ = result
    let mutable ok: boolean = false
    _ = ok
    let n = tokens.length()
    if (n < 1) or (n > 4) {
        return (result, ok)
    }
    {
        let mutable i = 0
        while i < n {
            {
                let t = tokens[i]
                if not t.kind.is_numeric() and ((t.kind != css_lexer::T_IDENT) or (allowed_ident == "") or (t.text != allowed_ident)) {
                    return (result, ok)
                }
            }
            i += 1
        }
    }
    result[0] = tokens[0]
    if n > 1 {
        result[1] = tokens[1]
    } else {
        result[1] = result[0]
    }
    if n > 2 {
        result[2] = tokens[2]
    } else {
        result[2] = result[0]
    }
    if n > 3 {
        result[3] = tokens[3]
    } else {
        result[3] = result[1]
    }
    ok = true
    return (result, ok)
}

function compact_token_quad(a: css_ast::Token, b: css_ast::Token, c: css_ast::Token, d: css_ast::Token, minify_whitespace: boolean) -> [css_ast::Token] {
    let mutable tokens = ([css_ast::Token]) { a, b, c, d }
    if tokens[3].equal_ignoring_whitespace(tokens[1]) {
        if tokens[2].equal_ignoring_whitespace(tokens[0]) {
            if tokens[1].equal_ignoring_whitespace(tokens[0]) {
                tokens = tokens[..<1]
            } else {
                tokens = tokens[..<2]
            }
        } else {
            tokens = tokens[..<3]
        }
    }
    for i in 0..<tokens.length() {
        let mutable whitespace: css_ast::WhitespaceFlags = 0
        if not minify_whitespace or (i > 0) {
            whitespace |= css_ast::WHITESPACE_BEFORE
        }
        if (i + 1) < tokens.length() {
            whitespace |= css_ast::WHITESPACE_AFTER
        }
        tokens[i].whitespace = whitespace
    }
    return tokens
}

function (p: &Parser).process_declarations(mutable rules: [css_ast::Rule]) -> [css_ast::Rule] {
    let margin = BoxTracker { key: css_ast::D_MARGIN, key_text: "margin", allow_auto: true }
    let padding = BoxTracker { key: css_ast::D_PADDING, key_text: "padding", allow_auto: false }
    let inset = BoxTracker { key: css_ast::D_INSET, key_text: "inset", allow_auto: true }
    let border_radius = BorderRadiusTracker {}
    for (i, rule) in rules {
        let (mutable decl, ok) = try_as<&css_ast::RDeclaration>(rule.data)
        if not ok {
            continue
        }
        when decl.key is {
            css_ast::D_BACKGROUND_COLOR | css_ast::D_BORDER_BLOCK_END_COLOR | css_ast::D_BORDER_BLOCK_START_COLOR | css_ast::D_BORDER_BOTTOM_COLOR | css_ast::D_BORDER_COLOR | css_ast::D_BORDER_INLINE_END_COLOR | css_ast::D_BORDER_INLINE_START_COLOR | css_ast::D_BORDER_LEFT_COLOR | css_ast::D_BORDER_RIGHT_COLOR | css_ast::D_BORDER_TOP_COLOR | css_ast::D_CARET_COLOR | css_ast::D_COLOR | css_ast::D_COLUMN_RULE_COLOR | css_ast::D_FILL | css_ast::D_FLOOD_COLOR | css_ast::D_LIGHTING_COLOR | css_ast::D_OUTLINE_COLOR | css_ast::D_STOP_COLOR | css_ast::D_STROKE | css_ast::D_TEXT_DECORATION_COLOR | css_ast::D_TEXT_EMPHASIS_COLOR => {
                if decl.value.length() == 1 {
                    decl.value[0] = p.lower_color(decl.value[0])
                    if p.options.minify_syntax {
                        let t = decl.value[0]
                        {
                            let (hex, ok_1) = parse_color(t)
                            if ok_1 {
                                decl.value[0] = p.mangle_color(t, hex)
                            }
                        }
                    }
                }
            }
            css_ast::D_FONT => {
                if p.options.minify_syntax {
                    decl.value = p.mangle_font(decl.value)
                }
            }
            css_ast::D_FONT_FAMILY => {
                if p.options.minify_syntax {
                    {
                        let (value, ok_2) = p.mangle_font_family(decl.value)
                        if ok_2 {
                            decl.value = value
                        }
                    }
                }
            }
            css_ast::D_FONT_WEIGHT => {
                if (decl.value.length() == 1) and p.options.minify_syntax {
                    decl.value[0] = p.mangle_font_weight(decl.value[0])
                }
            }
            css_ast::D_TRANSFORM => {
                if p.options.minify_syntax {
                    decl.value = p.mangle_transforms(decl.value)
                }
            }
            css_ast::D_BOX_SHADOW => {
                if p.options.minify_syntax {
                    decl.value = p.mangle_box_shadows(decl.value)
                }
            }
            css_ast::D_MARGIN => {
                if p.options.minify_syntax {
                    margin.mangle_sides(rules, decl, i, p.options.minify_whitespace)
                }
            }
            css_ast::D_MARGIN_TOP => {
                if p.options.minify_syntax {
                    margin.mangle_side(rules, decl, i, p.options.minify_whitespace, BOX_TOP)
                }
            }
            css_ast::D_MARGIN_RIGHT => {
                if p.options.minify_syntax {
                    margin.mangle_side(rules, decl, i, p.options.minify_whitespace, BOX_RIGHT)
                }
            }
            css_ast::D_MARGIN_BOTTOM => {
                if p.options.minify_syntax {
                    margin.mangle_side(rules, decl, i, p.options.minify_whitespace, BOX_BOTTOM)
                }
            }
            css_ast::D_MARGIN_LEFT => {
                if p.options.minify_syntax {
                    margin.mangle_side(rules, decl, i, p.options.minify_whitespace, BOX_LEFT)
                }
            }
            css_ast::D_PADDING => {
                if p.options.minify_syntax {
                    padding.mangle_sides(rules, decl, i, p.options.minify_whitespace)
                }
            }
            css_ast::D_PADDING_TOP => {
                if p.options.minify_syntax {
                    padding.mangle_side(rules, decl, i, p.options.minify_whitespace, BOX_TOP)
                }
            }
            css_ast::D_PADDING_RIGHT => {
                if p.options.minify_syntax {
                    padding.mangle_side(rules, decl, i, p.options.minify_whitespace, BOX_RIGHT)
                }
            }
            css_ast::D_PADDING_BOTTOM => {
                if p.options.minify_syntax {
                    padding.mangle_side(rules, decl, i, p.options.minify_whitespace, BOX_BOTTOM)
                }
            }
            css_ast::D_PADDING_LEFT => {
                if p.options.minify_syntax {
                    padding.mangle_side(rules, decl, i, p.options.minify_whitespace, BOX_LEFT)
                }
            }
            css_ast::D_INSET => {
                if not p.options.unsupported_css_features.has(compat::INSET_PROPERTY) and p.options.minify_syntax {
                    inset.mangle_sides(rules, decl, i, p.options.minify_whitespace)
                }
            }
            css_ast::D_TOP => {
                if not p.options.unsupported_css_features.has(compat::INSET_PROPERTY) and p.options.minify_syntax {
                    inset.mangle_side(rules, decl, i, p.options.minify_whitespace, BOX_TOP)
                }
            }
            css_ast::D_RIGHT => {
                if not p.options.unsupported_css_features.has(compat::INSET_PROPERTY) and p.options.minify_syntax {
                    inset.mangle_side(rules, decl, i, p.options.minify_whitespace, BOX_RIGHT)
                }
            }
            css_ast::D_BOTTOM => {
                if not p.options.unsupported_css_features.has(compat::INSET_PROPERTY) and p.options.minify_syntax {
                    inset.mangle_side(rules, decl, i, p.options.minify_whitespace, BOX_BOTTOM)
                }
            }
            css_ast::D_LEFT => {
                if not p.options.unsupported_css_features.has(compat::INSET_PROPERTY) and p.options.minify_syntax {
                    inset.mangle_side(rules, decl, i, p.options.minify_whitespace, BOX_LEFT)
                }
            }
            css_ast::D_BORDER_RADIUS => {
                if p.options.minify_syntax {
                    border_radius.mangle_corners(rules, decl, i, p.options.minify_whitespace)
                }
            }
            css_ast::D_BORDER_TOP_LEFT_RADIUS => {
                if p.options.minify_syntax {
                    border_radius.mangle_corner(rules, decl, i, p.options.minify_whitespace, BORDER_RADIUS_TOP_LEFT)
                }
            }
            css_ast::D_BORDER_TOP_RIGHT_RADIUS => {
                if p.options.minify_syntax {
                    border_radius.mangle_corner(rules, decl, i, p.options.minify_whitespace, BORDER_RADIUS_TOP_RIGHT)
                }
            }
            css_ast::D_BORDER_BOTTOM_RIGHT_RADIUS => {
                if p.options.minify_syntax {
                    border_radius.mangle_corner(rules, decl, i, p.options.minify_whitespace, BORDER_RADIUS_BOTTOM_RIGHT)
                }
            }
            css_ast::D_BORDER_BOTTOM_LEFT_RADIUS => {
                if p.options.minify_syntax {
                    border_radius.mangle_corner(rules, decl, i, p.options.minify_whitespace, BORDER_RADIUS_BOTTOM_LEFT)
                }
            }
        }
    }
    if p.options.minify_syntax {
        let mutable end = 0
        for rule_1 in rules {
            if rule_1.data != nil {
                rules[end] = rule_1
                end += 1
            }
        }
        rules = rules[..<end]
    }
    return rules
}
