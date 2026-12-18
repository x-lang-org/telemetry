module css_parser

import "github.com/evanw/esbuild/internal/css_ast"
import "github.com/evanw/esbuild/internal/css_lexer"

function lower_nesting_in_rule(rule: css_ast::Rule, mutable results: [css_ast::Rule]) -> [css_ast::Rule] {
    when rule.data is {
        &css_ast::RSelector as r => {
            let scope = css_ast::ComplexSelector { selectors: ([css_ast::CompoundSelector]) { css_ast::CompoundSelector { subclass_selectors: ([css_ast::SS]) { &css_ast::SSPseudoClass { name: "scope" } } } } }
            let mutable selectors = r.selectors
            let mutable n = 0
            for sel in selectors {
                if not sel.uses_pseudo_element() {
                    let mutable substituted = ([css_ast::CompoundSelector])::with_capacity(sel.selectors.length())
                    for x in sel.selectors {
                        substituted = substitute_ampersands_in_compound_selector(x, scope, substituted)
                    }
                    selectors[n] = css_ast::ComplexSelector { selectors: substituted }
                    n += 1
                }
            }
            selectors = selectors[..<n]
            let start = results.length()
            results = results.appending(rule)
            let mutable context = LowerNestingContext { parent_selectors: selectors, lowered_rules: results }
            r.rules = lower_nesting_in_rules_and_return_remaining(r.rules, &context)
            if r.rules.length() == 0 {
                context.lowered_rules[start..].copy_from(context.lowered_rules[start + 1..])
                context.lowered_rules = context.lowered_rules[..<context.lowered_rules.length() - 1]
            }
            return context.lowered_rules
        }
        &css_ast::RKnownAt as r => {
            let mutable rules: [css_ast::Rule] = nil
            for child in r.rules {
                rules = lower_nesting_in_rule(child, rules)
            }
            r.rules = rules
        }
        &css_ast::RAtLayer as r => {
            let mutable rules_1: [css_ast::Rule] = nil
            for child_1 in r.rules {
                rules_1 = lower_nesting_in_rule(child_1, rules_1)
            }
            r.rules = rules_1
        }
    }
    return results.appending(rule)
}

// Lower all children and filter out ones that become empty
function lower_nesting_in_rules_and_return_remaining(mutable rules: [css_ast::Rule], context: &LowerNestingContext) -> [css_ast::Rule] {
    let mutable n = 0
    for child in rules {
        child = lower_nesting_in_rule_with_context(child, context)
        if child.data != nil {
            rules[n] = child
            n += 1
        }
    }
    return rules[..<n]
}

struct LowerNestingContext {
    parent_selectors: [css_ast::ComplexSelector],
    lowered_rules: [css_ast::Rule],
}

function lower_nesting_in_rule_with_context(rule: css_ast::Rule, mutable context: &LowerNestingContext) -> css_ast::Rule {
    when rule.data is {
        &css_ast::RSelector as r => {
            let mutable can_use_group_descendant_combinator = true
            let mutable can_use_group_sub_selector = true
            let mutable common_leading_combinator: uint8 = 0
            for i in 0..<r.selectors.length() {
                let mutable sel = &r.selectors[i]
                if sel.is_relative() {
                    sel.selectors = ([css_ast::CompoundSelector]) { css_ast::CompoundSelector { has_nesting_selector: true } }.extend(sel.selectors)
                }
                if (sel.selectors.length() < 2) or not sel.selectors[0].is_single_ampersand() {
                    can_use_group_descendant_combinator = false
                } else {
                    let mutable combinator: uint8 = 0
                    if sel.selectors.length() >= 2 {
                        combinator = sel.selectors[1].combinator
                    }
                    if i == 0 {
                        common_leading_combinator = combinator
                    } else if common_leading_combinator != combinator {
                        can_use_group_descendant_combinator = false
                    }
                }
                {
                    let first = sel.selectors[0]
                    if not first.has_nesting_selector or first.is_single_ampersand() {
                        can_use_group_sub_selector = false
                    }
                }
            }
            if can_use_group_descendant_combinator {
                for i_1 in 0..<r.selectors.length() {
                    let mutable sel_1 = &r.selectors[i_1]
                    sel_1.selectors = sel_1.selectors[1..]
                }
                let mutable merged = multiple_complex_selectors_to_single_complex_selector(r.selectors)
                merged.selectors = ([css_ast::CompoundSelector]) { css_ast::CompoundSelector { has_nesting_selector: true } }.extend(merged.selectors)
                r.selectors = ([css_ast::ComplexSelector]) { merged }
            } else if can_use_group_sub_selector {
                for i_2 in 0..<r.selectors.length() {
                    let mutable sel_2 = &r.selectors[i_2]
                    sel_2.selectors[0].has_nesting_selector = false
                }
                let mutable merged_1 = multiple_complex_selectors_to_single_complex_selector(r.selectors)
                merged_1.selectors[0].has_nesting_selector = true
                r.selectors = ([css_ast::ComplexSelector]) { merged_1 }
            }
            for i_3 in 0..<r.selectors.length() {
                let mutable complex_1 = &r.selectors[i_3]
                let mutable results = ([css_ast::CompoundSelector])::with_capacity(complex_1.selectors.length())
                let parent = multiple_complex_selectors_to_single_complex_selector(context.parent_selectors)
                for compound in complex_1.selectors {
                    results = substitute_ampersands_in_compound_selector(compound, parent, results)
                }
                complex_1.selectors = results
            }
            context.lowered_rules = lower_nesting_in_rule(rule, context.lowered_rules)
            return css_ast::Rule {}
        }
        &css_ast::RKnownAt as r => {
            let mutable child_context = LowerNestingContext { parent_selectors: context.parent_selectors }
            r.rules = lower_nesting_in_rules_and_return_remaining(r.rules, &child_context)
            if r.rules.length() > 0 {
                child_context.lowered_rules = ([css_ast::Rule]) { css_ast::Rule { loc: rule.loc, data: &css_ast::RSelector { selectors: context.parent_selectors, rules: r.rules } } }.extend(child_context.lowered_rules)
            }
            if child_context.lowered_rules.length() > 0 {
                r.rules = child_context.lowered_rules
                context.lowered_rules = context.lowered_rules.appending(rule)
            }
            return css_ast::Rule {}
        }
        &css_ast::RAtLayer as r => {
            let mutable child_context_1 = LowerNestingContext { parent_selectors: context.parent_selectors }
            r.rules = lower_nesting_in_rules_and_return_remaining(r.rules, &child_context_1)
            if r.rules.length() > 0 {
                child_context_1.lowered_rules = ([css_ast::Rule]) { css_ast::Rule { loc: rule.loc, data: &css_ast::RSelector { selectors: context.parent_selectors, rules: r.rules } } }.extend(child_context_1.lowered_rules)
            }
            r.rules = child_context_1.lowered_rules
            context.lowered_rules = context.lowered_rules.appending(rule)
            return css_ast::Rule {}
        }
    }
    return rule
}

function substitute_ampersands_in_compound_selector(mutable sel: css_ast::CompoundSelector, replacement: css_ast::ComplexSelector, mutable results: [css_ast::CompoundSelector]) -> [css_ast::CompoundSelector] {
    if sel.has_nesting_selector {
        sel.has_nesting_selector = false
        let mutable single: css_ast::CompoundSelector = css_ast::CompoundSelector {}
        if (sel.combinator == 0) and ((replacement.selectors.length() == 1) or (results.length() == 0)) {
            let last = replacement.selectors.length() - 1
            results = results.extend(replacement.selectors[..<last])
            single = replacement.selectors[last]
            sel.combinator = single.combinator
        } else if replacement.selectors.length() == 1 {
            single = replacement.selectors[0]
        } else {
            single = css_ast::CompoundSelector { subclass_selectors: ([css_ast::SS]) { &css_ast::SSPseudoClass { name: "is", args: replacement.append_to_tokens_without_leading_combinator(nil) } } }
        }
        let mutable subclass_selector_prefix: [css_ast::SS] = nil
        if single.type_selector != nil {
            if sel.type_selector != nil {
                subclass_selector_prefix = subclass_selector_prefix.appending(&css_ast::SSPseudoClass { name: "is", args: sel.type_selector.append_to_tokens(nil) })
            }
            sel.type_selector = single.type_selector
        }
        subclass_selector_prefix = subclass_selector_prefix.extend(single.subclass_selectors)
        if subclass_selector_prefix.length() > 0 {
            sel.subclass_selectors = subclass_selector_prefix.extend(sel.subclass_selectors)
        }
    }
    for ss in sel.subclass_selectors {
        {
            let (mutable class, ok) = try_as<&css_ast::SSPseudoClass>(ss)
            if ok {
                class.args = substitute_ampersands_in_tokens(class.args, replacement)
            }
        }
    }
    return results.appending(sel)
}

function substitute_ampersands_in_tokens(tokens: [css_ast::Token], replacement: css_ast::ComplexSelector) -> [css_ast::Token] {
    let mutable found_ampersand = false
    for t in tokens {
        if t.children != nil {
            *t.children = substitute_ampersands_in_tokens(*t.children, replacement)
        }
        if t.kind == css_lexer::T_DELIM_AMPERSAND {
            found_ampersand = true
        }
    }
    if not found_ampersand {
        return tokens
    }
    let mutable results: [css_ast::Token] = nil
    let replacement_tokens = replacement.append_to_tokens_without_leading_combinator(nil)
    for t_1 in tokens {
        if t_1.kind != css_lexer::T_DELIM_AMPERSAND {
            results = results.appending(t_1)
            continue
        }
        let mutable insert = replacement_tokens
        if (results.length() > 0) and (insert.length() > 0) {
            {
                let first = insert[0]
                if (first.kind == css_lexer::T_IDENT) and ((first.whitespace & css_ast::WHITESPACE_BEFORE) == 0) {
                    {
                        let last = results[results.length() - 1]
                        if (last.whitespace & css_ast::WHITESPACE_AFTER) == 0 {
                            when last.kind is {
                                css_lexer::T_IDENT | css_lexer::T_OPEN_BRACKET | css_lexer::T_FUNCTION => {
                                    insert = ([css_ast::Token]) { css_ast::Token { kind: css_lexer::T_COLON, text: ":" }, css_ast::Token { kind: css_lexer::T_FUNCTION, text: "is", children: &replacement_tokens } }
                                }
                            }
                        }
                    }
                }
            }
        }
        results = results.extend(insert)
    }
    return results
}

// Turn the list of selectors into a single selector by wrapping lists
// without a single element with ":is(...)". Note that this may result
// in an empty ":is()" selector (which matches nothing).
function multiple_complex_selectors_to_single_complex_selector(selectors: [css_ast::ComplexSelector]) -> css_ast::ComplexSelector {
    if selectors.length() == 1 {
        return selectors[0]
    }
    let mutable tokens = ([css_ast::Token])::with_length(0)
    let mutable leading_combinator: uint8 = 0
    for (i, sel) in selectors {
        if i > 0 {
            tokens = tokens.appending(css_ast::Token { kind: css_lexer::T_COMMA, text: ",", whitespace: css_ast::WHITESPACE_AFTER })
        }
        leading_combinator = sel.selectors[0].combinator
        tokens = sel.append_to_tokens_without_leading_combinator(tokens)
    }
    return css_ast::ComplexSelector { selectors: ([css_ast::CompoundSelector]) { css_ast::CompoundSelector { combinator: leading_combinator, subclass_selectors: ([css_ast::SS]) { &css_ast::SSPseudoClass { name: "is", args: tokens } } } } }
}
