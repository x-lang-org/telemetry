module css_parser

import "github.com/evanw/esbuild/internal/css_ast"
import "github.com/evanw/esbuild/internal/css_lexer"
import "github.com/evanw/esbuild/internal/logger"

const BORDER_RADIUS_TOP_LEFT = 0
const BORDER_RADIUS_TOP_RIGHT = 1
const BORDER_RADIUS_BOTTOM_RIGHT = 2
const BORDER_RADIUS_BOTTOM_LEFT = 3

struct BorderRadiusCorner {
    first_token: css_ast::Token,
    second_token: css_ast::Token,
    unit_safety: UnitSafetyTracker,
    rule_index: uint32,
    was_single_rule: boolean,
}

struct BorderRadiusTracker {
    corners: [BorderRadiusCorner; 4],
    important: boolean,
}

function (mutable border_radius: &BorderRadiusTracker).update_corner(mutable rules: [css_ast::Rule], corner: integer, new_1: BorderRadiusCorner) {
    {
        let old = border_radius.corners[corner]
        if (old.first_token.kind != css_lexer::T_END_OF_FILE) and (not new_1.was_single_rule or old.was_single_rule) and (old.unit_safety.status == UNIT_SAFE) and (new_1.unit_safety.status == UNIT_SAFE) {
            rules[old.rule_index] = css_ast::Rule {}
        }
    }
    border_radius.corners[corner] = new_1
}

function (mutable border_radius: &BorderRadiusTracker).mangle_corners(rules: [css_ast::Rule], decl: &css_ast::RDeclaration, index: integer, minify_whitespace: boolean) {
    if border_radius.important != decl.important {
        border_radius.corners = ([BorderRadiusCorner; 4])::zero()
        border_radius.important = decl.important
    }
    let tokens = decl.value
    let mutable before_split = tokens.length()
    let mutable after_split = tokens.length()
    for (i, t) in tokens {
        if t.kind == css_lexer::T_DELIM_SLASH {
            if before_split == tokens.length() {
                before_split = i
                after_split = i + 1
            } else {
                border_radius.corners = ([BorderRadiusCorner; 4])::zero()
                return
            }
        }
    }
    let unit_safety = UnitSafetyTracker {}
    for t_1 in tokens[..<before_split] {
        unit_safety.include_unit_of(t_1)
    }
    for t_2 in tokens[after_split..] {
        unit_safety.include_unit_of(t_2)
    }
    let (first_radii, first_radii_ok) = expand_token_quad(tokens[..<before_split], "")
    let (last_radii, last_radii_ok) = expand_token_quad(tokens[after_split..], "")
    if not first_radii_ok or ((before_split < after_split) and not last_radii_ok) {
        border_radius.corners = ([BorderRadiusCorner; 4])::zero()
        return
    }
    for (corner, t_3) in first_radii {
        if unit_safety.status == UNIT_SAFE {
            t_3.turn_length_into_number_if_zero()
        }
        border_radius.update_corner(rules, corner, BorderRadiusCorner { first_token: t_3, second_token: t_3, unit_safety: unit_safety, rule_index: (index as uint32) })
    }
    if last_radii_ok {
        for (corner_1, t_4) in last_radii {
            if unit_safety.status == UNIT_SAFE {
                t_4.turn_length_into_number_if_zero()
            }
            border_radius.corners[corner_1].second_token = t_4
        }
    }
    border_radius.compact_rules(rules, decl.key_range, minify_whitespace)
}

function (mutable border_radius: &BorderRadiusTracker).mangle_corner(rules: [css_ast::Rule], mutable decl: &css_ast::RDeclaration, index: integer, minify_whitespace: boolean, corner: integer) {
    if border_radius.important != decl.important {
        border_radius.corners = ([BorderRadiusCorner; 4])::zero()
        border_radius.important = decl.important
    }
    {
        let mutable tokens = decl.value
        if ((tokens.length() == 1) and tokens[0].kind.is_numeric()) or ((tokens.length() == 2) and tokens[0].kind.is_numeric() and tokens[1].kind.is_numeric()) {
            let first_token = tokens[0]
            let mutable second_token = first_token
            if tokens.length() == 2 {
                second_token = tokens[1]
            }
            let unit_safety = UnitSafetyTracker {}
            unit_safety.include_unit_of(first_token)
            unit_safety.include_unit_of(second_token)
            if (unit_safety.status == UNIT_SAFE) and first_token.turn_length_into_number_if_zero() {
                tokens[0] = first_token
            }
            if tokens.length() == 2 {
                if (unit_safety.status == UNIT_SAFE) and second_token.turn_length_into_number_if_zero() {
                    tokens[1] = second_token
                }
                if first_token.equal_ignoring_whitespace(second_token) {
                    tokens[0].whitespace &= ~css_ast::WHITESPACE_AFTER
                    decl.value = tokens[..<1]
                }
            }
            border_radius.update_corner(rules, corner, BorderRadiusCorner { first_token: first_token, second_token: second_token, unit_safety: unit_safety, rule_index: (index as uint32), was_single_rule: true })
            border_radius.compact_rules(rules, decl.key_range, minify_whitespace)
        } else {
            border_radius.corners = ([BorderRadiusCorner; 4])::zero()
        }
    }
}

function (border_radius: &BorderRadiusTracker).compact_rules(mutable rules: [css_ast::Rule], key_range: logger::Range, minify_whitespace: boolean) {
    {
        let eof = css_lexer::T_END_OF_FILE
        if (border_radius.corners[0].first_token.kind == eof) or (border_radius.corners[1].first_token.kind == eof) or (border_radius.corners[2].first_token.kind == eof) or (border_radius.corners[3].first_token.kind == eof) {
            return
        }
    }
    for side in border_radius.corners[1..] {
        if not side.unit_safety.is_safe_with(border_radius.corners[0].unit_safety) {
            return
        }
    }
    let mutable tokens = compact_token_quad(border_radius.corners[0].first_token, border_radius.corners[1].first_token, border_radius.corners[2].first_token, border_radius.corners[3].first_token, minify_whitespace)
    let second_tokens = compact_token_quad(border_radius.corners[0].second_token, border_radius.corners[1].second_token, border_radius.corners[2].second_token, border_radius.corners[3].second_token, minify_whitespace)
    if not css_ast::tokens_equal_ignoring_whitespace(tokens, second_tokens) {
        let mutable whitespace: css_ast::WhitespaceFlags = 0
        if not minify_whitespace {
            whitespace = css_ast::WHITESPACE_BEFORE | css_ast::WHITESPACE_AFTER
        }
        tokens = tokens.appending(css_ast::Token { kind: css_lexer::T_DELIM_SLASH, text: "/", whitespace: whitespace })
        tokens = tokens.extend(second_tokens)
    }
    rules[border_radius.corners[0].rule_index] = css_ast::Rule {}
    rules[border_radius.corners[1].rule_index] = css_ast::Rule {}
    rules[border_radius.corners[2].rule_index] = css_ast::Rule {}
    rules[border_radius.corners[3].rule_index] = css_ast::Rule {}
    rules[border_radius.corners[3].rule_index].data = &css_ast::RDeclaration { key: css_ast::D_BORDER_RADIUS, key_text: "border-radius", value: tokens, key_range: key_range, important: border_radius.important }
}
