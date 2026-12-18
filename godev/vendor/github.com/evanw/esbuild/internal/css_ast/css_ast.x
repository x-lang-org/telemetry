module css_ast

import strconv
import "github.com/evanw/esbuild/internal/ast"
import "github.com/evanw/esbuild/internal/css_lexer"
import "github.com/evanw/esbuild/internal/helpers"
import "github.com/evanw/esbuild/internal/logger"

export struct AST {
    export import_records: [ast::ImportRecord] `json:"ImportRecords" xml:"ImportRecords,xdefault"`,
    export rules: [Rule] `json:"Rules" xml:"Rules,xdefault"`,
    export source_map_comment: logger::Span `json:"SourceMapComment" xml:"SourceMapComment,xdefault"`,
    export approximate_line_count: int32 `json:"ApproximateLineCount" xml:"ApproximateLineCount,xdefault"`,
}

// We create a lot of tokens, so make sure this layout is memory-efficient.
// The layout here isn't optimal because it biases for convenience (e.g.
// "string" could be shorter) but at least the ordering of fields was
// deliberately chosen to minimize size.
export struct Token {
    export children: &[Token] `json:"Children" xml:"Children,xdefault"`,
    export text: string `json:"Text" xml:"Text,xdefault"`,
    export import_record_index: uint32 `json:"ImportRecordIndex" xml:"ImportRecordIndex,xdefault"`,
    export unit_offset: uint16 `json:"UnitOffset" xml:"UnitOffset,xdefault"`,
    export kind: css_lexer::T `json:"Kind" xml:"Kind,xdefault"`,
    export whitespace: WhitespaceFlags `json:"Whitespace" xml:"Whitespace,xdefault"`,
}

export type WhitespaceFlags = uint8

export const WHITESPACE_BEFORE: WhitespaceFlags = 1 << 0
export const WHITESPACE_AFTER: WhitespaceFlags = 1 << 1

// This is necessary when comparing tokens between two different files
export struct CrossFileEqualityCheck {
    export import_records_a: [ast::ImportRecord] `json:"ImportRecordsA" xml:"ImportRecordsA,xdefault"`,
    export import_records_b: [ast::ImportRecord] `json:"ImportRecordsB" xml:"ImportRecordsB,xdefault"`,
}

export function (a: Token).equal(b: Token, check: &CrossFileEqualityCheck) -> boolean {
    if (a.kind == b.kind) and (a.text == b.text) and (a.whitespace == b.whitespace) {
        if a.kind == css_lexer::TURL {
            if check == nil {
                if a.import_record_index != b.import_record_index {
                    return false
                }
            } else {
                if check.import_records_a[a.import_record_index].path.text != check.import_records_b[b.import_record_index].path.text {
                    return false
                }
            }
        }
        if (a.children == nil) and (b.children == nil) {
            return true
        }
        if (a.children != nil) and (b.children != nil) and tokens_equal(*a.children, *b.children, check) {
            return true
        }
    }
    return false
}

export function tokens_equal(a: [Token], b: [Token], check: &CrossFileEqualityCheck) -> boolean {
    if a.length() != b.length() {
        return false
    }
    for (i, ai) in a {
        if not ai.equal(b[i], check) {
            return false
        }
    }
    return true
}

export function hash_tokens(mutable hash: uint32, tokens: [Token]) -> uint32 {
    hash = helpers::hash_combine(hash, (tokens.length() as uint32))
    for t in tokens {
        hash = helpers::hash_combine(hash, (t.kind as uint32))
        if t.kind != css_lexer::TURL {
            hash = helpers::hash_combine_string(hash, t.text)
        }
        if t.children != nil {
            hash = hash_tokens(hash, *t.children)
        }
    }
    return hash
}

export function (a: Token).equal_ignoring_whitespace(b: Token) -> boolean {
    if (a.kind == b.kind) and (a.text == b.text) and (a.import_record_index == b.import_record_index) {
        if (a.children == nil) and (b.children == nil) {
            return true
        }
        if (a.children != nil) and (b.children != nil) and tokens_equal_ignoring_whitespace(*a.children, *b.children) {
            return true
        }
    }
    return false
}

export function tokens_equal_ignoring_whitespace(a: [Token], b: [Token]) -> boolean {
    if a.length() != b.length() {
        return false
    }
    for (i, c) in a {
        if not c.equal_ignoring_whitespace(b[i]) {
            return false
        }
    }
    return true
}

export function tokens_are_comma_separated(tokens: [Token]) -> boolean {
    {
        let n = tokens.length()
        if (n & 1) != 0 {
            {
                let mutable i = 1
                while i < n {
                    if tokens[i].kind != css_lexer::T_COMMA {
                        return false
                    }
                    i += 2
                }
            }
            return true
        }
    }
    return false
}

export function (t: Token).fraction_for_percentage() -> (float, boolean) {
    if t.kind == css_lexer::T_PERCENTAGE {
        {
            let (f, err) = strconv::parse_float(t.percentage_value(), 64)
            if err == nil {
                if f < 0 {
                    return (0, true)
                }
                if f > 100 {
                    return (1, true)
                }
                return (f / 100.0, true)
            }
        }
    }
    return (0, false)
}

// https://drafts.csswg.org/css-values-3/#lengths
// For zero lengths the unit identifier is optional
// (i.e. can be syntactically represented as the <number> 0).
export function (mutable t: &Token).turn_length_into_number_if_zero() -> boolean {
    if (t.kind == css_lexer::T_DIMENSION) and (t.dimension_value() == "0") {
        t.kind = css_lexer::T_NUMBER
        t.text = "0"
        return true
    }
    return false
}

export function (mutable t: &Token).turn_length_or_percentage_into_number_if_zero() -> boolean {
    if (t.kind == css_lexer::T_PERCENTAGE) and (t.percentage_value() == "0") {
        t.kind = css_lexer::T_NUMBER
        t.text = "0"
        return true
    }
    return t.turn_length_into_number_if_zero()
}

export function (t: Token).percentage_value() -> string {
    return t.text[..<t.text.length() - 1]
}

export function (t: Token).dimension_value() -> string {
    return t.text[..<t.unit_offset]
}

export function (t: Token).dimension_unit() -> string {
    return t.text[t.unit_offset..]
}

export function (t: Token).dimension_unit_is_safe_length() -> boolean {
    when t.dimension_unit() is {
        "cm" | "em" | "in" | "mm" | "pc" | "pt" | "px" => {
            return true
        }
    }
    return false
}

export function (t: Token).is_zero() -> boolean {
    return (t.kind == css_lexer::T_NUMBER) and (t.text == "0")
}

export function (t: Token).is_one() -> boolean {
    return (t.kind == css_lexer::T_NUMBER) and (t.text == "1")
}

export function (t: Token).is_angle() -> boolean {
    if t.kind == css_lexer::T_DIMENSION {
        let unit = t.dimension_unit()
        return (unit == "deg") or (unit == "grad") or (unit == "rad") or (unit == "turn")
    }
    return false
}

export function clone_tokens_with_import_records(tokens_in: [Token], import_records_in: [ast::ImportRecord], mutable tokens_out: [Token], mutable import_records_out: [ast::ImportRecord]) -> ([Token], [ast::ImportRecord]) {
    for t in tokens_in {
        if t.kind == css_lexer::TURL {
            let import_record_index = (import_records_out.length() as uint32)
            import_records_out = import_records_out.appending(import_records_in[t.import_record_index])
            t.import_record_index = import_record_index
        }
        if t.children != nil {
            let mutable children: [Token] = nil
            (children, import_records_out) = clone_tokens_with_import_records(*t.children, import_records_in, children, import_records_out)
            t.children = &children
        }
        tokens_out = tokens_out.appending(t)
    }
    return (tokens_out, import_records_out)
}

export struct Rule {
    export data: R `json:"Data" xml:"Data,xdefault"`,
    export loc: logger::Loc `json:"Loc" xml:"Loc,xdefault"`,
}

export interface R {
    function equal(rule: R, check: &CrossFileEqualityCheck) -> boolean
    function hash() -> (uint32, boolean)
}

export function rules_equal(a: [Rule], b: [Rule], check: &CrossFileEqualityCheck) -> boolean {
    if a.length() != b.length() {
        return false
    }
    for (i, ai) in a {
        if not ai.data.equal(b[i].data, check) {
            return false
        }
    }
    return true
}

export function hash_rules(mutable hash: uint32, rules: [Rule]) -> uint32 {
    hash = helpers::hash_combine(hash, (rules.length() as uint32))
    for child in rules {
        {
            let (child_hash, ok) = child.data.hash()
            if ok {
                hash = helpers::hash_combine(hash, child_hash)
            } else {
                hash = helpers::hash_combine(hash, 0)
            }
        }
    }
    return hash
}

export struct RAtCharset {
    export encoding: string `json:"Encoding" xml:"Encoding,xdefault"`,
}

export function (a: &RAtCharset).equal(rule: R, check: &CrossFileEqualityCheck) -> boolean {
    let (b, ok) = try_as<&RAtCharset>(rule)
    return ok and (a.encoding == b.encoding)
}

export function (r: &RAtCharset).hash() -> (uint32, boolean) {
    let mutable hash = (1 as uint32)
    hash = helpers::hash_combine_string(hash, r.encoding)
    return (hash, true)
}

export struct RAtImport {
    export import_conditions: [Token] `json:"ImportConditions" xml:"ImportConditions,xdefault"`,
    export import_record_index: uint32 `json:"ImportRecordIndex" xml:"ImportRecordIndex,xdefault"`,
}

export function (self_recv: &RAtImport).equal(rule: R, check: &CrossFileEqualityCheck) -> boolean {
    return false
}

export function (r: &RAtImport).hash() -> (uint32, boolean) {
    return (0, false)
}

export struct RAtKeyframes {
    export at_token: string `json:"AtToken" xml:"AtToken,xdefault"`,
    export name: string `json:"Name" xml:"Name,xdefault"`,
    export blocks: [KeyframeBlock] `json:"Blocks" xml:"Blocks,xdefault"`,
}

export struct KeyframeBlock {
    export selectors: [string] `json:"Selectors" xml:"Selectors,xdefault"`,
    export rules: [Rule] `json:"Rules" xml:"Rules,xdefault"`,
}

export function (a: &RAtKeyframes).equal(rule: R, check: &CrossFileEqualityCheck) -> boolean {
    {
        let (b, ok) = try_as<&RAtKeyframes>(rule)
        if ok and (a.at_token == b.at_token) and (a.name == b.name) and (a.blocks.length() == b.blocks.length()) {
            for (i, ai) in a.blocks {
                let bi = b.blocks[i]
                if ai.selectors.length() != bi.selectors.length() {
                    return false
                }
                for (j, aj) in ai.selectors {
                    if aj != bi.selectors[j] {
                        return false
                    }
                }
                if not rules_equal(ai.rules, bi.rules, check) {
                    return false
                }
            }
            return true
        }
    }
    return false
}

export function (r: &RAtKeyframes).hash() -> (uint32, boolean) {
    let mutable hash = (2 as uint32)
    hash = helpers::hash_combine_string(hash, r.at_token)
    hash = helpers::hash_combine_string(hash, r.name)
    hash = helpers::hash_combine(hash, (r.blocks.length() as uint32))
    for block in r.blocks {
        hash = helpers::hash_combine(hash, (block.selectors.length() as uint32))
        for sel in block.selectors {
            hash = helpers::hash_combine_string(hash, sel)
        }
        hash = hash_rules(hash, block.rules)
    }
    return (hash, true)
}

export struct RKnownAt {
    export at_token: string `json:"AtToken" xml:"AtToken,xdefault"`,
    export prelude: [Token] `json:"Prelude" xml:"Prelude,xdefault"`,
    export rules: [Rule] `json:"Rules" xml:"Rules,xdefault"`,
}

export function (a: &RKnownAt).equal(rule: R, check: &CrossFileEqualityCheck) -> boolean {
    let (b, ok) = try_as<&RKnownAt>(rule)
    return ok and (a.at_token == b.at_token) and tokens_equal(a.prelude, b.prelude, check) and rules_equal(a.rules, b.rules, check)
}

export function (r: &RKnownAt).hash() -> (uint32, boolean) {
    let mutable hash = (3 as uint32)
    hash = helpers::hash_combine_string(hash, r.at_token)
    hash = hash_tokens(hash, r.prelude)
    hash = hash_rules(hash, r.rules)
    return (hash, true)
}

export struct RUnknownAt {
    export at_token: string `json:"AtToken" xml:"AtToken,xdefault"`,
    export prelude: [Token] `json:"Prelude" xml:"Prelude,xdefault"`,
    export block: [Token] `json:"Block" xml:"Block,xdefault"`,
}

export function (a: &RUnknownAt).equal(rule: R, check: &CrossFileEqualityCheck) -> boolean {
    let (b, ok) = try_as<&RUnknownAt>(rule)
    return ok and (a.at_token == b.at_token) and tokens_equal(a.prelude, b.prelude, check) and tokens_equal(a.block, b.block, check)
}

export function (r: &RUnknownAt).hash() -> (uint32, boolean) {
    let mutable hash = (4 as uint32)
    hash = helpers::hash_combine_string(hash, r.at_token)
    hash = hash_tokens(hash, r.prelude)
    hash = hash_tokens(hash, r.block)
    return (hash, true)
}

export struct RSelector {
    export selectors: [ComplexSelector] `json:"Selectors" xml:"Selectors,xdefault"`,
    export rules: [Rule] `json:"Rules" xml:"Rules,xdefault"`,
}

export function (a: &RSelector).equal(rule: R, check: &CrossFileEqualityCheck) -> boolean {
    let (b, ok) = try_as<&RSelector>(rule)
    if ok and (a.selectors.length() == b.selectors.length()) {
        for (i, ai) in a.selectors {
            if not ai.equal(b.selectors[i], check) {
                return false
            }
        }
        return rules_equal(a.rules, b.rules, check)
    }
    return false
}

export function (r: &RSelector).hash() -> (uint32, boolean) {
    let mutable hash = (5 as uint32)
    hash = helpers::hash_combine(hash, (r.selectors.length() as uint32))
    for complex_1 in r.selectors {
        hash = helpers::hash_combine(hash, (complex_1.selectors.length() as uint32))
        for sel in complex_1.selectors {
            if sel.type_selector != nil {
                hash = helpers::hash_combine_string(hash, sel.type_selector.name.text)
            } else {
                hash = helpers::hash_combine(hash, 0)
            }
            hash = helpers::hash_combine(hash, (sel.subclass_selectors.length() as uint32))
            for sub in sel.subclass_selectors {
                hash = helpers::hash_combine(hash, sub.hash())
            }
            hash = helpers::hash_combine(hash, (sel.combinator as uint32))
        }
    }
    hash = hash_rules(hash, r.rules)
    return (hash, true)
}

export struct RQualified {
    export prelude: [Token] `json:"Prelude" xml:"Prelude,xdefault"`,
    export rules: [Rule] `json:"Rules" xml:"Rules,xdefault"`,
}

export function (a: &RQualified).equal(rule: R, check: &CrossFileEqualityCheck) -> boolean {
    let (b, ok) = try_as<&RQualified>(rule)
    return ok and tokens_equal(a.prelude, b.prelude, check) and rules_equal(a.rules, b.rules, check)
}

export function (r: &RQualified).hash() -> (uint32, boolean) {
    let mutable hash = (6 as uint32)
    hash = hash_tokens(hash, r.prelude)
    hash = hash_rules(hash, r.rules)
    return (hash, true)
}

export struct RDeclaration {
    export key_text: string `json:"KeyText" xml:"KeyText,xdefault"`,
    export value: [Token] `json:"Value" xml:"Value,xdefault"`,
    export key_range: logger::Range `json:"KeyRange" xml:"KeyRange,xdefault"`,
    export key: D `json:"Key" xml:"Key,xdefault"`,
    export important: boolean `json:"Important" xml:"Important,xdefault"`,
}

export function (a: &RDeclaration).equal(rule: R, check: &CrossFileEqualityCheck) -> boolean {
    let (b, ok) = try_as<&RDeclaration>(rule)
    return ok and (a.key_text == b.key_text) and tokens_equal(a.value, b.value, check) and (a.important == b.important)
}

export function (r: &RDeclaration).hash() -> (uint32, boolean) {
    let mutable hash: uint32 = 0
    if r.key == D_UNKNOWN {
        if r.important {
            hash = (7 as uint32)
        } else {
            hash = (8 as uint32)
        }
        hash = helpers::hash_combine_string(hash, r.key_text)
    } else {
        if r.important {
            hash = (9 as uint32)
        } else {
            hash = (10 as uint32)
        }
        hash = helpers::hash_combine(hash, (r.key as uint32))
    }
    hash = hash_tokens(hash, r.value)
    return (hash, true)
}

export struct RBadDeclaration {
    export tokens: [Token] `json:"Tokens" xml:"Tokens,xdefault"`,
}

export function (a: &RBadDeclaration).equal(rule: R, check: &CrossFileEqualityCheck) -> boolean {
    let (b, ok) = try_as<&RBadDeclaration>(rule)
    return ok and tokens_equal(a.tokens, b.tokens, check)
}

export function (r: &RBadDeclaration).hash() -> (uint32, boolean) {
    let mutable hash = (11 as uint32)
    hash = hash_tokens(hash, r.tokens)
    return (hash, true)
}

export struct RComment {
    export text: string `json:"Text" xml:"Text,xdefault"`,
}

export function (a: &RComment).equal(rule: R, check: &CrossFileEqualityCheck) -> boolean {
    let (b, ok) = try_as<&RComment>(rule)
    return ok and (a.text == b.text)
}

export function (r: &RComment).hash() -> (uint32, boolean) {
    let mutable hash = (12 as uint32)
    hash = helpers::hash_combine_string(hash, r.text)
    return (hash, true)
}

export struct RAtLayer {
    export names: [[string]] `json:"Names" xml:"Names,xdefault"`,
    export rules: [Rule] `json:"Rules" xml:"Rules,xdefault"`,
}

export function (a: &RAtLayer).equal(rule: R, check: &CrossFileEqualityCheck) -> boolean {
    {
        let (b, ok) = try_as<&RAtLayer>(rule)
        if ok and (a.names.length() == b.names.length()) and (a.rules.length() == b.rules.length()) {
            for (i, ai) in a.names {
                let bi = b.names[i]
                if ai.length() != bi.length() {
                    return false
                }
                for (j, aj) in ai {
                    if aj != bi[j] {
                        return false
                    }
                }
            }
            if not rules_equal(a.rules, b.rules, check) {
                return false
            }
        }
    }
    return false
}

export function (r: &RAtLayer).hash() -> (uint32, boolean) {
    let mutable hash = (13 as uint32)
    hash = helpers::hash_combine(hash, (r.names.length() as uint32))
    for parts in r.names {
        hash = helpers::hash_combine(hash, (parts.length() as uint32))
        for part in parts {
            hash = helpers::hash_combine_string(hash, part)
        }
    }
    hash = hash_rules(hash, r.rules)
    return (hash, true)
}

export struct ComplexSelector {
    export selectors: [CompoundSelector] `json:"Selectors" xml:"Selectors,xdefault"`,
}

export function (s: ComplexSelector).append_to_tokens_without_leading_combinator(mutable tokens: [Token]) -> [Token] {
    for (i, sel) in s.selectors {
        {
            let n = tokens.length()
            if (i > 0) and (n > 0) {
                tokens[n - 1].whitespace |= WHITESPACE_AFTER
            }
        }
        if i == 0 {
            sel.combinator = 0
        }
        tokens = sel.append_to_tokens(tokens)
    }
    return tokens
}

export function (sel: ComplexSelector).is_relative() -> boolean {
    if sel.selectors[0].combinator == 0 {
        for inner in sel.selectors {
            if inner.has_nesting_selector {
                return false
            }
            for ss in inner.subclass_selectors {
                {
                    let (class, ok) = try_as<&SSPseudoClass>(ss)
                    if ok and tokens_contain_ampersand_recursive(class.args) {
                        return false
                    }
                }
            }
        }
    }
    return true
}

function tokens_contain_ampersand_recursive(tokens: [Token]) -> boolean {
    for t in tokens {
        if t.kind == css_lexer::T_DELIM_AMPERSAND {
            return true
        }
        {
            let children = t.children
            if (children != nil) and tokens_contain_ampersand_recursive(*children) {
                return true
            }
        }
    }
    return false
}

export function (sel: ComplexSelector).uses_pseudo_element() -> boolean {
    for sel_1 in sel.selectors {
        for sub in sel_1.subclass_selectors {
            {
                let (class, ok) = try_as<&SSPseudoClass>(sub)
                if ok {
                    if class.is_element {
                        return true
                    }
                    when class.name is {
                        "before" | "after" | "first-line" | "first-letter" => {
                            return true
                        }
                    }
                }
            }
        }
    }
    return false
}

export function (a: ComplexSelector).equal(b: ComplexSelector, check: &CrossFileEqualityCheck) -> boolean {
    if a.selectors.length() != b.selectors.length() {
        return false
    }
    for (i, ai) in a.selectors {
        let bi = b.selectors[i]
        if (ai.has_nesting_selector != bi.has_nesting_selector) or (ai.combinator != bi.combinator) {
            return false
        }
        {
            let (ats, bts) = (ai.type_selector, bi.type_selector)
            if (ats == nil) != (bts == nil) {
                return false
            } else if (ats != nil) and (bts != nil) and not ats.equal(*bts) {
                return false
            }
        }
        if ai.subclass_selectors.length() != bi.subclass_selectors.length() {
            return false
        }
        for (j, aj) in ai.subclass_selectors {
            if not aj.equal(bi.subclass_selectors[j], check) {
                return false
            }
        }
    }
    return true
}

export struct CompoundSelector {
    export type_selector: &NamespacedName `json:"TypeSelector" xml:"TypeSelector,xdefault"`,
    export subclass_selectors: [SS] `json:"SubclassSelectors" xml:"SubclassSelectors,xdefault"`,
    export combinator: uint8 `json:"Combinator" xml:"Combinator,xdefault"`,
    export has_nesting_selector: boolean `json:"HasNestingSelector" xml:"HasNestingSelector,xdefault"`,
}

export function (sel: CompoundSelector).is_single_ampersand() -> boolean {
    return sel.has_nesting_selector and (sel.combinator == 0) and (sel.type_selector == nil) and (sel.subclass_selectors.length() == 0)
}

export function (sel: CompoundSelector).append_to_tokens(mutable tokens: [Token]) -> [Token] {
    if sel.combinator != 0 {
        when sel.combinator is {
            '>' => {
                tokens = tokens.appending(Token { kind: css_lexer::T_DELIM_GREATER_THAN, text: ">", whitespace: WHITESPACE_AFTER })
            }
            '+' => {
                tokens = tokens.appending(Token { kind: css_lexer::T_DELIM_PLUS, text: "+", whitespace: WHITESPACE_AFTER })
            }
            '~' => {
                tokens = tokens.appending(Token { kind: css_lexer::T_DELIM_TILDE, text: "~", whitespace: WHITESPACE_AFTER })
            }
            _ => {
                panic("Internal error")
            }
        }
    }
    if sel.type_selector != nil {
        tokens = sel.type_selector.append_to_tokens(tokens)
    }
    if sel.has_nesting_selector {
        tokens = tokens.appending(Token { kind: css_lexer::T_DELIM_AMPERSAND, text: "&" })
    }
    for ss in sel.subclass_selectors {
        tokens = ss.append_to_tokens(tokens)
    }
    return tokens
}

export struct NameToken {
    export text: string `json:"Text" xml:"Text,xdefault"`,
    export kind: css_lexer::T `json:"Kind" xml:"Kind,xdefault"`,
}

export struct NamespacedName {
    export namespace_prefix: &NameToken `json:"NamespacePrefix" xml:"NamespacePrefix,xdefault"`,
    export name: NameToken `json:"Name" xml:"Name,xdefault"`,
}

export function (n: NamespacedName).append_to_tokens(mutable tokens: [Token]) -> [Token] {
    if n.namespace_prefix != nil {
        tokens = tokens.appending_all([Token { kind: n.namespace_prefix.kind, text: n.namespace_prefix.text }, Token { kind: css_lexer::T_DELIM_BAR, text: "|" }])
    }
    return tokens.appending(Token { kind: n.name.kind, text: n.name.text })
}

export function (a: NamespacedName).equal(b: NamespacedName) -> boolean {
    return (a.name == b.name) and ((a.namespace_prefix == nil) == (b.namespace_prefix == nil)) and ((a.namespace_prefix == nil) or (b.namespace_prefix == nil) or (*a.namespace_prefix == *b.namespace_prefix))
}

export interface SS {
    function equal(ss: SS, check: &CrossFileEqualityCheck) -> boolean
    function hash() -> uint32
    function append_to_tokens(tokens: [Token]) -> [Token]
}

export struct SSHash {
    export name: string `json:"Name" xml:"Name,xdefault"`,
}

export function (a: &SSHash).equal(ss: SS, check: &CrossFileEqualityCheck) -> boolean {
    let (b, ok) = try_as<&SSHash>(ss)
    return ok and (a.name == b.name)
}

export function (ss: &SSHash).hash() -> uint32 {
    let mutable hash = (1 as uint32)
    hash = helpers::hash_combine_string(hash, ss.name)
    return hash
}

export function (ss: &SSHash).append_to_tokens(tokens: [Token]) -> [Token] {
    return tokens.appending(Token { kind: css_lexer::T_HASH, text: ss.name })
}

export struct SSClass {
    export name: string `json:"Name" xml:"Name,xdefault"`,
}

export function (a: &SSClass).equal(ss: SS, check: &CrossFileEqualityCheck) -> boolean {
    let (b, ok) = try_as<&SSClass>(ss)
    return ok and (a.name == b.name)
}

export function (ss: &SSClass).hash() -> uint32 {
    let mutable hash = (2 as uint32)
    hash = helpers::hash_combine_string(hash, ss.name)
    return hash
}

export function (ss: &SSClass).append_to_tokens(tokens: [Token]) -> [Token] {
    return tokens.appending_all([Token { kind: css_lexer::T_DELIM_DOT, text: "." }, Token { kind: css_lexer::T_IDENT, text: ss.name }])
}

export struct SSAttribute {
    export matcher_op: string `json:"MatcherOp" xml:"MatcherOp,xdefault"`,
    export matcher_value: string `json:"MatcherValue" xml:"MatcherValue,xdefault"`,
    export namespaced_name: NamespacedName `json:"NamespacedName" xml:"NamespacedName,xdefault"`,
    export matcher_modifier: byte `json:"MatcherModifier" xml:"MatcherModifier,xdefault"`,
}

export function (a: &SSAttribute).equal(ss: SS, check: &CrossFileEqualityCheck) -> boolean {
    let (b, ok) = try_as<&SSAttribute>(ss)
    return ok and a.namespaced_name.equal(b.namespaced_name) and (a.matcher_op == b.matcher_op) and (a.matcher_value == b.matcher_value) and (a.matcher_modifier == b.matcher_modifier)
}

export function (ss: &SSAttribute).hash() -> uint32 {
    let mutable hash = (3 as uint32)
    hash = helpers::hash_combine_string(hash, ss.namespaced_name.name.text)
    hash = helpers::hash_combine_string(hash, ss.matcher_op)
    hash = helpers::hash_combine_string(hash, ss.matcher_value)
    return hash
}

export function (ss: &SSAttribute).append_to_tokens(mutable tokens: [Token]) -> [Token] {
    let mutable children: [Token] = nil
    children = ss.namespaced_name.append_to_tokens(children)
    if ss.matcher_op != "" {
        when ss.matcher_op is {
            "=" => {
                children = children.appending(Token { kind: css_lexer::T_DELIM_EQUALS, text: "=" })
            }
            "~=" => {
                children = children.appending_all([Token { kind: css_lexer::T_DELIM_TILDE, text: "~" }, Token { kind: css_lexer::T_DELIM_EQUALS, text: "=" }])
            }
            "|=" => {
                children = children.appending_all([Token { kind: css_lexer::T_DELIM_BAR, text: "|" }, Token { kind: css_lexer::T_DELIM_EQUALS, text: "=" }])
            }
            "^=" => {
                children = children.appending_all([Token { kind: css_lexer::T_DELIM_CARET, text: "^" }, Token { kind: css_lexer::T_DELIM_EQUALS, text: "=" }])
            }
            "$=" => {
                children = children.appending_all([Token { kind: css_lexer::T_DELIM_DOLLAR, text: "$" }, Token { kind: css_lexer::T_DELIM_EQUALS, text: "=" }])
            }
            "*=" => {
                children = children.appending_all([Token { kind: css_lexer::T_DELIM_ASTERISK, text: "*" }, Token { kind: css_lexer::T_DELIM_EQUALS, text: "=" }])
            }
            _ => {
                panic("Internal error")
            }
        }
        let mutable print_as_ident = false
        if css_lexer::would_start_identifier_without_escapes(ss.matcher_value) {
            print_as_ident = true
            for c in ss.matcher_value {
                if not css_lexer::is_name_continue(c) {
                    print_as_ident = false
                    break
                }
            }
        }
        if print_as_ident {
            children = children.appending(Token { kind: css_lexer::T_IDENT, text: ss.matcher_value })
        } else {
            children = children.appending(Token { kind: css_lexer::T_STRING, text: ss.matcher_value })
        }
    }
    if ss.matcher_modifier != 0 {
        children = children.appending(Token { kind: css_lexer::T_IDENT, text: ((ss.matcher_modifier as character) as string), whitespace: WHITESPACE_BEFORE })
    }
    tokens = tokens.appending(Token { kind: css_lexer::T_OPEN_BRACKET, text: "[", children: &children })
    return tokens
}

export struct SSPseudoClass {
    export name: string `json:"Name" xml:"Name,xdefault"`,
    export args: [Token] `json:"Args" xml:"Args,xdefault"`,
    export is_element: boolean `json:"IsElement" xml:"IsElement,xdefault"`,
}

export function (a: &SSPseudoClass).equal(ss: SS, check: &CrossFileEqualityCheck) -> boolean {
    let (b, ok) = try_as<&SSPseudoClass>(ss)
    return ok and (a.name == b.name) and tokens_equal(a.args, b.args, check) and (a.is_element == b.is_element)
}

export function (ss: &SSPseudoClass).hash() -> uint32 {
    let mutable hash = (4 as uint32)
    hash = helpers::hash_combine_string(hash, ss.name)
    hash = hash_tokens(hash, ss.args)
    return hash
}

export function (ss: &SSPseudoClass).append_to_tokens(mutable tokens: [Token]) -> [Token] {
    if ss.is_element {
        tokens = tokens.appending(Token { kind: css_lexer::T_COLON, text: ":" })
    }
    if ss.args != nil {
        return tokens.appending_all([Token { kind: css_lexer::T_COLON, text: ":" }, Token { kind: css_lexer::T_FUNCTION, text: ss.name, children: &ss.args }])
    }
    return tokens.appending_all([Token { kind: css_lexer::T_COLON, text: ":" }, Token { kind: css_lexer::T_IDENT, text: ss.name }])
}
