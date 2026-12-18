module css_parser

import "github.com/evanw/esbuild/internal/css_ast"
import "github.com/evanw/esbuild/internal/css_lexer"
import "github.com/evanw/esbuild/internal/logger"

function (p: &Parser).parse_selector_list(opts: ParseSelectorOpts) -> ([css_ast::ComplexSelector], boolean) {
    let mutable list: [css_ast::ComplexSelector] = nil
    _ = list
    let mutable ok: boolean = false
    _ = ok
    let (sel, good) = p.parse_complex_selector(opts)
    if not good {
        return (list, ok)
    }
    list = list.appending(sel)
    label 'skip:
    loop {
        p.eat(css_lexer::T_WHITESPACE)
        if not p.eat(css_lexer::T_COMMA) {
            break
        }
        p.eat(css_lexer::T_WHITESPACE)
        let (sel_1, good_1) = p.parse_complex_selector(opts)
        if not good_1 {
            return (list, ok)
        }
        if p.options.minify_syntax {
            for existing in list {
                if sel_1.equal(existing, nil) {
                    continue 'skip
                }
            }
        }
        list = list.appending(sel_1)
    }
    if p.options.minify_syntax {
        {
            let mutable i = 1
            while i < list.length() {
                if analyze_leading_ampersand(list[i], opts.is_declaration_context) != CANNOT_REMOVE_LEADING_AMPERSAND {
                    list[i].selectors = list[i].selectors[1..]
                }
                i += 1
            }
        }
        when analyze_leading_ampersand(list[0], opts.is_declaration_context) is {
            CAN_ALWAYS_REMOVE_LEADING_AMPERSAND => {
                list[0].selectors = list[0].selectors[1..]
            }
            CAN_REMOVE_LEADING_AMPERSAND_IF_NOT_FIRST => {
                {
                    let mutable i_1 = 1
                    while i_1 < list.length() {
                        {
                            let sel_2 = list[i_1].selectors[0]
                            if not sel_2.has_nesting_selector and ((sel_2.combinator != 0) or (sel_2.type_selector == nil)) {
                                list[0].selectors = list[0].selectors[1..]
                                (list[0], list[i_1]) = (list[i_1], list[0])
                                break
                            }
                        }
                        i_1 += 1
                    }
                }
            }
        }
    }
    ok = true
    return (list, ok)
}

type LeadingAmpersand = uint8

const CANNOT_REMOVE_LEADING_AMPERSAND: LeadingAmpersand = 0
const CAN_ALWAYS_REMOVE_LEADING_AMPERSAND: LeadingAmpersand = 1
const CAN_REMOVE_LEADING_AMPERSAND_IF_NOT_FIRST: LeadingAmpersand = 2

function analyze_leading_ampersand(sel: css_ast::ComplexSelector, is_declaration_context: boolean) -> LeadingAmpersand {
    if sel.selectors.length() > 1 {
        {
            let first = sel.selectors[0]
            if first.is_single_ampersand() {
                {
                    let second = sel.selectors[1]
                    if (second.combinator == 0) and second.has_nesting_selector {
                    } else if (second.combinator != 0) or (second.type_selector == nil) or not is_declaration_context {
                        return CAN_ALWAYS_REMOVE_LEADING_AMPERSAND
                    } else {
                        return CAN_REMOVE_LEADING_AMPERSAND_IF_NOT_FIRST
                    }
                }
            }
        }
    } else {
    }
    return CANNOT_REMOVE_LEADING_AMPERSAND
}

struct ParseSelectorOpts {
    is_declaration_context: boolean,
}

function (p: &Parser).parse_complex_selector(opts: ParseSelectorOpts) -> (css_ast::ComplexSelector, boolean) {
    let mutable result: css_ast::ComplexSelector = css_ast::ComplexSelector {}
    _ = result
    let mutable ok: boolean = false
    _ = ok
    let r = p.current().range
    let combinator = p.parse_combinator()
    if combinator != 0 {
        p.report_use_of_nesting(r, opts.is_declaration_context)
        p.eat(css_lexer::T_WHITESPACE)
    }
    let (mutable sel, good) = p.parse_compound_selector(opts)
    if not good {
        return (result, ok)
    }
    sel.combinator = combinator
    result.selectors = result.selectors.appending(sel)
    loop {
        p.eat(css_lexer::T_WHITESPACE)
        if p.peek(css_lexer::T_END_OF_FILE) or p.peek(css_lexer::T_COMMA) or p.peek(css_lexer::T_OPEN_BRACE) {
            break
        }
        let combinator_1 = p.parse_combinator()
        if combinator_1 != 0 {
            p.eat(css_lexer::T_WHITESPACE)
        }
        let (mutable sel_1, good_1) = p.parse_compound_selector(opts)
        if not good_1 {
            return (result, ok)
        }
        sel_1.combinator = combinator_1
        result.selectors = result.selectors.appending(sel_1)
    }
    ok = true
    return (result, ok)
}

function (p: &Parser).name_token() -> css_ast::NameToken {
    return css_ast::NameToken { kind: p.current().kind, text: p.decoded() }
}

function (p: &Parser).parse_compound_selector(opts: ParseSelectorOpts) -> (css_ast::CompoundSelector, boolean) {
    let mutable sel: css_ast::CompoundSelector = css_ast::CompoundSelector {}
    _ = sel
    let mutable ok: boolean = false
    _ = ok
    if p.peek(css_lexer::T_DELIM_AMPERSAND) {
        p.report_use_of_nesting(p.current().range, opts.is_declaration_context)
        sel.has_nesting_selector = true
        p.advance()
    }
    when p.current().kind is {
        css_lexer::T_DELIM_BAR | css_lexer::T_IDENT | css_lexer::T_DELIM_ASTERISK => {
            let mutable ns_name = css_ast::NamespacedName {}
            if not p.peek(css_lexer::T_DELIM_BAR) {
                ns_name.name = p.name_token()
                p.advance()
            } else {
                ns_name.name.kind = css_lexer::T_IDENT
            }
            if p.eat(css_lexer::T_DELIM_BAR) {
                if not p.peek(css_lexer::T_IDENT) and not p.peek(css_lexer::T_DELIM_ASTERISK) {
                    p.expect(css_lexer::T_IDENT)
                    return (sel, ok)
                }
                let prefix = ns_name.name
                ns_name.namespace_prefix = &prefix
                ns_name.name = p.name_token()
                p.advance()
            }
            sel.type_selector = &ns_name
        }
    }
    label 'subclass_selectors:
    loop {
        when p.current().kind is {
            css_lexer::T_HASH => {
                if (p.current().flags & css_lexer::IS_ID) == 0 {
                    break 'subclass_selectors
                }
                let name = p.decoded()
                sel.subclass_selectors = sel.subclass_selectors.appending(&css_ast::SSHash { name: name })
                p.advance()
            }
            css_lexer::T_DELIM_DOT => {
                p.advance()
                let name_1 = p.decoded()
                sel.subclass_selectors = sel.subclass_selectors.appending(&css_ast::SSClass { name: name_1 })
                p.expect(css_lexer::T_IDENT)
            }
            css_lexer::T_OPEN_BRACKET => {
                let (attr, good) = p.parse_attribute_selector()
                if not good {
                    return (sel, ok)
                }
                sel.subclass_selectors = sel.subclass_selectors.appending(&attr)
            }
            css_lexer::T_COLON => {
                if p.next().kind == css_lexer::T_COLON {
                    while p.current().kind == css_lexer::T_COLON {
                        let mutable is_element = p.next().kind == css_lexer::T_COLON
                        if is_element {
                            p.advance()
                        }
                        let mutable pseudo = p.parse_pseudo_class_selector()
                        if p.options.minify_syntax and is_element and (pseudo.args.length() == 0) {
                            when pseudo.name is {
                                "before" | "after" | "first-line" | "first-letter" => {
                                    is_element = false
                                }
                            }
                        }
                        pseudo.is_element = is_element
                        sel.subclass_selectors = sel.subclass_selectors.appending(&pseudo)
                    }
                    break 'subclass_selectors
                }
                let mutable pseudo_1 = p.parse_pseudo_class_selector()
                sel.subclass_selectors = sel.subclass_selectors.appending(&pseudo_1)
            }
            css_lexer::T_DELIM_AMPERSAND => {
                p.report_use_of_nesting(p.current().range, sel.has_nesting_selector)
                sel.has_nesting_selector = true
                p.advance()
            }
            _ => {
                break 'subclass_selectors
            }
        }
    }
    if not sel.has_nesting_selector and (sel.type_selector == nil) and (sel.subclass_selectors.length() == 0) {
        p.unexpected()
        return (sel, ok)
    }
    ok = true
    return (sel, ok)
}

function (p: &Parser).parse_attribute_selector() -> (css_ast::SSAttribute, boolean) {
    let mutable attr: css_ast::SSAttribute = css_ast::SSAttribute {}
    _ = attr
    let mutable ok: boolean = false
    _ = ok
    let matching_loc = p.current().range.loc
    p.advance()
    when p.current().kind is {
        css_lexer::T_DELIM_BAR | css_lexer::T_DELIM_ASTERISK => {
            if p.peek(css_lexer::T_DELIM_ASTERISK) {
                let prefix = p.name_token()
                p.advance()
                attr.namespaced_name.namespace_prefix = &prefix
            } else {
            }
            if not p.expect(css_lexer::T_DELIM_BAR) {
                return (attr, ok)
            }
            attr.namespaced_name.name = p.name_token()
            if not p.expect(css_lexer::T_IDENT) {
                return (attr, ok)
            }
        }
        _ => {
            attr.namespaced_name.name = p.name_token()
            if not p.expect(css_lexer::T_IDENT) {
                return (attr, ok)
            }
            if (p.next().kind != css_lexer::T_DELIM_EQUALS) and p.eat(css_lexer::T_DELIM_BAR) {
                let prefix_1 = attr.namespaced_name.name
                attr.namespaced_name.namespace_prefix = &prefix_1
                attr.namespaced_name.name = p.name_token()
                if not p.expect(css_lexer::T_IDENT) {
                    return (attr, ok)
                }
            }
        }
    }
    p.eat(css_lexer::T_WHITESPACE)
    if p.eat(css_lexer::T_DELIM_EQUALS) {
        attr.matcher_op = "="
    } else {
        when p.current().kind is {
            css_lexer::T_DELIM_TILDE => {
                attr.matcher_op = "~="
            }
            css_lexer::T_DELIM_BAR => {
                attr.matcher_op = "|="
            }
            css_lexer::T_DELIM_CARET => {
                attr.matcher_op = "^="
            }
            css_lexer::T_DELIM_DOLLAR => {
                attr.matcher_op = "$="
            }
            css_lexer::T_DELIM_ASTERISK => {
                attr.matcher_op = "*="
            }
        }
        if attr.matcher_op != "" {
            p.advance()
            p.expect(css_lexer::T_DELIM_EQUALS)
        }
    }
    if attr.matcher_op != "" {
        p.eat(css_lexer::T_WHITESPACE)
        if not p.peek(css_lexer::T_STRING) and not p.peek(css_lexer::T_IDENT) {
            p.unexpected()
        }
        attr.matcher_value = p.decoded()
        p.advance()
        p.eat(css_lexer::T_WHITESPACE)
        if p.peek(css_lexer::T_IDENT) {
            {
                let modifier = p.decoded()
                if modifier.length() == 1 {
                    {
                        let c = modifier[0]
                        if (c == 'i') or (c == 'I') or (c == 's') or (c == 'S') {
                            attr.matcher_modifier = c
                            p.advance()
                        }
                    }
                }
            }
        }
    }
    p.expect_with_matching_loc(css_lexer::T_CLOSE_BRACKET, matching_loc)
    ok = true
    return (attr, ok)
}

function (p: &Parser).parse_pseudo_class_selector() -> css_ast::SSPseudoClass {
    p.advance()
    if p.peek(css_lexer::T_FUNCTION) {
        let text = p.decoded()
        let matching_loc = logger::Loc { start: p.current().range.end() - 1 }
        p.advance()
        let args = p.convert_tokens(p.parse_any_value())
        p.expect_with_matching_loc(css_lexer::T_CLOSE_PAREN, matching_loc)
        return css_ast::SSPseudoClass { name: text, args: args }
    }
    let name = p.decoded()
    let mutable sel = css_ast::SSPseudoClass {}
    if p.expect(css_lexer::T_IDENT) {
        sel.name = name
    }
    return sel
}

function (mutable p: &Parser).parse_any_value() -> [css_lexer::Token] {
    p.stack = p.stack[..<0]
    let start = p.index
    label 'loop_:
    loop {
        when p.current().kind is {
            css_lexer::T_CLOSE_PAREN | css_lexer::T_CLOSE_BRACKET | css_lexer::T_CLOSE_BRACE => {
                let last = p.stack.length() - 1
                if (last < 0) or not p.peek(p.stack[last]) {
                    break 'loop_
                }
                p.stack = p.stack[..<last]
            }
            css_lexer::T_SEMICOLON | css_lexer::T_DELIM_EXCLAMATION => {
                if p.stack.length() == 0 {
                    break 'loop_
                }
            }
            css_lexer::T_OPEN_PAREN | css_lexer::T_FUNCTION => {
                p.stack = p.stack.appending(css_lexer::T_CLOSE_PAREN)
            }
            css_lexer::T_OPEN_BRACKET => {
                p.stack = p.stack.appending(css_lexer::T_CLOSE_BRACKET)
            }
            css_lexer::T_OPEN_BRACE => {
                p.stack = p.stack.appending(css_lexer::T_CLOSE_BRACE)
            }
            css_lexer::T_END_OF_FILE => {
                break 'loop_
            }
        }
        p.advance()
    }
    let tokens = p.tokens[start..<p.index]
    if tokens.length() == 0 {
        p.unexpected()
    }
    return tokens
}

function (p: &Parser).parse_combinator() -> uint8 {
    when p.current().kind is {
        css_lexer::T_DELIM_GREATER_THAN => {
            p.advance()
            return '>'
        }
        css_lexer::T_DELIM_PLUS => {
            p.advance()
            return '+'
        }
        css_lexer::T_DELIM_TILDE => {
            p.advance()
            return '~'
        }
        _ => {
            return 0
        }
    }
}
