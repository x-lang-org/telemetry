module css_printer

import fmt
import strings
import unicode.utf8
import "github.com/evanw/esbuild/internal/ast"
import "github.com/evanw/esbuild/internal/compat"
import "github.com/evanw/esbuild/internal/config"
import "github.com/evanw/esbuild/internal/css_ast"
import "github.com/evanw/esbuild/internal/css_lexer"
import "github.com/evanw/esbuild/internal/helpers"
import "github.com/evanw/esbuild/internal/sourcemap"

const QUOTE_FOR_URL: byte = 0

struct Printer {
    options: Options,
    import_records: [ast::ImportRecord],
    css: [byte],
    has_legal_comment: {string: struct {}},
    extracted_legal_comments: [string],
    json_metadata_imports: [string],
    builder: sourcemap::ChunkBuilder,
}

export struct Options {
    export input_source_map: &sourcemap::SourceMap `json:"InputSourceMap" xml:"InputSourceMap,xdefault"`,
    export line_offset_tables: [sourcemap::LineOffsetTable] `json:"LineOffsetTables" xml:"LineOffsetTables,xdefault"`,
    export unsupported_features: compat::CSSFeature `json:"UnsupportedFeatures" xml:"UnsupportedFeatures,xdefault"`,
    export minify_whitespace: boolean `json:"MinifyWhitespace" xml:"MinifyWhitespace,xdefault"`,
    export ascii_only: boolean `json:"ASCIIOnly" xml:"ASCIIOnly,xdefault"`,
    export source_map: config::SourceMap `json:"SourceMap" xml:"SourceMap,xdefault"`,
    export add_source_mappings: boolean `json:"AddSourceMappings" xml:"AddSourceMappings,xdefault"`,
    export legal_comments: config::LegalComments `json:"LegalComments" xml:"LegalComments,xdefault"`,
    export needs_metafile: boolean `json:"NeedsMetafile" xml:"NeedsMetafile,xdefault"`,
}

export struct PrintResult {
    export css: [byte] `json:"CSS" xml:"CSS,xdefault"`,
    export extracted_legal_comments: [string] `json:"ExtractedLegalComments" xml:"ExtractedLegalComments,xdefault"`,
    export json_metadata_imports: [string] `json:"JSONMetadataImports" xml:"JSONMetadataImports,xdefault"`,
    export source_map_chunk: sourcemap::Chunk `json:"SourceMapChunk" xml:"SourceMapChunk,xdefault"`,
}

export function print(tree: css_ast::AST, options: Options) -> PrintResult {
    let p = Printer { options: options, import_records: tree.import_records, builder: sourcemap::make_chunk_builder(options.input_source_map, options.line_offset_tables, options.ascii_only) }
    for rule in tree.rules {
        p.print_rule(rule, 0, false)
    }
    let mutable result = PrintResult { css: p.css, extracted_legal_comments: p.extracted_legal_comments, json_metadata_imports: p.json_metadata_imports }
    if options.source_map != config::SOURCE_MAP_NONE {
        result.source_map_chunk = p.builder.generate_chunk(p.css)
    }
    return result
}

function (mutable p: &Printer).record_import_path_for_metafile(import_record_index: uint32) {
    if p.options.needs_metafile {
        let record = p.import_records[import_record_index]
        let mutable external = ""
        if (record.flags & ast::SHOULD_NOT_BE_EXTERNAL_IN_METAFILE) == 0 {
            external = ",\n          \"external\": true"
        }
        p.json_metadata_imports = p.json_metadata_imports.appending(fmt::sprintf("\n        {\n          \"path\": %s,\n          \"kind\": %s%s\n        }", helpers::quote_for_json(record.path.text, p.options.ascii_only), helpers::quote_for_json(record.kind.string_for_metafile(), p.options.ascii_only), external))
    }
}

function (mutable p: &Printer).print_rule(rule: css_ast::Rule, mutable indent: int32, omit_trailing_semicolon: boolean) {
    {
        let (r, ok) = try_as<&css_ast::RComment>(rule.data)
        if ok {
            when p.options.legal_comments is {
                config::LEGAL_COMMENTS_NONE => {
                    return
                }
                config::LEGAL_COMMENTS_END_OF_FILE | config::LEGAL_COMMENTS_LINKED_WITH_COMMENT | config::LEGAL_COMMENTS_EXTERNAL_WITHOUT_COMMENT => {
                    if p.has_legal_comment == nil {
                        p.has_legal_comment = ({string: struct {}})::new()
                    } else {
                        {
                            let (_, ok_1) = p.has_legal_comment[r.text]
                            if ok_1 {
                                return
                            }
                        }
                    }
                    p.has_legal_comment[r.text] = struct {} {}
                    p.extracted_legal_comments = p.extracted_legal_comments.appending(r.text)
                    return
                }
            }
        }
    }
    if p.options.add_source_mappings {
        p.builder.add_source_mapping(rule.loc, "", p.css)
    }
    if not p.options.minify_whitespace {
        p.print_indent(indent)
    }
    when rule.data is {
        &css_ast::RAtCharset as r_1 => {
            p.print("@charset ")
            p.print_quoted_with_quote(r_1.encoding, '"')
            p.print(";")
        }
        &css_ast::RAtImport as r_1 => {
            if p.options.minify_whitespace {
                p.print("@import")
            } else {
                p.print("@import ")
            }
            p.print_quoted(p.import_records[r_1.import_record_index].path.text)
            p.record_import_path_for_metafile(r_1.import_record_index)
            p.print_tokens(r_1.import_conditions, PrintTokensOpts {})
            p.print(";")
        }
        &css_ast::RAtKeyframes as r_1 => {
            p.print("@")
            p.print_ident(r_1.at_token, IDENT_NORMAL, MAY_NEED_WHITESPACE_AFTER)
            p.print(" ")
            p.print_ident(r_1.name, IDENT_NORMAL, CAN_DISCARD_WHITESPACE_AFTER)
            if not p.options.minify_whitespace {
                p.print(" ")
            }
            if p.options.minify_whitespace {
                p.print("{")
            } else {
                p.print("{\n")
            }
            indent += 1
            for block in r_1.blocks {
                if not p.options.minify_whitespace {
                    p.print_indent(indent)
                }
                for (i, sel) in block.selectors {
                    if i > 0 {
                        if p.options.minify_whitespace {
                            p.print(",")
                        } else {
                            p.print(", ")
                        }
                    }
                    p.print(sel)
                }
                if not p.options.minify_whitespace {
                    p.print(" ")
                }
                p.print_rule_block(block.rules, indent)
                if not p.options.minify_whitespace {
                    p.print("\n")
                }
            }
            indent -= 1
            if not p.options.minify_whitespace {
                p.print_indent(indent)
            }
            p.print("}")
        }
        &css_ast::RKnownAt as r_1 => {
            p.print("@")
            let mutable whitespace = MAY_NEED_WHITESPACE_AFTER
            if r_1.prelude.length() == 0 {
                whitespace = CAN_DISCARD_WHITESPACE_AFTER
            }
            p.print_ident(r_1.at_token, IDENT_NORMAL, whitespace)
            if (not p.options.minify_whitespace and (r_1.rules != nil)) or (r_1.prelude.length() > 0) {
                p.print(" ")
            }
            p.print_tokens(r_1.prelude, PrintTokensOpts {})
            if r_1.rules == nil {
                p.print(";")
            } else {
                if not p.options.minify_whitespace and (r_1.prelude.length() > 0) {
                    p.print(" ")
                }
                p.print_rule_block(r_1.rules, indent)
            }
        }
        &css_ast::RUnknownAt as r_1 => {
            p.print("@")
            let mutable whitespace_1 = MAY_NEED_WHITESPACE_AFTER
            if r_1.prelude.length() == 0 {
                whitespace_1 = CAN_DISCARD_WHITESPACE_AFTER
            }
            p.print_ident(r_1.at_token, IDENT_NORMAL, whitespace_1)
            if (not p.options.minify_whitespace and (r_1.block.length() != 0)) or (r_1.prelude.length() > 0) {
                p.print(" ")
            }
            p.print_tokens(r_1.prelude, PrintTokensOpts {})
            if not p.options.minify_whitespace and (r_1.block.length() != 0) and (r_1.prelude.length() > 0) {
                p.print(" ")
            }
            if r_1.block.length() == 0 {
                p.print(";")
            } else {
                p.print_tokens(r_1.block, PrintTokensOpts {})
            }
        }
        &css_ast::RSelector as r_1 => {
            p.print_complex_selectors(r_1.selectors, indent)
            if not p.options.minify_whitespace {
                p.print(" ")
            }
            p.print_rule_block(r_1.rules, indent)
        }
        &css_ast::RQualified as r_1 => {
            let has_whitespace_after = p.print_tokens(r_1.prelude, PrintTokensOpts {})
            if not has_whitespace_after and not p.options.minify_whitespace {
                p.print(" ")
            }
            p.print_rule_block(r_1.rules, indent)
        }
        &css_ast::RDeclaration as r_1 => {
            p.print_ident(r_1.key_text, IDENT_NORMAL, CAN_DISCARD_WHITESPACE_AFTER)
            p.print(":")
            let has_whitespace_after_1 = p.print_tokens(r_1.value, PrintTokensOpts { indent: indent, is_declaration: true })
            if r_1.important {
                if not has_whitespace_after_1 and not p.options.minify_whitespace and (r_1.value.length() > 0) {
                    p.print(" ")
                }
                p.print("!important")
            }
            if not omit_trailing_semicolon {
                p.print(";")
            }
        }
        &css_ast::RBadDeclaration as r_1 => {
            p.print_tokens(r_1.tokens, PrintTokensOpts {})
            if not omit_trailing_semicolon {
                p.print(";")
            }
        }
        &css_ast::RComment as r_1 => {
            p.print_indented_comment(indent, r_1.text)
        }
        &css_ast::RAtLayer as r_1 => {
            p.print("@layer")
            for (i_1, parts) in r_1.names {
                if i_1 == 0 {
                    p.print(" ")
                } else if not p.options.minify_whitespace {
                    p.print(", ")
                } else {
                    p.print(",")
                }
                p.print(strings::join(parts, "."))
            }
            if r_1.rules == nil {
                p.print(";")
            } else {
                if not p.options.minify_whitespace {
                    p.print(" ")
                }
                p.print_rule_block(r_1.rules, indent)
            }
        }
        _ => {
            panic("Internal error")
        }
    }
    if not p.options.minify_whitespace {
        p.print("\n")
    }
}

function (p: &Printer).print_indented_comment(indent: int32, mutable text: string) {
    if not p.options.unsupported_features.has(compat::INLINE_STYLE) {
        text = helpers::escape_closing_tag(text, "/style")
    }
    loop {
        let newline = strings::index_byte(text, '\n')
        if newline == -1 {
            break
        }
        p.print(text[..<newline + 1])
        if not p.options.minify_whitespace {
            p.print_indent(indent)
        }
        text = text[newline + 1..]
    }
    p.print(text)
}

function (p: &Printer).print_rule_block(rules: [css_ast::Rule], indent: int32) {
    if p.options.minify_whitespace {
        p.print("{")
    } else {
        p.print("{\n")
    }
    for (i, decl) in rules {
        let omit_trailing_semicolon = p.options.minify_whitespace and ((i + 1) == rules.length())
        p.print_rule(decl, indent + 1, omit_trailing_semicolon)
    }
    if not p.options.minify_whitespace {
        p.print_indent(indent)
    }
    p.print("}")
}

function (p: &Printer).print_complex_selectors(selectors: [css_ast::ComplexSelector], indent: int32) {
    for (i, complex_1) in selectors {
        if i > 0 {
            if p.options.minify_whitespace {
                p.print(",")
            } else {
                p.print(",\n")
                p.print_indent(indent)
            }
        }
        for (j, compound) in complex_1.selectors {
            p.print_compound_selector(compound, j == 0, (j + 1) == complex_1.selectors.length())
        }
    }
}

function (mutable p: &Printer).print_compound_selector(sel: css_ast::CompoundSelector, is_first: boolean, is_last: boolean) {
    if not is_first and (sel.combinator == 0) {
        p.print(" ")
    }
    if sel.combinator != 0 {
        if not is_first and not p.options.minify_whitespace {
            p.print(" ")
        }
        p.css = p.css.appending(sel.combinator)
        if not p.options.minify_whitespace {
            p.print(" ")
        }
    }
    if sel.has_nesting_selector {
        p.print("&")
    }
    if sel.type_selector != nil {
        let mutable whitespace = MAY_NEED_WHITESPACE_AFTER
        if sel.subclass_selectors.length() > 0 {
            whitespace = CAN_DISCARD_WHITESPACE_AFTER
        }
        p.print_namespaced_name(*sel.type_selector, whitespace)
    }
    for (i, sub) in sel.subclass_selectors {
        let mutable whitespace_1 = MAY_NEED_WHITESPACE_AFTER
        if (i + 1) < sel.subclass_selectors.length() {
            whitespace_1 = CAN_DISCARD_WHITESPACE_AFTER
        }
        when sub is {
            &css_ast::SSHash as s => {
                p.print("#")
                p.print_ident(s.name, IDENT_NORMAL, whitespace_1)
            }
            &css_ast::SSClass as s => {
                p.print(".")
                p.print_ident(s.name, IDENT_NORMAL, whitespace_1)
            }
            &css_ast::SSAttribute as s => {
                p.print("[")
                p.print_namespaced_name(s.namespaced_name, CAN_DISCARD_WHITESPACE_AFTER)
                if s.matcher_op != "" {
                    p.print(s.matcher_op)
                    let mutable print_as_ident = false
                    if css_lexer::would_start_identifier_without_escapes(s.matcher_value) {
                        print_as_ident = true
                        for c in s.matcher_value {
                            if not css_lexer::is_name_continue(c) {
                                print_as_ident = false
                                break
                            }
                        }
                    }
                    if print_as_ident {
                        p.print_ident(s.matcher_value, IDENT_NORMAL, CAN_DISCARD_WHITESPACE_AFTER)
                    } else {
                        p.print_quoted(s.matcher_value)
                    }
                }
                if s.matcher_modifier != 0 {
                    p.print(" ")
                    p.print(((s.matcher_modifier as character) as string))
                }
                p.print("]")
            }
            &css_ast::SSPseudoClass as s => {
                p.print_pseudo_class_selector(*s, whitespace_1)
            }
        }
    }
}

function (p: &Printer).print_namespaced_name(ns_name: css_ast::NamespacedName, whitespace: TrailingWhitespace) {
    if ns_name.namespace_prefix != nil {
        when ns_name.namespace_prefix.kind is {
            css_lexer::T_IDENT => {
                p.print_ident(ns_name.namespace_prefix.text, IDENT_NORMAL, CAN_DISCARD_WHITESPACE_AFTER)
            }
            css_lexer::T_DELIM_ASTERISK => {
                p.print("*")
            }
            _ => {
                panic("Internal error")
            }
        }
        p.print("|")
    }
    when ns_name.name.kind is {
        css_lexer::T_IDENT => {
            p.print_ident(ns_name.name.text, IDENT_NORMAL, whitespace)
        }
        css_lexer::T_DELIM_ASTERISK => {
            p.print("*")
        }
        css_lexer::T_DELIM_AMPERSAND => {
            p.print("&")
        }
        _ => {
            panic("Internal error")
        }
    }
}

function (p: &Printer).print_pseudo_class_selector(pseudo: css_ast::SSPseudoClass, whitespace: TrailingWhitespace) {
    if pseudo.is_element {
        p.print("::")
    } else {
        p.print(":")
    }
    if pseudo.args != nil {
        p.print_ident(pseudo.name, IDENT_NORMAL, CAN_DISCARD_WHITESPACE_AFTER)
        p.print("(")
        p.print_tokens(pseudo.args, PrintTokensOpts {})
        p.print(")")
    } else {
        p.print_ident(pseudo.name, IDENT_NORMAL, whitespace)
    }
}

function (mutable p: &Printer).print(text: string) {
    p.css = p.css.extend(text)
}

function best_quote_char_for_string(text: string, for_url: boolean) -> byte {
    let mutable for_url_cost = 0
    let mutable single_cost = 2
    let mutable double_cost = 2
    for c in text {
        when c is {
            '\'' => {
                for_url_cost += 1
                single_cost += 1
            }
            '"' => {
                for_url_cost += 1
                double_cost += 1
            }
            '(' | ')' | ' ' | '\t' => {
                for_url_cost += 1
            }
            '\\' | '\n' | '\r' | '\f' => {
                for_url_cost += 1
                single_cost += 1
                double_cost += 1
            }
        }
    }
    if for_url and (for_url_cost < single_cost) and (for_url_cost < double_cost) {
        return QUOTE_FOR_URL
    }
    if single_cost < double_cost {
        return '\''
    }
    return '"'
}

function (p: &Printer).print_quoted(text: string) {
    p.print_quoted_with_quote(text, best_quote_char_for_string(text, false))
}

type EscapeKind = uint8

const ESCAPE_NONE: EscapeKind = 0
const ESCAPE_BACKSLASH: EscapeKind = 1
const ESCAPE_HEX: EscapeKind = 2

function (mutable p: &Printer).print_with_escape(mutable c: character, mutable escape: EscapeKind, remaining_text: string, may_need_whitespace_after: boolean) {
    let temp: [byte; utf8::UTF_MAX] = ([byte; utf8::UTF_MAX])::zero()
    if (escape == ESCAPE_BACKSLASH) and (((c >= '0') and (c <= '9')) or ((c >= 'a') and (c <= 'f')) or ((c >= 'A') and (c <= 'F'))) {
        escape = ESCAPE_HEX
    }
    when escape is {
        ESCAPE_NONE => {
            let width = utf8::encode_rune(temp[..], c)
            p.css = p.css.extend(temp[..<width])
        }
        ESCAPE_BACKSLASH => {
            p.css = p.css.appending('\\')
            let width_1 = utf8::encode_rune(temp[..], c)
            p.css = p.css.extend(temp[..<width_1])
        }
        ESCAPE_HEX => {
            let text = fmt::sprintf("\\%x", c)
            p.css = p.css.extend(text)
            if text.length() < (1 + 6) {
                {
                    let next = utf8::rune_len(c)
                    if next < remaining_text.length() {
                        c = (remaining_text[next] as character)
                        if (c == ' ') or (c == '\t') or ((c >= '0') and (c <= '9')) or ((c >= 'a') and (c <= 'f')) or ((c >= 'A') and (c <= 'F')) {
                            p.css = p.css.appending(' ')
                        }
                    } else if may_need_whitespace_after {
                        p.css = p.css.appending(' ')
                    }
                }
            }
        }
    }
}

// Note: This function is hot in profiles
function (mutable p: &Printer).print_quoted_with_quote(text: string, quote: byte) {
    if quote != QUOTE_FOR_URL {
        p.css = p.css.appending(quote)
    }
    let n = text.length()
    let mutable i = 0
    let mutable run_start = 0
    while i < n {
        let (c, width) = utf8::decode_rune_in_string(text[i..])
        let mutable escape = ESCAPE_NONE
        when c is {
            '\x00' | '\r' | '\n' | '\f' => {
                escape = ESCAPE_HEX
            }
            '\\' | (quote as character) => {
                escape = ESCAPE_BACKSLASH
            }
            '(' | ')' | ' ' | '\t' | '"' | '\'' => {
                if quote == QUOTE_FOR_URL {
                    escape = ESCAPE_BACKSLASH
                }
            }
            '/' => {
                if not p.options.unsupported_features.has(compat::INLINE_STYLE) and (i >= 1) and (text[i - 1] == '<') and ((i + 6) <= text.length()) and strings::equal_fold(text[i + 1..<i + 6], "style") {
                    escape = ESCAPE_BACKSLASH
                }
            }
            _ => {
                if (p.options.ascii_only and (c >= 0x80)) or (c == '\uFEFF') {
                    escape = ESCAPE_HEX
                }
            }
        }
        if escape != ESCAPE_NONE {
            if run_start < i {
                p.css = p.css.extend(text[run_start..<i])
            }
            p.print_with_escape(c, escape, text[i..], false)
            run_start = i + width
        }
        i += width
    }
    if run_start < n {
        p.css = p.css.extend(text[run_start..])
    }
    if quote != QUOTE_FOR_URL {
        p.css = p.css.appending(quote)
    }
}

type IdentMode = uint8

const IDENT_NORMAL: IdentMode = 0
const IDENT_HASH: IdentMode = 1
const IDENT_DIMENSION_UNIT: IdentMode = 2
const IDENT_DIMENSION_UNIT_AFTER_EXPONENT: IdentMode = 3

type TrailingWhitespace = uint8

const MAY_NEED_WHITESPACE_AFTER: TrailingWhitespace = 0
const CAN_DISCARD_WHITESPACE_AFTER: TrailingWhitespace = 1

// Note: This function is hot in profiles
function (mutable p: &Printer).print_ident(text: string, mode: IdentMode, whitespace: TrailingWhitespace) {
    let n = text.length()
    let mutable initial_escape = ESCAPE_NONE
    when mode is {
        IDENT_NORMAL => {
            if not css_lexer::would_start_identifier_without_escapes(text) {
                initial_escape = ESCAPE_BACKSLASH
            }
        }
        IDENT_DIMENSION_UNIT | IDENT_DIMENSION_UNIT_AFTER_EXPONENT => {
            if not css_lexer::would_start_identifier_without_escapes(text) {
                initial_escape = ESCAPE_BACKSLASH
            } else if n > 0 {
                {
                    let c = text[0]
                    if (c >= '0') and (c <= '9') {
                        initial_escape = ESCAPE_HEX
                    } else if ((c == 'e') or (c == 'E')) and (mode != IDENT_DIMENSION_UNIT_AFTER_EXPONENT) {
                        if (n >= 2) and (text[1] >= '0') and (text[1] <= '9') {
                            initial_escape = ESCAPE_HEX
                        } else if (n >= 3) and (text[1] == '-') and (text[2] >= '0') and (text[2] <= '9') {
                            initial_escape = ESCAPE_HEX
                        }
                    }
                }
            }
        }
    }
    if initial_escape == ESCAPE_NONE {
        {
            let mutable i = 0
            while i < n {
                {
                    let c_1 = text[i]
                    if (c_1 >= 0x80) or not css_lexer::is_name_continue((c_1 as character)) {
                        jump 'slow_path
                    }
                }
                i += 1
            }
        }
        p.css = p.css.extend(text)
        return
        label 'slow_path:
    }
    for (i_1, c_2) in text {
        let mutable escape = ESCAPE_NONE
        if p.options.ascii_only and (c_2 >= 0x80) {
            escape = ESCAPE_HEX
        } else if (c_2 == '\r') or (c_2 == '\n') or (c_2 == '\f') or (c_2 == '\uFEFF') {
            escape = ESCAPE_HEX
        } else {
            if not css_lexer::is_name_continue(c_2) {
                escape = ESCAPE_BACKSLASH
            }
            if (i_1 == 0) and (initial_escape != ESCAPE_NONE) {
                escape = initial_escape
            }
        }
        let may_need_whitespace_after = (whitespace == MAY_NEED_WHITESPACE_AFTER) and (escape != ESCAPE_NONE) and ((i_1 + utf8::rune_len(c_2)) == n)
        p.print_with_escape(c_2, escape, text[i_1..], may_need_whitespace_after)
    }
}

function (mutable p: &Printer).print_indent(indent: int32) {
    {
        let (mutable i, n) = (0, (indent as integer))
        while i < n {
            p.css = p.css.extend("  ")
            i += 1
        }
    }
}

struct PrintTokensOpts {
    indent: int32,
    is_declaration: boolean,
}

function (p: &Printer).print_tokens(tokens: [css_ast::Token], opts: PrintTokensOpts) -> boolean {
    let mutable has_whitespace_after = (tokens.length() > 0) and ((tokens[0].whitespace & css_ast::WHITESPACE_BEFORE) != 0)
    let mutable is_multi_line_value = false
    if not p.options.minify_whitespace and opts.is_declaration {
        let mutable comma_count = 0
        for t in tokens {
            if t.kind == css_lexer::T_COMMA {
                comma_count += 1
            }
        }
        is_multi_line_value = comma_count >= 2
    }
    for (i, t_1) in tokens {
        if t_1.kind == css_lexer::T_WHITESPACE {
            has_whitespace_after = true
            continue
        }
        if has_whitespace_after {
            if is_multi_line_value and ((i == 0) or (tokens[i - 1].kind == css_lexer::T_COMMA)) {
                p.print("\n")
                p.print_indent(opts.indent + 1)
            } else {
                p.print(" ")
            }
        }
        has_whitespace_after = ((t_1.whitespace & css_ast::WHITESPACE_AFTER) != 0) or (((i + 1) < tokens.length()) and ((tokens[i + 1].whitespace & css_ast::WHITESPACE_BEFORE) != 0))
        let mutable whitespace = MAY_NEED_WHITESPACE_AFTER
        if not has_whitespace_after {
            whitespace = CAN_DISCARD_WHITESPACE_AFTER
        }
        when t_1.kind is {
            css_lexer::T_IDENT => {
                p.print_ident(t_1.text, IDENT_NORMAL, whitespace)
            }
            css_lexer::T_FUNCTION => {
                p.print_ident(t_1.text, IDENT_NORMAL, whitespace)
                p.print("(")
            }
            css_lexer::T_DIMENSION => {
                let value = t_1.dimension_value()
                p.print(value)
                let mutable mode = IDENT_DIMENSION_UNIT
                if strings::contains_any(value, "eE") {
                    mode = IDENT_DIMENSION_UNIT_AFTER_EXPONENT
                }
                p.print_ident(t_1.dimension_unit(), mode, whitespace)
            }
            css_lexer::T_AT_KEYWORD => {
                p.print("@")
                p.print_ident(t_1.text, IDENT_NORMAL, whitespace)
            }
            css_lexer::T_HASH => {
                p.print("#")
                p.print_ident(t_1.text, IDENT_HASH, whitespace)
            }
            css_lexer::T_STRING => {
                p.print_quoted(t_1.text)
            }
            css_lexer::TURL => {
                let text = p.import_records[t_1.import_record_index].path.text
                p.print("url(")
                p.print_quoted_with_quote(text, best_quote_char_for_string(text, true))
                p.print(")")
                p.record_import_path_for_metafile(t_1.import_record_index)
            }
            css_lexer::T_UNTERMINATED_STRING => {
                p.print(t_1.text)
                p.print("\n")
                if not p.options.minify_whitespace {
                    p.print_indent(opts.indent)
                }
                has_whitespace_after = false
            }
            _ => {
                p.print(t_1.text)
            }
        }
        if t_1.children != nil {
            p.print_tokens(*t_1.children, PrintTokensOpts {})
            when t_1.kind is {
                css_lexer::T_FUNCTION => {
                    p.print(")")
                }
                css_lexer::T_OPEN_PAREN => {
                    p.print(")")
                }
                css_lexer::T_OPEN_BRACE => {
                    p.print("}")
                }
                css_lexer::T_OPEN_BRACKET => {
                    p.print("]")
                }
            }
        }
    }
    if has_whitespace_after {
        p.print(" ")
    }
    return has_whitespace_after
}
