module js_printer

import bytes
import fmt
import math
import strconv
import strings
import unicode.utf8
import "github.com/evanw/esbuild/internal/ast"
import "github.com/evanw/esbuild/internal/compat"
import "github.com/evanw/esbuild/internal/config"
import "github.com/evanw/esbuild/internal/helpers"
import "github.com/evanw/esbuild/internal/js_ast"
import "github.com/evanw/esbuild/internal/logger"
import "github.com/evanw/esbuild/internal/renamer"
import "github.com/evanw/esbuild/internal/sourcemap"

let positive_infinity = math::inf(1)

let negative_infinity = math::inf(-1)

const HEX_CHARS = "0123456789ABCDEF"

const FIRST_ASCII = 0x20

const LAST_ASCII = 0x7E

const FIRST_HIGH_SURROGATE = 0xD800

const LAST_HIGH_SURROGATE = 0xDBFF

const FIRST_LOW_SURROGATE = 0xDC00

const LAST_LOW_SURROGATE = 0xDFFF

export function quote_identifier(mutable js: [byte], name: string, unsupported_features: compat::JSFeature) -> [byte] {
    let mutable is_ascii = false
    let mutable ascii_start = 0
    for (i, c) in name {
        if (c >= FIRST_ASCII) and (c <= LAST_ASCII) {
            if not is_ascii {
                is_ascii = true
                ascii_start = i
            }
        } else {
            if is_ascii {
                js = js.extend(name[ascii_start..<i])
                is_ascii = false
            }
            if c <= 0xFFFF {
                js = js.appending_all(['\\', 'u', HEX_CHARS[c >> 12], HEX_CHARS[(c >> 8) & 15], HEX_CHARS[(c >> 4) & 15], HEX_CHARS[c & 15]])
            } else if not unsupported_features.has(compat::UNICODE_ESCAPES) {
                js = js.extend(fmt::sprintf("\\u{%X}", c))
            } else {
                panic("Internal error: Cannot encode identifier: Unicode escapes are unsupported")
            }
        }
    }
    if is_ascii {
        js = js.extend(name[ascii_start..])
    }
    return js
}

function (mutable p: &Printer).print_unquoted_utf16(text: [uint16], quote: character) {
    let temp = ([byte])::with_length(utf8::UTF_MAX)
    let mutable js = p.js
    let mutable i = 0
    let n = text.length()
    while i < n {
        let c = text[i]
        i += 1
        when c is {
            '\x00' => {
                if (i < n) and (text[i] >= '0') and (text[i] <= '9') {
                    js = js.extend("\\x00")
                } else {
                    js = js.extend("\\0")
                }
            }
            '\x07' => {
                js = js.extend("\\x07")
            }
            '\b' => {
                js = js.extend("\\b")
            }
            '\f' => {
                js = js.extend("\\f")
            }
            '\n' => {
                if quote == '`' {
                    js = js.appending('\n')
                } else {
                    js = js.extend("\\n")
                }
            }
            '\r' => {
                js = js.extend("\\r")
            }
            '\v' => {
                js = js.extend("\\v")
            }
            '\x1B' => {
                js = js.extend("\\x1B")
            }
            '\\' => {
                js = js.extend("\\\\")
            }
            '/' => {
                if not p.options.unsupported_features.has(compat::INLINE_SCRIPT) and (i >= 2) and (text[i - 2] == '<') and ((i + 6) <= text.length()) {
                    let script = "script"
                    let mutable matches = true
                    {
                        let mutable j = 0
                        while j < 6 {
                            let mutable a = text[i + j]
                            let b = (script[j] as uint16)
                            if (a >= 'A') and (a <= 'Z') {
                                a += 'a' - 'A'
                            }
                            if a != b {
                                matches = false
                                break
                            }
                            j += 1
                        }
                    }
                    if matches {
                        js = js.appending('\\')
                    }
                }
                js = js.appending('/')
            }
            '\'' => {
                if quote == '\'' {
                    js = js.appending('\\')
                }
                js = js.appending('\'')
            }
            '"' => {
                if quote == '"' {
                    js = js.appending('\\')
                }
                js = js.appending('"')
            }
            '`' => {
                if quote == '`' {
                    js = js.appending('\\')
                }
                js = js.appending('`')
            }
            '$' => {
                if (quote == '`') and (i < n) and (text[i] == '{') {
                    js = js.appending('\\')
                }
                js = js.appending('$')
            }
            '\u2028' => {
                js = js.extend("\\u2028")
            }
            '\u2029' => {
                js = js.extend("\\u2029")
            }
            '\uFEFF' => {
                js = js.extend("\\uFEFF")
            }
            _ => {
                when {
                    (c <= LAST_ASCII) => {
                        js = js.appending((c as byte))
                    }
                    ((c >= FIRST_HIGH_SURROGATE) and (c <= LAST_HIGH_SURROGATE)) => {
                        if i < n {
                            let c2 = text[i]
                            if (c2 >= FIRST_LOW_SURROGATE) and (c2 <= LAST_LOW_SURROGATE) {
                                let r = ((c as character) << 10) + (c2 as character) + (0x10000 - (FIRST_HIGH_SURROGATE << 10) - FIRST_LOW_SURROGATE)
                                i += 1
                                if p.options.ascii_only {
                                    if not p.options.unsupported_features.has(compat::UNICODE_ESCAPES) {
                                        js = js.extend(fmt::sprintf("\\u{%X}", r))
                                    } else {
                                        js = js.appending_all(['\\', 'u', HEX_CHARS[c >> 12], HEX_CHARS[(c >> 8) & 15], HEX_CHARS[(c >> 4) & 15], HEX_CHARS[c & 15], '\\', 'u', HEX_CHARS[c2 >> 12], HEX_CHARS[(c2 >> 8) & 15], HEX_CHARS[(c2 >> 4) & 15], HEX_CHARS[c2 & 15]])
                                    }
                                    continue
                                }
                                let width = utf8::encode_rune(temp, r)
                                js = js.extend(temp[..<width])
                                continue
                            }
                        }
                        js = js.appending_all(['\\', 'u', HEX_CHARS[c >> 12], HEX_CHARS[(c >> 8) & 15], HEX_CHARS[(c >> 4) & 15], HEX_CHARS[c & 15]])
                    }
                    (((c >= FIRST_LOW_SURROGATE) and (c <= LAST_LOW_SURROGATE)) or (p.options.ascii_only and (c > 0xFF))) => {
                        js = js.appending_all(['\\', 'u', HEX_CHARS[c >> 12], HEX_CHARS[(c >> 8) & 15], HEX_CHARS[(c >> 4) & 15], HEX_CHARS[c & 15]])
                    }
                    p.options.ascii_only => {
                        js = js.appending_all(['\\', 'x', HEX_CHARS[c >> 4], HEX_CHARS[c & 15]])
                    }
                    _ => {
                        let width_1 = utf8::encode_rune(temp, (c as character))
                        js = js.extend(temp[..<width_1])
                    }
                }
            }
        }
    }
    p.js = js
}

// Use JS strings for JSX attributes that need escape characters. Technically
// the JSX specification doesn't say anything about using XML character escape
// sequences, so JSX implementations may not be able to consume them. See
// https://facebook.github.io/jsx/ for the specification.
function (p: &Printer).can_print_text_as_jsx_attribute(text: [uint16]) -> (string, boolean) {
    let mutable single = true
    let mutable double = true
    for c in text {
        if c < FIRST_ASCII {
            return ("", false)
        }
        if p.options.ascii_only and (c > LAST_ASCII) {
            return ("", false)
        }
        when c is {
            '&' => {
                return ("", false)
            }
            '"' => {
                double = false
                if not single {
                    break
                }
            }
            '\'' => {
                single = false
                if not double {
                    break
                }
            }
        }
    }
    if double {
        return ("\"", true)
    }
    if single {
        return ("'", true)
    }
    return ("", false)
}

// Use JS strings for text inside JSX elements that need escape characters.
// Technically the JSX specification doesn't say anything about using XML
// character escape sequences, so JSX implementations may not be able to
// consume them. See https://facebook.github.io/jsx/ for the specification.
function (p: &Printer).can_print_text_as_jsx_child(text: [uint16]) -> boolean {
    for c in text {
        if c < FIRST_ASCII {
            return false
        }
        if p.options.ascii_only and (c > LAST_ASCII) {
            return false
        }
        when c is {
            '&' | '<' | '>' | '{' | '}' => {
                return false
            }
        }
    }
    return true
}

// JSX tag syntax doesn't support character escapes so non-ASCII identifiers
// must be printed as UTF-8 even when the charset is set to ASCII.
function (p: &Printer).print_jsx_tag(tag_or_nil: js_ast::Expr) {
    when tag_or_nil.data is {
        &js_ast::EString as e => {
            p.add_source_mapping(tag_or_nil.loc)
            p.print(helpers::utf16_to_string(e.value))
        }
        &js_ast::EIdentifier as e => {
            let name = p.renamer.name_for_symbol(e.ref)
            p.add_source_mapping_for_name(tag_or_nil.loc, name, e.ref)
            p.print(name)
        }
        &js_ast::EDot as e => {
            p.print_jsx_tag(e.target)
            p.print(".")
            p.add_source_mapping(e.name_loc)
            p.print(e.name)
        }
        _ => {
            if tag_or_nil.data != nil {
                p.print_expr(tag_or_nil, js_ast::L_LOWEST, 0)
            }
        }
    }
}

struct Printer {
    symbols: js_ast::SymbolMap,
    is_unbound: (js_ast::Ref) -> boolean,
    renamer: renamer::Renamer,
    import_records: [ast::ImportRecord],
    call_target: js_ast::E,
    expr_comments: {logger::Loc: [string]},
    printed_expr_comments: {logger::Loc: boolean},
    has_legal_comment: {string: struct {}},
    extracted_legal_comments: [string],
    js: [byte],
    json_metadata_imports: [string],
    binary_expr_stack: [BinaryExprVisitor],
    options: Options,
    builder: sourcemap::ChunkBuilder,
    stmt_start: integer,
    export_default_start: integer,
    arrow_expr_start: integer,
    for_of_init_start: integer,
    prev_op_end: integer,
    need_space_before_dot: integer,
    prev_reg_exp_end: integer,
    no_leading_newline_here: integer,
    int_to_bytes_buffer: [byte; 64],
    needs_semicolon: boolean,
    prev_op: js_ast::OpCode,
    module_type: js_ast::ModuleType,
}

function (mutable p: &Printer).print(text: string) {
    p.js = p.js.extend(text)
}

// This is the same as "print(string(bytes))" without any unnecessary temporary
// allocations
function (mutable p: &Printer).print_bytes(bytes_1: [byte]) {
    p.js = p.js.extend(bytes_1)
}

function (p: &Printer).print_quoted_utf8(text: string, allow_backtick: boolean) {
    p.print_quoted_utf16(helpers::string_to_utf16(text), allow_backtick)
}

function (p: &Printer).add_source_mapping(loc: logger::Loc) {
    if p.options.add_source_mappings {
        p.builder.add_source_mapping(loc, "", p.js)
    }
}

function (p: &Printer).add_source_mapping_for_name(loc: logger::Loc, name: string, ref: js_ast::Ref) {
    if p.options.add_source_mappings {
        {
            let original_name = p.symbols.get(js_ast::follow_symbols(p.symbols, ref)).original_name
            if original_name != name {
                p.builder.add_source_mapping(loc, original_name, p.js)
            } else {
                p.builder.add_source_mapping(loc, "", p.js)
            }
        }
    }
}

function (p: &Printer).print_indent() {
    if not p.options.minify_whitespace {
        {
            let mutable i = 0
            while i < p.options.indent {
                p.print("  ")
                i += 1
            }
        }
    }
}

function (p: &Printer).mangled_prop_name(mutable ref: js_ast::Ref) -> string {
    ref = js_ast::follow_symbols(p.symbols, ref)
    {
        let (name, ok) = p.options.mangled_props[ref]
        if ok {
            return name
        }
    }
    return p.renamer.name_for_symbol(ref)
}

function (p: &Printer).print_clause_alias(alias_: string) {
    if js_ast::is_identifier(alias_) {
        p.print_space_before_identifier()
        p.print_identifier(alias_)
    } else {
        p.print_quoted_utf8(alias_, false)
    }
}

export function can_escape_identifier(name: string, unsupported_features: compat::JSFeature, ascii_only: boolean) -> boolean {
    return js_ast::is_identifier_es5_and_es_next(name) and (not ascii_only or not unsupported_features.has(compat::UNICODE_ESCAPES) or not helpers::contains_non_bmp_code_point(name))
}

function (p: &Printer).can_print_identifier(name: string) -> boolean {
    return js_ast::is_identifier_es5_and_es_next(name) and (not p.options.ascii_only or not p.options.unsupported_features.has(compat::UNICODE_ESCAPES) or not helpers::contains_non_bmp_code_point(name))
}

function (p: &Printer).can_print_identifier_utf16(name: [uint16]) -> boolean {
    return js_ast::is_identifier_es5_and_es_next_utf16(name) and (not p.options.ascii_only or not p.options.unsupported_features.has(compat::UNICODE_ESCAPES) or not helpers::contains_non_bmp_code_point_utf16(name))
}

function (mutable p: &Printer).print_identifier(name: string) {
    if p.options.ascii_only {
        p.js = quote_identifier(p.js, name, p.options.unsupported_features)
    } else {
        p.print(name)
    }
}

// This is the same as "printIdentifier(StringToUTF16(bytes))" without any
// unnecessary temporary allocations
function (mutable p: &Printer).print_identifier_utf16(name: [uint16]) {
    let temp: [byte; utf8::UTF_MAX] = ([byte; utf8::UTF_MAX])::zero()
    let n = name.length()
    {
        let mutable i = 0
        while i < n {
            let mutable c = (name[i] as character)
            if (c >= FIRST_HIGH_SURROGATE) and (c <= LAST_HIGH_SURROGATE) and ((i + 1) < n) {
                {
                    let c2 = (name[i + 1] as character)
                    if (c2 >= FIRST_LOW_SURROGATE) and (c2 <= LAST_LOW_SURROGATE) {
                        c = (c << 10) + c2 + (0x10000 - (FIRST_HIGH_SURROGATE << 10) - FIRST_LOW_SURROGATE)
                        i += 1
                    }
                }
            }
            if p.options.ascii_only and (c > LAST_ASCII) {
                if c <= 0xFFFF {
                    p.js = p.js.appending_all(['\\', 'u', HEX_CHARS[c >> 12], HEX_CHARS[(c >> 8) & 15], HEX_CHARS[(c >> 4) & 15], HEX_CHARS[c & 15]])
                } else if not p.options.unsupported_features.has(compat::UNICODE_ESCAPES) {
                    p.js = p.js.extend(fmt::sprintf("\\u{%X}", c))
                } else {
                    panic("Internal error: Cannot encode identifier: Unicode escapes are unsupported")
                }
                i += 1
                continue
            }
            let width = utf8::encode_rune(temp[..], c)
            p.js = p.js.extend(temp[..<width])
            i += 1
        }
    }
}

function (p: &Printer).print_number(value: float, level: js_ast::L) {
    let abs_value = math::abs(value)
    if value != value {
        p.print_space_before_identifier()
        p.print("NaN")
    } else if (value == positive_infinity) or (value == negative_infinity) {
        let wrap = (p.options.minify_syntax and (level >= js_ast::L_MULTIPLY)) or ((value == negative_infinity) and (level >= js_ast::L_PREFIX))
        if wrap {
            p.print("(")
        }
        if value == negative_infinity {
            p.print_space_before_operator(js_ast::UN_OP_NEG)
            p.print("-")
        } else {
            p.print_space_before_identifier()
        }
        if not p.options.minify_syntax {
            p.print("Infinity")
        } else if p.options.minify_whitespace {
            p.print("1/0")
        } else {
            p.print("1 / 0")
        }
        if wrap {
            p.print(")")
        }
    } else {
        if not math::signbit(value) {
            p.print_space_before_identifier()
            p.print_non_negative_float(abs_value)
        } else if level >= js_ast::L_PREFIX {
            p.print("(-")
            p.print_non_negative_float(abs_value)
            p.print(")")
        } else {
            p.print_space_before_operator(js_ast::UN_OP_NEG)
            p.print("-")
            p.print_non_negative_float(abs_value)
        }
    }
}

function (p: &Printer).will_print_expr_comments_at_loc(loc: logger::Loc) -> boolean {
    return not p.options.minify_whitespace and (p.expr_comments[loc] != nil) and not p.printed_expr_comments[loc]
}

function (p: &Printer).will_print_expr_comments_for_any_of(exprs: [js_ast::Expr]) -> boolean {
    for expr in exprs {
        if p.will_print_expr_comments_at_loc(expr.loc) {
            return true
        }
    }
    return false
}

function (mutable p: &Printer).print_binding(binding: js_ast::Binding) {
    when binding.data is {
        &js_ast::BMissing => {
            p.add_source_mapping(binding.loc)
        }
        &js_ast::BIdentifier as b => {
            let name = p.renamer.name_for_symbol(b.ref)
            p.print_space_before_identifier()
            p.add_source_mapping_for_name(binding.loc, name, b.ref)
            p.print_identifier(name)
        }
        &js_ast::BArray as b => {
            let mutable is_multi_line = ((b.items.length() > 0) and not b.is_single_line) or p.will_print_expr_comments_at_loc(b.close_bracket_loc)
            if not p.options.minify_whitespace and not is_multi_line {
                for item in b.items {
                    if p.will_print_expr_comments_at_loc(item.loc) {
                        is_multi_line = true
                        break
                    }
                }
            }
            p.add_source_mapping(binding.loc)
            p.print("[")
            if (b.items.length() > 0) or is_multi_line {
                if is_multi_line {
                    p.options.indent += 1
                }
                for (i, item_1) in b.items {
                    if i != 0 {
                        p.print(",")
                        if not is_multi_line {
                            p.print_space()
                        }
                    }
                    if is_multi_line {
                        p.print_newline()
                        p.print_indent()
                    }
                    p.print_expr_comments_at_loc(item_1.loc)
                    if b.has_spread and ((i + 1) == b.items.length()) {
                        p.add_source_mapping(item_1.loc)
                        p.print("...")
                        p.print_expr_comments_at_loc(item_1.binding.loc)
                    }
                    p.print_binding(item_1.binding)
                    if item_1.default_value_or_nil.data != nil {
                        p.print_space()
                        p.print("=")
                        p.print_space()
                        p.print_expr_without_leading_newline(item_1.default_value_or_nil, js_ast::L_COMMA, 0)
                    }
                    {
                        let (_, ok) = try_as<&js_ast::BMissing>(item_1.binding.data)
                        if ok and (i == (b.items.length() - 1)) {
                            p.print(",")
                        }
                    }
                }
                if is_multi_line {
                    p.print_newline()
                    p.print_expr_comments_after_close_token_at_loc(b.close_bracket_loc)
                    p.options.indent -= 1
                    p.print_indent()
                }
            }
            p.add_source_mapping(b.close_bracket_loc)
            p.print("]")
        }
        &js_ast::BObject as b => {
            let mutable is_multi_line_1 = ((b.properties.length() > 0) and not b.is_single_line) or p.will_print_expr_comments_at_loc(b.close_brace_loc)
            if not p.options.minify_whitespace and not is_multi_line_1 {
                for property in b.properties {
                    if p.will_print_expr_comments_at_loc(property.loc) {
                        is_multi_line_1 = true
                        break
                    }
                }
            }
            p.add_source_mapping(binding.loc)
            p.print("{")
            if (b.properties.length() > 0) or is_multi_line_1 {
                if is_multi_line_1 {
                    p.options.indent += 1
                }
                for (i_1, property_1) in b.properties {
                    if i_1 != 0 {
                        p.print(",")
                    }
                    if is_multi_line_1 {
                        p.print_newline()
                        p.print_indent()
                    } else {
                        p.print_space()
                    }
                    p.print_expr_comments_at_loc(property_1.loc)
                    if property_1.is_spread {
                        p.add_source_mapping(property_1.loc)
                        p.print("...")
                        p.print_expr_comments_at_loc(property_1.value.loc)
                    } else {
                        if property_1.is_computed {
                            p.add_source_mapping(property_1.loc)
                            let mutable is_multi_line_2 = p.will_print_expr_comments_at_loc(property_1.key.loc) or p.will_print_expr_comments_at_loc(property_1.close_bracket_loc)
                            p.print("[")
                            if is_multi_line_2 {
                                p.print_newline()
                                p.options.indent += 1
                                p.print_indent()
                            }
                            p.print_expr(property_1.key, js_ast::L_COMMA, 0)
                            if is_multi_line_2 {
                                p.print_newline()
                                p.print_expr_comments_after_close_token_at_loc(property_1.close_bracket_loc)
                                p.options.indent -= 1
                                p.print_indent()
                            }
                            if property_1.close_bracket_loc.start > property_1.loc.start {
                                p.add_source_mapping(property_1.close_bracket_loc)
                            }
                            p.print("]:")
                            p.print_space()
                            p.print_binding(property_1.value)
                            if property_1.default_value_or_nil.data != nil {
                                p.print_space()
                                p.print("=")
                                p.print_space()
                                p.print_expr_without_leading_newline(property_1.default_value_or_nil, js_ast::L_COMMA, 0)
                            }
                            continue
                        }
                        {
                            let (str, ok_1) = try_as<&js_ast::EString>(property_1.key.data)
                            if ok_1 and not property_1.prefer_quoted_key and p.can_print_identifier_utf16(str.value) {
                                {
                                    let (id, ok_2) = try_as<&js_ast::BIdentifier>(property_1.value.data)
                                    if ok_2 and not p.will_print_expr_comments_at_loc(property_1.value.loc) and helpers::utf16_equals_string(str.value, p.renamer.name_for_symbol(id.ref)) {
                                        if p.options.add_source_mappings {
                                            p.add_source_mapping_for_name(property_1.key.loc, helpers::utf16_to_string(str.value), id.ref)
                                        }
                                        p.print_identifier_utf16(str.value)
                                        if property_1.default_value_or_nil.data != nil {
                                            p.print_space()
                                            p.print("=")
                                            p.print_space()
                                            p.print_expr_without_leading_newline(property_1.default_value_or_nil, js_ast::L_COMMA, 0)
                                        }
                                        continue
                                    }
                                }
                                p.add_source_mapping(property_1.key.loc)
                                p.print_identifier_utf16(str.value)
                            } else {
                                {
                                    let (mangled, ok_3) = try_as<&js_ast::EMangledProp>(property_1.key.data)
                                    if ok_3 {
                                        {
                                            let name_1 = p.mangled_prop_name(mangled.ref)
                                            if p.can_print_identifier(name_1) {
                                                p.add_source_mapping_for_name(property_1.key.loc, name_1, mangled.ref)
                                                p.print_identifier(name_1)
                                                {
                                                    let (id_1, ok_4) = try_as<&js_ast::BIdentifier>(property_1.value.data)
                                                    if ok_4 and not p.will_print_expr_comments_at_loc(property_1.value.loc) and (name_1 == p.renamer.name_for_symbol(id_1.ref)) {
                                                        if property_1.default_value_or_nil.data != nil {
                                                            p.print_space()
                                                            p.print("=")
                                                            p.print_space()
                                                            p.print_expr_without_leading_newline(property_1.default_value_or_nil, js_ast::L_COMMA, 0)
                                                        }
                                                        continue
                                                    }
                                                }
                                            } else {
                                                p.add_source_mapping(property_1.key.loc)
                                                p.print_quoted_utf8(name_1, false)
                                            }
                                        }
                                    } else {
                                        p.print_expr(property_1.key, js_ast::L_LOWEST, 0)
                                    }
                                }
                            }
                        }
                        p.print(":")
                        p.print_space()
                    }
                    p.print_binding(property_1.value)
                    if property_1.default_value_or_nil.data != nil {
                        p.print_space()
                        p.print("=")
                        p.print_space()
                        p.print_expr_without_leading_newline(property_1.default_value_or_nil, js_ast::L_COMMA, 0)
                    }
                }
                if is_multi_line_1 {
                    p.print_newline()
                    p.print_expr_comments_after_close_token_at_loc(b.close_brace_loc)
                    p.options.indent -= 1
                    p.print_indent()
                } else {
                    p.print_space()
                }
            }
            p.add_source_mapping(b.close_brace_loc)
            p.print("}")
        }
        _ => {
            panic(fmt::sprintf("Unexpected binding of type %T", binding.data))
        }
    }
}

function (p: &Printer).print_space() {
    if not p.options.minify_whitespace {
        p.print(" ")
    }
}

function (p: &Printer).print_newline() {
    if not p.options.minify_whitespace {
        p.print("\n")
    }
}

function (p: &Printer).print_space_before_operator(next: js_ast::OpCode) {
    if p.prev_op_end == p.js.length() {
        let prev = p.prev_op
        if (((prev == js_ast::BIN_OP_ADD) or (prev == js_ast::UN_OP_POS)) and ((next == js_ast::BIN_OP_ADD) or (next == js_ast::UN_OP_POS) or (next == js_ast::UN_OP_PRE_INC))) or (((prev == js_ast::BIN_OP_SUB) or (prev == js_ast::UN_OP_NEG)) and ((next == js_ast::BIN_OP_SUB) or (next == js_ast::UN_OP_NEG) or (next == js_ast::UN_OP_PRE_DEC))) or ((prev == js_ast::UN_OP_POST_DEC) and (next == js_ast::BIN_OP_GT)) or ((prev == js_ast::UN_OP_NOT) and (next == js_ast::UN_OP_PRE_DEC) and (p.js.length() > 1) and (p.js[p.js.length() - 2] == '<')) {
            p.print(" ")
        }
    }
}

function (mutable p: &Printer).print_semicolon_after_statement() {
    if not p.options.minify_whitespace {
        p.print(";\n")
    } else {
        p.needs_semicolon = true
    }
}

function (mutable p: &Printer).print_semicolon_if_needed() {
    if p.needs_semicolon {
        p.print(";")
        p.needs_semicolon = false
    }
}

function (p: &Printer).print_space_before_identifier() {
    {
        let (c, _) = utf8::decode_last_rune(p.js)
        if js_ast::is_identifier_continue(c) or (p.prev_reg_exp_end == p.js.length()) {
            p.print(" ")
        }
    }
}

struct FnArgsOpts {
    open_paren_loc: logger::Loc,
    add_mapping_for_open_paren_loc: boolean,
    has_rest_arg: boolean,
    is_arrow: boolean,
}

function (p: &Printer).print_fn_args(args: [js_ast::Arg], opts: FnArgsOpts) {
    let mutable wrap = true
    if p.options.minify_whitespace and not opts.has_rest_arg and opts.is_arrow and (args.length() == 1) {
        {
            let (_, ok) = try_as<&js_ast::BIdentifier>(args[0].binding.data)
            if ok and (args[0].default_or_nil.data == nil) {
                wrap = false
            }
        }
    }
    if wrap {
        if opts.add_mapping_for_open_paren_loc {
            p.add_source_mapping(opts.open_paren_loc)
        }
        p.print("(")
    }
    for (i, arg) in args {
        if i != 0 {
            p.print(",")
            p.print_space()
        }
        p.print_decorators(arg.decorators, PRINT_DECORATORS_ALL_ON_ONE_LINE)
        if opts.has_rest_arg and ((i + 1) == args.length()) {
            p.print("...")
        }
        p.print_binding(arg.binding)
        if arg.default_or_nil.data != nil {
            p.print_space()
            p.print("=")
            p.print_space()
            p.print_expr_without_leading_newline(arg.default_or_nil, js_ast::L_COMMA, 0)
        }
    }
    if wrap {
        p.print(")")
    }
}

function (p: &Printer).print_fn(fn: js_ast::Fn) {
    p.print_fn_args(fn.args, FnArgsOpts { has_rest_arg: fn.has_rest_arg })
    p.print_space()
    p.print_block(fn.body.loc, fn.body.block)
}

type PrintDecorators = uint8

const PRINT_DECORATORS_ON_SEPARATE_LINES: PrintDecorators = 0
const PRINT_DECORATORS_ALL_ON_ONE_LINE: PrintDecorators = 1

function (p: &Printer).print_decorators(decorators: [js_ast::Expr], how: PrintDecorators) {
    for decorator in decorators {
        let mutable wrap = false
        let mutable expr = decorator
        label 'outer:
        loop {
            when expr.data is {
                &js_ast::EIdentifier | &js_ast::ECall => {
                    break 'outer
                }
                &js_ast::EDot as e => {
                    expr = e.target
                }
                &js_ast::EIndex as e => {
                    {
                        let (_, ok) = try_as<&js_ast::EPrivateIdentifier>(e.index.data)
                        if not ok {
                            wrap = true
                            break 'outer
                        }
                    }
                    expr = e.target
                }
                _ => {
                    wrap = true
                    break 'outer
                }
            }
        }
        p.print("@")
        if wrap {
            p.print("(")
        }
        p.print_expr(decorator, js_ast::L_LOWEST, 0)
        if wrap {
            p.print(")")
        }
        when how is {
            PRINT_DECORATORS_ON_SEPARATE_LINES => {
                p.print_newline()
                p.print_indent()
            }
            PRINT_DECORATORS_ALL_ON_ONE_LINE => {
                p.print_space()
            }
        }
    }
}

function (mutable p: &Printer).print_class(class: js_ast::Class) {
    if class.extends_or_nil.data != nil {
        p.print(" extends")
        p.print_space()
        p.print_expr(class.extends_or_nil, js_ast::L_NEW - 1, 0)
    }
    p.print_space()
    p.add_source_mapping(class.body_loc)
    p.print("{")
    p.print_newline()
    p.options.indent += 1
    for item in class.properties {
        p.print_semicolon_if_needed()
        p.print_indent()
        p.print_decorators(item.decorators, PRINT_DECORATORS_ON_SEPARATE_LINES)
        if item.kind == js_ast::PROPERTY_CLASS_STATIC_BLOCK {
            p.add_source_mapping(item.loc)
            p.print("static")
            p.print_space()
            p.print_block(item.class_static_block.loc, item.class_static_block.block)
            p.print_newline()
            continue
        }
        p.print_property(item)
        if item.value_or_nil.data == nil {
            p.print_semicolon_after_statement()
        } else {
            p.print_newline()
        }
    }
    p.needs_semicolon = false
    p.print_expr_comments_after_close_token_at_loc(class.close_brace_loc)
    p.options.indent -= 1
    p.print_indent()
    if class.close_brace_loc.start > class.body_loc.start {
        p.add_source_mapping(class.close_brace_loc)
    }
    p.print("}")
}

function (mutable p: &Printer).print_property(property: js_ast::Property) {
    p.print_expr_comments_at_loc(property.loc)
    if property.kind == js_ast::PROPERTY_SPREAD {
        p.add_source_mapping(property.loc)
        p.print("...")
        p.print_expr(property.value_or_nil, js_ast::L_COMMA, 0)
        return
    }
    if property.flags.has(js_ast::PROPERTY_IS_STATIC) {
        p.add_source_mapping(property.loc)
        p.print("static")
        p.print_space()
    }
    when property.kind is {
        js_ast::PROPERTY_GET => {
            p.print_space_before_identifier()
            p.add_source_mapping(property.loc)
            p.print("get")
            p.print_space()
        }
        js_ast::PROPERTY_SET => {
            p.print_space_before_identifier()
            p.add_source_mapping(property.loc)
            p.print("set")
            p.print_space()
        }
    }
    {
        let (fn, ok) = try_as<&js_ast::EFunction>(property.value_or_nil.data)
        if property.flags.has(js_ast::PROPERTY_IS_METHOD) and ok {
            if fn.fn.is_async {
                p.print_space_before_identifier()
                p.add_source_mapping(property.loc)
                p.print("async")
                p.print_space()
            }
            if fn.fn.is_generator {
                p.add_source_mapping(property.loc)
                p.print("*")
            }
        }
    }
    if property.flags.has(js_ast::PROPERTY_IS_COMPUTED) {
        p.add_source_mapping(property.loc)
        let is_multi_line = p.will_print_expr_comments_at_loc(property.key.loc) or p.will_print_expr_comments_at_loc(property.close_bracket_loc)
        p.print("[")
        if is_multi_line {
            p.print_newline()
            p.options.indent += 1
            p.print_indent()
        }
        p.print_expr(property.key, js_ast::L_COMMA, 0)
        if is_multi_line {
            p.print_newline()
            p.print_expr_comments_after_close_token_at_loc(property.close_bracket_loc)
            p.options.indent -= 1
            p.print_indent()
        }
        if property.close_bracket_loc.start > property.loc.start {
            p.add_source_mapping(property.close_bracket_loc)
        }
        p.print("]")
        if property.value_or_nil.data != nil {
            {
                let (fn_1, ok_1) = try_as<&js_ast::EFunction>(property.value_or_nil.data)
                if property.flags.has(js_ast::PROPERTY_IS_METHOD) and ok_1 {
                    p.print_fn(fn_1.fn)
                    return
                }
            }
            p.print(":")
            p.print_space()
            p.print_expr_without_leading_newline(property.value_or_nil, js_ast::L_COMMA, 0)
        }
        if property.initializer_or_nil.data != nil {
            p.print_space()
            p.print("=")
            p.print_space()
            p.print_expr_without_leading_newline(property.initializer_or_nil, js_ast::L_COMMA, 0)
        }
        return
    }
    when property.key.data is {
        &js_ast::EPrivateIdentifier as key => {
            let name = p.renamer.name_for_symbol(key.ref)
            p.add_source_mapping_for_name(property.key.loc, name, key.ref)
            p.print_identifier(name)
        }
        &js_ast::EMangledProp as key => {
            {
                let name_1 = p.mangled_prop_name(key.ref)
                if p.can_print_identifier(name_1) {
                    p.print_space_before_identifier()
                    p.add_source_mapping_for_name(property.key.loc, name_1, key.ref)
                    p.print_identifier(name_1)
                    if not p.options.unsupported_features.has(compat::OBJECT_EXTENSIONS) and (property.value_or_nil.data != nil) and not p.will_print_expr_comments_at_loc(property.value_or_nil.loc) {
                        when property.value_or_nil.data is {
                            &js_ast::EIdentifier as e => {
                                if name_1 == p.renamer.name_for_symbol(e.ref) {
                                    if property.initializer_or_nil.data != nil {
                                        p.print_space()
                                        p.print("=")
                                        p.print_space()
                                        p.print_expr_without_leading_newline(property.initializer_or_nil, js_ast::L_COMMA, 0)
                                    }
                                    return
                                }
                            }
                            &js_ast::EImportIdentifier as e => {
                                let ref = js_ast::follow_symbols(p.symbols, e.ref)
                                {
                                    let symbol = p.symbols.get(ref)
                                    if (symbol.namespace_alias == nil) and (name_1 == p.renamer.name_for_symbol(ref)) and (p.options.const_values[ref].kind == js_ast::CONST_VALUE_NONE) {
                                        if property.initializer_or_nil.data != nil {
                                            p.print_space()
                                            p.print("=")
                                            p.print_space()
                                            p.print_expr_without_leading_newline(property.initializer_or_nil, js_ast::L_COMMA, 0)
                                        }
                                        return
                                    }
                                }
                            }
                        }
                    }
                } else {
                    p.add_source_mapping(property.key.loc)
                    p.print_quoted_utf8(name_1, false)
                }
            }
        }
        &js_ast::EString as key => {
            if not property.flags.has(js_ast::PROPERTY_PREFER_QUOTED_KEY) and p.can_print_identifier_utf16(key.value) {
                p.print_space_before_identifier()
                if not p.options.unsupported_features.has(compat::OBJECT_EXTENSIONS) and (property.value_or_nil.data != nil) and not p.will_print_expr_comments_at_loc(property.value_or_nil.loc) {
                    when property.value_or_nil.data is {
                        &js_ast::EIdentifier as e_1 => {
                            if helpers::utf16_equals_string(key.value, p.renamer.name_for_symbol(e_1.ref)) {
                                if p.options.add_source_mappings {
                                    p.add_source_mapping_for_name(property.key.loc, helpers::utf16_to_string(key.value), e_1.ref)
                                }
                                p.print_identifier_utf16(key.value)
                                if property.initializer_or_nil.data != nil {
                                    p.print_space()
                                    p.print("=")
                                    p.print_space()
                                    p.print_expr_without_leading_newline(property.initializer_or_nil, js_ast::L_COMMA, 0)
                                }
                                return
                            }
                        }
                        &js_ast::EImportIdentifier as e_1 => {
                            let ref_1 = js_ast::follow_symbols(p.symbols, e_1.ref)
                            {
                                let symbol_1 = p.symbols.get(ref_1)
                                if (symbol_1.namespace_alias == nil) and helpers::utf16_equals_string(key.value, p.renamer.name_for_symbol(ref_1)) and (p.options.const_values[ref_1].kind == js_ast::CONST_VALUE_NONE) {
                                    if p.options.add_source_mappings {
                                        p.add_source_mapping_for_name(property.key.loc, helpers::utf16_to_string(key.value), ref_1)
                                    }
                                    p.print_identifier_utf16(key.value)
                                    if property.initializer_or_nil.data != nil {
                                        p.print_space()
                                        p.print("=")
                                        p.print_space()
                                        p.print_expr_without_leading_newline(property.initializer_or_nil, js_ast::L_COMMA, 0)
                                    }
                                    return
                                }
                            }
                        }
                    }
                }
                p.add_source_mapping(property.key.loc)
                p.print_identifier_utf16(key.value)
            } else {
                p.add_source_mapping(property.key.loc)
                p.print_quoted_utf16(key.value, false)
            }
        }
        _ => {
            p.print_expr(property.key, js_ast::L_LOWEST, 0)
        }
    }
    if property.kind != js_ast::PROPERTY_NORMAL {
        let (f, ok_2) = try_as<&js_ast::EFunction>(property.value_or_nil.data)
        if ok_2 {
            p.print_fn(f.fn)
            return
        }
    }
    if property.value_or_nil.data != nil {
        {
            let (fn_2, ok_3) = try_as<&js_ast::EFunction>(property.value_or_nil.data)
            if property.flags.has(js_ast::PROPERTY_IS_METHOD) and ok_3 {
                p.print_fn(fn_2.fn)
                return
            }
        }
        p.print(":")
        p.print_space()
        p.print_expr_without_leading_newline(property.value_or_nil, js_ast::L_COMMA, 0)
    }
    if property.initializer_or_nil.data != nil {
        p.print_space()
        p.print("=")
        p.print_space()
        p.print_expr_without_leading_newline(property.initializer_or_nil, js_ast::L_COMMA, 0)
    }
}

function (p: &Printer).print_quoted_utf16(data: [uint16], mutable allow_backtick: boolean) {
    if p.options.unsupported_features.has(compat::TEMPLATE_LITERAL) {
        allow_backtick = false
    }
    let mutable single_cost = 0
    let mutable double_cost = 0
    let mutable backtick_cost = 0
    for (i, c) in data {
        when c is {
            '\n' => {
                if p.options.minify_syntax {
                    backtick_cost -= 1
                }
            }
            '\'' => {
                single_cost += 1
            }
            '"' => {
                double_cost += 1
            }
            '`' => {
                backtick_cost += 1
            }
            '$' => {
                if ((i + 1) < data.length()) and (data[i + 1] == '{') {
                    backtick_cost += 1
                }
            }
        }
    }
    let mutable c_1 = "\""
    if double_cost > single_cost {
        c_1 = "'"
        if (single_cost > backtick_cost) and allow_backtick {
            c_1 = "`"
        }
    } else if (double_cost > backtick_cost) and allow_backtick {
        c_1 = "`"
    }
    p.print(c_1)
    p.print_unquoted_utf16(data, (c_1[0] as character))
    p.print(c_1)
}

function (mutable p: &Printer).print_require_or_import_expr(import_record_index: uint32, mutable level: js_ast::L, flags: PrintExprFlags, close_paren_loc: logger::Loc) {
    let record = &p.import_records[import_record_index]
    if (level >= js_ast::L_NEW) or ((flags & FORBID_CALL) != 0) {
        p.print("(")
        defer p.print(")")
        level = js_ast::L_LOWEST
    }
    if not record.source_index.is_valid() {
        if record.kind != ast::IMPORT_DYNAMIC {
            let wrap_with_to_esm = record.flags.has(ast::WRAP_WITH_TO_ESM)
            if wrap_with_to_esm {
                p.print_space_before_identifier()
                p.print_identifier(p.renamer.name_for_symbol(p.options.to_esm_ref))
                p.print("(")
            }
            p.print_space_before_identifier()
            if record.flags.has(ast::CALL_RUNTIME_REQUIRE) {
                p.print_identifier(p.renamer.name_for_symbol(p.options.runtime_require_ref))
            } else {
                p.print("require")
            }
            let is_multi_line = p.will_print_expr_comments_at_loc(record.range.loc) or p.will_print_expr_comments_at_loc(close_paren_loc)
            p.print("(")
            if is_multi_line {
                p.print_newline()
                p.options.indent += 1
                p.print_indent()
            }
            p.print_expr_comments_at_loc(record.range.loc)
            p.print_path(import_record_index, ast::IMPORT_REQUIRE)
            if is_multi_line {
                p.print_newline()
                p.print_expr_comments_after_close_token_at_loc(close_paren_loc)
                p.options.indent -= 1
                p.print_indent()
            }
            if close_paren_loc.start > record.range.loc.start {
                p.add_source_mapping(close_paren_loc)
            }
            p.print(")")
            if wrap_with_to_esm {
                if p.module_type.is_esm() {
                    p.print(",")
                    p.print_space()
                    p.print("1")
                }
                p.print(")")
            }
            return
        }
        let mutable kind = ast::IMPORT_DYNAMIC
        if not p.options.unsupported_features.has(compat::DYNAMIC_IMPORT) {
            p.print_space_before_identifier()
            p.print("import(")
        } else {
            kind = ast::IMPORT_REQUIRE
            p.print_space_before_identifier()
            p.print("Promise.resolve()")
            p.print_dot_then_prefix()
            defer p.print_dot_then_suffix()
            if record.flags.has(ast::WRAP_WITH_TO_ESM) {
                p.print_space_before_identifier()
                p.print_identifier(p.renamer.name_for_symbol(p.options.to_esm_ref))
                p.print("(")
                defer function() {
                    if p.module_type.is_esm() {
                        p.print(",")
                        p.print_space()
                        p.print("1")
                    }
                    p.print(")")
                }()
            }
            p.print_space_before_identifier()
            if record.flags.has(ast::CALL_RUNTIME_REQUIRE) {
                p.print_identifier(p.renamer.name_for_symbol(p.options.runtime_require_ref))
            } else {
                p.print("require")
            }
            p.print("(")
        }
        let is_multi_line_1 = p.will_print_expr_comments_at_loc(record.range.loc) or p.will_print_expr_comments_at_loc(close_paren_loc) or ((record.assertions != nil) and not p.options.unsupported_features.has(compat::DYNAMIC_IMPORT) and not p.options.unsupported_features.has(compat::IMPORT_ASSERTIONS) and p.will_print_expr_comments_at_loc(record.assertions.outer_open_brace_loc))
        if is_multi_line_1 {
            p.print_newline()
            p.options.indent += 1
            p.print_indent()
        }
        p.print_expr_comments_at_loc(record.range.loc)
        p.print_path(import_record_index, kind)
        if not p.options.unsupported_features.has(compat::DYNAMIC_IMPORT) {
            p.print_import_call_assertions(record.assertions, is_multi_line_1)
        }
        if is_multi_line_1 {
            p.print_newline()
            p.print_expr_comments_after_close_token_at_loc(close_paren_loc)
            p.options.indent -= 1
            p.print_indent()
        }
        if close_paren_loc.start > record.range.loc.start {
            p.add_source_mapping(close_paren_loc)
        }
        p.print(")")
        return
    }
    let mutable meta = p.options.require_or_import_meta_for_source(record.source_index.get_index())
    if (flags & EXPR_RESULT_IS_UNUSED) != 0 {
        meta.exports_ref = js_ast::invalid_ref
    }
    if (record.kind == ast::IMPORT_DYNAMIC) and meta.is_wrapper_async {
        p.print_space_before_identifier()
        p.print_identifier(p.renamer.name_for_symbol(meta.wrapper_ref))
        p.print("()")
        if meta.exports_ref != js_ast::invalid_ref {
            p.print_dot_then_prefix()
            p.print_space_before_identifier()
            p.print_identifier(p.renamer.name_for_symbol(meta.exports_ref))
            p.print_dot_then_suffix()
        }
        return
    }
    if record.kind == ast::IMPORT_DYNAMIC {
        p.print_space_before_identifier()
        p.print("Promise.resolve()")
        level = p.print_dot_then_prefix()
        defer p.print_dot_then_suffix()
    }
    if (meta.exports_ref != js_ast::invalid_ref) and (level >= js_ast::L_COMMA) {
        p.print("(")
        defer p.print(")")
    }
    let wrap_with_to_esm_1 = record.flags.has(ast::WRAP_WITH_TO_ESM)
    if wrap_with_to_esm_1 {
        p.print_space_before_identifier()
        p.print_identifier(p.renamer.name_for_symbol(p.options.to_esm_ref))
        p.print("(")
    }
    p.print_space_before_identifier()
    p.print_identifier(p.renamer.name_for_symbol(meta.wrapper_ref))
    p.print("()")
    if meta.exports_ref != js_ast::invalid_ref {
        p.print(",")
        p.print_space()
        let wrap_with_tp_cjs = record.flags.has(ast::WRAP_WITH_TO_CJS)
        if wrap_with_tp_cjs {
            p.print_identifier(p.renamer.name_for_symbol(p.options.to_common_js_ref))
            p.print("(")
        }
        p.print_identifier(p.renamer.name_for_symbol(meta.exports_ref))
        if wrap_with_tp_cjs {
            p.print(")")
        }
    }
    if wrap_with_to_esm_1 {
        if p.module_type.is_esm() {
            p.print(",")
            p.print_space()
            p.print("1")
        }
        p.print(")")
    }
}

function (mutable p: &Printer).print_dot_then_prefix() -> js_ast::L {
    if p.options.unsupported_features.has(compat::ARROW) {
        p.print(".then(function()")
        p.print_space()
        p.print("{")
        p.print_newline()
        p.options.indent += 1
        p.print_indent()
        p.print("return")
        p.print_space()
        return js_ast::L_LOWEST
    } else {
        p.print(".then(()")
        p.print_space()
        p.print("=>")
        p.print_space()
        return js_ast::L_COMMA
    }
}

function (mutable p: &Printer).print_dot_then_suffix() {
    if p.options.unsupported_features.has(compat::ARROW) {
        if not p.options.minify_whitespace {
            p.print(";")
        }
        p.print_newline()
        p.options.indent -= 1
        p.print_indent()
        p.print("})")
    } else {
        p.print(")")
    }
}

function (p: &Printer).print_undefined(loc: logger::Loc, level: js_ast::L) {
    if level >= js_ast::L_PREFIX {
        p.add_source_mapping(loc)
        p.print("(void 0)")
    } else {
        p.print_space_before_identifier()
        p.add_source_mapping(loc)
        p.print("void 0")
    }
}

// Call this before printing an expression to see if it turned out to be empty.
// We use this to do inlining of empty functions at print time. It can't happen
// during parse time because a) parse time only has two passes and we only know
// if a function can be inlined at the end of the second pass (due to is-mutated
// analysis) and b) we want to enable cross-module inlining of empty functions
// which has to happen after linking.
//
// This function returns "nil" to indicate that the expression should be removed
// completely.
//
// This function doesn't need to search everywhere inside the entire expression
// for calls to inline. Calls are automatically inlined when printed. However,
// the printer replaces the call with "undefined" since the result may still
// be needed by the caller. If the caller knows that it doesn't need the result,
// it should call this function first instead so we don't print "undefined".
//
// This is a separate function instead of trying to work this logic into the
// printer because it's too late to eliminate the expression entirely when we're
// in the printer. We may have already printed the leading indent, for example.
function (p: &Printer).simplify_unused_expr(expr: js_ast::Expr) -> js_ast::Expr {
    when expr.data is {
        &js_ast::EBinary as e => {
            if e.op == js_ast::BIN_OP_COMMA {
                let left = p.simplify_unused_expr(e.left)
                let right = p.simplify_unused_expr(e.right)
                if (left.data != e.left.data) or (right.data != e.right.data) {
                    return js_ast::join_with_comma(left, right)
                }
            }
        }
        &js_ast::ECall as e => {
            let mutable symbol_flags: js_ast::SymbolFlags = 0
            when e.target.data is {
                &js_ast::EIdentifier as target => {
                    symbol_flags = p.symbols.get(target.ref).flags
                }
                &js_ast::EImportIdentifier as target => {
                    let ref = js_ast::follow_symbols(p.symbols, target.ref)
                    symbol_flags = p.symbols.get(ref).flags
                }
            }
            if (symbol_flags & (js_ast::IS_EMPTY_FUNCTION | js_ast::COULD_POTENTIALLY_BE_MUTATED)) == js_ast::IS_EMPTY_FUNCTION {
                let mutable replacement: js_ast::Expr = js_ast::Expr {}
                for arg in e.args {
                    {
                        let (_, ok) = try_as<&js_ast::ESpread>(arg.data)
                        if ok {
                            arg.data = &js_ast::EArray { items: ([js_ast::Expr]) { arg }, is_single_line: true }
                        }
                    }
                    replacement = js_ast::join_with_comma(replacement, js_ast::simplify_unused_expr(p.simplify_unused_expr(arg), p.options.unsupported_features, p.is_unbound))
                }
                return replacement
            }
            if ((symbol_flags & (js_ast::IS_IDENTITY_FUNCTION | js_ast::COULD_POTENTIALLY_BE_MUTATED)) == js_ast::IS_IDENTITY_FUNCTION) and (e.args.length() == 1) {
                let mutable arg_1 = e.args[0]
                {
                    let (_, ok_1) = try_as<&js_ast::ESpread>(arg_1.data)
                    if not ok_1 {
                        return js_ast::simplify_unused_expr(p.simplify_unused_expr(arg_1), p.options.unsupported_features, p.is_unbound)
                    }
                }
            }
        }
    }
    return expr
}

// This assumes the original expression was some form of indirect value, such
// as a value returned from a function call or the result of a comma operator.
// In this case, there is no special behavior with the "delete" operator or
// with function calls. If we substitute this indirect value for another value
// due to inlining, we have to make sure we don't accidentally introduce special
// behavior.
function (p: &Printer).guard_against_behavior_change_due_to_substitution(mutable expr: js_ast::Expr, flags: PrintExprFlags) -> js_ast::Expr {
    let mutable wrap = false
    if (flags & IS_DELETE_TARGET) != 0 {
        {
            let (binary, ok) = try_as<&js_ast::EBinary>(expr.data)
            if not ok or (binary.op != js_ast::BIN_OP_COMMA) {
                wrap = true
            }
        }
    } else if (flags & IS_CALL_TARGET_OR_TEMPLATE_TAG) != 0 {
        when expr.data is {
            &js_ast::EDot | &js_ast::EIndex => {
                wrap = true
            }
            &js_ast::EIdentifier => {
                if p.is_unbound_eval_identifier(expr) {
                    wrap = true
                }
            }
        }
    }
    if wrap {
        expr.data = &js_ast::EBinary { op: js_ast::BIN_OP_COMMA, left: js_ast::Expr { loc: expr.loc, data: &js_ast::ENumber { value: 0 } }, right: expr }
    }
    return expr
}

// Constant folding is already implemented once in the parser. A smaller form
// of constant folding (just for numbers) is implemented here to clean up cross-
// module numeric constants and bitwise operations. This is not an general-
// purpose/optimal approach and never will be. For example, we can't affect
// tree shaking at this stage because it has already happened.
function (p: &Printer).late_constant_fold_unary_or_binary_expr(mutable expr: js_ast::Expr) -> js_ast::Expr {
    when expr.data is {
        &js_ast::EImportIdentifier as e => {
            let ref = js_ast::follow_symbols(p.symbols, e.ref)
            {
                let value = p.options.const_values[ref]
                if value.kind != js_ast::CONST_VALUE_NONE {
                    return js_ast::const_value_to_expr(expr.loc, value)
                }
            }
        }
        &js_ast::EDot as e => {
            {
                let (id, ok) = try_as<&js_ast::EImportIdentifier>(e.target.data)
                if ok {
                    let ref_1 = js_ast::follow_symbols(p.symbols, id.ref)
                    {
                        let symbol = p.symbols.get(ref_1)
                        if symbol.kind == js_ast::SYMBOL_TS_ENUM {
                            {
                                let (enum, ok_1) = p.options.ts_enums[ref_1]
                                if ok_1 {
                                    {
                                        let (value_1, ok_2) = enum[e.name]
                                        if ok_2 and (value_1.string == nil) {
                                            let value_2 = js_ast::Expr { loc: expr.loc, data: &js_ast::ENumber { value: value_1.number } }
                                            if strings::contains(e.name, "*/") {
                                                return value_2
                                            }
                                            return js_ast::Expr { loc: value_2.loc, data: &js_ast::EInlinedEnum { value: value_2, comment: e.name } }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
        &js_ast::EUnary as e => {
            let value_3 = p.late_constant_fold_unary_or_binary_expr(e.value)
            if value_3.data != e.value.data {
                {
                    let (v, ok_3) = js_ast::to_number_without_side_effects(value_3.data)
                    if ok_3 {
                        when e.op is {
                            js_ast::UN_OP_POS => {
                                return js_ast::Expr { loc: expr.loc, data: &js_ast::ENumber { value: v } }
                            }
                            js_ast::UN_OP_NEG => {
                                return js_ast::Expr { loc: expr.loc, data: &js_ast::ENumber { value: -v } }
                            }
                            js_ast::UN_OP_CPL => {
                                return js_ast::Expr { loc: expr.loc, data: &js_ast::ENumber { value: ((~js_ast::to_int32(v)) as float) } }
                            }
                        }
                    }
                }
                expr.data = &js_ast::EUnary { op: e.op, value: value_3 }
            }
        }
        &js_ast::EBinary as e => {
            let left = p.late_constant_fold_unary_or_binary_expr(e.left)
            let right = p.late_constant_fold_unary_or_binary_expr(e.right)
            if (left.data != e.left.data) or (right.data != e.right.data) {
                let binary = &js_ast::EBinary { op: e.op, left: left, right: right }
                if js_ast::should_fold_binary_arithmetic_when_minifying(binary) {
                    {
                        let result = js_ast::fold_binary_arithmetic(expr.loc, binary)
                        if result.data != nil {
                            return result
                        }
                    }
                }
                expr.data = binary
            }
        }
    }
    return expr
}

function (p: &Printer).is_unbound_identifier(expr: js_ast::Expr) -> boolean {
    let (id, ok) = try_as<&js_ast::EIdentifier>(expr.data)
    return ok and (p.symbols.get(js_ast::follow_symbols(p.symbols, id.ref)).kind == js_ast::SYMBOL_UNBOUND)
}

function (p: &Printer).is_identifier_or_numeric_constant_or_property_access(expr: js_ast::Expr) -> boolean {
    when expr.data is {
        &js_ast::EIdentifier | &js_ast::EDot | &js_ast::EIndex => {
            return true
        }
        &js_ast::ENumber as e => {
            return math::is_inf(e.value, 1) or math::is_nan(e.value)
        }
    }
    return false
}

type ExprStartFlags = uint8

const STMT_START_FLAG: ExprStartFlags = 1 << 0
const EXPORT_DEFAULT_START_FLAG: ExprStartFlags = 1 << 1
const ARROW_EXPR_START_FLAG: ExprStartFlags = 1 << 2
const FOR_OF_INIT_START_FLAG: ExprStartFlags = 1 << 3

function (p: &Printer).save_expr_start_flags() -> ExprStartFlags {
    let mutable flags: ExprStartFlags = 0
    _ = flags
    let n = p.js.length()
    if p.stmt_start == n {
        flags |= STMT_START_FLAG
    }
    if p.export_default_start == n {
        flags |= EXPORT_DEFAULT_START_FLAG
    }
    if p.arrow_expr_start == n {
        flags |= ARROW_EXPR_START_FLAG
    }
    if p.for_of_init_start == n {
        flags |= FOR_OF_INIT_START_FLAG
    }
    return flags
}

function (mutable p: &Printer).restore_expr_start_flags(flags: ExprStartFlags) {
    if flags != 0 {
        let n = p.js.length()
        if (flags & STMT_START_FLAG) != 0 {
            p.stmt_start = n
        }
        if (flags & EXPORT_DEFAULT_START_FLAG) != 0 {
            p.export_default_start = n
        }
        if (flags & ARROW_EXPR_START_FLAG) != 0 {
            p.arrow_expr_start = n
        }
        if (flags & FOR_OF_INIT_START_FLAG) != 0 {
            p.for_of_init_start = n
        }
    }
}

// Print any stored comments that are associated with this location
function (mutable p: &Printer).print_expr_comments_at_loc(loc: logger::Loc) {
    if p.options.minify_whitespace {
        return
    }
    {
        let comments = p.expr_comments[loc]
        if (comments != nil) and not p.printed_expr_comments[loc] {
            let flags = p.save_expr_start_flags()
            if p.no_leading_newline_here == p.js.length() {
                for comment in comments {
                    if strings::has_prefix(comment, "//") {
                        p.print("/*")
                        p.print(comment[2..])
                        if strings::has_prefix(comment, "// ") {
                            p.print(" ")
                        }
                        p.print("*/")
                    } else {
                        p.print(strings::join(strings::split(comment, "\n"), ""))
                    }
                    p.print_space()
                }
            } else {
                for comment_1 in comments {
                    p.print_indented_comment(comment_1)
                    p.print_indent()
                }
            }
            p.printed_expr_comments[loc] = true
            p.restore_expr_start_flags(flags)
        }
    }
}

function (mutable p: &Printer).print_expr_comments_after_close_token_at_loc(loc: logger::Loc) {
    {
        let comments = p.expr_comments[loc]
        if (comments != nil) and not p.printed_expr_comments[loc] {
            let flags = p.save_expr_start_flags()
            for comment in comments {
                p.print_indent()
                p.print_indented_comment(comment)
            }
            p.printed_expr_comments[loc] = true
            p.restore_expr_start_flags(flags)
        }
    }
}

function (mutable p: &Printer).print_expr_without_leading_newline(expr: js_ast::Expr, level: js_ast::L, flags: PrintExprFlags) {
    if not p.options.minify_whitespace and p.will_print_expr_comments_at_loc(expr.loc) {
        p.print("(")
        p.print_newline()
        p.options.indent += 1
        p.print_indent()
        p.print_expr(expr, level, flags)
        p.print_newline()
        p.options.indent -= 1
        p.print_indent()
        p.print(")")
        return
    }
    p.no_leading_newline_here = p.js.length()
    p.print_expr(expr, level, flags)
}

type PrintExprFlags = uint16

const FORBID_CALL: PrintExprFlags = 1 << 0
const FORBID_IN: PrintExprFlags = 1 << 1
const HAS_NON_OPTIONAL_CHAIN_PARENT: PrintExprFlags = 1 << 2
const EXPR_RESULT_IS_UNUSED: PrintExprFlags = 1 << 3
const DID_ALREADY_SIMPLIFY_UNUSED_EXPRS: PrintExprFlags = 1 << 4
const IS_FOLLOWED_BY_OF: PrintExprFlags = 1 << 5
const IS_INSIDE_FOR_AWAIT: PrintExprFlags = 1 << 6
const IS_DELETE_TARGET: PrintExprFlags = 1 << 7
const IS_CALL_TARGET_OR_TEMPLATE_TAG: PrintExprFlags = 1 << 8
const PARENT_WAS_UNARY_OR_BINARY: PrintExprFlags = 1 << 9

function (mutable p: &Printer).print_expr(mutable expr: js_ast::Expr, level: js_ast::L, mutable flags: PrintExprFlags) {
    if p.options.minify_syntax and ((flags & PARENT_WAS_UNARY_OR_BINARY) == 0) {
        when expr.data is {
            &js_ast::EUnary | &js_ast::EBinary => {
                expr = p.late_constant_fold_unary_or_binary_expr(expr)
            }
        }
    }
    p.print_expr_comments_at_loc(expr.loc)
    when expr.data is {
        &js_ast::EMissing => {
            p.add_source_mapping(expr.loc)
        }
        &js_ast::EUndefined => {
            p.print_undefined(expr.loc, level)
        }
        &js_ast::ESuper => {
            p.print_space_before_identifier()
            p.add_source_mapping(expr.loc)
            p.print("super")
        }
        &js_ast::ENull => {
            p.print_space_before_identifier()
            p.add_source_mapping(expr.loc)
            p.print("null")
        }
        &js_ast::EThis => {
            p.print_space_before_identifier()
            p.add_source_mapping(expr.loc)
            p.print("this")
        }
        &js_ast::ESpread as e => {
            p.add_source_mapping(expr.loc)
            p.print("...")
            p.print_expr(e.value, js_ast::L_COMMA, 0)
        }
        &js_ast::ENewTarget => {
            p.print_space_before_identifier()
            p.add_source_mapping(expr.loc)
            p.print("new.target")
        }
        &js_ast::EImportMeta => {
            p.print_space_before_identifier()
            p.add_source_mapping(expr.loc)
            p.print("import.meta")
        }
        &js_ast::EMangledProp as e => {
            let name = p.mangled_prop_name(e.ref)
            p.add_source_mapping_for_name(expr.loc, name, e.ref)
            p.print_quoted_utf8(name, true)
        }
        &js_ast::EJSXElement as e => {
            p.add_source_mapping(expr.loc)
            p.print("<")
            p.print_jsx_tag(e.tag_or_nil)
            if not e.is_tag_single_line {
                p.options.indent += 1
            }
            for property in e.properties {
                if e.is_tag_single_line {
                    p.print_space()
                } else {
                    p.print_newline()
                    p.print_indent()
                }
                if property.kind == js_ast::PROPERTY_SPREAD {
                    if p.will_print_expr_comments_at_loc(property.loc) {
                        p.print("{")
                        p.print_newline()
                        p.options.indent += 1
                        p.print_indent()
                        p.print_expr_comments_at_loc(property.loc)
                        p.print("...")
                        p.print_expr(property.value_or_nil, js_ast::L_COMMA, 0)
                        p.print_newline()
                        p.options.indent -= 1
                        p.print_indent()
                        p.print("}")
                    } else {
                        p.print("{...")
                        p.print_expr(property.value_or_nil, js_ast::L_COMMA, 0)
                        p.print("}")
                    }
                    continue
                }
                p.print_space_before_identifier()
                {
                    let (mangled, ok) = try_as<&js_ast::EMangledProp>(property.key.data)
                    if ok {
                        let name_1 = p.mangled_prop_name(mangled.ref)
                        p.add_source_mapping_for_name(property.key.loc, name_1, mangled.ref)
                        p.print_identifier(name_1)
                    } else {
                        {
                            let (str, ok_1) = try_as<&js_ast::EString>(property.key.data)
                            if ok_1 {
                                p.add_source_mapping(property.key.loc)
                                p.print(helpers::utf16_to_string(str.value))
                            } else {
                                p.print("{...{")
                                p.print_space()
                                p.print("[")
                                p.print_expr(property.key, js_ast::L_COMMA, 0)
                                p.print("]:")
                                p.print_space()
                                p.print_expr(property.value_or_nil, js_ast::L_COMMA, 0)
                                p.print_space()
                                p.print("}}")
                                continue
                            }
                        }
                    }
                }
                let mutable is_multi_line = p.will_print_expr_comments_at_loc(property.value_or_nil.loc)
                if not is_multi_line {
                    {
                        let (str_1, ok_2) = try_as<&js_ast::EString>(property.value_or_nil.data)
                        if ok_2 {
                            {
                                let (quote, ok_3) = p.can_print_text_as_jsx_attribute(str_1.value)
                                if ok_3 {
                                    p.print("=")
                                    p.add_source_mapping(property.value_or_nil.loc)
                                    p.print(quote)
                                    p.print(helpers::utf16_to_string(str_1.value))
                                    p.print(quote)
                                    continue
                                }
                            }
                        }
                    }
                    {
                        let (boolean_1, ok_4) = try_as<&js_ast::EBoolean>(property.value_or_nil.data)
                        if ok_4 and boolean_1.value and property.flags.has(js_ast::PROPERTY_WAS_SHORTHAND) {
                            continue
                        }
                    }
                }
                p.print("={")
                if is_multi_line {
                    p.print_newline()
                    p.options.indent += 1
                    p.print_indent()
                }
                p.print_expr(property.value_or_nil, js_ast::L_COMMA, 0)
                if is_multi_line {
                    p.print_newline()
                    p.options.indent -= 1
                    p.print_indent()
                }
                p.print("}")
            }
            if not e.is_tag_single_line {
                p.options.indent -= 1
                if e.properties.length() > 0 {
                    p.print_newline()
                    p.print_indent()
                }
            }
            if (e.tag_or_nil.data != nil) and (e.nullable_children.length() == 0) {
                if e.is_tag_single_line or (e.properties.length() == 0) {
                    p.print_space()
                }
                p.add_source_mapping(e.close_loc)
                p.print("/>")
                break
            }
            p.print(">")
            let mutable is_single_line = true
            if not p.options.minify_whitespace {
                is_single_line = e.nullable_children.length() < 2
                if e.nullable_children.length() == 1 {
                    {
                        let (_, ok_5) = try_as<&js_ast::EJSXElement>(e.nullable_children[0].data)
                        if not ok_5 {
                            is_single_line = true
                        }
                    }
                }
            }
            if not is_single_line {
                p.options.indent += 1
            }
            for child_or_nil in e.nullable_children {
                if not is_single_line {
                    p.print_newline()
                    p.print_indent()
                }
                {
                    let (_, ok_6) = try_as<&js_ast::EJSXElement>(child_or_nil.data)
                    if ok_6 {
                        p.print_expr(child_or_nil, js_ast::L_LOWEST, 0)
                    } else {
                        {
                            let (str_2, ok_7) = try_as<&js_ast::EString>(child_or_nil.data)
                            if ok_7 and is_single_line and p.can_print_text_as_jsx_child(str_2.value) {
                                p.add_source_mapping(child_or_nil.loc)
                                p.print(helpers::utf16_to_string(str_2.value))
                            } else if child_or_nil.data != nil {
                                let mutable is_multi_line_1 = p.will_print_expr_comments_at_loc(child_or_nil.loc)
                                p.print("{")
                                if is_multi_line_1 {
                                    p.print_newline()
                                    p.options.indent += 1
                                    p.print_indent()
                                }
                                p.print_expr(child_or_nil, js_ast::L_COMMA, 0)
                                if is_multi_line_1 {
                                    p.print_newline()
                                    p.options.indent -= 1
                                    p.print_indent()
                                }
                                p.print("}")
                            } else {
                                p.print("{")
                                if p.will_print_expr_comments_at_loc(child_or_nil.loc) {
                                    p.print_newline()
                                    p.options.indent += 1
                                    p.print_expr_comments_after_close_token_at_loc(child_or_nil.loc)
                                    p.options.indent -= 1
                                    p.print_indent()
                                }
                                p.print("}")
                            }
                        }
                    }
                }
            }
            if not is_single_line {
                p.options.indent -= 1
                p.print_newline()
                p.print_indent()
            }
            p.add_source_mapping(e.close_loc)
            p.print("</")
            p.print_jsx_tag(e.tag_or_nil)
            p.print(">")
        }
        &js_ast::ENew as e => {
            let mutable wrap = level >= js_ast::L_CALL
            let has_pure_comment = not p.options.minify_whitespace and e.can_be_unwrapped_if_unused
            if has_pure_comment and (level >= js_ast::L_POSTFIX) {
                wrap = true
            }
            if wrap {
                p.print("(")
            }
            if has_pure_comment {
                p.add_source_mapping(expr.loc)
                p.print("/* @__PURE__ */ ")
            }
            p.print_space_before_identifier()
            p.add_source_mapping(expr.loc)
            p.print("new")
            p.print_space()
            p.print_expr(e.target, js_ast::L_NEW, FORBID_CALL)
            let mutable is_multi_line_2 = not p.options.minify_whitespace and ((e.is_multi_line and (e.args.length() > 0)) or p.will_print_expr_comments_for_any_of(e.args) or p.will_print_expr_comments_at_loc(e.close_paren_loc))
            if not p.options.minify_whitespace or (e.args.length() > 0) or (level >= js_ast::L_POSTFIX) or is_multi_line_2 {
                let mutable needs_newline = true
                p.print("(")
                if is_multi_line_2 {
                    p.options.indent += 1
                }
                for (i, arg) in e.args {
                    if is_multi_line_2 {
                        if i != 0 {
                            p.print(",")
                        }
                        if needs_newline {
                            p.print_newline()
                        }
                        p.print_indent()
                    } else if i != 0 {
                        p.print(",")
                        p.print_space()
                    }
                    p.print_expr(arg, js_ast::L_COMMA, 0)
                    needs_newline = true
                }
                if is_multi_line_2 {
                    if needs_newline or p.will_print_expr_comments_at_loc(e.close_paren_loc) {
                        p.print_newline()
                    }
                    p.print_expr_comments_after_close_token_at_loc(e.close_paren_loc)
                    p.options.indent -= 1
                    p.print_indent()
                }
                if e.close_paren_loc.start > expr.loc.start {
                    p.add_source_mapping(e.close_paren_loc)
                }
                p.print(")")
            }
            if wrap {
                p.print(")")
            }
        }
        &js_ast::ECall as e => {
            if p.options.minify_syntax {
                let mutable symbol_flags: js_ast::SymbolFlags = 0
                when e.target.data is {
                    &js_ast::EIdentifier as target => {
                        symbol_flags = p.symbols.get(target.ref).flags
                    }
                    &js_ast::EImportIdentifier as target => {
                        let ref = js_ast::follow_symbols(p.symbols, target.ref)
                        symbol_flags = p.symbols.get(ref).flags
                    }
                }
                if (symbol_flags & (js_ast::IS_EMPTY_FUNCTION | js_ast::COULD_POTENTIALLY_BE_MUTATED)) == js_ast::IS_EMPTY_FUNCTION {
                    let mutable replacement: js_ast::Expr = js_ast::Expr {}
                    for arg_1 in e.args {
                        {
                            let (_, ok_8) = try_as<&js_ast::ESpread>(arg_1.data)
                            if ok_8 {
                                arg_1.data = &js_ast::EArray { items: ([js_ast::Expr]) { arg_1 }, is_single_line: true }
                            }
                        }
                        replacement = js_ast::join_with_comma(replacement, js_ast::simplify_unused_expr(arg_1, p.options.unsupported_features, p.is_unbound))
                    }
                    if (replacement.data == nil) or ((flags & EXPR_RESULT_IS_UNUSED) == 0) {
                        replacement = js_ast::join_with_comma(replacement, js_ast::Expr { loc: expr.loc, data: js_ast::e_undefined_shared })
                    }
                    p.print_expr(p.guard_against_behavior_change_due_to_substitution(replacement, flags), level, flags)
                    break
                }
                if ((symbol_flags & (js_ast::IS_IDENTITY_FUNCTION | js_ast::COULD_POTENTIALLY_BE_MUTATED)) == js_ast::IS_IDENTITY_FUNCTION) and (e.args.length() == 1) {
                    let mutable arg_2 = e.args[0]
                    {
                        let (_, ok_9) = try_as<&js_ast::ESpread>(arg_2.data)
                        if not ok_9 {
                            if (flags & EXPR_RESULT_IS_UNUSED) != 0 {
                                arg_2 = js_ast::simplify_unused_expr(arg_2, p.options.unsupported_features, p.is_unbound)
                            }
                            p.print_expr(p.guard_against_behavior_change_due_to_substitution(arg_2, flags), level, flags)
                            break
                        }
                    }
                }
            }
            let mutable wrap_1 = (level >= js_ast::L_NEW) or ((flags & FORBID_CALL) != 0)
            let mutable target_flags: PrintExprFlags = 0
            if e.optional_chain == js_ast::OPTIONAL_CHAIN_NONE {
                target_flags = HAS_NON_OPTIONAL_CHAIN_PARENT
            } else if (flags & HAS_NON_OPTIONAL_CHAIN_PARENT) != 0 {
                wrap_1 = true
            }
            let has_pure_comment_1 = not p.options.minify_whitespace and e.can_be_unwrapped_if_unused
            if has_pure_comment_1 and (level >= js_ast::L_POSTFIX) {
                wrap_1 = true
            }
            if wrap_1 {
                p.print("(")
            }
            if has_pure_comment_1 {
                let mutable flags_1 = p.save_expr_start_flags()
                p.add_source_mapping(expr.loc)
                p.print("/* @__PURE__ */ ")
                p.restore_expr_start_flags(flags_1)
            }
            p.call_target = e.target.data
            if ((e.kind != js_ast::DIRECT_EVAL) and p.is_unbound_eval_identifier(e.target) and (e.optional_chain == js_ast::OPTIONAL_CHAIN_NONE)) or ((e.kind != js_ast::TARGET_WAS_ORIGINALLY_PROPERTY_ACCESS) and js_ast::is_property_access(e.target)) {
                p.print("(0,")
                p.print_space()
                p.print_expr(e.target, js_ast::L_POSTFIX, IS_CALL_TARGET_OR_TEMPLATE_TAG)
                p.print(")")
            } else {
                p.print_expr(e.target, js_ast::L_POSTFIX, IS_CALL_TARGET_OR_TEMPLATE_TAG | target_flags)
            }
            if e.optional_chain == js_ast::OPTIONAL_CHAIN_START {
                p.print("?.")
            }
            let mutable is_multi_line_3 = not p.options.minify_whitespace and ((e.is_multi_line and (e.args.length() > 0)) or p.will_print_expr_comments_for_any_of(e.args) or p.will_print_expr_comments_at_loc(e.close_paren_loc))
            p.print("(")
            if is_multi_line_3 {
                p.options.indent += 1
            }
            for (i_1, arg_3) in e.args {
                if is_multi_line_3 {
                    if i_1 != 0 {
                        p.print(",")
                    }
                    p.print_newline()
                    p.print_indent()
                } else if i_1 != 0 {
                    p.print(",")
                    p.print_space()
                }
                p.print_expr(arg_3, js_ast::L_COMMA, 0)
            }
            if is_multi_line_3 {
                p.print_newline()
                p.print_expr_comments_after_close_token_at_loc(e.close_paren_loc)
                p.options.indent -= 1
                p.print_indent()
            }
            if e.close_paren_loc.start > expr.loc.start {
                p.add_source_mapping(e.close_paren_loc)
            }
            p.print(")")
            if wrap_1 {
                p.print(")")
            }
        }
        &js_ast::ERequireString as e => {
            p.add_source_mapping(expr.loc)
            p.print_require_or_import_expr(e.import_record_index, level, flags, e.close_paren_loc)
        }
        &js_ast::ERequireResolveString as e => {
            let record_loc = p.import_records[e.import_record_index].range.loc
            let mutable is_multi_line_4 = p.will_print_expr_comments_at_loc(record_loc) or p.will_print_expr_comments_at_loc(e.close_paren_loc)
            let mutable wrap_2 = (level >= js_ast::L_NEW) or ((flags & FORBID_CALL) != 0)
            if wrap_2 {
                p.print("(")
            }
            p.print_space_before_identifier()
            p.add_source_mapping(expr.loc)
            p.print("require.resolve(")
            if is_multi_line_4 {
                p.print_newline()
                p.options.indent += 1
                p.print_indent()
                p.print_expr_comments_at_loc(record_loc)
            }
            p.print_path(e.import_record_index, ast::IMPORT_REQUIRE_RESOLVE)
            if is_multi_line_4 {
                p.print_newline()
                p.print_expr_comments_after_close_token_at_loc(e.close_paren_loc)
                p.options.indent -= 1
                p.print_indent()
            }
            if e.close_paren_loc.start > expr.loc.start {
                p.add_source_mapping(e.close_paren_loc)
            }
            p.print(")")
            if wrap_2 {
                p.print(")")
            }
        }
        &js_ast::EImportString as e => {
            p.add_source_mapping(expr.loc)
            p.print_require_or_import_expr(e.import_record_index, level, flags, e.close_paren_loc)
        }
        &js_ast::EImportCall as e => {
            let print_import_assertions = (e.options_or_nil.data != nil) and not p.options.unsupported_features.has(compat::IMPORT_ASSERTIONS)
            let mutable is_multi_line_5 = not p.options.minify_whitespace and (p.will_print_expr_comments_at_loc(e.expr.loc) or (print_import_assertions and p.will_print_expr_comments_at_loc(e.options_or_nil.loc)) or p.will_print_expr_comments_at_loc(e.close_paren_loc))
            let mutable wrap_3 = (level >= js_ast::L_NEW) or ((flags & FORBID_CALL) != 0)
            if wrap_3 {
                p.print("(")
            }
            p.print_space_before_identifier()
            p.add_source_mapping(expr.loc)
            p.print("import(")
            if is_multi_line_5 {
                p.print_newline()
                p.options.indent += 1
                p.print_indent()
            }
            p.print_expr(e.expr, js_ast::L_COMMA, 0)
            if print_import_assertions {
                p.print(",")
                if is_multi_line_5 {
                    p.print_newline()
                    p.print_indent()
                } else {
                    p.print_space()
                }
                p.print_expr(e.options_or_nil, js_ast::L_COMMA, 0)
            }
            if is_multi_line_5 {
                p.print_newline()
                p.print_expr_comments_after_close_token_at_loc(e.close_paren_loc)
                p.options.indent -= 1
                p.print_indent()
            }
            p.print(")")
            if wrap_3 {
                p.print(")")
            }
        }
        &js_ast::EDot as e => {
            let mutable wrap_4 = false
            if e.optional_chain == js_ast::OPTIONAL_CHAIN_NONE {
                flags |= HAS_NON_OPTIONAL_CHAIN_PARENT
                {
                    let (id, ok_10) = try_as<&js_ast::EImportIdentifier>(e.target.data)
                    if ok_10 {
                        let ref_1 = js_ast::follow_symbols(p.symbols, id.ref)
                        {
                            let symbol = p.symbols.get(ref_1)
                            if symbol.kind == js_ast::SYMBOL_TS_ENUM {
                                {
                                    let (enum, ok_11) = p.options.ts_enums[ref_1]
                                    if ok_11 {
                                        {
                                            let (value, ok_12) = enum[e.name]
                                            if ok_12 {
                                                if value.string != nil {
                                                    p.print_quoted_utf16(value.string, true)
                                                } else {
                                                    p.print_number(value.number, level)
                                                }
                                                if not p.options.minify_whitespace and not p.options.minify_identifiers and not strings::contains(e.name, "*/") {
                                                    p.print(" /* ")
                                                    p.print(e.name)
                                                    p.print(" */")
                                                }
                                                break
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            } else {
                if (flags & HAS_NON_OPTIONAL_CHAIN_PARENT) != 0 {
                    wrap_4 = true
                    p.print("(")
                }
                flags &= ~HAS_NON_OPTIONAL_CHAIN_PARENT
            }
            p.print_expr(e.target, js_ast::L_POSTFIX, flags & (FORBID_CALL | HAS_NON_OPTIONAL_CHAIN_PARENT))
            if p.can_print_identifier(e.name) {
                if (e.optional_chain != js_ast::OPTIONAL_CHAIN_START) and (p.need_space_before_dot == p.js.length()) {
                    p.print(" ")
                }
                if e.optional_chain == js_ast::OPTIONAL_CHAIN_START {
                    p.print("?.")
                } else {
                    p.print(".")
                }
                p.add_source_mapping(e.name_loc)
                p.print_identifier(e.name)
            } else {
                if e.optional_chain == js_ast::OPTIONAL_CHAIN_START {
                    p.print("?.")
                }
                p.print("[")
                p.add_source_mapping(e.name_loc)
                p.print_quoted_utf8(e.name, true)
                p.print("]")
            }
            if wrap_4 {
                p.print(")")
            }
        }
        &js_ast::EIndex as e => {
            let mutable wrap_5 = false
            if e.optional_chain == js_ast::OPTIONAL_CHAIN_NONE {
                flags |= HAS_NON_OPTIONAL_CHAIN_PARENT
                {
                    let (index, ok_13) = try_as<&js_ast::EString>(e.index.data)
                    if ok_13 {
                        {
                            let (id_1, ok_14) = try_as<&js_ast::EImportIdentifier>(e.target.data)
                            if ok_14 {
                                let ref_2 = js_ast::follow_symbols(p.symbols, id_1.ref)
                                {
                                    let symbol_1 = p.symbols.get(ref_2)
                                    if symbol_1.kind == js_ast::SYMBOL_TS_ENUM {
                                        {
                                            let (enum_1, ok_15) = p.options.ts_enums[ref_2]
                                            if ok_15 {
                                                let name_2 = helpers::utf16_to_string(index.value)
                                                {
                                                    let (value_1, ok_16) = enum_1[name_2]
                                                    if ok_16 {
                                                        if value_1.string != nil {
                                                            p.print_quoted_utf16(value_1.string, true)
                                                        } else {
                                                            p.print_number(value_1.number, level)
                                                        }
                                                        if not p.options.minify_whitespace and not p.options.minify_identifiers and not strings::contains(name_2, "*/") {
                                                            p.print(" /* ")
                                                            p.print(name_2)
                                                            p.print(" */")
                                                        }
                                                        break
                                                    }
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            } else {
                if (flags & HAS_NON_OPTIONAL_CHAIN_PARENT) != 0 {
                    wrap_5 = true
                    p.print("(")
                }
                flags &= ~HAS_NON_OPTIONAL_CHAIN_PARENT
            }
            p.print_expr(e.target, js_ast::L_POSTFIX, flags & (FORBID_CALL | HAS_NON_OPTIONAL_CHAIN_PARENT))
            if e.optional_chain == js_ast::OPTIONAL_CHAIN_START {
                p.print("?.")
            }
            when e.index.data is {
                &js_ast::EPrivateIdentifier as index_1 => {
                    if e.optional_chain != js_ast::OPTIONAL_CHAIN_START {
                        p.print(".")
                    }
                    let name_3 = p.renamer.name_for_symbol(index_1.ref)
                    p.add_source_mapping_for_name(e.index.loc, name_3, index_1.ref)
                    p.print_identifier(name_3)
                }
                &js_ast::EMangledProp as index_1 => {
                    {
                        let name_4 = p.mangled_prop_name(index_1.ref)
                        if p.can_print_identifier(name_4) {
                            if e.optional_chain != js_ast::OPTIONAL_CHAIN_START {
                                p.print(".")
                            }
                            p.add_source_mapping_for_name(e.index.loc, name_4, index_1.ref)
                            p.print_identifier(name_4)
                        } else {
                            let mutable is_multi_line_6 = p.will_print_expr_comments_at_loc(e.index.loc) or p.will_print_expr_comments_at_loc(e.close_bracket_loc)
                            p.print("[")
                            if is_multi_line_6 {
                                p.print_newline()
                                p.options.indent += 1
                                p.print_indent()
                            }
                            p.print_expr_comments_at_loc(e.index.loc)
                            p.add_source_mapping(e.index.loc)
                            p.print_quoted_utf8(name_4, true)
                            if is_multi_line_6 {
                                p.print_newline()
                                p.print_expr_comments_after_close_token_at_loc(e.close_bracket_loc)
                                p.options.indent -= 1
                                p.print_indent()
                            }
                            if e.close_bracket_loc.start > expr.loc.start {
                                p.add_source_mapping(e.close_bracket_loc)
                            }
                            p.print("]")
                        }
                    }
                }
                _ => {
                    let mutable is_multi_line_7 = p.will_print_expr_comments_at_loc(e.index.loc) or p.will_print_expr_comments_at_loc(e.close_bracket_loc)
                    p.print("[")
                    if is_multi_line_7 {
                        p.print_newline()
                        p.options.indent += 1
                        p.print_indent()
                    }
                    p.print_expr(e.index, js_ast::L_LOWEST, 0)
                    if is_multi_line_7 {
                        p.print_newline()
                        p.print_expr_comments_after_close_token_at_loc(e.close_bracket_loc)
                        p.options.indent -= 1
                        p.print_indent()
                    }
                    if e.close_bracket_loc.start > expr.loc.start {
                        p.add_source_mapping(e.close_bracket_loc)
                    }
                    p.print("]")
                }
            }
            if wrap_5 {
                p.print(")")
            }
        }
        &js_ast::EIf as e => {
            let mutable wrap_6 = level >= js_ast::L_CONDITIONAL
            if wrap_6 {
                p.print("(")
                flags &= ~FORBID_IN
            }
            p.print_expr(e.test, js_ast::L_CONDITIONAL, flags & FORBID_IN)
            p.print_space()
            p.print("?")
            p.print_space()
            p.print_expr_without_leading_newline(e.yes, js_ast::L_YIELD, 0)
            p.print_space()
            p.print(":")
            p.print_space()
            p.print_expr_without_leading_newline(e.no, js_ast::L_YIELD, flags & FORBID_IN)
            if wrap_6 {
                p.print(")")
            }
        }
        &js_ast::EArrow as e => {
            let mutable wrap_7 = level >= js_ast::L_ASSIGN
            if wrap_7 {
                p.print("(")
            }
            if e.is_async {
                p.add_source_mapping(expr.loc)
                p.print_space_before_identifier()
                p.print("async")
                p.print_space()
            }
            p.print_fn_args(e.args, FnArgsOpts { open_paren_loc: expr.loc, add_mapping_for_open_paren_loc: not e.is_async, has_rest_arg: e.has_rest_arg, is_arrow: true })
            p.print_space()
            p.print("=>")
            p.print_space()
            let mutable was_printed = false
            if (e.body.block.stmts.length() == 1) and e.prefer_expr {
                {
                    let (s, ok_17) = try_as<&js_ast::SReturn>(e.body.block.stmts[0].data)
                    if ok_17 and (s.value_or_nil.data != nil) {
                        p.arrow_expr_start = p.js.length()
                        p.print_expr_without_leading_newline(s.value_or_nil, js_ast::L_COMMA, flags & FORBID_IN)
                        was_printed = true
                    }
                }
            }
            if not was_printed {
                p.print_block(e.body.loc, e.body.block)
            }
            if wrap_7 {
                p.print(")")
            }
        }
        &js_ast::EFunction as e => {
            let n = p.js.length()
            let mutable wrap_8 = (p.stmt_start == n) or (p.export_default_start == n)
            if wrap_8 {
                p.print("(")
            }
            p.print_space_before_identifier()
            p.add_source_mapping(expr.loc)
            if e.fn.is_async {
                p.print("async ")
            }
            p.print("function")
            if e.fn.is_generator {
                p.print("*")
                p.print_space()
            }
            if e.fn.name != nil {
                p.print_space_before_identifier()
                let name_5 = p.renamer.name_for_symbol(e.fn.name.ref)
                p.add_source_mapping_for_name(e.fn.name.loc, name_5, e.fn.name.ref)
                p.print_identifier(name_5)
            }
            p.print_fn(e.fn)
            if wrap_8 {
                p.print(")")
            }
        }
        &js_ast::EClass as e => {
            let n_1 = p.js.length()
            let mutable wrap_9 = (p.stmt_start == n_1) or (p.export_default_start == n_1)
            if wrap_9 {
                p.print("(")
            }
            p.print_decorators(e.class.decorators, PRINT_DECORATORS_ALL_ON_ONE_LINE)
            p.print_space_before_identifier()
            p.add_source_mapping(expr.loc)
            p.print("class")
            if e.class.name != nil {
                p.print(" ")
                let name_6 = p.renamer.name_for_symbol(e.class.name.ref)
                p.add_source_mapping_for_name(e.class.name.loc, name_6, e.class.name.ref)
                p.print_identifier(name_6)
            }
            p.print_class(e.class)
            if wrap_9 {
                p.print(")")
            }
        }
        &js_ast::EArray as e => {
            let mutable is_multi_line_8 = ((e.items.length() > 0) and not e.is_single_line) or p.will_print_expr_comments_for_any_of(e.items) or p.will_print_expr_comments_at_loc(e.close_bracket_loc)
            p.add_source_mapping(expr.loc)
            p.print("[")
            if (e.items.length() > 0) or is_multi_line_8 {
                if is_multi_line_8 {
                    p.options.indent += 1
                }
                for (i_2, item) in e.items {
                    if i_2 != 0 {
                        p.print(",")
                        if not is_multi_line_8 {
                            p.print_space()
                        }
                    }
                    if is_multi_line_8 {
                        p.print_newline()
                        p.print_indent()
                    }
                    p.print_expr(item, js_ast::L_COMMA, 0)
                    let (_, ok_18) = try_as<&js_ast::EMissing>(item.data)
                    if ok_18 and (i_2 == (e.items.length() - 1)) {
                        p.print(",")
                    }
                }
                if is_multi_line_8 {
                    p.print_newline()
                    p.print_expr_comments_after_close_token_at_loc(e.close_bracket_loc)
                    p.options.indent -= 1
                    p.print_indent()
                }
            }
            if e.close_bracket_loc.start > expr.loc.start {
                p.add_source_mapping(e.close_bracket_loc)
            }
            p.print("]")
        }
        &js_ast::EObject as e => {
            let mutable is_multi_line_9 = ((e.properties.length() > 0) and not e.is_single_line) or p.will_print_expr_comments_at_loc(e.close_brace_loc)
            if not p.options.minify_whitespace and not is_multi_line_9 {
                for property_1 in e.properties {
                    if p.will_print_expr_comments_at_loc(property_1.loc) {
                        is_multi_line_9 = true
                        break
                    }
                }
            }
            let n_2 = p.js.length()
            let mutable wrap_10 = (p.stmt_start == n_2) or (p.arrow_expr_start == n_2)
            if wrap_10 {
                p.print("(")
            }
            p.add_source_mapping(expr.loc)
            p.print("{")
            if (e.properties.length() > 0) or is_multi_line_9 {
                if is_multi_line_9 {
                    p.options.indent += 1
                }
                for (i_3, item_1) in e.properties {
                    if i_3 != 0 {
                        p.print(",")
                    }
                    if is_multi_line_9 {
                        p.print_newline()
                        p.print_indent()
                    } else {
                        p.print_space()
                    }
                    p.print_property(item_1)
                }
                if is_multi_line_9 {
                    p.print_newline()
                    p.print_expr_comments_after_close_token_at_loc(e.close_brace_loc)
                    p.options.indent -= 1
                    p.print_indent()
                } else if e.properties.length() > 0 {
                    p.print_space()
                }
            }
            if e.close_brace_loc.start > expr.loc.start {
                p.add_source_mapping(e.close_brace_loc)
            }
            p.print("}")
            if wrap_10 {
                p.print(")")
            }
        }
        &js_ast::EBoolean as e => {
            p.add_source_mapping(expr.loc)
            if p.options.minify_syntax {
                if level >= js_ast::L_PREFIX {
                    if e.value {
                        p.print("(!0)")
                    } else {
                        p.print("(!1)")
                    }
                } else {
                    if e.value {
                        p.print("!0")
                    } else {
                        p.print("!1")
                    }
                }
            } else {
                p.print_space_before_identifier()
                if e.value {
                    p.print("true")
                } else {
                    p.print("false")
                }
            }
        }
        &js_ast::EString as e => {
            p.add_source_mapping(expr.loc)
            if e.prefer_template and not p.options.minify_syntax and not p.options.unsupported_features.has(compat::TEMPLATE_LITERAL) {
                p.print("`")
                p.print_unquoted_utf16(e.value, '`')
                p.print("`")
                return
            }
            p.print_quoted_utf16(e.value, true)
        }
        &js_ast::ETemplate as e => {
            if p.options.minify_syntax and (e.tag_or_nil.data == nil) and (e.parts.length() == 0) {
                p.add_source_mapping(expr.loc)
                p.print_quoted_utf16(e.head_cooked, true)
                return
            }
            if e.tag_or_nil.data != nil {
                let mutable tag_is_property_access = false
                when e.tag_or_nil.data is {
                    &js_ast::EDot | &js_ast::EIndex => {
                        tag_is_property_access = true
                    }
                }
                if not e.tag_was_originally_property_access and tag_is_property_access {
                    p.print("(0,")
                    p.print_space()
                    p.print_expr(e.tag_or_nil, js_ast::L_LOWEST, IS_CALL_TARGET_OR_TEMPLATE_TAG)
                    p.print(")")
                } else if js_ast::is_optional_chain(e.tag_or_nil) {
                    p.print("(")
                    p.print_expr(e.tag_or_nil, js_ast::L_LOWEST, IS_CALL_TARGET_OR_TEMPLATE_TAG)
                    p.print(")")
                } else {
                    p.print_expr(e.tag_or_nil, js_ast::L_POSTFIX, IS_CALL_TARGET_OR_TEMPLATE_TAG)
                }
            } else {
                p.add_source_mapping(expr.loc)
            }
            p.print("`")
            if e.tag_or_nil.data != nil {
                p.print(e.head_raw)
            } else {
                p.print_unquoted_utf16(e.head_cooked, '`')
            }
            for part in e.parts {
                p.print("${")
                p.print_expr(part.value, js_ast::L_LOWEST, 0)
                p.print("}")
                if e.tag_or_nil.data != nil {
                    p.print(part.tail_raw)
                } else {
                    p.print_unquoted_utf16(part.tail_cooked, '`')
                }
            }
            p.print("`")
        }
        &js_ast::ERegExp as e => {
            let buffer = p.js
            let n_3 = buffer.length()
            if not p.options.unsupported_features.has(compat::INLINE_SCRIPT) and (n_3 > 0) {
                {
                    let last = buffer[n_3 - 1]
                    if (last == '/') or ((last == '<') and (e.value.length() >= 7) and strings::equal_fold(e.value[..<7], "/script")) {
                        p.print(" ")
                    }
                }
            }
            p.add_source_mapping(expr.loc)
            p.print(e.value)
            p.prev_reg_exp_end = p.js.length()
        }
        &js_ast::EInlinedEnum as e => {
            p.print_expr(e.value, level, flags)
            if not p.options.minify_whitespace and not p.options.minify_identifiers {
                p.print(" /* ")
                p.print(e.comment)
                p.print(" */")
            }
        }
        &js_ast::EBigInt as e => {
            p.print_space_before_identifier()
            p.add_source_mapping(expr.loc)
            p.print(e.value)
            p.print("n")
        }
        &js_ast::ENumber as e => {
            p.add_source_mapping(expr.loc)
            p.print_number(e.value, level)
        }
        &js_ast::EIdentifier as e => {
            let name_7 = p.renamer.name_for_symbol(e.ref)
            let mutable wrap_11 = (p.js.length() == p.for_of_init_start) and ((name_7 == "let") or (((flags & IS_FOLLOWED_BY_OF) != 0) and ((flags & IS_INSIDE_FOR_AWAIT) == 0) and (name_7 == "async")))
            if wrap_11 {
                p.print("(")
            }
            p.print_space_before_identifier()
            p.add_source_mapping_for_name(expr.loc, name_7, e.ref)
            p.print_identifier(name_7)
            if wrap_11 {
                p.print(")")
            }
        }
        &js_ast::EImportIdentifier as e => {
            let ref_3 = js_ast::follow_symbols(p.symbols, e.ref)
            let symbol_2 = p.symbols.get(ref_3)
            if symbol_2.import_item_status == js_ast::IMPORT_ITEM_MISSING {
                p.print_undefined(expr.loc, level)
            } else if symbol_2.namespace_alias != nil {
                let mutable wrap_12 = (p.call_target == e) and e.was_originally_identifier
                if wrap_12 {
                    if p.options.minify_whitespace {
                        p.print("(0,")
                    } else {
                        p.print("(0, ")
                    }
                }
                p.print_space_before_identifier()
                p.add_source_mapping(expr.loc)
                p.print_identifier(p.renamer.name_for_symbol(symbol_2.namespace_alias.namespace_ref))
                let alias_ = symbol_2.namespace_alias.alias
                if not e.prefer_quoted_key and p.can_print_identifier(alias_) {
                    p.print(".")
                    p.add_source_mapping_for_name(expr.loc, alias_, ref_3)
                    p.print_identifier(alias_)
                } else {
                    p.print("[")
                    p.add_source_mapping_for_name(expr.loc, alias_, ref_3)
                    p.print_quoted_utf8(alias_, true)
                    p.print("]")
                }
                if wrap_12 {
                    p.print(")")
                }
            } else {
                {
                    let value_2 = p.options.const_values[ref_3]
                    if value_2.kind != js_ast::CONST_VALUE_NONE {
                        p.print_expr(js_ast::const_value_to_expr(expr.loc, value_2), level, flags)
                    } else {
                        p.print_space_before_identifier()
                        let name_8 = p.renamer.name_for_symbol(ref_3)
                        p.add_source_mapping_for_name(expr.loc, name_8, ref_3)
                        p.print_identifier(name_8)
                    }
                }
            }
        }
        &js_ast::EAwait as e => {
            let mutable wrap_13 = level >= js_ast::L_PREFIX
            if wrap_13 {
                p.print("(")
            }
            p.print_space_before_identifier()
            p.add_source_mapping(expr.loc)
            p.print("await")
            p.print_space()
            p.print_expr(e.value, js_ast::L_PREFIX - 1, 0)
            if wrap_13 {
                p.print(")")
            }
        }
        &js_ast::EYield as e => {
            let mutable wrap_14 = level >= js_ast::L_ASSIGN
            if wrap_14 {
                p.print("(")
            }
            p.print_space_before_identifier()
            p.add_source_mapping(expr.loc)
            p.print("yield")
            if e.value_or_nil.data != nil {
                if e.is_star {
                    p.print("*")
                }
                p.print_space()
                p.print_expr_without_leading_newline(e.value_or_nil, js_ast::L_YIELD, 0)
            }
            if wrap_14 {
                p.print(")")
            }
        }
        &js_ast::EUnary as e => {
            let entry = js_ast::op_table[e.op]
            let mutable wrap_15 = level >= entry.level
            if wrap_15 {
                p.print("(")
            }
            if not e.op.is_prefix() {
                p.print_expr(e.value, js_ast::L_POSTFIX - 1, PARENT_WAS_UNARY_OR_BINARY)
            }
            if entry.is_keyword {
                p.print_space_before_identifier()
                if e.op.is_prefix() {
                    p.add_source_mapping(expr.loc)
                }
                p.print(entry.text)
                p.print_space()
            } else {
                p.print_space_before_operator(e.op)
                if e.op.is_prefix() {
                    p.add_source_mapping(expr.loc)
                }
                p.print(entry.text)
                p.prev_op = e.op
                p.prev_op_end = p.js.length()
            }
            if e.op.is_prefix() {
                let mutable value_flags = PARENT_WAS_UNARY_OR_BINARY
                if e.op == js_ast::UN_OP_DELETE {
                    value_flags |= IS_DELETE_TARGET
                }
                if ((e.op == js_ast::UN_OP_TYPEOF) and not e.was_originally_typeof_identifier and p.is_unbound_identifier(e.value)) or ((e.op == js_ast::UN_OP_DELETE) and not e.was_originally_delete_of_identifier_or_property_access and p.is_identifier_or_numeric_constant_or_property_access(e.value)) {
                    p.print("(0,")
                    p.print_space()
                    p.print_expr(e.value, js_ast::L_PREFIX - 1, value_flags)
                    p.print(")")
                } else {
                    p.print_expr(e.value, js_ast::L_PREFIX - 1, value_flags)
                }
            }
            if wrap_15 {
                p.print(")")
            }
        }
        &js_ast::EBinary as e => {
            let mutable v = BinaryExprVisitor { e: e, level: level, flags: flags }
            let stack_bottom = p.binary_expr_stack.length()
            loop {
                if not v.check_and_prepare(p) {
                    break
                }
                let left = v.e.left
                let (left_binary, ok_19) = try_as<&js_ast::EBinary>(left.data)
                if not ok_19 {
                    p.print_expr(left, v.left_level, v.left_flags)
                    v.visit_right_and_finish(p)
                    break
                }
                p.print_expr_comments_at_loc(left.loc)
                p.binary_expr_stack = p.binary_expr_stack.appending(v)
                v = BinaryExprVisitor { e: left_binary, level: v.left_level, flags: v.left_flags }
            }
            loop {
                let n_4 = p.binary_expr_stack.length() - 1
                if n_4 < stack_bottom {
                    break
                }
                let mutable v_1 = p.binary_expr_stack[n_4]
                p.binary_expr_stack = p.binary_expr_stack[..<n_4]
                v_1.visit_right_and_finish(p)
            }
        }
        _ => {
            panic(fmt::sprintf("Unexpected expression of type %T", expr.data))
        }
    }
}

// The handling of binary expressions is convoluted because we're using
// iteration on the heap instead of recursion on the call stack to avoid
// stack overflow for deeply-nested ASTs. See the comments for the similar
// code in the JavaScript parser for details.
struct BinaryExprVisitor {
    e: &js_ast::EBinary,
    level: js_ast::L,
    flags: PrintExprFlags,
    left_level: js_ast::L,
    left_flags: PrintExprFlags,
    entry: js_ast::OpTableEntry,
    wrap: boolean,
    right_level: js_ast::L,
}

function (mutable v: &BinaryExprVisitor).check_and_prepare(p: &Printer) -> boolean {
    let e = v.e
    if e.op == js_ast::BIN_OP_COMMA {
        if (v.flags & DID_ALREADY_SIMPLIFY_UNUSED_EXPRS) == 0 {
            let left = p.simplify_unused_expr(e.left)
            let mutable right = e.right
            if (v.flags & EXPR_RESULT_IS_UNUSED) != 0 {
                right = p.simplify_unused_expr(right)
            }
            if (left.data != e.left.data) or (right.data != e.right.data) {
                p.print_expr(p.guard_against_behavior_change_due_to_substitution(js_ast::join_with_comma(left, right), v.flags), v.level, v.flags | DID_ALREADY_SIMPLIFY_UNUSED_EXPRS)
                return false
            }
        } else {
            v.flags |= DID_ALREADY_SIMPLIFY_UNUSED_EXPRS
        }
    }
    v.entry = js_ast::op_table[e.op]
    v.wrap = (v.level >= v.entry.level) or ((e.op == js_ast::BIN_OP_IN) and ((v.flags & FORBID_IN) != 0))
    {
        let n = p.js.length()
        if (p.stmt_start == n) or (p.arrow_expr_start == n) {
            {
                let (_, ok) = try_as<&js_ast::EObject>(e.left.data)
                if ok {
                    v.wrap = true
                }
            }
        }
    }
    if v.wrap {
        p.print("(")
        v.flags &= ~FORBID_IN
    }
    v.left_level = v.entry.level - 1
    v.right_level = v.entry.level - 1
    if e.op.is_right_associative() {
        v.left_level = v.entry.level
    }
    if e.op.is_left_associative() {
        v.right_level = v.entry.level
    }
    when e.op is {
        js_ast::BIN_OP_NULLISH_COALESCING => {
            {
                let (left_1, ok_1) = try_as<&js_ast::EBinary>(e.left.data)
                if ok_1 and ((left_1.op == js_ast::BIN_OP_LOGICAL_OR) or (left_1.op == js_ast::BIN_OP_LOGICAL_AND)) {
                    v.left_level = js_ast::L_PREFIX
                }
            }
            {
                let (mutable right_1, ok_2) = try_as<&js_ast::EBinary>(e.right.data)
                if ok_2 and ((right_1.op == js_ast::BIN_OP_LOGICAL_OR) or (right_1.op == js_ast::BIN_OP_LOGICAL_AND)) {
                    v.right_level = js_ast::L_PREFIX
                }
            }
        }
        js_ast::BIN_OP_POW => {
            {
                let (left_2, ok_3) = try_as<&js_ast::EUnary>(e.left.data)
                if ok_3 and (left_2.op.unary_assign_target() == js_ast::ASSIGN_TARGET_NONE) {
                    v.left_level = js_ast::L_CALL
                } else {
                    {
                        let (_, ok_4) = try_as<&js_ast::EAwait>(e.left.data)
                        if ok_4 {
                            v.left_level = js_ast::L_CALL
                        } else {
                            {
                                let (_, ok_5) = try_as<&js_ast::EUndefined>(e.left.data)
                                if ok_5 {
                                    v.left_level = js_ast::L_CALL
                                } else {
                                    {
                                        let (_, ok_6) = try_as<&js_ast::ENumber>(e.left.data)
                                        if ok_6 {
                                            v.left_level = js_ast::L_CALL
                                        } else if p.options.minify_syntax {
                                            {
                                                let (_, ok_7) = try_as<&js_ast::EBoolean>(e.left.data)
                                                if ok_7 {
                                                    v.left_level = js_ast::L_CALL
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
    {
        let (private_, ok_8) = try_as<&js_ast::EPrivateIdentifier>(e.left.data)
        if ok_8 and (e.op == js_ast::BIN_OP_IN) {
            let name = p.renamer.name_for_symbol(private_.ref)
            p.add_source_mapping_for_name(e.left.loc, name, private_.ref)
            p.print_identifier(name)
            v.visit_right_and_finish(p)
            return false
        }
    }
    if e.op == js_ast::BIN_OP_COMMA {
        v.left_flags = (v.flags & FORBID_IN) | EXPR_RESULT_IS_UNUSED | PARENT_WAS_UNARY_OR_BINARY
    } else {
        v.left_flags = (v.flags & FORBID_IN) | PARENT_WAS_UNARY_OR_BINARY
    }
    return true
}

function (v: &BinaryExprVisitor).visit_right_and_finish(mutable p: &Printer) {
    let e = v.e
    if e.op != js_ast::BIN_OP_COMMA {
        p.print_space()
    }
    if v.entry.is_keyword {
        p.print_space_before_identifier()
        p.print(v.entry.text)
    } else {
        p.print_space_before_operator(e.op)
        p.print(v.entry.text)
        p.prev_op = e.op
        p.prev_op_end = p.js.length()
    }
    p.print_space()
    if e.op == js_ast::BIN_OP_COMMA {
        p.print_expr(e.right, v.right_level, (v.flags & (FORBID_IN | EXPR_RESULT_IS_UNUSED)) | PARENT_WAS_UNARY_OR_BINARY)
    } else {
        p.print_expr(e.right, v.right_level, (v.flags & FORBID_IN) | PARENT_WAS_UNARY_OR_BINARY)
    }
    if v.wrap {
        p.print(")")
    }
}

function (p: &Printer).is_unbound_eval_identifier(value: js_ast::Expr) -> boolean {
    {
        let (id, ok) = try_as<&js_ast::EIdentifier>(value.data)
        if ok {
            let symbol = p.symbols.get(js_ast::follow_symbols(p.symbols, id.ref))
            return (symbol.kind == js_ast::SYMBOL_UNBOUND) and (symbol.original_name == "eval")
        }
    }
    return false
}

// Convert an integer to a byte slice without any allocations
function (p: &Printer).small_int_to_bytes(mutable n: integer) -> [byte] {
    let was_negative = n < 0
    if was_negative {
        n = -n
    }
    let mutable bytes_1 = p.int_to_bytes_buffer[..]
    let mutable start = bytes_1.length()
    loop {
        start -= 1
        bytes_1[start] = '0' + ((n % 10) as byte)
        n /= 10
        if n == 0 {
            break
        }
    }
    if was_negative {
        start -= 1
        bytes_1[start] = '-'
    }
    return bytes_1[start..]
}

function parse_small_int(mutable bytes_1: [byte]) -> integer {
    let was_negative = bytes_1[0] == '-'
    if was_negative {
        bytes_1 = bytes_1[1..]
    }
    let mutable n = 0
    for c in bytes_1 {
        n = (n * 10) + ((c - '0') as integer)
    }
    if was_negative {
        return -n
    }
    return n
}

function (mutable p: &Printer).print_non_negative_float(abs_value: float) {
    if abs_value < 1000 {
        {
            let as_int = (abs_value as int64)
            if abs_value == (as_int as float) {
                p.print_bytes(p.small_int_to_bytes((as_int as integer)))
                p.need_space_before_dot = p.js.length()
                return
            }
        }
    }
    let mutable result = (strconv::format_float(abs_value, 'g', -1, 64) as [byte])
    {
        let e = bytes::last_index_byte(result, 'e')
        if e != -1 {
            let mutable from = e + 1
            let mutable to = from
            when result[from] is {
                '+' => {
                    from += 1
                }
                '-' => {
                    to += 1
                    from += 1
                }
            }
            while (from < result.length()) and (result[from] == '0') {
                from += 1
            }
            result = result[..<to].extend(result[from..])
        }
    }
    let dot = bytes::index_byte(result, '.')
    if (dot == 1) and (result[0] == '0') {
        let mutable after_dot = 2
        if p.options.minify_whitespace {
            result = result[1..]
            after_dot -= 1
        }
        if result[after_dot] == '0' {
            let mutable i = after_dot + 1
            while result[i] == '0' {
                i += 1
            }
            let remaining = result[i..]
            let exponent = p.small_int_to_bytes(after_dot - i - remaining.length())
            if result.length() > (remaining.length() + 1 + exponent.length()) {
                result = remaining.appending('e').extend(exponent)
            }
        }
    } else if dot != -1 {
        {
            let e_1 = bytes::last_index_byte(result, 'e')
            if e_1 != -1 {
                let integer_1 = result[..<dot]
                let fraction = result[dot + 1..<e_1]
                let exponent_1 = parse_small_int(result[e_1 + 1..]) - fraction.length()
                if (exponent_1 >= 0) and (exponent_1 <= 2) {
                    if result.length() >= (integer_1.length() + fraction.length() + exponent_1) {
                        result = integer_1.extend(fraction)
                        {
                            let mutable i_1 = 0
                            while i_1 < exponent_1 {
                                result = result.appending('0')
                                i_1 += 1
                            }
                        }
                    }
                } else {
                    let exponent_2 = p.small_int_to_bytes(exponent_1)
                    if result.length() >= (integer_1.length() + fraction.length() + 1 + exponent_2.length()) {
                        result = integer_1.extend(fraction).appending('e').extend(exponent_2)
                    }
                }
            }
        }
    } else if result[result.length() - 1] == '0' {
        let mutable i_2 = result.length() - 1
        while (i_2 > 0) and (result[i_2 - 1] == '0') {
            i_2 -= 1
        }
        let remaining_1 = result[..<i_2]
        let exponent_3 = p.small_int_to_bytes(result.length() - i_2)
        if result.length() > (remaining_1.length() + 1 + exponent_3.length()) {
            result = remaining_1.appending('e').extend(exponent_3)
        }
    }
    if p.options.minify_whitespace and (abs_value >= 1_000_000_000_000) and (abs_value <= 0xFFFF_FFFF_FFFF_F800) {
        {
            let as_int_1 = (abs_value as uint64)
            if abs_value == (as_int_1 as float) {
                {
                    let hex = strconv::format_uint(as_int_1, 16)
                    if (2 + hex.length()) < result.length() {
                        result = result[..<0].appending_all(['0', 'x']).extend(hex)
                    }
                }
            }
        }
    }
    p.print_bytes(result)
    if not bytes::contains_any(result, ".ex") {
        p.need_space_before_dot = p.js.length()
    }
}

function (p: &Printer).print_decl_stmt(is_export: boolean, keyword: string, decls: [js_ast::Decl]) {
    p.print_indent()
    p.print_space_before_identifier()
    if is_export {
        p.print("export ")
    }
    p.print_decls(keyword, decls, 0)
    p.print_semicolon_after_statement()
}

function (p: &Printer).print_for_loop_init(init: js_ast::Stmt, flags: PrintExprFlags) {
    when init.data is {
        &js_ast::SExpr as s => {
            p.print_expr(s.value, js_ast::L_LOWEST, flags | EXPR_RESULT_IS_UNUSED)
        }
        &js_ast::SLocal as s => {
            when s.kind is {
                js_ast::LOCAL_VAR => {
                    p.print_decls("var", s.decls, flags)
                }
                js_ast::LOCAL_LET => {
                    p.print_decls("let", s.decls, flags)
                }
                js_ast::LOCAL_CONST => {
                    p.print_decls("const", s.decls, flags)
                }
            }
        }
        _ => {
            panic("Internal error")
        }
    }
}

function (p: &Printer).print_decls(keyword: string, decls: [js_ast::Decl], flags: PrintExprFlags) {
    p.print(keyword)
    p.print_space()
    for (i, decl) in decls {
        if i != 0 {
            p.print(",")
            p.print_space()
        }
        p.print_binding(decl.binding)
        if decl.value_or_nil.data != nil {
            p.print_space()
            p.print("=")
            p.print_space()
            p.print_expr_without_leading_newline(decl.value_or_nil, js_ast::L_COMMA, flags)
        }
    }
}

function (mutable p: &Printer).print_body(body: js_ast::Stmt) {
    {
        let (block, ok) = try_as<&js_ast::SBlock>(body.data)
        if ok {
            p.print_space()
            p.print_block(body.loc, *block)
            p.print_newline()
        } else {
            p.print_newline()
            p.options.indent += 1
            p.print_stmt(body, 0)
            p.options.indent -= 1
        }
    }
}

function (mutable p: &Printer).print_block(loc: logger::Loc, block: js_ast::SBlock) {
    p.add_source_mapping(loc)
    p.print("{")
    p.print_newline()
    p.options.indent += 1
    for stmt in block.stmts {
        p.print_semicolon_if_needed()
        p.print_stmt(stmt, CAN_OMIT_STATEMENT)
    }
    p.options.indent -= 1
    p.needs_semicolon = false
    p.print_indent()
    if block.close_brace_loc.start > loc.start {
        p.add_source_mapping(block.close_brace_loc)
    }
    p.print("}")
}

function wrap_to_avoid_ambiguous_else(mutable s: js_ast::S) -> boolean {
    loop {
        when s is {
            &js_ast::SIf as current => {
                if current.no_or_nil.data == nil {
                    return true
                }
                s = current.no_or_nil.data
            }
            &js_ast::SFor as current => {
                s = current.body.data
            }
            &js_ast::SForIn as current => {
                s = current.body.data
            }
            &js_ast::SForOf as current => {
                s = current.body.data
            }
            &js_ast::SWhile as current => {
                s = current.body.data
            }
            &js_ast::SWith as current => {
                s = current.body.data
            }
            &js_ast::SLabel as current => {
                s = current.stmt.data
            }
            _ => {
                return false
            }
        }
    }
}

function (mutable p: &Printer).print_if(s: &js_ast::SIf) {
    p.print_space_before_identifier()
    p.print("if")
    p.print_space()
    p.print("(")
    if p.will_print_expr_comments_at_loc(s.test.loc) {
        p.print_newline()
        p.options.indent += 1
        p.print_indent()
        p.print_expr(s.test, js_ast::L_LOWEST, 0)
        p.print_newline()
        p.options.indent -= 1
        p.print_indent()
    } else {
        p.print_expr(s.test, js_ast::L_LOWEST, 0)
    }
    p.print(")")
    let mutable no = s.no_or_nil
    {
        let (expr, ok) = try_as<&js_ast::SExpr>(no.data)
        if ok {
            {
                let value = p.simplify_unused_expr(expr.value)
                if value.data == nil {
                    no.data = nil
                } else if value.data != expr.value.data {
                    no.data = &js_ast::SExpr { value: value }
                }
            }
        }
    }
    {
        let (yes, ok_1) = try_as<&js_ast::SBlock>(s.yes.data)
        if ok_1 {
            p.print_space()
            p.print_block(s.yes.loc, *yes)
            if no.data != nil {
                p.print_space()
            } else {
                p.print_newline()
            }
        } else if wrap_to_avoid_ambiguous_else(s.yes.data) {
            p.print_space()
            p.print("{")
            p.print_newline()
            p.options.indent += 1
            p.print_stmt(s.yes, CAN_OMIT_STATEMENT)
            p.options.indent -= 1
            p.needs_semicolon = false
            p.print_indent()
            p.print("}")
            if no.data != nil {
                p.print_space()
            } else {
                p.print_newline()
            }
        } else {
            p.print_newline()
            p.options.indent += 1
            p.print_stmt(s.yes, 0)
            p.options.indent -= 1
            if no.data != nil {
                p.print_indent()
            }
        }
    }
    if no.data != nil {
        p.print_semicolon_if_needed()
        p.print_space_before_identifier()
        p.print("else")
        {
            let (block, ok_2) = try_as<&js_ast::SBlock>(no.data)
            if ok_2 {
                p.print_space()
                p.print_block(no.loc, *block)
                p.print_newline()
            } else {
                {
                    let (if_stmt, ok_3) = try_as<&js_ast::SIf>(no.data)
                    if ok_3 {
                        p.print_if(if_stmt)
                    } else {
                        p.print_newline()
                        p.options.indent += 1
                        p.print_stmt(no, 0)
                        p.options.indent -= 1
                    }
                }
            }
        }
    }
}

function (p: &Printer).print_indented_comment(mutable text: string) {
    if not p.options.unsupported_features.has(compat::INLINE_SCRIPT) {
        text = helpers::escape_closing_tag(text, "/script")
    }
    if strings::has_prefix(text, "/*") {
        loop {
            let newline = strings::index_byte(text, '\n')
            if newline == -1 {
                break
            }
            p.print(text[..<newline + 1])
            p.print_indent()
            text = text[newline + 1..]
        }
        p.print(text)
        p.print_newline()
    } else {
        p.print(text)
        p.print("\n")
    }
}

function (mutable p: &Printer).print_path(import_record_index: uint32, import_kind: ast::ImportKind) {
    let record = p.import_records[import_record_index]
    p.add_source_mapping(record.range.loc)
    p.print_quoted_utf8(record.path.text, false)
    if p.options.needs_metafile {
        let mutable external = ""
        if (record.flags & ast::SHOULD_NOT_BE_EXTERNAL_IN_METAFILE) == 0 {
            external = ",\n          \"external\": true"
        }
        p.json_metadata_imports = p.json_metadata_imports.appending(fmt::sprintf("\n        {\n          \"path\": %s,\n          \"kind\": %s%s\n        }", helpers::quote_for_json(record.path.text, p.options.ascii_only), helpers::quote_for_json(import_kind.string_for_metafile(), p.options.ascii_only), external))
    }
    if p.options.unsupported_features.has(compat::IMPORT_ASSERTIONS) {
        return
    }
    if (record.assertions != nil) and (import_kind == ast::IMPORT_STMT) {
        p.print_space()
        p.add_source_mapping(record.assertions.assert_loc)
        p.print("assert")
        p.print_space()
        p.print_import_assertions_clause(*record.assertions)
    }
}

function (mutable p: &Printer).print_import_call_assertions(assertions: &ast::ImportAssertions, outer_is_multi_line: boolean) {
    if p.options.unsupported_features.has(compat::IMPORT_ASSERTIONS) {
        return
    }
    if assertions == nil {
        return
    }
    let is_multi_line = p.will_print_expr_comments_at_loc(assertions.assert_loc) or p.will_print_expr_comments_at_loc(assertions.inner_open_brace_loc) or p.will_print_expr_comments_at_loc(assertions.outer_close_brace_loc)
    p.print(",")
    if outer_is_multi_line {
        p.print_newline()
        p.print_indent()
    } else {
        p.print_space()
    }
    p.print_expr_comments_at_loc(assertions.outer_open_brace_loc)
    p.add_source_mapping(assertions.outer_open_brace_loc)
    p.print("{")
    if is_multi_line {
        p.print_newline()
        p.options.indent += 1
        p.print_indent()
    } else {
        p.print_space()
    }
    p.print_expr_comments_at_loc(assertions.assert_loc)
    p.add_source_mapping(assertions.assert_loc)
    p.print("assert:")
    if p.will_print_expr_comments_at_loc(assertions.inner_open_brace_loc) {
        p.print_newline()
        p.options.indent += 1
        p.print_indent()
        p.print_expr_comments_at_loc(assertions.inner_open_brace_loc)
        p.print_import_assertions_clause(*assertions)
        p.options.indent -= 1
    } else {
        p.print_space()
        p.print_import_assertions_clause(*assertions)
    }
    if is_multi_line {
        p.print_newline()
        p.print_expr_comments_after_close_token_at_loc(assertions.outer_close_brace_loc)
        p.options.indent -= 1
        p.print_indent()
    } else {
        p.print_space()
    }
    p.add_source_mapping(assertions.outer_close_brace_loc)
    p.print("}")
}

function (mutable p: &Printer).print_import_assertions_clause(assertions: ast::ImportAssertions) {
    let mutable is_multi_line = p.will_print_expr_comments_at_loc(assertions.inner_close_brace_loc)
    if not is_multi_line {
        for entry in assertions.entries {
            if p.will_print_expr_comments_at_loc(entry.key_loc) or p.will_print_expr_comments_at_loc(entry.value_loc) {
                is_multi_line = true
                break
            }
        }
    }
    p.add_source_mapping(assertions.inner_open_brace_loc)
    p.print("{")
    if is_multi_line {
        p.options.indent += 1
    }
    for (i, entry_1) in assertions.entries {
        if i > 0 {
            p.print(",")
        }
        if is_multi_line {
            p.print_newline()
            p.print_indent()
        } else {
            p.print_space()
        }
        p.print_expr_comments_at_loc(entry_1.key_loc)
        p.add_source_mapping(entry_1.key_loc)
        if not entry_1.prefer_quoted_key and p.can_print_identifier_utf16(entry_1.key) {
            p.print_space_before_identifier()
            p.print_identifier_utf16(entry_1.key)
        } else {
            p.print_quoted_utf16(entry_1.key, false)
        }
        p.print(":")
        if p.will_print_expr_comments_at_loc(entry_1.value_loc) {
            p.print_newline()
            p.options.indent += 1
            p.print_indent()
            p.print_expr_comments_at_loc(entry_1.value_loc)
            p.add_source_mapping(entry_1.value_loc)
            p.print_quoted_utf16(entry_1.value, false)
            p.options.indent -= 1
        } else {
            p.print_space()
            p.add_source_mapping(entry_1.value_loc)
            p.print_quoted_utf16(entry_1.value, false)
        }
    }
    if is_multi_line {
        p.print_newline()
        p.print_expr_comments_after_close_token_at_loc(assertions.inner_close_brace_loc)
        p.options.indent -= 1
        p.print_indent()
    } else if assertions.entries.length() > 0 {
        p.print_space()
    }
    p.add_source_mapping(assertions.inner_close_brace_loc)
    p.print("}")
}

type PrintStmtFlags = uint8

const CAN_OMIT_STATEMENT: PrintStmtFlags = 1 << 0

function (mutable p: &Printer).print_stmt(stmt: js_ast::Stmt, mutable flags: PrintStmtFlags) {
    when stmt.data is {
        &js_ast::SComment as s => {
            let text = s.text
            if s.is_legal_comment {
                when p.options.legal_comments is {
                    config::LEGAL_COMMENTS_NONE => {
                        return
                    }
                    config::LEGAL_COMMENTS_END_OF_FILE | config::LEGAL_COMMENTS_LINKED_WITH_COMMENT | config::LEGAL_COMMENTS_EXTERNAL_WITHOUT_COMMENT => {
                        if p.has_legal_comment == nil {
                            p.has_legal_comment = ({string: struct {}})::new()
                        } else {
                            {
                                let (_, ok) = p.has_legal_comment[text]
                                if ok {
                                    return
                                }
                            }
                        }
                        p.has_legal_comment[text] = struct {} {}
                        p.extracted_legal_comments = p.extracted_legal_comments.appending(text)
                        return
                    }
                }
            }
            p.print_indent()
            p.add_source_mapping(stmt.loc)
            p.print_indented_comment(text)
        }
        &js_ast::SFunction as s => {
            p.add_source_mapping(stmt.loc)
            p.print_indent()
            p.print_space_before_identifier()
            if s.is_export {
                p.print("export ")
            }
            if s.fn.is_async {
                p.print("async ")
            }
            p.print("function")
            if s.fn.is_generator {
                p.print("*")
                p.print_space()
            }
            p.print_space_before_identifier()
            let name = p.renamer.name_for_symbol(s.fn.name.ref)
            p.add_source_mapping_for_name(s.fn.name.loc, name, s.fn.name.ref)
            p.print_identifier(name)
            p.print_fn(s.fn)
            p.print_newline()
        }
        &js_ast::SClass as s => {
            p.print_decorators(s.class.decorators, PRINT_DECORATORS_ON_SEPARATE_LINES)
            p.add_source_mapping(stmt.loc)
            p.print_indent()
            p.print_space_before_identifier()
            if s.is_export {
                p.print("export ")
            }
            p.print("class ")
            let name_1 = p.renamer.name_for_symbol(s.class.name.ref)
            p.add_source_mapping_for_name(s.class.name.loc, name_1, s.class.name.ref)
            p.print_identifier(name_1)
            p.print_class(s.class)
            p.print_newline()
        }
        &js_ast::SEmpty => {
            p.add_source_mapping(stmt.loc)
            p.print_indent()
            p.print(";")
            p.print_newline()
        }
        &js_ast::SExportDefault as s => {
            p.add_source_mapping(stmt.loc)
            p.print_indent()
            {
                let (s2, ok_1) = try_as<&js_ast::SClass>(s.value.data)
                if ok_1 {
                    p.print_decorators(s2.class.decorators, PRINT_DECORATORS_ON_SEPARATE_LINES)
                }
            }
            p.print_space_before_identifier()
            p.print("export default")
            p.print_space()
            when s.value.data is {
                &js_ast::SExpr as s2_1 => {
                    p.export_default_start = p.js.length()
                    p.print_expr_without_leading_newline(s2_1.value, js_ast::L_COMMA, 0)
                    p.print_semicolon_after_statement()
                    return
                }
                &js_ast::SFunction as s2_1 => {
                    p.print_space_before_identifier()
                    if s2_1.fn.is_async {
                        p.print("async ")
                    }
                    p.print("function")
                    if s2_1.fn.is_generator {
                        p.print("*")
                        p.print_space()
                    }
                    if s2_1.fn.name != nil {
                        p.print_space_before_identifier()
                        let name_2 = p.renamer.name_for_symbol(s2_1.fn.name.ref)
                        p.add_source_mapping_for_name(s2_1.fn.name.loc, name_2, s2_1.fn.name.ref)
                        p.print_identifier(name_2)
                    }
                    p.print_fn(s2_1.fn)
                    p.print_newline()
                }
                &js_ast::SClass as s2_1 => {
                    p.print_space_before_identifier()
                    p.print("class")
                    if s2_1.class.name != nil {
                        p.print(" ")
                        let name_3 = p.renamer.name_for_symbol(s2_1.class.name.ref)
                        p.add_source_mapping_for_name(s2_1.class.name.loc, name_3, s2_1.class.name.ref)
                        p.print_identifier(name_3)
                    }
                    p.print_class(s2_1.class)
                    p.print_newline()
                }
                _ => {
                    panic("Internal error")
                }
            }
        }
        &js_ast::SExportStar as s => {
            p.add_source_mapping(stmt.loc)
            p.print_indent()
            p.print_space_before_identifier()
            p.print("export")
            p.print_space()
            p.print("*")
            p.print_space()
            if s.alias != nil {
                p.print("as")
                p.print_space()
                p.print_clause_alias(s.alias.original_name)
                p.print_space()
                p.print_space_before_identifier()
            }
            p.print("from")
            p.print_space()
            p.print_path(s.import_record_index, ast::IMPORT_STMT)
            p.print_semicolon_after_statement()
        }
        &js_ast::SExportClause as s => {
            p.add_source_mapping(stmt.loc)
            p.print_indent()
            p.print_space_before_identifier()
            p.print("export")
            p.print_space()
            p.print("{")
            if not s.is_single_line {
                p.options.indent += 1
            }
            for (i, item) in s.items {
                if i != 0 {
                    p.print(",")
                }
                if s.is_single_line {
                    p.print_space()
                } else {
                    p.print_newline()
                    p.print_indent()
                }
                let name_4 = p.renamer.name_for_symbol(item.name.ref)
                p.add_source_mapping_for_name(item.name.loc, name_4, item.name.ref)
                p.print_identifier(name_4)
                if name_4 != item.alias {
                    p.print(" as")
                    p.print_space()
                    p.add_source_mapping(item.alias_loc)
                    p.print_clause_alias(item.alias)
                }
            }
            if not s.is_single_line {
                p.options.indent -= 1
                p.print_newline()
                p.print_indent()
            } else if s.items.length() > 0 {
                p.print_space()
            }
            p.print("}")
            p.print_semicolon_after_statement()
        }
        &js_ast::SExportFrom as s => {
            p.add_source_mapping(stmt.loc)
            p.print_indent()
            p.print_space_before_identifier()
            p.print("export")
            p.print_space()
            p.print("{")
            if not s.is_single_line {
                p.options.indent += 1
            }
            for (i_1, item_1) in s.items {
                if i_1 != 0 {
                    p.print(",")
                }
                if s.is_single_line {
                    p.print_space()
                } else {
                    p.print_newline()
                    p.print_indent()
                }
                p.print_clause_alias(item_1.original_name)
                if item_1.original_name != item_1.alias {
                    p.print_space()
                    p.print_space_before_identifier()
                    p.print("as")
                    p.print_space()
                    p.print_clause_alias(item_1.alias)
                }
            }
            if not s.is_single_line {
                p.options.indent -= 1
                p.print_newline()
                p.print_indent()
            } else if s.items.length() > 0 {
                p.print_space()
            }
            p.print("}")
            p.print_space()
            p.print("from")
            p.print_space()
            p.print_path(s.import_record_index, ast::IMPORT_STMT)
            p.print_semicolon_after_statement()
        }
        &js_ast::SLocal as s => {
            p.add_source_mapping(stmt.loc)
            when s.kind is {
                js_ast::LOCAL_CONST => {
                    p.print_decl_stmt(s.is_export, "const", s.decls)
                }
                js_ast::LOCAL_LET => {
                    p.print_decl_stmt(s.is_export, "let", s.decls)
                }
                js_ast::LOCAL_VAR => {
                    p.print_decl_stmt(s.is_export, "var", s.decls)
                }
            }
        }
        &js_ast::SIf as s => {
            p.add_source_mapping(stmt.loc)
            p.print_indent()
            p.print_if(s)
        }
        &js_ast::SDoWhile as s => {
            p.add_source_mapping(stmt.loc)
            p.print_indent()
            p.print_space_before_identifier()
            p.print("do")
            {
                let (block, ok_2) = try_as<&js_ast::SBlock>(s.body.data)
                if ok_2 {
                    p.print_space()
                    p.print_block(s.body.loc, *block)
                    p.print_space()
                } else {
                    p.print_newline()
                    p.options.indent += 1
                    p.print_stmt(s.body, 0)
                    p.print_semicolon_if_needed()
                    p.options.indent -= 1
                    p.print_indent()
                }
            }
            p.print("while")
            p.print_space()
            p.print("(")
            if p.will_print_expr_comments_at_loc(s.test.loc) {
                p.print_newline()
                p.options.indent += 1
                p.print_indent()
                p.print_expr(s.test, js_ast::L_LOWEST, 0)
                p.print_newline()
                p.options.indent -= 1
                p.print_indent()
            } else {
                p.print_expr(s.test, js_ast::L_LOWEST, 0)
            }
            p.print(")")
            p.print_semicolon_after_statement()
        }
        &js_ast::SForIn as s => {
            p.add_source_mapping(stmt.loc)
            p.print_indent()
            p.print_space_before_identifier()
            p.print("for")
            p.print_space()
            p.print("(")
            let has_init_comment = p.will_print_expr_comments_at_loc(s.init.loc)
            let has_value_comment = p.will_print_expr_comments_at_loc(s.value.loc)
            if has_init_comment or has_value_comment {
                p.print_newline()
                p.options.indent += 1
                p.print_indent()
            }
            p.print_for_loop_init(s.init, FORBID_IN)
            p.print_space()
            p.print_space_before_identifier()
            p.print("in")
            if has_value_comment {
                p.print_newline()
                p.print_indent()
            } else {
                p.print_space()
            }
            p.print_expr(s.value, js_ast::L_LOWEST, 0)
            if has_init_comment or has_value_comment {
                p.print_newline()
                p.options.indent -= 1
                p.print_indent()
            }
            p.print(")")
            p.print_body(s.body)
        }
        &js_ast::SForOf as s => {
            p.add_source_mapping(stmt.loc)
            p.print_indent()
            p.print_space_before_identifier()
            p.print("for")
            if s.await.len > 0 {
                p.print(" await")
            }
            p.print_space()
            p.print("(")
            let has_init_comment_1 = p.will_print_expr_comments_at_loc(s.init.loc)
            let has_value_comment_1 = p.will_print_expr_comments_at_loc(s.value.loc)
            let mutable flags_1 = FORBID_IN | IS_FOLLOWED_BY_OF
            if s.await.len > 0 {
                flags_1 |= IS_INSIDE_FOR_AWAIT
            }
            if has_init_comment_1 or has_value_comment_1 {
                p.print_newline()
                p.options.indent += 1
                p.print_indent()
            }
            p.for_of_init_start = p.js.length()
            p.print_for_loop_init(s.init, flags_1)
            p.print_space()
            p.print_space_before_identifier()
            p.print("of")
            if has_value_comment_1 {
                p.print_newline()
                p.print_indent()
            } else {
                p.print_space()
            }
            p.print_expr(s.value, js_ast::L_COMMA, 0)
            if has_init_comment_1 or has_value_comment_1 {
                p.print_newline()
                p.options.indent -= 1
                p.print_indent()
            }
            p.print(")")
            p.print_body(s.body)
        }
        &js_ast::SWhile as s => {
            p.add_source_mapping(stmt.loc)
            p.print_indent()
            p.print_space_before_identifier()
            p.print("while")
            p.print_space()
            p.print("(")
            if p.will_print_expr_comments_at_loc(s.test.loc) {
                p.print_newline()
                p.options.indent += 1
                p.print_indent()
                p.print_expr(s.test, js_ast::L_LOWEST, 0)
                p.print_newline()
                p.options.indent -= 1
                p.print_indent()
            } else {
                p.print_expr(s.test, js_ast::L_LOWEST, 0)
            }
            p.print(")")
            p.print_body(s.body)
        }
        &js_ast::SWith as s => {
            p.add_source_mapping(stmt.loc)
            p.print_indent()
            p.print_space_before_identifier()
            p.print("with")
            p.print_space()
            p.print("(")
            if p.will_print_expr_comments_at_loc(s.value.loc) {
                p.print_newline()
                p.options.indent += 1
                p.print_indent()
                p.print_expr(s.value, js_ast::L_LOWEST, 0)
                p.print_newline()
                p.options.indent -= 1
                p.print_indent()
            } else {
                p.print_expr(s.value, js_ast::L_LOWEST, 0)
            }
            p.print(")")
            p.print_body(s.body)
        }
        &js_ast::SLabel as s => {
            if not p.options.minify_whitespace and (p.options.indent > 0) {
                p.add_source_mapping(stmt.loc)
                p.print_indent()
            }
            p.print_space_before_identifier()
            let name_5 = p.renamer.name_for_symbol(s.name.ref)
            p.add_source_mapping_for_name(s.name.loc, name_5, s.name.ref)
            p.print_identifier(name_5)
            p.print(":")
            p.print_body(s.stmt)
        }
        &js_ast::STry as s => {
            p.add_source_mapping(stmt.loc)
            p.print_indent()
            p.print_space_before_identifier()
            p.print("try")
            p.print_space()
            p.print_block(s.block_loc, s.block)
            if s.catch != nil {
                p.print_space()
                p.print("catch")
                if s.catch.binding_or_nil.data != nil {
                    p.print_space()
                    p.print("(")
                    p.print_binding(s.catch.binding_or_nil)
                    p.print(")")
                }
                p.print_space()
                p.print_block(s.catch.loc, s.catch.block)
            }
            if s.finally != nil {
                p.print_space()
                p.print("finally")
                p.print_space()
                p.print_block(s.finally.loc, s.finally.block)
            }
            p.print_newline()
        }
        &js_ast::SFor as s => {
            let mutable init = s.init_or_nil
            let mutable update = s.update_or_nil
            if p.options.minify_syntax {
                {
                    let (expr, ok_3) = try_as<&js_ast::SExpr>(init.data)
                    if ok_3 {
                        {
                            let mutable value = p.simplify_unused_expr(expr.value)
                            if value.data == nil {
                                init.data = nil
                            } else if value.data != expr.value.data {
                                init.data = &js_ast::SExpr { value: value }
                            }
                        }
                    }
                }
                if update.data != nil {
                    update = p.simplify_unused_expr(update)
                }
            }
            p.add_source_mapping(stmt.loc)
            p.print_indent()
            p.print_space_before_identifier()
            p.print("for")
            p.print_space()
            p.print("(")
            let is_multi_line = ((init.data != nil) and p.will_print_expr_comments_at_loc(init.loc)) or ((s.test_or_nil.data != nil) and p.will_print_expr_comments_at_loc(s.test_or_nil.loc)) or ((update.data != nil) and p.will_print_expr_comments_at_loc(update.loc))
            if is_multi_line {
                p.print_newline()
                p.options.indent += 1
                p.print_indent()
            }
            if init.data != nil {
                p.print_for_loop_init(init, FORBID_IN)
            }
            p.print(";")
            if is_multi_line {
                p.print_newline()
                p.print_indent()
            } else {
                p.print_space()
            }
            if s.test_or_nil.data != nil {
                p.print_expr(s.test_or_nil, js_ast::L_LOWEST, 0)
            }
            p.print(";")
            if not is_multi_line {
                p.print_space()
            } else if update.data != nil {
                p.print_newline()
                p.print_indent()
            }
            if update.data != nil {
                p.print_expr(update, js_ast::L_LOWEST, EXPR_RESULT_IS_UNUSED)
            }
            if is_multi_line {
                p.print_newline()
                p.options.indent -= 1
                p.print_indent()
            }
            p.print(")")
            p.print_body(s.body)
        }
        &js_ast::SSwitch as s => {
            p.add_source_mapping(stmt.loc)
            p.print_indent()
            p.print_space_before_identifier()
            p.print("switch")
            p.print_space()
            p.print("(")
            if p.will_print_expr_comments_at_loc(s.test.loc) {
                p.print_newline()
                p.options.indent += 1
                p.print_indent()
                p.print_expr(s.test, js_ast::L_LOWEST, 0)
                p.print_newline()
                p.options.indent -= 1
                p.print_indent()
            } else {
                p.print_expr(s.test, js_ast::L_LOWEST, 0)
            }
            p.print(")")
            p.print_space()
            p.add_source_mapping(s.body_loc)
            p.print("{")
            p.print_newline()
            p.options.indent += 1
            for c in s.cases {
                p.print_semicolon_if_needed()
                p.print_indent()
                p.add_source_mapping(c.loc)
                if c.value_or_nil.data != nil {
                    p.print("case")
                    p.print_space()
                    p.print_expr(c.value_or_nil, js_ast::L_LOGICAL_AND, 0)
                } else {
                    p.print("default")
                }
                p.print(":")
                if c.body.length() == 1 {
                    {
                        let (block_1, ok_4) = try_as<&js_ast::SBlock>(c.body[0].data)
                        if ok_4 {
                            p.print_space()
                            p.print_block(c.body[0].loc, *block_1)
                            p.print_newline()
                            continue
                        }
                    }
                }
                p.print_newline()
                p.options.indent += 1
                for stmt_1 in c.body {
                    p.print_semicolon_if_needed()
                    p.print_stmt(stmt_1, CAN_OMIT_STATEMENT)
                }
                p.options.indent -= 1
            }
            p.options.indent -= 1
            p.print_indent()
            p.add_source_mapping(s.close_brace_loc)
            p.print("}")
            p.print_newline()
            p.needs_semicolon = false
        }
        &js_ast::SImport as s => {
            let mutable item_count = 0
            p.add_source_mapping(stmt.loc)
            p.print_indent()
            p.print_space_before_identifier()
            p.print("import")
            p.print_space()
            if s.default_name != nil {
                p.print_space_before_identifier()
                let name_6 = p.renamer.name_for_symbol(s.default_name.ref)
                p.add_source_mapping_for_name(s.default_name.loc, name_6, s.default_name.ref)
                p.print_identifier(name_6)
                item_count += 1
            }
            if s.items != nil {
                if item_count > 0 {
                    p.print(",")
                    p.print_space()
                }
                p.print("{")
                if not s.is_single_line {
                    p.options.indent += 1
                }
                for (i_2, item_2) in *s.items {
                    if i_2 != 0 {
                        p.print(",")
                    }
                    if s.is_single_line {
                        p.print_space()
                    } else {
                        p.print_newline()
                        p.print_indent()
                    }
                    p.add_source_mapping(item_2.alias_loc)
                    p.print_clause_alias(item_2.alias)
                    let name_7 = p.renamer.name_for_symbol(item_2.name.ref)
                    if name_7 != item_2.alias {
                        p.print_space()
                        p.print_space_before_identifier()
                        p.print("as ")
                        p.add_source_mapping_for_name(item_2.name.loc, name_7, item_2.name.ref)
                        p.print_identifier(name_7)
                    }
                }
                if not s.is_single_line {
                    p.options.indent -= 1
                    p.print_newline()
                    p.print_indent()
                } else if (*s.items).length() > 0 {
                    p.print_space()
                }
                p.print("}")
                item_count += 1
            }
            if s.star_name_loc != nil {
                if item_count > 0 {
                    p.print(",")
                    p.print_space()
                }
                p.print("*")
                p.print_space()
                p.print("as ")
                let name_8 = p.renamer.name_for_symbol(s.namespace_ref)
                p.add_source_mapping_for_name(*s.star_name_loc, name_8, s.namespace_ref)
                p.print_identifier(name_8)
                item_count += 1
            }
            if item_count > 0 {
                p.print_space()
                p.print_space_before_identifier()
                p.print("from")
                p.print_space()
            }
            p.print_path(s.import_record_index, ast::IMPORT_STMT)
            p.print_semicolon_after_statement()
        }
        &js_ast::SBlock as s => {
            p.add_source_mapping(stmt.loc)
            p.print_indent()
            p.print_block(stmt.loc, *s)
            p.print_newline()
        }
        &js_ast::SDebugger => {
            p.add_source_mapping(stmt.loc)
            p.print_indent()
            p.print_space_before_identifier()
            p.print("debugger")
            p.print_semicolon_after_statement()
        }
        &js_ast::SDirective as s => {
            p.add_source_mapping(stmt.loc)
            p.print_indent()
            p.print_space_before_identifier()
            p.print_quoted_utf16(s.value, false)
            p.print_semicolon_after_statement()
        }
        &js_ast::SBreak as s => {
            p.add_source_mapping(stmt.loc)
            p.print_indent()
            p.print_space_before_identifier()
            p.print("break")
            if s.label != nil {
                p.print(" ")
                let name_9 = p.renamer.name_for_symbol(s.label.ref)
                p.add_source_mapping_for_name(s.label.loc, name_9, s.label.ref)
                p.print_identifier(name_9)
            }
            p.print_semicolon_after_statement()
        }
        &js_ast::SContinue as s => {
            p.add_source_mapping(stmt.loc)
            p.print_indent()
            p.print_space_before_identifier()
            p.print("continue")
            if s.label != nil {
                p.print(" ")
                let name_10 = p.renamer.name_for_symbol(s.label.ref)
                p.add_source_mapping_for_name(s.label.loc, name_10, s.label.ref)
                p.print_identifier(name_10)
            }
            p.print_semicolon_after_statement()
        }
        &js_ast::SReturn as s => {
            p.add_source_mapping(stmt.loc)
            p.print_indent()
            p.print_space_before_identifier()
            p.print("return")
            if s.value_or_nil.data != nil {
                p.print_space()
                p.print_expr_without_leading_newline(s.value_or_nil, js_ast::L_LOWEST, 0)
            }
            p.print_semicolon_after_statement()
        }
        &js_ast::SThrow as s => {
            p.add_source_mapping(stmt.loc)
            p.print_indent()
            p.print_space_before_identifier()
            p.print("throw")
            p.print_space()
            p.print_expr_without_leading_newline(s.value, js_ast::L_LOWEST, 0)
            p.print_semicolon_after_statement()
        }
        &js_ast::SExpr as s => {
            let mutable value_1 = s.value
            if p.options.minify_syntax {
                value_1 = p.simplify_unused_expr(value_1)
                if value_1.data == nil {
                    if (flags & CAN_OMIT_STATEMENT) == 0 {
                        p.add_source_mapping(stmt.loc)
                        p.print_indent()
                        p.print(";")
                        p.print_newline()
                    } else {
                    }
                    break
                }
            }
            if not p.options.minify_whitespace and (p.options.indent > 0) {
                p.add_source_mapping(stmt.loc)
                p.print_indent()
            }
            p.stmt_start = p.js.length()
            p.print_expr(value_1, js_ast::L_LOWEST, EXPR_RESULT_IS_UNUSED)
            p.print_semicolon_after_statement()
        }
        _ => {
            panic(fmt::sprintf("Unexpected statement of type %T", stmt.data))
        }
    }
}

export struct Options {
    export require_or_import_meta_for_source: (uint32) -> RequireOrImportMeta `json:"RequireOrImportMetaForSource" xml:"RequireOrImportMetaForSource,xdefault"`,
    export ts_enums: {js_ast::Ref: {string: js_ast::TSEnumValue}} `json:"TSEnums" xml:"TSEnums,xdefault"`,
    export const_values: {js_ast::Ref: js_ast::ConstValue} `json:"ConstValues" xml:"ConstValues,xdefault"`,
    export mangled_props: {js_ast::Ref: string} `json:"MangledProps" xml:"MangledProps,xdefault"`,
    export input_source_map: &sourcemap::SourceMap `json:"InputSourceMap" xml:"InputSourceMap,xdefault"`,
    export line_offset_tables: [sourcemap::LineOffsetTable] `json:"LineOffsetTables" xml:"LineOffsetTables,xdefault"`,
    export to_common_js_ref: js_ast::Ref `json:"ToCommonJSRef" xml:"ToCommonJSRef,xdefault"`,
    export to_esm_ref: js_ast::Ref `json:"ToESMRef" xml:"ToESMRef,xdefault"`,
    export runtime_require_ref: js_ast::Ref `json:"RuntimeRequireRef" xml:"RuntimeRequireRef,xdefault"`,
    export unsupported_features: compat::JSFeature `json:"UnsupportedFeatures" xml:"UnsupportedFeatures,xdefault"`,
    export indent: integer `json:"Indent" xml:"Indent,xdefault"`,
    export output_format: config::Format `json:"OutputFormat" xml:"OutputFormat,xdefault"`,
    export minify_whitespace: boolean `json:"MinifyWhitespace" xml:"MinifyWhitespace,xdefault"`,
    export minify_identifiers: boolean `json:"MinifyIdentifiers" xml:"MinifyIdentifiers,xdefault"`,
    export minify_syntax: boolean `json:"MinifySyntax" xml:"MinifySyntax,xdefault"`,
    export ascii_only: boolean `json:"ASCIIOnly" xml:"ASCIIOnly,xdefault"`,
    export legal_comments: config::LegalComments `json:"LegalComments" xml:"LegalComments,xdefault"`,
    export source_map: config::SourceMap `json:"SourceMap" xml:"SourceMap,xdefault"`,
    export add_source_mappings: boolean `json:"AddSourceMappings" xml:"AddSourceMappings,xdefault"`,
    export needs_metafile: boolean `json:"NeedsMetafile" xml:"NeedsMetafile,xdefault"`,
}

export struct RequireOrImportMeta {
    export wrapper_ref: js_ast::Ref `json:"WrapperRef" xml:"WrapperRef,xdefault"`,
    export exports_ref: js_ast::Ref `json:"ExportsRef" xml:"ExportsRef,xdefault"`,
    export is_wrapper_async: boolean `json:"IsWrapperAsync" xml:"IsWrapperAsync,xdefault"`,
}

export struct PrintResult {
    export js: [byte] `json:"JS" xml:"JS,xdefault"`,
    export extracted_legal_comments: [string] `json:"ExtractedLegalComments" xml:"ExtractedLegalComments,xdefault"`,
    export json_metadata_imports: [string] `json:"JSONMetadataImports" xml:"JSONMetadataImports,xdefault"`,
    export source_map_chunk: sourcemap::Chunk `json:"SourceMapChunk" xml:"SourceMapChunk,xdefault"`,
}

export function print(tree: js_ast::AST, symbols: js_ast::SymbolMap, r: renamer::Renamer, options: Options) -> PrintResult {
    let mutable p = &Printer { symbols: symbols, renamer: r, import_records: tree.import_records, options: options, module_type: tree.module_type_data.type, expr_comments: tree.expr_comments, stmt_start: -1, export_default_start: -1, arrow_expr_start: -1, for_of_init_start: -1, prev_op_end: -1, need_space_before_dot: -1, prev_reg_exp_end: -1, no_leading_newline_here: -1, builder: sourcemap::make_chunk_builder(options.input_source_map, options.line_offset_tables, options.ascii_only) }
    if p.expr_comments != nil {
        p.printed_expr_comments = ({logger::Loc: boolean})::new()
    }
    p.is_unbound = function(mutable ref: js_ast::Ref) -> boolean {
        ref = js_ast::follow_symbols(symbols, ref)
        return symbols.get(ref).kind == js_ast::SYMBOL_UNBOUND
    }
    for directive in tree.directives {
        p.print_indent()
        p.print_quoted_utf8(directive, options.ascii_only)
        p.print(";")
        p.print_newline()
    }
    for part in tree.parts {
        for stmt in part.stmts {
            p.print_stmt(stmt, CAN_OMIT_STATEMENT)
            p.print_semicolon_if_needed()
        }
    }
    let mutable result = PrintResult { js: p.js, json_metadata_imports: p.json_metadata_imports, extracted_legal_comments: p.extracted_legal_comments }
    if options.source_map != config::SOURCE_MAP_NONE {
        result.source_map_chunk = p.builder.generate_chunk(p.js)
    }
    return result
}
