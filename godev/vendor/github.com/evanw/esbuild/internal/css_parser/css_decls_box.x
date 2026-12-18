module css_parser

import "github.com/evanw/esbuild/internal/css_ast"
import "github.com/evanw/esbuild/internal/css_lexer"
import "github.com/evanw/esbuild/internal/logger"

const BOX_TOP = 0
const BOX_RIGHT = 1
const BOX_BOTTOM = 2
const BOX_LEFT = 3

struct BoxSide {
    token: css_ast::Token,
    unit_safety: UnitSafetyTracker,
    rule_index: uint32,
    was_single_rule: boolean,
}

struct BoxTracker {
    key_text: string,
    sides: [BoxSide; 4],
    allow_auto: boolean,
    important: boolean,
    key: css_ast::D,
}

type UnitSafetyStatus = uint8

const UNIT_SAFE: UnitSafetyStatus = 0
const UNIT_UNSAFE_SINGLE: UnitSafetyStatus = 1
const UNIT_UNSAFE_MIXED: UnitSafetyStatus = 2

// We can only compact rules together if they have the same unit safety level.
// We want to avoid a situation where the browser treats some of the original
// rules as valid and others as invalid.
//
//	Safe:
//	  top: 1px; left: 0; bottom: 1px; right: 0;
//	  top: 1Q; left: 2Q; bottom: 3Q; right: 4Q;
//
//	Unsafe:
//	  top: 1vh; left: 2vw; bottom: 3vh; right: 4vw;
//	  top: 1Q; left: 2Q; bottom: 3Q; right: 0;
//	  inset: 1Q 0 0 0; top: 0;
struct UnitSafetyTracker {
    unit: string,
    status: UnitSafetyStatus,
}

function (a: UnitSafetyTracker).is_safe_with(b: UnitSafetyTracker) -> boolean {
    return (a.status == b.status) and (a.status != UNIT_UNSAFE_MIXED) and ((a.status != UNIT_UNSAFE_SINGLE) or (a.unit == b.unit))
}

function (mutable t: &UnitSafetyTracker).include_unit_of(token: css_ast::Token) {
    when token.kind is {
        css_lexer::T_NUMBER => {
            if token.text == "0" {
                return
            }
        }
        css_lexer::T_PERCENTAGE => {
            return
        }
        css_lexer::T_DIMENSION => {
            if token.dimension_unit_is_safe_length() {
                return
            } else {
                {
                    let unit = token.dimension_unit()
                    if t.status == UNIT_SAFE {
                        t.status = UNIT_UNSAFE_SINGLE
                        t.unit = unit
                        return
                    } else if (t.status == UNIT_UNSAFE_SINGLE) and (t.unit == unit) {
                        return
                    }
                }
            }
        }
    }
    t.status = UNIT_UNSAFE_MIXED
}

function (mutable box: &BoxTracker).update_side(mutable rules: [css_ast::Rule], side: integer, new_1: BoxSide) {
    {
        let old = box.sides[side]
        if (old.token.kind != css_lexer::T_END_OF_FILE) and (not new_1.was_single_rule or old.was_single_rule) and (old.unit_safety.status == UNIT_SAFE) and (new_1.unit_safety.status == UNIT_SAFE) {
            rules[old.rule_index] = css_ast::Rule {}
        }
    }
    box.sides[side] = new_1
}

function (mutable box: &BoxTracker).mangle_sides(rules: [css_ast::Rule], decl: &css_ast::RDeclaration, index: integer, minify_whitespace: boolean) {
    if box.important != decl.important {
        box.sides = ([BoxSide; 4])::zero()
        box.important = decl.important
    }
    let mutable allowed_ident = ""
    if box.allow_auto {
        allowed_ident = "auto"
    }
    {
        let (quad, ok) = expand_token_quad(decl.value, allowed_ident)
        if ok {
            let unit_safety = UnitSafetyTracker {}
            for t in quad {
                if not box.allow_auto or t.kind.is_numeric() {
                    unit_safety.include_unit_of(t)
                }
            }
            for (side, t_1) in quad {
                if unit_safety.status == UNIT_SAFE {
                    t_1.turn_length_into_number_if_zero()
                }
                box.update_side(rules, side, BoxSide { token: t_1, rule_index: (index as uint32), unit_safety: unit_safety })
            }
            box.compact_rules(rules, decl.key_range, minify_whitespace)
        } else {
            box.sides = ([BoxSide; 4])::zero()
        }
    }
}

function (mutable box: &BoxTracker).mangle_side(rules: [css_ast::Rule], decl: &css_ast::RDeclaration, index: integer, minify_whitespace: boolean, side: integer) {
    if box.important != decl.important {
        box.sides = ([BoxSide; 4])::zero()
        box.important = decl.important
    }
    {
        let mutable tokens = decl.value
        if tokens.length() == 1 {
            {
                let t = tokens[0]
                if t.kind.is_numeric() or ((t.kind == css_lexer::T_IDENT) and box.allow_auto and (t.text == "auto")) {
                    let unit_safety = UnitSafetyTracker {}
                    if not box.allow_auto or t.kind.is_numeric() {
                        unit_safety.include_unit_of(t)
                    }
                    if (unit_safety.status == UNIT_SAFE) and t.turn_length_into_number_if_zero() {
                        tokens[0] = t
                    }
                    box.update_side(rules, side, BoxSide { token: t, rule_index: (index as uint32), was_single_rule: true, unit_safety: unit_safety })
                    box.compact_rules(rules, decl.key_range, minify_whitespace)
                    return
                }
            }
        }
    }
    box.sides = ([BoxSide; 4])::zero()
}

function (box: &BoxTracker).compact_rules(mutable rules: [css_ast::Rule], key_range: logger::Range, minify_whitespace: boolean) {
    {
        let eof = css_lexer::T_END_OF_FILE
        if (box.sides[0].token.kind == eof) or (box.sides[1].token.kind == eof) or (box.sides[2].token.kind == eof) or (box.sides[3].token.kind == eof) {
            return
        }
    }
    for side in box.sides[1..] {
        if not side.unit_safety.is_safe_with(box.sides[0].unit_safety) {
            return
        }
    }
    let tokens = compact_token_quad(box.sides[0].token, box.sides[1].token, box.sides[2].token, box.sides[3].token, minify_whitespace)
    rules[box.sides[0].rule_index] = css_ast::Rule {}
    rules[box.sides[1].rule_index] = css_ast::Rule {}
    rules[box.sides[2].rule_index] = css_ast::Rule {}
    rules[box.sides[3].rule_index] = css_ast::Rule {}
    rules[box.sides[3].rule_index].data = &css_ast::RDeclaration { key: box.key, key_text: box.key_text, value: tokens, key_range: key_range, important: box.important }
}
