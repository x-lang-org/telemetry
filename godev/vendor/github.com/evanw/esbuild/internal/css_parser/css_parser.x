module css_parser

import fmt
import strings
import "github.com/evanw/esbuild/internal/ast"
import "github.com/evanw/esbuild/internal/compat"
import "github.com/evanw/esbuild/internal/css_ast"
import "github.com/evanw/esbuild/internal/css_lexer"
import "github.com/evanw/esbuild/internal/logger"

struct Parser {
    log: logger::Log,
    source: logger::Source,
    tokens: [css_lexer::Token],
    legal_comments: [css_lexer::Comment],
    stack: [css_lexer::T],
    import_records: [ast::ImportRecord],
    tracker: logger::LineColumnTracker,
    index: integer,
    end: integer,
    legal_comment_index: integer,
    prev_error: logger::Loc,
    options: Options,
    should_lower_nesting: boolean,
}

export struct Options {
    export original_target_env: string `json:"OriginalTargetEnv" xml:"OriginalTargetEnv,xdefault"`,
    export unsupported_css_features: compat::CSSFeature `json:"UnsupportedCSSFeatures" xml:"UnsupportedCSSFeatures,xdefault"`,
    export minify_syntax: boolean `json:"MinifySyntax" xml:"MinifySyntax,xdefault"`,
    export minify_whitespace: boolean `json:"MinifyWhitespace" xml:"MinifyWhitespace,xdefault"`,
}

export function parse(log: logger::Log, source: logger::Source, options: Options) -> css_ast::AST {
    let result = css_lexer::tokenize(log, source)
    let mutable p = Parser { log: log, source: source, tracker: logger::make_line_column_tracker(&source), options: options, tokens: result.tokens, legal_comments: result.legal_comments, prev_error: logger::Loc { start: -1 } }
    p.end = p.tokens.length()
    let rules = p.parse_list_of_rules(RuleContext { is_top_level: true, parse_selectors: true })
    p.expect(css_lexer::T_END_OF_FILE)
    return css_ast::AST { rules: rules, import_records: p.import_records, approximate_line_count: result.approximate_line_count, source_map_comment: result.source_map_comment }
}

function (mutable p: &Parser).advance() {
    if p.index < p.end {
        p.index += 1
    }
}

function (p: &Parser).at(index: integer) -> css_lexer::Token {
    if index < p.end {
        return p.tokens[index]
    }
    if p.end < p.tokens.length() {
        return css_lexer::Token { kind: css_lexer::T_END_OF_FILE, range: logger::Range { loc: p.tokens[p.end].range.loc } }
    }
    return css_lexer::Token { kind: css_lexer::T_END_OF_FILE, range: logger::Range { loc: logger::Loc { start: (p.source.contents.length() as int32) } } }
}

function (p: &Parser).current() -> css_lexer::Token {
    return p.at(p.index)
}

function (p: &Parser).next() -> css_lexer::Token {
    return p.at(p.index + 1)
}

function (p: &Parser).raw() -> string {
    let t = p.current()
    return p.source.contents[t.range.loc.start..<t.range.end()]
}

function (p: &Parser).decoded() -> string {
    return p.current().decoded_text(p.source.contents)
}

function (p: &Parser).peek(kind: css_lexer::T) -> boolean {
    return kind == p.current().kind
}

function (p: &Parser).eat(kind: css_lexer::T) -> boolean {
    if p.peek(kind) {
        p.advance()
        return true
    }
    return false
}

function (p: &Parser).expect(kind: css_lexer::T) -> boolean {
    return p.expect_with_matching_loc(kind, logger::Loc { start: -1 })
}

function (mutable p: &Parser).expect_with_matching_loc(kind: css_lexer::T, matching_loc: logger::Loc) -> boolean {
    if p.eat(kind) {
        return true
    }
    let mutable t = p.current()
    if (t.flags & css_lexer::DID_WARN_ABOUT_SINGLE_LINE_COMMENT) != 0 {
        return false
    }
    let mutable text: string = ""
    let mutable suggestion: string = ""
    let mutable notes: [logger::MsgData] = nil
    let expected = kind.string()
    if strings::has_prefix(expected, "\"") and strings::has_suffix(expected, "\"") {
        suggestion = expected[1..<expected.length() - 1]
    }
    if ((kind == css_lexer::T_SEMICOLON) or (kind == css_lexer::T_COLON)) and (p.index > 0) and (p.at(p.index - 1).kind == css_lexer::T_WHITESPACE) {
        text = fmt::sprintf("Expected %s", expected)
        t = p.at(p.index - 1)
    } else if ((kind == css_lexer::T_CLOSE_BRACE) or (kind == css_lexer::T_CLOSE_BRACKET) or (kind == css_lexer::T_CLOSE_PAREN)) and (matching_loc.start != -1) and (((matching_loc.start as integer) + 1) <= p.source.contents.length()) {
        let c = p.source.contents[matching_loc.start..<matching_loc.start + 1]
        text = fmt::sprintf("Expected %s to go with %q", expected, c)
        notes = notes.appending(p.tracker.msg_data(logger::Range { loc: matching_loc, len: 1 }, fmt::sprintf("The unbalanced %q is here:", c)))
    } else {
        when t.kind is {
            css_lexer::T_END_OF_FILE | css_lexer::T_WHITESPACE => {
                text = fmt::sprintf("Expected %s but found %s", expected, t.kind.string())
                t.range.len = 0
            }
            css_lexer::T_BAD_URL | css_lexer::T_UNTERMINATED_STRING => {
                text = fmt::sprintf("Expected %s but found %s", expected, t.kind.string())
            }
            _ => {
                text = fmt::sprintf("Expected %s but found %q", expected, p.raw())
            }
        }
    }
    if t.range.loc.start > p.prev_error.start {
        let mutable data = p.tracker.msg_data(t.range, text)
        data.location.suggestion = suggestion
        p.log.add_msg_id(logger::MSG_ID_CSS_CSS_SYNTAX_ERROR, logger::Msg { kind: logger::WARNING, data: data, notes: notes })
        p.prev_error = t.range.loc
    }
    return false
}

function (mutable p: &Parser).unexpected() {
    {
        let mutable t = p.current()
        if (t.range.loc.start > p.prev_error.start) and ((t.flags & css_lexer::DID_WARN_ABOUT_SINGLE_LINE_COMMENT) == 0) {
            let mutable text: string = ""
            when t.kind is {
                css_lexer::T_END_OF_FILE | css_lexer::T_WHITESPACE => {
                    text = fmt::sprintf("Unexpected %s", t.kind.string())
                    t.range.len = 0
                }
                css_lexer::T_BAD_URL | css_lexer::T_UNTERMINATED_STRING => {
                    text = fmt::sprintf("Unexpected %s", t.kind.string())
                }
                _ => {
                    text = fmt::sprintf("Unexpected %q", p.raw())
                }
            }
            p.log.add_id(logger::MSG_ID_CSS_CSS_SYNTAX_ERROR, logger::WARNING, &p.tracker, t.range, text)
            p.prev_error = t.range.loc
        }
    }
}

struct RuleContext {
    is_top_level: boolean,
    parse_selectors: boolean,
}

function (mutable p: &Parser).parse_list_of_rules(context: RuleContext) -> [css_ast::Rule] {
    let mutable at_rule_context = AtRuleContext {}
    if context.is_top_level {
        at_rule_context.charset_validity = AT_RULE_VALID
        at_rule_context.import_validity = AT_RULE_VALID
        at_rule_context.is_top_level = true
    }
    let mutable rules = ([css_ast::Rule])::with_length(0)
    let mutable did_find_at_import = false
    label 'loop_:
    loop {
        if context.is_top_level {
            p.should_lower_nesting = false
        }
        while p.legal_comment_index < p.legal_comments.length() {
            let comment = p.legal_comments[p.legal_comment_index]
            if comment.token_index_after > (p.index as uint32) {
                break
            }
            if comment.token_index_after == (p.index as uint32) {
                rules = rules.appending(css_ast::Rule { loc: comment.loc, data: &css_ast::RComment { text: comment.text } })
            }
            p.legal_comment_index += 1
        }
        when p.current().kind is {
            css_lexer::T_END_OF_FILE => {
                break 'loop_
            }
            css_lexer::T_CLOSE_BRACE => {
                if not context.is_top_level {
                    break 'loop_
                }
            }
            css_lexer::T_WHITESPACE => {
                p.advance()
                continue
            }
            css_lexer::T_AT_KEYWORD => {
                let mutable rule = p.parse_at_rule(at_rule_context)
                if context.is_top_level {
                    when rule.data is {
                        &css_ast::RAtCharset => {
                        }
                        &css_ast::RAtImport => {
                            did_find_at_import = true
                            if at_rule_context.charset_validity == AT_RULE_VALID {
                                at_rule_context.after_loc = rule.loc
                                at_rule_context.charset_validity = AT_RULE_INVALID_AFTER
                            }
                        }
                        &css_ast::RAtLayer as r => {
                            if at_rule_context.charset_validity == AT_RULE_VALID {
                                at_rule_context.after_loc = rule.loc
                                at_rule_context.charset_validity = AT_RULE_INVALID_AFTER
                            }
                            if (at_rule_context.import_validity == AT_RULE_VALID) and ((r.rules != nil) or did_find_at_import) {
                                at_rule_context.after_loc = rule.loc
                                at_rule_context.charset_validity = AT_RULE_INVALID_AFTER
                                at_rule_context.import_validity = AT_RULE_INVALID_AFTER
                            }
                        }
                        _ => {
                            if at_rule_context.import_validity == AT_RULE_VALID {
                                at_rule_context.after_loc = rule.loc
                                at_rule_context.charset_validity = AT_RULE_INVALID_AFTER
                                at_rule_context.import_validity = AT_RULE_INVALID_AFTER
                            }
                        }
                    }
                }
                if context.is_top_level and p.should_lower_nesting {
                    rules = lower_nesting_in_rule(rule, rules)
                } else {
                    rules = rules.appending(rule)
                }
                continue
            }
            css_lexer::TCDO | css_lexer::TCDC => {
                if context.is_top_level {
                    p.advance()
                    continue
                }
            }
        }
        if at_rule_context.import_validity == AT_RULE_VALID {
            at_rule_context.after_loc = p.current().range.loc
            at_rule_context.charset_validity = AT_RULE_INVALID_AFTER
            at_rule_context.import_validity = AT_RULE_INVALID_AFTER
        }
        let mutable rule_1: css_ast::Rule = css_ast::Rule {}
        if context.parse_selectors {
            rule_1 = p.parse_selector_rule_from(p.index, context.is_top_level, ParseSelectorOpts {})
        } else {
            rule_1 = p.parse_qualified_rule_from(p.index, ParseQualifiedRuleOpts { is_top_level: context.is_top_level })
        }
        if context.is_top_level and p.should_lower_nesting {
            rules = lower_nesting_in_rule(rule_1, rules)
        } else {
            rules = rules.appending(rule_1)
        }
    }
    if p.options.minify_syntax {
        rules = p.mangle_rules(rules, context.is_top_level)
    }
    return rules
}

struct ListOfDeclarationsOpts {
    can_inline_no_op_nesting: boolean,
}

function (p: &Parser).parse_list_of_declarations(opts: ListOfDeclarationsOpts) -> [css_ast::Rule] {
    let mutable list: [css_ast::Rule] = nil
    _ = list
    list = ([css_ast::Rule])::with_length(0)
    let mutable found_nesting = false
    loop {
        when p.current().kind is {
            css_lexer::T_WHITESPACE | css_lexer::T_SEMICOLON => {
                p.advance()
            }
            css_lexer::T_END_OF_FILE | css_lexer::T_CLOSE_BRACE => {
                list = p.process_declarations(list)
                if p.options.minify_syntax {
                    list = p.mangle_rules(list, false)
                    if opts.can_inline_no_op_nesting {
                        if found_nesting {
                            let mutable inline_decls: [css_ast::Rule] = nil
                            let mutable n = 0
                            for rule in list {
                                {
                                    let (rule_1, ok) = try_as<&css_ast::RSelector>(rule.data)
                                    if ok and (rule_1.selectors.length() == 1) {
                                        {
                                            let sel = rule_1.selectors[0]
                                            if (sel.selectors.length() == 1) and sel.selectors[0].is_single_ampersand() {
                                                inline_decls = inline_decls.extend(rule_1.rules)
                                                continue
                                            }
                                        }
                                    }
                                }
                                list[n] = rule
                                n += 1
                            }
                            list = list[..<n].extend(inline_decls)
                        }
                    } else {
                    }
                }
                return list
            }
            css_lexer::T_AT_KEYWORD => {
                p.report_use_of_nesting(p.current().range, false)
                list = list.appending(p.parse_at_rule(AtRuleContext { is_declaration_list: true, can_inline_no_op_nesting: opts.can_inline_no_op_nesting }))
            }
            css_lexer::T_DELIM_AMPERSAND | css_lexer::T_DELIM_DOT | css_lexer::T_HASH | css_lexer::T_COLON | css_lexer::T_OPEN_BRACKET | css_lexer::T_DELIM_ASTERISK | css_lexer::T_DELIM_BAR | css_lexer::T_DELIM_PLUS | css_lexer::T_DELIM_GREATER_THAN | css_lexer::T_DELIM_TILDE => {
                p.report_use_of_nesting(p.current().range, false)
                list = list.appending(p.parse_selector_rule_from(p.index, false, ParseSelectorOpts { is_declaration_context: true }))
                found_nesting = true
            }
            _ => {
                list = list.appending(p.parse_declaration())
            }
        }
    }
}

function (p: &Parser).mangle_rules(mutable rules: [css_ast::Rule], is_top_level: boolean) -> [css_ast::Rule] {
    struct HashEntry_1 {
        indices: [uint32],
    }
    let mutable prev_non_comment: css_ast::R = nil
    let mutable n = 0
    for rule in rules {
        let mutable next_non_comment = rule.data
        when rule.data is {
            &css_ast::RAtKeyframes => {
            }
            &css_ast::RAtLayer as r => {
                if (r.rules.length() == 0) and (r.names.length() > 0) {
                    r.rules = nil
                } else if (r.rules.length() == 1) and (r.names.length() == 1) {
                    {
                        let (r2, ok) = try_as<&css_ast::RAtLayer>(r.rules[0].data)
                        if ok and (r2.names.length() == 1) {
                            r.names[0] = r.names[0].extend(r2.names[0])
                            r.rules = r2.rules
                        }
                    }
                }
            }
            &css_ast::RKnownAt as r => {
                if (r.rules.length() == 0) and at_known_rule_can_be_removed_if_empty[r.at_token] {
                    continue
                }
            }
            &css_ast::RSelector as r => {
                if r.rules.length() == 0 {
                    continue
                }
                if prev_non_comment != nil {
                    {
                        let (mutable r_1, ok_1) = try_as<&css_ast::RSelector>(rule.data)
                        if ok_1 {
                            {
                                let (mutable prev, ok_2) = try_as<&css_ast::RSelector>(prev_non_comment)
                                if ok_2 and css_ast::rules_equal(r_1.rules, prev.rules, nil) and is_safe_selectors(r_1.selectors) and is_safe_selectors(prev.selectors) {
                                    label 'next_selector:
                                    for sel in r_1.selectors {
                                        for prev_sel in prev.selectors {
                                            if sel.equal(prev_sel, nil) {
                                                continue 'next_selector
                                            }
                                        }
                                        prev.selectors = prev.selectors.appending(sel)
                                    }
                                    continue
                                }
                            }
                        }
                    }
                }
            }
            &css_ast::RComment => {
                next_non_comment = nil
            }
        }
        if next_non_comment != nil {
            prev_non_comment = next_non_comment
        }
        rules[n] = rule
        n += 1
    }
    rules = rules[..<n]
    if not is_top_level {
        let remover = make_duplicate_rule_mangler()
        rules = remover.remove_duplicate_rules_in_place(rules, p.import_records)
    }
    return rules
}

struct RuleEntry {
    data: css_ast::R,
    call_counter: uint32,
}

struct HashEntry {
    rules: [RuleEntry],
}

export struct DuplicateRuleRemover {
    entries: {uint32: HashEntry},
    calls: [[ast::ImportRecord]],
    check: css_ast::CrossFileEqualityCheck,
}

export function make_duplicate_rule_mangler() -> DuplicateRuleRemover {
    return DuplicateRuleRemover { entries: ({uint32: HashEntry})::new() }
}

export function (mutable remover: &DuplicateRuleRemover).remove_duplicate_rules_in_place(mutable rules: [css_ast::Rule], import_records: [ast::ImportRecord]) -> [css_ast::Rule] {
    let call_counter = (remover.calls.length() as uint32)
    remover.calls = remover.calls.appending(import_records)
    let n = rules.length()
    let mutable start = n
    {
        let mutable i = n - 1
        label 'skip_rule:
        while i >= 0 {
            let rule = rules[i]
            {
                let (hash, ok) = rule.data.hash()
                if ok {
                    let mutable entry = remover.entries[hash]
                    for current in entry.rules {
                        let mutable check: &css_ast::CrossFileEqualityCheck = nil
                        if current.call_counter != call_counter {
                            check = &remover.check
                            check.import_records_a = import_records
                            check.import_records_b = remover.calls[current.call_counter]
                        }
                        if rule.data.equal(current.data, check) {
                            i -= 1
                            continue 'skip_rule
                        }
                    }
                    entry.rules = entry.rules.appending(RuleEntry { data: rule.data, call_counter: call_counter })
                    remover.entries[hash] = entry
                }
            }
            start -= 1
            rules[start] = rule
            i -= 1
        }
    }
    return rules[start..]
}

// Reference: https://developer.mozilla.org/en-US/docs/Web/HTML/Element
let non_deprecated_elements_supported_by_ie7 = ({string: boolean}) { "a": true, "abbr": true, "address": true, "area": true, "b": true, "base": true, "blockquote": true, "body": true, "br": true, "button": true, "caption": true, "cite": true, "code": true, "col": true, "colgroup": true, "dd": true, "del": true, "dfn": true, "div": true, "dl": true, "dt": true, "em": true, "embed": true, "fieldset": true, "form": true, "h1": true, "h2": true, "h3": true, "h4": true, "h5": true, "h6": true, "head": true, "hr": true, "html": true, "i": true, "iframe": true, "img": true, "input": true, "ins": true, "kbd": true, "label": true, "legend": true, "li": true, "link": true, "map": true, "menu": true, "meta": true, "noscript": true, "object": true, "ol": true, "optgroup": true, "option": true, "p": true, "param": true, "pre": true, "q": true, "ruby": true, "s": true, "samp": true, "script": true, "select": true, "small": true, "span": true, "strong": true, "style": true, "sub": true, "sup": true, "table": true, "tbody": true, "td": true, "textarea": true, "tfoot": true, "th": true, "thead": true, "title": true, "tr": true, "u": true, "ul": true, "var": true }

// This only returns true if all of these selectors are considered "safe" which
// means that they are very likely to work in any browser a user might reasonably
// be using. We do NOT want to merge adjacent qualified rules with the same body
// if any of the selectors are unsafe, since then browsers which don't support
// that particular feature would ignore the entire merged qualified rule:
//
//	Input:
//	  a { color: red }
//	  b { color: red }
//	  input::-moz-placeholder { color: red }
//
//	Valid output:
//	  a, b { color: red }
//	  input::-moz-placeholder { color: red }
//
//	Invalid output:
//	  a, b, input::-moz-placeholder { color: red }
//
// This considers IE 7 and above to be a browser that a user could possibly use.
// Versions of IE less than 6 are not considered.
function is_safe_selectors(complex_selectors: [css_ast::ComplexSelector]) -> boolean {
    for complex_1 in complex_selectors {
        for compound in complex_1.selectors {
            if compound.has_nesting_selector {
                return false
            }
            if compound.combinator != 0 {
                return false
            }
            if compound.type_selector != nil {
                if compound.type_selector.namespace_prefix != nil {
                    return false
                }
                if (compound.type_selector.name.kind == css_lexer::T_IDENT) and not non_deprecated_elements_supported_by_ie7[compound.type_selector.name.text] {
                    return false
                }
            }
            for ss in compound.subclass_selectors {
                when ss is {
                    &css_ast::SSAttribute as s => {
                        if s.matcher_modifier != 0 {
                            return false
                        }
                    }
                    &css_ast::SSPseudoClass as s => {
                        if (s.args == nil) and not s.is_element {
                            when s.name is {
                                "active" | "first-child" | "hover" | "link" | "visited" => {
                                    continue
                                }
                            }
                        }
                        return false
                    }
                }
            }
        }
    }
    return true
}

function (p: &Parser).parse_url_or_string() -> (string, logger::Range, boolean) {
    let mutable t = p.current()
    when t.kind is {
        css_lexer::T_STRING => {
            let text = p.decoded()
            p.advance()
            return (text, t.range, true)
        }
        css_lexer::TURL => {
            let text_1 = p.decoded()
            p.advance()
            return (text_1, t.range, true)
        }
        css_lexer::T_FUNCTION => {
            if p.decoded() == "url" {
                let matching_loc = logger::Loc { start: p.current().range.end() - 1 }
                p.advance()
                t = p.current()
                let text_2 = p.decoded()
                if p.expect(css_lexer::T_STRING) and p.expect_with_matching_loc(css_lexer::T_CLOSE_PAREN, matching_loc) {
                    return (text_2, t.range, true)
                }
            }
        }
    }
    return ("", logger::Range {}, false)
}

function (p: &Parser).expect_url_or_string() -> (string, logger::Range, boolean) {
    let mutable url: string = ""
    _ = url
    let mutable r: logger::Range = logger::Range {}
    _ = r
    let mutable ok: boolean = false
    _ = ok
    (url, r, ok) = p.parse_url_or_string()
    if not ok {
        p.expect(css_lexer::TURL)
    }
    return (url, r, ok)
}

type AtRuleKind = uint8

const AT_RULE_UNKNOWN: AtRuleKind = 0
const AT_RULE_DECLARATIONS: AtRuleKind = 1
const AT_RULE_INHERIT_CONTEXT: AtRuleKind = 2
const AT_RULE_QUALIFIED_OR_EMPTY: AtRuleKind = 3
const AT_RULE_EMPTY: AtRuleKind = 4

let special_at_rules = ({string: AtRuleKind}) { "media": AT_RULE_INHERIT_CONTEXT, "supports": AT_RULE_INHERIT_CONTEXT, "font-face": AT_RULE_DECLARATIONS, "page": AT_RULE_DECLARATIONS, "bottom-center": AT_RULE_DECLARATIONS, "bottom-left-corner": AT_RULE_DECLARATIONS, "bottom-left": AT_RULE_DECLARATIONS, "bottom-right-corner": AT_RULE_DECLARATIONS, "bottom-right": AT_RULE_DECLARATIONS, "left-bottom": AT_RULE_DECLARATIONS, "left-middle": AT_RULE_DECLARATIONS, "left-top": AT_RULE_DECLARATIONS, "right-bottom": AT_RULE_DECLARATIONS, "right-middle": AT_RULE_DECLARATIONS, "right-top": AT_RULE_DECLARATIONS, "top-center": AT_RULE_DECLARATIONS, "top-left-corner": AT_RULE_DECLARATIONS, "top-left": AT_RULE_DECLARATIONS, "top-right-corner": AT_RULE_DECLARATIONS, "top-right": AT_RULE_DECLARATIONS, "viewport": AT_RULE_DECLARATIONS, "-ms-viewport": AT_RULE_DECLARATIONS, "document": AT_RULE_INHERIT_CONTEXT, "-moz-document": AT_RULE_INHERIT_CONTEXT, "layer": AT_RULE_QUALIFIED_OR_EMPTY, "scope": AT_RULE_INHERIT_CONTEXT, "font-palette-values": AT_RULE_DECLARATIONS, "counter-style": AT_RULE_DECLARATIONS, "font-feature-values": AT_RULE_DECLARATIONS, "annotation": AT_RULE_DECLARATIONS, "character-variant": AT_RULE_DECLARATIONS, "historical-forms": AT_RULE_DECLARATIONS, "ornaments": AT_RULE_DECLARATIONS, "styleset": AT_RULE_DECLARATIONS, "stylistic": AT_RULE_DECLARATIONS, "swash": AT_RULE_DECLARATIONS, "container": AT_RULE_INHERIT_CONTEXT }

let at_known_rule_can_be_removed_if_empty = ({string: boolean}) { "media": true, "supports": true, "font-face": true, "page": true, "bottom-center": true, "bottom-left-corner": true, "bottom-left": true, "bottom-right-corner": true, "bottom-right": true, "left-bottom": true, "left-middle": true, "left-top": true, "right-bottom": true, "right-middle": true, "right-top": true, "top-center": true, "top-left-corner": true, "top-left": true, "top-right-corner": true, "top-right": true, "scope": true, "font-palette-values": true, "container": true }

type AtRuleValidity = uint8

const AT_RULE_INVALID: AtRuleValidity = 0
const AT_RULE_VALID: AtRuleValidity = 1
const AT_RULE_INVALID_AFTER: AtRuleValidity = 2

struct AtRuleContext {
    after_loc: logger::Loc,
    charset_validity: AtRuleValidity,
    import_validity: AtRuleValidity,
    can_inline_no_op_nesting: boolean,
    is_declaration_list: boolean,
    is_top_level: boolean,
}

function (mutable p: &Parser).parse_at_rule(context: AtRuleContext) -> css_ast::Rule {
    let at_token = p.decoded()
    let at_range = p.current().range
    let mutable kind = special_at_rules[at_token]
    p.advance()
    let prelude_start = p.index
    label 'abort_rule_parser:
    when at_token is {
        "charset" => {
            when context.charset_validity is {
                AT_RULE_INVALID => {
                    p.log.add_id(logger::MSG_ID_CSS_INVALID_AT_CHARSET, logger::WARNING, &p.tracker, at_range, "\"@charset\" must be the first rule in the file")
                }
                AT_RULE_INVALID_AFTER => {
                    p.log.add_id_with_notes(logger::MSG_ID_CSS_INVALID_AT_CHARSET, logger::WARNING, &p.tracker, at_range, "\"@charset\" must be the first rule in the file", ([logger::MsgData]) { p.tracker.msg_data(logger::Range { loc: context.after_loc }, "This rule cannot come before a \"@charset\" rule") })
                }
                AT_RULE_VALID => {
                    kind = AT_RULE_EMPTY
                    p.expect(css_lexer::T_WHITESPACE)
                    if p.peek(css_lexer::T_STRING) {
                        let encoding = p.decoded()
                        if not strings::equal_fold(encoding, "UTF-8") {
                            p.log.add_id(logger::MSG_ID_CSS_UNSUPPORTED_AT_CHARSET, logger::WARNING, &p.tracker, p.current().range, fmt::sprintf("\"UTF-8\" will be used instead of unsupported charset %q", encoding))
                        }
                        p.advance()
                        p.expect(css_lexer::T_SEMICOLON)
                        return css_ast::Rule { loc: at_range.loc, data: &css_ast::RAtCharset { encoding: encoding } }
                    }
                    p.expect(css_lexer::T_STRING)
                }
            }
        }
        "import" => {
            when context.import_validity is {
                AT_RULE_INVALID => {
                    p.log.add_id(logger::MSG_ID_CSS_INVALID_AT_IMPORT, logger::WARNING, &p.tracker, at_range, "\"@import\" is only valid at the top level")
                }
                AT_RULE_INVALID_AFTER => {
                    p.log.add_id_with_notes(logger::MSG_ID_CSS_INVALID_AT_IMPORT, logger::WARNING, &p.tracker, at_range, "All \"@import\" rules must come first", ([logger::MsgData]) { p.tracker.msg_data(logger::Range { loc: context.after_loc }, "This rule cannot come before an \"@import\" rule") })
                }
                AT_RULE_VALID => {
                    kind = AT_RULE_EMPTY
                    p.eat(css_lexer::T_WHITESPACE)
                    {
                        let (path, r, ok) = p.expect_url_or_string()
                        if ok {
                            let import_conditions_start = p.index
                            loop {
                                {
                                    let mutable kind_1 = p.current().kind
                                    if (kind_1 == css_lexer::T_SEMICOLON) or (kind_1 == css_lexer::T_OPEN_BRACE) or (kind_1 == css_lexer::T_CLOSE_BRACE) or (kind_1 == css_lexer::T_END_OF_FILE) {
                                        break
                                    }
                                }
                                p.parse_component_value()
                            }
                            if p.current().kind == css_lexer::T_OPEN_BRACE {
                                break
                            }
                            let mutable import_conditions = p.convert_tokens(p.tokens[import_conditions_start..<p.index])
                            let mutable kind_2 = ast::IMPORT_AT
                            if import_conditions.length() > 0 {
                                kind_2 = ast::IMPORT_AT_CONDITIONAL
                                if p.options.minify_whitespace {
                                    import_conditions[0].whitespace &= ~css_ast::WHITESPACE_BEFORE
                                } else {
                                    import_conditions[0].whitespace |= css_ast::WHITESPACE_BEFORE
                                }
                            }
                            p.expect(css_lexer::T_SEMICOLON)
                            let import_record_index = (p.import_records.length() as uint32)
                            p.import_records = p.import_records.appending(ast::ImportRecord { kind: kind_2, path: logger::Path { text: path }, range: r })
                            return css_ast::Rule { loc: at_range.loc, data: &css_ast::RAtImport { import_record_index: import_record_index, import_conditions: import_conditions } }
                        }
                    }
                }
            }
        }
        "keyframes" | "-webkit-keyframes" | "-moz-keyframes" | "-ms-keyframes" | "-o-keyframes" => {
            p.eat(css_lexer::T_WHITESPACE)
            let mutable name: string = ""
            if p.peek(css_lexer::T_IDENT) {
                name = p.decoded()
                p.advance()
            } else if p.eat(css_lexer::T_STRING) {
                break
            } else if not p.expect(css_lexer::T_IDENT) {
                break
            }
            p.eat(css_lexer::T_WHITESPACE)
            let block_start = p.index
            let matching_loc = p.current().range.loc
            if p.expect(css_lexer::T_OPEN_BRACE) {
                let mutable blocks: [css_ast::KeyframeBlock] = nil
                label 'bad_syntax:
                loop {
                    when p.current().kind is {
                        css_lexer::T_WHITESPACE => {
                            p.advance()
                            continue
                        }
                        css_lexer::T_CLOSE_BRACE => {
                            p.advance()
                            return css_ast::Rule { loc: at_range.loc, data: &css_ast::RAtKeyframes { at_token: at_token, name: name, blocks: blocks } }
                        }
                        css_lexer::T_END_OF_FILE => {
                            break 'bad_syntax
                        }
                        css_lexer::T_OPEN_BRACE => {
                            p.expect(css_lexer::T_PERCENTAGE)
                            break 'bad_syntax
                        }
                        _ => {
                            let mutable selectors: [string] = nil
                            label 'selectors:
                            loop {
                                let t = p.current()
                                when t.kind is {
                                    css_lexer::T_WHITESPACE => {
                                        p.advance()
                                        continue
                                    }
                                    css_lexer::T_OPEN_BRACE => {
                                        let block_matching_loc = p.current().range.loc
                                        p.advance()
                                        let mutable rules = p.parse_list_of_declarations(ListOfDeclarationsOpts {})
                                        p.expect_with_matching_loc(css_lexer::T_CLOSE_BRACE, block_matching_loc)
                                        if not p.options.minify_syntax or (rules.length() > 0) {
                                            blocks = blocks.appending(css_ast::KeyframeBlock { selectors: selectors, rules: rules })
                                        }
                                        break 'selectors
                                    }
                                    css_lexer::T_CLOSE_BRACE | css_lexer::T_END_OF_FILE => {
                                        p.expect(css_lexer::T_OPEN_BRACE)
                                        break 'bad_syntax
                                    }
                                    css_lexer::T_IDENT | css_lexer::T_PERCENTAGE => {
                                        let mutable text = p.decoded()
                                        if t.kind == css_lexer::T_IDENT {
                                            if text == "from" {
                                                if p.options.minify_syntax {
                                                    text = "0%"
                                                }
                                            } else if text != "to" {
                                                p.expect(css_lexer::T_PERCENTAGE)
                                            }
                                        } else if p.options.minify_syntax and (text == "100%") {
                                            text = "to"
                                        }
                                        selectors = selectors.appending(text)
                                        p.advance()
                                        p.eat(css_lexer::T_WHITESPACE)
                                        if p.eat(css_lexer::T_COMMA) {
                                            p.eat(css_lexer::T_WHITESPACE)
                                            {
                                                let k = p.current().kind
                                                if (k != css_lexer::T_IDENT) and (k != css_lexer::T_PERCENTAGE) {
                                                    p.expect(css_lexer::T_PERCENTAGE)
                                                    break 'bad_syntax
                                                }
                                            }
                                        } else {
                                            {
                                                let k_1 = p.current().kind
                                                if (k_1 != css_lexer::T_OPEN_BRACE) and (k_1 != css_lexer::T_CLOSE_BRACE) and (k_1 != css_lexer::T_END_OF_FILE) {
                                                    p.expect(css_lexer::T_COMMA)
                                                    break 'bad_syntax
                                                }
                                            }
                                        }
                                    }
                                    _ => {
                                        p.expect(css_lexer::T_PERCENTAGE)
                                        break 'bad_syntax
                                    }
                                }
                            }
                        }
                    }
                }
                while not p.peek(css_lexer::T_CLOSE_BRACE) and not p.peek(css_lexer::T_END_OF_FILE) {
                    p.parse_component_value()
                }
                p.expect_with_matching_loc(css_lexer::T_CLOSE_BRACE, matching_loc)
                let prelude = p.convert_tokens(p.tokens[prelude_start..<block_start])
                let (block, _) = p.convert_tokens_helper(p.tokens[block_start..<p.index], css_lexer::T_END_OF_FILE, ConvertTokensOpts { allow_imports: true })
                return css_ast::Rule { loc: at_range.loc, data: &css_ast::RUnknownAt { at_token: at_token, prelude: prelude, block: block } }
            }
        }
        "layer" => {
            let mutable names: [[string]] = nil
            p.eat(css_lexer::T_WHITESPACE)
            if p.peek(css_lexer::T_IDENT) {
                loop {
                    let (ident, ok_1) = p.expect_valid_layer_name_ident()
                    if not ok_1 {
                        break 'abort_rule_parser
                    }
                    let mutable name_1 = ([string]) { ident }
                    loop {
                        p.eat(css_lexer::T_WHITESPACE)
                        if not p.eat(css_lexer::T_DELIM_DOT) {
                            break
                        }
                        p.eat(css_lexer::T_WHITESPACE)
                        let (ident_1, ok_2) = p.expect_valid_layer_name_ident()
                        if not ok_2 {
                            break 'abort_rule_parser
                        }
                        name_1 = name_1.appending(ident_1)
                    }
                    names = names.appending(name_1)
                    p.eat(css_lexer::T_WHITESPACE)
                    if not p.eat(css_lexer::T_COMMA) {
                        break
                    }
                    p.eat(css_lexer::T_WHITESPACE)
                }
            }
            let matching_loc_1 = p.current().range.loc
            if (names.length() <= 1) and p.eat(css_lexer::T_OPEN_BRACE) {
                let mutable rules_1: [css_ast::Rule] = nil
                if context.is_declaration_list {
                    rules_1 = p.parse_list_of_declarations(ListOfDeclarationsOpts { can_inline_no_op_nesting: context.can_inline_no_op_nesting })
                } else {
                    rules_1 = p.parse_list_of_rules(RuleContext { parse_selectors: true })
                }
                p.expect_with_matching_loc(css_lexer::T_CLOSE_BRACE, matching_loc_1)
                return css_ast::Rule { loc: at_range.loc, data: &css_ast::RAtLayer { names: names, rules: rules_1 } }
            }
            if (names.length() >= 1) and p.eat(css_lexer::T_SEMICOLON) {
                return css_ast::Rule { loc: at_range.loc, data: &css_ast::RAtLayer { names: names } }
            }
            when p.current().kind is {
                css_lexer::T_END_OF_FILE => {
                    p.expect(css_lexer::T_SEMICOLON)
                    return css_ast::Rule { loc: at_range.loc, data: &css_ast::RAtLayer { names: names } }
                }
                css_lexer::T_CLOSE_BRACE => {
                    p.expect(css_lexer::T_SEMICOLON)
                    if not context.is_top_level {
                        return css_ast::Rule { loc: at_range.loc, data: &css_ast::RAtLayer { names: names } }
                    }
                }
                css_lexer::T_OPEN_BRACE => {
                    p.expect(css_lexer::T_SEMICOLON)
                }
                _ => {
                    p.unexpected()
                }
            }
        }
        _ => {
            if (kind == AT_RULE_UNKNOWN) and (at_token == "namespace") {
                p.log.add_id(logger::MSG_ID_CSS_UNSUPPORTED_AT_NAMESPACE, logger::WARNING, &p.tracker, at_range, "\"@namespace\" rules are not supported")
            }
        }
    }
    label 'prelude:
    loop {
        when p.current().kind is {
            css_lexer::T_OPEN_BRACE | css_lexer::T_END_OF_FILE => {
                break 'prelude
            }
            css_lexer::T_SEMICOLON | css_lexer::T_CLOSE_BRACE => {
                let prelude_1 = p.convert_tokens(p.tokens[prelude_start..<p.index])
                when kind is {
                    AT_RULE_QUALIFIED_OR_EMPTY => {
                        break 'prelude
                    }
                    AT_RULE_EMPTY | AT_RULE_UNKNOWN => {
                        p.expect(css_lexer::T_SEMICOLON)
                        return css_ast::Rule { loc: at_range.loc, data: &css_ast::RUnknownAt { at_token: at_token, prelude: prelude_1 } }
                    }
                    _ => {
                        p.expect(css_lexer::T_OPEN_BRACE)
                        p.eat(css_lexer::T_SEMICOLON)
                        return css_ast::Rule { loc: at_range.loc, data: &css_ast::RUnknownAt { at_token: at_token, prelude: prelude_1 } }
                    }
                }
            }
            _ => {
                p.parse_component_value()
            }
        }
    }
    let prelude_2 = p.convert_tokens(p.tokens[prelude_start..<p.index])
    let block_start_1 = p.index
    when kind is {
        AT_RULE_EMPTY => {
            p.expect(css_lexer::T_SEMICOLON)
            p.parse_block(css_lexer::T_OPEN_BRACE, css_lexer::T_CLOSE_BRACE)
            let block_1 = p.convert_tokens(p.tokens[block_start_1..<p.index])
            return css_ast::Rule { loc: at_range.loc, data: &css_ast::RUnknownAt { at_token: at_token, prelude: prelude_2, block: block_1 } }
        }
        AT_RULE_DECLARATIONS => {
            let matching_loc_2 = p.current().range.loc
            p.expect(css_lexer::T_OPEN_BRACE)
            let mutable rules_2 = p.parse_list_of_declarations(ListOfDeclarationsOpts {})
            p.expect_with_matching_loc(css_lexer::T_CLOSE_BRACE, matching_loc_2)
            return css_ast::Rule { loc: at_range.loc, data: &css_ast::RKnownAt { at_token: at_token, prelude: prelude_2, rules: rules_2 } }
        }
        AT_RULE_INHERIT_CONTEXT => {
            let matching_loc_3 = p.current().range.loc
            p.expect(css_lexer::T_OPEN_BRACE)
            let mutable rules_3: [css_ast::Rule] = nil
            if context.is_declaration_list {
                rules_3 = p.parse_list_of_declarations(ListOfDeclarationsOpts { can_inline_no_op_nesting: context.can_inline_no_op_nesting })
            } else {
                rules_3 = p.parse_list_of_rules(RuleContext { parse_selectors: true })
            }
            p.expect_with_matching_loc(css_lexer::T_CLOSE_BRACE, matching_loc_3)
            return css_ast::Rule { loc: at_range.loc, data: &css_ast::RKnownAt { at_token: at_token, prelude: prelude_2, rules: rules_3 } }
        }
        AT_RULE_QUALIFIED_OR_EMPTY => {
            let matching_loc_4 = p.current().range.loc
            if p.eat(css_lexer::T_OPEN_BRACE) {
                let mutable rules_4 = p.parse_list_of_rules(RuleContext { parse_selectors: true })
                p.expect_with_matching_loc(css_lexer::T_CLOSE_BRACE, matching_loc_4)
                return css_ast::Rule { loc: at_range.loc, data: &css_ast::RKnownAt { at_token: at_token, prelude: prelude_2, rules: rules_4 } }
            }
            p.expect(css_lexer::T_SEMICOLON)
            return css_ast::Rule { loc: at_range.loc, data: &css_ast::RKnownAt { at_token: at_token, prelude: prelude_2 } }
        }
        _ => {
            p.parse_block(css_lexer::T_OPEN_BRACE, css_lexer::T_CLOSE_BRACE)
            let (block_2, _) = p.convert_tokens_helper(p.tokens[block_start_1..<p.index], css_lexer::T_END_OF_FILE, ConvertTokensOpts { allow_imports: true })
            return css_ast::Rule { loc: at_range.loc, data: &css_ast::RUnknownAt { at_token: at_token, prelude: prelude_2, block: block_2 } }
        }
    }
}

function (mutable p: &Parser).expect_valid_layer_name_ident() -> (string, boolean) {
    let r = p.current().range
    let text = p.decoded()
    if not p.expect(css_lexer::T_IDENT) {
        return ("", false)
    }
    when text is {
        "initial" | "inherit" | "unset" => {
            p.log.add_id(logger::MSG_ID_CSS_INVALID_AT_LAYER, logger::WARNING, &p.tracker, r, fmt::sprintf("%q cannot be used as a layer name", text))
            p.prev_error = r.loc
            return ("", false)
        }
    }
    return (text, true)
}

function (mutable p: &Parser).report_use_of_nesting(r: logger::Range, did_warn_already: boolean) {
    if p.options.unsupported_css_features.has(compat::NESTING) {
        p.should_lower_nesting = true
        if p.options.unsupported_css_features.has(compat::IS_PSEUDO_CLASS) and not did_warn_already {
            let mutable text = "CSS nesting syntax is not supported in the configured target environment"
            if p.options.original_target_env != "" {
                text = fmt::sprintf("%s (%s)", text, p.options.original_target_env)
            }
            p.log.add_id(logger::MSG_ID_CSS_UNSUPPORTED_CSS_NESTING, logger::WARNING, &p.tracker, r, text)
        }
    }
}

function (p: &Parser).convert_tokens(tokens: [css_lexer::Token]) -> [css_ast::Token] {
    let (result, _) = p.convert_tokens_helper(tokens, css_lexer::T_END_OF_FILE, ConvertTokensOpts {})
    return result
}

struct ConvertTokensOpts {
    allow_imports: boolean,
    verbatim_whitespace: boolean,
    is_inside_calc_function: boolean,
}

function (mutable p: &Parser).convert_tokens_helper(mutable tokens: [css_lexer::Token], close_1: css_lexer::T, mutable opts: ConvertTokensOpts) -> ([css_ast::Token], [css_lexer::Token]) {
    let mutable result = ([css_ast::Token])::with_length(0)
    let mutable next_whitespace: css_ast::WhitespaceFlags = 0
    if not opts.verbatim_whitespace {
        for (i, t) in tokens {
            if t.kind == css_lexer::T_WHITESPACE {
                continue
            }
            if (t.kind == css_lexer::T_IDENT) and strings::has_prefix(t.decoded_text(p.source.contents), "--") {
                for t_1 in tokens[i + 1..] {
                    if t_1.kind == css_lexer::T_WHITESPACE {
                        continue
                    }
                    if t_1.kind == css_lexer::T_COLON {
                        opts.verbatim_whitespace = true
                    }
                    break
                }
            }
            break
        }
    }
    label 'loop_:
    while tokens.length() > 0 {
        let t_2 = tokens[0]
        tokens = tokens[1..]
        if t_2.kind == close_1 {
            break 'loop_
        }
        let mutable token = css_ast::Token { kind: t_2.kind, text: t_2.decoded_text(p.source.contents), whitespace: next_whitespace }
        next_whitespace = 0
        if opts.is_inside_calc_function and t_2.kind.is_numeric() and (result.length() > 0) and result[result.length() - 1].kind.is_numeric() and (strings::has_prefix(token.text, "+") or strings::has_prefix(token.text, "-")) {
            p.log.add_id(logger::MSG_ID_CSS_INVALID_CALC, logger::WARNING, &p.tracker, logger::Range { loc: t_2.range.loc, len: 1 }, fmt::sprintf("The %q operator only works if there is whitespace on both sides", token.text[..<1]))
        }
        when t_2.kind is {
            css_lexer::T_WHITESPACE => {
                {
                    let last = result.length() - 1
                    if last >= 0 {
                        result[last].whitespace |= css_ast::WHITESPACE_AFTER
                    }
                }
                next_whitespace = css_ast::WHITESPACE_BEFORE
                continue
            }
            css_lexer::T_DELIM_PLUS | css_lexer::T_DELIM_MINUS => {
                if opts.is_inside_calc_function and (tokens.length() > 0) {
                    if (result.length() == 0) or (result[result.length() - 1].kind == css_lexer::T_COMMA) {
                        p.log.add_id(logger::MSG_ID_CSS_INVALID_CALC, logger::WARNING, &p.tracker, t_2.range, fmt::sprintf("%q can only be used as an infix operator, not a prefix operator", token.text))
                    } else if (token.whitespace != css_ast::WHITESPACE_BEFORE) or (tokens[0].kind != css_lexer::T_WHITESPACE) {
                        p.log.add_id(logger::MSG_ID_CSS_INVALID_CALC, logger::WARNING, &p.tracker, t_2.range, fmt::sprintf("The %q operator only works if there is whitespace on both sides", token.text))
                    }
                }
            }
            css_lexer::T_NUMBER => {
                if p.options.minify_syntax {
                    {
                        let (text, ok) = mangle_number(token.text)
                        if ok {
                            token.text = text
                        }
                    }
                }
            }
            css_lexer::T_PERCENTAGE => {
                if p.options.minify_syntax {
                    {
                        let (text_1, ok_1) = mangle_number(token.percentage_value())
                        if ok_1 {
                            token.text = text_1 + "%"
                        }
                    }
                }
            }
            css_lexer::T_DIMENSION => {
                token.unit_offset = t_2.unit_offset
                if p.options.minify_syntax {
                    {
                        let (text_2, ok_2) = mangle_number(token.dimension_value())
                        if ok_2 {
                            token.text = text_2 + token.dimension_unit()
                            token.unit_offset = (text_2.length() as uint16)
                        }
                    }
                    {
                        let (value, unit, ok_3) = mangle_dimension(token.dimension_value(), token.dimension_unit())
                        if ok_3 {
                            token.text = value + unit
                            token.unit_offset = (value.length() as uint16)
                        }
                    }
                }
            }
            css_lexer::TURL => {
                token.import_record_index = (p.import_records.length() as uint32)
                let mutable flags: ast::ImportRecordFlags = 0
                if not opts.allow_imports {
                    flags |= ast::IS_UNUSED
                }
                p.import_records = p.import_records.appending(ast::ImportRecord { kind: ast::IMPORT_URL, path: logger::Path { text: token.text }, range: t_2.range, flags: flags })
                token.text = ""
            }
            css_lexer::T_FUNCTION => {
                let mutable nested: [css_ast::Token] = nil
                let original = tokens
                let mutable nested_opts = opts
                if token.text == "var" {
                    nested_opts.verbatim_whitespace = true
                }
                if token.text == "calc" {
                    nested_opts.is_inside_calc_function = true
                }
                (nested, tokens) = p.convert_tokens_helper(tokens, css_lexer::T_CLOSE_PAREN, nested_opts)
                token.children = &nested
                if p.options.minify_syntax and (token.text == "calc") {
                    token = p.try_to_reduce_calc_expression(token)
                }
                if (token.text == "url") and (nested.length() == 1) and (nested[0].kind == css_lexer::T_STRING) {
                    token.kind = css_lexer::TURL
                    token.text = ""
                    token.children = nil
                    token.import_record_index = (p.import_records.length() as uint32)
                    let mutable flags_1: ast::ImportRecordFlags = 0
                    if not opts.allow_imports {
                        flags_1 |= ast::IS_UNUSED
                    }
                    p.import_records = p.import_records.appending(ast::ImportRecord { kind: ast::IMPORT_URL, path: logger::Path { text: nested[0].text }, range: original[0].range, flags: flags_1 })
                }
            }
            css_lexer::T_OPEN_PAREN => {
                let mutable nested_1: [css_ast::Token] = nil
                (nested_1, tokens) = p.convert_tokens_helper(tokens, css_lexer::T_CLOSE_PAREN, opts)
                token.children = &nested_1
            }
            css_lexer::T_OPEN_BRACE => {
                let mutable nested_2: [css_ast::Token] = nil
                (nested_2, tokens) = p.convert_tokens_helper(tokens, css_lexer::T_CLOSE_BRACE, opts)
                if not opts.verbatim_whitespace and not p.options.minify_whitespace and (nested_2.length() > 0) {
                    nested_2[0].whitespace |= css_ast::WHITESPACE_BEFORE
                    nested_2[nested_2.length() - 1].whitespace |= css_ast::WHITESPACE_AFTER
                }
                token.children = &nested_2
            }
            css_lexer::T_OPEN_BRACKET => {
                let mutable nested_3: [css_ast::Token] = nil
                (nested_3, tokens) = p.convert_tokens_helper(tokens, css_lexer::T_CLOSE_BRACKET, opts)
                token.children = &nested_3
            }
        }
        result = result.appending(token)
    }
    if not opts.verbatim_whitespace {
        for i_1 in 0..<result.length() {
            let mutable token_1 = &result[i_1]
            if i_1 == 0 {
                token_1.whitespace &= ~css_ast::WHITESPACE_BEFORE
            }
            if (i_1 + 1) == result.length() {
                token_1.whitespace &= ~css_ast::WHITESPACE_AFTER
            }
            when token_1.kind is {
                css_lexer::T_COMMA => {
                    token_1.whitespace &= ~css_ast::WHITESPACE_BEFORE
                    if i_1 > 0 {
                        result[i_1 - 1].whitespace &= ~css_ast::WHITESPACE_AFTER
                    }
                    if p.options.minify_whitespace {
                        token_1.whitespace &= ~css_ast::WHITESPACE_AFTER
                        if (i_1 + 1) < result.length() {
                            result[i_1 + 1].whitespace &= ~css_ast::WHITESPACE_BEFORE
                        }
                    } else {
                        token_1.whitespace |= css_ast::WHITESPACE_AFTER
                        if (i_1 + 1) < result.length() {
                            result[i_1 + 1].whitespace |= css_ast::WHITESPACE_BEFORE
                        }
                    }
                }
            }
        }
    }
    if opts.verbatim_whitespace and (result.length() == 0) and (next_whitespace == css_ast::WHITESPACE_BEFORE) {
        result = result.appending(css_ast::Token { kind: css_lexer::T_WHITESPACE })
    }
    return (result, tokens)
}

function shift_dot(mutable text: string, dot_offset: integer) -> (string, boolean) {
    if strings::contains_any(text, "eE") {
        return ("", false)
    }
    let mutable sign = ""
    if (text.length() > 0) and ((text[0] == '-') or (text[0] == '+')) {
        sign = text[..<1]
        text = text[1..]
    }
    let mutable dot = strings::index_byte(text, '.')
    if dot == -1 {
        dot = text.length()
    } else {
        text = text[..<dot] + text[dot + 1..]
    }
    dot += dot_offset
    while (text.length() > 0) and (dot > 0) and (text[0] == '0') {
        text = text[1..]
        dot -= 1
    }
    while (text.length() > 0) and (text.length() > dot) and (text[text.length() - 1] == '0') {
        text = text[..<text.length() - 1]
    }
    if dot >= text.length() {
        let trailing_zeros = strings::repeat("0", dot - text.length())
        return (fmt::sprintf("%s%s%s", sign, text, trailing_zeros), true)
    }
    if dot < 0 {
        text = strings::repeat("0", -dot) + text
        dot = 0
    }
    return (fmt::sprintf("%s%s.%s", sign, text[..<dot], text[dot..]), true)
}

function mangle_dimension(value: string, unit: string) -> (string, string, boolean) {
    const MS_LEN = 2
    const S_LEN = 1
    if strings::equal_fold(unit, "ms") {
        {
            let (shifted, ok) = shift_dot(value, -3)
            if ok and ((shifted.length() + S_LEN) < (value.length() + MS_LEN)) {
                return (shifted, "s", true)
            }
        }
    }
    if strings::equal_fold(unit, "s") {
        {
            let (shifted_1, ok_1) = shift_dot(value, 3)
            if ok_1 and ((shifted_1.length() + MS_LEN) < (value.length() + S_LEN)) {
                return (shifted_1, "ms", true)
            }
        }
    }
    return ("", "", false)
}

function mangle_number(mutable t: string) -> (string, boolean) {
    let original = t
    {
        let dot = strings::index_byte(t, '.')
        if dot != -1 {
            while (t.length() > 0) and (t[t.length() - 1] == '0') {
                t = t[..<t.length() - 1]
            }
            if (dot + 1) == t.length() {
                t = t[..<dot]
                if (t == "") or (t == "+") or (t == "-") {
                    t += "0"
                }
            } else {
                if (t.length() >= 3) and (t[0] == '0') and (t[1] == '.') and (t[2] >= '0') and (t[2] <= '9') {
                    t = t[1..]
                } else if (t.length() >= 4) and ((t[0] == '+') or (t[0] == '-')) and (t[1] == '0') and (t[2] == '.') and (t[3] >= '0') and (t[3] <= '9') {
                    t = t[0..<1] + t[2..]
                }
            }
        }
    }
    return (t, t != original)
}

function (p: &Parser).parse_selector_rule_from(prelude_start: integer, is_top_level: boolean, opts: ParseSelectorOpts) -> css_ast::Rule {
    {
        let (list, ok) = p.parse_selector_list(opts)
        if ok {
            let mutable can_inline_no_op_nesting = true
            for sel in list {
                if sel.uses_pseudo_element() {
                    can_inline_no_op_nesting = false
                    break
                }
            }
            let mutable selector = css_ast::RSelector { selectors: list }
            let matching_loc = p.current().range.loc
            if p.expect(css_lexer::T_OPEN_BRACE) {
                selector.rules = p.parse_list_of_declarations(ListOfDeclarationsOpts { can_inline_no_op_nesting: can_inline_no_op_nesting })
                p.expect_with_matching_loc(css_lexer::T_CLOSE_BRACE, matching_loc)
                return css_ast::Rule { loc: p.tokens[prelude_start].range.loc, data: &selector }
            }
        }
    }
    return p.parse_qualified_rule_from(prelude_start, ParseQualifiedRuleOpts { is_already_invalid: true, is_top_level: is_top_level })
}

struct ParseQualifiedRuleOpts {
    is_already_invalid: boolean,
    is_top_level: boolean,
}

function (p: &Parser).parse_qualified_rule_from(prelude_start: integer, opts: ParseQualifiedRuleOpts) -> css_ast::Rule {
    let prelude_loc = p.tokens[prelude_start].range.loc
    label 'loop_:
    loop {
        when p.current().kind is {
            css_lexer::T_OPEN_BRACE | css_lexer::T_END_OF_FILE => {
                break 'loop_
            }
            css_lexer::T_CLOSE_BRACE => {
                if not opts.is_top_level {
                    break 'loop_
                }
                p.parse_component_value()
            }
            _ => {
                p.parse_component_value()
            }
        }
    }
    let mutable qualified = css_ast::RQualified { prelude: p.convert_tokens(p.tokens[prelude_start..<p.index]) }
    let matching_loc = p.current().range.loc
    if p.eat(css_lexer::T_OPEN_BRACE) {
        qualified.rules = p.parse_list_of_declarations(ListOfDeclarationsOpts {})
        p.expect_with_matching_loc(css_lexer::T_CLOSE_BRACE, matching_loc)
    } else if not opts.is_already_invalid {
        p.expect(css_lexer::T_OPEN_BRACE)
    }
    return css_ast::Rule { loc: prelude_loc, data: &qualified }
}

function (mutable p: &Parser).parse_declaration() -> css_ast::Rule {
    let key_start = p.index
    let key_range = p.tokens[key_start].range
    let key_is_ident = p.expect(css_lexer::T_IDENT)
    let mutable ok = false
    if key_is_ident {
        p.eat(css_lexer::T_WHITESPACE)
        ok = p.eat(css_lexer::T_COLON)
    }
    let value_start = p.index
    let mutable found_open_brace = false
    label 'stop:
    loop {
        when p.current().kind is {
            css_lexer::T_END_OF_FILE | css_lexer::T_SEMICOLON | css_lexer::T_CLOSE_BRACE => {
                break 'stop
            }
            css_lexer::T_OPEN_BRACE => {
                found_open_brace = true
                p.parse_component_value()
            }
            _ => {
                p.parse_component_value()
            }
        }
    }
    if not ok {
        if key_is_ident {
            if found_open_brace {
                if key_range.loc.start > p.prev_error.start {
                    p.prev_error.start = key_range.loc.start
                    let key = p.tokens[key_start].decoded_text(p.source.contents)
                    let mutable data = p.tracker.msg_data(key_range, fmt::sprintf("A nested style rule cannot start with %q because it looks like the start of a declaration", key))
                    data.location.suggestion = fmt::sprintf(":is(%s)", p.source.text_for_range(key_range))
                    p.log.add_msg_id(logger::MSG_ID_CSS_CSS_SYNTAX_ERROR, logger::Msg { kind: logger::WARNING, data: data, notes: ([logger::MsgData]) { logger::MsgData { text: "To start a nested style rule with an identifier, you need to wrap the " + "identifier in \":is(...)\" to prevent the rule from being parsed as a declaration." } } })
                }
            } else {
                {
                    let end = key_range.end()
                    if end > p.prev_error.start {
                        p.prev_error.start = end
                        let mutable data_1 = p.tracker.msg_data(logger::Range { loc: logger::Loc { start: end } }, "Expected \":\"")
                        data_1.location.suggestion = ":"
                        p.log.add_msg_id(logger::MSG_ID_CSS_CSS_SYNTAX_ERROR, logger::Msg { kind: logger::WARNING, data: data_1 })
                    }
                }
            }
        }
        return css_ast::Rule { loc: key_range.loc, data: &css_ast::RBadDeclaration { tokens: p.convert_tokens(p.tokens[key_start..<p.index]) } }
    }
    let key_token = p.tokens[key_start]
    let key_text = key_token.decoded_text(p.source.contents)
    let mutable value = p.tokens[value_start..<p.index]
    let verbatim_whitespace = strings::has_prefix(key_text, "--")
    let mutable important = false
    let mutable i = value.length() - 1
    if (i >= 0) and (value[i].kind == css_lexer::T_WHITESPACE) {
        i -= 1
    }
    if (i >= 0) and (value[i].kind == css_lexer::T_IDENT) and strings::equal_fold(value[i].decoded_text(p.source.contents), "important") {
        i -= 1
        if (i >= 0) and (value[i].kind == css_lexer::T_WHITESPACE) {
            i -= 1
        }
        if (i >= 0) and (value[i].kind == css_lexer::T_DELIM_EXCLAMATION) {
            value = value[..<i]
            important = true
        }
    }
    let (mutable result, _) = p.convert_tokens_helper(value, css_lexer::T_END_OF_FILE, ConvertTokensOpts { allow_imports: true, verbatim_whitespace: verbatim_whitespace })
    if not verbatim_whitespace and (result.length() > 0) {
        if p.options.minify_whitespace {
            result[0].whitespace &= ~css_ast::WHITESPACE_BEFORE
        } else {
            result[0].whitespace |= css_ast::WHITESPACE_BEFORE
        }
    }
    let key_1 = css_ast::known_declarations[key_text]
    if key_1 == css_ast::D_UNKNOWN {
        {
            let (corrected, mutable ok_1) = css_ast::maybe_correct_declaration_typo(key_text)
            if ok_1 {
                let mutable data_2 = p.tracker.msg_data(key_token.range, fmt::sprintf("%q is not a known CSS property", key_text))
                data_2.location.suggestion = corrected
                p.log.add_msg_id(logger::MSG_ID_CSS_UNSUPPORTED_CSS_PROPERTY, logger::Msg { kind: logger::WARNING, data: data_2, notes: ([logger::MsgData]) { logger::MsgData { text: fmt::sprintf("Did you mean %q instead?", corrected) } } })
            }
        }
    }
    return css_ast::Rule { loc: key_range.loc, data: &css_ast::RDeclaration { key: key_1, key_text: key_text, key_range: key_token.range, value: result, important: important } }
}

function (p: &Parser).parse_component_value() {
    when p.current().kind is {
        css_lexer::T_FUNCTION => {
            p.parse_block(css_lexer::T_FUNCTION, css_lexer::T_CLOSE_PAREN)
        }
        css_lexer::T_OPEN_PAREN => {
            p.parse_block(css_lexer::T_OPEN_PAREN, css_lexer::T_CLOSE_PAREN)
        }
        css_lexer::T_OPEN_BRACE => {
            p.parse_block(css_lexer::T_OPEN_BRACE, css_lexer::T_CLOSE_BRACE)
        }
        css_lexer::T_OPEN_BRACKET => {
            p.parse_block(css_lexer::T_OPEN_BRACKET, css_lexer::T_CLOSE_BRACKET)
        }
        css_lexer::T_END_OF_FILE => {
            p.unexpected()
        }
        _ => {
            p.advance()
        }
    }
}

function (p: &Parser).parse_block(open: css_lexer::T, close_1: css_lexer::T) {
    let current = p.current()
    let matching_start = current.range.end() - 1
    if p.expect(open) {
        while not p.eat(close_1) {
            if p.peek(css_lexer::T_END_OF_FILE) {
                p.expect_with_matching_loc(close_1, logger::Loc { start: matching_start })
                return
            }
            p.parse_component_value()
        }
    }
}
