module js_parser

import fmt
import math
import regexp
import sort
import strings
import unicode.utf8
import "github.com/evanw/esbuild/internal/ast"
import "github.com/evanw/esbuild/internal/compat"
import "github.com/evanw/esbuild/internal/config"
import "github.com/evanw/esbuild/internal/helpers"
import "github.com/evanw/esbuild/internal/js_ast"
import "github.com/evanw/esbuild/internal/js_lexer"
import "github.com/evanw/esbuild/internal/logger"
import "github.com/evanw/esbuild/internal/renamer"
import "github.com/evanw/esbuild/internal/runtime"

// This parser does two passes:
//
// 1. Parse the source into an AST, create the scope tree, and declare symbols.
//
//  2. Visit each node in the AST, bind identifiers to declared symbols, do
//     constant folding, substitute compile-time variable definitions, and
//     lower certain syntactic constructs as appropriate given the language
//     target.
//
// So many things have been put in so few passes because we want to minimize
// the number of full-tree passes to improve performance. However, we need
// to have at least two separate passes to handle variable hoisting. See the
// comment about scopesInOrder below for more information.
struct Parser {
    options: Options,
    log: logger::Log,
    source: logger::Source,
    tracker: logger::LineColumnTracker,
    fn_or_arrow_data_parse: FnOrArrowDataParse,
    fn_only_data_visit: FnOnlyDataVisit,
    allocated_names: [string],
    current_scope: &js_ast::Scope,
    scopes_for_current_part: [&js_ast::Scope],
    symbols: [js_ast::Symbol],
    is_unbound: (js_ast::Ref) -> boolean,
    ts_use_counts: [uint32],
    injected_define_symbols: [js_ast::Ref],
    injected_symbol_sources: {js_ast::Ref: InjectedSymbolSource},
    injected_dot_names: {string: [InjectedDotName]},
    expr_comments: {logger::Loc: [string]},
    mangled_props: {string: js_ast::Ref},
    reserved_props: {string: boolean},
    symbol_uses: {js_ast::Ref: js_ast::SymbolUse},
    import_symbol_property_uses: {js_ast::Ref: {string: js_ast::SymbolUse}},
    symbol_call_uses: {js_ast::Ref: js_ast::SymbolCallUse},
    declared_symbols: [js_ast::DeclaredSymbol],
    runtime_imports: {string: js_ast::LocRef},
    duplicate_case_checker: DuplicateCaseChecker,
    unrepresentable_identifiers: {string: boolean},
    legacy_octal_literals: {js_ast::E: logger::Range},
    scopes_in_order_for_enum: {logger::Loc: [ScopeOrder]},
    binary_expr_stack: [BinaryExprVisitor],
    hoisted_ref_for_sloppy_mode_block_fn: {js_ast::Ref: js_ast::Ref},
    private_getters: {js_ast::Ref: js_ast::Ref},
    private_setters: {js_ast::Ref: js_ast::Ref},
    ref_to_ts_namespace_member_data: {js_ast::Ref: js_ast::TSNamespaceMemberData},
    ts_namespace_target: js_ast::E,
    ts_namespace_member_data: js_ast::TSNamespaceMemberData,
    emitted_namespace_vars: {js_ast::Ref: boolean},
    is_exported_inside_namespace: {js_ast::Ref: js_ast::Ref},
    local_type_names: {string: boolean},
    ts_enums: {js_ast::Ref: {string: js_ast::TSEnumValue}},
    const_values: {js_ast::Ref: js_ast::ConstValue},
    prop_method_value: js_ast::E,
    prop_method_decorator_scope: &js_ast::Scope,
    enclosing_namespace_arg_ref: &js_ast::Ref,
    import_records: [ast::ImportRecord],
    import_records_for_current_part: [uint32],
    export_star_import_records: [uint32],
    import_items_for_namespace: {js_ast::Ref: NamespaceImportItems},
    is_import_item: {js_ast::Ref: boolean},
    named_imports: {js_ast::Ref: js_ast::NamedImport},
    named_exports: {string: js_ast::NamedExport},
    top_level_symbol_to_parts: {js_ast::Ref: [uint32]},
    import_namespace_cc_map: {ImportNamespaceCall: boolean},
    scopes_in_order: [ScopeOrder],
    stmt_expr_value: js_ast::E,
    call_target: js_ast::E,
    dot_or_index_target: js_ast::E,
    template_tag: js_ast::E,
    delete_target: js_ast::E,
    loop_body: js_ast::S,
    module_scope: &js_ast::Scope,
    manifest_for_yarn_pn_p: js_ast::Expr,
    string_locals_for_yarn_pn_p: {js_ast::Ref: StringLocalForYarnPnP},
    await_target: js_ast::E,
    then_catch_chain: ThenCatchChain,
    relocated_top_level_vars: [js_ast::LocRef],
    class_private_brand_checks_to_lower: {string: boolean},
    temp_lets_to_declare: [js_ast::Ref],
    temp_refs_to_declare: [TempRef],
    top_level_temp_refs_to_declare: [TempRef],
    lexer: js_lexer::Lexer,
    temp_ref_count: integer,
    top_level_temp_ref_count: integer,
    jsx_source_loc: integer,
    jsx_source_line: integer,
    jsx_source_column: integer,
    exports_ref: js_ast::Ref,
    require_ref: js_ast::Ref,
    module_ref: js_ast::Ref,
    import_meta_ref: js_ast::Ref,
    promise_ref: js_ast::Ref,
    reg_exp_ref: js_ast::Ref,
    super_ctor_ref: js_ast::Ref,
    jsx_runtime_imports: {string: js_ast::LocRef},
    jsx_legacy_imports: {string: js_ast::LocRef},
    weak_map_ref: js_ast::Ref,
    weak_set_ref: js_ast::Ref,
    esm_import_statement_keyword: logger::Range,
    esm_import_meta: logger::Range,
    esm_export_keyword: logger::Range,
    enclosing_class_keyword: logger::Range,
    top_level_await_keyword: logger::Range,
    live_top_level_await_keyword: logger::Range,
    latest_arrow_arg_loc: logger::Loc,
    forbid_suffix_after_as_loc: logger::Loc,
    first_jsx_element_loc: logger::Loc,
    fn_or_arrow_data_visit: FnOrArrowDataVisit,
    after_arrow_body_loc: logger::Loc,
    suppress_warnings_about_weird_code: boolean,
    is_file_considered_to_have_esm_exports: boolean,
    is_file_considered_esm: boolean,
    has_non_local_export_declare_inside_namespace: boolean,
    should_fold_type_script_constant_expressions: boolean,
    allow_in: boolean,
    allow_private_identifiers: boolean,
    has_top_level_return: boolean,
    latest_return_had_semicolon: boolean,
    message_about_this_is_undefined: boolean,
    is_control_flow_dead: boolean,
}

struct NamespaceImportItems {
    entries: {string: js_ast::LocRef},
    import_record_index: uint32,
}

struct StringLocalForYarnPnP {
    value: [uint16],
    loc: logger::Loc,
}

struct InjectedSymbolSource {
    source: logger::Source,
    loc: logger::Loc,
}

struct InjectedDotName {
    parts: [string],
    injected_define_index: uint32,
}

type ImportNamespaceCallKind = uint8

const EXPR_KIND_CALL: ImportNamespaceCallKind = 0
const EXPR_KIND_NEW: ImportNamespaceCallKind = 1
const EXPR_KIND_JSX_TAG: ImportNamespaceCallKind = 2

struct ImportNamespaceCall {
    ref: js_ast::Ref,
    kind: ImportNamespaceCallKind,
}

struct ThenCatchChain {
    next_target: js_ast::E,
    catch_loc: logger::Loc,
    has_multiple_args: boolean,
    has_catch: boolean,
}

// This is used as part of an incremental build cache key. Some of these values
// can potentially change between builds if they are derived from nearby
// "package.json" or "tsconfig.json" files that were changed since the last
// build.
export struct Options {
    injected_files: [config::InjectedFile],
    jsx: config::JSXOptions,
    ts_target: &config::TSTarget,
    ts_always_strict: &config::TSAlwaysStrict,
    mangle_props: &regexp::Regexp,
    reserve_props: &regexp::Regexp,
    defines: &config::ProcessedDefines,
    private OptionsThatSupportStructuralEquality,
}

struct OptionsThatSupportStructuralEquality {
    original_target_env: string,
    module_type_data: js_ast::ModuleTypeData,
    unsupported_js_features: compat::JSFeature,
    unsupported_js_feature_overrides: compat::JSFeature,
    unsupported_js_feature_overrides_mask: compat::JSFeature,
    ts: config::TSOptions,
    mode: config::Mode,
    platform: config::Platform,
    output_format: config::Format,
    target_from_api: config::TargetFromAPI,
    ascii_only: boolean,
    keep_names: boolean,
    minify_syntax: boolean,
    minify_identifiers: boolean,
    minify_whitespace: boolean,
    omit_runtime_for_tests: boolean,
    omit_jsx_runtime_for_tests: boolean,
    ignore_dce_annotations: boolean,
    tree_shaking: boolean,
    drop_debugger: boolean,
    mangle_quoted: boolean,
    unused_import_flags_ts: config::UnusedImportFlagsTS,
    use_define_for_class_fields: config::MaybeBool,
    decode_hydrate_runtime_state_yarn_pn_p: boolean,
}

export function options_for_yarn_pn_p() -> Options {
    return Options { OptionsThatSupportStructuralEquality: OptionsThatSupportStructuralEquality { decode_hydrate_runtime_state_yarn_pn_p: true } }
}

export function options_from_config(options: &config::Options) -> Options {
    return Options { injected_files: options.injected_files, jsx: options.jsx, defines: options.defines, ts_target: options.ts_target, ts_always_strict: options.ts_always_strict, mangle_props: options.mangle_props, reserve_props: options.reserve_props, OptionsThatSupportStructuralEquality: OptionsThatSupportStructuralEquality { unsupported_js_features: options.unsupported_js_features, unsupported_js_feature_overrides: options.unsupported_js_feature_overrides, unsupported_js_feature_overrides_mask: options.unsupported_js_feature_overrides_mask, original_target_env: options.original_target_env, ts: options.ts, mode: options.mode, platform: options.platform, output_format: options.output_format, module_type_data: options.module_type_data, target_from_api: options.target_from_api, ascii_only: options.ascii_only, keep_names: options.keep_names, minify_syntax: options.minify_syntax, minify_identifiers: options.minify_identifiers, minify_whitespace: options.minify_whitespace, omit_runtime_for_tests: options.omit_runtime_for_tests, omit_jsx_runtime_for_tests: options.omit_jsx_runtime_for_tests, ignore_dce_annotations: options.ignore_dce_annotations, tree_shaking: options.tree_shaking, drop_debugger: options.drop_debugger, mangle_quoted: options.mangle_quoted, unused_import_flags_ts: options.unused_import_flags_ts, use_define_for_class_fields: options.use_define_for_class_fields } }
}

export function (a: &Options).equal(b: &Options) -> boolean {
    if a.OptionsThatSupportStructuralEquality != b.OptionsThatSupportStructuralEquality {
        return false
    }
    if ((a.ts_target == nil) and (b.ts_target != nil)) or ((a.ts_target != nil) and (b.ts_target == nil)) or ((a.ts_target != nil) and (b.ts_target != nil) and (*a.ts_target != *b.ts_target)) {
        return false
    }
    if ((a.ts_always_strict == nil) and (b.ts_always_strict != nil)) or ((a.ts_always_strict != nil) and (b.ts_always_strict == nil)) or ((a.ts_always_strict != nil) and (b.ts_always_strict != nil) and (*a.ts_always_strict != *b.ts_always_strict)) {
        return false
    }
    if not is_same_regexp(a.mangle_props, b.mangle_props) or not is_same_regexp(a.reserve_props, b.reserve_props) {
        return false
    }
    if a.injected_files.length() != b.injected_files.length() {
        return false
    }
    for (i, x) in a.injected_files {
        let y = b.injected_files[i]
        if (x.source != y.source) or (x.define_name != y.define_name) or (x.exports.length() != y.exports.length()) {
            return false
        }
        for j in 0..<x.exports.length() {
            if x.exports[j] != y.exports[j] {
                return false
            }
        }
    }
    if (a.jsx.parse != b.jsx.parse) or not jsx_exprs_equal(a.jsx.factory, b.jsx.factory) or not jsx_exprs_equal(a.jsx.fragment, b.jsx.fragment) {
        return false
    }
    if ((a.defines != nil) or (b.defines != nil)) and ((a.defines == nil) or (b.defines == nil) or (a.defines.identifier_defines.length() != b.defines.identifier_defines.length()) or (a.defines.dot_defines.length() != b.defines.dot_defines.length())) {
        panic("Internal error")
    }
    return true
}

function is_same_regexp(a: &regexp::Regexp, b: &regexp::Regexp) -> boolean {
    if a == nil {
        return b == nil
    } else {
        return (b != nil) and (a.string() == b.string())
    }
}

function jsx_exprs_equal(a: config::DefineExpr, b: config::DefineExpr) -> boolean {
    if not helpers::string_arrays_equal(a.parts, b.parts) {
        return false
    }
    if a.constant != nil {
        if (b.constant == nil) or not js_ast::values_look_the_same(a.constant, b.constant) {
            return false
        }
    } else if b.constant != nil {
        return false
    }
    return true
}

struct TempRef {
    value_or_nil: js_ast::Expr,
    ref: js_ast::Ref,
}

const LOC_MODULE_SCOPE = -1

struct ScopeOrder {
    scope: &js_ast::Scope,
    loc: logger::Loc,
}

type AwaitOrYield = uint8

// The keyword is used as an identifier, not a special expression
const ALLOW_IDENT: AwaitOrYield = 0
// Declaring the identifier is forbidden, and the keyword is used as a special expression
const ALLOW_EXPR: AwaitOrYield = 1
// Declaring the identifier is forbidden, and using the identifier is also forbidden
const FORBID_ALL: AwaitOrYield = 2

// This is function-specific information used during parsing. It is saved and
// restored on the call stack around code that parses nested functions and
// arrow expressions.
struct FnOrArrowDataParse {
    arrow_arg_errors: &DeferredArrowArgErrors,
    decorator_scope: &js_ast::Scope,
    async_range: logger::Range,
    needs_async_loc: logger::Loc,
    await: AwaitOrYield,
    yield: AwaitOrYield,
    allow_super_call: boolean,
    allow_super_property: boolean,
    is_top_level: boolean,
    is_constructor: boolean,
    is_type_script_declare: boolean,
    is_this_disallowed: boolean,
    is_return_disallowed: boolean,
    allow_missing_body_for_type_script: boolean,
}

// This is function-specific information used during visiting. It is saved and
// restored on the call stack around code that parses nested functions and
// arrow expressions.
struct FnOrArrowDataVisit {
    try_body_count: int32,
    try_catch_loc: logger::Loc,
    is_arrow: boolean,
    is_async: boolean,
    is_generator: boolean,
    is_inside_loop: boolean,
    is_inside_switch: boolean,
    is_outside_fn_or_arrow: boolean,
    should_lower_super_property_access: boolean,
}

// This is function-specific information used during visiting. It is saved and
// restored on the call stack around code that parses nested functions (but not
// nested arrow functions).
struct FnOnlyDataVisit {
    arguments_ref: &js_ast::Ref,
    this_capture_ref: &js_ast::Ref,
    arguments_capture_ref: &js_ast::Ref,
    should_replace_this_with_class_name_ref: boolean,
    is_in_static_class_context: boolean,
    class_name_ref: &js_ast::Ref,
    is_inside_async_arrow_fn: boolean,
    is_new_target_allowed: boolean,
    is_this_nested: boolean,
    silence_message_about_this_being_undefined: boolean,
}

const BLOOM_FILTER_SIZE = 251

struct DuplicateCaseValue {
    value: js_ast::Expr,
    hash: uint32,
}

struct DuplicateCaseChecker {
    cases: [DuplicateCaseValue],
    bloom_filter: [byte; (BLOOM_FILTER_SIZE + 7) / 8],
}

function (mutable dc: &DuplicateCaseChecker).reset() {
    dc.cases = dc.cases[..<0]
    let mutable bytes = dc.bloom_filter
    for i in 0..<bytes.length() {
        bytes[i] = 0
    }
}

function (mutable dc: &DuplicateCaseChecker).check(p: &Parser, expr: js_ast::Expr) {
    {
        let (hash, ok) = duplicate_case_hash(expr)
        if ok {
            let bucket = hash % BLOOM_FILTER_SIZE
            let entry = &dc.bloom_filter[bucket / 8]
            let mask = (1 as byte) << (bucket % 8)
            if (*entry & mask) != 0 {
                for c in dc.cases {
                    if c.hash == hash {
                        {
                            let (equals, could_be_incorrect) = duplicate_case_equals(c.value, expr)
                            if equals {
                                let r = p.source.range_of_operator_before(expr.loc, "case")
                                let earlier_range = p.source.range_of_operator_before(c.value.loc, "case")
                                let mutable text = "This case clause will never be evaluated because it duplicates an earlier case clause"
                                if could_be_incorrect {
                                    text = "This case clause may never be evaluated because it likely duplicates an earlier case clause"
                                }
                                let mutable kind = logger::WARNING
                                if p.suppress_warnings_about_weird_code {
                                    kind = logger::DEBUG
                                }
                                p.log.add_id_with_notes(logger::MSG_ID_JS_DUPLICATE_CASE, kind, &p.tracker, r, text, ([logger::MsgData]) { p.tracker.msg_data(earlier_range, "The earlier case clause is here:") })
                            }
                        }
                        return
                    }
                }
            }
            *entry |= mask
            dc.cases = dc.cases.appending(DuplicateCaseValue { hash: hash, value: expr })
        }
    }
}

function duplicate_case_hash(expr: js_ast::Expr) -> (uint32, boolean) {
    when expr.data is {
        &js_ast::EInlinedEnum as e => {
            return duplicate_case_hash(e.value)
        }
        &js_ast::ENull => {
            return (0, true)
        }
        &js_ast::EUndefined => {
            return (1, true)
        }
        &js_ast::EBoolean as e => {
            if e.value {
                return (helpers::hash_combine(2, 1), true)
            }
            return (helpers::hash_combine(2, 0), true)
        }
        &js_ast::ENumber as e => {
            let bits = math::float64bits(e.value)
            return (helpers::hash_combine(helpers::hash_combine(3, (bits as uint32)), ((bits >> 32) as uint32)), true)
        }
        &js_ast::EString as e => {
            let mutable hash = (4 as uint32)
            for c in e.value {
                hash = helpers::hash_combine(hash, (c as uint32))
            }
            return (hash, true)
        }
        &js_ast::EBigInt as e => {
            let mutable hash_1 = (5 as uint32)
            for c_1 in e.value {
                hash_1 = helpers::hash_combine(hash_1, (c_1 as uint32))
            }
            return (hash_1, true)
        }
        &js_ast::EIdentifier as e => {
            return (helpers::hash_combine(6, e.ref.inner_index), true)
        }
        &js_ast::EDot as e => {
            {
                let (target, ok) = duplicate_case_hash(e.target)
                if ok {
                    return (helpers::hash_combine_string(helpers::hash_combine(7, target), e.name), true)
                }
            }
        }
        &js_ast::EIndex as e => {
            {
                let (target_1, ok_1) = duplicate_case_hash(e.target)
                if ok_1 {
                    {
                        let (index, ok_2) = duplicate_case_hash(e.index)
                        if ok_2 {
                            return (helpers::hash_combine(helpers::hash_combine(8, target_1), index), true)
                        }
                    }
                }
            }
        }
    }
    return (0, false)
}

function duplicate_case_equals(left: js_ast::Expr, right: js_ast::Expr) -> (boolean, boolean) {
    {
        let (b, ok) = try_as<&js_ast::EInlinedEnum>(right.data)
        if ok {
            return duplicate_case_equals(left, b.value)
        }
    }
    when left.data is {
        &js_ast::EInlinedEnum as a => {
            return duplicate_case_equals(a.value, right)
        }
        &js_ast::ENull => {
            let (_, ok_1) = try_as<&js_ast::ENull>(right.data)
            return (ok_1, false)
        }
        &js_ast::EUndefined => {
            let (_, ok_2) = try_as<&js_ast::EUndefined>(right.data)
            return (ok_2, false)
        }
        &js_ast::EBoolean as a => {
            let (b_1, ok_3) = try_as<&js_ast::EBoolean>(right.data)
            return (ok_3 and (a.value == b_1.value), false)
        }
        &js_ast::ENumber as a => {
            let (b_2, ok_4) = try_as<&js_ast::ENumber>(right.data)
            return (ok_4 and (a.value == b_2.value), false)
        }
        &js_ast::EString as a => {
            let (b_3, ok_5) = try_as<&js_ast::EString>(right.data)
            return (ok_5 and helpers::utf16_equals_utf16(a.value, b_3.value), false)
        }
        &js_ast::EBigInt as a => {
            let (b_4, ok_6) = try_as<&js_ast::EBigInt>(right.data)
            return (ok_6 and (a.value == b_4.value), false)
        }
        &js_ast::EIdentifier as a => {
            let (b_5, ok_7) = try_as<&js_ast::EIdentifier>(right.data)
            return (ok_7 and (a.ref == b_5.ref), false)
        }
        &js_ast::EDot as a => {
            {
                let (b_6, ok_8) = try_as<&js_ast::EDot>(right.data)
                if ok_8 and (a.optional_chain == b_6.optional_chain) and (a.name == b_6.name) {
                    let (equals_1, _) = duplicate_case_equals(a.target, b_6.target)
                    return (equals_1, true)
                }
            }
        }
        &js_ast::EIndex as a => {
            {
                let (b_7, ok_9) = try_as<&js_ast::EIndex>(right.data)
                if ok_9 and (a.optional_chain == b_7.optional_chain) {
                    {
                        let (equals_2, _) = duplicate_case_equals(a.index, b_7.index)
                        if equals_2 {
                            let (equals_3, _) = duplicate_case_equals(a.target, b_7.target)
                            return (equals_3, true)
                        }
                    }
                }
            }
        }
    }
    return (false, false)
}

function is_jump_statement(data: js_ast::S) -> boolean {
    when data is {
        &js_ast::SBreak | &js_ast::SContinue | &js_ast::SReturn | &js_ast::SThrow => {
            return true
        }
    }
    return false
}

function jump_stmts_look_the_same(left: js_ast::S, right: js_ast::S) -> boolean {
    when left is {
        &js_ast::SBreak as a => {
            let (b, ok) = try_as<&js_ast::SBreak>(right)
            return ok and ((a.label == nil) == (b.label == nil)) and ((a.label == nil) or (a.label.ref == b.label.ref))
        }
        &js_ast::SContinue as a => {
            let (b_1, ok_1) = try_as<&js_ast::SContinue>(right)
            return ok_1 and ((a.label == nil) == (b_1.label == nil)) and ((a.label == nil) or (a.label.ref == b_1.label.ref))
        }
        &js_ast::SReturn as a => {
            let (b_2, ok_2) = try_as<&js_ast::SReturn>(right)
            return ok_2 and ((a.value_or_nil.data == nil) == (b_2.value_or_nil.data == nil)) and ((a.value_or_nil.data == nil) or js_ast::values_look_the_same(a.value_or_nil.data, b_2.value_or_nil.data))
        }
        &js_ast::SThrow as a => {
            let (b_3, ok_3) = try_as<&js_ast::SThrow>(right)
            return ok_3 and js_ast::values_look_the_same(a.value.data, b_3.value.data)
        }
    }
    return false
}

function (p: &Parser).select_local_kind(kind: js_ast::LocalKind) -> js_ast::LocalKind {
    if (p.options.mode == config::MODE_BUNDLE) and (p.current_scope.parent == nil) {
        return js_ast::LOCAL_VAR
    }
    if (p.options.mode == config::MODE_BUNDLE) and (kind == js_ast::LOCAL_CONST) and p.options.minify_syntax {
        return js_ast::LOCAL_LET
    }
    return kind
}

function (mutable p: &Parser).push_scope_for_parse_pass(kind: js_ast::ScopeKind, loc: logger::Loc) -> integer {
    let mutable parent = p.current_scope
    let mutable scope = &js_ast::Scope { kind: kind, parent: parent, members: ({string: js_ast::ScopeMember})::new(), label: js_ast::LocRef { ref: js_ast::invalid_ref } }
    if parent != nil {
        parent.children = parent.children.appending(scope)
        scope.strict_mode = parent.strict_mode
        scope.use_strict_loc = parent.use_strict_loc
    }
    p.current_scope = scope
    if p.scopes_in_order.length() > 0 {
        let prev_start = p.scopes_in_order[p.scopes_in_order.length() - 1].loc.start
        if prev_start >= loc.start {
            panic(fmt::sprintf("Scope location %d must be greater than %d", loc.start, prev_start))
        }
    }
    if kind == js_ast::SCOPE_FUNCTION_BODY {
        if scope.parent.kind != js_ast::SCOPE_FUNCTION_ARGS {
            panic("Internal error")
        }
        for (name, member) in scope.parent.members {
            let kind_1 = p.symbols[member.ref.inner_index].kind
            if kind_1 != js_ast::SYMBOL_HOISTED_FUNCTION {
                scope.members[name] = member
            }
        }
    }
    let scope_index = p.scopes_in_order.length()
    p.scopes_in_order = p.scopes_in_order.appending(ScopeOrder { loc: loc, scope: scope })
    return scope_index
}

function (mutable p: &Parser).pop_scope() {
    if p.current_scope.contains_direct_eval {
        for (_, member) in p.current_scope.members {
            if (p.options.mode == config::MODE_BUNDLE) and (p.current_scope.parent == nil) and p.is_file_considered_esm {
                continue
            }
            p.symbols[member.ref.inner_index].flags |= js_ast::MUST_NOT_BE_RENAMED
        }
    }
    p.current_scope = p.current_scope.parent
}

function (mutable p: &Parser).pop_and_discard_scope(scope_index: integer) {
    {
        let mutable i = p.scopes_in_order.length() - 1
        while i >= scope_index {
            let scope = p.scopes_in_order[i].scope
            let mutable parent = scope.parent
            let last = parent.children.length() - 1
            if parent.children[last] != scope {
                panic("Internal error")
            }
            parent.children = parent.children[..<last]
            i -= 1
        }
    }
    p.current_scope = p.current_scope.parent
    p.scopes_in_order = p.scopes_in_order[..<scope_index]
}

function (mutable p: &Parser).pop_and_flatten_scope(scope_index: integer) {
    let to_flatten = p.current_scope
    let mutable parent = to_flatten.parent
    p.current_scope = parent
    p.scopes_in_order[scope_index..].copy_from(p.scopes_in_order[scope_index + 1..])
    p.scopes_in_order = p.scopes_in_order[..<p.scopes_in_order.length() - 1]
    let last = parent.children.length() - 1
    if parent.children[last] != to_flatten {
        panic("Internal error")
    }
    parent.children = parent.children[..<last]
    for scope in to_flatten.children {
        scope.parent = parent
        parent.children = parent.children.appending(scope)
    }
}

// Undo all scopes pushed and popped after this scope index. This assumes that
// the scope stack is at the same level now as it was at the given scope index.
function (mutable p: &Parser).discard_scopes_up_to(scope_index: integer) {
    let mutable children = p.current_scope.children
    for child in p.scopes_in_order[scope_index..] {
        if child.scope.parent == p.current_scope {
            {
                let mutable i = children.length() - 1
                while i >= 0 {
                    if children[i] == child.scope {
                        children = children[..<i].extend(children[i + 1..])
                        break
                    }
                    i -= 1
                }
            }
        }
    }
    p.current_scope.children = children
    p.scopes_in_order = p.scopes_in_order[..<scope_index]
}

function (mutable p: &Parser).new_symbol(kind: js_ast::SymbolKind, name: string) -> js_ast::Ref {
    let ref = js_ast::Ref { source_index: p.source.index, inner_index: (p.symbols.length() as uint32) }
    p.symbols = p.symbols.appending(js_ast::Symbol { kind: kind, original_name: name, link: js_ast::invalid_ref })
    if p.options.ts.parse {
        p.ts_use_counts = p.ts_use_counts.appending(0)
    }
    return ref
}

// This is similar to "js_ast.MergeSymbols" but it works with this parser's
// one-level symbol map instead of the linker's two-level symbol map. It also
// doesn't handle cycles since they shouldn't come up due to the way this
// function is used.
function (p: &Parser).merge_symbols(old: js_ast::Ref, new_1: js_ast::Ref) -> js_ast::Ref {
    if old == new_1 {
        return new_1
    }
    let mutable old_symbol = &p.symbols[old.inner_index]
    if old_symbol.link != js_ast::invalid_ref {
        old_symbol.link = p.merge_symbols(old_symbol.link, new_1)
        return old_symbol.link
    }
    let mutable new_symbol = &p.symbols[new_1.inner_index]
    if new_symbol.link != js_ast::invalid_ref {
        new_symbol.link = p.merge_symbols(old, new_symbol.link)
        return new_symbol.link
    }
    old_symbol.link = new_1
    new_symbol.merge_contents_with(old_symbol)
    return new_1
}

type MergeResult = integer

const MERGE_FORBIDDEN = 0
const MERGE_REPLACE_WITH_NEW = 1
const MERGE_OVERWRITE_WITH_NEW = 2
const MERGE_KEEP_EXISTING = 3
const MERGE_BECOME_PRIVATE_GET_SET_PAIR = 4
const MERGE_BECOME_PRIVATE_STATIC_GET_SET_PAIR = 5

function (p: &Parser).can_merge_symbols(scope: &js_ast::Scope, existing: js_ast::SymbolKind, new_1: js_ast::SymbolKind) -> MergeResult {
    if existing == js_ast::SYMBOL_UNBOUND {
        return MERGE_REPLACE_WITH_NEW
    }
    if p.options.ts.parse and (existing == js_ast::SYMBOL_IMPORT) {
        return MERGE_REPLACE_WITH_NEW
    }
    if (new_1 == js_ast::SYMBOL_TS_ENUM) and (existing == js_ast::SYMBOL_TS_ENUM) {
        return MERGE_KEEP_EXISTING
    }
    if (new_1 == js_ast::SYMBOL_TS_ENUM) and (existing == js_ast::SYMBOL_TS_NAMESPACE) {
        return MERGE_REPLACE_WITH_NEW
    }
    if new_1 == js_ast::SYMBOL_TS_NAMESPACE {
        when existing is {
            js_ast::SYMBOL_TS_NAMESPACE | js_ast::SYMBOL_HOISTED_FUNCTION | js_ast::SYMBOL_GENERATOR_OR_ASYNC_FUNCTION | js_ast::SYMBOL_TS_ENUM | js_ast::SYMBOL_CLASS => {
                return MERGE_KEEP_EXISTING
            }
        }
    }
    if new_1.is_hoisted_or_function() and existing.is_hoisted_or_function() and ((scope.kind == js_ast::SCOPE_ENTRY) or (scope.kind == js_ast::SCOPE_FUNCTION_BODY) or (scope.kind == js_ast::SCOPE_FUNCTION_ARGS) or ((new_1 == existing) and new_1.is_hoisted())) {
        return MERGE_REPLACE_WITH_NEW
    }
    if ((existing == js_ast::SYMBOL_PRIVATE_GET) and (new_1 == js_ast::SYMBOL_PRIVATE_SET)) or ((existing == js_ast::SYMBOL_PRIVATE_SET) and (new_1 == js_ast::SYMBOL_PRIVATE_GET)) {
        return MERGE_BECOME_PRIVATE_GET_SET_PAIR
    }
    if ((existing == js_ast::SYMBOL_PRIVATE_STATIC_GET) and (new_1 == js_ast::SYMBOL_PRIVATE_STATIC_SET)) or ((existing == js_ast::SYMBOL_PRIVATE_STATIC_SET) and (new_1 == js_ast::SYMBOL_PRIVATE_STATIC_GET)) {
        return MERGE_BECOME_PRIVATE_STATIC_GET_SET_PAIR
    }
    if (existing == js_ast::SYMBOL_CATCH_IDENTIFIER) and (new_1 == js_ast::SYMBOL_HOISTED) {
        return MERGE_REPLACE_WITH_NEW
    }
    if (existing == js_ast::SYMBOL_ARGUMENTS) and (new_1 == js_ast::SYMBOL_HOISTED) {
        return MERGE_KEEP_EXISTING
    }
    if (existing == js_ast::SYMBOL_ARGUMENTS) and (new_1 != js_ast::SYMBOL_HOISTED) {
        return MERGE_OVERWRITE_WITH_NEW
    }
    return MERGE_FORBIDDEN
}

function (p: &Parser).add_symbol_already_declared_error(name: string, new_loc: logger::Loc, old_loc: logger::Loc) {
    p.log.add_error_with_notes(&p.tracker, js_lexer::range_of_identifier(p.source, new_loc), fmt::sprintf("The symbol %q has already been declared", name), ([logger::MsgData]) { p.tracker.msg_data(js_lexer::range_of_identifier(p.source, old_loc), fmt::sprintf("The symbol %q was originally declared here:", name)) })
}

function (mutable p: &Parser).declare_symbol(kind: js_ast::SymbolKind, loc: logger::Loc, name: string) -> js_ast::Ref {
    p.check_for_unrepresentable_identifier(loc, name)
    let mutable ref = p.new_symbol(kind, name)
    {
        let (existing, ok) = p.current_scope.members[name]
        if ok {
            let mutable symbol = &p.symbols[existing.ref.inner_index]
            when p.can_merge_symbols(p.current_scope, symbol.kind, kind) is {
                MERGE_FORBIDDEN => {
                    p.add_symbol_already_declared_error(name, loc, existing.loc)
                    return existing.ref
                }
                MERGE_KEEP_EXISTING => {
                    ref = existing.ref
                }
                MERGE_REPLACE_WITH_NEW => {
                    symbol.link = ref
                    p.current_scope.replaced = p.current_scope.replaced.appending(existing)
                    if p.options.minify_syntax and kind.is_function() and symbol.kind.is_function() {
                        symbol.flags |= js_ast::REMOVE_OVERWRITTEN_FUNCTION_DECLARATION
                    }
                }
                MERGE_BECOME_PRIVATE_GET_SET_PAIR => {
                    ref = existing.ref
                    symbol.kind = js_ast::SYMBOL_PRIVATE_GET_SET_PAIR
                }
                MERGE_BECOME_PRIVATE_STATIC_GET_SET_PAIR => {
                    ref = existing.ref
                    symbol.kind = js_ast::SYMBOL_PRIVATE_STATIC_GET_SET_PAIR
                }
                MERGE_OVERWRITE_WITH_NEW => {
                }
            }
        }
    }
    p.current_scope.members[name] = js_ast::ScopeMember { ref: ref, loc: loc }
    return ref
}

// This type is just so we can use Go's native sort function
type ScopeMemberArray = [js_ast::ScopeMember]

export function (a: ScopeMemberArray).len() -> integer {
    return a.length()
}

export function (mutable a: ScopeMemberArray).swap(i: integer, j: integer) {
    (a[i], a[j]) = (a[j], a[i])
}

export function (a: ScopeMemberArray).less(i: integer, j: integer) -> boolean {
    let ai = a[i].ref
    let bj = a[j].ref
    return (ai.inner_index < bj.inner_index) or ((ai.inner_index == bj.inner_index) and (ai.source_index < bj.source_index))
}

function (mutable p: &Parser).hoist_symbols(mutable scope: &js_ast::Scope) {
    if ((scope.strict_mode != js_ast::SLOPPY_MODE) and (scope.kind == js_ast::SCOPE_BLOCK)) or ((scope.parent == nil) and p.is_file_considered_esm) {
        for replaced in scope.replaced {
            let mutable symbol = &p.symbols[replaced.ref.inner_index]
            if symbol.kind.is_function() {
                {
                    let (mutable member, ok) = scope.members[symbol.original_name]
                    if ok and p.symbols[member.ref.inner_index].kind.is_function() {
                        let mutable notes: [logger::MsgData] = nil
                        if (scope.parent == nil) and p.is_file_considered_esm {
                            (_, notes) = p.why_es_module()
                            notes[0].text = fmt::sprintf("Duplicate top-level function declarations are not allowed in an ECMAScript module. %s", notes[0].text)
                        } else {
                            let mutable where: string = ""
                            (where, notes) = p.why_strict_mode(scope)
                            notes[0].text = fmt::sprintf("Duplicate function declarations are not allowed in nested blocks %s. %s", where, notes[0].text)
                        }
                        p.log.add_error_with_notes(&p.tracker, js_lexer::range_of_identifier(p.source, member.loc), fmt::sprintf("The symbol %q has already been declared", symbol.original_name), ([logger::MsgData]) { p.tracker.msg_data(js_lexer::range_of_identifier(p.source, replaced.loc), fmt::sprintf("The symbol %q was originally declared here:", symbol.original_name)) }.extend(notes))
                    }
                }
            }
        }
    }
    if not scope.kind.stops_hoisting() {
        let mutable sorted_members = make(ScopeMemberArray, 0, scope.members.length())
        for (_, member_1) in scope.members {
            sorted_members = sorted_members.appending(member_1)
        }
        sort::sort(sorted_members)
        label 'next_member:
        for member_2 in sorted_members {
            let mutable symbol_1 = &p.symbols[member_2.ref.inner_index]
            if (scope.parent.kind == js_ast::SCOPE_CATCH_BINDING) and (symbol_1.kind != js_ast::SYMBOL_HOISTED) {
                {
                    let (existing_member, ok_1) = scope.parent.members[symbol_1.original_name]
                    if ok_1 {
                        p.add_symbol_already_declared_error(symbol_1.original_name, member_2.loc, existing_member.loc)
                        continue
                    }
                }
            }
            if not symbol_1.kind.is_hoisted() {
                continue
            }
            let mutable is_sloppy_mode_block_level_fn_stmt = false
            let original_member_ref = member_2.ref
            if symbol_1.kind == js_ast::SYMBOL_HOISTED_FUNCTION {
                if scope.strict_mode != js_ast::SLOPPY_MODE {
                    continue
                }
                let hoisted_ref = p.new_symbol(js_ast::SYMBOL_HOISTED, symbol_1.original_name)
                scope.generated = scope.generated.appending(hoisted_ref)
                if p.hoisted_ref_for_sloppy_mode_block_fn == nil {
                    p.hoisted_ref_for_sloppy_mode_block_fn = ({js_ast::Ref: js_ast::Ref})::new()
                }
                p.hoisted_ref_for_sloppy_mode_block_fn[member_2.ref] = hoisted_ref
                symbol_1 = &p.symbols[hoisted_ref.inner_index]
                member_2.ref = hoisted_ref
                is_sloppy_mode_block_level_fn_stmt = true
            }
            let mutable s = scope.parent
            loop {
                if s.kind == js_ast::SCOPE_WITH {
                    symbol_1.flags |= js_ast::MUST_NOT_BE_RENAMED
                }
                {
                    let (existing_member_1, ok_2) = s.members[symbol_1.original_name]
                    if ok_2 {
                        let mutable existing_symbol = &p.symbols[existing_member_1.ref.inner_index]
                        if (existing_symbol.kind == js_ast::SYMBOL_UNBOUND) or (existing_symbol.kind == js_ast::SYMBOL_HOISTED) or (existing_symbol.kind.is_function() and ((s.kind == js_ast::SCOPE_ENTRY) or (s.kind == js_ast::SCOPE_FUNCTION_BODY))) {
                            symbol_1.link = existing_member_1.ref
                            s.members[symbol_1.original_name] = existing_member_1
                            continue 'next_member
                        }
                        if (existing_symbol.kind != js_ast::SYMBOL_CATCH_IDENTIFIER) and (existing_symbol.kind != js_ast::SYMBOL_ARGUMENTS) {
                            if (symbol_1.kind != js_ast::SYMBOL_CATCH_IDENTIFIER) and (symbol_1.kind != js_ast::SYMBOL_HOISTED_FUNCTION) {
                                if not is_sloppy_mode_block_level_fn_stmt {
                                    p.add_symbol_already_declared_error(symbol_1.original_name, member_2.loc, existing_member_1.loc)
                                } else if s == scope.parent {
                                    p.hoisted_ref_for_sloppy_mode_block_fn.remove(original_member_ref)
                                }
                            }
                            continue 'next_member
                        }
                        existing_symbol.link = member_2.ref
                        s.members[symbol_1.original_name] = member_2
                    }
                }
                if s.kind.stops_hoisting() {
                    s.members[symbol_1.original_name] = member_2
                    break
                }
                s = s.parent
            }
        }
    }
    for child in scope.children {
        p.hoist_symbols(child)
    }
}

function (p: &Parser).declare_binding(kind: js_ast::SymbolKind, binding: js_ast::Binding, opts: ParseStmtOpts) {
    when binding.data is {
        &js_ast::BMissing => {
        }
        &js_ast::BIdentifier as b => {
            let name = p.load_name_from_ref(b.ref)
            if not opts.is_type_script_declare or (opts.is_namespace_scope and opts.is_export) {
                b.ref = p.declare_symbol(kind, binding.loc, name)
            }
        }
        &js_ast::BArray as b => {
            for i in b.items {
                p.declare_binding(kind, i.binding, opts)
            }
        }
        &js_ast::BObject as b => {
            for property in b.properties {
                p.declare_binding(kind, property.value, opts)
            }
        }
        _ => {
            panic("Internal error")
        }
    }
}

function (mutable p: &Parser).record_usage(ref: js_ast::Ref) {
    if not p.is_control_flow_dead {
        p.symbols[ref.inner_index].use_count_estimate += 1
        let mutable use = p.symbol_uses[ref]
        use.count_estimate += 1
        p.symbol_uses[ref] = use
    }
    if p.options.ts.parse {
        p.ts_use_counts[ref.inner_index] += 1
    }
}

function (mutable p: &Parser).ignore_usage(ref: js_ast::Ref) {
    if not p.is_control_flow_dead {
        p.symbols[ref.inner_index].use_count_estimate -= 1
        let mutable use = p.symbol_uses[ref]
        use.count_estimate -= 1
        if use.count_estimate == 0 {
            p.symbol_uses.remove(ref)
        } else {
            p.symbol_uses[ref] = use
        }
    }
}

function (p: &Parser).ignore_usage_of_identifier_in_dot_chain(mutable expr: js_ast::Expr) {
    loop {
        when expr.data is {
            &js_ast::EIdentifier as e => {
                p.ignore_usage(e.ref)
            }
            &js_ast::EDot as e => {
                expr = e.target
                continue
            }
            &js_ast::EIndex as e => {
                {
                    let (_, ok) = try_as<&js_ast::EString>(e.index.data)
                    if ok {
                        expr = e.target
                        continue
                    }
                }
            }
        }
        return
    }
}

function (mutable p: &Parser).import_from_runtime(loc: logger::Loc, name: string) -> js_ast::Expr {
    let (mutable it, ok) = p.runtime_imports[name]
    if not ok {
        it.loc = loc
        it.ref = p.new_symbol(js_ast::SYMBOL_OTHER, name)
        p.module_scope.generated = p.module_scope.generated.appending(it.ref)
        p.runtime_imports[name] = it
    }
    p.record_usage(it.ref)
    return js_ast::Expr { loc: loc, data: &js_ast::EIdentifier { ref: it.ref } }
}

function (p: &Parser).call_runtime(loc: logger::Loc, name: string, args: [js_ast::Expr]) -> js_ast::Expr {
    return js_ast::Expr { loc: loc, data: &js_ast::ECall { target: p.import_from_runtime(loc, name), args: args } }
}

export type JSXImport = uint8

export const JSX_IMPORT_JSX: JSXImport = 0
export const JSX_IMPORT_JSXS: JSXImport = 1
export const JSX_IMPORT_FRAGMENT: JSXImport = 2
export const JSX_IMPORT_CREATE_ELEMENT: JSXImport = 3

function (mutable p: &Parser).import_jsx_symbol(loc: logger::Loc, jsx: JSXImport) -> js_ast::Expr {
    let mutable symbols: {string: js_ast::LocRef} = nil
    let mutable name: string = ""
    when jsx is {
        JSX_IMPORT_JSX => {
            symbols = p.jsx_runtime_imports
            if p.options.jsx.development {
                name = "jsxDEV"
            } else {
                name = "jsx"
            }
        }
        JSX_IMPORT_JSXS => {
            symbols = p.jsx_runtime_imports
            if p.options.jsx.development {
                name = "jsxDEV"
            } else {
                name = "jsxs"
            }
        }
        JSX_IMPORT_FRAGMENT => {
            symbols = p.jsx_runtime_imports
            name = "Fragment"
        }
        JSX_IMPORT_CREATE_ELEMENT => {
            symbols = p.jsx_legacy_imports
            name = "createElement"
        }
    }
    let (mutable it, ok) = symbols[name]
    if not ok {
        it.loc = loc
        it.ref = p.new_symbol(js_ast::SYMBOL_OTHER, name)
        p.module_scope.generated = p.module_scope.generated.appending(it.ref)
        p.is_import_item[it.ref] = true
        symbols[name] = it
    }
    p.record_usage(it.ref)
    return p.handle_identifier(loc, &js_ast::EIdentifier { ref: it.ref }, IdentifierOpts { was_originally_identifier: true })
}

function (p: &Parser).value_to_substitute_for_require(loc: logger::Loc) -> js_ast::Expr {
    if (p.source.index != runtime::SOURCE_INDEX) and config::should_call_runtime_require(p.options.mode, p.options.output_format) {
        return p.import_from_runtime(loc, "__require")
    }
    p.record_usage(p.require_ref)
    return js_ast::Expr { loc: loc, data: &js_ast::EIdentifier { ref: p.require_ref } }
}

function (mutable p: &Parser).make_promise_ref() -> js_ast::Ref {
    if p.promise_ref == js_ast::invalid_ref {
        p.promise_ref = p.new_symbol(js_ast::SYMBOL_UNBOUND, "Promise")
    }
    return p.promise_ref
}

function (mutable p: &Parser).make_reg_exp_ref() -> js_ast::Ref {
    if p.reg_exp_ref == js_ast::invalid_ref {
        p.reg_exp_ref = p.new_symbol(js_ast::SYMBOL_UNBOUND, "RegExp")
        p.module_scope.generated = p.module_scope.generated.appending(p.reg_exp_ref)
    }
    return p.reg_exp_ref
}

// The name is temporarily stored in the ref until the scope traversal pass
// happens, at which point a symbol will be generated and the ref will point
// to the symbol instead.
//
// The scope traversal pass will reconstruct the name using one of two methods.
// In the common case, the name is a slice of the file itself. In that case we
// can just store the slice and not need to allocate any extra memory. In the
// rare case, the name is an externally-allocated string. In that case we store
// an index to the string and use that index during the scope traversal pass.
function (mutable p: &Parser).store_name_in_ref(name: js_lexer::MaybeSubstring) -> js_ast::Ref {
    if name.start.is_valid() {
        return js_ast::Ref { source_index: -(name.string.length() as uint32), inner_index: (name.start.get_index() as uint32) }
    } else {
        let ref = js_ast::Ref { source_index: 0x80000000, inner_index: (p.allocated_names.length() as uint32) }
        p.allocated_names = p.allocated_names.appending(name.string)
        return ref
    }
}

// This is the inverse of storeNameInRef() above
function (p: &Parser).load_name_from_ref(ref: js_ast::Ref) -> string {
    if ref.source_index == 0x80000000 {
        return p.allocated_names[ref.inner_index]
    } else {
        if (ref.source_index & 0x80000000) == 0 {
            panic("Internal error: invalid symbol reference")
        }
        return p.source.contents[ref.inner_index..<(ref.inner_index as int32) - (ref.source_index as int32)]
    }
}

// Due to ES6 destructuring patterns, there are many cases where it's
// impossible to distinguish between an array or object literal and a
// destructuring assignment until we hit the "=" operator later on.
// This object defers errors about being in one state or the other
// until we discover which state we're in.
struct DeferredErrors {
    invalid_expr_default_value: logger::Range,
    invalid_expr_after_question: logger::Range,
    array_spread_feature: logger::Range,
    invalid_parens: [logger::Range],
}

function (from: &DeferredErrors).merge_into(mutable to: &DeferredErrors) {
    if from.invalid_expr_default_value.len > 0 {
        to.invalid_expr_default_value = from.invalid_expr_default_value
    }
    if from.invalid_expr_after_question.len > 0 {
        to.invalid_expr_after_question = from.invalid_expr_after_question
    }
    if from.array_spread_feature.len > 0 {
        to.array_spread_feature = from.array_spread_feature
    }
    if from.invalid_parens.length() > 0 {
        if to.invalid_parens.length() > 0 {
            to.invalid_parens = to.invalid_parens.extend(from.invalid_parens)
        } else {
            to.invalid_parens = from.invalid_parens
        }
    }
}

function (p: &Parser).log_expr_errors(errors: &DeferredErrors) {
    if errors.invalid_expr_default_value.len > 0 {
        p.log.add_error(&p.tracker, errors.invalid_expr_default_value, "Unexpected \"=\"")
    }
    if errors.invalid_expr_after_question.len > 0 {
        let r = errors.invalid_expr_after_question
        p.log.add_error(&p.tracker, r, fmt::sprintf("Unexpected %q", p.source.contents[r.loc.start..<r.loc.start + r.len]))
    }
    if errors.array_spread_feature.len > 0 {
        p.mark_syntax_feature(compat::ARRAY_SPREAD, errors.array_spread_feature)
    }
}

function (p: &Parser).log_deferred_arrow_arg_errors(errors: &DeferredErrors) {
    for paren in errors.invalid_parens {
        p.log.add_error(&p.tracker, paren, "Invalid binding pattern")
    }
}

function (p: &Parser).log_nullish_coalescing_error_precedence_error(mutable op: string) {
    let mutable prev_op = "??"
    if p.lexer.token == js_lexer::T_QUESTION_QUESTION {
        (op, prev_op) = (prev_op, op)
    }
    p.log.add_error_with_notes(&p.tracker, p.lexer.range(), fmt::sprintf("Cannot use %q with %q without parentheses", op, prev_op), ([logger::MsgData]) { logger::MsgData { text: fmt::sprintf("Expressions of the form \"x %s y %s z\" are not allowed in JavaScript. " + "You must disambiguate between \"(x %s y) %s z\" and \"x %s (y %s z)\" by adding parentheses.", prev_op, op, prev_op, op, prev_op, op) } })
}

function define_value_can_be_used_in_assign_target(data: js_ast::E) -> boolean {
    when data is {
        &js_ast::EIdentifier | &js_ast::EDot => {
            return true
        }
    }
    return false
}

function (p: &Parser).log_assign_to_define(r: logger::Range, mutable name: string, mutable expr: js_ast::Expr) {
    if expr.data != nil {
        let mutable parts: [string] = nil
        loop {
            {
                let (id, ok) = try_as<&js_ast::EIdentifier>(expr.data)
                if ok {
                    parts = parts.appending(p.load_name_from_ref(id.ref))
                    break
                } else {
                    {
                        let (dot, ok_1) = try_as<&js_ast::EDot>(expr.data)
                        if ok_1 {
                            parts = parts.appending(dot.name)
                            parts = parts.appending(".")
                            expr = dot.target
                        } else {
                            {
                                let (index, ok_2) = try_as<&js_ast::EIndex>(expr.data)
                                if ok_2 {
                                    {
                                        let (str, ok_3) = try_as<&js_ast::EString>(index.index.data)
                                        if ok_3 {
                                            parts = parts.appending("]")
                                            parts = parts.appending((helpers::quote_single(helpers::utf16_to_string(str.value), false) as string))
                                            parts = parts.appending("[")
                                            expr = index.target
                                        } else {
                                            return
                                        }
                                    }
                                } else {
                                    return
                                }
                            }
                        }
                    }
                }
            }
        }
        {
            let (mutable i, mutable j) = (0, parts.length() - 1)
            while i < j {
                (parts[i], parts[j]) = (parts[j], parts[i])
                (i, j) = (i + 1, j - 1)
            }
        }
        name = strings::join(parts, "")
    }
    let mutable kind = logger::WARNING
    if p.suppress_warnings_about_weird_code {
        kind = logger::DEBUG
    }
    p.log.add_id_with_notes(logger::MSG_ID_JS_ASSIGN_TO_DEFINE, kind, &p.tracker, r, fmt::sprintf("Suspicious assignment to defined constant %q", name), ([logger::MsgData]) { logger::MsgData { text: fmt::sprintf("The expression %q has been configured to be replaced with a constant using the \"define\" feature. " + "If this expression is supposed to be a compile-time constant, then it doesn't make sense to assign to it here. " + "Or if this expression is supposed to change at run-time, this \"define\" substitution should be removed.", name) } })
}

// The "await" and "yield" expressions are never allowed in argument lists but
// may or may not be allowed otherwise depending on the details of the enclosing
// function or module. This needs to be handled when parsing an arrow function
// argument list because we don't know if these expressions are not allowed until
// we reach the "=>" token (or discover the absence of one).
//
// Specifically, for await:
//
//	// This is ok
//	async function foo() { (x = await y) }
//
//	// This is an error
//	async function foo() { (x = await y) => {} }
//
// And for yield:
//
//	// This is ok
//	function* foo() { (x = yield y) }
//
//	// This is an error
//	function* foo() { (x = yield y) => {} }
struct DeferredArrowArgErrors {
    invalid_expr_await: logger::Range,
    invalid_expr_yield: logger::Range,
}

function (p: &Parser).log_arrow_arg_errors(errors: &DeferredArrowArgErrors) {
    if errors.invalid_expr_await.len > 0 {
        p.log.add_error(&p.tracker, errors.invalid_expr_await, "Cannot use an \"await\" expression here:")
    }
    if errors.invalid_expr_yield.len > 0 {
        p.log.add_error(&p.tracker, errors.invalid_expr_yield, "Cannot use a \"yield\" expression here:")
    }
}

function (p: &Parser).key_name_for_error(key: js_ast::Expr) -> string {
    when key.data is {
        &js_ast::EString as k => {
            return fmt::sprintf("%q", helpers::utf16_to_string(k.value))
        }
        &js_ast::EPrivateIdentifier as k => {
            return fmt::sprintf("%q", p.load_name_from_ref(k.ref))
        }
    }
    return "property"
}

function (mutable p: &Parser).check_for_legacy_octal_literal(e: js_ast::E) {
    if p.lexer.is_legacy_octal_literal {
        if p.legacy_octal_literals == nil {
            p.legacy_octal_literals = ({js_ast::E: logger::Range})::new()
        }
        p.legacy_octal_literals[e] = p.lexer.range()
    }
}

function (p: &Parser).notes_for_assert_type_json(record: &ast::ImportRecord, alias_: string) -> [logger::MsgData] {
    return ([logger::MsgData]) { p.tracker.msg_data(js_lexer::range_of_import_assertion(p.source, *ast::find_assertion(record.assertions.entries, "type")), "This is considered an import of a standard JSON module because of the import assertion here:"), logger::MsgData { text: fmt::sprintf("You can either keep the import assertion and only use the \"default\" import, " + "or you can remove the import assertion and use the %q import (which is non-standard behavior).", alias_) } }
}

// This assumes the caller has already checked for TStringLiteral or TNoSubstitutionTemplateLiteral
function (p: &Parser).parse_string_literal() -> js_ast::Expr {
    let mutable legacy_octal_loc: logger::Loc = logger::Loc {}
    let loc = p.lexer.loc()
    let text = p.lexer.string_literal()
    if p.lexer.legacy_octal_loc.start > loc.start {
        legacy_octal_loc = p.lexer.legacy_octal_loc
    }
    let value = js_ast::Expr { loc: loc, data: &js_ast::EString { value: text, legacy_octal_loc: legacy_octal_loc, prefer_template: p.lexer.token == js_lexer::T_NO_SUBSTITUTION_TEMPLATE_LITERAL } }
    p.lexer.next()
    return value
}

struct PropertyOpts {
    decorators: [js_ast::Expr],
    decorator_scope: &js_ast::Scope,
    decorator_context: DecoratorContextFlags,
    async_range: logger::Range,
    generator_range: logger::Range,
    ts_declare_range: logger::Range,
    class_keyword: logger::Range,
    is_async: boolean,
    is_generator: boolean,
    is_static: boolean,
    is_ts_abstract: boolean,
    is_class: boolean,
    class_has_extends: boolean,
}

function (mutable p: &Parser).parse_property(start_loc: logger::Loc, kind: js_ast::PropertyKind, mutable opts: PropertyOpts, mutable errors: &DeferredErrors) -> (js_ast::Property, boolean) {
    let mutable flags: js_ast::PropertyFlags = 0
    let mutable key: js_ast::Expr = js_ast::Expr {}
    let mutable close_bracket_loc: logger::Loc = logger::Loc {}
    let key_range = p.lexer.range()
    when p.lexer.token is {
        js_lexer::T_NUMERIC_LITERAL => {
            key = js_ast::Expr { loc: p.lexer.loc(), data: &js_ast::ENumber { value: p.lexer.number } }
            p.check_for_legacy_octal_literal(key.data)
            p.lexer.next()
        }
        js_lexer::T_STRING_LITERAL => {
            key = p.parse_string_literal()
            if not p.options.minify_syntax {
                flags |= js_ast::PROPERTY_PREFER_QUOTED_KEY
            }
        }
        js_lexer::T_BIG_INTEGER_LITERAL => {
            key = js_ast::Expr { loc: p.lexer.loc(), data: &js_ast::EBigInt { value: p.lexer.identifier.string } }
            p.mark_syntax_feature(compat::BIGINT, p.lexer.range())
            p.lexer.next()
        }
        js_lexer::T_PRIVATE_IDENTIFIER => {
            if not opts.is_class or (opts.decorators.length() > 0) {
                p.lexer.expected(js_lexer::T_IDENTIFIER)
            }
            if opts.ts_declare_range.len != 0 {
                p.log.add_error(&p.tracker, opts.ts_declare_range, "\"declare\" cannot be used with a private identifier")
            }
            key = js_ast::Expr { loc: p.lexer.loc(), data: &js_ast::EPrivateIdentifier { ref: p.store_name_in_ref(p.lexer.identifier) } }
            p.lexer.next()
        }
        js_lexer::T_OPEN_BRACKET => {
            flags |= js_ast::PROPERTY_IS_COMPUTED
            p.mark_syntax_feature(compat::OBJECT_EXTENSIONS, p.lexer.range())
            p.lexer.next()
            let was_identifier = p.lexer.token == js_lexer::T_IDENTIFIER
            let expr = p.parse_expr(js_ast::L_COMMA)
            if p.options.ts.parse and (p.lexer.token == js_lexer::T_COLON) and was_identifier and opts.is_class {
                {
                    let (_, ok) = try_as<&js_ast::EIdentifier>(expr.data)
                    if ok {
                        if opts.ts_declare_range.len != 0 {
                            p.log.add_error(&p.tracker, opts.ts_declare_range, "\"declare\" cannot be used with an index signature")
                        }
                        p.lexer.next()
                        p.skip_type_script_type(js_ast::L_LOWEST)
                        p.lexer.expect(js_lexer::T_CLOSE_BRACKET)
                        p.lexer.expect(js_lexer::T_COLON)
                        p.skip_type_script_type(js_ast::L_LOWEST)
                        p.lexer.expect_or_insert_semicolon()
                        return (js_ast::Property {}, false)
                    }
                }
            }
            close_bracket_loc = p.save_expr_comments_here()
            p.lexer.expect(js_lexer::T_CLOSE_BRACKET)
            key = expr
        }
        js_lexer::T_ASTERISK => {
            if (kind != js_ast::PROPERTY_NORMAL) or opts.is_generator {
                p.lexer.unexpected()
            }
            opts.is_generator = true
            opts.generator_range = p.lexer.range()
            p.lexer.next()
            return p.parse_property(start_loc, js_ast::PROPERTY_NORMAL, opts, errors)
        }
        _ => {
            let name = p.lexer.identifier
            let raw = p.lexer.raw()
            let name_range = p.lexer.range()
            if not p.lexer.is_identifier_or_keyword() {
                p.lexer.expect(js_lexer::T_IDENTIFIER)
            }
            p.lexer.next()
            if (kind == js_ast::PROPERTY_NORMAL) and not opts.is_generator {
                let mutable could_be_modifier_keyword = p.lexer.is_identifier_or_keyword()
                if not could_be_modifier_keyword {
                    when p.lexer.token is {
                        js_lexer::T_OPEN_BRACKET | js_lexer::T_NUMERIC_LITERAL | js_lexer::T_STRING_LITERAL | js_lexer::T_ASTERISK | js_lexer::T_PRIVATE_IDENTIFIER => {
                            could_be_modifier_keyword = true
                        }
                    }
                }
                if could_be_modifier_keyword {
                    when name.string is {
                        "get" => {
                            if not opts.is_async and (raw == name.string) {
                                p.mark_syntax_feature(compat::OBJECT_ACCESSORS, name_range)
                                return p.parse_property(start_loc, js_ast::PROPERTY_GET, opts, nil)
                            }
                        }
                        "set" => {
                            if not opts.is_async and (raw == name.string) {
                                p.mark_syntax_feature(compat::OBJECT_ACCESSORS, name_range)
                                return p.parse_property(start_loc, js_ast::PROPERTY_SET, opts, nil)
                            }
                        }
                        "async" => {
                            if not opts.is_async and (raw == name.string) and not p.lexer.has_newline_before {
                                opts.is_async = true
                                opts.async_range = name_range
                                return p.parse_property(start_loc, kind, opts, nil)
                            }
                        }
                        "static" => {
                            if not opts.is_static and not opts.is_async and opts.is_class and (raw == name.string) {
                                opts.is_static = true
                                return p.parse_property(start_loc, kind, opts, nil)
                            }
                        }
                        "declare" => {
                            if opts.is_class and p.options.ts.parse and (opts.ts_declare_range.len == 0) and (raw == name.string) {
                                opts.ts_declare_range = name_range
                                let scope_index = p.scopes_in_order.length()
                                {
                                    let (mutable prop, ok_1) = p.parse_property(start_loc, kind, opts, nil)
                                    if ok_1 and (prop.kind == js_ast::PROPERTY_NORMAL) and (prop.value_or_nil.data == nil) and (opts.decorators.length() > 0) {
                                        prop.kind = js_ast::PROPERTY_DECLARE
                                        return (prop, true)
                                    }
                                }
                                p.discard_scopes_up_to(scope_index)
                                return (js_ast::Property {}, false)
                            }
                        }
                        "abstract" => {
                            if opts.is_class and p.options.ts.parse and not opts.is_ts_abstract and (raw == name.string) {
                                opts.is_ts_abstract = true
                                let scope_index_1 = p.scopes_in_order.length()
                                p.parse_property(start_loc, kind, opts, nil)
                                p.discard_scopes_up_to(scope_index_1)
                                return (js_ast::Property {}, false)
                            }
                        }
                        "private" | "protected" | "public" | "readonly" | "override" => {
                            if opts.is_class and p.options.ts.parse and (raw == name.string) {
                                return p.parse_property(start_loc, kind, opts, nil)
                            }
                        }
                    }
                } else if (p.lexer.token == js_lexer::T_OPEN_BRACE) and (name.string == "static") {
                    let loc = p.lexer.loc()
                    p.lexer.next()
                    let old_fn_or_arrow_data_parse = p.fn_or_arrow_data_parse
                    p.fn_or_arrow_data_parse = FnOrArrowDataParse { is_return_disallowed: true, allow_super_property: true, await: FORBID_ALL }
                    p.push_scope_for_parse_pass(js_ast::SCOPE_CLASS_STATIC_INIT, loc)
                    let stmts = p.parse_stmts_up_to(js_lexer::T_CLOSE_BRACE, ParseStmtOpts {})
                    p.pop_scope()
                    p.fn_or_arrow_data_parse = old_fn_or_arrow_data_parse
                    let close_brace_loc = p.lexer.loc()
                    p.lexer.expect(js_lexer::T_CLOSE_BRACE)
                    return (js_ast::Property { kind: js_ast::PROPERTY_CLASS_STATIC_BLOCK, loc: start_loc, class_static_block: &js_ast::ClassStaticBlock { loc: loc, block: js_ast::SBlock { stmts: stmts, close_brace_loc: close_brace_loc } } }, true)
                }
            }
            if p.is_mangled_prop(name.string) {
                key = js_ast::Expr { loc: name_range.loc, data: &js_ast::EMangledProp { ref: p.store_name_in_ref(name) } }
            } else {
                key = js_ast::Expr { loc: name_range.loc, data: &js_ast::EString { value: helpers::string_to_utf16(name.string) } }
            }
            if not opts.is_class and (kind == js_ast::PROPERTY_NORMAL) and (p.lexer.token != js_lexer::T_COLON) and (p.lexer.token != js_lexer::T_OPEN_PAREN) and (p.lexer.token != js_lexer::T_LESS_THAN) and not opts.is_generator and not opts.is_async and (js_lexer::keywords[name.string] == (0 as js_lexer::T)) {
                if ((p.fn_or_arrow_data_parse.await != ALLOW_IDENT) and (name.string == "await")) or ((p.fn_or_arrow_data_parse.yield != ALLOW_IDENT) and (name.string == "yield")) {
                    p.log.add_error(&p.tracker, name_range, fmt::sprintf("Cannot use %q as an identifier here:", name.string))
                }
                let ref = p.store_name_in_ref(name)
                let value = js_ast::Expr { loc: key.loc, data: &js_ast::EIdentifier { ref: ref } }
                let mutable initializer_or_nil: js_ast::Expr = js_ast::Expr {}
                if (errors != nil) and (p.lexer.token == js_lexer::T_EQUALS) {
                    errors.invalid_expr_default_value = p.lexer.range()
                    p.lexer.next()
                    initializer_or_nil = p.parse_expr(js_ast::L_COMMA)
                }
                return (js_ast::Property { kind: kind, loc: start_loc, key: key, value_or_nil: value, initializer_or_nil: initializer_or_nil, flags: js_ast::PROPERTY_WAS_SHORTHAND }, true)
            }
        }
    }
    let mutable has_type_parameters = false
    let mutable has_definite_assignment_assertion_operator = false
    if p.options.ts.parse {
        if opts.is_class {
            if p.lexer.token == js_lexer::T_QUESTION {
                p.lexer.next()
            } else if (p.lexer.token == js_lexer::T_EXCLAMATION) and not p.lexer.has_newline_before and (kind == js_ast::PROPERTY_NORMAL) and not opts.is_async and not opts.is_generator {
                p.lexer.next()
                has_definite_assignment_assertion_operator = true
            }
        }
        if not has_definite_assignment_assertion_operator {
            has_type_parameters = p.skip_type_script_type_parameters(ALLOW_CONST_MODIFIER) != DID_NOT_SKIP_ANYTHING
        }
    }
    if opts.is_class and (kind == js_ast::PROPERTY_NORMAL) and not opts.is_async and not opts.is_generator and not has_type_parameters and ((p.lexer.token != js_lexer::T_OPEN_PAREN) or has_definite_assignment_assertion_operator) {
        let mutable initializer_or_nil_1: js_ast::Expr = js_ast::Expr {}
        if not flags.has(js_ast::PROPERTY_IS_COMPUTED) {
            {
                let (str, ok_2) = try_as<&js_ast::EString>(key.data)
                if ok_2 and (helpers::utf16_equals_string(str.value, "constructor") or (opts.is_static and helpers::utf16_equals_string(str.value, "prototype"))) {
                    p.log.add_error(&p.tracker, key_range, fmt::sprintf("Invalid field name %q", helpers::utf16_to_string(str.value)))
                }
            }
        }
        if p.options.ts.parse and (p.lexer.token == js_lexer::T_COLON) {
            p.lexer.next()
            p.skip_type_script_type(js_ast::L_LOWEST)
        }
        if p.lexer.token == js_lexer::T_EQUALS {
            p.lexer.next()
            let old_is_this_disallowed = p.fn_or_arrow_data_parse.is_this_disallowed
            let old_allow_super_property = p.fn_or_arrow_data_parse.allow_super_property
            p.fn_or_arrow_data_parse.is_this_disallowed = false
            p.fn_or_arrow_data_parse.allow_super_property = true
            initializer_or_nil_1 = p.parse_expr(js_ast::L_COMMA)
            p.fn_or_arrow_data_parse.is_this_disallowed = old_is_this_disallowed
            p.fn_or_arrow_data_parse.allow_super_property = old_allow_super_property
        }
        {
            let (mutable private_, ok_3) = try_as<&js_ast::EPrivateIdentifier>(key.data)
            if ok_3 {
                let name_1 = p.load_name_from_ref(private_.ref)
                if name_1 == "#constructor" {
                    p.log.add_error(&p.tracker, key_range, fmt::sprintf("Invalid field name %q", name_1))
                }
                let mutable declare: js_ast::SymbolKind = 0
                if opts.is_static {
                    declare = js_ast::SYMBOL_PRIVATE_STATIC_FIELD
                } else {
                    declare = js_ast::SYMBOL_PRIVATE_FIELD
                }
                private_.ref = p.declare_symbol(declare, key.loc, name_1)
            }
        }
        p.lexer.expect_or_insert_semicolon()
        if opts.is_static {
            flags |= js_ast::PROPERTY_IS_STATIC
        }
        return (js_ast::Property { decorators: opts.decorators, loc: start_loc, kind: kind, flags: flags, key: key, initializer_or_nil: initializer_or_nil_1, close_bracket_loc: close_bracket_loc }, true)
    }
    if (p.lexer.token == js_lexer::T_OPEN_PAREN) or (kind != js_ast::PROPERTY_NORMAL) or opts.is_class or opts.is_async or opts.is_generator {
        let mutable has_error = false
        if not has_error and (opts.ts_declare_range.len != 0) {
            let mutable what = "method"
            if kind == js_ast::PROPERTY_GET {
                what = "getter"
            } else if kind == js_ast::PROPERTY_SET {
                what = "setter"
            }
            p.log.add_error(&p.tracker, opts.ts_declare_range, "\"declare\" cannot be used with a " + what)
            has_error = true
        }
        if opts.is_async and p.mark_async_fn(opts.async_range, opts.is_generator) {
            has_error = true
        }
        if not has_error and opts.is_generator and p.mark_syntax_feature(compat::GENERATOR, opts.generator_range) {
            has_error = true
        }
        if not has_error and (p.lexer.token == js_lexer::T_OPEN_PAREN) and (kind != js_ast::PROPERTY_GET) and (kind != js_ast::PROPERTY_SET) and p.mark_syntax_feature(compat::OBJECT_EXTENSIONS, p.lexer.range()) {
            has_error = true
        }
        let loc_1 = p.lexer.loc()
        let scope_index_2 = p.push_scope_for_parse_pass(js_ast::SCOPE_FUNCTION_ARGS, loc_1)
        let mutable is_constructor = false
        if opts.is_class and not flags.has(js_ast::PROPERTY_IS_COMPUTED) {
            {
                let (str_1, ok_4) = try_as<&js_ast::EString>(key.data)
                if ok_4 {
                    if not opts.is_static and helpers::utf16_equals_string(str_1.value, "constructor") {
                        when {
                            (kind == js_ast::PROPERTY_GET) => {
                                p.log.add_error(&p.tracker, key_range, "Class constructor cannot be a getter")
                            }
                            (kind == js_ast::PROPERTY_SET) => {
                                p.log.add_error(&p.tracker, key_range, "Class constructor cannot be a setter")
                            }
                            opts.is_async => {
                                p.log.add_error(&p.tracker, key_range, "Class constructor cannot be an async function")
                            }
                            opts.is_generator => {
                                p.log.add_error(&p.tracker, key_range, "Class constructor cannot be a generator")
                            }
                            _ => {
                                is_constructor = true
                            }
                        }
                    } else if opts.is_static and helpers::utf16_equals_string(str_1.value, "prototype") {
                        p.log.add_error(&p.tracker, key_range, "Invalid static method name \"prototype\"")
                    }
                }
            }
        }
        let mutable await = ALLOW_IDENT
        let mutable yield = ALLOW_IDENT
        if opts.is_async {
            await = ALLOW_EXPR
        }
        if opts.is_generator {
            yield = ALLOW_EXPR
        }
        let (mutable fn, had_body) = p.parse_fn(nil, opts.class_keyword, opts.decorator_context, FnOrArrowDataParse { needs_async_loc: key.loc, async_range: opts.async_range, await: await, yield: yield, allow_super_call: opts.class_has_extends and is_constructor, allow_super_property: true, decorator_scope: opts.decorator_scope, is_constructor: is_constructor, allow_missing_body_for_type_script: p.options.ts.parse and opts.is_class })
        if not had_body {
            p.pop_and_discard_scope(scope_index_2)
            return (js_ast::Property {}, false)
        }
        p.pop_scope()
        fn.is_unique_formal_parameters = true
        let value_1 = js_ast::Expr { loc: loc_1, data: &js_ast::EFunction { fn: fn } }
        when kind is {
            js_ast::PROPERTY_GET => {
                if fn.args.length() > 0 {
                    let mutable r = js_lexer::range_of_identifier(p.source, fn.args[0].binding.loc)
                    p.log.add_error(&p.tracker, r, fmt::sprintf("Getter %s must have zero arguments", p.key_name_for_error(key)))
                }
            }
            js_ast::PROPERTY_SET => {
                if fn.args.length() != 1 {
                    let mutable r_1 = js_lexer::range_of_identifier(p.source, key.loc)
                    if fn.args.length() > 1 {
                        r_1 = js_lexer::range_of_identifier(p.source, fn.args[1].binding.loc)
                    }
                    p.log.add_error(&p.tracker, r_1, fmt::sprintf("Setter %s must have exactly one argument", p.key_name_for_error(key)))
                }
            }
        }
        {
            let (mutable private__1, ok_5) = try_as<&js_ast::EPrivateIdentifier>(key.data)
            if ok_5 {
                let mutable declare_1: js_ast::SymbolKind = 0
                let mutable suffix: string = ""
                when kind is {
                    js_ast::PROPERTY_GET => {
                        if opts.is_static {
                            declare_1 = js_ast::SYMBOL_PRIVATE_STATIC_GET
                        } else {
                            declare_1 = js_ast::SYMBOL_PRIVATE_GET
                        }
                        suffix = "_get"
                    }
                    js_ast::PROPERTY_SET => {
                        if opts.is_static {
                            declare_1 = js_ast::SYMBOL_PRIVATE_STATIC_SET
                        } else {
                            declare_1 = js_ast::SYMBOL_PRIVATE_SET
                        }
                        suffix = "_set"
                    }
                    _ => {
                        if opts.is_static {
                            declare_1 = js_ast::SYMBOL_PRIVATE_STATIC_METHOD
                        } else {
                            declare_1 = js_ast::SYMBOL_PRIVATE_METHOD
                        }
                        suffix = "_fn"
                    }
                }
                let name_2 = p.load_name_from_ref(private__1.ref)
                if name_2 == "#constructor" {
                    p.log.add_error(&p.tracker, key_range, fmt::sprintf("Invalid method name %q", name_2))
                }
                private__1.ref = p.declare_symbol(declare_1, key.loc, name_2)
                let method_ref = p.new_symbol(js_ast::SYMBOL_OTHER, name_2[1..] + suffix)
                if kind == js_ast::PROPERTY_SET {
                    p.private_setters[private__1.ref] = method_ref
                } else {
                    p.private_getters[private__1.ref] = method_ref
                }
            }
        }
        if opts.is_static {
            flags |= js_ast::PROPERTY_IS_STATIC
        }
        return (js_ast::Property { decorators: opts.decorators, loc: start_loc, kind: kind, flags: flags | js_ast::PROPERTY_IS_METHOD, key: key, value_or_nil: value_1, close_bracket_loc: close_bracket_loc }, true)
    }
    p.lexer.expect(js_lexer::T_COLON)
    let value_2 = p.parse_expr_or_bindings(js_ast::L_COMMA, errors)
    return (js_ast::Property { loc: start_loc, kind: kind, flags: flags, key: key, value_or_nil: value_2, close_bracket_loc: close_bracket_loc }, true)
}

function (p: &Parser).parse_property_binding() -> js_ast::PropertyBinding {
    let mutable key: js_ast::Expr = js_ast::Expr {}
    let mutable close_bracket_loc: logger::Loc = logger::Loc {}
    let mutable is_computed = false
    let mutable prefer_quoted_key = false
    let loc = p.lexer.loc()
    when p.lexer.token is {
        js_lexer::T_DOT_DOT_DOT => {
            p.lexer.next()
            let value = js_ast::Binding { loc: p.save_expr_comments_here(), data: &js_ast::BIdentifier { ref: p.store_name_in_ref(p.lexer.identifier) } }
            p.lexer.expect(js_lexer::T_IDENTIFIER)
            return js_ast::PropertyBinding { loc: loc, is_spread: true, value: value }
        }
        js_lexer::T_NUMERIC_LITERAL => {
            key = js_ast::Expr { loc: p.lexer.loc(), data: &js_ast::ENumber { value: p.lexer.number } }
            p.check_for_legacy_octal_literal(key.data)
            p.lexer.next()
        }
        js_lexer::T_STRING_LITERAL => {
            key = p.parse_string_literal()
            prefer_quoted_key = not p.options.minify_syntax
        }
        js_lexer::T_BIG_INTEGER_LITERAL => {
            key = js_ast::Expr { loc: p.lexer.loc(), data: &js_ast::EBigInt { value: p.lexer.identifier.string } }
            p.mark_syntax_feature(compat::BIGINT, p.lexer.range())
            p.lexer.next()
        }
        js_lexer::T_OPEN_BRACKET => {
            is_computed = true
            p.lexer.next()
            key = p.parse_expr(js_ast::L_COMMA)
            close_bracket_loc = p.save_expr_comments_here()
            p.lexer.expect(js_lexer::T_CLOSE_BRACKET)
        }
        _ => {
            let name = p.lexer.identifier
            let name_range = p.lexer.range()
            if not p.lexer.is_identifier_or_keyword() {
                p.lexer.expect(js_lexer::T_IDENTIFIER)
            }
            p.lexer.next()
            if p.is_mangled_prop(name.string) {
                key = js_ast::Expr { loc: name_range.loc, data: &js_ast::EMangledProp { ref: p.store_name_in_ref(name) } }
            } else {
                key = js_ast::Expr { loc: name_range.loc, data: &js_ast::EString { value: helpers::string_to_utf16(name.string) } }
            }
            if (p.lexer.token != js_lexer::T_COLON) and (p.lexer.token != js_lexer::T_OPEN_PAREN) {
                if ((p.fn_or_arrow_data_parse.await != ALLOW_IDENT) and (name.string == "await")) or ((p.fn_or_arrow_data_parse.yield != ALLOW_IDENT) and (name.string == "yield")) {
                    p.log.add_error(&p.tracker, name_range, fmt::sprintf("Cannot use %q as an identifier here:", name.string))
                }
                let ref = p.store_name_in_ref(name)
                let value_1 = js_ast::Binding { loc: name_range.loc, data: &js_ast::BIdentifier { ref: ref } }
                let mutable default_value_or_nil: js_ast::Expr = js_ast::Expr {}
                if p.lexer.token == js_lexer::T_EQUALS {
                    p.lexer.next()
                    default_value_or_nil = p.parse_expr(js_ast::L_COMMA)
                }
                return js_ast::PropertyBinding { loc: loc, key: key, value: value_1, default_value_or_nil: default_value_or_nil }
            }
        }
    }
    p.lexer.expect(js_lexer::T_COLON)
    let value_2 = p.parse_binding()
    let mutable default_value_or_nil_1: js_ast::Expr = js_ast::Expr {}
    if p.lexer.token == js_lexer::T_EQUALS {
        p.lexer.next()
        default_value_or_nil_1 = p.parse_expr(js_ast::L_COMMA)
    }
    return js_ast::PropertyBinding { loc: loc, is_computed: is_computed, prefer_quoted_key: prefer_quoted_key, key: key, value: value_2, default_value_or_nil: default_value_or_nil_1, close_bracket_loc: close_bracket_loc }
}

// These properties have special semantics in JavaScript. They must not be
// mangled or we could potentially fail to parse valid JavaScript syntax or
// generate invalid JavaScript syntax as output.
//
// This list is only intended to contain properties specific to the JavaScript
// language itself to avoid syntax errors in the generated output. It's not
// intended to contain properties for JavaScript APIs. Those must be provided
// by the user.
let permanent_reserved_props = ({string: boolean}) { "__proto__": true, "constructor": true, "prototype": true }

function (mutable p: &Parser).is_mangled_prop(name: string) -> boolean {
    if p.options.mangle_props == nil {
        return false
    }
    if p.options.mangle_props.match_string(name) and not permanent_reserved_props[name] and ((p.options.reserve_props == nil) or not p.options.reserve_props.match_string(name)) {
        return true
    }
    let mutable reserved_props = p.reserved_props
    if reserved_props == nil {
        reserved_props = ({string: boolean})::new()
        p.reserved_props = reserved_props
    }
    reserved_props[name] = true
    return false
}

function (mutable p: &Parser).symbol_for_mangled_prop(name: string) -> js_ast::Ref {
    let mutable mangled_props = p.mangled_props
    if mangled_props == nil {
        mangled_props = ({string: js_ast::Ref})::new()
        p.mangled_props = mangled_props
    }
    let (mutable ref, ok) = mangled_props[name]
    if not ok {
        ref = p.new_symbol(js_ast::SYMBOL_MANGLED_PROP, name)
        mangled_props[name] = ref
    }
    if not p.is_control_flow_dead {
        p.symbols[ref.inner_index].use_count_estimate += 1
    }
    return ref
}

type WasOriginallyDotOrIndex = uint8

const WAS_ORIGINALLY_DOT: WasOriginallyDotOrIndex = 0
const WAS_ORIGINALLY_INDEX: WasOriginallyDotOrIndex = 1

function (p: &Parser).dot_or_mangled_prop_parse(target: js_ast::Expr, name: js_lexer::MaybeSubstring, name_loc: logger::Loc, optional_chain: js_ast::OptionalChain, original: WasOriginallyDotOrIndex) -> js_ast::E {
    if ((original != WAS_ORIGINALLY_INDEX) or p.options.mangle_quoted) and p.is_mangled_prop(name.string) {
        return &js_ast::EIndex { target: target, index: js_ast::Expr { loc: name_loc, data: &js_ast::EMangledProp { ref: p.store_name_in_ref(name) } }, optional_chain: optional_chain }
    }
    return &js_ast::EDot { target: target, name: name.string, name_loc: name_loc, optional_chain: optional_chain }
}

function (p: &Parser).dot_or_mangled_prop_visit(target: js_ast::Expr, name: string, name_loc: logger::Loc) -> js_ast::E {
    if p.is_mangled_prop(name) {
        return &js_ast::EIndex { target: target, index: js_ast::Expr { loc: name_loc, data: &js_ast::EMangledProp { ref: p.symbol_for_mangled_prop(name) } } }
    }
    return &js_ast::EDot { target: target, name: name, name_loc: name_loc }
}

function (mutable p: &Parser).parse_arrow_body(args: [js_ast::Arg], mutable data: FnOrArrowDataParse) -> &js_ast::EArrow {
    let arrow_loc = p.lexer.loc()
    if p.lexer.has_newline_before {
        p.log.add_error(&p.tracker, p.lexer.range(), "Unexpected newline before \"=>\"")
        panic(js_lexer::LexerPanic {})
    }
    p.lexer.expect(js_lexer::T_EQUALS_GREATER_THAN)
    for arg in args {
        p.declare_binding(js_ast::SYMBOL_HOISTED, arg.binding, ParseStmtOpts {})
    }
    data.is_this_disallowed = p.fn_or_arrow_data_parse.is_this_disallowed
    data.allow_super_call = p.fn_or_arrow_data_parse.allow_super_call
    data.allow_super_property = p.fn_or_arrow_data_parse.allow_super_property
    if p.lexer.token == js_lexer::T_OPEN_BRACE {
        let body = p.parse_fn_body(data)
        p.after_arrow_body_loc = p.lexer.loc()
        return &js_ast::EArrow { args: args, body: body }
    }
    p.push_scope_for_parse_pass(js_ast::SCOPE_FUNCTION_BODY, arrow_loc)
    defer p.pop_scope()
    let old_fn_or_arrow_data = p.fn_or_arrow_data_parse
    p.fn_or_arrow_data_parse = data
    let expr = p.parse_expr(js_ast::L_COMMA)
    p.fn_or_arrow_data_parse = old_fn_or_arrow_data
    return &js_ast::EArrow { args: args, prefer_expr: true, body: js_ast::FnBody { loc: arrow_loc, block: js_ast::SBlock { stmts: ([js_ast::Stmt]) { js_ast::Stmt { loc: expr.loc, data: &js_ast::SReturn { value_or_nil: expr } } } } } }
}

function (mutable p: &Parser).check_for_arrow_after_the_current_token() -> boolean {
    let old_lexer = p.lexer
    p.lexer.is_log_disabled = true
    defer function() {
        let r = recover()
        {
            let (_, is_lexer_panic) = try_as<js_lexer::LexerPanic>(r)
            if is_lexer_panic {
                p.lexer = old_lexer
            } else if r != nil {
                panic(r)
            }
        }
    }()
    p.lexer.next()
    let is_arrow_after_this_token = p.lexer.token == js_lexer::T_EQUALS_GREATER_THAN
    p.lexer = old_lexer
    return is_arrow_after_this_token
}

// This parses an expression. This assumes we've already parsed the "async"
// keyword and are currently looking at the following token.
function (p: &Parser).parse_async_prefix_expr(async_range: logger::Range, level: js_ast::L, flags: ExprFlag) -> js_ast::Expr {
    if not p.lexer.has_newline_before and (p.lexer.token == js_lexer::T_FUNCTION) {
        return p.parse_fn_expr(async_range.loc, true, async_range)
    }
    if not p.lexer.has_newline_before and (level < js_ast::L_MEMBER) {
        when p.lexer.token is {
            js_lexer::T_EQUALS_GREATER_THAN => {
                if level <= js_ast::L_ASSIGN {
                    let arg = js_ast::Arg { binding: js_ast::Binding { loc: async_range.loc, data: &js_ast::BIdentifier { ref: p.store_name_in_ref(js_lexer::MaybeSubstring { string: "async" }) } } }
                    p.push_scope_for_parse_pass(js_ast::SCOPE_FUNCTION_ARGS, async_range.loc)
                    defer p.pop_scope()
                    return js_ast::Expr { loc: async_range.loc, data: p.parse_arrow_body(([js_ast::Arg]) { arg }, FnOrArrowDataParse { needs_async_loc: async_range.loc }) }
                }
            }
            js_lexer::T_IDENTIFIER => {
                if level <= js_ast::L_ASSIGN {
                    let mutable is_arrow_fn = true
                    if ((flags & EXPR_FLAG_FOR_LOOP_INIT) != 0) and (p.lexer.identifier.string == "of") {
                        is_arrow_fn = p.check_for_arrow_after_the_current_token()
                        if not is_arrow_fn and ((flags & EXPR_FLAG_FOR_AWAIT_LOOP_INIT) == 0) and (p.lexer.raw() == "of") {
                            let r = logger::Range { loc: async_range.loc, len: p.lexer.range().end() - async_range.loc.start }
                            p.log.add_error(&p.tracker, r, "For loop initializers cannot start with \"async of\"")
                            panic(js_lexer::LexerPanic {})
                        }
                    }
                    if is_arrow_fn {
                        p.mark_async_fn(async_range, false)
                        let ref = p.store_name_in_ref(p.lexer.identifier)
                        let arg_1 = js_ast::Arg { binding: js_ast::Binding { loc: p.lexer.loc(), data: &js_ast::BIdentifier { ref: ref } } }
                        p.lexer.next()
                        p.push_scope_for_parse_pass(js_ast::SCOPE_FUNCTION_ARGS, async_range.loc)
                        defer p.pop_scope()
                        let mutable arrow = p.parse_arrow_body(([js_ast::Arg]) { arg_1 }, FnOrArrowDataParse { needs_async_loc: arg_1.binding.loc, await: ALLOW_EXPR })
                        arrow.is_async = true
                        return js_ast::Expr { loc: async_range.loc, data: arrow }
                    }
                }
            }
            js_lexer::T_OPEN_PAREN => {
                p.lexer.next()
                return p.parse_paren_expr(async_range.loc, level, ParenExprOpts { async_range: async_range })
            }
            js_lexer::T_LESS_THAN => {
                if p.options.ts.parse and (not p.options.jsx.parse or p.is_ts_arrow_fn_jsx()) {
                    {
                        let result = p.try_skip_type_script_type_parameters_then_open_paren_with_backtracking()
                        if result != DID_NOT_SKIP_ANYTHING {
                            p.lexer.next()
                            return p.parse_paren_expr(async_range.loc, level, ParenExprOpts { async_range: async_range, force_arrow_fn: result == DEFINITELY_TYPE_PARAMETERS })
                        }
                    }
                }
            }
        }
    }
    return js_ast::Expr { loc: async_range.loc, data: &js_ast::EIdentifier { ref: p.store_name_in_ref(js_lexer::MaybeSubstring { string: "async" }) } }
}

function (p: &Parser).parse_fn_expr(loc: logger::Loc, is_async: boolean, async_range: logger::Range) -> js_ast::Expr {
    p.lexer.next()
    let is_generator = p.lexer.token == js_lexer::T_ASTERISK
    let mutable has_error = false
    if is_async {
        has_error = p.mark_async_fn(async_range, is_generator)
    }
    if is_generator {
        if not has_error {
            p.mark_syntax_feature(compat::GENERATOR, p.lexer.range())
        }
        p.lexer.next()
    }
    let mutable name: &js_ast::LocRef = nil
    p.push_scope_for_parse_pass(js_ast::SCOPE_FUNCTION_ARGS, loc)
    defer p.pop_scope()
    if p.lexer.token == js_lexer::T_IDENTIFIER {
        name = &js_ast::LocRef { loc: p.lexer.loc() }
        {
            let text = p.lexer.identifier.string
            if text != "arguments" {
                name.ref = p.declare_symbol(js_ast::SYMBOL_HOISTED_FUNCTION, name.loc, text)
            } else {
                name.ref = p.new_symbol(js_ast::SYMBOL_HOISTED_FUNCTION, text)
            }
        }
        p.lexer.next()
    }
    if p.options.ts.parse {
        p.skip_type_script_type_parameters(ALLOW_CONST_MODIFIER)
    }
    let mutable await = ALLOW_IDENT
    let mutable yield = ALLOW_IDENT
    if is_async {
        await = ALLOW_EXPR
    }
    if is_generator {
        yield = ALLOW_EXPR
    }
    let (fn, _) = p.parse_fn(name, logger::Range {}, 0, FnOrArrowDataParse { needs_async_loc: loc, async_range: async_range, await: await, yield: yield })
    p.validate_function_name(fn, FN_EXPR)
    return js_ast::Expr { loc: loc, data: &js_ast::EFunction { fn: fn } }
}

struct ParenExprOpts {
    async_range: logger::Range,
    force_arrow_fn: boolean,
}

// This assumes that the open parenthesis has already been parsed by the caller
function (mutable p: &Parser).parse_paren_expr(loc: logger::Loc, level: js_ast::L, opts: ParenExprOpts) -> js_ast::Expr {
    let mutable items = ([js_ast::Expr])::with_length(0)
    let errors = DeferredErrors {}
    let arrow_arg_errors = DeferredArrowArgErrors {}
    let mutable spread_range = logger::Range {}
    let mutable type_colon_range = logger::Range {}
    let mutable comma_after_spread = logger::Loc {}
    let is_async = opts.async_range.len > 0
    let scope_index = p.push_scope_for_parse_pass(js_ast::SCOPE_FUNCTION_ARGS, loc)
    let old_allow_in = p.allow_in
    p.allow_in = true
    let old_fn_or_arrow_data = p.fn_or_arrow_data_parse
    p.fn_or_arrow_data_parse.arrow_arg_errors = &arrow_arg_errors
    while p.lexer.token != js_lexer::T_CLOSE_PAREN {
        let item_loc = p.lexer.loc()
        let mutable is_spread = p.lexer.token == js_lexer::T_DOT_DOT_DOT
        if is_spread {
            spread_range = p.lexer.range()
            p.mark_syntax_feature(compat::REST_ARGUMENT, spread_range)
            p.lexer.next()
        }
        p.latest_arrow_arg_loc = p.lexer.loc()
        let mutable item = p.parse_expr_or_bindings(js_ast::L_COMMA, &errors)
        if is_spread {
            item = js_ast::Expr { loc: item_loc, data: &js_ast::ESpread { value: item } }
        }
        if p.options.ts.parse and (p.lexer.token == js_lexer::T_COLON) {
            type_colon_range = p.lexer.range()
            p.lexer.next()
            p.skip_type_script_type(js_ast::L_LOWEST)
        }
        if p.options.ts.parse and (p.lexer.token == js_lexer::T_EQUALS) and (p.lexer.loc() != p.forbid_suffix_after_as_loc) {
            p.lexer.next()
            item = js_ast::assign(item, p.parse_expr(js_ast::L_COMMA))
        }
        items = items.appending(item)
        if p.lexer.token != js_lexer::T_COMMA {
            break
        }
        if is_spread {
            comma_after_spread = p.lexer.loc()
        }
        p.lexer.next()
    }
    p.lexer.expect(js_lexer::T_CLOSE_PAREN)
    p.allow_in = old_allow_in
    p.fn_or_arrow_data_parse = old_fn_or_arrow_data
    if (p.lexer.token == js_lexer::T_EQUALS_GREATER_THAN) or opts.force_arrow_fn or (p.options.ts.parse and (p.lexer.token == js_lexer::T_COLON)) {
        if level > js_ast::L_ASSIGN {
            p.lexer.unexpected()
        }
        let mutable invalid_log: InvalidLog = InvalidLog {}
        let mutable args = ([js_ast::Arg])::with_length(0)
        if is_async {
            p.mark_async_fn(opts.async_range, false)
        }
        for item_1 in items {
            let mutable is_spread_1 = false
            {
                let (spread, ok) = try_as<&js_ast::ESpread>(item_1.data)
                if ok {
                    item_1 = spread.value
                    is_spread_1 = true
                }
            }
            let (binding, initializer_or_nil, log) = p.convert_expr_to_binding_and_initializer(item_1, invalid_log, is_spread_1)
            invalid_log = log
            args = args.appending(js_ast::Arg { binding: binding, default_or_nil: initializer_or_nil })
        }
        if (p.lexer.token == js_lexer::T_EQUALS_GREATER_THAN) or ((invalid_log.invalid_tokens.length() == 0) and p.try_skip_type_script_arrow_return_type_with_backtracking()) or opts.force_arrow_fn {
            if comma_after_spread.start != 0 {
                p.log.add_error(&p.tracker, logger::Range { loc: comma_after_spread, len: 1 }, "Unexpected \",\" after rest pattern")
            }
            p.log_arrow_arg_errors(&arrow_arg_errors)
            p.log_deferred_arrow_arg_errors(&errors)
            if invalid_log.invalid_tokens.length() > 0 {
                for token in invalid_log.invalid_tokens {
                    p.log.add_error(&p.tracker, token, "Invalid binding pattern")
                }
                panic(js_lexer::LexerPanic {})
            }
            for entry in invalid_log.syntax_features {
                p.mark_syntax_feature(entry.feature, entry.token)
            }
            let mutable await = ALLOW_IDENT
            if is_async {
                await = ALLOW_EXPR
            }
            let mutable arrow = p.parse_arrow_body(args, FnOrArrowDataParse { needs_async_loc: loc, await: await })
            arrow.is_async = is_async
            arrow.has_rest_arg = spread_range.len > 0
            p.pop_scope()
            return js_ast::Expr { loc: loc, data: arrow }
        }
    }
    p.pop_and_flatten_scope(scope_index)
    if type_colon_range.len > 0 {
        p.log.add_error(&p.tracker, type_colon_range, "Unexpected \":\"")
        panic(js_lexer::LexerPanic {})
    }
    if is_async {
        p.log_expr_errors(&errors)
        let async = js_ast::Expr { loc: loc, data: &js_ast::EIdentifier { ref: p.store_name_in_ref(js_lexer::MaybeSubstring { string: "async" }) } }
        return js_ast::Expr { loc: loc, data: &js_ast::ECall { target: async, args: items } }
    }
    if items.length() > 0 {
        p.log_expr_errors(&errors)
        if spread_range.len > 0 {
            p.log.add_error(&p.tracker, spread_range, "Unexpected \"...\"")
            panic(js_lexer::LexerPanic {})
        }
        let value = js_ast::join_all_with_comma(items)
        p.mark_expr_as_parenthesized(value, loc, is_async)
        return value
    }
    p.lexer.expected(js_lexer::T_EQUALS_GREATER_THAN)
    return js_ast::Expr {}
}

struct InvalidLog {
    invalid_tokens: [logger::Range],
    syntax_features: [SyntaxFeature],
}

struct SyntaxFeature {
    feature: compat::JSFeature,
    token: logger::Range,
}

function (p: &Parser).convert_expr_to_binding_and_initializer(mutable expr: js_ast::Expr, mutable invalid_log: InvalidLog, is_spread: boolean) -> (js_ast::Binding, js_ast::Expr, InvalidLog) {
    let mutable initializer_or_nil: js_ast::Expr = js_ast::Expr {}
    {
        let (assign, ok) = try_as<&js_ast::EBinary>(expr.data)
        if ok and (assign.op == js_ast::BIN_OP_ASSIGN) {
            initializer_or_nil = assign.right
            expr = assign.left
        }
    }
    let (binding, _tmp) = p.convert_expr_to_binding(expr, invalid_log)
    invalid_log = _tmp
    if initializer_or_nil.data != nil {
        let equals_range = p.source.range_of_operator_before(initializer_or_nil.loc, "=")
        if is_spread {
            p.log.add_error(&p.tracker, equals_range, "A rest argument cannot have a default initializer")
        } else {
            invalid_log.syntax_features = invalid_log.syntax_features.appending(SyntaxFeature { feature: compat::DEFAULT_ARGUMENT, token: equals_range })
        }
    }
    return (binding, initializer_or_nil, invalid_log)
}

// Note: do not write to "p.log" in this function. Any errors due to conversion
// from expression to binding should be written to "invalidLog" instead. That
// way we can potentially keep this as an expression if it turns out it's not
// needed as a binding after all.
function (p: &Parser).convert_expr_to_binding(expr: js_ast::Expr, mutable invalid_log: InvalidLog) -> (js_ast::Binding, InvalidLog) {
    when expr.data is {
        &js_ast::EMissing => {
            return (js_ast::Binding { loc: expr.loc, data: js_ast::b_missing_shared }, invalid_log)
        }
        &js_ast::EIdentifier as e => {
            return (js_ast::Binding { loc: expr.loc, data: &js_ast::BIdentifier { ref: e.ref } }, invalid_log)
        }
        &js_ast::EArray as e => {
            if e.comma_after_spread.start != 0 {
                invalid_log.invalid_tokens = invalid_log.invalid_tokens.appending(logger::Range { loc: e.comma_after_spread, len: 1 })
            }
            invalid_log.syntax_features = invalid_log.syntax_features.appending(SyntaxFeature { feature: compat::DESTRUCTURING, token: p.source.range_of_operator_after(expr.loc, "[") })
            let mutable items = ([js_ast::ArrayBinding])::with_length(0)
            let mutable is_spread = false
            for item in e.items {
                {
                    let (i, ok) = try_as<&js_ast::ESpread>(item.data)
                    if ok {
                        is_spread = true
                        item = i.value
                        {
                            let (_, ok_1) = try_as<&js_ast::EIdentifier>(item.data)
                            if not ok_1 {
                                p.mark_syntax_feature(compat::NESTED_REST_BINDING, p.source.range_of_operator_after(item.loc, "["))
                            }
                        }
                    }
                }
                let (binding, mutable initializer_or_nil, log) = p.convert_expr_to_binding_and_initializer(item, invalid_log, is_spread)
                invalid_log = log
                items = items.appending(js_ast::ArrayBinding { binding: binding, default_value_or_nil: initializer_or_nil, loc: item.loc })
            }
            return (js_ast::Binding { loc: expr.loc, data: &js_ast::BArray { items: items, has_spread: is_spread, is_single_line: e.is_single_line, close_bracket_loc: e.close_bracket_loc } }, invalid_log)
        }
        &js_ast::EObject as e => {
            if e.comma_after_spread.start != 0 {
                invalid_log.invalid_tokens = invalid_log.invalid_tokens.appending(logger::Range { loc: e.comma_after_spread, len: 1 })
            }
            invalid_log.syntax_features = invalid_log.syntax_features.appending(SyntaxFeature { feature: compat::DESTRUCTURING, token: p.source.range_of_operator_after(expr.loc, "{") })
            let mutable properties = ([js_ast::PropertyBinding])::with_length(0)
            for property in e.properties {
                if property.flags.has(js_ast::PROPERTY_IS_METHOD) or (property.kind == js_ast::PROPERTY_GET) or (property.kind == js_ast::PROPERTY_SET) {
                    invalid_log.invalid_tokens = invalid_log.invalid_tokens.appending(js_lexer::range_of_identifier(p.source, property.key.loc))
                    continue
                }
                let (binding_1, mutable initializer_or_nil_1, log_1) = p.convert_expr_to_binding_and_initializer(property.value_or_nil, invalid_log, false)
                invalid_log = log_1
                if initializer_or_nil_1.data == nil {
                    initializer_or_nil_1 = property.initializer_or_nil
                }
                properties = properties.appending(js_ast::PropertyBinding { loc: property.loc, is_spread: property.kind == js_ast::PROPERTY_SPREAD, is_computed: property.flags.has(js_ast::PROPERTY_IS_COMPUTED), key: property.key, value: binding_1, default_value_or_nil: initializer_or_nil_1 })
            }
            return (js_ast::Binding { loc: expr.loc, data: &js_ast::BObject { properties: properties, is_single_line: e.is_single_line, close_brace_loc: e.close_brace_loc } }, invalid_log)
        }
        _ => {
            invalid_log.invalid_tokens = invalid_log.invalid_tokens.appending(logger::Range { loc: expr.loc })
            return (js_ast::Binding {}, invalid_log)
        }
    }
}

function (mutable p: &Parser).save_expr_comments_here() -> logger::Loc {
    let loc = p.lexer.loc()
    if (p.expr_comments != nil) and (p.lexer.comments_before_token.length() > 0) {
        let mutable comments = ([string])::with_length(p.lexer.comments_before_token.length())
        for (i, comment) in p.lexer.comments_before_token {
            comments[i] = p.source.comment_text_without_indent(comment)
        }
        p.expr_comments[loc] = comments
        p.lexer.comments_before_token = p.lexer.comments_before_token[0..]
    }
    return loc
}

type ExprFlag = uint8

const EXPR_FLAG_DECORATOR: ExprFlag = 1 << 0
const EXPR_FLAG_FOR_LOOP_INIT: ExprFlag = 1 << 1
const EXPR_FLAG_FOR_AWAIT_LOOP_INIT: ExprFlag = 1 << 2

function (mutable p: &Parser).parse_prefix(level: js_ast::L, mutable errors: &DeferredErrors, flags: ExprFlag) -> js_ast::Expr {
    let loc = p.save_expr_comments_here()
    when p.lexer.token is {
        js_lexer::T_SUPER => {
            let super_range = p.lexer.range()
            p.lexer.next()
            when p.lexer.token is {
                js_lexer::T_OPEN_PAREN => {
                    if (level < js_ast::L_CALL) and p.fn_or_arrow_data_parse.allow_super_call {
                        return js_ast::Expr { loc: loc, data: js_ast::e_super_shared }
                    }
                }
                js_lexer::T_DOT | js_lexer::T_OPEN_BRACKET => {
                    if p.fn_or_arrow_data_parse.allow_super_property {
                        return js_ast::Expr { loc: loc, data: js_ast::e_super_shared }
                    }
                }
            }
            p.log.add_error(&p.tracker, super_range, "Unexpected \"super\"")
            return js_ast::Expr { loc: loc, data: js_ast::e_super_shared }
        }
        js_lexer::T_OPEN_PAREN => {
            if errors != nil {
                errors.invalid_parens = errors.invalid_parens.appending(p.lexer.range())
            }
            p.lexer.next()
            if level > js_ast::L_ASSIGN {
                let old_allow_in = p.allow_in
                p.allow_in = true
                let value = p.parse_expr(js_ast::L_LOWEST)
                p.mark_expr_as_parenthesized(value, loc, false)
                p.lexer.expect(js_lexer::T_CLOSE_PAREN)
                p.allow_in = old_allow_in
                return value
            }
            let value_1 = p.parse_paren_expr(loc, level, ParenExprOpts {})
            return value_1
        }
        js_lexer::T_FALSE => {
            p.lexer.next()
            return js_ast::Expr { loc: loc, data: &js_ast::EBoolean { value: false } }
        }
        js_lexer::T_TRUE => {
            p.lexer.next()
            return js_ast::Expr { loc: loc, data: &js_ast::EBoolean { value: true } }
        }
        js_lexer::T_NULL => {
            p.lexer.next()
            return js_ast::Expr { loc: loc, data: js_ast::e_null_shared }
        }
        js_lexer::T_THIS => {
            if p.fn_or_arrow_data_parse.is_this_disallowed {
                p.log.add_error(&p.tracker, p.lexer.range(), "Cannot use \"this\" here:")
            }
            p.lexer.next()
            return js_ast::Expr { loc: loc, data: js_ast::e_this_shared }
        }
        js_lexer::T_PRIVATE_IDENTIFIER => {
            if not p.allow_private_identifiers or not p.allow_in or (level >= js_ast::L_COMPARE) {
                p.lexer.unexpected()
            }
            let name = p.lexer.identifier
            p.lexer.next()
            if p.lexer.token != js_lexer::T_IN {
                p.lexer.expected(js_lexer::T_IN)
            }
            if p.options.unsupported_js_features.has(compat::CLASS_PRIVATE_BRAND_CHECK) {
                if p.class_private_brand_checks_to_lower == nil {
                    p.class_private_brand_checks_to_lower = ({string: boolean})::new()
                }
                p.class_private_brand_checks_to_lower[name.string] = true
            }
            return js_ast::Expr { loc: loc, data: &js_ast::EPrivateIdentifier { ref: p.store_name_in_ref(name) } }
        }
        js_lexer::T_IDENTIFIER => {
            let name_1 = p.lexer.identifier
            let name_range = p.lexer.range()
            let raw = p.lexer.raw()
            p.lexer.next()
            when name_1.string is {
                "async" => {
                    if raw == "async" {
                        return p.parse_async_prefix_expr(name_range, level, flags)
                    }
                }
                "await" => {
                    when p.fn_or_arrow_data_parse.await is {
                        FORBID_ALL => {
                            p.log.add_error(&p.tracker, name_range, "The keyword \"await\" cannot be used here:")
                        }
                        ALLOW_EXPR => {
                            if raw != "await" {
                                p.log.add_error(&p.tracker, name_range, "The keyword \"await\" cannot be escaped")
                            } else {
                                if p.fn_or_arrow_data_parse.is_top_level {
                                    p.top_level_await_keyword = name_range
                                }
                                if p.fn_or_arrow_data_parse.arrow_arg_errors != nil {
                                    p.fn_or_arrow_data_parse.arrow_arg_errors.invalid_expr_await = name_range
                                }
                                let value_2 = p.parse_expr(js_ast::L_PREFIX)
                                if p.lexer.token == js_lexer::T_ASTERISK_ASTERISK {
                                    p.lexer.unexpected()
                                }
                                return js_ast::Expr { loc: loc, data: &js_ast::EAwait { value: value_2 } }
                            }
                        }
                        ALLOW_IDENT => {
                            p.lexer.prev_token_was_await_keyword = true
                            p.lexer.await_keyword_loc = loc
                            p.lexer.fn_or_arrow_start_loc = p.fn_or_arrow_data_parse.needs_async_loc
                        }
                    }
                }
                "yield" => {
                    when p.fn_or_arrow_data_parse.yield is {
                        FORBID_ALL => {
                            p.log.add_error(&p.tracker, name_range, "The keyword \"yield\" cannot be used here:")
                        }
                        ALLOW_EXPR => {
                            if raw != "yield" {
                                p.log.add_error(&p.tracker, name_range, "The keyword \"yield\" cannot be escaped")
                            } else {
                                if level > js_ast::L_ASSIGN {
                                    p.log.add_error(&p.tracker, name_range, "Cannot use a \"yield\" expression here without parentheses:")
                                }
                                if p.fn_or_arrow_data_parse.arrow_arg_errors != nil {
                                    p.fn_or_arrow_data_parse.arrow_arg_errors.invalid_expr_yield = name_range
                                }
                                return p.parse_yield_expr(loc)
                            }
                        }
                        ALLOW_IDENT => {
                            if not p.lexer.has_newline_before {
                                when p.lexer.token is {
                                    js_lexer::T_NULL | js_lexer::T_IDENTIFIER | js_lexer::T_FALSE | js_lexer::T_TRUE | js_lexer::T_NUMERIC_LITERAL | js_lexer::T_BIG_INTEGER_LITERAL | js_lexer::T_STRING_LITERAL => {
                                        p.log.add_error(&p.tracker, name_range, "Cannot use \"yield\" outside a generator function")
                                        return p.parse_yield_expr(loc)
                                    }
                                }
                            }
                        }
                    }
                }
            }
            if (p.lexer.token == js_lexer::T_EQUALS_GREATER_THAN) and (level <= js_ast::L_ASSIGN) {
                let ref = p.store_name_in_ref(name_1)
                let arg = js_ast::Arg { binding: js_ast::Binding { loc: loc, data: &js_ast::BIdentifier { ref: ref } } }
                p.push_scope_for_parse_pass(js_ast::SCOPE_FUNCTION_ARGS, loc)
                defer p.pop_scope()
                return js_ast::Expr { loc: loc, data: p.parse_arrow_body(([js_ast::Arg]) { arg }, FnOrArrowDataParse { needs_async_loc: loc }) }
            }
            let ref_1 = p.store_name_in_ref(name_1)
            return js_ast::Expr { loc: loc, data: &js_ast::EIdentifier { ref: ref_1 } }
        }
        js_lexer::T_STRING_LITERAL | js_lexer::T_NO_SUBSTITUTION_TEMPLATE_LITERAL => {
            return p.parse_string_literal()
        }
        js_lexer::T_TEMPLATE_HEAD => {
            let mutable legacy_octal_loc: logger::Loc = logger::Loc {}
            let head_loc = p.lexer.loc()
            let head = p.lexer.string_literal()
            if p.lexer.legacy_octal_loc.start > loc.start {
                legacy_octal_loc = p.lexer.legacy_octal_loc
            }
            let (parts, tail_legacy_octal_loc) = p.parse_template_parts(false)
            if tail_legacy_octal_loc.start > 0 {
                legacy_octal_loc = tail_legacy_octal_loc
            }
            return js_ast::Expr { loc: loc, data: &js_ast::ETemplate { head_loc: head_loc, head_cooked: head, parts: parts, legacy_octal_loc: legacy_octal_loc } }
        }
        js_lexer::T_NUMERIC_LITERAL => {
            let value_3 = js_ast::Expr { loc: loc, data: &js_ast::ENumber { value: p.lexer.number } }
            p.check_for_legacy_octal_literal(value_3.data)
            p.lexer.next()
            return value_3
        }
        js_lexer::T_BIG_INTEGER_LITERAL => {
            let value_4 = p.lexer.identifier
            p.mark_syntax_feature(compat::BIGINT, p.lexer.range())
            p.lexer.next()
            return js_ast::Expr { loc: loc, data: &js_ast::EBigInt { value: value_4.string } }
        }
        js_lexer::T_SLASH | js_lexer::T_SLASH_EQUALS => {
            p.lexer.scan_reg_exp()
            let value_5 = p.lexer.raw()
            p.lexer.next()
            return js_ast::Expr { loc: loc, data: &js_ast::ERegExp { value: value_5 } }
        }
        js_lexer::T_VOID => {
            p.lexer.next()
            let value_6 = p.parse_expr(js_ast::L_PREFIX)
            if p.lexer.token == js_lexer::T_ASTERISK_ASTERISK {
                p.lexer.unexpected()
            }
            return js_ast::Expr { loc: loc, data: &js_ast::EUnary { op: js_ast::UN_OP_VOID, value: value_6 } }
        }
        js_lexer::T_TYPEOF => {
            p.lexer.next()
            let value_7 = p.parse_expr(js_ast::L_PREFIX)
            if p.lexer.token == js_lexer::T_ASTERISK_ASTERISK {
                p.lexer.unexpected()
            }
            let (_, value_is_identifier) = try_as<&js_ast::EIdentifier>(value_7.data)
            return js_ast::Expr { loc: loc, data: &js_ast::EUnary { op: js_ast::UN_OP_TYPEOF, value: value_7, was_originally_typeof_identifier: value_is_identifier } }
        }
        js_lexer::T_DELETE => {
            p.lexer.next()
            let value_8 = p.parse_expr(js_ast::L_PREFIX)
            if p.lexer.token == js_lexer::T_ASTERISK_ASTERISK {
                p.lexer.unexpected()
            }
            {
                let (index, ok) = try_as<&js_ast::EIndex>(value_8.data)
                if ok {
                    {
                        let (private_, ok_1) = try_as<&js_ast::EPrivateIdentifier>(index.index.data)
                        if ok_1 {
                            let name_2 = p.load_name_from_ref(private_.ref)
                            let r = logger::Range { loc: index.index.loc, len: (name_2.length() as int32) }
                            p.log.add_error(&p.tracker, r, fmt::sprintf("Deleting the private name %q is forbidden", name_2))
                        }
                    }
                }
            }
            let (_, value_is_identifier_1) = try_as<&js_ast::EIdentifier>(value_8.data)
            return js_ast::Expr { loc: loc, data: &js_ast::EUnary { op: js_ast::UN_OP_DELETE, value: value_8, was_originally_delete_of_identifier_or_property_access: value_is_identifier_1 or js_ast::is_property_access(value_8) } }
        }
        js_lexer::T_PLUS => {
            p.lexer.next()
            let value_9 = p.parse_expr(js_ast::L_PREFIX)
            if p.lexer.token == js_lexer::T_ASTERISK_ASTERISK {
                p.lexer.unexpected()
            }
            return js_ast::Expr { loc: loc, data: &js_ast::EUnary { op: js_ast::UN_OP_POS, value: value_9 } }
        }
        js_lexer::T_MINUS => {
            p.lexer.next()
            let value_10 = p.parse_expr(js_ast::L_PREFIX)
            if p.lexer.token == js_lexer::T_ASTERISK_ASTERISK {
                p.lexer.unexpected()
            }
            return js_ast::Expr { loc: loc, data: &js_ast::EUnary { op: js_ast::UN_OP_NEG, value: value_10 } }
        }
        js_lexer::T_TILDE => {
            p.lexer.next()
            let value_11 = p.parse_expr(js_ast::L_PREFIX)
            if p.lexer.token == js_lexer::T_ASTERISK_ASTERISK {
                p.lexer.unexpected()
            }
            return js_ast::Expr { loc: loc, data: &js_ast::EUnary { op: js_ast::UN_OP_CPL, value: value_11 } }
        }
        js_lexer::T_EXCLAMATION => {
            p.lexer.next()
            let value_12 = p.parse_expr(js_ast::L_PREFIX)
            if p.lexer.token == js_lexer::T_ASTERISK_ASTERISK {
                p.lexer.unexpected()
            }
            return js_ast::Expr { loc: loc, data: &js_ast::EUnary { op: js_ast::UN_OP_NOT, value: value_12 } }
        }
        js_lexer::T_MINUS_MINUS => {
            p.lexer.next()
            return js_ast::Expr { loc: loc, data: &js_ast::EUnary { op: js_ast::UN_OP_PRE_DEC, value: p.parse_expr(js_ast::L_PREFIX) } }
        }
        js_lexer::T_PLUS_PLUS => {
            p.lexer.next()
            return js_ast::Expr { loc: loc, data: &js_ast::EUnary { op: js_ast::UN_OP_PRE_INC, value: p.parse_expr(js_ast::L_PREFIX) } }
        }
        js_lexer::T_FUNCTION => {
            return p.parse_fn_expr(loc, false, logger::Range {})
        }
        js_lexer::T_CLASS => {
            return p.parse_class_expr(loc, nil)
        }
        js_lexer::T_AT => {
            let scope_index = p.scopes_in_order.length()
            let decorators = p.parse_decorators(p.current_scope, logger::Range {}, DECORATOR_BEFORE_CLASS_EXPR)
            if (p.lexer.token != js_lexer::T_CLASS) and (p.lexer.token != js_lexer::T_EXPORT) {
                p.log_decorator_without_following_class_error(loc, scope_index)
            }
            return p.parse_class_expr(loc, decorators)
        }
        js_lexer::T_NEW => {
            p.lexer.next()
            if p.lexer.token == js_lexer::T_DOT {
                p.lexer.next()
                if (p.lexer.token != js_lexer::T_IDENTIFIER) or (p.lexer.raw() != "target") {
                    p.lexer.unexpected()
                }
                let r_1 = logger::Range { loc: loc, len: p.lexer.range().end() - loc.start }
                p.mark_syntax_feature(compat::NEW_TARGET, r_1)
                p.lexer.next()
                return js_ast::Expr { loc: loc, data: &js_ast::ENewTarget { range: r_1 } }
            }
            let target = p.parse_expr_with_flags(js_ast::L_MEMBER, flags)
            let mutable args = ([js_ast::Expr])::with_length(0)
            let mutable close_paren_loc: logger::Loc = logger::Loc {}
            let mutable is_multi_line: boolean = false
            if p.lexer.token == js_lexer::T_OPEN_PAREN {
                (args, close_paren_loc, is_multi_line) = p.parse_call_args()
            }
            return js_ast::Expr { loc: loc, data: &js_ast::ENew { target: target, args: args, close_paren_loc: close_paren_loc, is_multi_line: is_multi_line } }
        }
        js_lexer::T_OPEN_BRACKET => {
            p.lexer.next()
            let mutable is_single_line = not p.lexer.has_newline_before
            let mutable items = ([js_ast::Expr])::with_length(0)
            let self_errors = DeferredErrors {}
            let mutable comma_after_spread = logger::Loc {}
            let old_allow_in_1 = p.allow_in
            p.allow_in = true
            while p.lexer.token != js_lexer::T_CLOSE_BRACKET {
                when p.lexer.token is {
                    js_lexer::T_COMMA => {
                        items = items.appending(js_ast::Expr { loc: p.lexer.loc(), data: js_ast::e_missing_shared })
                    }
                    js_lexer::T_DOT_DOT_DOT => {
                        if errors != nil {
                            errors.array_spread_feature = p.lexer.range()
                        } else {
                            p.mark_syntax_feature(compat::ARRAY_SPREAD, p.lexer.range())
                        }
                        let dots_loc = p.save_expr_comments_here()
                        p.lexer.next()
                        let item = p.parse_expr_or_bindings(js_ast::L_COMMA, &self_errors)
                        items = items.appending(js_ast::Expr { loc: dots_loc, data: &js_ast::ESpread { value: item } })
                        if p.lexer.token == js_lexer::T_COMMA {
                            comma_after_spread = p.lexer.loc()
                        }
                    }
                    _ => {
                        let item_1 = p.parse_expr_or_bindings(js_ast::L_COMMA, &self_errors)
                        items = items.appending(item_1)
                    }
                }
                if p.lexer.token != js_lexer::T_COMMA {
                    break
                }
                if p.lexer.has_newline_before {
                    is_single_line = false
                }
                p.lexer.next()
                if p.lexer.has_newline_before {
                    is_single_line = false
                }
            }
            if p.lexer.has_newline_before {
                is_single_line = false
            }
            let close_bracket_loc = p.save_expr_comments_here()
            p.lexer.expect(js_lexer::T_CLOSE_BRACKET)
            p.allow_in = old_allow_in_1
            if p.will_need_binding_pattern() {
            } else if errors == nil {
                p.log_expr_errors(&self_errors)
            } else {
                self_errors.merge_into(errors)
            }
            return js_ast::Expr { loc: loc, data: &js_ast::EArray { items: items, comma_after_spread: comma_after_spread, is_single_line: is_single_line, close_bracket_loc: close_bracket_loc } }
        }
        js_lexer::T_OPEN_BRACE => {
            p.lexer.next()
            let mutable is_single_line_1 = not p.lexer.has_newline_before
            let mutable properties = ([js_ast::Property])::with_length(0)
            let self_errors_1 = DeferredErrors {}
            let mutable comma_after_spread_1 = logger::Loc {}
            let old_allow_in_2 = p.allow_in
            p.allow_in = true
            while p.lexer.token != js_lexer::T_CLOSE_BRACE {
                if p.lexer.token == js_lexer::T_DOT_DOT_DOT {
                    let dot_loc = p.save_expr_comments_here()
                    p.lexer.next()
                    let value_13 = p.parse_expr_or_bindings(js_ast::L_COMMA, &self_errors_1)
                    properties = properties.appending(js_ast::Property { kind: js_ast::PROPERTY_SPREAD, loc: dot_loc, value_or_nil: value_13 })
                    if p.lexer.token == js_lexer::T_COMMA {
                        comma_after_spread_1 = p.lexer.loc()
                    }
                } else {
                    {
                        let (property, ok_2) = p.parse_property(p.save_expr_comments_here(), js_ast::PROPERTY_NORMAL, PropertyOpts {}, &self_errors_1)
                        if ok_2 {
                            properties = properties.appending(property)
                        }
                    }
                }
                if p.lexer.token != js_lexer::T_COMMA {
                    break
                }
                if p.lexer.has_newline_before {
                    is_single_line_1 = false
                }
                p.lexer.next()
                if p.lexer.has_newline_before {
                    is_single_line_1 = false
                }
            }
            if p.lexer.has_newline_before {
                is_single_line_1 = false
            }
            let close_brace_loc = p.save_expr_comments_here()
            p.lexer.expect(js_lexer::T_CLOSE_BRACE)
            p.allow_in = old_allow_in_2
            if p.will_need_binding_pattern() {
            } else if errors == nil {
                p.log_expr_errors(&self_errors_1)
            } else {
                self_errors_1.merge_into(errors)
            }
            return js_ast::Expr { loc: loc, data: &js_ast::EObject { properties: properties, comma_after_spread: comma_after_spread_1, is_single_line: is_single_line_1, close_brace_loc: close_brace_loc } }
        }
        js_lexer::T_LESS_THAN => {
            if p.options.ts.parse and p.options.jsx.parse and p.is_ts_arrow_fn_jsx() {
                p.skip_type_script_type_parameters(ALLOW_CONST_MODIFIER)
                p.lexer.expect(js_lexer::T_OPEN_PAREN)
                return p.parse_paren_expr(loc, level, ParenExprOpts { force_arrow_fn: true })
            }
            if not p.options.jsx.parse and not p.options.ts.parse {
                let mutable how: string = ""
                when logger::api is {
                    logger::CLIAPI => {
                        how = " You can use \"--loader:.js=jsx\" to do that."
                    }
                    logger::JSAPI => {
                        how = " You can use \"loader: { '.js': 'jsx' }\" to do that."
                    }
                    logger::GO_API => {
                        how = " You can use 'Loader: map[string]api.Loader{\".js\": api.LoaderJSX}' to do that."
                    }
                }
                p.log.add_error_with_notes(&p.tracker, p.lexer.range(), "The JSX syntax extension is not currently enabled", ([logger::MsgData]) { logger::MsgData { text: "The esbuild loader for this file is currently set to \"js\" but it must be set to \"jsx\" to be able to parse JSX syntax." + how } })
                p.options.jsx.parse = true
            }
            if p.options.jsx.parse {
                p.lexer.next_inside_jsx_element()
                let element = p.parse_jsx_element(loc)
                p.lexer.next()
                return element
            }
            if p.options.ts.parse {
                if p.options.ts.no_ambiguous_less_than and not p.is_ts_arrow_fn_jsx() {
                    p.log.add_error(&p.tracker, p.lexer.range(), "This syntax is not allowed in files with the \".mts\" or \".cts\" extension")
                }
                {
                    let result = p.try_skip_type_script_type_parameters_then_open_paren_with_backtracking()
                    if result != DID_NOT_SKIP_ANYTHING {
                        p.lexer.expect(js_lexer::T_OPEN_PAREN)
                        return p.parse_paren_expr(loc, level, ParenExprOpts { force_arrow_fn: result == DEFINITELY_TYPE_PARAMETERS })
                    }
                }
                p.lexer.next()
                p.skip_type_script_type(js_ast::L_LOWEST)
                p.lexer.expect_greater_than(false)
                let value_14 = p.parse_prefix(level, errors, flags)
                return value_14
            }
            p.lexer.unexpected()
            return js_ast::Expr {}
        }
        js_lexer::T_IMPORT => {
            p.lexer.next()
            return p.parse_import_expr(loc, level)
        }
        _ => {
            p.lexer.unexpected()
            return js_ast::Expr {}
        }
    }
}

function (p: &Parser).parse_yield_expr(loc: logger::Loc) -> js_ast::Expr {
    let is_star = p.lexer.token == js_lexer::T_ASTERISK
    if is_star {
        if p.lexer.has_newline_before {
            p.lexer.unexpected()
        }
        p.lexer.next()
    }
    let mutable value_or_nil: js_ast::Expr = js_ast::Expr {}
    when p.lexer.token is {
        js_lexer::T_CLOSE_BRACE | js_lexer::T_CLOSE_BRACKET | js_lexer::T_CLOSE_PAREN | js_lexer::T_COLON | js_lexer::T_COMMA | js_lexer::T_SEMICOLON => {
        }
        _ => {
            if is_star or not p.lexer.has_newline_before {
                value_or_nil = p.parse_expr(js_ast::L_YIELD)
            }
        }
    }
    return js_ast::Expr { loc: loc, data: &js_ast::EYield { value_or_nil: value_or_nil, is_star: is_star } }
}

function (p: &Parser).will_need_binding_pattern() -> boolean {
    when p.lexer.token is {
        js_lexer::T_EQUALS => {
            return true
        }
        js_lexer::T_IN => {
            return not p.allow_in
        }
        js_lexer::T_IDENTIFIER => {
            return not p.allow_in and p.lexer.is_contextual_keyword("of")
        }
        _ => {
            return false
        }
    }
}

// Note: The caller has already parsed the "import" keyword
function (mutable p: &Parser).parse_import_expr(loc: logger::Loc, level: js_ast::L) -> js_ast::Expr {
    if p.lexer.token == js_lexer::T_DOT {
        p.lexer.next()
        if not p.lexer.is_contextual_keyword("meta") {
            p.lexer.expected_string("\"meta\"")
        }
        p.esm_import_meta = logger::Range { loc: loc, len: p.lexer.range().end() - loc.start }
        p.lexer.next()
        return js_ast::Expr { loc: loc, data: &js_ast::EImportMeta { range_len: p.esm_import_meta.len } }
    }
    if level > js_ast::L_CALL {
        let r = js_lexer::range_of_identifier(p.source, loc)
        p.log.add_error(&p.tracker, r, "Cannot use an \"import\" expression here without parentheses:")
    }
    let old_allow_in = p.allow_in
    p.allow_in = true
    p.lexer.expect(js_lexer::T_OPEN_PAREN)
    let value = p.parse_expr(js_ast::L_COMMA)
    let mutable options_or_nil: js_ast::Expr = js_ast::Expr {}
    if p.lexer.token == js_lexer::T_COMMA {
        p.lexer.next()
        if p.lexer.token != js_lexer::T_CLOSE_PAREN {
            options_or_nil = p.parse_expr(js_ast::L_COMMA)
            if p.lexer.token == js_lexer::T_COMMA {
                p.lexer.next()
            }
        }
    }
    let close_paren_loc = p.save_expr_comments_here()
    p.lexer.expect(js_lexer::T_CLOSE_PAREN)
    p.allow_in = old_allow_in
    return js_ast::Expr { loc: loc, data: &js_ast::EImportCall { expr: value, options_or_nil: options_or_nil, close_paren_loc: close_paren_loc } }
}

function (p: &Parser).parse_expr_or_bindings(level: js_ast::L, errors: &DeferredErrors) -> js_ast::Expr {
    return p.parse_expr_common(level, errors, 0)
}

function (p: &Parser).parse_expr(level: js_ast::L) -> js_ast::Expr {
    return p.parse_expr_common(level, nil, 0)
}

function (p: &Parser).parse_expr_with_flags(level: js_ast::L, flags: ExprFlag) -> js_ast::Expr {
    return p.parse_expr_common(level, nil, flags)
}

function (p: &Parser).parse_expr_common(level: js_ast::L, errors: &DeferredErrors, flags: ExprFlag) -> js_ast::Expr {
    let had_pure_comment_before = p.lexer.has_pure_comment_before and not p.options.ignore_dce_annotations
    let mutable expr = p.parse_prefix(level, errors, flags)
    if had_pure_comment_before and (level < js_ast::L_CALL) {
        expr = p.parse_suffix(expr, js_ast::L_CALL - 1, errors, flags)
        when expr.data is {
            &js_ast::ECall as e => {
                e.can_be_unwrapped_if_unused = true
            }
            &js_ast::ENew as e => {
                e.can_be_unwrapped_if_unused = true
            }
        }
    }
    return p.parse_suffix(expr, level, errors, flags)
}

function (mutable p: &Parser).parse_suffix(mutable left: js_ast::Expr, level: js_ast::L, mutable errors: &DeferredErrors, flags: ExprFlag) -> js_ast::Expr {
    let mutable optional_chain = js_ast::OPTIONAL_CHAIN_NONE
    loop {
        if p.lexer.loc() == p.after_arrow_body_loc {
            loop {
                when p.lexer.token is {
                    js_lexer::T_COMMA => {
                        if level >= js_ast::L_COMMA {
                            return left
                        }
                        p.lexer.next()
                        left = js_ast::Expr { loc: left.loc, data: &js_ast::EBinary { op: js_ast::BIN_OP_COMMA, left: left, right: p.parse_expr(js_ast::L_COMMA) } }
                    }
                    _ => {
                        return left
                    }
                }
            }
        }
        if p.lexer.loc() == p.forbid_suffix_after_as_loc {
            return left
        }
        let old_optional_chain = optional_chain
        optional_chain = js_ast::OPTIONAL_CHAIN_NONE
        when p.lexer.token is {
            js_lexer::T_DOT => {
                p.lexer.next()
                if (p.lexer.token == js_lexer::T_PRIVATE_IDENTIFIER) and p.allow_private_identifiers {
                    {
                        let (_, ok) = try_as<&js_ast::ESuper>(left.data)
                        if ok {
                            p.lexer.expected(js_lexer::T_IDENTIFIER)
                        }
                    }
                    let name = p.lexer.identifier
                    let name_loc = p.lexer.loc()
                    p.lexer.next()
                    let ref = p.store_name_in_ref(name)
                    left = js_ast::Expr { loc: left.loc, data: &js_ast::EIndex { target: left, index: js_ast::Expr { loc: name_loc, data: &js_ast::EPrivateIdentifier { ref: ref } }, optional_chain: old_optional_chain } }
                } else {
                    if not p.lexer.is_identifier_or_keyword() {
                        p.lexer.expect(js_lexer::T_IDENTIFIER)
                    }
                    let name_1 = p.lexer.identifier
                    let name_loc_1 = p.lexer.loc()
                    p.lexer.next()
                    left = js_ast::Expr { loc: left.loc, data: p.dot_or_mangled_prop_parse(left, name_1, name_loc_1, old_optional_chain, WAS_ORIGINALLY_DOT) }
                }
                optional_chain = old_optional_chain
            }
            js_lexer::T_QUESTION_DOT => {
                p.lexer.next()
                let mutable optional_start = js_ast::OPTIONAL_CHAIN_START
                if p.options.minify_syntax {
                    {
                        let (is_null_or_undefined, _, ok_1) = js_ast::to_null_or_undefined_with_side_effects(left.data)
                        if ok_1 and not is_null_or_undefined {
                            optional_start = js_ast::OPTIONAL_CHAIN_NONE
                        }
                    }
                }
                when p.lexer.token is {
                    js_lexer::T_OPEN_BRACKET => {
                        p.lexer.next()
                        let old_allow_in = p.allow_in
                        p.allow_in = true
                        let index = p.parse_expr(js_ast::L_LOWEST)
                        p.allow_in = old_allow_in
                        let close_bracket_loc = p.save_expr_comments_here()
                        p.lexer.expect(js_lexer::T_CLOSE_BRACKET)
                        left = js_ast::Expr { loc: left.loc, data: &js_ast::EIndex { target: left, index: index, optional_chain: optional_start, close_bracket_loc: close_bracket_loc } }
                    }
                    js_lexer::T_OPEN_PAREN => {
                        if level >= js_ast::L_CALL {
                            return left
                        }
                        let mutable kind = js_ast::NORMAL_CALL
                        if js_ast::is_property_access(left) {
                            kind = js_ast::TARGET_WAS_ORIGINALLY_PROPERTY_ACCESS
                        }
                        let (args, close_paren_loc, is_multi_line) = p.parse_call_args()
                        left = js_ast::Expr { loc: left.loc, data: &js_ast::ECall { target: left, args: args, close_paren_loc: close_paren_loc, optional_chain: optional_start, is_multi_line: is_multi_line, kind: kind } }
                    }
                    js_lexer::T_LESS_THAN | js_lexer::T_LESS_THAN_LESS_THAN => {
                        if not p.options.ts.parse {
                            p.lexer.expected(js_lexer::T_IDENTIFIER)
                        }
                        p.skip_type_script_type_arguments(SkipTypeScriptTypeArgumentsOpts {})
                        if p.lexer.token != js_lexer::T_OPEN_PAREN {
                            p.lexer.expected(js_lexer::T_OPEN_PAREN)
                        }
                        if level >= js_ast::L_CALL {
                            return left
                        }
                        let mutable kind_1 = js_ast::NORMAL_CALL
                        if js_ast::is_property_access(left) {
                            kind_1 = js_ast::TARGET_WAS_ORIGINALLY_PROPERTY_ACCESS
                        }
                        let (args_1, close_paren_loc_1, is_multi_line_1) = p.parse_call_args()
                        left = js_ast::Expr { loc: left.loc, data: &js_ast::ECall { target: left, args: args_1, close_paren_loc: close_paren_loc_1, optional_chain: optional_start, is_multi_line: is_multi_line_1, kind: kind_1 } }
                    }
                    _ => {
                        if (p.lexer.token == js_lexer::T_PRIVATE_IDENTIFIER) and p.allow_private_identifiers {
                            let name_2 = p.lexer.identifier
                            let name_loc_2 = p.lexer.loc()
                            p.lexer.next()
                            let ref_1 = p.store_name_in_ref(name_2)
                            left = js_ast::Expr { loc: left.loc, data: &js_ast::EIndex { target: left, index: js_ast::Expr { loc: name_loc_2, data: &js_ast::EPrivateIdentifier { ref: ref_1 } }, optional_chain: optional_start } }
                        } else {
                            if not p.lexer.is_identifier_or_keyword() {
                                p.lexer.expect(js_lexer::T_IDENTIFIER)
                            }
                            let name_3 = p.lexer.identifier
                            let name_loc_3 = p.lexer.loc()
                            p.lexer.next()
                            left = js_ast::Expr { loc: left.loc, data: p.dot_or_mangled_prop_parse(left, name_3, name_loc_3, optional_start, WAS_ORIGINALLY_DOT) }
                        }
                    }
                }
                if optional_start == js_ast::OPTIONAL_CHAIN_START {
                    optional_chain = js_ast::OPTIONAL_CHAIN_CONTINUE
                }
            }
            js_lexer::T_NO_SUBSTITUTION_TEMPLATE_LITERAL => {
                if old_optional_chain != js_ast::OPTIONAL_CHAIN_NONE {
                    p.log.add_error(&p.tracker, p.lexer.range(), "Template literals cannot have an optional chain as a tag")
                }
                let head_loc = p.lexer.loc()
                let (head_cooked, head_raw) = p.lexer.cooked_and_raw_template_contents()
                p.lexer.next()
                left = js_ast::Expr { loc: left.loc, data: &js_ast::ETemplate { tag_or_nil: left, head_loc: head_loc, head_cooked: head_cooked, head_raw: head_raw, tag_was_originally_property_access: js_ast::is_property_access(left) } }
            }
            js_lexer::T_TEMPLATE_HEAD => {
                if old_optional_chain != js_ast::OPTIONAL_CHAIN_NONE {
                    p.log.add_error(&p.tracker, p.lexer.range(), "Template literals cannot have an optional chain as a tag")
                }
                let head_loc_1 = p.lexer.loc()
                let (head_cooked_1, head_raw_1) = p.lexer.cooked_and_raw_template_contents()
                let (parts, _) = p.parse_template_parts(true)
                left = js_ast::Expr { loc: left.loc, data: &js_ast::ETemplate { tag_or_nil: left, head_loc: head_loc_1, head_cooked: head_cooked_1, head_raw: head_raw_1, parts: parts, tag_was_originally_property_access: js_ast::is_property_access(left) } }
            }
            js_lexer::T_OPEN_BRACKET => {
                if (flags & EXPR_FLAG_DECORATOR) != 0 {
                    return left
                }
                p.lexer.next()
                let old_allow_in_1 = p.allow_in
                p.allow_in = true
                let index_1 = p.parse_expr(js_ast::L_LOWEST)
                p.allow_in = old_allow_in_1
                let close_bracket_loc_1 = p.save_expr_comments_here()
                p.lexer.expect(js_lexer::T_CLOSE_BRACKET)
                left = js_ast::Expr { loc: left.loc, data: &js_ast::EIndex { target: left, index: index_1, optional_chain: old_optional_chain, close_bracket_loc: close_bracket_loc_1 } }
                optional_chain = old_optional_chain
            }
            js_lexer::T_OPEN_PAREN => {
                if level >= js_ast::L_CALL {
                    return left
                }
                let mutable kind_2 = js_ast::NORMAL_CALL
                if js_ast::is_property_access(left) {
                    kind_2 = js_ast::TARGET_WAS_ORIGINALLY_PROPERTY_ACCESS
                }
                let (args_2, close_paren_loc_2, is_multi_line_2) = p.parse_call_args()
                left = js_ast::Expr { loc: left.loc, data: &js_ast::ECall { target: left, args: args_2, close_paren_loc: close_paren_loc_2, optional_chain: old_optional_chain, is_multi_line: is_multi_line_2, kind: kind_2 } }
                optional_chain = old_optional_chain
            }
            js_lexer::T_QUESTION => {
                if level >= js_ast::L_CONDITIONAL {
                    return left
                }
                p.lexer.next()
                if p.options.ts.parse and (left.loc == p.latest_arrow_arg_loc) and ((p.lexer.token == js_lexer::T_COLON) or (p.lexer.token == js_lexer::T_CLOSE_PAREN) or (p.lexer.token == js_lexer::T_COMMA)) {
                    if errors == nil {
                        p.lexer.unexpected()
                    }
                    errors.invalid_expr_after_question = p.lexer.range()
                    return left
                }
                let old_allow_in_2 = p.allow_in
                p.allow_in = true
                let yes = p.parse_expr(js_ast::L_COMMA)
                p.allow_in = old_allow_in_2
                p.lexer.expect(js_lexer::T_COLON)
                let no = p.parse_expr(js_ast::L_COMMA)
                left = js_ast::Expr { loc: left.loc, data: &js_ast::EIf { test: left, yes: yes, no: no } }
            }
            js_lexer::T_EXCLAMATION => {
                if p.lexer.has_newline_before {
                    return left
                }
                if not p.options.ts.parse {
                    p.lexer.unexpected()
                }
                p.lexer.next()
                optional_chain = old_optional_chain
            }
            js_lexer::T_MINUS_MINUS => {
                if p.lexer.has_newline_before or (level >= js_ast::L_POSTFIX) {
                    return left
                }
                p.lexer.next()
                left = js_ast::Expr { loc: left.loc, data: &js_ast::EUnary { op: js_ast::UN_OP_POST_DEC, value: left } }
            }
            js_lexer::T_PLUS_PLUS => {
                if p.lexer.has_newline_before or (level >= js_ast::L_POSTFIX) {
                    return left
                }
                p.lexer.next()
                left = js_ast::Expr { loc: left.loc, data: &js_ast::EUnary { op: js_ast::UN_OP_POST_INC, value: left } }
            }
            js_lexer::T_COMMA => {
                if level >= js_ast::L_COMMA {
                    return left
                }
                p.lexer.next()
                left = js_ast::Expr { loc: left.loc, data: &js_ast::EBinary { op: js_ast::BIN_OP_COMMA, left: left, right: p.parse_expr(js_ast::L_COMMA) } }
            }
            js_lexer::T_PLUS => {
                if level >= js_ast::L_ADD {
                    return left
                }
                p.lexer.next()
                left = js_ast::Expr { loc: left.loc, data: &js_ast::EBinary { op: js_ast::BIN_OP_ADD, left: left, right: p.parse_expr(js_ast::L_ADD) } }
            }
            js_lexer::T_PLUS_EQUALS => {
                if level >= js_ast::L_ASSIGN {
                    return left
                }
                p.lexer.next()
                left = js_ast::Expr { loc: left.loc, data: &js_ast::EBinary { op: js_ast::BIN_OP_ADD_ASSIGN, left: left, right: p.parse_expr(js_ast::L_ASSIGN - 1) } }
            }
            js_lexer::T_MINUS => {
                if level >= js_ast::L_ADD {
                    return left
                }
                p.lexer.next()
                left = js_ast::Expr { loc: left.loc, data: &js_ast::EBinary { op: js_ast::BIN_OP_SUB, left: left, right: p.parse_expr(js_ast::L_ADD) } }
            }
            js_lexer::T_MINUS_EQUALS => {
                if level >= js_ast::L_ASSIGN {
                    return left
                }
                p.lexer.next()
                left = js_ast::Expr { loc: left.loc, data: &js_ast::EBinary { op: js_ast::BIN_OP_SUB_ASSIGN, left: left, right: p.parse_expr(js_ast::L_ASSIGN - 1) } }
            }
            js_lexer::T_ASTERISK => {
                if level >= js_ast::L_MULTIPLY {
                    return left
                }
                p.lexer.next()
                left = js_ast::Expr { loc: left.loc, data: &js_ast::EBinary { op: js_ast::BIN_OP_MUL, left: left, right: p.parse_expr(js_ast::L_MULTIPLY) } }
            }
            js_lexer::T_ASTERISK_ASTERISK => {
                if level >= js_ast::L_EXPONENTIATION {
                    return left
                }
                p.lexer.next()
                left = js_ast::Expr { loc: left.loc, data: &js_ast::EBinary { op: js_ast::BIN_OP_POW, left: left, right: p.parse_expr(js_ast::L_EXPONENTIATION - 1) } }
            }
            js_lexer::T_ASTERISK_ASTERISK_EQUALS => {
                if level >= js_ast::L_ASSIGN {
                    return left
                }
                p.lexer.next()
                left = js_ast::Expr { loc: left.loc, data: &js_ast::EBinary { op: js_ast::BIN_OP_POW_ASSIGN, left: left, right: p.parse_expr(js_ast::L_ASSIGN - 1) } }
            }
            js_lexer::T_ASTERISK_EQUALS => {
                if level >= js_ast::L_ASSIGN {
                    return left
                }
                p.lexer.next()
                left = js_ast::Expr { loc: left.loc, data: &js_ast::EBinary { op: js_ast::BIN_OP_MUL_ASSIGN, left: left, right: p.parse_expr(js_ast::L_ASSIGN - 1) } }
            }
            js_lexer::T_PERCENT => {
                if level >= js_ast::L_MULTIPLY {
                    return left
                }
                p.lexer.next()
                left = js_ast::Expr { loc: left.loc, data: &js_ast::EBinary { op: js_ast::BIN_OP_REM, left: left, right: p.parse_expr(js_ast::L_MULTIPLY) } }
            }
            js_lexer::T_PERCENT_EQUALS => {
                if level >= js_ast::L_ASSIGN {
                    return left
                }
                p.lexer.next()
                left = js_ast::Expr { loc: left.loc, data: &js_ast::EBinary { op: js_ast::BIN_OP_REM_ASSIGN, left: left, right: p.parse_expr(js_ast::L_ASSIGN - 1) } }
            }
            js_lexer::T_SLASH => {
                if level >= js_ast::L_MULTIPLY {
                    return left
                }
                p.lexer.next()
                left = js_ast::Expr { loc: left.loc, data: &js_ast::EBinary { op: js_ast::BIN_OP_DIV, left: left, right: p.parse_expr(js_ast::L_MULTIPLY) } }
            }
            js_lexer::T_SLASH_EQUALS => {
                if level >= js_ast::L_ASSIGN {
                    return left
                }
                p.lexer.next()
                left = js_ast::Expr { loc: left.loc, data: &js_ast::EBinary { op: js_ast::BIN_OP_DIV_ASSIGN, left: left, right: p.parse_expr(js_ast::L_ASSIGN - 1) } }
            }
            js_lexer::T_EQUALS_EQUALS => {
                if level >= js_ast::L_EQUALS {
                    return left
                }
                p.lexer.next()
                left = js_ast::Expr { loc: left.loc, data: &js_ast::EBinary { op: js_ast::BIN_OP_LOOSE_EQ, left: left, right: p.parse_expr(js_ast::L_EQUALS) } }
            }
            js_lexer::T_EXCLAMATION_EQUALS => {
                if level >= js_ast::L_EQUALS {
                    return left
                }
                p.lexer.next()
                left = js_ast::Expr { loc: left.loc, data: &js_ast::EBinary { op: js_ast::BIN_OP_LOOSE_NE, left: left, right: p.parse_expr(js_ast::L_EQUALS) } }
            }
            js_lexer::T_EQUALS_EQUALS_EQUALS => {
                if level >= js_ast::L_EQUALS {
                    return left
                }
                p.lexer.next()
                left = js_ast::Expr { loc: left.loc, data: &js_ast::EBinary { op: js_ast::BIN_OP_STRICT_EQ, left: left, right: p.parse_expr(js_ast::L_EQUALS) } }
            }
            js_lexer::T_EXCLAMATION_EQUALS_EQUALS => {
                if level >= js_ast::L_EQUALS {
                    return left
                }
                p.lexer.next()
                left = js_ast::Expr { loc: left.loc, data: &js_ast::EBinary { op: js_ast::BIN_OP_STRICT_NE, left: left, right: p.parse_expr(js_ast::L_EQUALS) } }
            }
            js_lexer::T_LESS_THAN => {
                if p.options.ts.parse and p.try_skip_type_arguments_in_expression_with_backtracking() {
                    optional_chain = old_optional_chain
                    continue
                }
                if level >= js_ast::L_COMPARE {
                    return left
                }
                p.lexer.next()
                left = js_ast::Expr { loc: left.loc, data: &js_ast::EBinary { op: js_ast::BIN_OP_LT, left: left, right: p.parse_expr(js_ast::L_COMPARE) } }
            }
            js_lexer::T_LESS_THAN_EQUALS => {
                if level >= js_ast::L_COMPARE {
                    return left
                }
                p.lexer.next()
                left = js_ast::Expr { loc: left.loc, data: &js_ast::EBinary { op: js_ast::BIN_OP_LE, left: left, right: p.parse_expr(js_ast::L_COMPARE) } }
            }
            js_lexer::T_GREATER_THAN => {
                if level >= js_ast::L_COMPARE {
                    return left
                }
                p.lexer.next()
                left = js_ast::Expr { loc: left.loc, data: &js_ast::EBinary { op: js_ast::BIN_OP_GT, left: left, right: p.parse_expr(js_ast::L_COMPARE) } }
            }
            js_lexer::T_GREATER_THAN_EQUALS => {
                if level >= js_ast::L_COMPARE {
                    return left
                }
                p.lexer.next()
                left = js_ast::Expr { loc: left.loc, data: &js_ast::EBinary { op: js_ast::BIN_OP_GE, left: left, right: p.parse_expr(js_ast::L_COMPARE) } }
            }
            js_lexer::T_LESS_THAN_LESS_THAN => {
                if p.options.ts.parse and p.try_skip_type_arguments_in_expression_with_backtracking() {
                    optional_chain = old_optional_chain
                    continue
                }
                if level >= js_ast::L_SHIFT {
                    return left
                }
                p.lexer.next()
                left = js_ast::Expr { loc: left.loc, data: &js_ast::EBinary { op: js_ast::BIN_OP_SHL, left: left, right: p.parse_expr(js_ast::L_SHIFT) } }
            }
            js_lexer::T_LESS_THAN_LESS_THAN_EQUALS => {
                if level >= js_ast::L_ASSIGN {
                    return left
                }
                p.lexer.next()
                left = js_ast::Expr { loc: left.loc, data: &js_ast::EBinary { op: js_ast::BIN_OP_SHL_ASSIGN, left: left, right: p.parse_expr(js_ast::L_ASSIGN - 1) } }
            }
            js_lexer::T_GREATER_THAN_GREATER_THAN => {
                if level >= js_ast::L_SHIFT {
                    return left
                }
                p.lexer.next()
                left = js_ast::Expr { loc: left.loc, data: &js_ast::EBinary { op: js_ast::BIN_OP_SHR, left: left, right: p.parse_expr(js_ast::L_SHIFT) } }
            }
            js_lexer::T_GREATER_THAN_GREATER_THAN_EQUALS => {
                if level >= js_ast::L_ASSIGN {
                    return left
                }
                p.lexer.next()
                left = js_ast::Expr { loc: left.loc, data: &js_ast::EBinary { op: js_ast::BIN_OP_SHR_ASSIGN, left: left, right: p.parse_expr(js_ast::L_ASSIGN - 1) } }
            }
            js_lexer::T_GREATER_THAN_GREATER_THAN_GREATER_THAN => {
                if level >= js_ast::L_SHIFT {
                    return left
                }
                p.lexer.next()
                left = js_ast::Expr { loc: left.loc, data: &js_ast::EBinary { op: js_ast::BIN_OP_U_SHR, left: left, right: p.parse_expr(js_ast::L_SHIFT) } }
            }
            js_lexer::T_GREATER_THAN_GREATER_THAN_GREATER_THAN_EQUALS => {
                if level >= js_ast::L_ASSIGN {
                    return left
                }
                p.lexer.next()
                left = js_ast::Expr { loc: left.loc, data: &js_ast::EBinary { op: js_ast::BIN_OP_U_SHR_ASSIGN, left: left, right: p.parse_expr(js_ast::L_ASSIGN - 1) } }
            }
            js_lexer::T_QUESTION_QUESTION => {
                if level >= js_ast::L_NULLISH_COALESCING {
                    return left
                }
                p.lexer.next()
                left = js_ast::Expr { loc: left.loc, data: &js_ast::EBinary { op: js_ast::BIN_OP_NULLISH_COALESCING, left: left, right: p.parse_expr(js_ast::L_NULLISH_COALESCING) } }
            }
            js_lexer::T_QUESTION_QUESTION_EQUALS => {
                if level >= js_ast::L_ASSIGN {
                    return left
                }
                p.lexer.next()
                left = js_ast::Expr { loc: left.loc, data: &js_ast::EBinary { op: js_ast::BIN_OP_NULLISH_COALESCING_ASSIGN, left: left, right: p.parse_expr(js_ast::L_ASSIGN - 1) } }
            }
            js_lexer::T_BAR_BAR => {
                if level >= js_ast::L_LOGICAL_OR {
                    return left
                }
                if level == js_ast::L_NULLISH_COALESCING {
                    p.log_nullish_coalescing_error_precedence_error("||")
                }
                p.lexer.next()
                let right = p.parse_expr(js_ast::L_LOGICAL_OR)
                left = js_ast::Expr { loc: left.loc, data: &js_ast::EBinary { op: js_ast::BIN_OP_LOGICAL_OR, left: left, right: right } }
                if level < js_ast::L_NULLISH_COALESCING {
                    left = p.parse_suffix(left, js_ast::L_NULLISH_COALESCING + 1, nil, flags)
                    if p.lexer.token == js_lexer::T_QUESTION_QUESTION {
                        p.log_nullish_coalescing_error_precedence_error("||")
                    }
                }
            }
            js_lexer::T_BAR_BAR_EQUALS => {
                if level >= js_ast::L_ASSIGN {
                    return left
                }
                p.lexer.next()
                left = js_ast::Expr { loc: left.loc, data: &js_ast::EBinary { op: js_ast::BIN_OP_LOGICAL_OR_ASSIGN, left: left, right: p.parse_expr(js_ast::L_ASSIGN - 1) } }
            }
            js_lexer::T_AMPERSAND_AMPERSAND => {
                if level >= js_ast::L_LOGICAL_AND {
                    return left
                }
                if level == js_ast::L_NULLISH_COALESCING {
                    p.log_nullish_coalescing_error_precedence_error("&&")
                }
                p.lexer.next()
                left = js_ast::Expr { loc: left.loc, data: &js_ast::EBinary { op: js_ast::BIN_OP_LOGICAL_AND, left: left, right: p.parse_expr(js_ast::L_LOGICAL_AND) } }
                if level < js_ast::L_NULLISH_COALESCING {
                    left = p.parse_suffix(left, js_ast::L_NULLISH_COALESCING + 1, nil, flags)
                    if p.lexer.token == js_lexer::T_QUESTION_QUESTION {
                        p.log_nullish_coalescing_error_precedence_error("&&")
                    }
                }
            }
            js_lexer::T_AMPERSAND_AMPERSAND_EQUALS => {
                if level >= js_ast::L_ASSIGN {
                    return left
                }
                p.lexer.next()
                left = js_ast::Expr { loc: left.loc, data: &js_ast::EBinary { op: js_ast::BIN_OP_LOGICAL_AND_ASSIGN, left: left, right: p.parse_expr(js_ast::L_ASSIGN - 1) } }
            }
            js_lexer::T_BAR => {
                if level >= js_ast::L_BITWISE_OR {
                    return left
                }
                p.lexer.next()
                left = js_ast::Expr { loc: left.loc, data: &js_ast::EBinary { op: js_ast::BIN_OP_BITWISE_OR, left: left, right: p.parse_expr(js_ast::L_BITWISE_OR) } }
            }
            js_lexer::T_BAR_EQUALS => {
                if level >= js_ast::L_ASSIGN {
                    return left
                }
                p.lexer.next()
                left = js_ast::Expr { loc: left.loc, data: &js_ast::EBinary { op: js_ast::BIN_OP_BITWISE_OR_ASSIGN, left: left, right: p.parse_expr(js_ast::L_ASSIGN - 1) } }
            }
            js_lexer::T_AMPERSAND => {
                if level >= js_ast::L_BITWISE_AND {
                    return left
                }
                p.lexer.next()
                left = js_ast::Expr { loc: left.loc, data: &js_ast::EBinary { op: js_ast::BIN_OP_BITWISE_AND, left: left, right: p.parse_expr(js_ast::L_BITWISE_AND) } }
            }
            js_lexer::T_AMPERSAND_EQUALS => {
                if level >= js_ast::L_ASSIGN {
                    return left
                }
                p.lexer.next()
                left = js_ast::Expr { loc: left.loc, data: &js_ast::EBinary { op: js_ast::BIN_OP_BITWISE_AND_ASSIGN, left: left, right: p.parse_expr(js_ast::L_ASSIGN - 1) } }
            }
            js_lexer::T_CARET => {
                if level >= js_ast::L_BITWISE_XOR {
                    return left
                }
                p.lexer.next()
                left = js_ast::Expr { loc: left.loc, data: &js_ast::EBinary { op: js_ast::BIN_OP_BITWISE_XOR, left: left, right: p.parse_expr(js_ast::L_BITWISE_XOR) } }
            }
            js_lexer::T_CARET_EQUALS => {
                if level >= js_ast::L_ASSIGN {
                    return left
                }
                p.lexer.next()
                left = js_ast::Expr { loc: left.loc, data: &js_ast::EBinary { op: js_ast::BIN_OP_BITWISE_XOR_ASSIGN, left: left, right: p.parse_expr(js_ast::L_ASSIGN - 1) } }
            }
            js_lexer::T_EQUALS => {
                if level >= js_ast::L_ASSIGN {
                    return left
                }
                p.lexer.next()
                left = js_ast::assign(left, p.parse_expr(js_ast::L_ASSIGN - 1))
            }
            js_lexer::T_IN => {
                if (level >= js_ast::L_COMPARE) or not p.allow_in {
                    return left
                }
                let mutable kind_3 = logger::WARNING
                if p.suppress_warnings_about_weird_code {
                    kind_3 = logger::DEBUG
                }
                {
                    let (e, ok_2) = try_as<&js_ast::EUnary>(left.data)
                    if ok_2 and (e.op == js_ast::UN_OP_NOT) {
                        let r = logger::Range { loc: left.loc, len: p.source.loc_before_whitespace(p.lexer.loc()).start - left.loc.start }
                        let mutable data = p.tracker.msg_data(r, "Suspicious use of the \"!\" operator inside the \"in\" operator")
                        data.location.suggestion = fmt::sprintf("(%s)", p.source.text_for_range(r))
                        p.log.add_msg_id(logger::MSG_ID_JS_SUSPICIOUS_BOOLEAN_NOT, logger::Msg { kind: kind_3, data: data, notes: ([logger::MsgData]) { logger::MsgData { text: "The code \"!x in y\" is parsed as \"(!x) in y\". " + "You need to insert parentheses to get \"!(x in y)\" instead." } } })
                    }
                }
                p.lexer.next()
                left = js_ast::Expr { loc: left.loc, data: &js_ast::EBinary { op: js_ast::BIN_OP_IN, left: left, right: p.parse_expr(js_ast::L_COMPARE) } }
            }
            js_lexer::T_INSTANCEOF => {
                if level >= js_ast::L_COMPARE {
                    return left
                }
                let mutable kind_4 = logger::WARNING
                if p.suppress_warnings_about_weird_code {
                    kind_4 = logger::DEBUG
                }
                {
                    let (e_1, ok_3) = try_as<&js_ast::EUnary>(left.data)
                    if ok_3 and (e_1.op == js_ast::UN_OP_NOT) {
                        let r_1 = logger::Range { loc: left.loc, len: p.source.loc_before_whitespace(p.lexer.loc()).start - left.loc.start }
                        let mutable data_1 = p.tracker.msg_data(r_1, "Suspicious use of the \"!\" operator inside the \"instanceof\" operator")
                        data_1.location.suggestion = fmt::sprintf("(%s)", p.source.text_for_range(r_1))
                        p.log.add_msg_id(logger::MSG_ID_JS_SUSPICIOUS_BOOLEAN_NOT, logger::Msg { kind: kind_4, data: data_1, notes: ([logger::MsgData]) { logger::MsgData { text: "The code \"!x instanceof y\" is parsed as \"(!x) instanceof y\". " + "You need to insert parentheses to get \"!(x instanceof y)\" instead." } } })
                    }
                }
                p.lexer.next()
                left = js_ast::Expr { loc: left.loc, data: &js_ast::EBinary { op: js_ast::BIN_OP_INSTANCEOF, left: left, right: p.parse_expr(js_ast::L_COMPARE) } }
            }
            _ => {
                if p.options.ts.parse and (level < js_ast::L_COMPARE) and not p.lexer.has_newline_before and (p.lexer.is_contextual_keyword("as") or p.lexer.is_contextual_keyword("satisfies")) {
                    p.lexer.next()
                    p.skip_type_script_type(js_ast::L_LOWEST)
                    when p.lexer.token is {
                        js_lexer::T_PLUS_PLUS | js_lexer::T_MINUS_MINUS | js_lexer::T_NO_SUBSTITUTION_TEMPLATE_LITERAL | js_lexer::T_TEMPLATE_HEAD | js_lexer::T_OPEN_PAREN | js_lexer::T_OPEN_BRACKET | js_lexer::T_QUESTION_DOT => {
                            p.forbid_suffix_after_as_loc = p.lexer.loc()
                            return left
                        }
                    }
                    if p.lexer.token.is_assign() {
                        p.forbid_suffix_after_as_loc = p.lexer.loc()
                        return left
                    }
                    continue
                }
                return left
            }
        }
    }
}

function (p: &Parser).parse_expr_or_let_stmt(opts: ParseStmtOpts) -> (js_ast::Expr, js_ast::Stmt, [js_ast::Decl]) {
    let let_range = p.lexer.range()
    if (p.lexer.token != js_lexer::T_IDENTIFIER) or (p.lexer.raw() != "let") {
        let mutable flags: ExprFlag = 0
        if opts.is_for_loop_init {
            flags |= EXPR_FLAG_FOR_LOOP_INIT
        }
        if opts.is_for_await_loop_init {
            flags |= EXPR_FLAG_FOR_AWAIT_LOOP_INIT
        }
        return (p.parse_expr_common(js_ast::L_LOWEST, nil, flags), js_ast::Stmt {}, nil)
    }
    let name = p.lexer.identifier
    p.lexer.next()
    when p.lexer.token is {
        js_lexer::T_IDENTIFIER | js_lexer::T_OPEN_BRACKET | js_lexer::T_OPEN_BRACE => {
            if (opts.lexical_decl == LEXICAL_DECL_ALLOW_ALL) or not p.lexer.has_newline_before or (p.lexer.token == js_lexer::T_OPEN_BRACKET) {
                if opts.lexical_decl != LEXICAL_DECL_ALLOW_ALL {
                    p.forbid_lexical_decl(let_range.loc)
                }
                p.mark_syntax_feature(compat::CONST_AND_LET, let_range)
                let decls = p.parse_and_declare_decls(js_ast::SYMBOL_OTHER, opts)
                return (js_ast::Expr {}, js_ast::Stmt { loc: let_range.loc, data: &js_ast::SLocal { kind: js_ast::LOCAL_LET, decls: decls, is_export: opts.is_export } }, decls)
            }
        }
    }
    let ref = p.store_name_in_ref(name)
    let expr = js_ast::Expr { loc: let_range.loc, data: &js_ast::EIdentifier { ref: ref } }
    return (p.parse_suffix(expr, js_ast::L_LOWEST, nil, 0), js_ast::Stmt {}, nil)
}

function (mutable p: &Parser).parse_call_args() -> ([js_ast::Expr], logger::Loc, boolean) {
    let mutable args: [js_ast::Expr] = nil
    _ = args
    let mutable close_paren_loc: logger::Loc = logger::Loc {}
    _ = close_paren_loc
    let mutable is_multi_line: boolean = false
    _ = is_multi_line
    let old_allow_in = p.allow_in
    p.allow_in = true
    p.lexer.expect(js_lexer::T_OPEN_PAREN)
    while p.lexer.token != js_lexer::T_CLOSE_PAREN {
        if p.lexer.has_newline_before {
            is_multi_line = true
        }
        let loc = p.lexer.loc()
        let is_spread = p.lexer.token == js_lexer::T_DOT_DOT_DOT
        if is_spread {
            p.mark_syntax_feature(compat::REST_ARGUMENT, p.lexer.range())
            p.lexer.next()
        }
        let mutable arg = p.parse_expr(js_ast::L_COMMA)
        if is_spread {
            arg = js_ast::Expr { loc: loc, data: &js_ast::ESpread { value: arg } }
        }
        args = args.appending(arg)
        if p.lexer.token != js_lexer::T_COMMA {
            break
        }
        if p.lexer.has_newline_before {
            is_multi_line = true
        }
        p.lexer.next()
    }
    if p.lexer.has_newline_before {
        is_multi_line = true
    }
    close_paren_loc = p.save_expr_comments_here()
    p.lexer.expect(js_lexer::T_CLOSE_PAREN)
    p.allow_in = old_allow_in
    return (args, close_paren_loc, is_multi_line)
}

function (p: &Parser).parse_jsx_namespaced_name() -> (logger::Range, js_lexer::MaybeSubstring) {
    let mutable name_range = p.lexer.range()
    let name = p.lexer.identifier
    p.lexer.expect_inside_jsx_element(js_lexer::T_IDENTIFIER)
    if p.lexer.token == js_lexer::T_COLON {
        name_range.len = p.lexer.range().end() - name_range.loc.start
        let mutable ns = name.string + ":"
        p.lexer.next_inside_jsx_element()
        if p.lexer.token == js_lexer::T_IDENTIFIER {
            name_range.len = p.lexer.range().end() - name_range.loc.start
            ns += p.lexer.identifier.string
            p.lexer.next_inside_jsx_element()
        } else {
            p.log.add_error(&p.tracker, logger::Range { loc: logger::Loc { start: name_range.end() } }, fmt::sprintf("Expected identifier after %q in namespaced JSX name", ns))
            panic(js_lexer::LexerPanic {})
        }
        return (name_range, js_lexer::MaybeSubstring { string: ns })
    }
    return (name_range, name)
}

function (p: &Parser).parse_jsx_tag() -> (logger::Range, string, js_ast::Expr) {
    let loc = p.lexer.loc()
    if p.lexer.token == js_lexer::T_GREATER_THAN {
        return (logger::Range { loc: loc, len: 0 }, "", js_ast::Expr {})
    }
    let (mutable tag_range, tag_name) = p.parse_jsx_namespaced_name()
    if strings::contains_any(tag_name.string, "-:") or ((p.lexer.token != js_lexer::T_DOT) and (tag_name.string[0] >= 'a') and (tag_name.string[0] <= 'z')) {
        return (tag_range, tag_name.string, js_ast::Expr { loc: loc, data: &js_ast::EString { value: helpers::string_to_utf16(tag_name.string) } })
    }
    let mutable tag = js_ast::Expr { loc: loc, data: &js_ast::EIdentifier { ref: p.store_name_in_ref(tag_name) } }
    let mutable chain = tag_name.string
    while p.lexer.token == js_lexer::T_DOT {
        p.lexer.next_inside_jsx_element()
        let member_range = p.lexer.range()
        let member = p.lexer.identifier
        p.lexer.expect_inside_jsx_element(js_lexer::T_IDENTIFIER)
        let index = strings::index_byte(member.string, '-')
        if index >= 0 {
            p.log.add_error(&p.tracker, logger::Range { loc: logger::Loc { start: member_range.loc.start + (index as int32) } }, "Unexpected \"-\"")
            panic(js_lexer::LexerPanic {})
        }
        chain += "." + member.string
        tag = js_ast::Expr { loc: loc, data: p.dot_or_mangled_prop_parse(tag, member, member_range.loc, js_ast::OPTIONAL_CHAIN_NONE, WAS_ORIGINALLY_DOT) }
        tag_range.len = (member_range.loc.start + member_range.len) - tag_range.loc.start
    }
    return (tag_range, chain, tag)
}

function (mutable p: &Parser).parse_jsx_element(loc: logger::Loc) -> js_ast::Expr {
    if p.first_jsx_element_loc.start == -1 {
        p.first_jsx_element_loc = loc
    }
    let (start_range, start_text, start_tag_or_nil) = p.parse_jsx_tag()
    if p.options.ts.parse {
        p.skip_type_script_type_arguments(SkipTypeScriptTypeArgumentsOpts { is_inside_jsx_element: true })
    }
    let mutable previous_string_with_backslash_loc: logger::Loc = logger::Loc {}
    let mutable properties = ([js_ast::Property])::with_length(0)
    let mutable is_single_line = true
    if start_tag_or_nil.data != nil {
        label 'parse_attributes:
        loop {
            if p.lexer.has_newline_before {
                is_single_line = false
            }
            when p.lexer.token is {
                js_lexer::T_IDENTIFIER => {
                    let (key_range, key_name) = p.parse_jsx_namespaced_name()
                    let mutable key: js_ast::Expr = js_ast::Expr {}
                    if p.is_mangled_prop(key_name.string) and not strings::contains_rune(key_name.string, ':') {
                        key = js_ast::Expr { loc: key_range.loc, data: &js_ast::EMangledProp { ref: p.store_name_in_ref(key_name) } }
                    } else {
                        key = js_ast::Expr { loc: key_range.loc, data: &js_ast::EString { value: helpers::string_to_utf16(key_name.string) } }
                    }
                    let mutable value: js_ast::Expr = js_ast::Expr {}
                    let mutable flags: js_ast::PropertyFlags = 0
                    if p.lexer.token != js_lexer::T_EQUALS {
                        flags |= js_ast::PROPERTY_WAS_SHORTHAND
                        value = js_ast::Expr { loc: logger::Loc { start: key_range.loc.start + key_range.len }, data: &js_ast::EBoolean { value: true } }
                    } else {
                        p.lexer.next_inside_jsx_element()
                        if p.lexer.token == js_lexer::T_STRING_LITERAL {
                            let string_loc = p.lexer.loc()
                            if p.lexer.previous_backslash_quote_in_jsx.loc.start > string_loc.start {
                                previous_string_with_backslash_loc = string_loc
                            }
                            value = js_ast::Expr { loc: string_loc, data: &js_ast::EString { value: p.lexer.string_literal() } }
                            p.lexer.next_inside_jsx_element()
                        } else {
                            p.lexer.expect(js_lexer::T_OPEN_BRACE)
                            value = p.parse_expr(js_ast::L_LOWEST)
                            p.lexer.expect_inside_jsx_element(js_lexer::T_CLOSE_BRACE)
                        }
                    }
                    properties = properties.appending(js_ast::Property { loc: key_range.loc, key: key, value_or_nil: value, flags: flags })
                }
                js_lexer::T_OPEN_BRACE => {
                    p.lexer.next()
                    let dot_loc = p.save_expr_comments_here()
                    p.lexer.expect(js_lexer::T_DOT_DOT_DOT)
                    let mutable value_1 = p.parse_expr(js_ast::L_COMMA)
                    properties = properties.appending(js_ast::Property { kind: js_ast::PROPERTY_SPREAD, loc: dot_loc, value_or_nil: value_1 })
                    p.lexer.next_inside_jsx_element()
                }
                _ => {
                    break 'parse_attributes
                }
            }
        }
        if (properties.length() > 1) and not p.suppress_warnings_about_weird_code {
            let mutable keys = ({string: logger::Loc})::new()
            for property in properties {
                if property.kind != js_ast::PROPERTY_SPREAD {
                    {
                        let (str, ok) = try_as<&js_ast::EString>(property.key.data)
                        if ok {
                            let mutable key_1 = helpers::utf16_to_string(str.value)
                            {
                                let (prev_loc, ok_1) = keys[key_1]
                                if ok_1 {
                                    let r = js_lexer::range_of_identifier(p.source, property.key.loc)
                                    p.log.add_id_with_notes(logger::MSG_ID_JS_DUPLICATE_OBJECT_KEY, logger::WARNING, &p.tracker, r, fmt::sprintf("Duplicate %q attribute in JSX element", key_1), ([logger::MsgData]) { p.tracker.msg_data(js_lexer::range_of_identifier(p.source, prev_loc), fmt::sprintf("The original %q attribute is here:", key_1)) })
                                }
                            }
                            keys[key_1] = property.key.loc
                        }
                    }
                }
            }
        }
    }
    if (p.lexer.token == js_lexer::T_SYNTAX_ERROR) and (p.lexer.raw() == "\\") and (previous_string_with_backslash_loc.start > 0) {
        let mutable msg = logger::Msg { kind: logger::ERROR, data: p.tracker.msg_data(p.lexer.range(), "Unexpected backslash in JSX element") }
        let js_escape = p.source.text_for_range(p.lexer.previous_backslash_quote_in_jsx)
        let mutable xml_escape = ""
        if js_escape == "\\\"" {
            xml_escape = "&quot;"
        } else if js_escape == "\\'" {
            xml_escape = "&apos;"
        }
        if xml_escape != "" {
            let mutable data = p.tracker.msg_data(p.lexer.previous_backslash_quote_in_jsx, "Quoted JSX attributes use XML-style escapes instead of JavaScript-style escapes:")
            data.location.suggestion = xml_escape
            msg.notes = msg.notes.appending(data)
        }
        {
            let string_range = p.source.range_of_string(previous_string_with_backslash_loc)
            if string_range.len > 0 {
                let mutable data_1 = p.tracker.msg_data(string_range, "Consider using a JavaScript string inside {...} instead of a quoted JSX attribute:")
                data_1.location.suggestion = fmt::sprintf("{%s}", p.source.text_for_range(string_range))
                msg.notes = msg.notes.appending(data_1)
            }
        }
        p.log.add_msg(msg)
        panic(js_lexer::LexerPanic {})
    }
    if p.lexer.token == js_lexer::T_SLASH {
        let close_loc = p.lexer.loc()
        p.lexer.next_inside_jsx_element()
        if p.lexer.token != js_lexer::T_GREATER_THAN {
            p.lexer.expected(js_lexer::T_GREATER_THAN)
        }
        return js_ast::Expr { loc: loc, data: &js_ast::EJSXElement { tag_or_nil: start_tag_or_nil, properties: properties, close_loc: close_loc, is_tag_single_line: is_single_line } }
    }
    if p.options.ts.parse and (properties.length() == 0) and (start_text != "") and (p.lexer.token == js_lexer::T_GREATER_THAN) and strings::has_prefix(p.source.contents[p.lexer.loc().start..], ">(") {
        let bad_arrow_in_tsx_range = p.lexer.bad_arrow_in_tsx_range
        let bad_arrow_in_tsx_suggestion = p.lexer.bad_arrow_in_tsx_suggestion
        p.lexer.could_be_bad_arrow_in_tsx += 1
        p.lexer.bad_arrow_in_tsx_range = logger::Range { loc: loc, len: p.lexer.range().end() - loc.start }
        p.lexer.bad_arrow_in_tsx_suggestion = fmt::sprintf("<%s,>", start_text)
        defer function() {
            p.lexer.could_be_bad_arrow_in_tsx -= 1
            p.lexer.bad_arrow_in_tsx_range = bad_arrow_in_tsx_range
            p.lexer.bad_arrow_in_tsx_suggestion = bad_arrow_in_tsx_suggestion
        }()
    }
    p.lexer.expect_jsx_element_child(js_lexer::T_GREATER_THAN)
    let mutable nullable_children = ([js_ast::Expr])::with_length(0)
    loop {
        when p.lexer.token is {
            js_lexer::T_STRING_LITERAL => {
                nullable_children = nullable_children.appending(js_ast::Expr { loc: p.lexer.loc(), data: &js_ast::EString { value: p.lexer.string_literal() } })
                p.lexer.next_jsx_element_child()
            }
            js_lexer::T_OPEN_BRACE => {
                p.lexer.next()
                if p.lexer.token == js_lexer::T_CLOSE_BRACE {
                    nullable_children = nullable_children.appending(js_ast::Expr { loc: p.save_expr_comments_here() })
                } else {
                    if p.lexer.token == js_lexer::T_DOT_DOT_DOT {
                        let item_loc = p.lexer.loc()
                        p.mark_syntax_feature(compat::REST_ARGUMENT, p.lexer.range())
                        p.lexer.next()
                        nullable_children = nullable_children.appending(js_ast::Expr { loc: item_loc, data: &js_ast::ESpread { value: p.parse_expr(js_ast::L_LOWEST) } })
                    } else {
                        nullable_children = nullable_children.appending(p.parse_expr(js_ast::L_LOWEST))
                    }
                }
                p.lexer.expect_jsx_element_child(js_lexer::T_CLOSE_BRACE)
            }
            js_lexer::T_LESS_THAN => {
                let less_than_loc = p.lexer.loc()
                p.lexer.next_inside_jsx_element()
                if p.lexer.token != js_lexer::T_SLASH {
                    nullable_children = nullable_children.appending(p.parse_jsx_element(less_than_loc))
                    p.lexer.next_jsx_element_child()
                    continue
                }
                p.lexer.next_inside_jsx_element()
                let (end_range, end_text, _) = p.parse_jsx_tag()
                if start_text != end_text {
                    let mutable msg_1 = logger::Msg { kind: logger::ERROR, data: p.tracker.msg_data(end_range, fmt::sprintf("Expected closing %q tag to match opening %q tag", end_text, start_text)), notes: ([logger::MsgData]) { p.tracker.msg_data(start_range, fmt::sprintf("The opening %q tag is here:", start_text)) } }
                    msg_1.data.location.suggestion = start_text
                    p.log.add_msg(msg_1)
                }
                if p.lexer.token != js_lexer::T_GREATER_THAN {
                    p.lexer.expected(js_lexer::T_GREATER_THAN)
                }
                return js_ast::Expr { loc: loc, data: &js_ast::EJSXElement { tag_or_nil: start_tag_or_nil, properties: properties, nullable_children: nullable_children, close_loc: less_than_loc, is_tag_single_line: is_single_line } }
            }
            js_lexer::T_END_OF_FILE => {
                let mutable msg_2 = logger::Msg { kind: logger::ERROR, data: p.tracker.msg_data(p.lexer.range(), fmt::sprintf("Unexpected end of file before a closing %q tag", start_text)), notes: ([logger::MsgData]) { p.tracker.msg_data(start_range, fmt::sprintf("The opening %q tag is here:", start_text)) } }
                msg_2.data.location.suggestion = fmt::sprintf("</%s>", start_text)
                p.log.add_msg(msg_2)
                panic(js_lexer::LexerPanic {})
            }
            _ => {
                p.lexer.unexpected()
            }
        }
    }
}

function (mutable p: &Parser).parse_template_parts(include_raw: boolean) -> ([js_ast::TemplatePart], logger::Loc) {
    let mutable parts: [js_ast::TemplatePart] = nil
    _ = parts
    let mutable legacy_octal_loc: logger::Loc = logger::Loc {}
    _ = legacy_octal_loc
    let old_allow_in = p.allow_in
    p.allow_in = true
    loop {
        p.lexer.next()
        let value = p.parse_expr(js_ast::L_LOWEST)
        let tail_loc = p.lexer.loc()
        p.lexer.rescan_close_brace_as_template_token()
        if include_raw {
            let (tail_cooked, tail_raw) = p.lexer.cooked_and_raw_template_contents()
            parts = parts.appending(js_ast::TemplatePart { value: value, tail_loc: tail_loc, tail_cooked: tail_cooked, tail_raw: tail_raw })
        } else {
            parts = parts.appending(js_ast::TemplatePart { value: value, tail_loc: tail_loc, tail_cooked: p.lexer.string_literal() })
            if p.lexer.legacy_octal_loc.start > tail_loc.start {
                legacy_octal_loc = p.lexer.legacy_octal_loc
            }
        }
        if p.lexer.token == js_lexer::T_TEMPLATE_TAIL {
            p.lexer.next()
            break
        }
    }
    p.allow_in = old_allow_in
    return (parts, legacy_octal_loc)
}

function (p: &Parser).parse_and_declare_decls(kind: js_ast::SymbolKind, opts: ParseStmtOpts) -> [js_ast::Decl] {
    let mutable decls = ([js_ast::Decl])::with_length(0)
    loop {
        if ((kind == js_ast::SYMBOL_OTHER) or (kind == js_ast::SYMBOL_CONST)) and p.lexer.is_contextual_keyword("let") {
            p.log.add_error(&p.tracker, p.lexer.range(), "Cannot use \"let\" as an identifier here:")
        }
        let mutable value_or_nil: js_ast::Expr = js_ast::Expr {}
        let local = p.parse_binding()
        p.declare_binding(kind, local, opts)
        if p.options.ts.parse {
            let is_definite_assignment_assertion = (p.lexer.token == js_lexer::T_EXCLAMATION) and not p.lexer.has_newline_before
            if is_definite_assignment_assertion {
                p.lexer.next()
            }
            if is_definite_assignment_assertion or (p.lexer.token == js_lexer::T_COLON) {
                p.lexer.expect(js_lexer::T_COLON)
                p.skip_type_script_type(js_ast::L_LOWEST)
            }
        }
        if p.lexer.token == js_lexer::T_EQUALS {
            p.lexer.next()
            value_or_nil = p.parse_expr(js_ast::L_COMMA)
        }
        decls = decls.appending(js_ast::Decl { binding: local, value_or_nil: value_or_nil })
        if p.lexer.token != js_lexer::T_COMMA {
            break
        }
        p.lexer.next()
    }
    return decls
}

function (p: &Parser).require_initializers(decls: [js_ast::Decl]) {
    for d in decls {
        if d.value_or_nil.data == nil {
            {
                let (id, ok) = try_as<&js_ast::BIdentifier>(d.binding.data)
                if ok {
                    let r = js_lexer::range_of_identifier(p.source, d.binding.loc)
                    p.log.add_error(&p.tracker, r, fmt::sprintf("The constant %q must be initialized", p.symbols[id.ref.inner_index].original_name))
                } else {
                    p.log.add_error(&p.tracker, logger::Range { loc: d.binding.loc }, "This constant must be initialized")
                }
            }
        }
    }
}

function (p: &Parser).forbid_initializers(decls: [js_ast::Decl], loop_type: string, is_var: boolean) {
    if decls.length() > 1 {
        p.log.add_error(&p.tracker, logger::Range { loc: decls[0].binding.loc }, fmt::sprintf("for-%s loops must have a single declaration", loop_type))
    } else if (decls.length() == 1) and (decls[0].value_or_nil.data != nil) {
        if is_var {
            {
                let (_, ok) = try_as<&js_ast::BIdentifier>(decls[0].binding.data)
                if ok {
                    return
                }
            }
        }
        p.log.add_error(&p.tracker, logger::Range { loc: decls[0].value_or_nil.loc }, fmt::sprintf("for-%s loop variables cannot have an initializer", loop_type))
    }
}

function (p: &Parser).parse_clause_alias(kind: string) -> js_lexer::MaybeSubstring {
    let loc = p.lexer.loc()
    if p.lexer.token == js_lexer::T_STRING_LITERAL {
        let r = p.source.range_of_string(loc)
        let (alias_, problem, ok) = helpers::utf16_to_string_with_validation(p.lexer.string_literal())
        if not ok {
            p.log.add_error(&p.tracker, r, fmt::sprintf("This %s alias is invalid because it contains the unpaired Unicode surrogate U+%X", kind, problem))
        } else {
            p.mark_syntax_feature(compat::ARBITRARY_MODULE_NAMESPACE_NAMES, r)
        }
        return js_lexer::MaybeSubstring { string: alias_ }
    }
    if not p.lexer.is_identifier_or_keyword() {
        p.lexer.expect(js_lexer::T_IDENTIFIER)
    }
    let alias__1 = p.lexer.identifier
    p.check_for_unrepresentable_identifier(loc, alias__1.string)
    return alias__1
}

function (p: &Parser).parse_import_clause() -> ([js_ast::ClauseItem], boolean) {
    let mutable items = ([js_ast::ClauseItem])::with_length(0)
    p.lexer.expect(js_lexer::T_OPEN_BRACE)
    let mutable is_single_line = not p.lexer.has_newline_before
    while p.lexer.token != js_lexer::T_CLOSE_BRACE {
        let is_identifier = p.lexer.token == js_lexer::T_IDENTIFIER
        let alias_loc = p.lexer.loc()
        let alias_ = p.parse_clause_alias("import")
        let mutable name = js_ast::LocRef { loc: alias_loc, ref: p.store_name_in_ref(alias_) }
        let mutable original_name = alias_
        p.lexer.next()
        if p.options.ts.parse and (alias_.string == "type") and (p.lexer.token != js_lexer::T_COMMA) and (p.lexer.token != js_lexer::T_CLOSE_BRACE) {
            if p.lexer.is_contextual_keyword("as") {
                p.lexer.next()
                if p.lexer.is_contextual_keyword("as") {
                    original_name = p.lexer.identifier
                    name = js_ast::LocRef { loc: p.lexer.loc(), ref: p.store_name_in_ref(original_name) }
                    p.lexer.next()
                    if p.lexer.token == js_lexer::T_IDENTIFIER {
                        p.lexer.next()
                    } else {
                        items = items.appending(js_ast::ClauseItem { alias: alias_.string, alias_loc: alias_loc, name: name, original_name: original_name.string })
                    }
                } else if p.lexer.token == js_lexer::T_IDENTIFIER {
                    original_name = p.lexer.identifier
                    name = js_ast::LocRef { loc: p.lexer.loc(), ref: p.store_name_in_ref(original_name) }
                    p.lexer.expect(js_lexer::T_IDENTIFIER)
                    if is_eval_or_arguments(original_name.string) {
                        let r = js_lexer::range_of_identifier(p.source, name.loc)
                        p.log.add_error(&p.tracker, r, fmt::sprintf("Cannot use %q as an identifier here:", original_name.string))
                    }
                    items = items.appending(js_ast::ClauseItem { alias: alias_.string, alias_loc: alias_loc, name: name, original_name: original_name.string })
                }
            } else {
                let is_identifier_1 = p.lexer.token == js_lexer::T_IDENTIFIER
                p.parse_clause_alias("import")
                p.lexer.next()
                if p.lexer.is_contextual_keyword("as") {
                    p.lexer.next()
                    p.lexer.expect(js_lexer::T_IDENTIFIER)
                } else if not is_identifier_1 {
                    p.lexer.expected_string("\"as\"")
                }
            }
        } else {
            if p.lexer.is_contextual_keyword("as") {
                p.lexer.next()
                original_name = p.lexer.identifier
                name = js_ast::LocRef { loc: p.lexer.loc(), ref: p.store_name_in_ref(original_name) }
                p.lexer.expect(js_lexer::T_IDENTIFIER)
            } else if not is_identifier {
                p.lexer.expected_string("\"as\"")
            }
            if is_eval_or_arguments(original_name.string) {
                let r_1 = js_lexer::range_of_identifier(p.source, name.loc)
                p.log.add_error(&p.tracker, r_1, fmt::sprintf("Cannot use %q as an identifier here:", original_name.string))
            }
            items = items.appending(js_ast::ClauseItem { alias: alias_.string, alias_loc: alias_loc, name: name, original_name: original_name.string })
        }
        if p.lexer.token != js_lexer::T_COMMA {
            break
        }
        if p.lexer.has_newline_before {
            is_single_line = false
        }
        p.lexer.next()
        if p.lexer.has_newline_before {
            is_single_line = false
        }
    }
    if p.lexer.has_newline_before {
        is_single_line = false
    }
    p.lexer.expect(js_lexer::T_CLOSE_BRACE)
    return (items, is_single_line)
}

function (p: &Parser).parse_export_clause() -> ([js_ast::ClauseItem], boolean) {
    let mutable items = ([js_ast::ClauseItem])::with_length(0)
    let mutable first_non_identifier_loc = logger::Loc {}
    p.lexer.expect(js_lexer::T_OPEN_BRACE)
    let mutable is_single_line = not p.lexer.has_newline_before
    while p.lexer.token != js_lexer::T_CLOSE_BRACE {
        let mutable alias_ = p.parse_clause_alias("export")
        let mutable alias_loc = p.lexer.loc()
        let name = js_ast::LocRef { loc: alias_loc, ref: p.store_name_in_ref(alias_) }
        let original_name = alias_
        if (p.lexer.token != js_lexer::T_IDENTIFIER) and (first_non_identifier_loc.start == 0) {
            first_non_identifier_loc = p.lexer.loc()
        }
        p.lexer.next()
        if p.options.ts.parse and (alias_.string == "type") and (p.lexer.token != js_lexer::T_COMMA) and (p.lexer.token != js_lexer::T_CLOSE_BRACE) {
            if p.lexer.is_contextual_keyword("as") {
                p.lexer.next()
                if p.lexer.is_contextual_keyword("as") {
                    alias_ = p.parse_clause_alias("export")
                    alias_loc = p.lexer.loc()
                    p.lexer.next()
                    if (p.lexer.token != js_lexer::T_COMMA) and (p.lexer.token != js_lexer::T_CLOSE_BRACE) {
                        p.parse_clause_alias("export")
                        p.lexer.next()
                    } else {
                        items = items.appending(js_ast::ClauseItem { alias: alias_.string, alias_loc: alias_loc, name: name, original_name: original_name.string })
                    }
                } else if (p.lexer.token != js_lexer::T_COMMA) and (p.lexer.token != js_lexer::T_CLOSE_BRACE) {
                    alias_ = p.parse_clause_alias("export")
                    alias_loc = p.lexer.loc()
                    p.lexer.next()
                    items = items.appending(js_ast::ClauseItem { alias: alias_.string, alias_loc: alias_loc, name: name, original_name: original_name.string })
                }
            } else {
                if (p.lexer.token != js_lexer::T_IDENTIFIER) and (first_non_identifier_loc.start == 0) {
                    first_non_identifier_loc = p.lexer.loc()
                }
                p.parse_clause_alias("export")
                p.lexer.next()
                if p.lexer.is_contextual_keyword("as") {
                    p.lexer.next()
                    p.parse_clause_alias("export")
                    p.lexer.next()
                }
            }
        } else {
            if p.lexer.is_contextual_keyword("as") {
                p.lexer.next()
                alias_ = p.parse_clause_alias("export")
                alias_loc = p.lexer.loc()
                p.lexer.next()
            }
            items = items.appending(js_ast::ClauseItem { alias: alias_.string, alias_loc: alias_loc, name: name, original_name: original_name.string })
        }
        if p.lexer.token != js_lexer::T_COMMA {
            break
        }
        if p.lexer.has_newline_before {
            is_single_line = false
        }
        p.lexer.next()
        if p.lexer.has_newline_before {
            is_single_line = false
        }
    }
    if p.lexer.has_newline_before {
        is_single_line = false
    }
    p.lexer.expect(js_lexer::T_CLOSE_BRACE)
    if (first_non_identifier_loc.start != 0) and not p.lexer.is_contextual_keyword("from") {
        let r = js_lexer::range_of_identifier(p.source, first_non_identifier_loc)
        p.log.add_error(&p.tracker, r, fmt::sprintf("Expected identifier but found %q", p.source.text_for_range(r)))
        panic(js_lexer::LexerPanic {})
    }
    return (items, is_single_line)
}

function (mutable p: &Parser).parse_binding() -> js_ast::Binding {
    let loc = p.lexer.loc()
    when p.lexer.token is {
        js_lexer::T_IDENTIFIER => {
            let name = p.lexer.identifier
            if ((p.fn_or_arrow_data_parse.await != ALLOW_IDENT) and (name.string == "await")) or ((p.fn_or_arrow_data_parse.yield != ALLOW_IDENT) and (name.string == "yield")) {
                p.log.add_error(&p.tracker, p.lexer.range(), fmt::sprintf("Cannot use %q as an identifier here:", name.string))
            }
            let ref = p.store_name_in_ref(name)
            p.lexer.next()
            return js_ast::Binding { loc: loc, data: &js_ast::BIdentifier { ref: ref } }
        }
        js_lexer::T_OPEN_BRACKET => {
            p.mark_syntax_feature(compat::DESTRUCTURING, p.lexer.range())
            p.lexer.next()
            let mutable is_single_line = not p.lexer.has_newline_before
            let mutable items = ([js_ast::ArrayBinding])::with_length(0)
            let mutable has_spread = false
            let old_allow_in = p.allow_in
            p.allow_in = true
            while p.lexer.token != js_lexer::T_CLOSE_BRACKET {
                let item_loc = p.save_expr_comments_here()
                if p.lexer.token == js_lexer::T_COMMA {
                    let binding = js_ast::Binding { loc: item_loc, data: js_ast::b_missing_shared }
                    items = items.appending(js_ast::ArrayBinding { binding: binding, loc: item_loc })
                } else {
                    if p.lexer.token == js_lexer::T_DOT_DOT_DOT {
                        p.lexer.next()
                        has_spread = true
                        if p.lexer.token != js_lexer::T_IDENTIFIER {
                            p.mark_syntax_feature(compat::NESTED_REST_BINDING, p.lexer.range())
                        }
                    }
                    p.save_expr_comments_here()
                    let binding_1 = p.parse_binding()
                    let mutable default_value_or_nil: js_ast::Expr = js_ast::Expr {}
                    if not has_spread and (p.lexer.token == js_lexer::T_EQUALS) {
                        p.lexer.next()
                        default_value_or_nil = p.parse_expr(js_ast::L_COMMA)
                    }
                    items = items.appending(js_ast::ArrayBinding { binding: binding_1, default_value_or_nil: default_value_or_nil, loc: item_loc })
                    if has_spread and (p.lexer.token == js_lexer::T_COMMA) {
                        p.log.add_error(&p.tracker, p.lexer.range(), "Unexpected \",\" after rest pattern")
                        panic(js_lexer::LexerPanic {})
                    }
                }
                if p.lexer.token != js_lexer::T_COMMA {
                    break
                }
                if p.lexer.has_newline_before {
                    is_single_line = false
                }
                p.lexer.next()
                if p.lexer.has_newline_before {
                    is_single_line = false
                }
            }
            p.allow_in = old_allow_in
            if p.lexer.has_newline_before {
                is_single_line = false
            }
            let close_bracket_loc = p.save_expr_comments_here()
            p.lexer.expect(js_lexer::T_CLOSE_BRACKET)
            return js_ast::Binding { loc: loc, data: &js_ast::BArray { items: items, has_spread: has_spread, is_single_line: is_single_line, close_bracket_loc: close_bracket_loc } }
        }
        js_lexer::T_OPEN_BRACE => {
            p.mark_syntax_feature(compat::DESTRUCTURING, p.lexer.range())
            p.lexer.next()
            let mutable is_single_line_1 = not p.lexer.has_newline_before
            let mutable properties = ([js_ast::PropertyBinding])::with_length(0)
            let old_allow_in_1 = p.allow_in
            p.allow_in = true
            while p.lexer.token != js_lexer::T_CLOSE_BRACE {
                p.save_expr_comments_here()
                let property = p.parse_property_binding()
                properties = properties.appending(property)
                if property.is_spread and (p.lexer.token == js_lexer::T_COMMA) {
                    p.log.add_error(&p.tracker, p.lexer.range(), "Unexpected \",\" after rest pattern")
                    panic(js_lexer::LexerPanic {})
                }
                if p.lexer.token != js_lexer::T_COMMA {
                    break
                }
                if p.lexer.has_newline_before {
                    is_single_line_1 = false
                }
                p.lexer.next()
                if p.lexer.has_newline_before {
                    is_single_line_1 = false
                }
            }
            p.allow_in = old_allow_in_1
            if p.lexer.has_newline_before {
                is_single_line_1 = false
            }
            let close_brace_loc = p.save_expr_comments_here()
            p.lexer.expect(js_lexer::T_CLOSE_BRACE)
            return js_ast::Binding { loc: loc, data: &js_ast::BObject { properties: properties, is_single_line: is_single_line_1, close_brace_loc: close_brace_loc } }
        }
    }
    p.lexer.expect(js_lexer::T_IDENTIFIER)
    return js_ast::Binding {}
}

function (mutable p: &Parser).parse_fn(name: &js_ast::LocRef, class_keyword: logger::Range, decorator_context: DecoratorContextFlags, data: FnOrArrowDataParse) -> (js_ast::Fn, boolean) {
    let mutable fn: js_ast::Fn = js_ast::Fn {}
    _ = fn
    let mutable had_body: boolean = false
    _ = had_body
    fn.name = name
    fn.has_rest_arg = false
    fn.is_async = data.await == ALLOW_EXPR
    fn.is_generator = data.yield == ALLOW_EXPR
    fn.arguments_ref = js_ast::invalid_ref
    fn.open_paren_loc = p.lexer.loc()
    p.lexer.expect(js_lexer::T_OPEN_PAREN)
    let old_fn_or_arrow_data = p.fn_or_arrow_data_parse
    if data.await == ALLOW_EXPR {
        p.fn_or_arrow_data_parse.await = FORBID_ALL
    } else {
        p.fn_or_arrow_data_parse.await = ALLOW_IDENT
    }
    if data.yield == ALLOW_EXPR {
        p.fn_or_arrow_data_parse.yield = FORBID_ALL
    } else {
        p.fn_or_arrow_data_parse.yield = ALLOW_IDENT
    }
    p.fn_or_arrow_data_parse.needs_async_loc.start = -1
    p.fn_or_arrow_data_parse.allow_super_call = data.allow_super_call
    p.fn_or_arrow_data_parse.allow_super_property = data.allow_super_property
    while p.lexer.token != js_lexer::T_CLOSE_PAREN {
        if p.options.ts.parse and (p.lexer.token == js_lexer::T_THIS) {
            p.lexer.next()
            if p.lexer.token == js_lexer::T_COLON {
                p.lexer.next()
                p.skip_type_script_type(js_ast::L_LOWEST)
            }
            if p.lexer.token != js_lexer::T_COMMA {
                break
            }
            p.lexer.next()
            continue
        }
        let mutable decorators: [js_ast::Expr] = nil
        if data.decorator_scope != nil {
            let old_await = p.fn_or_arrow_data_parse.await
            let old_needs_async_loc = p.fn_or_arrow_data_parse.needs_async_loc
            if old_fn_or_arrow_data.await == ALLOW_EXPR {
                p.fn_or_arrow_data_parse.await = ALLOW_EXPR
            } else {
                p.fn_or_arrow_data_parse.needs_async_loc = old_fn_or_arrow_data.needs_async_loc
            }
            decorators = p.parse_decorators(data.decorator_scope, class_keyword, decorator_context | DECORATOR_IN_FN_ARGS)
            p.fn_or_arrow_data_parse.await = old_await
            p.fn_or_arrow_data_parse.needs_async_loc = old_needs_async_loc
        }
        if not fn.has_rest_arg and (p.lexer.token == js_lexer::T_DOT_DOT_DOT) {
            p.mark_syntax_feature(compat::REST_ARGUMENT, p.lexer.range())
            p.lexer.next()
            fn.has_rest_arg = true
        }
        let mutable is_type_script_ctor_field = false
        let is_identifier = p.lexer.token == js_lexer::T_IDENTIFIER
        let mutable text = p.lexer.identifier.string
        let mutable arg = p.parse_binding()
        if p.options.ts.parse {
            if is_identifier and data.is_constructor {
                while (p.lexer.token == js_lexer::T_IDENTIFIER) or (p.lexer.token == js_lexer::T_OPEN_BRACE) or (p.lexer.token == js_lexer::T_OPEN_BRACKET) {
                    if (text != "public") and (text != "private") and (text != "protected") and (text != "readonly") and (text != "override") {
                        break
                    }
                    is_type_script_ctor_field = true
                    if p.lexer.token != js_lexer::T_IDENTIFIER {
                        p.lexer.expect(js_lexer::T_IDENTIFIER)
                    }
                    text = p.lexer.identifier.string
                    arg = p.parse_binding()
                }
            }
            if p.lexer.token == js_lexer::T_QUESTION {
                p.lexer.next()
            }
            if p.lexer.token == js_lexer::T_COLON {
                p.lexer.next()
                p.skip_type_script_type(js_ast::L_LOWEST)
            }
        }
        p.declare_binding(js_ast::SYMBOL_HOISTED, arg, ParseStmtOpts {})
        let mutable default_value_or_nil: js_ast::Expr = js_ast::Expr {}
        if not fn.has_rest_arg and (p.lexer.token == js_lexer::T_EQUALS) {
            p.mark_syntax_feature(compat::DEFAULT_ARGUMENT, p.lexer.range())
            p.lexer.next()
            default_value_or_nil = p.parse_expr(js_ast::L_COMMA)
        }
        fn.args = fn.args.appending(js_ast::Arg { decorators: decorators, binding: arg, default_or_nil: default_value_or_nil, is_type_script_ctor_field: is_type_script_ctor_field })
        if p.lexer.token != js_lexer::T_COMMA {
            break
        }
        if fn.has_rest_arg {
            if data.is_type_script_declare {
                p.lexer.next()
            } else {
                p.lexer.expect(js_lexer::T_CLOSE_PAREN)
            }
            break
        }
        p.lexer.next()
    }
    {
        let (_, ok) = p.current_scope.members["arguments"]
        if not ok {
            fn.arguments_ref = p.declare_symbol(js_ast::SYMBOL_ARGUMENTS, fn.open_paren_loc, "arguments")
            p.symbols[fn.arguments_ref.inner_index].flags |= js_ast::MUST_NOT_BE_RENAMED
        }
    }
    p.lexer.expect(js_lexer::T_CLOSE_PAREN)
    p.fn_or_arrow_data_parse = old_fn_or_arrow_data
    if p.options.ts.parse and (p.lexer.token == js_lexer::T_COLON) {
        p.lexer.next()
        p.skip_type_script_return_type()
    }
    if data.allow_missing_body_for_type_script and (p.lexer.token != js_lexer::T_OPEN_BRACE) {
        p.lexer.expect_or_insert_semicolon()
        return (fn, had_body)
    }
    fn.body = p.parse_fn_body(data)
    had_body = true
    return (fn, had_body)
}

type FnKind = uint8

const FN_STMT: FnKind = 0
const FN_EXPR: FnKind = 1

function (p: &Parser).validate_function_name(fn: js_ast::Fn, kind: FnKind) {
    if fn.name != nil {
        if fn.is_async and (p.symbols[fn.name.ref.inner_index].original_name == "await") {
            p.log.add_error(&p.tracker, js_lexer::range_of_identifier(p.source, fn.name.loc), "An async function cannot be named \"await\"")
        } else if fn.is_generator and (p.symbols[fn.name.ref.inner_index].original_name == "yield") and (kind == FN_EXPR) {
            p.log.add_error(&p.tracker, js_lexer::range_of_identifier(p.source, fn.name.loc), "A generator function expression cannot be named \"yield\"")
        }
    }
}

function (p: &Parser).validate_declared_symbol_name(loc: logger::Loc, name: string) {
    if js_lexer::strict_mode_reserved_words[name] {
        p.mark_strict_mode_feature(RESERVED_WORD, js_lexer::range_of_identifier(p.source, loc), name)
    } else if is_eval_or_arguments(name) {
        p.mark_strict_mode_feature(EVAL_OR_ARGUMENTS, js_lexer::range_of_identifier(p.source, loc), name)
    }
}

function (mutable p: &Parser).parse_class_stmt(loc: logger::Loc, opts: ParseStmtOpts) -> js_ast::Stmt {
    let mutable name: &js_ast::LocRef = nil
    let class_keyword = p.lexer.range()
    if p.lexer.token == js_lexer::T_CLASS {
        p.mark_syntax_feature(compat::CLASS, class_keyword)
        p.lexer.next()
    } else {
        p.lexer.expected(js_lexer::T_CLASS)
    }
    if not opts.is_name_optional or ((p.lexer.token == js_lexer::T_IDENTIFIER) and (not p.options.ts.parse or (p.lexer.identifier.string != "implements"))) {
        let name_loc = p.lexer.loc()
        let name_text = p.lexer.identifier.string
        p.lexer.expect(js_lexer::T_IDENTIFIER)
        if (p.fn_or_arrow_data_parse.await != ALLOW_IDENT) and (name_text == "await") {
            p.log.add_error(&p.tracker, js_lexer::range_of_identifier(p.source, name_loc), "Cannot use \"await\" as an identifier here:")
        }
        name = &js_ast::LocRef { loc: name_loc, ref: js_ast::invalid_ref }
        if not opts.is_type_script_declare {
            name.ref = p.declare_symbol(js_ast::SYMBOL_CLASS, name_loc, name_text)
        }
    }
    if p.options.ts.parse {
        p.skip_type_script_type_parameters(ALLOW_IN_OUT_VARIANCE_ANNOTATIONS | ALLOW_CONST_MODIFIER)
    }
    let mutable class_opts = ParseClassOpts { decorator_scope: p.current_scope, is_type_script_declare: opts.is_type_script_declare }
    if opts.decorators != nil {
        class_opts.decorators = opts.decorators.values
    }
    let scope_index = p.push_scope_for_parse_pass(js_ast::SCOPE_CLASS_NAME, loc)
    let class = p.parse_class(class_keyword, name, class_opts)
    if opts.is_type_script_declare {
        p.pop_and_discard_scope(scope_index)
        if opts.is_namespace_scope and opts.is_export {
            p.has_non_local_export_declare_inside_namespace = true
        }
        return js_ast::Stmt { loc: loc, data: &js_ast::STypeScript {} }
    }
    p.pop_scope()
    return js_ast::Stmt { loc: loc, data: &js_ast::SClass { class: class, is_export: opts.is_export } }
}

function (p: &Parser).parse_class_expr(loc: logger::Loc, decorators: [js_ast::Expr]) -> js_ast::Expr {
    let class_keyword = p.lexer.range()
    p.mark_syntax_feature(compat::CLASS, class_keyword)
    p.lexer.next()
    let mutable name: &js_ast::LocRef = nil
    let opts = ParseClassOpts { decorators: decorators, decorator_scope: p.current_scope, decorator_context: DECORATOR_IN_CLASS_EXPR }
    p.push_scope_for_parse_pass(js_ast::SCOPE_CLASS_NAME, loc)
    if p.lexer.token == js_lexer::T_IDENTIFIER {
        {
            let name_text = p.lexer.identifier.string
            if not p.options.ts.parse or (name_text != "implements") {
                if (p.fn_or_arrow_data_parse.await != ALLOW_IDENT) and (name_text == "await") {
                    p.log.add_error(&p.tracker, p.lexer.range(), "Cannot use \"await\" as an identifier here:")
                }
                name = &js_ast::LocRef { loc: p.lexer.loc(), ref: p.new_symbol(js_ast::SYMBOL_OTHER, name_text) }
                p.lexer.next()
            }
        }
    }
    if p.options.ts.parse {
        p.skip_type_script_type_parameters(ALLOW_IN_OUT_VARIANCE_ANNOTATIONS | ALLOW_CONST_MODIFIER)
    }
    let class = p.parse_class(class_keyword, name, opts)
    p.pop_scope()
    return js_ast::Expr { loc: loc, data: &js_ast::EClass { class: class } }
}

struct ParseClassOpts {
    decorators: [js_ast::Expr],
    decorator_scope: &js_ast::Scope,
    decorator_context: DecoratorContextFlags,
    is_type_script_declare: boolean,
}

// By the time we call this, the identifier and type parameters have already
// been parsed. We need to start parsing from the "extends" clause.
function (mutable p: &Parser).parse_class(class_keyword: logger::Range, name: &js_ast::LocRef, class_opts: ParseClassOpts) -> js_ast::Class {
    let mutable extends_or_nil: js_ast::Expr = js_ast::Expr {}
    if p.lexer.token == js_lexer::T_EXTENDS {
        p.lexer.next()
        extends_or_nil = p.parse_expr(js_ast::L_NEW)
        if p.options.ts.parse {
            p.skip_type_script_type_arguments(SkipTypeScriptTypeArgumentsOpts {})
        }
    }
    if p.options.ts.parse and p.lexer.is_contextual_keyword("implements") {
        p.lexer.next()
        loop {
            p.skip_type_script_type(js_ast::L_LOWEST)
            if p.lexer.token != js_lexer::T_COMMA {
                break
            }
            p.lexer.next()
        }
    }
    let body_loc = p.lexer.loc()
    p.lexer.expect(js_lexer::T_OPEN_BRACE)
    let mutable properties = ([js_ast::Property])::with_length(0)
    let old_allow_in = p.allow_in
    let old_allow_private_identifiers = p.allow_private_identifiers
    p.allow_in = true
    p.allow_private_identifiers = true
    let scope_index = p.push_scope_for_parse_pass(js_ast::SCOPE_CLASS_BODY, body_loc)
    let mutable opts = PropertyOpts { is_class: true, decorator_scope: class_opts.decorator_scope, decorator_context: class_opts.decorator_context, class_has_extends: extends_or_nil.data != nil, class_keyword: class_keyword }
    let mutable has_constructor = false
    while p.lexer.token != js_lexer::T_CLOSE_BRACE {
        if p.lexer.token == js_lexer::T_SEMICOLON {
            p.lexer.next()
            continue
        }
        let first_decorator_loc = p.lexer.loc()
        opts.decorators = p.parse_decorators(opts.decorator_scope, class_keyword, opts.decorator_context)
        {
            let (property, ok) = p.parse_property(p.save_expr_comments_here(), js_ast::PROPERTY_NORMAL, opts, nil)
            if ok {
                properties = properties.appending(property)
                {
                    let (key, ok_1) = try_as<&js_ast::EString>(property.key.data)
                    if ok_1 and helpers::utf16_equals_string(key.value, "constructor") {
                        if opts.decorators.length() > 0 {
                            p.log.add_error(&p.tracker, logger::Range { loc: first_decorator_loc }, "Decorators are not allowed on class constructors")
                        }
                        if property.flags.has(js_ast::PROPERTY_IS_METHOD) and not property.flags.has(js_ast::PROPERTY_IS_STATIC) and not property.flags.has(js_ast::PROPERTY_IS_COMPUTED) {
                            if has_constructor {
                                p.log.add_error(&p.tracker, js_lexer::range_of_identifier(p.source, property.key.loc), "Classes cannot contain more than one constructor")
                            }
                            has_constructor = true
                        }
                    }
                }
            }
        }
    }
    if class_opts.is_type_script_declare {
        p.pop_and_discard_scope(scope_index)
    } else {
        p.pop_scope()
    }
    p.allow_in = old_allow_in
    p.allow_private_identifiers = old_allow_private_identifiers
    let close_brace_loc = p.save_expr_comments_here()
    p.lexer.expect(js_lexer::T_CLOSE_BRACE)
    return js_ast::Class { class_keyword: class_keyword, decorators: class_opts.decorators, name: name, extends_or_nil: extends_or_nil, body_loc: body_loc, properties: properties, close_brace_loc: close_brace_loc }
}

function (p: &Parser).parse_label_name() -> &js_ast::LocRef {
    if (p.lexer.token != js_lexer::T_IDENTIFIER) or p.lexer.has_newline_before {
        return nil
    }
    let name = js_ast::LocRef { loc: p.lexer.loc(), ref: p.store_name_in_ref(p.lexer.identifier) }
    p.lexer.next()
    return &name
}

function (p: &Parser).parse_path() -> (logger::Loc, string, &ast::ImportAssertions, ast::ImportRecordFlags) {
    let mutable flags: ast::ImportRecordFlags = 0
    let path_loc = p.lexer.loc()
    let path_text = helpers::utf16_to_string(p.lexer.string_literal())
    if p.lexer.token == js_lexer::T_NO_SUBSTITUTION_TEMPLATE_LITERAL {
        p.lexer.next()
    } else {
        p.lexer.expect(js_lexer::T_STRING_LITERAL)
    }
    let mutable assertions: &ast::ImportAssertions = nil
    if not p.lexer.has_newline_before and p.lexer.is_contextual_keyword("assert") {
        let mutable entries: [ast::AssertEntry] = nil
        let mutable duplicates = ({string: logger::Range})::new()
        let assert_loc = p.save_expr_comments_here()
        p.lexer.next()
        let open_brace_loc = p.save_expr_comments_here()
        p.lexer.expect(js_lexer::T_OPEN_BRACE)
        while p.lexer.token != js_lexer::T_CLOSE_BRACE {
            let key_loc = p.save_expr_comments_here()
            let mutable prefer_quoted_key = false
            let mutable key: [uint16] = nil
            let mutable key_text: string = ""
            if p.lexer.is_identifier_or_keyword() {
                key_text = p.lexer.identifier.string
                key = helpers::string_to_utf16(key_text)
            } else if p.lexer.token == js_lexer::T_STRING_LITERAL {
                key = p.lexer.string_literal()
                key_text = helpers::utf16_to_string(key)
                prefer_quoted_key = not p.options.minify_syntax
            } else {
                p.lexer.expect(js_lexer::T_IDENTIFIER)
            }
            {
                let (prev_range, ok) = duplicates[key_text]
                if ok {
                    p.log.add_error_with_notes(&p.tracker, p.lexer.range(), fmt::sprintf("Duplicate import assertion %q", key_text), ([logger::MsgData]) { p.tracker.msg_data(prev_range, fmt::sprintf("The first %q was here:", key_text)) })
                }
            }
            duplicates[key_text] = p.lexer.range()
            p.lexer.next()
            p.lexer.expect(js_lexer::T_COLON)
            let value_loc = p.save_expr_comments_here()
            let value = p.lexer.string_literal()
            p.lexer.expect(js_lexer::T_STRING_LITERAL)
            entries = entries.appending(ast::AssertEntry { key: key, key_loc: key_loc, value: value, value_loc: value_loc, prefer_quoted_key: prefer_quoted_key })
            if helpers::utf16_equals_string(key, "type") and helpers::utf16_equals_string(value, "json") {
                flags |= ast::ASSERT_TYPE_JSON
            }
            if p.lexer.token != js_lexer::T_COMMA {
                break
            }
            p.lexer.next()
        }
        let close_brace_loc = p.save_expr_comments_here()
        p.lexer.expect(js_lexer::T_CLOSE_BRACE)
        assertions = &ast::ImportAssertions { entries: entries, assert_loc: assert_loc, inner_open_brace_loc: open_brace_loc, inner_close_brace_loc: close_brace_loc }
    }
    return (path_loc, path_text, assertions, flags)
}

// This assumes the "function" token has already been parsed
function (mutable p: &Parser).parse_fn_stmt(loc: logger::Loc, opts: ParseStmtOpts, is_async: boolean, async_range: logger::Range) -> js_ast::Stmt {
    let is_generator = p.lexer.token == js_lexer::T_ASTERISK
    let mutable has_error = false
    if is_async {
        has_error = p.mark_async_fn(async_range, is_generator)
    }
    if is_generator {
        if not has_error {
            p.mark_syntax_feature(compat::GENERATOR, p.lexer.range())
        }
        p.lexer.next()
    }
    when opts.lexical_decl is {
        LEXICAL_DECL_FORBID => {
            p.forbid_lexical_decl(loc)
        }
        LEXICAL_DECL_ALLOW_FN_INSIDE_IF | LEXICAL_DECL_ALLOW_FN_INSIDE_LABEL => {
            if opts.is_type_script_declare or is_generator or is_async {
                p.forbid_lexical_decl(loc)
            }
        }
    }
    let mutable name: &js_ast::LocRef = nil
    let mutable name_text: string = ""
    if not opts.is_name_optional or (p.lexer.token == js_lexer::T_IDENTIFIER) {
        let name_loc = p.lexer.loc()
        name_text = p.lexer.identifier.string
        if not is_async and (p.fn_or_arrow_data_parse.await != ALLOW_IDENT) and (name_text == "await") {
            p.log.add_error(&p.tracker, js_lexer::range_of_identifier(p.source, name_loc), "Cannot use \"await\" as an identifier here:")
        }
        p.lexer.expect(js_lexer::T_IDENTIFIER)
        name = &js_ast::LocRef { loc: name_loc, ref: js_ast::invalid_ref }
    }
    if p.options.ts.parse {
        p.skip_type_script_type_parameters(ALLOW_CONST_MODIFIER)
    }
    let mutable if_stmt_scope_index: integer = 0
    let has_if_scope = opts.lexical_decl == LEXICAL_DECL_ALLOW_FN_INSIDE_IF
    if has_if_scope {
        if_stmt_scope_index = p.push_scope_for_parse_pass(js_ast::SCOPE_BLOCK, loc)
    }
    let scope_index = p.push_scope_for_parse_pass(js_ast::SCOPE_FUNCTION_ARGS, p.lexer.loc())
    let mutable await = ALLOW_IDENT
    let mutable yield = ALLOW_IDENT
    if is_async {
        await = ALLOW_EXPR
    }
    if is_generator {
        yield = ALLOW_EXPR
    }
    let (mutable fn, had_body) = p.parse_fn(name, logger::Range {}, 0, FnOrArrowDataParse { needs_async_loc: loc, async_range: async_range, await: await, yield: yield, is_type_script_declare: opts.is_type_script_declare, allow_missing_body_for_type_script: p.options.ts.parse })
    if opts.is_type_script_declare or not had_body {
        p.pop_and_discard_scope(scope_index)
        if has_if_scope {
            p.pop_and_discard_scope(if_stmt_scope_index)
        }
        if opts.is_type_script_declare and opts.is_namespace_scope and opts.is_export {
            p.has_non_local_export_declare_inside_namespace = true
        }
        return js_ast::Stmt { loc: loc, data: &js_ast::STypeScript {} }
    }
    p.pop_scope()
    if name != nil {
        let mutable kind = js_ast::SYMBOL_HOISTED_FUNCTION
        if is_generator or is_async {
            kind = js_ast::SYMBOL_GENERATOR_OR_ASYNC_FUNCTION
        }
        name.ref = p.declare_symbol(kind, name.loc, name_text)
    }
    if has_if_scope {
        p.pop_scope()
    }
    fn.has_if_scope = has_if_scope
    p.validate_function_name(fn, FN_STMT)
    return js_ast::Stmt { loc: loc, data: &js_ast::SFunction { fn: fn, is_export: opts.is_export } }
}

struct DeferredDecorators {
    values: [js_ast::Expr],
    scope_index: integer,
    first_at_loc: logger::Loc,
}

type DecoratorContextFlags = uint8

const DECORATOR_BEFORE_CLASS_EXPR = 1 << 0
const DECORATOR_IN_CLASS_EXPR = 1 << 1
const DECORATOR_IN_FN_ARGS = 1 << 2

function (mutable p: &Parser).parse_decorators(decorator_scope: &js_ast::Scope, class_keyword: logger::Range, context: DecoratorContextFlags) -> [js_ast::Expr] {
    let mutable decorators: [js_ast::Expr] = nil
    _ = decorators
    if p.lexer.token == js_lexer::T_AT {
        if p.options.ts.parse {
            if (context & DECORATOR_IN_CLASS_EXPR) != 0 {
                p.lexer.add_range_error_with_notes(p.lexer.range(), "Experimental decorators can only be used with class declarations in TypeScript", ([logger::MsgData]) { p.tracker.msg_data(class_keyword, "This is a class expression, not a class declaration:") })
            } else if (context & DECORATOR_BEFORE_CLASS_EXPR) != 0 {
                p.log.add_error(&p.tracker, p.lexer.range(), "Experimental decorators cannot be used in expression position in TypeScript")
            }
        } else {
            if (context & DECORATOR_IN_FN_ARGS) != 0 {
                p.log.add_error(&p.tracker, p.lexer.range(), "Parameter decorators are not allowed in JavaScript")
            } else {
                p.log.add_error(&p.tracker, p.lexer.range(), "JavaScript decorators are not currently supported")
            }
        }
    }
    let old_scope = p.current_scope
    p.current_scope = decorator_scope
    while p.lexer.token == js_lexer::T_AT {
        p.lexer.next()
        let value = p.parse_expr_with_flags(js_ast::L_NEW, EXPR_FLAG_DECORATOR)
        decorators = decorators.appending(value)
    }
    p.current_scope = old_scope
    return decorators
}

function (p: &Parser).log_decorator_without_following_class_error(first_at_loc: logger::Loc, scope_index: integer) {
    let mutable found = fmt::sprintf("%q", p.lexer.raw())
    if p.lexer.token == js_lexer::T_END_OF_FILE {
        found = "end of file"
    }
    p.lexer.add_range_error_with_notes(p.lexer.range(), fmt::sprintf("Expected \"class\" after decorator but found %s", found), ([logger::MsgData]) { p.tracker.msg_data(logger::Range { loc: first_at_loc, len: 1 }, "The preceding decorator is here:"), logger::MsgData { text: "Decorators can only be used with class declarations." } })
    p.discard_scopes_up_to(scope_index)
}

type LexicalDecl = uint8

const LEXICAL_DECL_FORBID: LexicalDecl = 0
const LEXICAL_DECL_ALLOW_ALL: LexicalDecl = 1
const LEXICAL_DECL_ALLOW_FN_INSIDE_IF: LexicalDecl = 2
const LEXICAL_DECL_ALLOW_FN_INSIDE_LABEL: LexicalDecl = 3

struct ParseStmtOpts {
    decorators: &DeferredDecorators,
    lexical_decl: LexicalDecl,
    is_module_scope: boolean,
    is_namespace_scope: boolean,
    is_export: boolean,
    is_name_optional: boolean,
    is_type_script_declare: boolean,
    is_for_loop_init: boolean,
    is_for_await_loop_init: boolean,
    allow_directive_prologue: boolean,
}

function (mutable p: &Parser).parse_stmt(mutable opts: ParseStmtOpts) -> js_ast::Stmt {
    let loc = p.lexer.loc()
    p.lexer.comments_before_token = p.lexer.comments_before_token[..<0]
    when p.lexer.token is {
        js_lexer::T_SEMICOLON => {
            p.lexer.next()
            return js_ast::Stmt { loc: loc, data: js_ast::s_empty_shared }
        }
        js_lexer::T_EXPORT => {
            let previous_export_keyword = p.esm_export_keyword
            if opts.is_module_scope {
                p.esm_export_keyword = p.lexer.range()
            } else if not opts.is_namespace_scope {
                p.lexer.unexpected()
            }
            p.lexer.next()
            if (opts.decorators != nil) and (p.lexer.token != js_lexer::T_CLASS) and (p.lexer.token != js_lexer::T_DEFAULT) and not p.lexer.is_contextual_keyword("abstract") and not p.lexer.is_contextual_keyword("declare") {
                p.log_decorator_without_following_class_error(opts.decorators.first_at_loc, opts.decorators.scope_index)
            }
            when p.lexer.token is {
                js_lexer::T_CLASS | js_lexer::T_CONST | js_lexer::T_FUNCTION | js_lexer::T_VAR => {
                    opts.is_export = true
                    return p.parse_stmt(opts)
                }
                js_lexer::T_IMPORT => {
                    if p.options.ts.parse and (opts.is_module_scope or opts.is_namespace_scope) {
                        opts.is_export = true
                        return p.parse_stmt(opts)
                    }
                    p.lexer.unexpected()
                    return js_ast::Stmt {}
                }
                js_lexer::T_ENUM => {
                    if not p.options.ts.parse {
                        p.lexer.unexpected()
                    }
                    opts.is_export = true
                    return p.parse_stmt(opts)
                }
                js_lexer::T_IDENTIFIER => {
                    if p.lexer.is_contextual_keyword("let") {
                        opts.is_export = true
                        return p.parse_stmt(opts)
                    }
                    if p.lexer.is_contextual_keyword("as") {
                        p.lexer.next()
                        p.lexer.expect_contextual_keyword("namespace")
                        p.lexer.expect(js_lexer::T_IDENTIFIER)
                        p.lexer.expect_or_insert_semicolon()
                        return js_ast::Stmt { loc: loc, data: &js_ast::STypeScript {} }
                    }
                    if p.lexer.is_contextual_keyword("async") {
                        let async_range = p.lexer.range()
                        p.lexer.next()
                        if p.lexer.has_newline_before {
                            p.log.add_error(&p.tracker, logger::Range { loc: logger::Loc { start: async_range.end() } }, "Unexpected newline after \"async\"")
                            panic(js_lexer::LexerPanic {})
                        }
                        p.lexer.expect(js_lexer::T_FUNCTION)
                        opts.is_export = true
                        return p.parse_fn_stmt(loc, opts, true, async_range)
                    }
                    if p.options.ts.parse {
                        when p.lexer.identifier.string is {
                            "type" => {
                                let type_range = p.lexer.range()
                                p.lexer.next()
                                if p.lexer.has_newline_before {
                                    p.log.add_error(&p.tracker, logger::Range { loc: logger::Loc { start: type_range.end() } }, "Unexpected newline after \"type\"")
                                    panic(js_lexer::LexerPanic {})
                                }
                                p.skip_type_script_type_stmt(ParseStmtOpts { is_module_scope: opts.is_module_scope, is_export: true })
                                return js_ast::Stmt { loc: loc, data: &js_ast::STypeScript {} }
                            }
                            "namespace" | "abstract" | "module" | "interface" => {
                                opts.is_export = true
                                return p.parse_stmt(opts)
                            }
                            "declare" => {
                                opts.is_export = true
                                opts.lexical_decl = LEXICAL_DECL_ALLOW_ALL
                                opts.is_type_script_declare = true
                                return p.parse_stmt(opts)
                            }
                        }
                    }
                    p.lexer.unexpected()
                    return js_ast::Stmt {}
                }
                js_lexer::T_DEFAULT => {
                    if not opts.is_module_scope and (not opts.is_namespace_scope or not opts.is_type_script_declare) {
                        p.lexer.unexpected()
                    }
                    let default_loc = p.lexer.loc()
                    p.lexer.next()
                    let create_default_name = function() -> js_ast::LocRef {
                        let default_name = js_ast::LocRef { loc: default_loc, ref: p.new_symbol(js_ast::SYMBOL_OTHER, "default") }
                        p.current_scope.generated = p.current_scope.generated.appending(default_name.ref)
                        return default_name
                    }
                    if (opts.decorators != nil) and (p.lexer.token != js_lexer::T_CLASS) and not p.lexer.is_contextual_keyword("abstract") {
                        p.log_decorator_without_following_class_error(opts.decorators.first_at_loc, opts.decorators.scope_index)
                    }
                    if p.lexer.is_contextual_keyword("async") {
                        let async_range_1 = p.lexer.range()
                        p.lexer.next()
                        if (p.lexer.token == js_lexer::T_FUNCTION) and not p.lexer.has_newline_before {
                            p.lexer.next()
                            let mutable stmt = p.parse_fn_stmt(loc, ParseStmtOpts { is_name_optional: true, lexical_decl: LEXICAL_DECL_ALLOW_ALL }, true, async_range_1)
                            {
                                let (_, ok) = try_as<&js_ast::STypeScript>(stmt.data)
                                if ok {
                                    return stmt
                                }
                            }
                            let mutable default_name_1: js_ast::LocRef = js_ast::LocRef {}
                            {
                                let (s, ok_1) = try_as<&js_ast::SFunction>(stmt.data)
                                if ok_1 and (s.fn.name != nil) {
                                    default_name_1 = js_ast::LocRef { loc: default_loc, ref: s.fn.name.ref }
                                } else {
                                    default_name_1 = create_default_name()
                                }
                            }
                            return js_ast::Stmt { loc: loc, data: &js_ast::SExportDefault { default_name: default_name_1, value: stmt } }
                        }
                        let mutable default_name_2 = create_default_name()
                        let mutable expr = p.parse_suffix(p.parse_async_prefix_expr(async_range_1, js_ast::L_COMMA, 0), js_ast::L_COMMA, nil, 0)
                        p.lexer.expect_or_insert_semicolon()
                        return js_ast::Stmt { loc: loc, data: &js_ast::SExportDefault { default_name: default_name_2, value: js_ast::Stmt { loc: loc, data: &js_ast::SExpr { value: expr } } } }
                    }
                    if (p.lexer.token == js_lexer::T_FUNCTION) or (p.lexer.token == js_lexer::T_CLASS) or p.lexer.is_contextual_keyword("interface") {
                        let mutable stmt_1 = p.parse_stmt(ParseStmtOpts { decorators: opts.decorators, is_name_optional: true, lexical_decl: LEXICAL_DECL_ALLOW_ALL })
                        {
                            let (_, ok_2) = try_as<&js_ast::STypeScript>(stmt_1.data)
                            if ok_2 {
                                return stmt_1
                            }
                        }
                        let mutable default_name_3: js_ast::LocRef = js_ast::LocRef {}
                        when stmt_1.data is {
                            &js_ast::SFunction as s_1 => {
                                if s_1.fn.name != nil {
                                    default_name_3 = js_ast::LocRef { loc: default_loc, ref: s_1.fn.name.ref }
                                } else {
                                    default_name_3 = create_default_name()
                                }
                            }
                            &js_ast::SClass as s_1 => {
                                if s_1.class.name != nil {
                                    default_name_3 = js_ast::LocRef { loc: default_loc, ref: s_1.class.name.ref }
                                } else {
                                    default_name_3 = create_default_name()
                                }
                            }
                            _ => {
                                panic("Internal error")
                            }
                        }
                        return js_ast::Stmt { loc: loc, data: &js_ast::SExportDefault { default_name: default_name_3, value: stmt_1 } }
                    }
                    let is_identifier = p.lexer.token == js_lexer::T_IDENTIFIER
                    let name = p.lexer.identifier.string
                    let mutable expr_1 = p.parse_expr(js_ast::L_COMMA)
                    if p.options.ts.parse and is_identifier and (name == "abstract") {
                        {
                            let (_, ok_3) = try_as<&js_ast::EIdentifier>(expr_1.data)
                            if ok_3 and ((p.lexer.token == js_lexer::T_CLASS) or (opts.decorators != nil)) {
                                let mutable stmt_2 = p.parse_class_stmt(loc, ParseStmtOpts { decorators: opts.decorators, is_name_optional: true })
                                let mutable default_name_4: js_ast::LocRef = js_ast::LocRef {}
                                {
                                    let (s_2, ok_4) = try_as<&js_ast::SClass>(stmt_2.data)
                                    if ok_4 and (s_2.class.name != nil) {
                                        default_name_4 = js_ast::LocRef { loc: default_loc, ref: s_2.class.name.ref }
                                    } else {
                                        default_name_4 = create_default_name()
                                    }
                                }
                                return js_ast::Stmt { loc: loc, data: &js_ast::SExportDefault { default_name: default_name_4, value: stmt_2 } }
                            }
                        }
                    }
                    p.lexer.expect_or_insert_semicolon()
                    let mutable default_name_5 = create_default_name()
                    return js_ast::Stmt { loc: loc, data: &js_ast::SExportDefault { default_name: default_name_5, value: js_ast::Stmt { loc: loc, data: &js_ast::SExpr { value: expr_1 } } } }
                }
                js_lexer::T_ASTERISK => {
                    if not opts.is_module_scope and (not opts.is_namespace_scope or not opts.is_type_script_declare) {
                        p.lexer.unexpected()
                    }
                    p.lexer.next()
                    let mutable namespace_ref: js_ast::Ref = js_ast::Ref {}
                    let mutable alias_: &js_ast::ExportStarAlias = nil
                    let mutable path_loc: logger::Loc = logger::Loc {}
                    let mutable path_text: string = ""
                    let mutable assertions: &ast::ImportAssertions = nil
                    let mutable flags: ast::ImportRecordFlags = 0
                    if p.lexer.is_contextual_keyword("as") {
                        p.lexer.next()
                        let name_1 = p.parse_clause_alias("export")
                        namespace_ref = p.store_name_in_ref(name_1)
                        alias_ = &js_ast::ExportStarAlias { loc: p.lexer.loc(), original_name: name_1.string }
                        p.lexer.next()
                        p.lexer.expect_contextual_keyword("from")
                        (path_loc, path_text, assertions, flags) = p.parse_path()
                    } else {
                        p.lexer.expect_contextual_keyword("from")
                        (path_loc, path_text, assertions, flags) = p.parse_path()
                        let name_2 = js_ast::generate_non_unique_name_from_path(path_text) + "_star"
                        namespace_ref = p.store_name_in_ref(js_lexer::MaybeSubstring { string: name_2 })
                    }
                    let import_record_index = p.add_import_record(ast::IMPORT_STMT, path_loc, path_text, assertions, flags)
                    p.current_scope.is_after_const_local_prefix = true
                    p.lexer.expect_or_insert_semicolon()
                    return js_ast::Stmt { loc: loc, data: &js_ast::SExportStar { namespace_ref: namespace_ref, alias: alias_, import_record_index: import_record_index } }
                }
                js_lexer::T_OPEN_BRACE => {
                    if not opts.is_module_scope and (not opts.is_namespace_scope or not opts.is_type_script_declare) {
                        p.lexer.unexpected()
                    }
                    let (items, is_single_line) = p.parse_export_clause()
                    if p.lexer.is_contextual_keyword("from") {
                        p.lexer.next()
                        let (mutable path_loc_1, mutable path_text_1, mutable assertions_1, mutable flags_1) = p.parse_path()
                        let import_record_index_1 = p.add_import_record(ast::IMPORT_STMT, path_loc_1, path_text_1, assertions_1, flags_1)
                        let name_3 = "import_" + js_ast::generate_non_unique_name_from_path(path_text_1)
                        let mutable namespace_ref_1 = p.store_name_in_ref(js_lexer::MaybeSubstring { string: name_3 })
                        p.current_scope.is_after_const_local_prefix = true
                        p.lexer.expect_or_insert_semicolon()
                        return js_ast::Stmt { loc: loc, data: &js_ast::SExportFrom { items: items, namespace_ref: namespace_ref_1, import_record_index: import_record_index_1, is_single_line: is_single_line } }
                    }
                    p.lexer.expect_or_insert_semicolon()
                    return js_ast::Stmt { loc: loc, data: &js_ast::SExportClause { items: items, is_single_line: is_single_line } }
                }
                js_lexer::T_EQUALS => {
                    p.esm_export_keyword = previous_export_keyword
                    if p.options.ts.parse {
                        p.lexer.next()
                        let mutable value = p.parse_expr(js_ast::L_LOWEST)
                        p.lexer.expect_or_insert_semicolon()
                        return js_ast::Stmt { loc: loc, data: &js_ast::SExportEquals { value: value } }
                    }
                    p.lexer.unexpected()
                    return js_ast::Stmt {}
                }
                _ => {
                    p.lexer.unexpected()
                    return js_ast::Stmt {}
                }
            }
        }
        js_lexer::T_FUNCTION => {
            p.lexer.next()
            return p.parse_fn_stmt(loc, opts, false, logger::Range {})
        }
        js_lexer::T_ENUM => {
            if not p.options.ts.parse {
                p.lexer.unexpected()
            }
            return p.parse_type_script_enum_stmt(loc, opts)
        }
        js_lexer::T_AT => {
            let scope_index = p.scopes_in_order.length()
            let decorators = p.parse_decorators(p.current_scope, logger::Range {}, 0)
            opts.decorators = &DeferredDecorators { first_at_loc: loc, values: decorators, scope_index: scope_index }
            if (p.lexer.token != js_lexer::T_CLASS) and (p.lexer.token != js_lexer::T_EXPORT) and (not p.options.ts.parse or (not p.lexer.is_contextual_keyword("abstract") and not p.lexer.is_contextual_keyword("declare"))) {
                p.log_decorator_without_following_class_error(opts.decorators.first_at_loc, opts.decorators.scope_index)
            }
            return p.parse_stmt(opts)
        }
        js_lexer::T_CLASS => {
            if opts.lexical_decl != LEXICAL_DECL_ALLOW_ALL {
                p.forbid_lexical_decl(loc)
            }
            return p.parse_class_stmt(loc, opts)
        }
        js_lexer::T_VAR => {
            p.lexer.next()
            let mutable decls = p.parse_and_declare_decls(js_ast::SYMBOL_HOISTED, opts)
            p.lexer.expect_or_insert_semicolon()
            return js_ast::Stmt { loc: loc, data: &js_ast::SLocal { kind: js_ast::LOCAL_VAR, decls: decls, is_export: opts.is_export } }
        }
        js_lexer::T_CONST => {
            if opts.lexical_decl != LEXICAL_DECL_ALLOW_ALL {
                p.forbid_lexical_decl(loc)
            }
            p.mark_syntax_feature(compat::CONST_AND_LET, p.lexer.range())
            p.lexer.next()
            if p.options.ts.parse and (p.lexer.token == js_lexer::T_ENUM) {
                return p.parse_type_script_enum_stmt(loc, opts)
            }
            let mutable decls_1 = p.parse_and_declare_decls(js_ast::SYMBOL_CONST, opts)
            p.lexer.expect_or_insert_semicolon()
            if not opts.is_type_script_declare {
                p.require_initializers(decls_1)
            }
            return js_ast::Stmt { loc: loc, data: &js_ast::SLocal { kind: js_ast::LOCAL_CONST, decls: decls_1, is_export: opts.is_export } }
        }
        js_lexer::T_IF => {
            p.lexer.next()
            p.lexer.expect(js_lexer::T_OPEN_PAREN)
            let test = p.parse_expr(js_ast::L_LOWEST)
            p.lexer.expect(js_lexer::T_CLOSE_PAREN)
            let yes = p.parse_stmt(ParseStmtOpts { lexical_decl: LEXICAL_DECL_ALLOW_FN_INSIDE_IF })
            let mutable no_or_nil: js_ast::Stmt = js_ast::Stmt {}
            if p.lexer.token == js_lexer::T_ELSE {
                p.lexer.next()
                no_or_nil = p.parse_stmt(ParseStmtOpts { lexical_decl: LEXICAL_DECL_ALLOW_FN_INSIDE_IF })
            }
            return js_ast::Stmt { loc: loc, data: &js_ast::SIf { test: test, yes: yes, no_or_nil: no_or_nil } }
        }
        js_lexer::T_DO => {
            p.lexer.next()
            let mutable body = p.parse_stmt(ParseStmtOpts {})
            p.lexer.expect(js_lexer::T_WHILE)
            p.lexer.expect(js_lexer::T_OPEN_PAREN)
            let test_1 = p.parse_expr(js_ast::L_LOWEST)
            p.lexer.expect(js_lexer::T_CLOSE_PAREN)
            if p.lexer.token == js_lexer::T_SEMICOLON {
                p.lexer.next()
            }
            return js_ast::Stmt { loc: loc, data: &js_ast::SDoWhile { body: body, test: test_1 } }
        }
        js_lexer::T_WHILE => {
            p.lexer.next()
            p.lexer.expect(js_lexer::T_OPEN_PAREN)
            let test_2 = p.parse_expr(js_ast::L_LOWEST)
            p.lexer.expect(js_lexer::T_CLOSE_PAREN)
            let mutable body_1 = p.parse_stmt(ParseStmtOpts {})
            return js_ast::Stmt { loc: loc, data: &js_ast::SWhile { test: test_2, body: body_1 } }
        }
        js_lexer::T_WITH => {
            p.lexer.next()
            p.lexer.expect(js_lexer::T_OPEN_PAREN)
            let test_3 = p.parse_expr(js_ast::L_LOWEST)
            let body_loc = p.lexer.loc()
            p.lexer.expect(js_lexer::T_CLOSE_PAREN)
            p.push_scope_for_parse_pass(js_ast::SCOPE_WITH, body_loc)
            let mutable body_2 = p.parse_stmt(ParseStmtOpts {})
            p.pop_scope()
            return js_ast::Stmt { loc: loc, data: &js_ast::SWith { value: test_3, body_loc: body_loc, body: body_2 } }
        }
        js_lexer::T_SWITCH => {
            p.lexer.next()
            p.lexer.expect(js_lexer::T_OPEN_PAREN)
            let test_4 = p.parse_expr(js_ast::L_LOWEST)
            p.lexer.expect(js_lexer::T_CLOSE_PAREN)
            let body_loc_1 = p.lexer.loc()
            p.push_scope_for_parse_pass(js_ast::SCOPE_BLOCK, body_loc_1)
            defer p.pop_scope()
            p.lexer.expect(js_lexer::T_OPEN_BRACE)
            let mutable cases = ([js_ast::Case])::with_length(0)
            let mutable found_default = false
            while p.lexer.token != js_lexer::T_CLOSE_BRACE {
                let mutable value_1: js_ast::Expr = js_ast::Expr {}
                let mutable body_3 = ([js_ast::Stmt])::with_length(0)
                let case_loc = p.lexer.loc()
                if p.lexer.token == js_lexer::T_DEFAULT {
                    if found_default {
                        p.log.add_error(&p.tracker, p.lexer.range(), "Multiple default clauses are not allowed")
                        panic(js_lexer::LexerPanic {})
                    }
                    found_default = true
                    p.lexer.next()
                    p.lexer.expect(js_lexer::T_COLON)
                } else {
                    p.lexer.expect(js_lexer::T_CASE)
                    value_1 = p.parse_expr(js_ast::L_LOWEST)
                    p.lexer.expect(js_lexer::T_COLON)
                }
                label 'case_body:
                loop {
                    when p.lexer.token is {
                        js_lexer::T_CLOSE_BRACE | js_lexer::T_CASE | js_lexer::T_DEFAULT => {
                            break 'case_body
                        }
                        _ => {
                            body_3 = body_3.appending(p.parse_stmt(ParseStmtOpts { lexical_decl: LEXICAL_DECL_ALLOW_ALL }))
                        }
                    }
                }
                cases = cases.appending(js_ast::Case { value_or_nil: value_1, body: body_3, loc: case_loc })
            }
            let close_brace_loc = p.lexer.loc()
            p.lexer.expect(js_lexer::T_CLOSE_BRACE)
            return js_ast::Stmt { loc: loc, data: &js_ast::SSwitch { test: test_4, cases: cases, body_loc: body_loc_1, close_brace_loc: close_brace_loc } }
        }
        js_lexer::T_TRY => {
            p.lexer.next()
            let block_loc = p.lexer.loc()
            p.lexer.expect(js_lexer::T_OPEN_BRACE)
            p.push_scope_for_parse_pass(js_ast::SCOPE_BLOCK, loc)
            let mutable body_4 = p.parse_stmts_up_to(js_lexer::T_CLOSE_BRACE, ParseStmtOpts {})
            p.pop_scope()
            let close_brace_loc_1 = p.lexer.loc()
            p.lexer.next()
            let mutable catch: &js_ast::Catch = nil
            let mutable finally: &js_ast::Finally = nil
            if p.lexer.token == js_lexer::T_CATCH {
                let catch_loc = p.lexer.loc()
                p.push_scope_for_parse_pass(js_ast::SCOPE_CATCH_BINDING, catch_loc)
                p.lexer.next()
                let mutable binding_or_nil: js_ast::Binding = js_ast::Binding {}
                if p.lexer.token == js_lexer::T_OPEN_BRACE {
                    if p.options.unsupported_js_features.has(compat::OPTIONAL_CATCH_BINDING) {
                        let ref = p.new_symbol(js_ast::SYMBOL_OTHER, "e")
                        p.current_scope.generated = p.current_scope.generated.appending(ref)
                        binding_or_nil = js_ast::Binding { loc: p.lexer.loc(), data: &js_ast::BIdentifier { ref: ref } }
                    }
                } else {
                    p.lexer.expect(js_lexer::T_OPEN_PAREN)
                    binding_or_nil = p.parse_binding()
                    if p.options.ts.parse and (p.lexer.token == js_lexer::T_COLON) {
                        p.lexer.expect(js_lexer::T_COLON)
                        p.skip_type_script_type(js_ast::L_LOWEST)
                    }
                    p.lexer.expect(js_lexer::T_CLOSE_PAREN)
                    let mutable kind = js_ast::SYMBOL_OTHER
                    {
                        let (_, ok_5) = try_as<&js_ast::BIdentifier>(binding_or_nil.data)
                        if ok_5 {
                            kind = js_ast::SYMBOL_CATCH_IDENTIFIER
                        }
                    }
                    p.declare_binding(kind, binding_or_nil, ParseStmtOpts {})
                }
                let block_loc_1 = p.lexer.loc()
                p.lexer.expect(js_lexer::T_OPEN_BRACE)
                p.push_scope_for_parse_pass(js_ast::SCOPE_BLOCK, block_loc_1)
                let stmts = p.parse_stmts_up_to(js_lexer::T_CLOSE_BRACE, ParseStmtOpts {})
                p.pop_scope()
                let close_brace_loc_2 = p.lexer.loc()
                p.lexer.next()
                catch = &js_ast::Catch { loc: catch_loc, binding_or_nil: binding_or_nil, block_loc: block_loc_1, block: js_ast::SBlock { stmts: stmts, close_brace_loc: close_brace_loc_2 } }
                p.pop_scope()
            }
            if (p.lexer.token == js_lexer::T_FINALLY) or (catch == nil) {
                let finally_loc = p.lexer.loc()
                p.push_scope_for_parse_pass(js_ast::SCOPE_BLOCK, finally_loc)
                p.lexer.expect(js_lexer::T_FINALLY)
                p.lexer.expect(js_lexer::T_OPEN_BRACE)
                let stmts_1 = p.parse_stmts_up_to(js_lexer::T_CLOSE_BRACE, ParseStmtOpts {})
                let close_brace_loc_3 = p.lexer.loc()
                p.lexer.next()
                finally = &js_ast::Finally { loc: finally_loc, block: js_ast::SBlock { stmts: stmts_1, close_brace_loc: close_brace_loc_3 } }
                p.pop_scope()
            }
            return js_ast::Stmt { loc: loc, data: &js_ast::STry { block_loc: block_loc, block: js_ast::SBlock { stmts: body_4, close_brace_loc: close_brace_loc_1 }, catch: catch, finally: finally } }
        }
        js_lexer::T_FOR => {
            p.push_scope_for_parse_pass(js_ast::SCOPE_BLOCK, loc)
            defer p.pop_scope()
            p.lexer.next()
            let mutable await_range: logger::Range = logger::Range {}
            if p.lexer.is_contextual_keyword("await") {
                await_range = p.lexer.range()
                if p.fn_or_arrow_data_parse.await != ALLOW_EXPR {
                    p.log.add_error(&p.tracker, await_range, "Cannot use \"await\" outside an async function")
                    await_range = logger::Range {}
                } else {
                    let did_generate_error = false
                    if p.fn_or_arrow_data_parse.is_top_level {
                        p.top_level_await_keyword = await_range
                    }
                    if not did_generate_error and p.options.unsupported_js_features.has(compat::ASYNC_AWAIT) and p.options.unsupported_js_features.has(compat::GENERATOR) {
                        p.mark_syntax_feature(compat::FOR_AWAIT, await_range)
                    }
                }
                p.lexer.next()
            }
            p.lexer.expect(js_lexer::T_OPEN_PAREN)
            let mutable init_or_nil: js_ast::Stmt = js_ast::Stmt {}
            let mutable test_or_nil: js_ast::Expr = js_ast::Expr {}
            let mutable update_or_nil: js_ast::Expr = js_ast::Expr {}
            p.allow_in = false
            let mutable bad_let_range: logger::Range = logger::Range {}
            if p.lexer.is_contextual_keyword("let") {
                bad_let_range = p.lexer.range()
            }
            let mutable decls_2 = ([js_ast::Decl])::with_length(0)
            let init_loc = p.lexer.loc()
            let mutable is_var = false
            when p.lexer.token is {
                js_lexer::T_VAR => {
                    is_var = true
                    p.lexer.next()
                    decls_2 = p.parse_and_declare_decls(js_ast::SYMBOL_HOISTED, ParseStmtOpts {})
                    init_or_nil = js_ast::Stmt { loc: init_loc, data: &js_ast::SLocal { kind: js_ast::LOCAL_VAR, decls: decls_2 } }
                }
                js_lexer::T_CONST => {
                    p.mark_syntax_feature(compat::CONST_AND_LET, p.lexer.range())
                    p.lexer.next()
                    decls_2 = p.parse_and_declare_decls(js_ast::SYMBOL_CONST, ParseStmtOpts {})
                    init_or_nil = js_ast::Stmt { loc: init_loc, data: &js_ast::SLocal { kind: js_ast::LOCAL_CONST, decls: decls_2 } }
                }
                js_lexer::T_SEMICOLON => {
                }
                _ => {
                    let mutable expr_2: js_ast::Expr = js_ast::Expr {}
                    let mutable stmt_3: js_ast::Stmt = js_ast::Stmt {}
                    (expr_2, stmt_3, decls_2) = p.parse_expr_or_let_stmt(ParseStmtOpts { lexical_decl: LEXICAL_DECL_ALLOW_ALL, is_for_loop_init: true, is_for_await_loop_init: await_range.len > 0 })
                    if stmt_3.data != nil {
                        bad_let_range = logger::Range {}
                        init_or_nil = stmt_3
                    } else {
                        init_or_nil = js_ast::Stmt { loc: expr_2.loc, data: &js_ast::SExpr { value: expr_2 } }
                    }
                }
            }
            p.allow_in = true
            if p.lexer.is_contextual_keyword("of") or (await_range.len > 0) {
                if bad_let_range.len > 0 {
                    p.log.add_error(&p.tracker, bad_let_range, "\"let\" must be wrapped in parentheses to be used as an expression here:")
                }
                if (await_range.len > 0) and not p.lexer.is_contextual_keyword("of") {
                    if init_or_nil.data != nil {
                        p.lexer.expected_string("\"of\"")
                    } else {
                        p.lexer.unexpected()
                    }
                }
                p.forbid_initializers(decls_2, "of", false)
                p.mark_syntax_feature(compat::FOR_OF, p.lexer.range())
                p.lexer.next()
                let mutable value_2 = p.parse_expr(js_ast::L_COMMA)
                p.lexer.expect(js_lexer::T_CLOSE_PAREN)
                let mutable body_5 = p.parse_stmt(ParseStmtOpts {})
                return js_ast::Stmt { loc: loc, data: &js_ast::SForOf { await: await_range, init: init_or_nil, value: value_2, body: body_5 } }
            }
            if p.lexer.token == js_lexer::T_IN {
                p.forbid_initializers(decls_2, "in", is_var)
                p.lexer.next()
                let mutable value_3 = p.parse_expr(js_ast::L_LOWEST)
                p.lexer.expect(js_lexer::T_CLOSE_PAREN)
                let mutable body_6 = p.parse_stmt(ParseStmtOpts {})
                return js_ast::Stmt { loc: loc, data: &js_ast::SForIn { init: init_or_nil, value: value_3, body: body_6 } }
            }
            {
                let (local, ok_6) = try_as<&js_ast::SLocal>(init_or_nil.data)
                if ok_6 and (local.kind == js_ast::LOCAL_CONST) {
                    p.require_initializers(decls_2)
                }
            }
            p.lexer.expect(js_lexer::T_SEMICOLON)
            if p.lexer.token != js_lexer::T_SEMICOLON {
                test_or_nil = p.parse_expr(js_ast::L_LOWEST)
            }
            p.lexer.expect(js_lexer::T_SEMICOLON)
            if p.lexer.token != js_lexer::T_CLOSE_PAREN {
                update_or_nil = p.parse_expr(js_ast::L_LOWEST)
            }
            p.lexer.expect(js_lexer::T_CLOSE_PAREN)
            let mutable body_7 = p.parse_stmt(ParseStmtOpts {})
            return js_ast::Stmt { loc: loc, data: &js_ast::SFor { init_or_nil: init_or_nil, test_or_nil: test_or_nil, update_or_nil: update_or_nil, body: body_7 } }
        }
        js_lexer::T_IMPORT => {
            let previous_import_statement_keyword = p.esm_import_statement_keyword
            p.esm_import_statement_keyword = p.lexer.range()
            p.lexer.next()
            let mutable stmt_4 = js_ast::SImport {}
            let mutable was_originally_bare_import = false
            if (opts.is_export or (opts.is_namespace_scope and not opts.is_type_script_declare)) and (p.lexer.token != js_lexer::T_IDENTIFIER) {
                p.lexer.expected(js_lexer::T_IDENTIFIER)
            }
            when p.lexer.token is {
                js_lexer::T_OPEN_PAREN | js_lexer::T_DOT => {
                    p.esm_import_statement_keyword = previous_import_statement_keyword
                    let mutable expr_3 = p.parse_suffix(p.parse_import_expr(loc, js_ast::L_LOWEST), js_ast::L_LOWEST, nil, 0)
                    p.lexer.expect_or_insert_semicolon()
                    return js_ast::Stmt { loc: loc, data: &js_ast::SExpr { value: expr_3 } }
                }
                js_lexer::T_STRING_LITERAL | js_lexer::T_NO_SUBSTITUTION_TEMPLATE_LITERAL => {
                    if not opts.is_module_scope and (not opts.is_namespace_scope or not opts.is_type_script_declare) {
                        p.lexer.unexpected()
                        return js_ast::Stmt {}
                    }
                    was_originally_bare_import = true
                }
                js_lexer::T_ASTERISK => {
                    if not opts.is_module_scope and (not opts.is_namespace_scope or not opts.is_type_script_declare) {
                        p.lexer.unexpected()
                        return js_ast::Stmt {}
                    }
                    p.lexer.next()
                    p.lexer.expect_contextual_keyword("as")
                    stmt_4.namespace_ref = p.store_name_in_ref(p.lexer.identifier)
                    let star_loc = p.lexer.loc()
                    stmt_4.star_name_loc = &star_loc
                    p.lexer.expect(js_lexer::T_IDENTIFIER)
                    p.lexer.expect_contextual_keyword("from")
                }
                js_lexer::T_OPEN_BRACE => {
                    if not opts.is_module_scope and (not opts.is_namespace_scope or not opts.is_type_script_declare) {
                        p.lexer.unexpected()
                        return js_ast::Stmt {}
                    }
                    let (items_1, is_single_line_1) = p.parse_import_clause()
                    stmt_4.items = &items_1
                    stmt_4.is_single_line = is_single_line_1
                    p.lexer.expect_contextual_keyword("from")
                }
                js_lexer::T_IDENTIFIER => {
                    if not opts.is_module_scope and not opts.is_namespace_scope {
                        p.lexer.unexpected()
                        return js_ast::Stmt {}
                    }
                    let mutable default_name_6 = p.lexer.identifier
                    stmt_4.default_name = &js_ast::LocRef { loc: p.lexer.loc(), ref: p.store_name_in_ref(default_name_6) }
                    p.lexer.next()
                    if p.options.ts.parse {
                        if default_name_6.string == "type" {
                            when p.lexer.token is {
                                js_lexer::T_IDENTIFIER => {
                                    if p.lexer.identifier.string != "from" {
                                        default_name_6 = p.lexer.identifier
                                        stmt_4.default_name.loc = p.lexer.loc()
                                        p.lexer.next()
                                        if p.lexer.token == js_lexer::T_EQUALS {
                                            opts.is_type_script_declare = true
                                            return p.parse_type_script_import_equals_stmt(loc, opts, stmt_4.default_name.loc, default_name_6.string)
                                        } else {
                                            p.lexer.expect_contextual_keyword("from")
                                            p.parse_path()
                                            p.lexer.expect_or_insert_semicolon()
                                            return js_ast::Stmt { loc: loc, data: &js_ast::STypeScript {} }
                                        }
                                    }
                                }
                                js_lexer::T_ASTERISK => {
                                    p.lexer.next()
                                    p.lexer.expect_contextual_keyword("as")
                                    p.lexer.expect(js_lexer::T_IDENTIFIER)
                                    p.lexer.expect_contextual_keyword("from")
                                    p.parse_path()
                                    p.lexer.expect_or_insert_semicolon()
                                    return js_ast::Stmt { loc: loc, data: &js_ast::STypeScript {} }
                                }
                                js_lexer::T_OPEN_BRACE => {
                                    p.parse_import_clause()
                                    p.lexer.expect_contextual_keyword("from")
                                    p.parse_path()
                                    p.lexer.expect_or_insert_semicolon()
                                    return js_ast::Stmt { loc: loc, data: &js_ast::STypeScript {} }
                                }
                            }
                        }
                        if (p.lexer.token == js_lexer::T_EQUALS) or opts.is_export or (opts.is_namespace_scope and not opts.is_type_script_declare) {
                            p.esm_import_statement_keyword = previous_import_statement_keyword
                            return p.parse_type_script_import_equals_stmt(loc, opts, stmt_4.default_name.loc, default_name_6.string)
                        }
                    }
                    if p.lexer.token == js_lexer::T_COMMA {
                        p.lexer.next()
                        when p.lexer.token is {
                            js_lexer::T_ASTERISK => {
                                p.lexer.next()
                                p.lexer.expect_contextual_keyword("as")
                                stmt_4.namespace_ref = p.store_name_in_ref(p.lexer.identifier)
                                let star_loc_1 = p.lexer.loc()
                                stmt_4.star_name_loc = &star_loc_1
                                p.lexer.expect(js_lexer::T_IDENTIFIER)
                            }
                            js_lexer::T_OPEN_BRACE => {
                                let (items_2, is_single_line_2) = p.parse_import_clause()
                                stmt_4.items = &items_2
                                stmt_4.is_single_line = is_single_line_2
                            }
                            _ => {
                                p.lexer.unexpected()
                            }
                        }
                    }
                    p.lexer.expect_contextual_keyword("from")
                }
                _ => {
                    p.lexer.unexpected()
                    return js_ast::Stmt {}
                }
            }
            let (mutable path_loc_2, mutable path_text_2, mutable assertions_2, mutable flags_2) = p.parse_path()
            p.lexer.expect_or_insert_semicolon()
            if p.options.ts.parse and (p.options.unused_import_flags_ts == config::UNUSED_IMPORT_KEEP_VALUES) and (stmt_4.items != nil) and ((*stmt_4.items).length() == 0) {
                if stmt_4.default_name == nil {
                    return js_ast::Stmt { loc: loc, data: &js_ast::STypeScript {} }
                }
                stmt_4.items = nil
            }
            if was_originally_bare_import {
                flags_2 |= ast::WAS_ORIGINALLY_BARE_IMPORT
            }
            stmt_4.import_record_index = p.add_import_record(ast::IMPORT_STMT, path_loc_2, path_text_2, assertions_2, flags_2)
            if stmt_4.star_name_loc != nil {
                let name_4 = p.load_name_from_ref(stmt_4.namespace_ref)
                stmt_4.namespace_ref = p.declare_symbol(js_ast::SYMBOL_IMPORT, *stmt_4.star_name_loc, name_4)
            } else {
                let name_5 = "import_" + js_ast::generate_non_unique_name_from_path(path_text_2)
                stmt_4.namespace_ref = p.new_symbol(js_ast::SYMBOL_OTHER, name_5)
                p.current_scope.generated = p.current_scope.generated.appending(stmt_4.namespace_ref)
            }
            let mutable item_refs = ({string: js_ast::LocRef})::new()
            if stmt_4.default_name != nil {
                let name_6 = p.load_name_from_ref(stmt_4.default_name.ref)
                let ref_1 = p.declare_symbol(js_ast::SYMBOL_IMPORT, stmt_4.default_name.loc, name_6)
                p.is_import_item[ref_1] = true
                stmt_4.default_name.ref = ref_1
            }
            if stmt_4.items != nil {
                for (i, item) in *stmt_4.items {
                    let name_7 = p.load_name_from_ref(item.name.ref)
                    let ref_2 = p.declare_symbol(js_ast::SYMBOL_IMPORT, item.name.loc, name_7)
                    p.check_for_unrepresentable_identifier(item.alias_loc, item.alias)
                    p.is_import_item[ref_2] = true
                    (*stmt_4.items)[i].name.ref = ref_2
                    item_refs[item.alias] = js_ast::LocRef { loc: item.name.loc, ref: ref_2 }
                }
            }
            p.import_items_for_namespace[stmt_4.namespace_ref] = NamespaceImportItems { entries: item_refs, import_record_index: stmt_4.import_record_index }
            p.current_scope.is_after_const_local_prefix = true
            return js_ast::Stmt { loc: loc, data: &stmt_4 }
        }
        js_lexer::T_BREAK => {
            p.lexer.next()
            let name_8 = p.parse_label_name()
            p.lexer.expect_or_insert_semicolon()
            return js_ast::Stmt { loc: loc, data: &js_ast::SBreak { label: name_8 } }
        }
        js_lexer::T_CONTINUE => {
            p.lexer.next()
            let name_9 = p.parse_label_name()
            p.lexer.expect_or_insert_semicolon()
            return js_ast::Stmt { loc: loc, data: &js_ast::SContinue { label: name_9 } }
        }
        js_lexer::T_RETURN => {
            if p.fn_or_arrow_data_parse.is_return_disallowed {
                p.log.add_error(&p.tracker, p.lexer.range(), "A return statement cannot be used here:")
            }
            p.lexer.next()
            let mutable value_4: js_ast::Expr = js_ast::Expr {}
            if (p.lexer.token != js_lexer::T_SEMICOLON) and not p.lexer.has_newline_before and (p.lexer.token != js_lexer::T_CLOSE_BRACE) and (p.lexer.token != js_lexer::T_END_OF_FILE) {
                value_4 = p.parse_expr(js_ast::L_LOWEST)
            }
            p.latest_return_had_semicolon = p.lexer.token == js_lexer::T_SEMICOLON
            p.lexer.expect_or_insert_semicolon()
            return js_ast::Stmt { loc: loc, data: &js_ast::SReturn { value_or_nil: value_4 } }
        }
        js_lexer::T_THROW => {
            p.lexer.next()
            if p.lexer.has_newline_before {
                let end_loc = logger::Loc { start: loc.start + 5 }
                p.log.add_error(&p.tracker, logger::Range { loc: end_loc }, "Unexpected newline after \"throw\"")
                return js_ast::Stmt { loc: loc, data: &js_ast::SThrow { value: js_ast::Expr { loc: end_loc, data: js_ast::e_null_shared } } }
            }
            let mutable expr_4 = p.parse_expr(js_ast::L_LOWEST)
            p.lexer.expect_or_insert_semicolon()
            return js_ast::Stmt { loc: loc, data: &js_ast::SThrow { value: expr_4 } }
        }
        js_lexer::T_DEBUGGER => {
            p.lexer.next()
            p.lexer.expect_or_insert_semicolon()
            return js_ast::Stmt { loc: loc, data: js_ast::s_debugger_shared }
        }
        js_lexer::T_OPEN_BRACE => {
            p.push_scope_for_parse_pass(js_ast::SCOPE_BLOCK, loc)
            defer p.pop_scope()
            p.lexer.next()
            let stmts_2 = p.parse_stmts_up_to(js_lexer::T_CLOSE_BRACE, ParseStmtOpts {})
            let close_brace_loc_4 = p.lexer.loc()
            p.lexer.next()
            return js_ast::Stmt { loc: loc, data: &js_ast::SBlock { stmts: stmts_2, close_brace_loc: close_brace_loc_4 } }
        }
        _ => {
            let is_identifier_1 = p.lexer.token == js_lexer::T_IDENTIFIER
            let name_10 = p.lexer.identifier.string
            let mutable expr_5: js_ast::Expr = js_ast::Expr {}
            if is_identifier_1 and (p.lexer.raw() == "async") {
                let async_range_2 = p.lexer.range()
                p.lexer.next()
                if (p.lexer.token == js_lexer::T_FUNCTION) and not p.lexer.has_newline_before {
                    p.lexer.next()
                    return p.parse_fn_stmt(async_range_2.loc, opts, true, async_range_2)
                }
                expr_5 = p.parse_suffix(p.parse_async_prefix_expr(async_range_2, js_ast::L_LOWEST, 0), js_ast::L_LOWEST, nil, 0)
            } else {
                let mutable stmt_5: js_ast::Stmt = js_ast::Stmt {}
                (expr_5, stmt_5, _) = p.parse_expr_or_let_stmt(opts)
                if stmt_5.data != nil {
                    p.lexer.expect_or_insert_semicolon()
                    return stmt_5
                }
            }
            if is_identifier_1 {
                {
                    let (ident, ok_7) = try_as<&js_ast::EIdentifier>(expr_5.data)
                    if ok_7 {
                        if (p.lexer.token == js_lexer::T_COLON) and (opts.decorators == nil) {
                            p.push_scope_for_parse_pass(js_ast::SCOPE_LABEL, loc)
                            defer p.pop_scope()
                            p.lexer.next()
                            let name_11 = js_ast::LocRef { loc: expr_5.loc, ref: ident.ref }
                            let mutable nested_opts = ParseStmtOpts {}
                            if (opts.lexical_decl == LEXICAL_DECL_ALLOW_ALL) or (opts.lexical_decl == LEXICAL_DECL_ALLOW_FN_INSIDE_LABEL) {
                                nested_opts.lexical_decl = LEXICAL_DECL_ALLOW_FN_INSIDE_LABEL
                            }
                            let mutable stmt_6 = p.parse_stmt(nested_opts)
                            return js_ast::Stmt { loc: loc, data: &js_ast::SLabel { name: name_11, stmt: stmt_6 } }
                        }
                        if p.options.ts.parse {
                            when name_10 is {
                                "type" => {
                                    if (p.lexer.token == js_lexer::T_IDENTIFIER) and not p.lexer.has_newline_before {
                                        p.skip_type_script_type_stmt(ParseStmtOpts { is_module_scope: opts.is_module_scope })
                                        return js_ast::Stmt { loc: loc, data: &js_ast::STypeScript {} }
                                    }
                                }
                                "namespace" | "module" => {
                                    if (opts.is_module_scope or opts.is_namespace_scope) and ((p.lexer.token == js_lexer::T_IDENTIFIER) or ((p.lexer.token == js_lexer::T_STRING_LITERAL) and opts.is_type_script_declare)) {
                                        return p.parse_type_script_namespace_stmt(loc, opts)
                                    }
                                }
                                "interface" => {
                                    p.skip_type_script_interface_stmt(ParseStmtOpts { is_module_scope: opts.is_module_scope })
                                    return js_ast::Stmt { loc: loc, data: &js_ast::STypeScript {} }
                                }
                                "abstract" => {
                                    if (p.lexer.token == js_lexer::T_CLASS) or (opts.decorators != nil) {
                                        return p.parse_class_stmt(loc, opts)
                                    }
                                }
                                "global" => {
                                    if opts.is_namespace_scope and opts.is_type_script_declare and (p.lexer.token == js_lexer::T_OPEN_BRACE) {
                                        p.lexer.next()
                                        p.parse_stmts_up_to(js_lexer::T_CLOSE_BRACE, opts)
                                        p.lexer.next()
                                        return js_ast::Stmt { loc: loc, data: &js_ast::STypeScript {} }
                                    }
                                }
                                "declare" => {
                                    opts.lexical_decl = LEXICAL_DECL_ALLOW_ALL
                                    opts.is_type_script_declare = true
                                    if (opts.decorators != nil) and (p.lexer.token != js_lexer::T_CLASS) and not p.lexer.is_contextual_keyword("abstract") {
                                        p.log_decorator_without_following_class_error(opts.decorators.first_at_loc, opts.decorators.scope_index)
                                    }
                                    if p.lexer.is_contextual_keyword("global") {
                                        p.lexer.next()
                                        p.lexer.expect(js_lexer::T_OPEN_BRACE)
                                        p.parse_stmts_up_to(js_lexer::T_CLOSE_BRACE, opts)
                                        p.lexer.next()
                                        return js_ast::Stmt { loc: loc, data: &js_ast::STypeScript {} }
                                    }
                                    let mutable stmt_7 = p.parse_stmt(opts)
                                    if opts.decorators != nil {
                                        p.discard_scopes_up_to(opts.decorators.scope_index)
                                    }
                                    if opts.is_namespace_scope and opts.is_export {
                                        let mutable decls_3: [js_ast::Decl] = nil
                                        {
                                            let (s_3, ok_8) = try_as<&js_ast::SLocal>(stmt_7.data)
                                            if ok_8 {
                                                for decl in s_3.decls {
                                                    decls_3 = extract_decls_for_binding(decl.binding, decls_3)
                                                }
                                            }
                                        }
                                        if decls_3.length() > 0 {
                                            return js_ast::Stmt { loc: loc, data: &js_ast::SLocal { kind: js_ast::LOCAL_VAR, is_export: true, decls: decls_3 } }
                                        }
                                    }
                                    return js_ast::Stmt { loc: loc, data: &js_ast::STypeScript {} }
                                }
                            }
                        }
                    }
                }
            }
            p.lexer.expect_or_insert_semicolon()
            return js_ast::Stmt { loc: loc, data: &js_ast::SExpr { value: expr_5 } }
        }
    }
}

function extract_decls_for_binding(binding: js_ast::Binding, mutable decls: [js_ast::Decl]) -> [js_ast::Decl] {
    when binding.data is {
        &js_ast::BMissing => {
        }
        &js_ast::BIdentifier => {
            decls = decls.appending(js_ast::Decl { binding: binding })
        }
        &js_ast::BArray as b => {
            for item in b.items {
                decls = extract_decls_for_binding(item.binding, decls)
            }
        }
        &js_ast::BObject as b => {
            for property in b.properties {
                decls = extract_decls_for_binding(property.value, decls)
            }
        }
        _ => {
            panic("Internal error")
        }
    }
    return decls
}

function (mutable p: &Parser).add_import_record(kind: ast::ImportKind, loc: logger::Loc, text: string, assertions: &ast::ImportAssertions, flags: ast::ImportRecordFlags) -> uint32 {
    let index = (p.import_records.length() as uint32)
    p.import_records = p.import_records.appending(ast::ImportRecord { kind: kind, range: p.source.range_of_string(loc), path: logger::Path { text: text }, assertions: assertions, flags: flags })
    return index
}

function (mutable p: &Parser).parse_fn_body(data: FnOrArrowDataParse) -> js_ast::FnBody {
    let old_fn_or_arrow_data = p.fn_or_arrow_data_parse
    let old_allow_in = p.allow_in
    p.fn_or_arrow_data_parse = data
    p.allow_in = true
    let loc = p.lexer.loc()
    p.push_scope_for_parse_pass(js_ast::SCOPE_FUNCTION_BODY, loc)
    defer p.pop_scope()
    p.lexer.expect(js_lexer::T_OPEN_BRACE)
    let stmts = p.parse_stmts_up_to(js_lexer::T_CLOSE_BRACE, ParseStmtOpts { allow_directive_prologue: true })
    let close_brace_loc = p.lexer.loc()
    p.lexer.next()
    p.allow_in = old_allow_in
    p.fn_or_arrow_data_parse = old_fn_or_arrow_data
    return js_ast::FnBody { loc: loc, block: js_ast::SBlock { stmts: stmts, close_brace_loc: close_brace_loc } }
}

function (p: &Parser).forbid_lexical_decl(loc: logger::Loc) {
    let r = js_lexer::range_of_identifier(p.source, loc)
    p.log.add_error(&p.tracker, r, "Cannot use a declaration in a single-statement context")
}

function (mutable p: &Parser).parse_stmts_up_to(end: js_lexer::T, mutable opts: ParseStmtOpts) -> [js_ast::Stmt] {
    let mutable stmts = ([js_ast::Stmt])::with_length(0)
    let mutable return_without_semicolon_start = ((-1) as int32)
    opts.lexical_decl = LEXICAL_DECL_ALLOW_ALL
    let mutable is_directive_prologue = opts.allow_directive_prologue
    loop {
        let comments = p.lexer.legal_comments_before_token
        if comments.length() > 0 {
            for comment in comments {
                stmts = stmts.appending(js_ast::Stmt { loc: comment.loc, data: &js_ast::SComment { text: p.source.comment_text_without_indent(comment), is_legal_comment: true } })
            }
        }
        if p.lexer.token == end {
            break
        }
        let mutable stmt = p.parse_stmt(opts)
        if p.options.ts.parse {
            {
                let (_, ok) = try_as<&js_ast::STypeScript>(stmt.data)
                if ok {
                    continue
                }
            }
        }
        if is_directive_prologue {
            is_directive_prologue = false
            {
                let (expr, ok_1) = try_as<&js_ast::SExpr>(stmt.data)
                if ok_1 {
                    {
                        let (str, ok_2) = try_as<&js_ast::EString>(expr.value.data)
                        if ok_2 and not str.prefer_template {
                            stmt.data = &js_ast::SDirective { value: str.value, legacy_octal_loc: str.legacy_octal_loc }
                            is_directive_prologue = true
                            if helpers::utf16_equals_string(str.value, "use strict") {
                                p.current_scope.strict_mode = js_ast::EXPLICIT_STRICT_MODE
                                p.current_scope.use_strict_loc = expr.value.loc
                                if (p.current_scope.kind == js_ast::SCOPE_FUNCTION_BODY) and (p.current_scope.parent.kind == js_ast::SCOPE_FUNCTION_ARGS) and (p.current_scope.parent.strict_mode == js_ast::SLOPPY_MODE) {
                                    p.current_scope.parent.strict_mode = js_ast::EXPLICIT_STRICT_MODE
                                    p.current_scope.parent.use_strict_loc = expr.value.loc
                                }
                            } else if helpers::utf16_equals_string(str.value, "use asm") {
                                stmt.data = &js_ast::SEmpty {}
                            }
                        }
                    }
                }
            }
        }
        stmts = stmts.appending(stmt)
        if not p.suppress_warnings_about_weird_code {
            {
                let (s, ok_3) = try_as<&js_ast::SReturn>(stmt.data)
                if ok_3 and (s.value_or_nil.data == nil) and not p.latest_return_had_semicolon {
                    return_without_semicolon_start = stmt.loc.start
                } else {
                    if return_without_semicolon_start != -1 {
                        {
                            let (_, ok_4) = try_as<&js_ast::SExpr>(stmt.data)
                            if ok_4 {
                                p.log.add_id(logger::MSG_ID_JS_SEMICOLON_AFTER_RETURN, logger::WARNING, &p.tracker, logger::Range { loc: logger::Loc { start: return_without_semicolon_start + 6 } }, "The following expression is not returned because of an automatically-inserted semicolon")
                            }
                        }
                    }
                    return_without_semicolon_start = -1
                }
            }
        }
    }
    return stmts
}

type GenerateTempRefArg = uint8

const TEMP_REF_NEEDS_DECLARE: GenerateTempRefArg = 0
const TEMP_REF_NO_DECLARE: GenerateTempRefArg = 1
// This is used when the generated temporary may a) be used inside of a loop
// body and b) may be used inside of a closure. In that case we can't use
// "var" for the temporary and we can't declare the temporary at the top of
// the enclosing function. Instead, we need to use "let" and we need to
// declare the temporary in the enclosing block (so it's inside of the loop
// body).
const TEMP_REF_NEEDS_DECLARE_MAY_BE_CAPTURED_INSIDE_LOOP: GenerateTempRefArg = 2

function (mutable p: &Parser).generate_temp_ref(declare: GenerateTempRefArg, mutable optional_name: string) -> js_ast::Ref {
    let mutable scope = p.current_scope
    if declare != TEMP_REF_NEEDS_DECLARE_MAY_BE_CAPTURED_INSIDE_LOOP {
        while not scope.kind.stops_hoisting() {
            scope = scope.parent
        }
    }
    if optional_name == "" {
        optional_name = "_" + js_ast::default_name_minifier.number_to_minified_name(p.temp_ref_count)
        p.temp_ref_count += 1
    }
    let ref = p.new_symbol(js_ast::SYMBOL_OTHER, optional_name)
    if (declare == TEMP_REF_NEEDS_DECLARE_MAY_BE_CAPTURED_INSIDE_LOOP) and not scope.kind.stops_hoisting() {
        p.temp_lets_to_declare = p.temp_lets_to_declare.appending(ref)
    } else if declare != TEMP_REF_NO_DECLARE {
        p.temp_refs_to_declare = p.temp_refs_to_declare.appending(TempRef { ref: ref })
    }
    scope.generated = scope.generated.appending(ref)
    return ref
}

function (mutable p: &Parser).generate_top_level_temp_ref() -> js_ast::Ref {
    let ref = p.new_symbol(js_ast::SYMBOL_OTHER, "_" + js_ast::default_name_minifier.number_to_minified_name(p.top_level_temp_ref_count))
    p.top_level_temp_refs_to_declare = p.top_level_temp_refs_to_declare.appending(TempRef { ref: ref })
    p.module_scope.generated = p.module_scope.generated.appending(ref)
    p.top_level_temp_ref_count += 1
    return ref
}

function (mutable p: &Parser).push_scope_for_visit_pass(kind: js_ast::ScopeKind, loc: logger::Loc) {
    let order = p.scopes_in_order[0]
    if (order.loc != loc) or (order.scope.kind != kind) {
        panic(fmt::sprintf("Expected scope (%d, %d) in %s, found scope (%d, %d)", kind, loc.start, p.source.pretty_path, order.scope.kind, order.loc.start))
    }
    p.scopes_in_order = p.scopes_in_order[1..]
    p.current_scope = order.scope
    p.scopes_for_current_part = p.scopes_for_current_part.appending(order.scope)
}

struct FindSymbolResult {
    ref: js_ast::Ref,
    declare_loc: logger::Loc,
    is_inside_with_scope: boolean,
}

function (mutable p: &Parser).find_symbol(loc: logger::Loc, name: string) -> FindSymbolResult {
    let mutable ref: js_ast::Ref = js_ast::Ref {}
    let mutable declare_loc: logger::Loc = logger::Loc {}
    let mutable is_inside_with_scope = false
    let mutable did_forbid_arguments = false
    let mutable s = p.current_scope
    loop {
        if s.kind == js_ast::SCOPE_WITH {
            is_inside_with_scope = true
        }
        if s.forbid_arguments and (name == "arguments") and not did_forbid_arguments {
            let r = js_lexer::range_of_identifier(p.source, loc)
            p.log.add_error(&p.tracker, r, fmt::sprintf("Cannot access %q here:", name))
            did_forbid_arguments = true
        }
        {
            let (member, mutable ok) = s.members[name]
            if ok {
                ref = member.ref
                declare_loc = member.loc
                break
            }
        }
        {
            let mutable ts_namespace = s.ts_namespace
            if ts_namespace != nil {
                {
                    let (member_1, mutable ok_1) = ts_namespace.exported_members[name]
                    if ok_1 and (ts_namespace.is_enum_scope == member_1.is_enum_value) {
                        let mutable cache = ts_namespace.lazily_generated_propery_accesses
                        if cache == nil {
                            cache = ({string: js_ast::Ref})::new()
                            ts_namespace.lazily_generated_propery_accesses = cache
                        }
                        (ref, ok_1) = cache[name]
                        if not ok_1 {
                            ref = p.new_symbol(js_ast::SYMBOL_OTHER, name)
                            p.symbols[ref.inner_index].namespace_alias = &js_ast::NamespaceAlias { namespace_ref: ts_namespace.arg_ref, alias: name }
                            cache[name] = ref
                        }
                        declare_loc = member_1.loc
                        break
                    }
                }
            }
        }
        s = s.parent
        if s == nil {
            p.check_for_unrepresentable_identifier(loc, name)
            ref = p.new_symbol(js_ast::SYMBOL_UNBOUND, name)
            declare_loc = loc
            p.module_scope.members[name] = js_ast::ScopeMember { ref: ref, loc: logger::Loc { start: -1 } }
            break
        }
    }
    if is_inside_with_scope {
        p.symbols[ref.inner_index].flags |= js_ast::MUST_NOT_BE_RENAMED
    }
    p.record_usage(ref)
    return FindSymbolResult { ref: ref, declare_loc: declare_loc, is_inside_with_scope: is_inside_with_scope }
}

function (p: &Parser).find_label_symbol(loc: logger::Loc, name: string) -> (js_ast::Ref, boolean, boolean) {
    let mutable ref: js_ast::Ref = js_ast::Ref {}
    _ = ref
    let mutable is_loop: boolean = false
    _ = is_loop
    let mutable ok: boolean = false
    _ = ok
    {
        let mutable s = p.current_scope
        while (s != nil) and not s.kind.stops_hoisting() {
            if (s.kind == js_ast::SCOPE_LABEL) and (name == p.symbols[s.label.ref.inner_index].original_name) {
                p.record_usage(s.label.ref)
                ref = s.label.ref
                is_loop = s.label_stmt_is_loop
                ok = true
                return (ref, is_loop, ok)
            }
            s = s.parent
        }
    }
    let r = js_lexer::range_of_identifier(p.source, loc)
    p.log.add_error(&p.tracker, r, fmt::sprintf("There is no containing label named %q", name))
    ref = p.new_symbol(js_ast::SYMBOL_UNBOUND, name)
    p.record_usage(ref)
    return (ref, is_loop, ok)
}

function find_identifiers(binding: js_ast::Binding, mutable identifiers: [js_ast::Decl]) -> [js_ast::Decl] {
    when binding.data is {
        &js_ast::BIdentifier => {
            identifiers = identifiers.appending(js_ast::Decl { binding: binding })
        }
        &js_ast::BArray as b => {
            for item in b.items {
                identifiers = find_identifiers(item.binding, identifiers)
            }
        }
        &js_ast::BObject as b => {
            for property in b.properties {
                identifiers = find_identifiers(property.value, identifiers)
            }
        }
    }
    return identifiers
}

// If this is in a dead branch, then we want to trim as much dead code as we
// can. Everything can be trimmed except for hoisted declarations ("var" and
// "function"), which affect the parent scope. For example:
//
//	function foo() {
//	  if (false) { var x; }
//	  x = 1;
//	}
//
// We can't trim the entire branch as dead or calling foo() will incorrectly
// assign to a global variable instead.
function should_keep_stmt_in_dead_control_flow(stmt: js_ast::Stmt) -> boolean {
    when stmt.data is {
        &js_ast::SEmpty | &js_ast::SExpr | &js_ast::SThrow | &js_ast::SReturn | &js_ast::SBreak | &js_ast::SContinue | &js_ast::SClass | &js_ast::SDebugger => {
            return false
        }
        &js_ast::SLocal as s => {
            if s.kind != js_ast::LOCAL_VAR {
                return false
            }
            let mutable identifiers = ([js_ast::Decl])::with_length(0)
            for decl in s.decls {
                identifiers = find_identifiers(decl.binding, identifiers)
            }
            s.decls = identifiers
            return true
        }
        &js_ast::SBlock as s => {
            for child in s.stmts {
                if should_keep_stmt_in_dead_control_flow(child) {
                    return true
                }
            }
            return false
        }
        &js_ast::SIf as s => {
            return should_keep_stmt_in_dead_control_flow(s.yes) or ((s.no_or_nil.data != nil) and should_keep_stmt_in_dead_control_flow(s.no_or_nil))
        }
        &js_ast::SWhile as s => {
            return should_keep_stmt_in_dead_control_flow(s.body)
        }
        &js_ast::SDoWhile as s => {
            return should_keep_stmt_in_dead_control_flow(s.body)
        }
        &js_ast::SFor as s => {
            return ((s.init_or_nil.data != nil) and should_keep_stmt_in_dead_control_flow(s.init_or_nil)) or should_keep_stmt_in_dead_control_flow(s.body)
        }
        &js_ast::SForIn as s => {
            return should_keep_stmt_in_dead_control_flow(s.init) or should_keep_stmt_in_dead_control_flow(s.body)
        }
        &js_ast::SForOf as s => {
            return should_keep_stmt_in_dead_control_flow(s.init) or should_keep_stmt_in_dead_control_flow(s.body)
        }
        &js_ast::SLabel as s => {
            return should_keep_stmt_in_dead_control_flow(s.stmt)
        }
        _ => {
            return true
        }
    }
}

struct PrependTempRefsOpts {
    fn_body_loc: &logger::Loc,
    kind: StmtsKind,
}

function (mutable p: &Parser).visit_stmts_and_prepend_temp_refs(mutable stmts: [js_ast::Stmt], opts: PrependTempRefsOpts) -> [js_ast::Stmt] {
    let old_temp_refs = p.temp_refs_to_declare
    let old_temp_ref_count = p.temp_ref_count
    p.temp_refs_to_declare = nil
    p.temp_ref_count = 0
    stmts = p.visit_stmts(stmts, opts.kind)
    if opts.fn_body_loc != nil {
        {
            let ref = p.fn_only_data_visit.this_capture_ref
            if ref != nil {
                p.temp_refs_to_declare = p.temp_refs_to_declare.appending(TempRef { ref: *ref, value_or_nil: js_ast::Expr { loc: *opts.fn_body_loc, data: js_ast::e_this_shared } })
                p.current_scope.generated = p.current_scope.generated.appending(*ref)
            }
        }
        {
            let ref_1 = p.fn_only_data_visit.arguments_capture_ref
            if ref_1 != nil {
                p.temp_refs_to_declare = p.temp_refs_to_declare.appending(TempRef { ref: *ref_1, value_or_nil: js_ast::Expr { loc: *opts.fn_body_loc, data: &js_ast::EIdentifier { ref: *p.fn_only_data_visit.arguments_ref } } })
                p.current_scope.generated = p.current_scope.generated.appending(*ref_1)
            }
        }
    }
    if (p.current_scope == p.module_scope) and (p.top_level_temp_refs_to_declare != nil) {
        p.temp_refs_to_declare = p.temp_refs_to_declare.extend(p.top_level_temp_refs_to_declare)
        p.top_level_temp_refs_to_declare = nil
    }
    let mutable decls = ([js_ast::Decl])::with_length(0)
    for temp in p.temp_refs_to_declare {
        if p.symbols[temp.ref.inner_index].use_count_estimate > 0 {
            decls = decls.appending(js_ast::Decl { binding: js_ast::Binding { data: &js_ast::BIdentifier { ref: temp.ref } }, value_or_nil: temp.value_or_nil })
            p.record_declared_symbol(temp.ref)
        }
    }
    if decls.length() > 0 {
        stmts = ([js_ast::Stmt]) { js_ast::Stmt { data: &js_ast::SLocal { kind: js_ast::LOCAL_VAR, decls: decls } } }.extend(stmts)
    }
    p.temp_refs_to_declare = old_temp_refs
    p.temp_ref_count = old_temp_ref_count
    return stmts
}

type StmtsKind = uint8

const STMTS_NORMAL: StmtsKind = 0
const STMTS_LOOP_BODY: StmtsKind = 1
const STMTS_FN_BODY: StmtsKind = 2

function (mutable p: &Parser).visit_stmts(stmts: [js_ast::Stmt], mutable kind: StmtsKind) -> [js_ast::Stmt] {
    let old_is_control_flow_dead = p.is_control_flow_dead
    let old_temp_lets_to_declare = p.temp_lets_to_declare
    p.temp_lets_to_declare = nil
    let mutable visited = ([js_ast::Stmt])::with_capacity(stmts.length())
    let mutable before: [js_ast::Stmt] = nil
    let mutable after: [js_ast::Stmt] = nil
    let mutable preprocessed_enums: {integer: [js_ast::Stmt]} = nil
    if p.scopes_in_order_for_enum != nil {
        for (i, stmt) in stmts {
            {
                let (_, mutable ok) = try_as<&js_ast::SEnum>(stmt.data)
                if ok {
                    if preprocessed_enums == nil {
                        preprocessed_enums = ({integer: [js_ast::Stmt]})::new()
                    }
                    let old_scopes_in_order = p.scopes_in_order
                    p.scopes_in_order = p.scopes_in_order_for_enum[stmt.loc]
                    preprocessed_enums[i] = p.visit_and_append_stmt(nil, stmt)
                    p.scopes_in_order = old_scopes_in_order
                }
            }
        }
    }
    for (i_1, stmt_1) in stmts {
        when stmt_1.data is {
            &js_ast::SExportEquals => {
                after = p.visit_and_append_stmt(after, stmt_1)
                continue
            }
            &js_ast::SFunction as s => {
                if not p.current_scope.kind.stops_hoisting() and (p.symbols[(s.fn.name.ref.inner_index as integer)].kind == js_ast::SYMBOL_HOISTED_FUNCTION) {
                    before = p.visit_and_append_stmt(before, stmt_1)
                    continue
                }
            }
            &js_ast::SEnum => {
                visited = visited.extend(preprocessed_enums[i_1])
                p.scopes_in_order = p.scopes_in_order[p.scopes_in_order_for_enum[stmt_1.loc].length()..]
                continue
            }
        }
        visited = p.visit_and_append_stmt(visited, stmt_1)
    }
    if p.temp_lets_to_declare.length() > 0 {
        let mutable decls = ([js_ast::Decl])::with_capacity(p.temp_lets_to_declare.length())
        for ref in p.temp_lets_to_declare {
            decls = decls.appending(js_ast::Decl { binding: js_ast::Binding { data: &js_ast::BIdentifier { ref: ref } } })
        }
        before = before.appending(js_ast::Stmt { data: &js_ast::SLocal { kind: js_ast::LOCAL_LET, decls: decls } })
    }
    p.temp_lets_to_declare = old_temp_lets_to_declare
    if before.length() > 0 {
        let mutable let_decls: [js_ast::Decl] = nil
        let mutable var_decls: [js_ast::Decl] = nil
        let mutable non_fn_stmts: [js_ast::Stmt] = nil
        let mutable fn_stmts = ({js_ast::Ref: integer})::new()
        for stmt_2 in before {
            let (mutable s_1, mutable ok_1) = try_as<&js_ast::SFunction>(stmt_2.data)
            if not ok_1 {
                non_fn_stmts = non_fn_stmts.appending(stmt_2)
                continue
            }
            if p.current_scope.contains_direct_eval {
                {
                    let (hoisted_ref, mutable ok_2) = p.hoisted_ref_for_sloppy_mode_block_fn[s_1.fn.name.ref]
                    if ok_2 {
                        p.symbols[hoisted_ref.inner_index].link = s_1.fn.name.ref
                    }
                }
                non_fn_stmts = non_fn_stmts.appending(stmt_2)
                continue
            }
            let (mutable index, _tmp) = fn_stmts[s_1.fn.name.ref]
            ok_1 = _tmp
            if not ok_1 {
                index = let_decls.length()
                fn_stmts[s_1.fn.name.ref] = index
                let_decls = let_decls.appending(js_ast::Decl { binding: js_ast::Binding { loc: s_1.fn.name.loc, data: &js_ast::BIdentifier { ref: s_1.fn.name.ref } } })
                {
                    let (hoisted_ref_1, mutable ok_3) = p.hoisted_ref_for_sloppy_mode_block_fn[s_1.fn.name.ref]
                    if ok_3 {
                        p.record_usage(s_1.fn.name.ref)
                        var_decls = var_decls.appending(js_ast::Decl { binding: js_ast::Binding { loc: s_1.fn.name.loc, data: &js_ast::BIdentifier { ref: hoisted_ref_1 } }, value_or_nil: js_ast::Expr { loc: s_1.fn.name.loc, data: &js_ast::EIdentifier { ref: s_1.fn.name.ref } } })
                    }
                }
            }
            s_1.fn.name = nil
            let_decls[index].value_or_nil = js_ast::Expr { loc: stmt_2.loc, data: &js_ast::EFunction { fn: s_1.fn } }
        }
        before = before[..<0]
        let mutable kind_1 = js_ast::LOCAL_LET
        if p.options.unsupported_js_features.has(compat::CONST_AND_LET) {
            kind_1 = js_ast::LOCAL_VAR
        }
        if let_decls.length() > 0 {
            before = before.appending(js_ast::Stmt { loc: let_decls[0].value_or_nil.loc, data: &js_ast::SLocal { kind: kind_1, decls: let_decls } })
        }
        if var_decls.length() > 0 {
            {
                let (assign, mutable ok_4) = p.maybe_relocate_vars_to_top_level(var_decls, RELOCATE_VARS_NORMAL)
                if ok_4 {
                    if assign.data != nil {
                        before = before.appending(assign)
                    }
                } else {
                    before = before.appending(js_ast::Stmt { loc: var_decls[0].value_or_nil.loc, data: &js_ast::SLocal { kind: js_ast::LOCAL_VAR, decls: var_decls } })
                }
            }
        }
        before = before.extend(non_fn_stmts)
        visited = before.extend(visited)
    }
    visited = visited.extend(after)
    p.is_control_flow_dead = old_is_control_flow_dead
    if not p.options.minify_syntax {
        return visited
    }
    if p.is_control_flow_dead {
        let mutable end = 0
        for stmt_3 in visited {
            if not should_keep_stmt_in_dead_control_flow(stmt_3) {
                continue
            }
            {
                let (mutable s_2, mutable ok_5) = try_as<&js_ast::SLocal>(stmt_3.data)
                if ok_5 and (s_2.kind == js_ast::LOCAL_VAR) and (end > 0) {
                    let prev_stmt = visited[end - 1]
                    {
                        let (mutable prev_s, mutable ok_6) = try_as<&js_ast::SLocal>(prev_stmt.data)
                        if ok_6 and (prev_s.kind == js_ast::LOCAL_VAR) and (s_2.is_export == prev_s.is_export) {
                            prev_s.decls = prev_s.decls.extend(s_2.decls)
                            continue
                        }
                    }
                }
            }
            visited[end] = stmt_3
            end += 1
        }
        return visited[..<end]
    }
    return p.mangle_stmts(visited, kind)
}

function (p: &Parser).mangle_stmts(mutable stmts: [js_ast::Stmt], kind: StmtsKind) -> [js_ast::Stmt] {
    if (p.current_scope.parent != nil) and not p.current_scope.contains_direct_eval {
        for (i, stmt) in stmts {
            when stmt.data is {
                &js_ast::SEmpty | &js_ast::SComment | &js_ast::SDirective | &js_ast::SDebugger | &js_ast::STypeScript => {
                    continue
                }
                &js_ast::SLocal as s => {
                    if not s.is_export {
                        let mutable end = 0
                        for d in s.decls {
                            {
                                let (id, mutable ok) = try_as<&js_ast::BIdentifier>(d.binding.data)
                                if ok {
                                    {
                                        let (_, mutable ok_1) = p.const_values[id.ref]
                                        if ok_1 {
                                            continue
                                        }
                                    }
                                }
                            }
                            s.decls[end] = d
                            end += 1
                        }
                        if end == 0 {
                            stmts[i].data = js_ast::s_empty_shared
                        } else {
                            s.decls = s.decls[..<end]
                        }
                    }
                    continue
                }
            }
            break
        }
    }
    let mutable result = ([js_ast::Stmt])::with_capacity(stmts.length())
    let mutable is_control_flow_dead = false
    for (i_1, stmt_1) in stmts {
        if is_control_flow_dead and not should_keep_stmt_in_dead_control_flow(stmt_1) {
            continue
        }
        if (p.current_scope != p.module_scope) and not p.current_scope.contains_direct_eval {
            while result.length() > 0 {
                {
                    let (mutable prev_s, mutable ok_2) = try_as<&js_ast::SLocal>(result[result.length() - 1].data)
                    if ok_2 and (prev_s.kind != js_ast::LOCAL_VAR) {
                        {
                            let last = prev_s.decls[prev_s.decls.length() - 1]
                            if last.value_or_nil.data != nil {
                                {
                                    let (id_1, mutable ok_3) = try_as<&js_ast::BIdentifier>(last.binding.data)
                                    if ok_3 {
                                        {
                                            let symbol = p.symbols[id_1.ref.inner_index]
                                            if (symbol.use_count_estimate == 1) and not symbol.flags.has(js_ast::DID_KEEP_NAME) {
                                                if p.substitute_single_use_symbol_in_stmt(stmt_1, id_1.ref, last.value_or_nil) {
                                                    if prev_s.decls.length() == 1 {
                                                        result = result[..<result.length() - 1]
                                                    } else {
                                                        prev_s.decls = prev_s.decls[..<prev_s.decls.length() - 1]
                                                    }
                                                    continue
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
                break
            }
        }
        when stmt_1.data is {
            &js_ast::SEmpty => {
                continue
            }
            &js_ast::SLocal as s_1 => {
                if result.length() > 0 {
                    let prev_stmt = result[result.length() - 1]
                    {
                        let (mutable prev_s_1, mutable ok_4) = try_as<&js_ast::SLocal>(prev_stmt.data)
                        if ok_4 and (s_1.kind == prev_s_1.kind) and (s_1.is_export == prev_s_1.is_export) {
                            prev_s_1.decls = prev_s_1.decls.extend(s_1.decls)
                            continue
                        }
                    }
                }
            }
            &js_ast::SExpr as s_1 => {
                if result.length() > 0 {
                    let prev_stmt_1 = result[result.length() - 1]
                    {
                        let (mutable prev_s_2, mutable ok_5) = try_as<&js_ast::SExpr>(prev_stmt_1.data)
                        if ok_5 {
                            prev_s_2.value = js_ast::join_with_comma(prev_s_2.value, s_1.value)
                            prev_s_2.does_not_affect_tree_shaking = prev_s_2.does_not_affect_tree_shaking and s_1.does_not_affect_tree_shaking
                            continue
                        }
                    }
                }
            }
            &js_ast::SSwitch as s_1 => {
                if result.length() > 0 {
                    let prev_stmt_2 = result[result.length() - 1]
                    {
                        let (mutable prev_s_3, mutable ok_6) = try_as<&js_ast::SExpr>(prev_stmt_2.data)
                        if ok_6 {
                            s_1.test = js_ast::join_with_comma(prev_s_3.value, s_1.test)
                            result = result[..<result.length() - 1]
                        }
                    }
                }
            }
            &js_ast::SIf as s_1 => {
                if result.length() > 0 {
                    let prev_stmt_3 = result[result.length() - 1]
                    {
                        let (mutable prev_s_4, mutable ok_7) = try_as<&js_ast::SExpr>(prev_stmt_3.data)
                        if ok_7 {
                            s_1.test = js_ast::join_with_comma(prev_s_4.value, s_1.test)
                            result = result[..<result.length() - 1]
                        }
                    }
                }
                if is_jump_statement(s_1.yes.data) {
                    let mutable optimize_implicit_jump = false
                    if result.length() > 0 {
                        let prev_stmt_4 = result[result.length() - 1]
                        {
                            let (mutable prev_s_5, mutable ok_8) = try_as<&js_ast::SIf>(prev_stmt_4.data)
                            if ok_8 and (prev_s_5.no_or_nil.data == nil) and jump_stmts_look_the_same(prev_s_5.yes.data, s_1.yes.data) {
                                s_1.test = js_ast::join_with_left_associative_op(js_ast::BIN_OP_LOGICAL_OR, prev_s_5.test, s_1.test)
                                result = result[..<result.length() - 1]
                            }
                        }
                    }
                    if kind == STMTS_LOOP_BODY {
                        {
                            let (continue_s, mutable ok_9) = try_as<&js_ast::SContinue>(s_1.yes.data)
                            if ok_9 and (continue_s.label == nil) {
                                optimize_implicit_jump = true
                            }
                        }
                    }
                    if kind == STMTS_FN_BODY {
                        {
                            let (return_s, mutable ok_10) = try_as<&js_ast::SReturn>(s_1.yes.data)
                            if ok_10 and (return_s.value_or_nil.data == nil) {
                                optimize_implicit_jump = true
                            }
                        }
                    }
                    if optimize_implicit_jump {
                        let mutable body: [js_ast::Stmt] = nil
                        if s_1.no_or_nil.data != nil {
                            body = body.appending(s_1.no_or_nil)
                        }
                        body = body.extend(stmts[i_1 + 1..])
                        let mutable can_move_branch_condition_outside_scope = true
                        for stmt_2 in body {
                            if statement_cares_about_scope(stmt_2) {
                                can_move_branch_condition_outside_scope = false
                                break
                            }
                        }
                        if can_move_branch_condition_outside_scope {
                            body = p.mangle_stmts(body, kind)
                            let mutable body_loc = s_1.yes.loc
                            if body.length() > 0 {
                                body_loc = body[0].loc
                            }
                            return p.mangle_if(result, stmt_1.loc, &js_ast::SIf { test: js_ast::simplify_boolean_expr(js_ast::not_(s_1.test)), yes: stmts_to_single_stmt(body_loc, body) })
                        }
                    }
                    if s_1.no_or_nil.data != nil {
                        loop {
                            result = result.appending(stmt_1)
                            stmt_1 = s_1.no_or_nil
                            s_1.no_or_nil = js_ast::Stmt {}
                            let mutable ok_11: boolean = false
                            (s_1, ok_11) = assert_as<&js_ast::SIf>(stmt_1.data)
                            if not ok_11 or not is_jump_statement(s_1.yes.data) or (s_1.no_or_nil.data == nil) {
                                break
                            }
                        }
                        result = append_if_body_preserving_scope(result, stmt_1)
                        if is_jump_statement(stmt_1.data) {
                            is_control_flow_dead = true
                        }
                        continue
                    }
                }
            }
            &js_ast::SReturn as s_1 => {
                if (result.length() > 0) and (s_1.value_or_nil.data != nil) {
                    let prev_stmt_5 = result[result.length() - 1]
                    {
                        let (mutable prev_s_6, mutable ok_12) = try_as<&js_ast::SExpr>(prev_stmt_5.data)
                        if ok_12 {
                            result[result.length() - 1] = js_ast::Stmt { loc: prev_stmt_5.loc, data: &js_ast::SReturn { value_or_nil: js_ast::join_with_comma(prev_s_6.value, s_1.value_or_nil) } }
                            continue
                        }
                    }
                }
                is_control_flow_dead = true
            }
            &js_ast::SThrow as s_1 => {
                if result.length() > 0 {
                    let prev_stmt_6 = result[result.length() - 1]
                    {
                        let (mutable prev_s_7, mutable ok_13) = try_as<&js_ast::SExpr>(prev_stmt_6.data)
                        if ok_13 {
                            result[result.length() - 1] = js_ast::Stmt { loc: prev_stmt_6.loc, data: &js_ast::SThrow { value: js_ast::join_with_comma(prev_s_7.value, s_1.value) } }
                            continue
                        }
                    }
                }
                is_control_flow_dead = true
            }
            &js_ast::SBreak | &js_ast::SContinue => {
                is_control_flow_dead = true
            }
            &js_ast::SFor as s_1 => {
                if result.length() > 0 {
                    let prev_stmt_7 = result[result.length() - 1]
                    {
                        let (mutable prev_s_8, mutable ok_14) = try_as<&js_ast::SExpr>(prev_stmt_7.data)
                        if ok_14 {
                            if s_1.init_or_nil.data == nil {
                                result[result.length() - 1] = stmt_1
                                s_1.init_or_nil = js_ast::Stmt { loc: prev_stmt_7.loc, data: &js_ast::SExpr { value: prev_s_8.value } }
                                continue
                            } else {
                                {
                                    let (s2, mutable ok_15) = try_as<&js_ast::SExpr>(s_1.init_or_nil.data)
                                    if ok_15 {
                                        result[result.length() - 1] = stmt_1
                                        s_1.init_or_nil = js_ast::Stmt { loc: prev_stmt_7.loc, data: &js_ast::SExpr { value: js_ast::join_with_comma(prev_s_8.value, s2.value) } }
                                        continue
                                    }
                                }
                            }
                        } else {
                            if s_1.init_or_nil.data == nil {
                                {
                                    let (s2_1, mutable ok_16) = try_as<&js_ast::SLocal>(prev_stmt_7.data)
                                    if ok_16 and (s2_1.kind == js_ast::LOCAL_VAR) and not s2_1.is_export {
                                        result[result.length() - 1] = stmt_1
                                        s_1.init_or_nil = prev_stmt_7
                                        continue
                                    }
                                }
                            } else {
                                {
                                    let (s2_2, mutable ok_17) = try_as<&js_ast::SLocal>(prev_stmt_7.data)
                                    if ok_17 and (s2_2.kind == js_ast::LOCAL_VAR) and not s2_2.is_export {
                                        {
                                            let (s3, mutable ok_18) = try_as<&js_ast::SLocal>(s_1.init_or_nil.data)
                                            if ok_18 and (s3.kind == js_ast::LOCAL_VAR) {
                                                result[result.length() - 1] = stmt_1
                                                s_1.init_or_nil.data = &js_ast::SLocal { kind: js_ast::LOCAL_VAR, decls: s2_2.decls.extend(s3.decls) }
                                                continue
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
            &js_ast::STry as s_1 => {
                if not p.options.unsupported_js_features.has(compat::OPTIONAL_CATCH_BINDING) and (s_1.catch != nil) {
                    {
                        let (id_2, mutable ok_19) = try_as<&js_ast::BIdentifier>(s_1.catch.binding_or_nil.data)
                        if ok_19 {
                            {
                                let symbol_1 = p.symbols[id_2.ref.inner_index]
                                if symbol_1.use_count_estimate == 0 {
                                    if symbol_1.link != js_ast::invalid_ref {
                                    } else if p.current_scope.contains_direct_eval {
                                    } else {
                                        s_1.catch.binding_or_nil.data = nil
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
        result = result.appending(stmt_1)
    }
    if result.length() > 0 {
        when kind is {
            STMTS_LOOP_BODY => {
                {
                    let (continue_s_1, mutable ok_20) = try_as<&js_ast::SContinue>(result[result.length() - 1].data)
                    if ok_20 and (continue_s_1.label == nil) {
                        result = result[..<result.length() - 1]
                    }
                }
            }
            STMTS_FN_BODY => {
                {
                    let (return_s_1, mutable ok_21) = try_as<&js_ast::SReturn>(result[result.length() - 1].data)
                    if ok_21 and (return_s_1.value_or_nil.data == nil) {
                        result = result[..<result.length() - 1]
                    }
                }
            }
        }
    }
    if result.length() >= 2 {
        let mutable last_stmt = result[result.length() - 1]
        {
            let (mutable last_return, mutable ok_22) = try_as<&js_ast::SReturn>(last_stmt.data)
            if ok_22 {
                label 'return_loop:
                while result.length() >= 2 {
                    let prev_index = result.length() - 2
                    let prev_stmt_8 = result[prev_index]
                    when prev_stmt_8.data is {
                        &js_ast::SExpr as prev_s_9 => {
                            if last_return.value_or_nil.data == nil {
                                break 'return_loop
                            }
                            last_return = &js_ast::SReturn { value_or_nil: js_ast::join_with_comma(prev_s_9.value, last_return.value_or_nil) }
                            last_stmt = js_ast::Stmt { loc: prev_stmt_8.loc, data: last_return }
                            result[prev_index] = last_stmt
                            result = result[..<result.length() - 1]
                        }
                        &js_ast::SIf as prev_s_9 => {
                            if prev_s_9.no_or_nil.data != nil {
                                break 'return_loop
                            }
                            let (prev_return, mutable ok_23) = try_as<&js_ast::SReturn>(prev_s_9.yes.data)
                            if not ok_23 {
                                break 'return_loop
                            }
                            let mutable left = prev_return.value_or_nil
                            let mutable right = last_return.value_or_nil
                            if left.data == nil {
                                left = js_ast::Expr { loc: prev_s_9.yes.loc, data: js_ast::e_undefined_shared }
                            }
                            if right.data == nil {
                                right = js_ast::Expr { loc: last_stmt.loc, data: js_ast::e_undefined_shared }
                            }
                            {
                                let (not_, mutable ok_24) = try_as<&js_ast::EUnary>(prev_s_9.test.data)
                                if ok_24 and (not_.op == js_ast::UN_OP_NOT) {
                                    prev_s_9.test = not_.value
                                    (left, right) = (right, left)
                                }
                            }
                            {
                                let (comma, mutable ok_25) = try_as<&js_ast::EBinary>(prev_s_9.test.data)
                                if ok_25 and (comma.op == js_ast::BIN_OP_COMMA) {
                                    last_return = &js_ast::SReturn { value_or_nil: js_ast::join_with_comma(comma.left, js_ast::mangle_if_expr(comma.right.loc, &js_ast::EIf { test: comma.right, yes: left, no: right }, p.options.unsupported_js_features, p.is_unbound)) }
                                } else {
                                    last_return = &js_ast::SReturn { value_or_nil: js_ast::mangle_if_expr(prev_s_9.test.loc, &js_ast::EIf { test: prev_s_9.test, yes: left, no: right }, p.options.unsupported_js_features, p.is_unbound) }
                                }
                            }
                            last_stmt = js_ast::Stmt { loc: prev_stmt_8.loc, data: last_return }
                            result[prev_index] = last_stmt
                            result = result[..<result.length() - 1]
                        }
                        _ => {
                            break 'return_loop
                        }
                    }
                }
            } else {
                {
                    let (mutable last_throw, mutable ok_26) = try_as<&js_ast::SThrow>(last_stmt.data)
                    if ok_26 {
                        label 'throw_loop:
                        while result.length() >= 2 {
                            let prev_index_1 = result.length() - 2
                            let prev_stmt_9 = result[prev_index_1]
                            when prev_stmt_9.data is {
                                &js_ast::SExpr as prev_s_10 => {
                                    last_throw = &js_ast::SThrow { value: js_ast::join_with_comma(prev_s_10.value, last_throw.value) }
                                    last_stmt = js_ast::Stmt { loc: prev_stmt_9.loc, data: last_throw }
                                    result[prev_index_1] = last_stmt
                                    result = result[..<result.length() - 1]
                                }
                                &js_ast::SIf as prev_s_10 => {
                                    if prev_s_10.no_or_nil.data != nil {
                                        break 'throw_loop
                                    }
                                    let (prev_throw, mutable ok_27) = try_as<&js_ast::SThrow>(prev_s_10.yes.data)
                                    if not ok_27 {
                                        break 'throw_loop
                                    }
                                    let mutable left_1 = prev_throw.value
                                    let mutable right_1 = last_throw.value
                                    {
                                        let (not__1, mutable ok_28) = try_as<&js_ast::EUnary>(prev_s_10.test.data)
                                        if ok_28 and (not__1.op == js_ast::UN_OP_NOT) {
                                            prev_s_10.test = not__1.value
                                            (left_1, right_1) = (right_1, left_1)
                                        }
                                    }
                                    {
                                        let (comma_1, mutable ok_29) = try_as<&js_ast::EBinary>(prev_s_10.test.data)
                                        if ok_29 and (comma_1.op == js_ast::BIN_OP_COMMA) {
                                            last_throw = &js_ast::SThrow { value: js_ast::join_with_comma(comma_1.left, js_ast::mangle_if_expr(comma_1.right.loc, &js_ast::EIf { test: comma_1.right, yes: left_1, no: right_1 }, p.options.unsupported_js_features, p.is_unbound)) }
                                        } else {
                                            last_throw = &js_ast::SThrow { value: js_ast::mangle_if_expr(prev_s_10.test.loc, &js_ast::EIf { test: prev_s_10.test, yes: left_1, no: right_1 }, p.options.unsupported_js_features, p.is_unbound) }
                                        }
                                    }
                                    last_stmt = js_ast::Stmt { loc: prev_stmt_9.loc, data: last_throw }
                                    result[prev_index_1] = last_stmt
                                    result = result[..<result.length() - 1]
                                }
                                _ => {
                                    break 'throw_loop
                                }
                            }
                        }
                    }
                }
            }
        }
    }
    return result
}

function (p: &Parser).substitute_single_use_symbol_in_stmt(stmt: js_ast::Stmt, ref: js_ast::Ref, replacement: js_ast::Expr) -> boolean {
    let mutable expr: &js_ast::Expr = nil
    when stmt.data is {
        &js_ast::SExpr as s => {
            expr = &s.value
        }
        &js_ast::SThrow as s => {
            expr = &s.value
        }
        &js_ast::SReturn as s => {
            expr = &s.value_or_nil
        }
        &js_ast::SIf as s => {
            expr = &s.test
        }
        &js_ast::SSwitch as s => {
            expr = &s.test
        }
        &js_ast::SLocal as s => {
            {
                let first = &s.decls[0]
                if first.value_or_nil.data != nil {
                    {
                        let (_, ok) = try_as<&js_ast::BIdentifier>(first.binding.data)
                        if ok {
                            expr = &first.value_or_nil
                        }
                    }
                }
            }
        }
    }
    if expr != nil {
        let replacement_can_be_removed = js_ast::expr_can_be_removed_if_unused(replacement, p.is_unbound)
        {
            let (new_1, status) = p.substitute_single_use_symbol_in_expr(*expr, ref, replacement, replacement_can_be_removed)
            if status == SUBSTITUTE_SUCCESS {
                *expr = new_1
                return true
            }
        }
    }
    return false
}

type SubstituteStatus = uint8

const SUBSTITUTE_CONTINUE: SubstituteStatus = 0
const SUBSTITUTE_SUCCESS: SubstituteStatus = 1
const SUBSTITUTE_FAILURE: SubstituteStatus = 2

function (p: &Parser).substitute_single_use_symbol_in_expr(mutable expr: js_ast::Expr, ref: js_ast::Ref, replacement: js_ast::Expr, replacement_can_be_removed: boolean) -> (js_ast::Expr, SubstituteStatus) {
    when expr.data is {
        &js_ast::EIdentifier as e => {
            if e.ref == ref {
                p.ignore_usage(ref)
                return (replacement, SUBSTITUTE_SUCCESS)
            }
        }
        &js_ast::ESpread as e => {
            {
                let (value, status) = p.substitute_single_use_symbol_in_expr(e.value, ref, replacement, replacement_can_be_removed)
                if status != SUBSTITUTE_CONTINUE {
                    e.value = value
                    return (expr, status)
                }
            }
        }
        &js_ast::EAwait as e => {
            {
                let (value_1, status_1) = p.substitute_single_use_symbol_in_expr(e.value, ref, replacement, replacement_can_be_removed)
                if status_1 != SUBSTITUTE_CONTINUE {
                    e.value = value_1
                    return (expr, status_1)
                }
            }
        }
        &js_ast::EYield as e => {
            if e.value_or_nil.data != nil {
                {
                    let (value_2, status_2) = p.substitute_single_use_symbol_in_expr(e.value_or_nil, ref, replacement, replacement_can_be_removed)
                    if status_2 != SUBSTITUTE_CONTINUE {
                        e.value_or_nil = value_2
                        return (expr, status_2)
                    }
                }
            }
        }
        &js_ast::EImportCall as e => {
            {
                let (value_3, status_3) = p.substitute_single_use_symbol_in_expr(e.expr, ref, replacement, replacement_can_be_removed)
                if status_3 != SUBSTITUTE_CONTINUE {
                    e.expr = value_3
                    return (expr, status_3)
                }
            }
            if replacement_can_be_removed and js_ast::expr_can_be_removed_if_unused(e.expr, p.is_unbound) {
                return (expr, SUBSTITUTE_CONTINUE)
            }
        }
        &js_ast::EUnary as e => {
            when e.op is {
                js_ast::UN_OP_PRE_INC | js_ast::UN_OP_POST_INC | js_ast::UN_OP_PRE_DEC | js_ast::UN_OP_POST_DEC | js_ast::UN_OP_DELETE => {
                }
                _ => {
                    {
                        let (value_4, status_4) = p.substitute_single_use_symbol_in_expr(e.value, ref, replacement, replacement_can_be_removed)
                        if status_4 != SUBSTITUTE_CONTINUE {
                            e.value = value_4
                            return (expr, status_4)
                        }
                    }
                }
            }
        }
        &js_ast::EDot as e => {
            {
                let (value_5, status_5) = p.substitute_single_use_symbol_in_expr(e.target, ref, replacement, replacement_can_be_removed)
                if status_5 != SUBSTITUTE_CONTINUE {
                    e.target = value_5
                    return (expr, status_5)
                }
            }
        }
        &js_ast::EBinary as e => {
            if e.op.binary_assign_target() == js_ast::ASSIGN_TARGET_NONE {
                {
                    let (value_6, status_6) = p.substitute_single_use_symbol_in_expr(e.left, ref, replacement, replacement_can_be_removed)
                    if status_6 != SUBSTITUTE_CONTINUE {
                        e.left = value_6
                        return (expr, status_6)
                    }
                }
            } else if not js_ast::expr_can_be_removed_if_unused(e.left, p.is_unbound) {
                return (expr, SUBSTITUTE_FAILURE)
            } else if (e.op.binary_assign_target() == js_ast::ASSIGN_TARGET_UPDATE) and not replacement_can_be_removed {
                return (expr, SUBSTITUTE_FAILURE)
            }
            {
                let (value_7, status_7) = p.substitute_single_use_symbol_in_expr(e.right, ref, replacement, replacement_can_be_removed)
                if status_7 != SUBSTITUTE_CONTINUE {
                    e.right = value_7
                    return (expr, status_7)
                }
            }
        }
        &js_ast::EIf as e => {
            {
                let (value_8, status_8) = p.substitute_single_use_symbol_in_expr(e.test, ref, replacement, replacement_can_be_removed)
                if status_8 != SUBSTITUTE_CONTINUE {
                    e.test = value_8
                    return (expr, status_8)
                }
            }
            if replacement_can_be_removed {
                let (yes_value, yes_status) = p.substitute_single_use_symbol_in_expr(e.yes, ref, replacement, replacement_can_be_removed)
                if yes_status == SUBSTITUTE_SUCCESS {
                    e.yes = yes_value
                    return (expr, yes_status)
                }
                let (no_value, no_status) = p.substitute_single_use_symbol_in_expr(e.no, ref, replacement, replacement_can_be_removed)
                if no_status == SUBSTITUTE_SUCCESS {
                    e.no = no_value
                    return (expr, no_status)
                }
                if (yes_status != SUBSTITUTE_CONTINUE) or (no_status != SUBSTITUTE_CONTINUE) {
                    return (expr, SUBSTITUTE_FAILURE)
                }
            }
        }
        &js_ast::EIndex as e => {
            {
                let (value_9, status_9) = p.substitute_single_use_symbol_in_expr(e.target, ref, replacement, replacement_can_be_removed)
                if status_9 != SUBSTITUTE_CONTINUE {
                    e.target = value_9
                    return (expr, status_9)
                }
            }
            if replacement_can_be_removed or (e.optional_chain == js_ast::OPTIONAL_CHAIN_NONE) {
                {
                    let (value_10, status_10) = p.substitute_single_use_symbol_in_expr(e.index, ref, replacement, replacement_can_be_removed)
                    if status_10 != SUBSTITUTE_CONTINUE {
                        e.index = value_10
                        return (expr, status_10)
                    }
                }
            }
        }
        &js_ast::ECall as e => {
            let (_, is_dot) = try_as<&js_ast::EDot>(replacement.data)
            let (_, is_index) = try_as<&js_ast::EIndex>(replacement.data)
            if is_dot or is_index {
                {
                    let (id, ok) = try_as<&js_ast::EIdentifier>(e.target.data)
                    if ok and (id.ref == ref) {
                        break
                    }
                }
            }
            {
                let (value_11, status_11) = p.substitute_single_use_symbol_in_expr(e.target, ref, replacement, replacement_can_be_removed)
                if status_11 != SUBSTITUTE_CONTINUE {
                    e.target = value_11
                    return (expr, status_11)
                }
            }
            if replacement_can_be_removed or (e.optional_chain == js_ast::OPTIONAL_CHAIN_NONE) {
                for (i, arg) in e.args {
                    {
                        let (value_12, status_12) = p.substitute_single_use_symbol_in_expr(arg, ref, replacement, replacement_can_be_removed)
                        if status_12 != SUBSTITUTE_CONTINUE {
                            e.args[i] = value_12
                            return (expr, status_12)
                        }
                    }
                }
            }
        }
        &js_ast::EArray as e => {
            for (i_1, item) in e.items {
                {
                    let (value_13, status_13) = p.substitute_single_use_symbol_in_expr(item, ref, replacement, replacement_can_be_removed)
                    if status_13 != SUBSTITUTE_CONTINUE {
                        e.items[i_1] = value_13
                        return (expr, status_13)
                    }
                }
            }
        }
        &js_ast::EObject as e => {
            for (i_2, property) in e.properties {
                if property.flags.has(js_ast::PROPERTY_IS_COMPUTED) {
                    {
                        let (value_14, status_14) = p.substitute_single_use_symbol_in_expr(property.key, ref, replacement, replacement_can_be_removed)
                        if status_14 != SUBSTITUTE_CONTINUE {
                            e.properties[i_2].key = value_14
                            return (expr, status_14)
                        }
                    }
                    return (expr, SUBSTITUTE_FAILURE)
                }
                if property.value_or_nil.data != nil {
                    {
                        let (value_15, status_15) = p.substitute_single_use_symbol_in_expr(property.value_or_nil, ref, replacement, replacement_can_be_removed)
                        if status_15 != SUBSTITUTE_CONTINUE {
                            e.properties[i_2].value_or_nil = value_15
                            return (expr, status_15)
                        }
                    }
                }
            }
        }
        &js_ast::ETemplate as e => {
            if e.tag_or_nil.data != nil {
                {
                    let (value_16, status_16) = p.substitute_single_use_symbol_in_expr(e.tag_or_nil, ref, replacement, replacement_can_be_removed)
                    if status_16 != SUBSTITUTE_CONTINUE {
                        e.tag_or_nil = value_16
                        return (expr, status_16)
                    }
                }
            }
            for (i_3, part) in e.parts {
                {
                    let (value_17, status_17) = p.substitute_single_use_symbol_in_expr(part.value, ref, replacement, replacement_can_be_removed)
                    if status_17 != SUBSTITUTE_CONTINUE {
                        e.parts[i_3].value = value_17
                        when value_17.data is {
                            &js_ast::EString | &js_ast::ENumber => {
                                expr = js_ast::inline_strings_and_numbers_into_template(expr.loc, e)
                            }
                        }
                        return (expr, status_17)
                    }
                }
            }
        }
    }
    if replacement_can_be_removed and js_ast::expr_can_be_removed_if_unused(expr, p.is_unbound) {
        return (expr, SUBSTITUTE_CONTINUE)
    }
    if js_ast::is_primitive_literal(expr.data) {
        return (expr, SUBSTITUTE_CONTINUE)
    }
    return (expr, SUBSTITUTE_FAILURE)
}

function (mutable p: &Parser).visit_loop_body(mutable stmt: js_ast::Stmt) -> js_ast::Stmt {
    let old_is_inside_loop = p.fn_or_arrow_data_visit.is_inside_loop
    p.fn_or_arrow_data_visit.is_inside_loop = true
    p.loop_body = stmt.data
    stmt = p.visit_single_stmt(stmt, STMTS_LOOP_BODY)
    p.fn_or_arrow_data_visit.is_inside_loop = old_is_inside_loop
    return stmt
}

function (p: &Parser).visit_single_stmt(mutable stmt: js_ast::Stmt, kind: StmtsKind) -> js_ast::Stmt {
    {
        let (mutable block, ok) = try_as<&js_ast::SBlock>(stmt.data)
        if ok {
            p.push_scope_for_visit_pass(js_ast::SCOPE_BLOCK, stmt.loc)
            block.stmts = p.visit_stmts(block.stmts, kind)
            p.pop_scope()
            if p.options.minify_syntax {
                stmt = stmts_to_single_stmt(stmt.loc, block.stmts)
            }
            return stmt
        }
    }
    let (fn, ok_1) = try_as<&js_ast::SFunction>(stmt.data)
    let has_if_scope = ok_1 and fn.fn.has_if_scope
    if has_if_scope {
        p.push_scope_for_visit_pass(js_ast::SCOPE_BLOCK, stmt.loc)
        if p.is_strict_mode() {
            p.mark_strict_mode_feature(IF_ELSE_FUNCTION_STMT, js_lexer::range_of_identifier(p.source, stmt.loc), "")
        }
    }
    let stmts = p.visit_stmts(([js_ast::Stmt]) { stmt }, kind)
    if has_if_scope {
        p.pop_scope()
    }
    return stmts_to_single_stmt(stmt.loc, stmts)
}

// One statement could potentially expand to several statements
function stmts_to_single_stmt(loc: logger::Loc, stmts: [js_ast::Stmt]) -> js_ast::Stmt {
    if stmts.length() == 0 {
        return js_ast::Stmt { loc: loc, data: js_ast::s_empty_shared }
    }
    if (stmts.length() == 1) and not statement_cares_about_scope(stmts[0]) {
        return stmts[0]
    }
    return js_ast::Stmt { loc: loc, data: &js_ast::SBlock { stmts: stmts } }
}

function (mutable p: &Parser).visit_for_loop_init(stmt: js_ast::Stmt, is_in_or_of: boolean) -> js_ast::Stmt {
    when stmt.data is {
        &js_ast::SExpr as s => {
            let mutable assign_target = js_ast::ASSIGN_TARGET_NONE
            if is_in_or_of {
                assign_target = js_ast::ASSIGN_TARGET_REPLACE
            }
            p.stmt_expr_value = s.value.data
            (s.value, _) = p.visit_expr_in_out(s.value, ExprIn { assign_target: assign_target })
        }
        &js_ast::SLocal as s => {
            for i in 0..<s.decls.length() {
                let mutable d = &s.decls[i]
                p.visit_binding(d.binding, BindingOpts {})
                if d.value_or_nil.data != nil {
                    d.value_or_nil = p.visit_expr(d.value_or_nil)
                }
            }
            s.decls = p.lower_object_rest_in_decls(s.decls)
            s.kind = p.select_local_kind(s.kind)
        }
        _ => {
            panic("Internal error")
        }
    }
    return stmt
}

function (mutable p: &Parser).record_declared_symbol(ref: js_ast::Ref) {
    p.declared_symbols = p.declared_symbols.appending(js_ast::DeclaredSymbol { ref: ref, is_top_level: p.current_scope == p.module_scope })
}

struct BindingOpts {
    duplicate_arg_check: {string: logger::Range},
}

function (p: &Parser).visit_binding(binding: js_ast::Binding, mutable opts: BindingOpts) {
    when binding.data is {
        &js_ast::BMissing => {
        }
        &js_ast::BIdentifier as b => {
            p.record_declared_symbol(b.ref)
            let name = p.symbols[b.ref.inner_index].original_name
            p.validate_declared_symbol_name(binding.loc, name)
            if opts.duplicate_arg_check != nil {
                let r = js_lexer::range_of_identifier(p.source, binding.loc)
                {
                    let first_range = opts.duplicate_arg_check[name]
                    if first_range.len > 0 {
                        p.log.add_error_with_notes(&p.tracker, r, fmt::sprintf("%q cannot be bound multiple times in the same parameter list", name), ([logger::MsgData]) { p.tracker.msg_data(first_range, fmt::sprintf("The name %q was originally bound here:", name)) })
                    } else {
                        opts.duplicate_arg_check[name] = r
                    }
                }
            }
        }
        &js_ast::BArray as b => {
            for i in 0..<b.items.length() {
                let mutable item = &b.items[i]
                p.visit_binding(item.binding, opts)
                if item.default_value_or_nil.data != nil {
                    let was_anonymous_named_expr = p.is_anonymous_named_expr(item.default_value_or_nil)
                    item.default_value_or_nil = p.visit_expr(item.default_value_or_nil)
                    {
                        let (id, ok) = try_as<&js_ast::BIdentifier>(item.binding.data)
                        if ok {
                            item.default_value_or_nil = p.maybe_keep_expr_symbol_name(item.default_value_or_nil, p.symbols[id.ref.inner_index].original_name, was_anonymous_named_expr)
                        }
                    }
                }
            }
        }
        &js_ast::BObject as b => {
            for (i_1, property) in b.properties {
                if not property.is_spread {
                    {
                        let (mutable mangled, ok_1) = try_as<&js_ast::EMangledProp>(property.key.data)
                        if ok_1 {
                            mangled.ref = p.symbol_for_mangled_prop(p.load_name_from_ref(mangled.ref))
                        } else {
                            (property.key, _) = p.visit_expr_in_out(property.key, ExprIn { should_mangle_strings_as_props: true })
                        }
                    }
                }
                p.visit_binding(property.value, opts)
                if property.default_value_or_nil.data != nil {
                    let was_anonymous_named_expr_1 = p.is_anonymous_named_expr(property.default_value_or_nil)
                    property.default_value_or_nil = p.visit_expr(property.default_value_or_nil)
                    {
                        let (id_1, ok_2) = try_as<&js_ast::BIdentifier>(property.value.data)
                        if ok_2 {
                            property.default_value_or_nil = p.maybe_keep_expr_symbol_name(property.default_value_or_nil, p.symbols[id_1.ref.inner_index].original_name, was_anonymous_named_expr_1)
                        }
                    }
                }
                b.properties[i_1] = property
            }
        }
        _ => {
            panic("Internal error")
        }
    }
}

function statement_cares_about_scope(stmt: js_ast::Stmt) -> boolean {
    when stmt.data is {
        &js_ast::SBlock | &js_ast::SEmpty | &js_ast::SDebugger | &js_ast::SExpr | &js_ast::SIf | &js_ast::SFor | &js_ast::SForIn | &js_ast::SForOf | &js_ast::SDoWhile | &js_ast::SWhile | &js_ast::SWith | &js_ast::STry | &js_ast::SSwitch | &js_ast::SReturn | &js_ast::SThrow | &js_ast::SBreak | &js_ast::SContinue | &js_ast::SDirective | &js_ast::SLabel => {
            return false
        }
        &js_ast::SLocal as s => {
            return s.kind != js_ast::LOCAL_VAR
        }
        _ => {
            return true
        }
    }
}

function drop_first_statement(body: js_ast::Stmt, replace_or_nil: js_ast::Stmt) -> js_ast::Stmt {
    {
        let (mutable block, ok) = try_as<&js_ast::SBlock>(body.data)
        if ok and (block.stmts.length() > 0) {
            if replace_or_nil.data != nil {
                block.stmts[0] = replace_or_nil
            } else if (block.stmts.length() == 2) and not statement_cares_about_scope(block.stmts[1]) {
                return block.stmts[1]
            } else {
                block.stmts = block.stmts[1..]
            }
            return body
        }
    }
    if replace_or_nil.data != nil {
        return replace_or_nil
    }
    return js_ast::Stmt { loc: body.loc, data: js_ast::s_empty_shared }
}

function mangle_for(mutable s: &js_ast::SFor) {
    let mutable first = s.body
    {
        let (block, ok) = try_as<&js_ast::SBlock>(first.data)
        if ok and (block.stmts.length() > 0) {
            first = block.stmts[0]
        }
    }
    {
        let (if_s, ok_1) = try_as<&js_ast::SIf>(first.data)
        if ok_1 {
            {
                let (break_s, ok_2) = try_as<&js_ast::SBreak>(if_s.yes.data)
                if ok_2 and (break_s.label == nil) {
                    let mutable not_: js_ast::Expr = js_ast::Expr {}
                    {
                        let (unary, ok_3) = try_as<&js_ast::EUnary>(if_s.test.data)
                        if ok_3 and (unary.op == js_ast::UN_OP_NOT) {
                            not_ = unary.value
                        } else {
                            not_ = js_ast::not_(if_s.test)
                        }
                    }
                    if s.test_or_nil.data != nil {
                        s.test_or_nil = js_ast::Expr { loc: s.test_or_nil.loc, data: &js_ast::EBinary { op: js_ast::BIN_OP_LOGICAL_AND, left: s.test_or_nil, right: not_ } }
                    } else {
                        s.test_or_nil = not_
                    }
                    s.body = drop_first_statement(s.body, if_s.no_or_nil)
                    return
                }
            }
            if if_s.no_or_nil.data != nil {
                {
                    let (break_s_1, ok_4) = try_as<&js_ast::SBreak>(if_s.no_or_nil.data)
                    if ok_4 and (break_s_1.label == nil) {
                        if s.test_or_nil.data != nil {
                            s.test_or_nil = js_ast::Expr { loc: s.test_or_nil.loc, data: &js_ast::EBinary { op: js_ast::BIN_OP_LOGICAL_AND, left: s.test_or_nil, right: if_s.test } }
                        } else {
                            s.test_or_nil = if_s.test
                        }
                        s.body = drop_first_statement(s.body, if_s.yes)
                        return
                    }
                }
            }
        }
    }
}

function append_if_body_preserving_scope(stmts: [js_ast::Stmt], body: js_ast::Stmt) -> [js_ast::Stmt] {
    {
        let (block, ok) = try_as<&js_ast::SBlock>(body.data)
        if ok {
            let mutable keep_block = false
            for stmt in block.stmts {
                if statement_cares_about_scope(stmt) {
                    keep_block = true
                    break
                }
            }
            if not keep_block {
                return stmts.extend(block.stmts)
            }
        }
    }
    if statement_cares_about_scope(body) {
        return stmts.appending(js_ast::Stmt { loc: body.loc, data: &js_ast::SBlock { stmts: ([js_ast::Stmt]) { body } } })
    }
    return stmts.appending(body)
}

function (p: &Parser).mangle_if(mutable stmts: [js_ast::Stmt], loc: logger::Loc, mutable s: &js_ast::SIf) -> [js_ast::Stmt] {
    {
        let (boolean_1, side_effects, ok) = js_ast::to_boolean_with_side_effects(s.test.data)
        if ok {
            if boolean_1 {
                if (s.no_or_nil.data == nil) or not should_keep_stmt_in_dead_control_flow(s.no_or_nil) {
                    if side_effects == js_ast::COULD_HAVE_SIDE_EFFECTS {
                        {
                            let test = js_ast::simplify_unused_expr(s.test, p.options.unsupported_js_features, p.is_unbound)
                            if test.data != nil {
                                stmts = stmts.appending(js_ast::Stmt { loc: s.test.loc, data: &js_ast::SExpr { value: test } })
                            }
                        }
                    }
                    return append_if_body_preserving_scope(stmts, s.yes)
                } else {
                }
            } else {
                if not should_keep_stmt_in_dead_control_flow(s.yes) {
                    if side_effects == js_ast::COULD_HAVE_SIDE_EFFECTS {
                        {
                            let test_1 = js_ast::simplify_unused_expr(s.test, p.options.unsupported_js_features, p.is_unbound)
                            if test_1.data != nil {
                                stmts = stmts.appending(js_ast::Stmt { loc: s.test.loc, data: &js_ast::SExpr { value: test_1 } })
                            }
                        }
                    }
                    if s.no_or_nil.data == nil {
                        return stmts
                    }
                    return append_if_body_preserving_scope(stmts, s.no_or_nil)
                } else {
                }
            }
        }
    }
    let mutable expr: js_ast::Expr = js_ast::Expr {}
    {
        let (yes, ok_1) = try_as<&js_ast::SExpr>(s.yes.data)
        if ok_1 {
            if s.no_or_nil.data == nil {
                {
                    let (not_, ok_2) = try_as<&js_ast::EUnary>(s.test.data)
                    if ok_2 and (not_.op == js_ast::UN_OP_NOT) {
                        expr = js_ast::join_with_left_associative_op(js_ast::BIN_OP_LOGICAL_OR, not_.value, yes.value)
                    } else {
                        expr = js_ast::join_with_left_associative_op(js_ast::BIN_OP_LOGICAL_AND, s.test, yes.value)
                    }
                }
            } else {
                {
                    let (no, ok_3) = try_as<&js_ast::SExpr>(s.no_or_nil.data)
                    if ok_3 {
                        expr = js_ast::mangle_if_expr(loc, &js_ast::EIf { test: s.test, yes: yes.value, no: no.value }, p.options.unsupported_js_features, p.is_unbound)
                    }
                }
            }
        } else {
            {
                let (_, ok_4) = try_as<&js_ast::SEmpty>(s.yes.data)
                if ok_4 {
                    if s.no_or_nil.data == nil {
                        if js_ast::expr_can_be_removed_if_unused(s.test, p.is_unbound) {
                            return stmts
                        } else {
                            expr = s.test
                        }
                    } else {
                        {
                            let (no_1, ok_5) = try_as<&js_ast::SExpr>(s.no_or_nil.data)
                            if ok_5 {
                                {
                                    let (not__1, ok_6) = try_as<&js_ast::EUnary>(s.test.data)
                                    if ok_6 and (not__1.op == js_ast::UN_OP_NOT) {
                                        expr = js_ast::join_with_left_associative_op(js_ast::BIN_OP_LOGICAL_AND, not__1.value, no_1.value)
                                    } else {
                                        expr = js_ast::join_with_left_associative_op(js_ast::BIN_OP_LOGICAL_OR, s.test, no_1.value)
                                    }
                                }
                            } else {
                                {
                                    let (not__2, ok_7) = try_as<&js_ast::EUnary>(s.test.data)
                                    if ok_7 and (not__2.op == js_ast::UN_OP_NOT) {
                                        s.test = not__2.value
                                        s.yes = s.no_or_nil
                                        s.no_or_nil = js_ast::Stmt {}
                                    } else {
                                        s.test = js_ast::not_(s.test)
                                        s.yes = s.no_or_nil
                                        s.no_or_nil = js_ast::Stmt {}
                                    }
                                }
                            }
                        }
                    }
                } else {
                    if s.no_or_nil.data != nil {
                        {
                            let (not__3, ok_8) = try_as<&js_ast::EUnary>(s.test.data)
                            if ok_8 and (not__3.op == js_ast::UN_OP_NOT) {
                                s.test = not__3.value
                                (s.yes, s.no_or_nil) = (s.no_or_nil, s.yes)
                            }
                        }
                    } else {
                        {
                            let (s2, ok_9) = try_as<&js_ast::SIf>(s.yes.data)
                            if ok_9 and (s2.no_or_nil.data == nil) {
                                s.test = js_ast::join_with_left_associative_op(js_ast::BIN_OP_LOGICAL_AND, s.test, s2.test)
                                s.yes = s2.yes
                            }
                        }
                    }
                }
            }
        }
    }
    if expr.data != nil {
        expr = js_ast::simplify_unused_expr(expr, p.options.unsupported_js_features, p.is_unbound)
        return stmts.appending(js_ast::Stmt { loc: loc, data: &js_ast::SExpr { value: expr } })
    }
    return stmts.appending(js_ast::Stmt { loc: loc, data: s })
}

function (p: &Parser).is_anonymous_named_expr(expr: js_ast::Expr) -> boolean {
    when expr.data is {
        &js_ast::EArrow => {
            return true
        }
        &js_ast::EFunction as e => {
            return e.fn.name == nil
        }
        &js_ast::EClass as e => {
            if e.class.name == nil {
                for prop in e.class.properties {
                    if property_prevents_keep_names(&prop) {
                        return false
                    }
                }
                return true
            }
        }
    }
    return false
}

function (p: &Parser).maybe_keep_expr_symbol_name(value: js_ast::Expr, name: string, was_anonymous_named_expr: boolean) -> js_ast::Expr {
    if p.options.keep_names and was_anonymous_named_expr {
        return p.keep_expr_symbol_name(value, name)
    }
    return value
}

function (p: &Parser).keep_expr_symbol_name(mutable value: js_ast::Expr, name: string) -> js_ast::Expr {
    value = p.call_runtime(value.loc, "__name", ([js_ast::Expr]) { value, js_ast::Expr { loc: value.loc, data: &js_ast::EString { value: helpers::string_to_utf16(name) } } })
    assert_as<&js_ast::ECall>(value.data).can_be_unwrapped_if_unused = true
    return value
}

function (mutable p: &Parser).keep_stmt_symbol_name(loc: logger::Loc, ref: js_ast::Ref, name: string) -> js_ast::Stmt {
    p.symbols[ref.inner_index].flags |= js_ast::DID_KEEP_NAME
    return js_ast::Stmt { loc: loc, data: &js_ast::SExpr { value: p.call_runtime(loc, "__name", ([js_ast::Expr]) { js_ast::Expr { loc: loc, data: &js_ast::EIdentifier { ref: ref } }, js_ast::Expr { loc: loc, data: &js_ast::EString { value: helpers::string_to_utf16(name) } } }), does_not_affect_tree_shaking: true } }
}

function (mutable p: &Parser).visit_and_append_stmt(mutable stmts: [js_ast::Stmt], mutable stmt: js_ast::Stmt) -> [js_ast::Stmt] {
    let was_after_after_const_local_prefix = p.current_scope.is_after_const_local_prefix
    p.current_scope.is_after_const_local_prefix = true
    when stmt.data is {
        &js_ast::SEmpty | &js_ast::SComment => {
            p.current_scope.is_after_const_local_prefix = was_after_after_const_local_prefix
        }
        &js_ast::SDebugger => {
            p.current_scope.is_after_const_local_prefix = was_after_after_const_local_prefix
            if p.options.drop_debugger {
                return stmts
            }
        }
        &js_ast::STypeScript => {
            p.current_scope.is_after_const_local_prefix = was_after_after_const_local_prefix
            return stmts
        }
        &js_ast::SDirective as s => {
            p.current_scope.is_after_const_local_prefix = was_after_after_const_local_prefix
            if p.is_strict_mode() and (s.legacy_octal_loc.start > 0) {
                p.mark_strict_mode_feature(LEGACY_OCTAL_ESCAPE, p.source.range_of_legacy_octal_escape(s.legacy_octal_loc), "")
            }
        }
        &js_ast::SImport as s => {
            p.record_declared_symbol(s.namespace_ref)
            if s.default_name != nil {
                p.record_declared_symbol(s.default_name.ref)
            }
            if s.items != nil {
                for item in *s.items {
                    p.record_declared_symbol(item.name.ref)
                }
            }
        }
        &js_ast::SExportClause as s => {
            let mutable end = 0
            for item_1 in s.items {
                let mutable name = p.load_name_from_ref(item_1.name.ref)
                let ref = p.find_symbol(item_1.alias_loc, name).ref
                if p.symbols[ref.inner_index].kind == js_ast::SYMBOL_UNBOUND {
                    if not p.options.ts.parse {
                        let r = js_lexer::range_of_identifier(p.source, item_1.name.loc)
                        p.log.add_error(&p.tracker, r, fmt::sprintf("%q is not declared in this file", name))
                    }
                    continue
                }
                item_1.name.ref = ref
                s.items[end] = item_1
                end += 1
            }
            s.items = s.items[..<end]
        }
        &js_ast::SExportFrom as s => {
            let mutable name_1 = p.load_name_from_ref(s.namespace_ref)
            s.namespace_ref = p.new_symbol(js_ast::SYMBOL_OTHER, name_1)
            p.current_scope.generated = p.current_scope.generated.appending(s.namespace_ref)
            p.record_declared_symbol(s.namespace_ref)
            for (i, item_2) in s.items {
                let mutable name_2 = p.load_name_from_ref(item_2.name.ref)
                let ref_1 = p.new_symbol(js_ast::SYMBOL_OTHER, name_2)
                p.current_scope.generated = p.current_scope.generated.appending(ref_1)
                p.record_declared_symbol(ref_1)
                s.items[i].name.ref = ref_1
            }
        }
        &js_ast::SExportStar as s => {
            let mutable name_3 = p.load_name_from_ref(s.namespace_ref)
            s.namespace_ref = p.new_symbol(js_ast::SYMBOL_OTHER, name_3)
            p.current_scope.generated = p.current_scope.generated.appending(s.namespace_ref)
            p.record_declared_symbol(s.namespace_ref)
            if s.alias != nil {
                if p.options.unsupported_js_features.has(compat::EXPORT_STAR_AS) {
                    p.record_usage(s.namespace_ref)
                    return stmts.appending_all([js_ast::Stmt { loc: stmt.loc, data: &js_ast::SImport { namespace_ref: s.namespace_ref, star_name_loc: &s.alias.loc, import_record_index: s.import_record_index } }, js_ast::Stmt { loc: stmt.loc, data: &js_ast::SExportClause { items: ([js_ast::ClauseItem]) { js_ast::ClauseItem { alias: s.alias.original_name, original_name: s.alias.original_name, alias_loc: s.alias.loc, name: js_ast::LocRef { loc: s.alias.loc, ref: s.namespace_ref } } }, is_single_line: true } }])
                }
            }
        }
        &js_ast::SExportDefault as s => {
            p.record_declared_symbol(s.default_name.ref)
            when s.value.data is {
                &js_ast::SExpr as s2 => {
                    let was_anonymous_named_expr = p.is_anonymous_named_expr(s2.value)
                    s2.value = p.visit_expr(s2.value)
                    s2.value = p.maybe_keep_expr_symbol_name(s2.value, "default", was_anonymous_named_expr)
                    if p.options.ts.parse {
                        {
                            let (id, mutable ok) = try_as<&js_ast::EIdentifier>(s2.value.data)
                            if ok {
                                let symbol = p.symbols[id.ref.inner_index]
                                if (symbol.kind == js_ast::SYMBOL_UNBOUND) and p.local_type_names[symbol.original_name] {
                                    return stmts
                                }
                            }
                        }
                    }
                    stmts = stmts.appending(stmt)
                }
                &js_ast::SFunction as s2 => {
                    let mutable name_4: string = ""
                    if p.options.keep_names {
                        if s2.fn.name == nil {
                            let clone = s.default_name
                            s2.fn.name = &clone
                            name_4 = "default"
                        } else {
                            name_4 = p.symbols[s2.fn.name.ref.inner_index].original_name
                        }
                    }
                    p.visit_fn(&s2.fn, s2.fn.open_paren_loc, VisitFnOpts {})
                    stmts = stmts.appending(stmt)
                    if p.options.keep_names and (s2.fn.name != nil) {
                        stmts = stmts.appending(p.keep_stmt_symbol_name(s2.fn.name.loc, s2.fn.name.ref, name_4))
                    }
                }
                &js_ast::SClass as s2 => {
                    let result = p.visit_class(s.value.loc, &s2.class, s.default_name.ref)
                    let (class_stmts, _) = p.lower_class(stmt, js_ast::Expr {}, result)
                    stmts = stmts.extend(class_stmts)
                }
                _ => {
                    panic("Internal error")
                }
            }
            if p.symbols[s.default_name.ref.inner_index].original_name == "default" {
                p.symbols[s.default_name.ref.inner_index].original_name = p.source.identifier_name + "_default"
            }
            return stmts
        }
        &js_ast::SExportEquals as s => {
            stmts = stmts.appending(js_ast::assign_stmt(js_ast::Expr { loc: stmt.loc, data: &js_ast::EDot { target: js_ast::Expr { loc: stmt.loc, data: &js_ast::EIdentifier { ref: p.module_ref } }, name: "exports", name_loc: stmt.loc } }, p.visit_expr(s.value)))
            p.record_usage(p.module_ref)
            return stmts
        }
        &js_ast::SBreak as s => {
            if s.label != nil {
                let mutable name_5 = p.load_name_from_ref(s.label.ref)
                (s.label.ref, _, _) = p.find_label_symbol(s.label.loc, name_5)
            } else if not p.fn_or_arrow_data_visit.is_inside_loop and not p.fn_or_arrow_data_visit.is_inside_switch {
                let r_1 = js_lexer::range_of_identifier(p.source, stmt.loc)
                p.log.add_error(&p.tracker, r_1, "Cannot use \"break\" here:")
            }
        }
        &js_ast::SContinue as s => {
            if s.label != nil {
                let mutable name_6 = p.load_name_from_ref(s.label.ref)
                let mutable is_loop: boolean = false
                let mutable ok_1: boolean = false
                (s.label.ref, is_loop, ok_1) = p.find_label_symbol(s.label.loc, name_6)
                if ok_1 and not is_loop {
                    let r_2 = js_lexer::range_of_identifier(p.source, s.label.loc)
                    p.log.add_error(&p.tracker, r_2, fmt::sprintf("Cannot continue to label \"%s\"", name_6))
                }
            } else if not p.fn_or_arrow_data_visit.is_inside_loop {
                let r_3 = js_lexer::range_of_identifier(p.source, stmt.loc)
                p.log.add_error(&p.tracker, r_3, "Cannot use \"continue\" here:")
            }
        }
        &js_ast::SLabel as s => {
            if p.is_strict_mode() {
                {
                    let (_, mutable ok_2) = try_as<&js_ast::SFunction>(s.stmt.data)
                    if ok_2 {
                        p.mark_strict_mode_feature(LABEL_FUNCTION_STMT, js_lexer::range_of_identifier(p.source, s.stmt.loc), "")
                    }
                }
            }
            p.push_scope_for_visit_pass(js_ast::SCOPE_LABEL, stmt.loc)
            let mutable name_7 = p.load_name_from_ref(s.name.ref)
            if js_lexer::strict_mode_reserved_words[name_7] {
                p.mark_strict_mode_feature(RESERVED_WORD, js_lexer::range_of_identifier(p.source, s.name.loc), name_7)
            }
            let ref_2 = p.new_symbol(js_ast::SYMBOL_LABEL, name_7)
            s.name.ref = ref_2
            {
                let mutable scope = p.current_scope.parent
                while scope != nil {
                    if (scope.label.ref != js_ast::invalid_ref) and (name_7 == p.symbols[scope.label.ref.inner_index].original_name) {
                        p.log.add_error_with_notes(&p.tracker, js_lexer::range_of_identifier(p.source, s.name.loc), fmt::sprintf("Duplicate label %q", name_7), ([logger::MsgData]) { p.tracker.msg_data(js_lexer::range_of_identifier(p.source, scope.label.loc), fmt::sprintf("The original label %q is here:", name_7)) })
                        break
                    }
                    if scope.kind == js_ast::SCOPE_FUNCTION_BODY {
                        break
                    }
                    scope = scope.parent
                }
            }
            p.current_scope.label = js_ast::LocRef { loc: s.name.loc, ref: ref_2 }
            when s.stmt.data is {
                &js_ast::SFor | &js_ast::SForIn | &js_ast::SForOf | &js_ast::SWhile | &js_ast::SDoWhile => {
                    p.current_scope.label_stmt_is_loop = true
                }
            }
            s.stmt = p.visit_single_stmt(s.stmt, STMTS_NORMAL)
            p.pop_scope()
            if p.options.minify_syntax {
                {
                    let (child, mutable ok_3) = try_as<&js_ast::SBreak>(s.stmt.data)
                    if ok_3 and (child.label != nil) and (child.label.ref == s.name.ref) {
                        return stmts
                    }
                }
            }
        }
        &js_ast::SLocal as s => {
            p.current_scope.is_after_const_local_prefix = was_after_after_const_local_prefix
            for i_1 in 0..<s.decls.length() {
                let mutable d = &s.decls[i_1]
                p.visit_binding(d.binding, BindingOpts {})
                if d.value_or_nil.data != nil {
                    let was_anonymous_named_expr_1 = p.is_anonymous_named_expr(d.value_or_nil)
                    let old_should_fold_type_script_constant_expressions = p.should_fold_type_script_constant_expressions
                    p.should_fold_type_script_constant_expressions = p.options.minify_syntax and not p.current_scope.is_after_const_local_prefix
                    d.value_or_nil = p.visit_expr(d.value_or_nil)
                    p.should_fold_type_script_constant_expressions = old_should_fold_type_script_constant_expressions
                    {
                        let (id_1, mutable ok_4) = try_as<&js_ast::BIdentifier>(d.binding.data)
                        if ok_4 {
                            d.value_or_nil = p.maybe_keep_expr_symbol_name(d.value_or_nil, p.symbols[id_1.ref.inner_index].original_name, was_anonymous_named_expr_1)
                        }
                    }
                    if p.options.minify_syntax and (s.kind == js_ast::LOCAL_LET) {
                        {
                            let (_, mutable ok_5) = try_as<&js_ast::BIdentifier>(d.binding.data)
                            if ok_5 {
                                {
                                    let (_, mutable ok_6) = try_as<&js_ast::EUndefined>(d.value_or_nil.data)
                                    if ok_6 {
                                        d.value_or_nil = js_ast::Expr {}
                                    }
                                }
                            }
                        }
                    }
                    if p.options.decode_hydrate_runtime_state_yarn_pn_p {
                        {
                            let (str, mutable ok_7) = try_as<&js_ast::EString>(d.value_or_nil.data)
                            if ok_7 {
                                {
                                    let (id_2, mutable ok_8) = try_as<&js_ast::BIdentifier>(d.binding.data)
                                    if ok_8 {
                                        if p.string_locals_for_yarn_pn_p == nil {
                                            p.string_locals_for_yarn_pn_p = ({js_ast::Ref: StringLocalForYarnPnP})::new()
                                        }
                                        p.string_locals_for_yarn_pn_p[id_2.ref] = StringLocalForYarnPnP { value: str.value, loc: d.value_or_nil.loc }
                                    }
                                }
                            }
                        }
                    }
                }
                if p.options.minify_syntax and not p.current_scope.is_after_const_local_prefix {
                    {
                        let (id_3, mutable ok_9) = try_as<&js_ast::BIdentifier>(d.binding.data)
                        if ok_9 {
                            if (s.kind == js_ast::LOCAL_CONST) and (d.value_or_nil.data != nil) {
                                {
                                    let mutable value = js_ast::expr_to_const_value(d.value_or_nil)
                                    if value.kind != js_ast::CONST_VALUE_NONE {
                                        if p.const_values == nil {
                                            p.const_values = ({js_ast::Ref: js_ast::ConstValue})::new()
                                        }
                                        p.const_values[id_3.ref] = value
                                        continue
                                    }
                                }
                            }
                            if (d.value_or_nil.data != nil) and not is_safe_for_const_local_prefix(d.value_or_nil) {
                                p.current_scope.is_after_const_local_prefix = true
                            }
                        } else {
                            p.current_scope.is_after_const_local_prefix = true
                        }
                    }
                }
            }
            if s.is_export and (p.enclosing_namespace_arg_ref != nil) {
                let wrap_identifier = function(loc: logger::Loc, ref_3: js_ast::Ref) -> js_ast::Expr {
                    p.record_usage(*p.enclosing_namespace_arg_ref)
                    return js_ast::Expr { loc: loc, data: p.dot_or_mangled_prop_visit(js_ast::Expr { loc: loc, data: &js_ast::EIdentifier { ref: *p.enclosing_namespace_arg_ref } }, p.symbols[ref_3.inner_index].original_name, loc) }
                }
                for decl in s.decls {
                    if decl.value_or_nil.data != nil {
                        let mutable target = js_ast::convert_binding_to_expr(decl.binding, wrap_identifier)
                        {
                            let (result_1, mutable ok_10) = p.lower_assign(target, decl.value_or_nil, OBJ_REST_RETURN_VALUE_IS_UNUSED)
                            if ok_10 {
                                target = result_1
                            } else {
                                target = js_ast::assign(target, decl.value_or_nil)
                            }
                        }
                        stmts = stmts.appending(js_ast::Stmt { loc: stmt.loc, data: &js_ast::SExpr { value: target } })
                    }
                }
                return stmts
            }
            s.decls = p.lower_object_rest_in_decls(s.decls)
            s.kind = p.select_local_kind(s.kind)
            if s.kind == js_ast::LOCAL_VAR {
                {
                    let (assign, mutable ok_11) = p.maybe_relocate_vars_to_top_level(s.decls, RELOCATE_VARS_NORMAL)
                    if ok_11 {
                        if assign.data != nil {
                            stmts = stmts.appending(assign)
                        }
                        return stmts
                    }
                }
            }
        }
        &js_ast::SExpr as s => {
            let should_trim_unsightly_primitives = not p.options.minify_syntax and not is_unsightly_primitive(s.value.data)
            p.stmt_expr_value = s.value.data
            s.value = p.visit_expr(s.value)
            if should_trim_unsightly_primitives and is_unsightly_primitive(s.value.data) {
                return stmts
            }
            if p.options.minify_syntax {
                s.value = js_ast::simplify_unused_expr(s.value, p.options.unsupported_js_features, p.is_unbound)
                if s.value.data == nil {
                    return stmts
                }
            }
        }
        &js_ast::SThrow as s => {
            s.value = p.visit_expr(s.value)
        }
        &js_ast::SReturn as s => {
            if p.fn_or_arrow_data_visit.is_outside_fn_or_arrow {
                if p.is_file_considered_esm {
                    let (_, notes) = p.why_es_module()
                    p.log.add_error_with_notes(&p.tracker, js_lexer::range_of_identifier(p.source, stmt.loc), "Top-level return cannot be used inside an ECMAScript module", notes)
                } else {
                    p.has_top_level_return = true
                }
            }
            if s.value_or_nil.data != nil {
                s.value_or_nil = p.visit_expr(s.value_or_nil)
                if p.options.minify_syntax and (not p.fn_or_arrow_data_visit.is_async or not p.fn_or_arrow_data_visit.is_generator) {
                    {
                        let (_, mutable ok_12) = try_as<&js_ast::EUndefined>(s.value_or_nil.data)
                        if ok_12 {
                            s.value_or_nil = js_ast::Expr {}
                        }
                    }
                }
            }
        }
        &js_ast::SBlock as s => {
            p.push_scope_for_visit_pass(js_ast::SCOPE_BLOCK, stmt.loc)
            if p.loop_body == s {
                s.stmts = p.visit_stmts(s.stmts, STMTS_LOOP_BODY)
            } else {
                s.stmts = p.visit_stmts(s.stmts, STMTS_NORMAL)
            }
            p.pop_scope()
            if p.options.minify_syntax {
                if (s.stmts.length() == 1) and not statement_cares_about_scope(s.stmts[0]) {
                    stmt = s.stmts[0]
                } else if s.stmts.length() == 0 {
                    stmt = js_ast::Stmt { loc: stmt.loc, data: js_ast::s_empty_shared }
                }
            }
        }
        &js_ast::SWith as s => {
            p.mark_strict_mode_feature(WITH_STATEMENT, js_lexer::range_of_identifier(p.source, stmt.loc), "")
            s.value = p.visit_expr(s.value)
            p.push_scope_for_visit_pass(js_ast::SCOPE_WITH, s.body_loc)
            s.body = p.visit_single_stmt(s.body, STMTS_NORMAL)
            p.pop_scope()
        }
        &js_ast::SWhile as s => {
            s.test = p.visit_expr(s.test)
            s.body = p.visit_loop_body(s.body)
            if p.options.minify_syntax {
                s.test = js_ast::simplify_boolean_expr(s.test)
                let mutable test_or_nil = s.test
                {
                    let (boolean_1, side_effects, mutable ok_13) = js_ast::to_boolean_with_side_effects(s.test.data)
                    if ok_13 and boolean_1 and (side_effects == js_ast::NO_SIDE_EFFECTS) {
                        test_or_nil = js_ast::Expr {}
                    }
                }
                let for_s = &js_ast::SFor { test_or_nil: test_or_nil, body: s.body }
                mangle_for(for_s)
                stmt = js_ast::Stmt { loc: stmt.loc, data: for_s }
            }
        }
        &js_ast::SDoWhile as s => {
            s.body = p.visit_loop_body(s.body)
            s.test = p.visit_expr(s.test)
            if p.options.minify_syntax {
                s.test = js_ast::simplify_boolean_expr(s.test)
            }
        }
        &js_ast::SIf as s => {
            s.test = p.visit_expr(s.test)
            if p.options.minify_syntax {
                s.test = js_ast::simplify_boolean_expr(s.test)
            }
            let (boolean_2, _, mutable ok_14) = js_ast::to_boolean_with_side_effects(s.test.data)
            if ok_14 and not boolean_2 {
                let old = p.is_control_flow_dead
                p.is_control_flow_dead = true
                s.yes = p.visit_single_stmt(s.yes, STMTS_NORMAL)
                p.is_control_flow_dead = old
            } else {
                s.yes = p.visit_single_stmt(s.yes, STMTS_NORMAL)
            }
            if s.no_or_nil.data != nil {
                if ok_14 and boolean_2 {
                    let old_1 = p.is_control_flow_dead
                    p.is_control_flow_dead = true
                    s.no_or_nil = p.visit_single_stmt(s.no_or_nil, STMTS_NORMAL)
                    p.is_control_flow_dead = old_1
                } else {
                    s.no_or_nil = p.visit_single_stmt(s.no_or_nil, STMTS_NORMAL)
                }
                if p.options.minify_syntax {
                    {
                        let (_, mutable ok_15) = try_as<&js_ast::SEmpty>(s.no_or_nil.data)
                        if ok_15 {
                            s.no_or_nil = js_ast::Stmt {}
                        }
                    }
                }
            }
            if p.options.minify_syntax {
                return p.mangle_if(stmts, stmt.loc, s)
            }
        }
        &js_ast::SFor as s => {
            p.push_scope_for_visit_pass(js_ast::SCOPE_BLOCK, stmt.loc)
            if s.init_or_nil.data != nil {
                p.visit_for_loop_init(s.init_or_nil, false)
            }
            if s.test_or_nil.data != nil {
                s.test_or_nil = p.visit_expr(s.test_or_nil)
                if p.options.minify_syntax {
                    s.test_or_nil = js_ast::simplify_boolean_expr(s.test_or_nil)
                    {
                        let (boolean_3, side_effects_1, mutable ok_16) = js_ast::to_boolean_with_side_effects(s.test_or_nil.data)
                        if ok_16 and boolean_3 and (side_effects_1 == js_ast::NO_SIDE_EFFECTS) {
                            s.test_or_nil = js_ast::Expr {}
                        }
                    }
                }
            }
            if s.update_or_nil.data != nil {
                s.update_or_nil = p.visit_expr(s.update_or_nil)
            }
            s.body = p.visit_loop_body(s.body)
            if s.init_or_nil.data != nil {
                {
                    let (init, mutable ok_17) = try_as<&js_ast::SLocal>(s.init_or_nil.data)
                    if ok_17 and (init.kind == js_ast::LOCAL_VAR) {
                        {
                            let (assign_1, mutable ok_18) = p.maybe_relocate_vars_to_top_level(init.decls, RELOCATE_VARS_NORMAL)
                            if ok_18 {
                                if assign_1.data != nil {
                                    s.init_or_nil = assign_1
                                } else {
                                    s.init_or_nil = js_ast::Stmt {}
                                }
                            }
                        }
                    }
                }
            }
            p.pop_scope()
            if p.options.minify_syntax {
                mangle_for(s)
            }
        }
        &js_ast::SForIn as s => {
            p.push_scope_for_visit_pass(js_ast::SCOPE_BLOCK, stmt.loc)
            p.visit_for_loop_init(s.init, true)
            s.value = p.visit_expr(s.value)
            s.body = p.visit_loop_body(s.body)
            {
                let (local, mutable ok_19) = try_as<&js_ast::SLocal>(s.init.data)
                if ok_19 and (local.kind == js_ast::LOCAL_VAR) and (local.decls.length() == 1) {
                    let mutable decl_1 = &local.decls[0]
                    {
                        let (id_4, mutable ok_20) = try_as<&js_ast::BIdentifier>(decl_1.binding.data)
                        if ok_20 and (decl_1.value_or_nil.data != nil) {
                            p.mark_strict_mode_feature(FOR_IN_VAR_INIT, p.source.range_of_operator_before(decl_1.value_or_nil.loc, "="), "")
                            stmts = stmts.appending(js_ast::Stmt { loc: stmt.loc, data: &js_ast::SExpr { value: js_ast::assign(js_ast::Expr { loc: decl_1.binding.loc, data: &js_ast::EIdentifier { ref: id_4.ref } }, decl_1.value_or_nil) } })
                            decl_1.value_or_nil = js_ast::Expr {}
                        }
                    }
                }
            }
            {
                let (init_1, mutable ok_21) = try_as<&js_ast::SLocal>(s.init.data)
                if ok_21 and (init_1.kind == js_ast::LOCAL_VAR) {
                    {
                        let (replacement, mutable ok_22) = p.maybe_relocate_vars_to_top_level(init_1.decls, RELOCATE_VARS_FOR_IN_OR_FOR_OF)
                        if ok_22 {
                            s.init = replacement
                        }
                    }
                }
            }
            p.pop_scope()
            p.lower_object_rest_in_for_loop_init(s.init, &s.body)
        }
        &js_ast::SForOf as s => {
            if (s.await.len > 0) and p.fn_or_arrow_data_visit.is_outside_fn_or_arrow {
                if p.is_control_flow_dead and (p.options.unsupported_js_features.has(compat::TOP_LEVEL_AWAIT) or not p.options.output_format.keep_esm_import_export_syntax()) {
                    s.await = logger::Range {}
                } else {
                    p.live_top_level_await_keyword = s.await
                    p.mark_syntax_feature(compat::TOP_LEVEL_AWAIT, s.await)
                }
            }
            p.push_scope_for_visit_pass(js_ast::SCOPE_BLOCK, stmt.loc)
            p.visit_for_loop_init(s.init, true)
            s.value = p.visit_expr(s.value)
            s.body = p.visit_loop_body(s.body)
            {
                let (init_2, mutable ok_23) = try_as<&js_ast::SLocal>(s.init.data)
                if ok_23 and (init_2.kind == js_ast::LOCAL_VAR) {
                    {
                        let (replacement_1, mutable ok_24) = p.maybe_relocate_vars_to_top_level(init_2.decls, RELOCATE_VARS_FOR_IN_OR_FOR_OF)
                        if ok_24 {
                            s.init = replacement_1
                        }
                    }
                }
            }
            p.pop_scope()
            p.lower_object_rest_in_for_loop_init(s.init, &s.body)
            if (s.await.len > 0) and p.options.unsupported_js_features.has(compat::FOR_AWAIT) {
                return p.lower_for_await_loop(stmt.loc, s, stmts)
            }
        }
        &js_ast::STry as s => {
            p.push_scope_for_visit_pass(js_ast::SCOPE_BLOCK, stmt.loc)
            if p.fn_or_arrow_data_visit.try_body_count == 0 {
                if s.catch != nil {
                    p.fn_or_arrow_data_visit.try_catch_loc = s.catch.loc
                } else {
                    p.fn_or_arrow_data_visit.try_catch_loc = stmt.loc
                }
            }
            p.fn_or_arrow_data_visit.try_body_count += 1
            s.block.stmts = p.visit_stmts(s.block.stmts, STMTS_NORMAL)
            p.fn_or_arrow_data_visit.try_body_count -= 1
            p.pop_scope()
            if s.catch != nil {
                p.push_scope_for_visit_pass(js_ast::SCOPE_CATCH_BINDING, s.catch.loc)
                if s.catch.binding_or_nil.data != nil {
                    p.visit_binding(s.catch.binding_or_nil, BindingOpts {})
                }
                p.push_scope_for_visit_pass(js_ast::SCOPE_BLOCK, s.catch.block_loc)
                s.catch.block.stmts = p.visit_stmts(s.catch.block.stmts, STMTS_NORMAL)
                p.pop_scope()
                p.lower_object_rest_in_catch_binding(s.catch)
                p.pop_scope()
            }
            if s.finally != nil {
                p.push_scope_for_visit_pass(js_ast::SCOPE_BLOCK, s.finally.loc)
                s.finally.block.stmts = p.visit_stmts(s.finally.block.stmts, STMTS_NORMAL)
                p.pop_scope()
            }
        }
        &js_ast::SSwitch as s => {
            s.test = p.visit_expr(s.test)
            p.push_scope_for_visit_pass(js_ast::SCOPE_BLOCK, s.body_loc)
            let old_is_inside_switch = p.fn_or_arrow_data_visit.is_inside_switch
            p.fn_or_arrow_data_visit.is_inside_switch = true
            for (i_2, c) in s.cases {
                if c.value_or_nil.data != nil {
                    c.value_or_nil = p.visit_expr(c.value_or_nil)
                    p.warn_about_equality_check("case", c.value_or_nil, c.value_or_nil.loc)
                    p.warn_about_typeof_and_string(s.test, c.value_or_nil, ONLY_CHECK_ORIGINAL_ORDER)
                }
                c.body = p.visit_stmts(c.body, STMTS_NORMAL)
                s.cases[i_2] = c
            }
            p.fn_or_arrow_data_visit.is_inside_switch = old_is_inside_switch
            p.pop_scope()
            p.duplicate_case_checker.reset()
            for c_1 in s.cases {
                if c_1.value_or_nil.data != nil {
                    p.duplicate_case_checker.check(p, c_1.value_or_nil)
                }
            }
        }
        &js_ast::SFunction as s => {
            p.visit_fn(&s.fn, s.fn.open_paren_loc, VisitFnOpts {})
            if p.symbols[s.fn.name.ref.inner_index].flags.has(js_ast::REMOVE_OVERWRITTEN_FUNCTION_DECLARATION) and not s.is_export {
                return stmts
            }
            if p.options.minify_syntax and not s.fn.is_generator and not s.fn.is_async and not s.fn.has_rest_arg and (s.fn.name != nil) {
                if s.fn.body.block.stmts.length() == 0 {
                    let mutable has_side_effect_free_arguments = true
                    for arg in s.fn.args {
                        {
                            let (_, mutable ok_25) = try_as<&js_ast::BIdentifier>(arg.binding.data)
                            if not ok_25 {
                                has_side_effect_free_arguments = false
                                break
                            }
                        }
                    }
                    if has_side_effect_free_arguments {
                        p.symbols[s.fn.name.ref.inner_index].flags |= js_ast::IS_EMPTY_FUNCTION
                    }
                } else if (s.fn.args.length() == 1) and (s.fn.body.block.stmts.length() == 1) {
                    {
                        let arg_1 = s.fn.args[0]
                        if arg_1.default_or_nil.data == nil {
                            {
                                let (id_5, mutable ok_26) = try_as<&js_ast::BIdentifier>(arg_1.binding.data)
                                if ok_26 {
                                    {
                                        let (ret, mutable ok_27) = try_as<&js_ast::SReturn>(s.fn.body.block.stmts[0].data)
                                        if ok_27 {
                                            {
                                                let (ret_id, mutable ok_28) = try_as<&js_ast::EIdentifier>(ret.value_or_nil.data)
                                                if ok_28 and (id_5.ref == ret_id.ref) {
                                                    p.symbols[s.fn.name.ref.inner_index].flags |= js_ast::IS_IDENTITY_FUNCTION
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
            if s.is_export and (p.enclosing_namespace_arg_ref != nil) {
                s.is_export = false
                stmts = stmts.appending_all([stmt, js_ast::assign_stmt(js_ast::Expr { loc: stmt.loc, data: p.dot_or_mangled_prop_visit(js_ast::Expr { loc: stmt.loc, data: &js_ast::EIdentifier { ref: *p.enclosing_namespace_arg_ref } }, p.symbols[s.fn.name.ref.inner_index].original_name, s.fn.name.loc) }, js_ast::Expr { loc: s.fn.name.loc, data: &js_ast::EIdentifier { ref: s.fn.name.ref } })])
            } else {
                stmts = stmts.appending(stmt)
            }
            if p.options.keep_names {
                stmts = stmts.appending(p.keep_stmt_symbol_name(s.fn.name.loc, s.fn.name.ref, p.symbols[s.fn.name.ref.inner_index].original_name))
            }
            return stmts
        }
        &js_ast::SClass as s => {
            let result_2 = p.visit_class(stmt.loc, &s.class, js_ast::invalid_ref)
            let was_export_inside_namespace = s.is_export and (p.enclosing_namespace_arg_ref != nil)
            if was_export_inside_namespace {
                s.is_export = false
            }
            let (class_stmts_1, _) = p.lower_class(stmt, js_ast::Expr {}, result_2)
            stmts = stmts.extend(class_stmts_1)
            if was_export_inside_namespace {
                stmts = stmts.appending(js_ast::assign_stmt(js_ast::Expr { loc: stmt.loc, data: p.dot_or_mangled_prop_visit(js_ast::Expr { loc: stmt.loc, data: &js_ast::EIdentifier { ref: *p.enclosing_namespace_arg_ref } }, p.symbols[s.class.name.ref.inner_index].original_name, s.class.name.loc) }, js_ast::Expr { loc: s.class.name.loc, data: &js_ast::EIdentifier { ref: s.class.name.ref } }))
            }
            return stmts
        }
        &js_ast::SEnum as s => {
            p.current_scope.is_after_const_local_prefix = was_after_after_const_local_prefix
            let mutable ts_top_level_enum_values: {string: js_ast::TSEnumValue} = nil
            if (p.current_scope == p.module_scope) and (p.options.mode == config::MODE_BUNDLE) {
                ts_top_level_enum_values = ({string: js_ast::TSEnumValue})::new()
            }
            p.record_declared_symbol(s.name.ref)
            p.push_scope_for_visit_pass(js_ast::SCOPE_ENTRY, stmt.loc)
            p.record_declared_symbol(s.arg)
            for value_1 in s.values {
                if value_1.ref != js_ast::invalid_ref {
                    p.is_exported_inside_namespace[value_1.ref] = s.arg
                }
            }
            let mutable next_numeric_value = (0 as float)
            let mutable has_numeric_value = true
            let mutable value_exprs = ([js_ast::Expr])::with_length(0)
            let mutable all_values_are_pure = true
            let mutable exported_members = p.current_scope.ts_namespace.exported_members
            let old_should_fold_type_script_constant_expressions_1 = p.should_fold_type_script_constant_expressions
            p.should_fold_type_script_constant_expressions = true
            for value_2 in s.values {
                let mutable name_8 = helpers::utf16_to_string(value_2.name)
                let mutable assign_target: js_ast::Expr = js_ast::Expr {}
                let mutable has_string_value = false
                if value_2.value_or_nil.data != nil {
                    value_2.value_or_nil = p.visit_expr(value_2.value_or_nil)
                    has_numeric_value = false
                    let mutable underlying_value = value_2.value_or_nil
                    {
                        let (inlined, mutable ok_29) = try_as<&js_ast::EInlinedEnum>(value_2.value_or_nil.data)
                        if ok_29 {
                            underlying_value = inlined.value
                        }
                    }
                    when underlying_value.data is {
                        &js_ast::ENumber as e => {
                            if ts_top_level_enum_values != nil {
                                ts_top_level_enum_values[name_8] = js_ast::TSEnumValue { number: e.value }
                            }
                            let mutable member = exported_members[name_8]
                            member.data = &js_ast::TSNamespaceMemberEnumNumber { value: e.value }
                            exported_members[name_8] = member
                            p.ref_to_ts_namespace_member_data[value_2.ref] = member.data
                            has_numeric_value = true
                            next_numeric_value = e.value + 1
                        }
                        &js_ast::EString as e => {
                            if ts_top_level_enum_values != nil {
                                ts_top_level_enum_values[name_8] = js_ast::TSEnumValue { string: e.value }
                            }
                            let mutable member_1 = exported_members[name_8]
                            member_1.data = &js_ast::TSNamespaceMemberEnumString { value: e.value }
                            exported_members[name_8] = member_1
                            p.ref_to_ts_namespace_member_data[value_2.ref] = member_1.data
                            has_string_value = true
                        }
                        _ => {
                            if not js_ast::expr_can_be_removed_if_unused(underlying_value, p.is_unbound) {
                                all_values_are_pure = false
                            }
                        }
                    }
                } else if has_numeric_value {
                    if ts_top_level_enum_values != nil {
                        ts_top_level_enum_values[name_8] = js_ast::TSEnumValue { number: next_numeric_value }
                    }
                    let mutable member_2 = exported_members[name_8]
                    member_2.data = &js_ast::TSNamespaceMemberEnumNumber { value: next_numeric_value }
                    exported_members[name_8] = member_2
                    p.ref_to_ts_namespace_member_data[value_2.ref] = member_2.data
                    value_2.value_or_nil = js_ast::Expr { loc: value_2.loc, data: &js_ast::ENumber { value: next_numeric_value } }
                    next_numeric_value += 1
                } else {
                    value_2.value_or_nil = js_ast::Expr { loc: value_2.loc, data: js_ast::e_undefined_shared }
                }
                if p.options.minify_syntax and js_ast::is_identifier(name_8) {
                    assign_target = js_ast::assign(js_ast::Expr { loc: value_2.loc, data: &js_ast::EDot { target: js_ast::Expr { loc: value_2.loc, data: &js_ast::EIdentifier { ref: s.arg } }, name: name_8, name_loc: value_2.loc } }, value_2.value_or_nil)
                } else {
                    assign_target = js_ast::assign(js_ast::Expr { loc: value_2.loc, data: &js_ast::EIndex { target: js_ast::Expr { loc: value_2.loc, data: &js_ast::EIdentifier { ref: s.arg } }, index: js_ast::Expr { loc: value_2.loc, data: &js_ast::EString { value: value_2.name } } } }, value_2.value_or_nil)
                }
                p.record_usage(s.arg)
                if has_string_value {
                    value_exprs = value_exprs.appending(assign_target)
                } else {
                    value_exprs = value_exprs.appending(js_ast::assign(js_ast::Expr { loc: value_2.loc, data: &js_ast::EIndex { target: js_ast::Expr { loc: value_2.loc, data: &js_ast::EIdentifier { ref: s.arg } }, index: assign_target } }, js_ast::Expr { loc: value_2.loc, data: &js_ast::EString { value: value_2.name } }))
                    p.record_usage(s.arg)
                }
            }
            p.pop_scope()
            p.should_fold_type_script_constant_expressions = old_should_fold_type_script_constant_expressions_1
            if ts_top_level_enum_values != nil {
                if p.ts_enums == nil {
                    p.ts_enums = ({js_ast::Ref: {string: js_ast::TSEnumValue}})::new()
                }
                p.ts_enums[s.name.ref] = ts_top_level_enum_values
            }
            stmts = p.generate_closure_for_type_script_enum(stmts, stmt.loc, s.is_export, s.name.loc, s.name.ref, s.arg, value_exprs, all_values_are_pure)
            return stmts
        }
        &js_ast::SNamespace as s => {
            p.record_declared_symbol(s.name.ref)
            for child_stmt in s.stmts {
                {
                    let (local_1, mutable ok_30) = try_as<&js_ast::SLocal>(child_stmt.data)
                    if ok_30 {
                        if local_1.is_export {
                            p.mark_exported_decls_inside_namespace(s.arg, local_1.decls)
                        }
                    }
                }
            }
            let old_enclosing_namespace_arg_ref = p.enclosing_namespace_arg_ref
            p.enclosing_namespace_arg_ref = &s.arg
            p.push_scope_for_visit_pass(js_ast::SCOPE_ENTRY, stmt.loc)
            p.record_declared_symbol(s.arg)
            let stmts_inside_namespace = p.visit_stmts_and_prepend_temp_refs(s.stmts, PrependTempRefsOpts { kind: STMTS_FN_BODY })
            p.pop_scope()
            p.enclosing_namespace_arg_ref = old_enclosing_namespace_arg_ref
            stmts = p.generate_closure_for_type_script_namespace_or_enum(stmts, stmt.loc, s.is_export, s.name.loc, s.name.ref, s.arg, stmts_inside_namespace)
            return stmts
        }
        _ => {
            panic("Internal error")
        }
    }
    stmts = stmts.appending(stmt)
    return stmts
}

function is_unsightly_primitive(data: js_ast::E) -> boolean {
    when data is {
        &js_ast::EBoolean | &js_ast::ENull | &js_ast::EUndefined | &js_ast::ENumber | &js_ast::EBigInt | &js_ast::EString => {
            return true
        }
    }
    return false
}

// If we encounter a variable initializer that could possibly trigger access to
// a constant declared later on, then we need to end the const local prefix.
// We want to avoid situations like this:
//
//	const x = y; // This is supposed to throw due to TDZ
//	const y = 1;
//
// or this:
//
//	const x = 1;
//	const y = foo(); // This is supposed to throw due to TDZ
//	const z = 2;
//	const foo = () => z;
//
// But a situation like this is ok:
//
//	const x = 1;
//	const y = [() => z];
//	const z = 2;
function is_safe_for_const_local_prefix(expr: js_ast::Expr) -> boolean {
    when expr.data is {
        &js_ast::EMissing | &js_ast::EString | &js_ast::ERegExp | &js_ast::EBigInt | &js_ast::EFunction | &js_ast::EArrow => {
            return true
        }
        &js_ast::EArray as e => {
            for item in e.items {
                if not is_safe_for_const_local_prefix(item) {
                    return false
                }
            }
            return true
        }
        &js_ast::EObject as e => {
            return e.properties.length() == 0
        }
    }
    return false
}

type RelocateVarsMode = uint8

const RELOCATE_VARS_NORMAL: RelocateVarsMode = 0
const RELOCATE_VARS_FOR_IN_OR_FOR_OF: RelocateVarsMode = 1

// If we are currently in a hoisted child of the module scope, relocate these
// declarations to the top level and return an equivalent assignment statement.
// Make sure to check that the declaration kind is "var" before calling this.
// And make sure to check that the returned statement is not the zero value.
//
// This is done to make it easier to traverse top-level declarations in the linker
// during bundling. Now it is sufficient to just scan the top-level statements
// instead of having to traverse recursively into the statement tree.
function (mutable p: &Parser).maybe_relocate_vars_to_top_level(decls: [js_ast::Decl], mode: RelocateVarsMode) -> (js_ast::Stmt, boolean) {
    if (p.options.mode != config::MODE_BUNDLE) or (p.current_scope == p.module_scope) {
        return (js_ast::Stmt {}, false)
    }
    let mutable scope = p.current_scope
    while not scope.kind.stops_hoisting() {
        scope = scope.parent
    }
    if scope != p.module_scope {
        return (js_ast::Stmt {}, false)
    }
    let wrap_identifier = function(loc: logger::Loc, ref: js_ast::Ref) -> js_ast::Expr {
        p.relocated_top_level_vars = p.relocated_top_level_vars.appending(js_ast::LocRef { loc: loc, ref: ref })
        p.record_usage(ref)
        return js_ast::Expr { loc: loc, data: &js_ast::EIdentifier { ref: ref } }
    }
    let mutable value: js_ast::Expr = js_ast::Expr {}
    for decl in decls {
        let binding = js_ast::convert_binding_to_expr(decl.binding, wrap_identifier)
        if decl.value_or_nil.data != nil {
            value = js_ast::join_with_comma(value, js_ast::assign(binding, decl.value_or_nil))
        } else if mode == RELOCATE_VARS_FOR_IN_OR_FOR_OF {
            value = js_ast::join_with_comma(value, binding)
        }
    }
    if value.data == nil {
        return (js_ast::Stmt {}, true)
    }
    return (js_ast::Stmt { loc: value.loc, data: &js_ast::SExpr { value: value } }, true)
}

function (mutable p: &Parser).mark_expr_as_parenthesized(value: js_ast::Expr, open_paren_loc: logger::Loc, is_async: boolean) {
    if not is_async {
        {
            let (comments, ok) = p.expr_comments[open_paren_loc]
            if ok {
                p.expr_comments.remove(open_paren_loc)
                p.expr_comments[value.loc] = comments.extend(p.expr_comments[value.loc])
            }
        }
    }
    when value.data is {
        &js_ast::EArray as e => {
            e.is_parenthesized = true
        }
        &js_ast::EObject as e => {
            e.is_parenthesized = true
        }
    }
}

function (p: &Parser).mark_exported_decls_inside_namespace(ns_ref: js_ast::Ref, decls: [js_ast::Decl]) {
    for decl in decls {
        p.mark_exported_binding_inside_namespace(ns_ref, decl.binding)
    }
}

function (mutable p: &Parser).mark_exported_binding_inside_namespace(ns_ref: js_ast::Ref, binding: js_ast::Binding) {
    when binding.data is {
        &js_ast::BMissing => {
        }
        &js_ast::BIdentifier as b => {
            p.is_exported_inside_namespace[b.ref] = ns_ref
        }
        &js_ast::BArray as b => {
            for item in b.items {
                p.mark_exported_binding_inside_namespace(ns_ref, item.binding)
            }
        }
        &js_ast::BObject as b => {
            for property in b.properties {
                p.mark_exported_binding_inside_namespace(ns_ref, property.value)
            }
        }
        _ => {
            panic("Internal error")
        }
    }
}

function (p: &Parser).maybe_transpose_if_expr_chain(expr: js_ast::Expr, visit: (js_ast::Expr) -> js_ast::Expr) -> js_ast::Expr {
    {
        let (mutable e, ok) = try_as<&js_ast::EIf>(expr.data)
        if ok {
            e.yes = p.maybe_transpose_if_expr_chain(e.yes, visit)
            e.no = p.maybe_transpose_if_expr_chain(e.no, visit)
            return expr
        }
    }
    return visit(expr)
}

type CaptureValueMode = uint8

const VALUE_DEFINITELY_NOT_MUTATED: CaptureValueMode = 0
const VALUE_COULD_BE_MUTATED: CaptureValueMode = 1

// This is a helper function to use when you need to capture a value that may
// have side effects so you can use it multiple times. It guarantees that the
// side effects take place exactly once.
//
// Example usage:
//
//	// "value" => "value + value"
//	// "value()" => "(_a = value(), _a + _a)"
//	valueFunc, wrapFunc := p.captureValueWithPossibleSideEffects(loc, 2, value)
//	return wrapFunc(js_ast.Expr{Loc: loc, Data: &js_ast.EBinary{
//	  Op: js_ast.BinOpAdd,
//	  Left: valueFunc(),
//	  Right: valueFunc(),
//	}})
//
// This returns a function for generating references instead of a raw reference
// because AST nodes are supposed to be unique in memory, not aliases of other
// AST nodes. That way you can mutate one during lowering without having to
// worry about messing up other nodes.
function (p: &Parser).capture_value_with_possible_side_effects(loc: logger::Loc, count: integer, value: js_ast::Expr, mode: CaptureValueMode) -> (() -> js_ast::Expr, (js_ast::Expr) -> js_ast::Expr) {
    let wrap_func = function(expr: js_ast::Expr) -> js_ast::Expr {
        if expr.data == nil {
            return value
        }
        return expr
    }
    let mutable value_func: () -> js_ast::Expr = nil
    when value.data is {
        &js_ast::ENull => {
            value_func = function() -> js_ast::Expr {
                return js_ast::Expr { loc: loc, data: js_ast::e_null_shared }
            }
        }
        &js_ast::EUndefined => {
            value_func = function() -> js_ast::Expr {
                return js_ast::Expr { loc: loc, data: js_ast::e_undefined_shared }
            }
        }
        &js_ast::EThis => {
            value_func = function() -> js_ast::Expr {
                return js_ast::Expr { loc: loc, data: js_ast::e_this_shared }
            }
        }
        &js_ast::EBoolean as e => {
            value_func = function() -> js_ast::Expr {
                return js_ast::Expr { loc: loc, data: &js_ast::EBoolean { value: e.value } }
            }
        }
        &js_ast::ENumber as e => {
            value_func = function() -> js_ast::Expr {
                return js_ast::Expr { loc: loc, data: &js_ast::ENumber { value: e.value } }
            }
        }
        &js_ast::EBigInt as e => {
            value_func = function() -> js_ast::Expr {
                return js_ast::Expr { loc: loc, data: &js_ast::EBigInt { value: e.value } }
            }
        }
        &js_ast::EString as e => {
            value_func = function() -> js_ast::Expr {
                return js_ast::Expr { loc: loc, data: &js_ast::EString { value: e.value } }
            }
        }
        &js_ast::EPrivateIdentifier as e => {
            value_func = function() -> js_ast::Expr {
                return js_ast::Expr { loc: loc, data: &js_ast::EPrivateIdentifier { ref: e.ref } }
            }
        }
        &js_ast::EIdentifier as e => {
            if mode == VALUE_DEFINITELY_NOT_MUTATED {
                value_func = function() -> js_ast::Expr {
                    p.record_usage(e.ref)
                    return js_ast::Expr { loc: loc, data: &js_ast::EIdentifier { ref: e.ref } }
                }
            }
        }
    }
    if value_func != nil {
        return (value_func, wrap_func)
    }
    if count < 2 {
        return (function() -> js_ast::Expr {
            return value
        }, wrap_func)
    }
    let mutable temp_ref = js_ast::invalid_ref
    if p.current_scope.kind == js_ast::SCOPE_FUNCTION_ARGS {
        return (function() -> js_ast::Expr {
            if temp_ref == js_ast::invalid_ref {
                temp_ref = p.generate_temp_ref(TEMP_REF_NO_DECLARE, "")
                p.record_usage(temp_ref)
                return js_ast::assign(js_ast::Expr { loc: loc, data: &js_ast::EIdentifier { ref: temp_ref } }, value)
            }
            p.record_usage(temp_ref)
            return js_ast::Expr { loc: loc, data: &js_ast::EIdentifier { ref: temp_ref } }
        }, function(expr_1: js_ast::Expr) -> js_ast::Expr {
            if expr_1.data == nil {
                return value
            }
            return js_ast::Expr { loc: loc, data: &js_ast::ECall { target: js_ast::Expr { loc: loc, data: &js_ast::EArrow { args: ([js_ast::Arg]) { js_ast::Arg { binding: js_ast::Binding { loc: loc, data: &js_ast::BIdentifier { ref: temp_ref } } } }, prefer_expr: true, body: js_ast::FnBody { loc: loc, block: js_ast::SBlock { stmts: ([js_ast::Stmt]) { js_ast::Stmt { loc: loc, data: &js_ast::SReturn { value_or_nil: expr_1 } } } } } } } } }
        })
    }
    return (function() -> js_ast::Expr {
        if temp_ref == js_ast::invalid_ref {
            temp_ref = p.generate_temp_ref(TEMP_REF_NEEDS_DECLARE, "")
            p.record_usage(temp_ref)
            return js_ast::assign(js_ast::Expr { loc: loc, data: &js_ast::EIdentifier { ref: temp_ref } }, value)
        }
        p.record_usage(temp_ref)
        return js_ast::Expr { loc: loc, data: &js_ast::EIdentifier { ref: temp_ref } }
    }, wrap_func)
}

function (mutable p: &Parser).visit_decorators(mutable decorators: [js_ast::Expr], decorator_scope: &js_ast::Scope) -> [js_ast::Expr] {
    if decorators != nil {
        let old_scope = p.current_scope
        p.current_scope = decorator_scope
        for (i, decorator) in decorators {
            decorators[i] = p.visit_expr(decorator)
        }
        p.current_scope = old_scope
    }
    return decorators
}

struct VisitClassResult {
    shadow_ref: js_ast::Ref,
    super_ctor_ref: js_ast::Ref,
}

function (mutable p: &Parser).visit_class(name_scope_loc: logger::Loc, mutable class: &js_ast::Class, default_name_ref: js_ast::Ref) -> VisitClassResult {
    let mutable result: VisitClassResult = VisitClassResult {}
    function() {
        let decorator_scope = p.current_scope
        class.decorators = p.visit_decorators(class.decorators, decorator_scope)
        if class.name != nil {
            p.record_declared_symbol(class.name.ref)
        }
        let mutable class_lowering_info = p.compute_class_lowering_info(class)
        let mutable recompute_class_lowering_info = false
        if class_lowering_info.lower_all_static_fields {
            for prop in class.properties {
                {
                    let (private_, ok) = try_as<&js_ast::EPrivateIdentifier>(prop.key.data)
                    if ok {
                        p.symbols[private_.ref.inner_index].flags |= js_ast::PRIVATE_SYMBOL_MUST_BE_LOWERED
                        recompute_class_lowering_info = true
                    }
                }
            }
        }
        if p.class_private_brand_checks_to_lower != nil {
            for prop_1 in class.properties {
                {
                    let (private__1, ok_1) = try_as<&js_ast::EPrivateIdentifier>(prop_1.key.data)
                    if ok_1 {
                        {
                            let mutable symbol = &p.symbols[private__1.ref.inner_index]
                            if p.class_private_brand_checks_to_lower[symbol.original_name] {
                                symbol.flags |= js_ast::PRIVATE_SYMBOL_MUST_BE_LOWERED
                                recompute_class_lowering_info = true
                            }
                        }
                    }
                }
            }
        }
        if recompute_class_lowering_info {
            class_lowering_info = p.compute_class_lowering_info(class)
        }
        p.push_scope_for_visit_pass(js_ast::SCOPE_CLASS_NAME, name_scope_loc)
        let old_enclosing_class_keyword = p.enclosing_class_keyword
        p.enclosing_class_keyword = class.class_keyword
        p.current_scope.recursive_set_strict_mode(js_ast::IMPLICIT_STRICT_MODE_CLASS)
        if class.name != nil {
            p.validate_declared_symbol_name(class.name.loc, p.symbols[class.name.ref.inner_index].original_name)
        }
        result.super_ctor_ref = js_ast::invalid_ref
        if class_lowering_info.shim_super_ctor_calls {
            result.super_ctor_ref = p.new_symbol(js_ast::SYMBOL_OTHER, "__super")
            p.current_scope.generated = p.current_scope.generated.appending(result.super_ctor_ref)
            p.record_declared_symbol(result.super_ctor_ref)
        }
        let old_super_ctor_ref = p.super_ctor_ref
        p.super_ctor_ref = result.super_ctor_ref
        if class.name != nil {
            let mutable name = p.symbols[class.name.ref.inner_index].original_name
            result.shadow_ref = p.new_symbol(js_ast::SYMBOL_CONST, "_" + name)
            p.current_scope.members[name] = js_ast::ScopeMember { loc: class.name.loc, ref: result.shadow_ref }
        } else {
            let mutable name_1 = "_this"
            if default_name_ref != js_ast::invalid_ref {
                name_1 = "_" + p.source.identifier_name + "_default"
            }
            result.shadow_ref = p.new_symbol(js_ast::SYMBOL_CONST, name_1)
        }
        p.record_declared_symbol(result.shadow_ref)
        if class.extends_or_nil.data != nil {
            class.extends_or_nil = p.visit_expr(class.extends_or_nil)
        }
        p.push_scope_for_visit_pass(js_ast::SCOPE_CLASS_BODY, class.body_loc)
        defer p.pop_scope()
        let mutable end = 0
        for i in 0..<class.properties.length() {
            let mutable property = &class.properties[i]
            if property.kind == js_ast::PROPERTY_CLASS_STATIC_BLOCK {
                let old_fn_or_arrow_data = p.fn_or_arrow_data_visit
                let old_fn_only_data_visit = p.fn_only_data_visit
                p.fn_or_arrow_data_visit = FnOrArrowDataVisit {}
                p.fn_only_data_visit = FnOnlyDataVisit { is_this_nested: true, is_new_target_allowed: true, is_in_static_class_context: true, class_name_ref: &result.shadow_ref }
                if class_lowering_info.lower_all_static_fields {
                    p.fn_only_data_visit.should_replace_this_with_class_name_ref = true
                    p.fn_or_arrow_data_visit.should_lower_super_property_access = true
                }
                p.push_scope_for_visit_pass(js_ast::SCOPE_CLASS_STATIC_INIT, property.class_static_block.loc)
                p.current_scope.forbid_arguments = true
                property.class_static_block.block.stmts = p.visit_stmts(property.class_static_block.block.stmts, STMTS_FN_BODY)
                p.pop_scope()
                p.fn_or_arrow_data_visit = old_fn_or_arrow_data
                p.fn_only_data_visit = old_fn_only_data_visit
                if p.options.minify_syntax and (property.class_static_block.block.stmts.length() == 0) {
                    continue
                }
                class.properties[end] = *property
                end += 1
                continue
            }
            property.decorators = p.visit_decorators(property.decorators, decorator_scope)
            when property.key.data is {
                &js_ast::EPrivateIdentifier as k => {
                    p.record_declared_symbol(k.ref)
                }
                &js_ast::EMangledProp as k => {
                    k.ref = p.symbol_for_mangled_prop(p.load_name_from_ref(k.ref))
                }
                _ => {
                    let (key, _) = p.visit_expr_in_out(property.key, ExprIn { should_mangle_strings_as_props: true })
                    property.key = key
                    if p.options.minify_syntax {
                        {
                            let (str, ok_2) = try_as<&js_ast::EString>(key.data)
                            if ok_2 {
                                {
                                    let (number_value, ok_3) = js_ast::string_to_equivalent_number_value(str.value)
                                    if ok_3 and (number_value >= 0) {
                                        property.key.data = &js_ast::ENumber { value: number_value }
                                        property.flags &= ~js_ast::PROPERTY_IS_COMPUTED
                                    } else if property.flags.has(js_ast::PROPERTY_IS_COMPUTED) {
                                        let mutable is_invalid_constructor = false
                                        if helpers::utf16_equals_string(str.value, "constructor") {
                                            if not property.flags.has(js_ast::PROPERTY_IS_METHOD) {
                                                is_invalid_constructor = true
                                            } else if not property.flags.has(js_ast::PROPERTY_IS_STATIC) {
                                                is_invalid_constructor = true
                                            }
                                        }
                                        let is_invalid_prototype = property.flags.has(js_ast::PROPERTY_IS_STATIC) and helpers::utf16_equals_string(str.value, "prototype")
                                        if not is_invalid_constructor and not is_invalid_prototype {
                                            property.flags &= ~js_ast::PROPERTY_IS_COMPUTED
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
            p.current_scope.forbid_arguments = true
            let old_fn_only_data_visit_1 = p.fn_only_data_visit
            let old_should_lower_super_property_access = p.fn_or_arrow_data_visit.should_lower_super_property_access
            p.fn_or_arrow_data_visit.should_lower_super_property_access = false
            p.fn_only_data_visit.should_replace_this_with_class_name_ref = false
            p.fn_only_data_visit.is_this_nested = true
            p.fn_only_data_visit.is_new_target_allowed = true
            p.fn_only_data_visit.is_in_static_class_context = property.flags.has(js_ast::PROPERTY_IS_STATIC)
            p.fn_only_data_visit.class_name_ref = &result.shadow_ref
            let mutable name_to_keep = ""
            {
                let (private__2, is_private) = try_as<&js_ast::EPrivateIdentifier>(property.key.data)
                if is_private and p.private_symbol_needs_to_be_lowered(private__2) {
                    name_to_keep = p.symbols[private__2.ref.inner_index].original_name
                    if property.flags.has(js_ast::PROPERTY_IS_METHOD) {
                        p.fn_or_arrow_data_visit.should_lower_super_property_access = true
                    }
                } else if not property.flags.has(js_ast::PROPERTY_IS_METHOD) and not property.flags.has(js_ast::PROPERTY_IS_COMPUTED) and ((not property.flags.has(js_ast::PROPERTY_IS_STATIC) and p.options.unsupported_js_features.has(compat::CLASS_FIELD)) or (property.flags.has(js_ast::PROPERTY_IS_STATIC) and p.options.unsupported_js_features.has(compat::CLASS_STATIC_FIELD))) {
                    {
                        let (str_1, ok_4) = try_as<&js_ast::EString>(property.key.data)
                        if ok_4 {
                            name_to_keep = helpers::utf16_to_string(str_1.value)
                        }
                    }
                }
            }
            if property.value_or_nil.data != nil {
                p.prop_method_value = property.value_or_nil.data
                p.prop_method_decorator_scope = decorator_scope
                if name_to_keep != "" {
                    let was_anonymous_named_expr = p.is_anonymous_named_expr(property.value_or_nil)
                    property.value_or_nil = p.maybe_keep_expr_symbol_name(p.visit_expr(property.value_or_nil), name_to_keep, was_anonymous_named_expr)
                } else {
                    property.value_or_nil = p.visit_expr(property.value_or_nil)
                }
            }
            if property.initializer_or_nil.data != nil {
                if property.flags.has(js_ast::PROPERTY_IS_STATIC) and class_lowering_info.lower_all_static_fields {
                    p.fn_only_data_visit.should_replace_this_with_class_name_ref = true
                    p.fn_or_arrow_data_visit.should_lower_super_property_access = true
                }
                if name_to_keep != "" {
                    let was_anonymous_named_expr_1 = p.is_anonymous_named_expr(property.initializer_or_nil)
                    property.initializer_or_nil = p.maybe_keep_expr_symbol_name(p.visit_expr(property.initializer_or_nil), name_to_keep, was_anonymous_named_expr_1)
                } else {
                    property.initializer_or_nil = p.visit_expr(property.initializer_or_nil)
                }
            }
            p.fn_only_data_visit = old_fn_only_data_visit_1
            p.fn_or_arrow_data_visit.should_lower_super_property_access = old_should_lower_super_property_access
            p.current_scope.forbid_arguments = false
            class.properties[end] = *property
            end += 1
        }
        class.properties = class.properties[..<end]
        p.enclosing_class_keyword = old_enclosing_class_keyword
        p.super_ctor_ref = old_super_ctor_ref
        p.pop_scope()
        if p.symbols[result.shadow_ref.inner_index].use_count_estimate == 0 {
            result.shadow_ref = js_ast::invalid_ref
        } else if class.name == nil {
            let mutable class_name_ref = default_name_ref
            if class_name_ref == js_ast::invalid_ref {
                class_name_ref = p.new_symbol(js_ast::SYMBOL_OTHER, "_this")
                p.current_scope.generated = p.current_scope.generated.appending(class_name_ref)
                p.record_declared_symbol(class_name_ref)
            }
            class.name = &js_ast::LocRef { loc: name_scope_loc, ref: class_name_ref }
        }
        return
    }()
    return result
}

function is_simple_parameter_list(args: [js_ast::Arg], has_rest_arg: boolean) -> boolean {
    if has_rest_arg {
        return false
    }
    for arg in args {
        {
            let (_, ok) = try_as<&js_ast::BIdentifier>(arg.binding.data)
            if not ok or (arg.default_or_nil.data != nil) {
                return false
            }
        }
    }
    return true
}

function fn_body_contains_use_strict(body: [js_ast::Stmt]) -> (logger::Loc, boolean) {
    for stmt in body {
        when stmt.data is {
            &js_ast::SComment => {
                continue
            }
            &js_ast::SDirective as s => {
                if helpers::utf16_equals_string(s.value, "use strict") {
                    return (stmt.loc, true)
                }
            }
            _ => {
                return (logger::Loc {}, false)
            }
        }
    }
    return (logger::Loc {}, false)
}

struct VisitArgsOpts {
    body: [js_ast::Stmt],
    decorator_scope: &js_ast::Scope,
    has_rest_arg: boolean,
    is_unique_formal_parameters: boolean,
}

function (p: &Parser).visit_args(args: [js_ast::Arg], opts: VisitArgsOpts) {
    let mutable duplicate_arg_check: {string: logger::Range} = nil
    let (use_strict_loc, has_use_strict) = fn_body_contains_use_strict(opts.body)
    let has_simple_args = is_simple_parameter_list(args, opts.has_rest_arg)
    if has_use_strict and not has_simple_args {
        p.log.add_error(&p.tracker, p.source.range_of_string(use_strict_loc), "Cannot use a \"use strict\" directive in a function with a non-simple parameter list")
    }
    if opts.is_unique_formal_parameters or has_use_strict or not has_simple_args or p.is_strict_mode() {
        duplicate_arg_check = ({string: logger::Range})::new()
    }
    for i in 0..<args.length() {
        let mutable arg = &args[i]
        arg.decorators = p.visit_decorators(arg.decorators, opts.decorator_scope)
        p.visit_binding(arg.binding, BindingOpts { duplicate_arg_check: duplicate_arg_check })
        if arg.default_or_nil.data != nil {
            arg.default_or_nil = p.visit_expr(arg.default_or_nil)
        }
    }
}

function (p: &Parser).is_dot_or_index_define_match(expr: js_ast::Expr, parts: [string]) -> boolean {
    when expr.data is {
        &js_ast::EDot as e => {
            if parts.length() > 1 {
                let last = parts.length() - 1
                return (parts[last] == e.name) and p.is_dot_or_index_define_match(e.target, parts[..<last])
            }
        }
        &js_ast::EIndex as e => {
            if parts.length() > 1 {
                {
                    let (str, ok) = try_as<&js_ast::EString>(e.index.data)
                    if ok {
                        let last_1 = parts.length() - 1
                        return (parts[last_1] == helpers::utf16_to_string(str.value)) and p.is_dot_or_index_define_match(e.target, parts[..<last_1])
                    }
                }
            }
        }
        &js_ast::EThis => {
            if not p.fn_only_data_visit.is_this_nested {
                return (parts.length() == 1) and (parts[0] == "this")
            }
        }
        &js_ast::EImportMeta => {
            return (parts.length() == 2) and (parts[0] == "import") and (parts[1] == "meta")
        }
        &js_ast::EIdentifier as e => {
            if parts.length() == 1 {
                let name = p.load_name_from_ref(e.ref)
                if name != parts[0] {
                    return false
                }
                let result = p.find_symbol(expr.loc, name)
                p.ignore_usage(result.ref)
                if result.is_inside_with_scope {
                    return false
                }
                return p.symbols[result.ref.inner_index].kind.is_unbound_or_injected()
            }
        }
    }
    return false
}

function (p: &Parser).instantiate_define_expr(loc: logger::Loc, expr: config::DefineExpr, mutable opts: IdentifierOpts) -> js_ast::Expr {
    if expr.constant != nil {
        return js_ast::Expr { loc: loc, data: expr.constant }
    }
    if expr.injected_define_index.is_valid() {
        let ref = p.injected_define_symbols[expr.injected_define_index.get_index()]
        p.record_usage(ref)
        return js_ast::Expr { loc: loc, data: &js_ast::EIdentifier { ref: ref } }
    }
    let mutable parts = expr.parts
    if parts.length() == 0 {
        return js_ast::Expr {}
    }
    if opts.match_against_defines {
        opts.match_against_defines = false
        {
            let (defines, ok) = p.options.defines.dot_defines[parts[parts.length() - 1]]
            if ok {
                for define in defines {
                    if (define.data.define_expr != nil) and helpers::string_slices_are_equal(define.parts, parts) {
                        return p.instantiate_define_expr(loc, *define.data.define_expr, opts)
                    }
                }
            }
        }
    }
    {
        let (names, ok_1) = p.injected_dot_names[parts[parts.length() - 1]]
        if ok_1 {
            for name in names {
                if helpers::string_slices_are_equal(name.parts, parts) {
                    return p.instantiate_inject_dot_name(loc, name, opts.assign_target)
                }
            }
        }
    }
    let mutable value: js_ast::Expr = js_ast::Expr {}
    let first_part = parts[0]
    parts = parts[1..]
    when first_part is {
        "NaN" => {
            value = js_ast::Expr { loc: loc, data: &js_ast::ENumber { value: math::nan() } }
        }
        "Infinity" => {
            value = js_ast::Expr { loc: loc, data: &js_ast::ENumber { value: math::inf(1) } }
        }
        "null" => {
            value = js_ast::Expr { loc: loc, data: js_ast::e_null_shared }
        }
        "undefined" => {
            value = js_ast::Expr { loc: loc, data: js_ast::e_undefined_shared }
        }
        "this" => {
            {
                let (this_value, ok_2) = p.value_for_this(loc, false, js_ast::ASSIGN_TARGET_NONE, false, false)
                if ok_2 {
                    value = this_value
                } else {
                    value = js_ast::Expr { loc: loc, data: js_ast::e_this_shared }
                }
            }
        }
        _ => {
            if (first_part == "import") and (parts.length() > 0) and (parts[0] == "meta") {
                {
                    let (import_meta, ok_3) = p.value_for_import_meta(loc)
                    if ok_3 {
                        value = import_meta
                    } else {
                        value = js_ast::Expr { loc: loc, data: &js_ast::EImportMeta {} }
                    }
                }
                parts = parts[1..]
                break
            }
            let result = p.find_symbol(loc, first_part)
            value = p.handle_identifier(loc, &js_ast::EIdentifier { ref: result.ref, must_keep_due_to_with_stmt: result.is_inside_with_scope, can_be_removed_if_unused: true }, opts)
        }
    }
    for part in parts {
        {
            let (expr_1, ok_4) = p.maybe_rewrite_property_access(loc, js_ast::ASSIGN_TARGET_NONE, false, value, part, loc, false, false, false)
            if ok_4 {
                value = expr_1
            } else if p.is_mangled_prop(part) {
                value = js_ast::Expr { loc: loc, data: &js_ast::EIndex { target: value, index: js_ast::Expr { loc: loc, data: &js_ast::EMangledProp { ref: p.symbol_for_mangled_prop(part) } } } }
            } else {
                value = js_ast::Expr { loc: loc, data: &js_ast::EDot { target: value, name: part, name_loc: loc, can_be_removed_if_unused: true } }
            }
        }
    }
    return value
}

function (p: &Parser).instantiate_inject_dot_name(loc: logger::Loc, name: InjectedDotName, assign_target: js_ast::AssignTarget) -> js_ast::Expr {
    let ref = p.injected_define_symbols[name.injected_define_index]
    p.record_usage(ref)
    if assign_target != js_ast::ASSIGN_TARGET_NONE {
        {
            let (where, ok) = p.injected_symbol_sources[ref]
            if ok {
                let r = js_lexer::range_of_identifier(p.source, loc)
                let tracker = logger::make_line_column_tracker(&where.source)
                let joined = strings::join(name.parts, ".")
                p.log.add_error_with_notes(&p.tracker, r, fmt::sprintf("Cannot assign to %q because it's an import from an injected file", joined), ([logger::MsgData]) { tracker.msg_data(js_lexer::range_of_identifier(where.source, where.loc), fmt::sprintf("The symbol %q was exported from %q here:", joined, where.source.pretty_path)) })
            }
        }
    }
    return js_ast::Expr { loc: loc, data: &js_ast::EIdentifier { ref: ref } }
}

function (mutable p: &Parser).check_for_unrepresentable_identifier(loc: logger::Loc, name: string) {
    if p.options.ascii_only and p.options.unsupported_js_features.has(compat::UNICODE_ESCAPES) and helpers::contains_non_bmp_code_point(name) {
        if p.unrepresentable_identifiers == nil {
            p.unrepresentable_identifiers = ({string: boolean})::new()
        }
        if not p.unrepresentable_identifiers[name] {
            p.unrepresentable_identifiers[name] = true
            let (where, notes) = p.pretty_print_target_environment(compat::UNICODE_ESCAPES)
            let r = js_lexer::range_of_identifier(p.source, loc)
            p.log.add_error_with_notes(&p.tracker, r, fmt::sprintf("%q cannot be escaped in %s but you " + "can set the charset to \"utf8\" to allow unescaped Unicode characters", name, where), notes)
        }
    }
}

type TypeofStringOrder = uint8

const ONLY_CHECK_ORIGINAL_ORDER: TypeofStringOrder = 0
const CHECK_BOTH_ORDERS: TypeofStringOrder = 1

function (p: &Parser).warn_about_typeof_and_string(mutable a: js_ast::Expr, mutable b: js_ast::Expr, order: TypeofStringOrder) {
    if order == CHECK_BOTH_ORDERS {
        {
            let (_, ok) = try_as<&js_ast::EString>(a.data)
            if ok {
                (a, b) = (b, a)
            }
        }
    }
    {
        let (typeof, ok_1) = try_as<&js_ast::EUnary>(a.data)
        if ok_1 and (typeof.op == js_ast::UN_OP_TYPEOF) {
            {
                let (str, ok_2) = try_as<&js_ast::EString>(b.data)
                if ok_2 {
                    let value = helpers::utf16_to_string(str.value)
                    when value is {
                        "undefined" | "object" | "boolean" | "number" | "bigint" | "string" | "symbol" | "function" | "unknown" => {
                        }
                        _ => {
                            let r = p.source.range_of_string(b.loc)
                            let text = fmt::sprintf("The \"typeof\" operator will never evaluate to %q", value)
                            let mutable kind = logger::WARNING
                            if p.suppress_warnings_about_weird_code {
                                kind = logger::DEBUG
                            }
                            let mutable notes: [logger::MsgData] = nil
                            if value == "null" {
                                notes = notes.appending(logger::MsgData { text: "The expression \"typeof x\" actually evaluates to \"object\" in JavaScript, not \"null\". " + "You need to use \"x === null\" to test for null." })
                            }
                            p.log.add_id_with_notes(logger::MSG_ID_JS_IMPOSSIBLE_TYPEOF, kind, &p.tracker, r, text, notes)
                        }
                    }
                }
            }
        }
    }
}

function (p: &Parser).warn_about_equality_check(op: string, value: js_ast::Expr, after_op_loc: logger::Loc) -> boolean {
    when value.data is {
        &js_ast::ENumber as e => {
            if (e.value == 0) and math::signbit(e.value) {
                let mutable r = logger::Range { loc: value.loc, len: 0 }
                if ((r.loc.start as integer) < p.source.contents.length()) and (p.source.contents[r.loc.start] == '-') {
                    let zero_range = p.source.range_of_number(logger::Loc { start: r.loc.start + 1 })
                    r.len = zero_range.len + 1
                }
                let mutable text = fmt::sprintf("Comparison with -0 using the %q operator will also match 0", op)
                if op == "case" {
                    text = "Comparison with -0 using a case clause will also match 0"
                }
                let mutable kind = logger::WARNING
                if p.suppress_warnings_about_weird_code {
                    kind = logger::DEBUG
                }
                p.log.add_id_with_notes(logger::MSG_ID_JS_EQUALS_NEGATIVE_ZERO, kind, &p.tracker, r, text, ([logger::MsgData]) { logger::MsgData { text: "Floating-point equality is defined such that 0 and -0 are equal, so \"x === -0\" returns true for both 0 and -0. " + "You need to use \"Object.is(x, -0)\" instead to test for -0." } })
                return true
            }
            if math::is_nan(e.value) {
                let mutable text_1 = fmt::sprintf("Comparison with NaN using the %q operator here is always %v", op, op[0] == '!')
                if op == "case" {
                    text_1 = "This case clause will never be evaluated because equality with NaN is always false"
                }
                let mutable r_1 = p.source.range_of_operator_before(after_op_loc, op)
                let mutable kind_1 = logger::WARNING
                if p.suppress_warnings_about_weird_code {
                    kind_1 = logger::DEBUG
                }
                p.log.add_id_with_notes(logger::MSG_ID_JS_EQUALS_NAN, kind_1, &p.tracker, r_1, text_1, ([logger::MsgData]) { logger::MsgData { text: "Floating-point equality is defined such that NaN is never equal to anything, so \"x === NaN\" always returns false. " + "You need to use \"Number.isNaN(x)\" instead to test for NaN." } })
                return true
            }
        }
        &js_ast::EArray | &js_ast::EArrow | &js_ast::EClass | &js_ast::EFunction | &js_ast::EObject | &js_ast::ERegExp => {
            if op.length() > 2 {
                let mutable text_2 = fmt::sprintf("Comparison using the %q operator here is always %v", op, op[0] == '!')
                if op == "case" {
                    text_2 = "This case clause will never be evaluated because the comparison is always false"
                }
                let mutable r_2 = p.source.range_of_operator_before(after_op_loc, op)
                let mutable kind_2 = logger::WARNING
                if p.suppress_warnings_about_weird_code {
                    kind_2 = logger::DEBUG
                }
                p.log.add_id_with_notes(logger::MSG_ID_JS_EQUALS_NEW_OBJECT, kind_2, &p.tracker, r_2, text_2, ([logger::MsgData]) { logger::MsgData { text: "Equality with a new object is always false in JavaScript because the equality operator tests object identity. " + "You need to write code to compare the contents of the object instead. " + "For example, use \"Array.isArray(x) && x.length === 0\" instead of \"x === []\" to test for an empty array." } })
                return true
            }
        }
    }
    return false
}

// EDot nodes represent a property access. This function may return an
// expression to replace the property access with. It assumes that the
// target of the EDot expression has already been visited.
function (mutable p: &Parser).maybe_rewrite_property_access(loc: logger::Loc, assign_target: js_ast::AssignTarget, is_delete_target: boolean, target: js_ast::Expr, name: string, name_loc: logger::Loc, is_call_target: boolean, is_template_tag: boolean, prefer_quoted_key: boolean) -> (js_ast::Expr, boolean) {
    {
        let (id, ok) = try_as<&js_ast::EIdentifier>(target.data)
        if ok {
            if p.options.mode == config::MODE_BUNDLE {
                {
                    let (mutable import_items, ok_1) = p.import_items_for_namespace[id.ref]
                    if ok_1 {
                        let (mutable item, ok_2) = import_items.entries[name]
                        if not ok_2 {
                            {
                                let record = &p.import_records[import_items.import_record_index]
                                if ((record.flags & ast::ASSERT_TYPE_JSON) != 0) and (name != "default") {
                                    let mutable kind = logger::WARNING
                                    if p.suppress_warnings_about_weird_code {
                                        kind = logger::DEBUG
                                    }
                                    p.log.add_id_with_notes(logger::MSG_ID_JS_ASSERT_TYPE_JSON, kind, &p.tracker, js_lexer::range_of_identifier(p.source, name_loc), fmt::sprintf("Non-default import %q is undefined with a standard JSON module", name), p.notes_for_assert_type_json(record, name))
                                    p.ignore_usage(id.ref)
                                    return (js_ast::Expr { loc: loc, data: js_ast::e_undefined_shared }, true)
                                }
                            }
                            item = js_ast::LocRef { loc: name_loc, ref: p.new_symbol(js_ast::SYMBOL_IMPORT, name) }
                            p.module_scope.generated = p.module_scope.generated.appending(item.ref)
                            import_items.entries[name] = item
                            p.is_import_item[item.ref] = true
                            let mutable symbol = &p.symbols[item.ref.inner_index]
                            if p.options.mode == config::MODE_PASS_THROUGH {
                                symbol.namespace_alias = &js_ast::NamespaceAlias { namespace_ref: id.ref, alias: name }
                            } else {
                                symbol.import_item_status = js_ast::IMPORT_ITEM_GENERATED
                            }
                        }
                        p.ignore_usage(id.ref)
                        p.record_usage(item.ref)
                        return (p.handle_identifier(name_loc, &js_ast::EIdentifier { ref: item.ref }, IdentifierOpts { assign_target: assign_target, is_call_target: is_call_target, is_delete_target: is_delete_target, prefer_quoted_key: prefer_quoted_key, was_originally_identifier: false }), true)
                    }
                }
                if is_call_target and (id.ref == p.module_ref) and (name == "require") {
                    p.ignore_usage(p.module_ref)
                    p.record_usage(p.require_ref)
                    return (js_ast::Expr { loc: name_loc, data: &js_ast::EIdentifier { ref: p.require_ref } }, true)
                }
            }
        }
    }
    if not is_call_target and not is_template_tag and p.options.minify_syntax and (assign_target == js_ast::ASSIGN_TARGET_NONE) {
        {
            let (object, ok_3) = try_as<&js_ast::EObject>(target.data)
            if ok_3 {
                let mutable replace: js_ast::Expr = js_ast::Expr {}
                let mutable has_proto_null = false
                let mutable is_unsafe = false
                for prop in object.properties {
                    if (prop.kind == js_ast::PROPERTY_SPREAD) or prop.flags.has(js_ast::PROPERTY_IS_COMPUTED) or prop.flags.has(js_ast::PROPERTY_IS_METHOD) {
                        is_unsafe = true
                        break
                    }
                    let (key, ok_4) = try_as<&js_ast::EString>(prop.key.data)
                    if not ok_4 {
                        is_unsafe = true
                        break
                    }
                    if helpers::utf16_equals_string(key.value, "__proto__") {
                        {
                            let (_, ok_5) = try_as<&js_ast::ENull>(prop.value_or_nil.data)
                            if ok_5 {
                                has_proto_null = true
                            }
                        }
                    }
                    if not js_ast::expr_can_be_removed_if_unused(prop.value_or_nil, p.is_unbound) {
                        is_unsafe = true
                        break
                    }
                    if helpers::utf16_equals_string(key.value, name) {
                        replace = prop.value_or_nil
                    }
                }
                if not is_unsafe {
                    if (replace.data != nil) and (name != "__proto__") {
                        return (replace, true)
                    }
                    if has_proto_null {
                        return (js_ast::Expr { loc: target.loc, data: js_ast::e_undefined_shared }, true)
                    }
                }
            }
        }
    }
    if (target.data == p.ts_namespace_target) and (assign_target == js_ast::ASSIGN_TARGET_NONE) and not is_delete_target {
        {
            let (ns, ok_6) = try_as<&js_ast::TSNamespaceMemberNamespace>(p.ts_namespace_member_data)
            if ok_6 {
                {
                    let (member, ok_7) = ns.exported_members[name]
                    if ok_7 {
                        when member.data is {
                            &js_ast::TSNamespaceMemberEnumNumber as m => {
                                p.ignore_usage_of_identifier_in_dot_chain(target)
                                return (p.wrap_inlined_enum(js_ast::Expr { loc: loc, data: &js_ast::ENumber { value: m.value } }, name), true)
                            }
                            &js_ast::TSNamespaceMemberEnumString as m => {
                                p.ignore_usage_of_identifier_in_dot_chain(target)
                                return (p.wrap_inlined_enum(js_ast::Expr { loc: loc, data: &js_ast::EString { value: m.value } }, name), true)
                            }
                            &js_ast::TSNamespaceMemberNamespace => {
                                if prefer_quoted_key or not js_ast::is_identifier(name) {
                                    p.ts_namespace_target = &js_ast::EIndex { target: target, index: js_ast::Expr { loc: name_loc, data: &js_ast::EString { value: helpers::string_to_utf16(name) } } }
                                } else {
                                    p.ts_namespace_target = p.dot_or_mangled_prop_visit(target, name, name_loc)
                                }
                                p.ts_namespace_member_data = member.data
                                return (js_ast::Expr { loc: loc, data: p.ts_namespace_target }, true)
                            }
                        }
                    }
                }
            }
        }
    }
    if (p.options.mode == config::MODE_BUNDLE) and not p.is_control_flow_dead {
        {
            let (id_1, ok_8) = try_as<&js_ast::EImportIdentifier>(target.data)
            if ok_8 {
                let mutable use = p.symbol_uses[id_1.ref]
                use.count_estimate -= 1
                if use.count_estimate == 0 {
                    p.symbol_uses.remove(id_1.ref)
                } else {
                    p.symbol_uses[id_1.ref] = use
                }
                if p.import_symbol_property_uses == nil {
                    p.import_symbol_property_uses = ({js_ast::Ref: {string: js_ast::SymbolUse}})::new()
                }
                let mutable properties = p.import_symbol_property_uses[id_1.ref]
                if properties == nil {
                    properties = ({string: js_ast::SymbolUse})::new()
                    p.import_symbol_property_uses[id_1.ref] = properties
                }
                use = properties[name]
                use.count_estimate += 1
                properties[name] = use
            }
        }
    }
    if p.options.minify_syntax and (assign_target == js_ast::ASSIGN_TARGET_NONE) {
        when target.data is {
            &js_ast::EString as t => {
                if name == "length" {
                    return (js_ast::Expr { loc: loc, data: &js_ast::ENumber { value: (t.value.length() as float) } }, true)
                }
            }
            &js_ast::EInlinedEnum as t => {
                {
                    let (s, ok_9) = try_as<&js_ast::EString>(t.value.data)
                    if ok_9 and (name == "length") {
                        return (js_ast::Expr { loc: loc, data: &js_ast::ENumber { value: (s.value.length() as float) } }, true)
                    }
                }
            }
        }
    }
    return (js_ast::Expr {}, false)
}

struct ExprIn {
    has_chain_parent: boolean,
    store_this_arg_for_parent_optional_chain: boolean,
    should_mangle_strings_as_props: boolean,
    assign_target: js_ast::AssignTarget,
}

struct ExprOut {
    this_arg_func: () -> js_ast::Expr,
    this_arg_wrap_func: (js_ast::Expr) -> js_ast::Expr,
    child_contains_optional_chain: boolean,
    method_call_must_be_replaced_with_undefined: boolean,
}

function (p: &Parser).visit_expr(mutable expr: js_ast::Expr) -> js_ast::Expr {
    (expr, _) = p.visit_expr_in_out(expr, ExprIn {})
    return expr
}

function (mutable p: &Parser).value_for_this(loc: logger::Loc, should_log: boolean, assign_target: js_ast::AssignTarget, is_call_target: boolean, is_delete_target: boolean) -> (js_ast::Expr, boolean) {
    if p.fn_only_data_visit.should_replace_this_with_class_name_ref {
        p.record_usage(*p.fn_only_data_visit.class_name_ref)
        return (js_ast::Expr { loc: loc, data: &js_ast::EIdentifier { ref: *p.fn_only_data_visit.class_name_ref } }, true)
    }
    if not p.fn_only_data_visit.is_this_nested {
        {
            let (mutable data, ok) = p.options.defines.identifier_defines["this"]
            if ok {
                if data.define_expr != nil {
                    return (p.instantiate_define_expr(loc, *data.define_expr, IdentifierOpts { assign_target: assign_target, is_call_target: is_call_target, is_delete_target: is_delete_target }), true)
                }
            }
        }
        if p.is_file_considered_to_have_esm_exports {
            if should_log and not p.message_about_this_is_undefined and not p.fn_only_data_visit.silence_message_about_this_being_undefined {
                p.message_about_this_is_undefined = true
                let kind = logger::DEBUG
                let mutable data_1 = p.tracker.msg_data(js_lexer::range_of_identifier(p.source, loc), "Top-level \"this\" will be replaced with undefined since this file is an ECMAScript module")
                data_1.location.suggestion = "undefined"
                let (_, notes) = p.why_es_module()
                p.log.add_msg_id(logger::MSG_ID_JS_THIS_IS_UNDEFINED_IN_ESM, logger::Msg { kind: kind, data: data_1, notes: notes })
            }
            return (js_ast::Expr { loc: loc, data: js_ast::e_undefined_shared }, true)
        } else if p.options.mode != config::MODE_PASS_THROUGH {
            p.record_usage(p.exports_ref)
            return (js_ast::Expr { loc: loc, data: &js_ast::EIdentifier { ref: p.exports_ref } }, true)
        }
    }
    return (js_ast::Expr {}, false)
}

function (mutable p: &Parser).value_for_import_meta(loc: logger::Loc) -> (js_ast::Expr, boolean) {
    if p.options.unsupported_js_features.has(compat::IMPORT_META) or ((p.options.mode != config::MODE_PASS_THROUGH) and not p.options.output_format.keep_esm_import_export_syntax()) {
        if p.import_meta_ref == js_ast::invalid_ref {
            p.import_meta_ref = p.new_symbol(js_ast::SYMBOL_OTHER, "import_meta")
            p.module_scope.generated = p.module_scope.generated.appending(p.import_meta_ref)
        }
        p.record_usage(p.import_meta_ref)
        return (js_ast::Expr { loc: loc, data: &js_ast::EIdentifier { ref: p.import_meta_ref } }, true)
    }
    return (js_ast::Expr {}, false)
}

function loc_after_op(e: &js_ast::EBinary) -> logger::Loc {
    if e.left.loc.start < e.right.loc.start {
        return e.right.loc
    } else {
        return e.left.loc
    }
}

// This function exists to tie all of these checks together in one place
function is_eval_or_arguments(name: string) -> boolean {
    return (name == "eval") or (name == "arguments")
}

function (p: &Parser).is_valid_assignment_target(expr: js_ast::Expr) -> boolean {
    when expr.data is {
        &js_ast::EIdentifier as e => {
            if p.is_strict_mode() {
                {
                    let name = p.load_name_from_ref(e.ref)
                    if is_eval_or_arguments(name) {
                        return false
                    }
                }
            }
            return true
        }
        &js_ast::EDot as e => {
            return e.optional_chain == js_ast::OPTIONAL_CHAIN_NONE
        }
        &js_ast::EIndex as e => {
            return e.optional_chain == js_ast::OPTIONAL_CHAIN_NONE
        }
        &js_ast::EObject as e => {
            return not e.is_parenthesized
        }
        &js_ast::EArray as e => {
            return not e.is_parenthesized
        }
    }
    return false
}

function contains_closing_script_tag(mutable text: string) -> boolean {
    loop {
        let i = strings::index(text, "</")
        if i < 0 {
            break
        }
        text = text[i + 2..]
        if (text.length() >= 6) and strings::equal_fold(text[..<6], "script") {
            return true
        }
    }
    return false
}

function (p: &Parser).is_unsupported_regular_expression(loc: logger::Loc, value: string) -> (string, string, boolean) {
    let mutable pattern: string = ""
    _ = pattern
    let mutable flags: string = ""
    _ = flags
    let mutable is_unsupported: boolean = false
    _ = is_unsupported
    let mutable feature: compat::JSFeature = 0
    let mutable what: string = ""
    let mutable r: logger::Range = logger::Range {}
    let end = strings::last_index_byte(value, '/')
    pattern = value[1..<end]
    flags = value[end + 1..]
    let is_unicode = strings::index_byte(flags, 'u') >= 0
    let mutable paren_depth = 0
    let mutable i = 0
    label 'pattern:
    while i < pattern.length() {
        let c = pattern[i]
        i += 1
        when c is {
            '[' => {
                label 'class:
                while i < pattern.length() {
                    let c_1 = pattern[i]
                    i += 1
                    when c_1 is {
                        ']' => {
                            break 'class
                        }
                        '\\' => {
                            i += 1
                        }
                    }
                }
            }
            '(' => {
                let tail = pattern[i..]
                if strings::has_prefix(tail, "?<=") or strings::has_prefix(tail, "?<!") {
                    if p.options.unsupported_js_features.has(compat::REGEXP_LOOKBEHIND_ASSERTIONS) {
                        feature = compat::REGEXP_LOOKBEHIND_ASSERTIONS
                        what = "Lookbehind assertions in regular expressions are not available"
                        r = logger::Range { loc: logger::Loc { start: loc.start + (i as int32) + 1 }, len: 3 }
                        is_unsupported = true
                        break 'pattern
                    }
                } else if strings::has_prefix(tail, "?<") {
                    if p.options.unsupported_js_features.has(compat::REGEXP_NAMED_CAPTURE_GROUPS) {
                        {
                            let end_1 = strings::index_byte(tail, '>')
                            if end_1 >= 0 {
                                feature = compat::REGEXP_NAMED_CAPTURE_GROUPS
                                what = "Named capture groups in regular expressions are not available"
                                r = logger::Range { loc: logger::Loc { start: loc.start + (i as int32) + 1 }, len: (end_1 as int32) + 1 }
                                is_unsupported = true
                                break 'pattern
                            }
                        }
                    }
                }
                paren_depth += 1
            }
            ')' => {
                if paren_depth == 0 {
                    let mutable r_1 = logger::Range { loc: logger::Loc { start: loc.start + (i as int32) }, len: 1 }
                    p.log.add_error(&p.tracker, r_1, "Unexpected \")\" in regular expression")
                    return (pattern, flags, is_unsupported)
                }
                paren_depth -= 1
            }
            '\\' => {
                let tail_1 = pattern[i..]
                if is_unicode and (strings::has_prefix(tail_1, "p{") or strings::has_prefix(tail_1, "P{")) {
                    if p.options.unsupported_js_features.has(compat::REGEXP_UNICODE_PROPERTY_ESCAPES) {
                        {
                            let end_2 = strings::index_byte(tail_1, '}')
                            if end_2 >= 0 {
                                feature = compat::REGEXP_UNICODE_PROPERTY_ESCAPES
                                what = "Unicode property escapes in regular expressions are not available"
                                r = logger::Range { loc: logger::Loc { start: loc.start + (i as int32) }, len: (end_2 as int32) + 2 }
                                is_unsupported = true
                                break 'pattern
                            }
                        }
                    }
                }
                i += 1
            }
        }
    }
    if not is_unsupported {
        for (i_1, c_2) in flags {
            when c_2 is {
                'g' | 'i' | 'm' => {
                    continue
                }
                's' => {
                    if not p.options.unsupported_js_features.has(compat::REGEXP_DOT_ALL_FLAG) {
                        continue
                    }
                    feature = compat::REGEXP_DOT_ALL_FLAG
                }
                'y' | 'u' => {
                    if not p.options.unsupported_js_features.has(compat::REGEXP_STICKY_AND_UNICODE_FLAGS) {
                        continue
                    }
                    feature = compat::REGEXP_STICKY_AND_UNICODE_FLAGS
                }
                'd' => {
                    if not p.options.unsupported_js_features.has(compat::REGEXP_MATCH_INDICES) {
                        continue
                    }
                    feature = compat::REGEXP_MATCH_INDICES
                }
                'v' => {
                    if not p.options.unsupported_js_features.has(compat::REGEXP_SET_NOTATION) {
                        continue
                    }
                    feature = compat::REGEXP_SET_NOTATION
                }
                _ => {
                }
            }
            r = logger::Range { loc: logger::Loc { start: loc.start + ((end + 1) as int32) + (i_1 as int32) }, len: 1 }
            what = fmt::sprintf("The regular expression flag \"%c\" is not available", c_2)
            is_unsupported = true
            break
        }
    }
    if is_unsupported {
        let (where, notes) = p.pretty_print_target_environment(feature)
        p.log.add_id_with_notes(logger::MSG_ID_JS_UNSUPPORTED_REG_EXP, logger::DEBUG, &p.tracker, r, fmt::sprintf("%s in %s", what, where), notes.appending(logger::MsgData { text: "This regular expression literal has been converted to a \"new RegExp()\" constructor " + "to avoid generating code with a syntax error. However, you will need to include a " + "polyfill for \"RegExp\" for your code to have the correct behavior at run-time." }))
    }
    return (pattern, flags, is_unsupported)
}

// This function takes "exprIn" as input from the caller and produces "exprOut"
// for the caller to pass along extra data. This is mostly for optional chaining.
function (mutable p: &Parser).visit_expr_in_out(mutable expr: js_ast::Expr, in: ExprIn) -> (js_ast::Expr, ExprOut) {
    if (in.assign_target != js_ast::ASSIGN_TARGET_NONE) and not p.is_valid_assignment_target(expr) {
        p.log.add_error(&p.tracker, logger::Range { loc: expr.loc }, "Invalid assignment target")
    }
    when expr.data is {
        &js_ast::ENull | &js_ast::ESuper | &js_ast::EBoolean | &js_ast::EBigInt | &js_ast::EUndefined => {
        }
        &js_ast::ERegExp as e => {
            {
                let (pattern, mutable flags, ok) = p.is_unsupported_regular_expression(expr.loc, e.value)
                if ok {
                    let mutable args = ([js_ast::Expr]) { js_ast::Expr { loc: logger::Loc { start: expr.loc.start + 1 }, data: &js_ast::EString { value: helpers::string_to_utf16(pattern) } } }
                    if flags != "" {
                        args = args.appending(js_ast::Expr { loc: logger::Loc { start: expr.loc.start + (pattern.length() as int32) + 2 }, data: &js_ast::EString { value: helpers::string_to_utf16(flags) } })
                    }
                    let reg_exp_ref = p.make_reg_exp_ref()
                    p.record_usage(reg_exp_ref)
                    return (js_ast::Expr { loc: expr.loc, data: &js_ast::ENew { target: js_ast::Expr { loc: expr.loc, data: &js_ast::EIdentifier { ref: reg_exp_ref } }, args: args, close_paren_loc: logger::Loc { start: expr.loc.start + (e.value.length() as int32) } } }, ExprOut {})
                }
            }
        }
        &js_ast::ENewTarget as e => {
            if not p.fn_only_data_visit.is_new_target_allowed {
                p.log.add_error(&p.tracker, e.range, "Cannot use \"new.target\" here:")
            }
        }
        &js_ast::EString as e => {
            if e.legacy_octal_loc.start > 0 {
                if e.prefer_template {
                    p.log.add_error(&p.tracker, p.source.range_of_legacy_octal_escape(e.legacy_octal_loc), "Legacy octal escape sequences cannot be used in template literals")
                } else if p.is_strict_mode() {
                    p.mark_strict_mode_feature(LEGACY_OCTAL_ESCAPE, p.source.range_of_legacy_octal_escape(e.legacy_octal_loc), "")
                }
            }
            if in.should_mangle_strings_as_props and p.options.mangle_quoted and not e.prefer_template {
                {
                    let name = helpers::utf16_to_string(e.value)
                    if p.is_mangled_prop(name) {
                        return (js_ast::Expr { loc: expr.loc, data: &js_ast::EMangledProp { ref: p.symbol_for_mangled_prop(name) } }, ExprOut {})
                    }
                }
            }
        }
        &js_ast::ENumber => {
            if (p.legacy_octal_literals != nil) and p.is_strict_mode() {
                {
                    let (mutable r, ok_1) = p.legacy_octal_literals[expr.data]
                    if ok_1 {
                        p.mark_strict_mode_feature(LEGACY_OCTAL_LITERAL, r, "")
                    }
                }
            }
        }
        &js_ast::EThis as e => {
            let is_delete_target = e == p.delete_target
            let is_call_target = e == p.call_target
            {
                let (mutable value, ok_2) = p.value_for_this(expr.loc, true, in.assign_target, is_delete_target, is_call_target)
                if ok_2 {
                    return (value, ExprOut {})
                }
            }
            if p.fn_or_arrow_data_visit.is_arrow and p.options.unsupported_js_features.has(compat::ARROW) and p.fn_only_data_visit.is_this_nested {
                return (js_ast::Expr { loc: expr.loc, data: &js_ast::EIdentifier { ref: p.capture_this() } }, ExprOut {})
            }
        }
        &js_ast::EImportMeta as e => {
            let is_delete_target_1 = e == p.delete_target
            let is_call_target_1 = e == p.call_target
            {
                let (defines, ok_3) = p.options.defines.dot_defines["meta"]
                if ok_3 {
                    for define in defines {
                        if p.is_dot_or_index_define_match(expr, define.parts) {
                            if define.data.define_expr != nil {
                                return (p.instantiate_define_expr(expr.loc, *define.data.define_expr, IdentifierOpts { assign_target: in.assign_target, is_call_target: is_call_target_1, is_delete_target: is_delete_target_1 }), ExprOut {})
                            }
                        }
                    }
                }
            }
            {
                let (names, ok_4) = p.injected_dot_names["meta"]
                if ok_4 {
                    for name_1 in names {
                        if p.is_dot_or_index_define_match(expr, name_1.parts) {
                            return (p.instantiate_inject_dot_name(expr.loc, name_1, in.assign_target), ExprOut {})
                        }
                    }
                }
            }
            if p.options.unsupported_js_features.has(compat::IMPORT_META) {
                let mutable r_1 = logger::Range { loc: expr.loc, len: e.range_len }
                p.mark_syntax_feature(compat::IMPORT_META, r_1)
            } else if (p.options.mode != config::MODE_PASS_THROUGH) and not p.options.output_format.keep_esm_import_export_syntax() {
                let mutable r_2 = logger::Range { loc: expr.loc, len: e.range_len }
                let mutable kind = logger::WARNING
                if p.suppress_warnings_about_weird_code or (p.fn_or_arrow_data_visit.try_body_count > 0) {
                    kind = logger::DEBUG
                }
                p.log.add_id_with_notes(logger::MSG_ID_JS_EMPTY_IMPORT_META, kind, &p.tracker, r_2, fmt::sprintf("\"import.meta\" is not available with the %q output format and will be empty", p.options.output_format.string()), ([logger::MsgData]) { logger::MsgData { text: "You need to set the output format to \"esm\" for \"import.meta\" to work correctly." } })
            }
            {
                let (import_meta, ok_5) = p.value_for_import_meta(expr.loc)
                if ok_5 {
                    return (import_meta, ExprOut {})
                }
            }
        }
        &js_ast::ESpread as e => {
            e.value = p.visit_expr(e.value)
        }
        &js_ast::EIdentifier as e => {
            let is_call_target_2 = e == p.call_target
            let is_delete_target_2 = e == p.delete_target
            let name_2 = p.load_name_from_ref(e.ref)
            if p.is_strict_mode() and js_lexer::strict_mode_reserved_words[name_2] {
                p.mark_strict_mode_feature(RESERVED_WORD, js_lexer::range_of_identifier(p.source, expr.loc), name_2)
            }
            let result = p.find_symbol(expr.loc, name_2)
            e.must_keep_due_to_with_stmt = result.is_inside_with_scope
            e.ref = result.ref
            if in.assign_target != js_ast::ASSIGN_TARGET_NONE {
                when p.symbols[result.ref.inner_index].kind is {
                    js_ast::SYMBOL_CONST => {
                        let mutable r_3 = js_lexer::range_of_identifier(p.source, expr.loc)
                        let notes = ([logger::MsgData]) { p.tracker.msg_data(js_lexer::range_of_identifier(p.source, result.declare_loc), fmt::sprintf("The symbol %q was declared a constant here:", name_2)) }
                        {
                            let (_, is_inlined_constant) = p.const_values[result.ref]
                            if is_inlined_constant or (p.options.mode == config::MODE_BUNDLE) {
                                p.log.add_error_with_notes(&p.tracker, r_3, fmt::sprintf("Cannot assign to %q because it is a constant", name_2), notes)
                            } else {
                                p.log.add_id_with_notes(logger::MSG_ID_JS_ASSIGN_TO_CONSTANT, logger::WARNING, &p.tracker, r_3, fmt::sprintf("This assignment will throw because %q is a constant", name_2), notes)
                            }
                        }
                    }
                    js_ast::SYMBOL_INJECTED => {
                        {
                            let (where, ok_6) = p.injected_symbol_sources[result.ref]
                            if ok_6 {
                                let mutable r_4 = js_lexer::range_of_identifier(p.source, expr.loc)
                                let tracker = logger::make_line_column_tracker(&where.source)
                                p.log.add_error_with_notes(&p.tracker, r_4, fmt::sprintf("Cannot assign to %q because it's an import from an injected file", name_2), ([logger::MsgData]) { tracker.msg_data(js_lexer::range_of_identifier(where.source, where.loc), fmt::sprintf("The symbol %q was exported from %q here:", name_2, where.source.pretty_path)) })
                            }
                        }
                    }
                }
            }
            let mutable method_call_must_be_replaced_with_undefined = false
            if p.symbols[e.ref.inner_index].kind.is_unbound_or_injected() and not result.is_inside_with_scope and (e != p.delete_target) {
                {
                    let (data, ok_7) = p.options.defines.identifier_defines[name_2]
                    if ok_7 {
                        if data.define_expr != nil {
                            let new_1 = p.instantiate_define_expr(expr.loc, *data.define_expr, IdentifierOpts { assign_target: in.assign_target, is_call_target: is_call_target_2, is_delete_target: is_delete_target_2 })
                            if (in.assign_target == js_ast::ASSIGN_TARGET_NONE) or define_value_can_be_used_in_assign_target(new_1.data) {
                                p.ignore_usage(e.ref)
                                return (new_1, ExprOut {})
                            } else {
                                p.log_assign_to_define(js_lexer::range_of_identifier(p.source, expr.loc), name_2, js_ast::Expr {})
                            }
                        }
                        if data.can_be_removed_if_unused {
                            e.can_be_removed_if_unused = true
                        }
                        if data.call_can_be_unwrapped_if_unused and not p.options.ignore_dce_annotations {
                            e.call_can_be_unwrapped_if_unused = true
                        }
                        if data.method_calls_must_be_replaced_with_undefined {
                            method_call_must_be_replaced_with_undefined = true
                        }
                    }
                }
            }
            return (p.handle_identifier(expr.loc, e, IdentifierOpts { assign_target: in.assign_target, is_call_target: is_call_target_2, is_delete_target: is_delete_target_2, was_originally_identifier: true }), ExprOut { method_call_must_be_replaced_with_undefined: method_call_must_be_replaced_with_undefined })
        }
        &js_ast::EJSXElement as e => {
            let mutable props_loc = expr.loc
            let mutable jsx_source_line: integer = 0
            let mutable jsx_source_column: integer = 0
            if p.options.jsx.development and p.options.jsx.automatic_runtime {
                while p.jsx_source_loc < (props_loc.start as integer) {
                    let (mutable r_5, size) = utf8::decode_rune_in_string(p.source.contents[p.jsx_source_loc..])
                    p.jsx_source_loc += size
                    if (r_5 == '\n') or (r_5 == '\r') or (r_5 == '\u2028') or (r_5 == '\u2029') {
                        if (r_5 == '\r') and (p.jsx_source_loc < p.source.contents.length()) and (p.source.contents[p.jsx_source_loc] == '\n') {
                            p.jsx_source_loc += 1
                        }
                        p.jsx_source_line += 1
                        p.jsx_source_column = 0
                    } else {
                        if r_5 < 0xFFFF {
                            p.jsx_source_column += 1
                        } else {
                            p.jsx_source_column += 2
                        }
                    }
                }
                jsx_source_line = p.jsx_source_line
                jsx_source_column = p.jsx_source_column
            }
            if e.tag_or_nil.data != nil {
                props_loc = e.tag_or_nil.loc
                e.tag_or_nil = p.visit_expr(e.tag_or_nil)
                p.warn_about_import_namespace_call(e.tag_or_nil, EXPR_KIND_JSX_TAG)
            }
            let mutable has_spread = false
            for (i, property) in e.properties {
                if property.kind == js_ast::PROPERTY_SPREAD {
                    has_spread = true
                } else {
                    {
                        let (mutable mangled, ok_8) = try_as<&js_ast::EMangledProp>(property.key.data)
                        if ok_8 {
                            mangled.ref = p.symbol_for_mangled_prop(p.load_name_from_ref(mangled.ref))
                        } else {
                            property.key = p.visit_expr(property.key)
                        }
                    }
                }
                if property.value_or_nil.data != nil {
                    property.value_or_nil = p.visit_expr(property.value_or_nil)
                }
                if property.initializer_or_nil.data != nil {
                    property.initializer_or_nil = p.visit_expr(property.initializer_or_nil)
                }
                e.properties[i] = property
            }
            if p.options.minify_syntax and has_spread {
                e.properties = js_ast::mangle_object_spread(e.properties)
            }
            if e.nullable_children.length() > 0 {
                for (i_1, child_or_nil) in e.nullable_children {
                    if child_or_nil.data != nil {
                        e.nullable_children[i_1] = p.visit_expr(child_or_nil)
                    }
                }
            }
            if p.options.jsx.preserve {
                when e.tag_or_nil.data is {
                    &js_ast::EIdentifier as tag => {
                        p.symbols[tag.ref.inner_index].flags |= js_ast::MUST_START_WITH_CAPITAL_LETTER_FOR_JSX
                    }
                    &js_ast::EImportIdentifier as tag => {
                        p.symbols[tag.ref.inner_index].flags |= js_ast::MUST_START_WITH_CAPITAL_LETTER_FOR_JSX
                    }
                }
            } else {
                let mutable children = e.nullable_children
                {
                    let mutable end = 0
                    for child_or_nil_1 in children {
                        if child_or_nil_1.data != nil {
                            children[end] = child_or_nil_1
                            end += 1
                        }
                    }
                    children = children[..<end]
                }
                if e.tag_or_nil.data == nil {
                    if p.options.jsx.automatic_runtime {
                        e.tag_or_nil = p.import_jsx_symbol(expr.loc, JSX_IMPORT_FRAGMENT)
                    } else {
                        e.tag_or_nil = p.instantiate_define_expr(expr.loc, p.options.jsx.fragment, IdentifierOpts { was_originally_identifier: true, match_against_defines: true })
                    }
                }
                let mutable should_use_create_element = not p.options.jsx.automatic_runtime
                if not should_use_create_element {
                    let mutable seen_props_spread = false
                    for property_1 in e.properties {
                        if seen_props_spread and (property_1.kind == js_ast::PROPERTY_NORMAL) {
                            {
                                let (str, ok_9) = try_as<&js_ast::EString>(property_1.key.data)
                                if ok_9 and helpers::utf16_equals_string(str.value, "key") {
                                    should_use_create_element = true
                                    break
                                }
                            }
                        } else if property_1.kind == js_ast::PROPERTY_SPREAD {
                            seen_props_spread = true
                        }
                    }
                }
                if should_use_create_element {
                    let mutable args_1 = ([js_ast::Expr]) { e.tag_or_nil }
                    if e.properties.length() > 0 {
                        args_1 = args_1.appending(p.lower_object_spread(props_loc, &js_ast::EObject { properties: e.properties, is_single_line: e.is_tag_single_line }))
                    } else {
                        args_1 = args_1.appending(js_ast::Expr { loc: props_loc, data: js_ast::e_null_shared })
                    }
                    if children.length() > 0 {
                        args_1 = args_1.extend(children)
                    }
                    let mutable target: js_ast::Expr = js_ast::Expr {}
                    let mutable kind_1 = js_ast::NORMAL_CALL
                    if p.options.jsx.automatic_runtime {
                        target = p.import_jsx_symbol(expr.loc, JSX_IMPORT_CREATE_ELEMENT)
                    } else {
                        target = p.instantiate_define_expr(expr.loc, p.options.jsx.factory, IdentifierOpts { was_originally_identifier: true, match_against_defines: true })
                        if js_ast::is_property_access(target) {
                            kind_1 = js_ast::TARGET_WAS_ORIGINALLY_PROPERTY_ACCESS
                        }
                        p.warn_about_import_namespace_call(target, EXPR_KIND_CALL)
                    }
                    return (js_ast::Expr { loc: expr.loc, data: &js_ast::ECall { target: target, args: args_1, close_paren_loc: e.close_loc, is_multi_line: not e.is_tag_single_line, kind: kind_1, can_be_unwrapped_if_unused: not p.options.ignore_dce_annotations and not p.options.jsx.side_effects } }, ExprOut {})
                } else {
                    let mutable args_2 = ([js_ast::Expr]) { e.tag_or_nil }
                    let mutable properties = ([js_ast::Property])::with_capacity(e.properties.length() + 1)
                    let mutable has_key = false
                    let mutable key_property = js_ast::Expr { loc: expr.loc, data: js_ast::e_undefined_shared }
                    for property_2 in e.properties {
                        {
                            let (str_1, ok_10) = try_as<&js_ast::EString>(property_2.key.data)
                            if ok_10 {
                                let prop_name = helpers::utf16_to_string(str_1.value)
                                when prop_name is {
                                    "key" => {
                                        if property_2.flags.has(js_ast::PROPERTY_WAS_SHORTHAND) {
                                            let mutable r_6 = js_lexer::range_of_identifier(p.source, property_2.loc)
                                            let mutable msg = logger::Msg { kind: logger::ERROR, data: p.tracker.msg_data(r_6, "Please provide an explicit value for \"key\":"), notes: ([logger::MsgData]) { logger::MsgData { text: "Using \"key\" as a shorthand for \"key={true}\" is not allowed when using React's \"automatic\" JSX transform." } } }
                                            msg.data.location.suggestion = "key={true}"
                                            p.log.add_msg(msg)
                                        } else {
                                            key_property = property_2.value_or_nil
                                            has_key = true
                                        }
                                        continue
                                    }
                                    "__source" | "__self" => {
                                        let mutable r_7 = js_lexer::range_of_identifier(p.source, property_2.loc)
                                        p.log.add_error_with_notes(&p.tracker, r_7, fmt::sprintf("Duplicate \"%s\" prop found:", prop_name), ([logger::MsgData]) { logger::MsgData { text: "Both \"__source\" and \"__self\" are set automatically by esbuild when using React's \"automatic\" JSX transform. " + "This duplicate prop may have come from a plugin." } })
                                        continue
                                    }
                                }
                            }
                        }
                        properties = properties.appending(property_2)
                    }
                    let mutable is_static_children = children.length() > 1
                    if children.length() > 0 {
                        let mutable children_value = children[0]
                        if children.length() > 1 {
                            children_value.data = &js_ast::EArray { items: children }
                        } else {
                            {
                                let (_, ok_11) = try_as<&js_ast::ESpread>(children_value.data)
                                if ok_11 {
                                    children_value.data = &js_ast::EArray { items: ([js_ast::Expr]) { children_value } }
                                    is_static_children = true
                                }
                            }
                        }
                        properties = properties.appending(js_ast::Property { key: js_ast::Expr { data: &js_ast::EString { value: helpers::string_to_utf16("children") }, loc: children_value.loc }, value_or_nil: children_value, kind: js_ast::PROPERTY_NORMAL, loc: children_value.loc })
                    }
                    args_2 = args_2.appending(p.lower_object_spread(props_loc, &js_ast::EObject { properties: properties, is_single_line: e.is_tag_single_line }))
                    if has_key or p.options.jsx.development {
                        args_2 = args_2.appending(key_property)
                    }
                    if p.options.jsx.development {
                        args_2 = args_2.appending(js_ast::Expr { loc: expr.loc, data: &js_ast::EBoolean { value: is_static_children } })
                        args_2 = args_2.appending(js_ast::Expr { loc: expr.loc, data: &js_ast::EObject { properties: ([js_ast::Property]) { js_ast::Property { kind: js_ast::PROPERTY_NORMAL, key: js_ast::Expr { loc: expr.loc, data: &js_ast::EString { value: helpers::string_to_utf16("fileName") } }, value_or_nil: js_ast::Expr { loc: expr.loc, data: &js_ast::EString { value: helpers::string_to_utf16(p.source.pretty_path) } } }, js_ast::Property { kind: js_ast::PROPERTY_NORMAL, key: js_ast::Expr { loc: expr.loc, data: &js_ast::EString { value: helpers::string_to_utf16("lineNumber") } }, value_or_nil: js_ast::Expr { loc: expr.loc, data: &js_ast::ENumber { value: ((jsx_source_line + 1) as float) } } }, js_ast::Property { kind: js_ast::PROPERTY_NORMAL, key: js_ast::Expr { loc: expr.loc, data: &js_ast::EString { value: helpers::string_to_utf16("columnNumber") } }, value_or_nil: js_ast::Expr { loc: expr.loc, data: &js_ast::ENumber { value: ((jsx_source_column + 1) as float) } } } } } })
                        if p.fn_or_arrow_data_parse.is_this_disallowed {
                            args_2 = args_2.appending(js_ast::Expr { loc: expr.loc, data: js_ast::e_undefined_shared })
                        } else {
                            args_2 = args_2.appending(js_ast::Expr { loc: expr.loc, data: js_ast::e_this_shared })
                        }
                    }
                    let mutable jsx = JSX_IMPORT_JSX
                    if is_static_children {
                        jsx = JSX_IMPORT_JSXS
                    }
                    return (js_ast::Expr { loc: expr.loc, data: &js_ast::ECall { target: p.import_jsx_symbol(expr.loc, jsx), args: args_2, close_paren_loc: e.close_loc, is_multi_line: not e.is_tag_single_line, can_be_unwrapped_if_unused: not p.options.ignore_dce_annotations and not p.options.jsx.side_effects } }, ExprOut {})
                }
            }
        }
        &js_ast::ETemplate as e => {
            if e.legacy_octal_loc.start > 0 {
                p.log.add_error(&p.tracker, p.source.range_of_legacy_octal_escape(e.legacy_octal_loc), "Legacy octal escape sequences cannot be used in template literals")
            }
            let mutable tag_this_func: () -> js_ast::Expr = nil
            let mutable tag_wrap_func: (js_ast::Expr) -> js_ast::Expr = nil
            if e.tag_or_nil.data != nil {
                let mutable tag_is_lowered_optional_chain = false
                if p.options.unsupported_js_features.has(compat::OPTIONAL_CHAIN) {
                    when e.tag_or_nil.data is {
                        &js_ast::EDot as target_1 => {
                            tag_is_lowered_optional_chain = target_1.optional_chain != js_ast::OPTIONAL_CHAIN_NONE
                        }
                        &js_ast::EIndex as target_1 => {
                            tag_is_lowered_optional_chain = target_1.optional_chain != js_ast::OPTIONAL_CHAIN_NONE
                        }
                    }
                }
                p.template_tag = e.tag_or_nil.data
                let (tag_1, tag_out) = p.visit_expr_in_out(e.tag_or_nil, ExprIn { store_this_arg_for_parent_optional_chain: tag_is_lowered_optional_chain })
                e.tag_or_nil = tag_1
                tag_this_func = tag_out.this_arg_func
                tag_wrap_func = tag_out.this_arg_wrap_func
                {
                    let (mutable target_2, loc, private_) = p.extract_private_index(e.tag_or_nil)
                    if private_ != nil {
                        let (target_func, target_wrap_func) = p.capture_value_with_possible_side_effects(target_2.loc, 2, target_2, VALUE_COULD_BE_MUTATED)
                        e.tag_or_nil = target_wrap_func(js_ast::Expr { loc: target_2.loc, data: &js_ast::ECall { target: js_ast::Expr { loc: target_2.loc, data: &js_ast::EDot { target: p.lower_private_get(target_func(), loc, private_), name: "bind", name_loc: target_2.loc } }, args: ([js_ast::Expr]) { target_func() }, kind: js_ast::TARGET_WAS_ORIGINALLY_PROPERTY_ACCESS } })
                    }
                }
            }
            for (i_2, part) in e.parts {
                e.parts[i_2].value = p.visit_expr(part.value)
            }
            if p.should_fold_type_script_constant_expressions or p.options.minify_syntax {
                expr = js_ast::inline_strings_and_numbers_into_template(expr.loc, e)
            }
            let mutable should_lower_template_literal = p.options.unsupported_js_features.has(compat::TEMPLATE_LITERAL)
            if tag_this_func != nil {
                should_lower_template_literal = true
            }
            if not should_lower_template_literal and not p.options.unsupported_js_features.has(compat::INLINE_SCRIPT) and (e.tag_or_nil.data != nil) {
                if contains_closing_script_tag(e.head_raw) {
                    should_lower_template_literal = true
                } else {
                    for part_1 in e.parts {
                        if contains_closing_script_tag(part_1.tail_raw) {
                            should_lower_template_literal = true
                            break
                        }
                    }
                }
            }
            if should_lower_template_literal {
                {
                    let (mutable e_1, ok_12) = try_as<&js_ast::ETemplate>(expr.data)
                    if ok_12 {
                        return (p.lower_template_literal(expr.loc, e_1, tag_this_func, tag_wrap_func), ExprOut {})
                    }
                }
            }
        }
        &js_ast::EBinary as e => {
            let mutable v = BinaryExprVisitor { e: e, loc: expr.loc, in: in }
            let stack_bottom = p.binary_expr_stack.length()
            loop {
                {
                    let result_1 = v.check_and_prepare(p)
                    if result_1.data != nil {
                        expr = result_1
                        break
                    }
                }
                let left = v.e.left
                let left_in = v.left_in
                let (left_binary, ok_13) = try_as<&js_ast::EBinary>(left.data)
                if not ok_13 or (left_in.assign_target != js_ast::ASSIGN_TARGET_NONE) {
                    (v.e.left, _) = p.visit_expr_in_out(left, left_in)
                    expr = v.visit_right_and_finish(p)
                    break
                }
                p.binary_expr_stack = p.binary_expr_stack.appending(v)
                v = BinaryExprVisitor { e: left_binary, loc: left.loc, in: left_in }
            }
            loop {
                let n = p.binary_expr_stack.length() - 1
                if n < stack_bottom {
                    break
                }
                let mutable v_1 = p.binary_expr_stack[n]
                p.binary_expr_stack = p.binary_expr_stack[..<n]
                v_1.e.left = expr
                expr = v_1.visit_right_and_finish(p)
            }
            return (expr, ExprOut {})
        }
        &js_ast::EDot as e => {
            let is_delete_target_3 = e == p.delete_target
            let is_call_target_3 = e == p.call_target
            let is_template_tag = e == p.template_tag
            {
                let (defines_1, ok_14) = p.options.defines.dot_defines[e.name]
                if ok_14 {
                    for define_1 in defines_1 {
                        if p.is_dot_or_index_define_match(expr, define_1.parts) {
                            if define_1.data.define_expr != nil {
                                let new_2 = p.instantiate_define_expr(expr.loc, *define_1.data.define_expr, IdentifierOpts { assign_target: in.assign_target, is_call_target: is_call_target_3, is_delete_target: is_delete_target_3 })
                                if (in.assign_target == js_ast::ASSIGN_TARGET_NONE) or define_value_can_be_used_in_assign_target(new_2.data) {
                                    return (new_2, ExprOut {})
                                } else {
                                    let mutable r_8 = logger::Range { loc: expr.loc, len: js_lexer::range_of_identifier(p.source, e.name_loc).end() - expr.loc.start }
                                    p.log_assign_to_define(r_8, "", expr)
                                }
                            }
                            if define_1.data.can_be_removed_if_unused {
                                e.can_be_removed_if_unused = true
                            }
                            if define_1.data.call_can_be_unwrapped_if_unused and not p.options.ignore_dce_annotations {
                                e.call_can_be_unwrapped_if_unused = true
                            }
                            break
                        }
                    }
                }
            }
            {
                let (names_1, ok_15) = p.injected_dot_names[e.name]
                if ok_15 {
                    for name_3 in names_1 {
                        if p.is_dot_or_index_define_match(expr, name_3.parts) {
                            return (p.instantiate_inject_dot_name(expr.loc, name_3, in.assign_target), ExprOut {})
                        }
                    }
                }
            }
            if is_call_target_3 and (p.then_catch_chain.next_target == e) {
                if e.name == "catch" {
                    p.then_catch_chain = ThenCatchChain { next_target: e.target.data, has_catch: true, catch_loc: e.name_loc }
                } else if e.name == "then" {
                    p.then_catch_chain = ThenCatchChain { next_target: e.target.data, has_catch: p.then_catch_chain.has_catch or p.then_catch_chain.has_multiple_args, catch_loc: p.then_catch_chain.catch_loc }
                }
            }
            p.dot_or_index_target = e.target.data
            let (mutable target_3, mutable out) = p.visit_expr_in_out(e.target, ExprIn { has_chain_parent: e.optional_chain == js_ast::OPTIONAL_CHAIN_CONTINUE })
            e.target = target_3
            if (e.optional_chain == js_ast::OPTIONAL_CHAIN_NONE) and (in.assign_target == js_ast::ASSIGN_TARGET_NONE) and not is_call_target_3 and p.should_lower_super_property_access(e.target) {
                let mutable key = js_ast::Expr { loc: e.name_loc, data: &js_ast::EString { value: helpers::string_to_utf16(e.name) } }
                let mutable value_1 = p.lower_super_property_get(expr.loc, key)
                if is_template_tag {
                    value_1.data = &js_ast::ECall { target: js_ast::Expr { loc: value_1.loc, data: &js_ast::EDot { target: value_1, name: "bind", name_loc: value_1.loc } }, args: ([js_ast::Expr]) { js_ast::Expr { loc: value_1.loc, data: js_ast::e_this_shared } }, kind: js_ast::TARGET_WAS_ORIGINALLY_PROPERTY_ACCESS }
                }
                return (value_1, ExprOut {})
            }
            let contains_optional_chain = e.optional_chain != js_ast::OPTIONAL_CHAIN_NONE
            if contains_optional_chain and not in.has_chain_parent {
                return p.lower_optional_chain(expr, in, out)
            }
            out = ExprOut { child_contains_optional_chain: contains_optional_chain, method_call_must_be_replaced_with_undefined: out.method_call_must_be_replaced_with_undefined, this_arg_func: out.this_arg_func, this_arg_wrap_func: out.this_arg_wrap_func }
            if not in.has_chain_parent {
                out.this_arg_func = nil
                out.this_arg_wrap_func = nil
            }
            if e.optional_chain == js_ast::OPTIONAL_CHAIN_NONE {
                {
                    let (mutable value_2, ok_16) = p.maybe_rewrite_property_access(expr.loc, in.assign_target, is_delete_target_3, e.target, e.name, e.name_loc, is_call_target_3, is_template_tag, false)
                    if ok_16 {
                        return (value_2, out)
                    }
                }
            }
            return (js_ast::Expr { loc: expr.loc, data: e }, out)
        }
        &js_ast::EIndex as e => {
            let is_call_target_4 = e == p.call_target
            let is_template_tag_1 = e == p.template_tag
            let is_delete_target_4 = e == p.delete_target
            {
                let (str_2, ok_17) = try_as<&js_ast::EString>(e.index.data)
                if ok_17 {
                    {
                        let (defines_2, ok_18) = p.options.defines.dot_defines[helpers::utf16_to_string(str_2.value)]
                        if ok_18 {
                            for define_2 in defines_2 {
                                if p.is_dot_or_index_define_match(expr, define_2.parts) {
                                    if define_2.data.define_expr != nil {
                                        let new_3 = p.instantiate_define_expr(expr.loc, *define_2.data.define_expr, IdentifierOpts { assign_target: in.assign_target, is_call_target: is_call_target_4, is_delete_target: is_delete_target_4 })
                                        if (in.assign_target == js_ast::ASSIGN_TARGET_NONE) or define_value_can_be_used_in_assign_target(new_3.data) {
                                            return (new_3, ExprOut {})
                                        } else {
                                            let mutable r_9 = logger::Range { loc: expr.loc }
                                            let after_index = logger::Loc { start: p.source.range_of_string(e.index.loc).end() }
                                            {
                                                let close_bracket = p.source.range_of_operator_after(after_index, "]")
                                                if close_bracket.len > 0 {
                                                    r_9.len = close_bracket.end() - r_9.loc.start
                                                }
                                            }
                                            p.log_assign_to_define(r_9, "", expr)
                                        }
                                    }
                                    if define_2.data.can_be_removed_if_unused {
                                        e.can_be_removed_if_unused = true
                                    }
                                    if define_2.data.call_can_be_unwrapped_if_unused and not p.options.ignore_dce_annotations {
                                        e.call_can_be_unwrapped_if_unused = true
                                    }
                                    break
                                }
                            }
                        }
                    }
                }
            }
            if p.options.minify_syntax {
                {
                    let (str_3, ok_19) = try_as<&js_ast::EString>(e.index.data)
                    if ok_19 and js_ast::is_identifier_utf16(str_3.value) {
                        let dot = p.dot_or_mangled_prop_parse(e.target, js_lexer::MaybeSubstring { string: helpers::utf16_to_string(str_3.value) }, e.index.loc, e.optional_chain, WAS_ORIGINALLY_INDEX)
                        if is_call_target_4 {
                            p.call_target = dot
                        }
                        if is_template_tag_1 {
                            p.template_tag = dot
                        }
                        if is_delete_target_4 {
                            p.delete_target = dot
                        }
                        return p.visit_expr_in_out(js_ast::Expr { loc: expr.loc, data: dot }, in)
                    }
                }
            }
            p.dot_or_index_target = e.target.data
            let (mutable target_4, mutable out_1) = p.visit_expr_in_out(e.target, ExprIn { has_chain_parent: e.optional_chain == js_ast::OPTIONAL_CHAIN_CONTINUE })
            e.target = target_4
            when e.index.data is {
                &js_ast::EPrivateIdentifier as index => {
                    let name_4 = p.load_name_from_ref(index.ref)
                    let result_2 = p.find_symbol(e.index.loc, name_4)
                    index.ref = result_2.ref
                    let mutable kind_2 = p.symbols[result_2.ref.inner_index].kind
                    if not kind_2.is_private() {
                        let mutable r_10 = logger::Range { loc: e.index.loc, len: (name_4.length() as int32) }
                        p.log.add_error(&p.tracker, r_10, fmt::sprintf("Private name %q must be declared in an enclosing class", name_4))
                    } else {
                        let mutable r_11: logger::Range = logger::Range {}
                        let mutable text: string = ""
                        if (in.assign_target != js_ast::ASSIGN_TARGET_NONE) and ((kind_2 == js_ast::SYMBOL_PRIVATE_METHOD) or (kind_2 == js_ast::SYMBOL_PRIVATE_STATIC_METHOD)) {
                            r_11 = logger::Range { loc: e.index.loc, len: (name_4.length() as int32) }
                            text = fmt::sprintf("Writing to read-only method %q will throw", name_4)
                        } else if (in.assign_target != js_ast::ASSIGN_TARGET_NONE) and ((kind_2 == js_ast::SYMBOL_PRIVATE_GET) or (kind_2 == js_ast::SYMBOL_PRIVATE_STATIC_GET)) {
                            r_11 = logger::Range { loc: e.index.loc, len: (name_4.length() as int32) }
                            text = fmt::sprintf("Writing to getter-only property %q will throw", name_4)
                        } else if (in.assign_target != js_ast::ASSIGN_TARGET_REPLACE) and ((kind_2 == js_ast::SYMBOL_PRIVATE_SET) or (kind_2 == js_ast::SYMBOL_PRIVATE_STATIC_SET)) {
                            r_11 = logger::Range { loc: e.index.loc, len: (name_4.length() as int32) }
                            text = fmt::sprintf("Reading from setter-only property %q will throw", name_4)
                        }
                        if text != "" {
                            let mutable kind_3 = logger::WARNING
                            if p.suppress_warnings_about_weird_code {
                                kind_3 = logger::DEBUG
                            }
                            p.log.add_id(logger::MSG_ID_JS_PRIVATE_NAME_WILL_THROW, kind_3, &p.tracker, r_11, text)
                        }
                    }
                    if p.private_symbol_needs_to_be_lowered(index) and (e.optional_chain == js_ast::OPTIONAL_CHAIN_NONE) and (in.assign_target == js_ast::ASSIGN_TARGET_NONE) and not is_call_target_4 and not is_template_tag_1 {
                        return (p.lower_private_get(e.target, e.index.loc, index), ExprOut {})
                    }
                }
                &js_ast::EMangledProp as index => {
                    index.ref = p.symbol_for_mangled_prop(p.load_name_from_ref(index.ref))
                }
                _ => {
                    (e.index, _) = p.visit_expr_in_out(e.index, ExprIn { should_mangle_strings_as_props: true })
                }
            }
            if (e.optional_chain == js_ast::OPTIONAL_CHAIN_NONE) and (in.assign_target == js_ast::ASSIGN_TARGET_NONE) and not is_call_target_4 and p.should_lower_super_property_access(e.target) {
                let mutable value_3 = p.lower_super_property_get(expr.loc, e.index)
                if is_template_tag_1 {
                    value_3.data = &js_ast::ECall { target: js_ast::Expr { loc: value_3.loc, data: &js_ast::EDot { target: value_3, name: "bind", name_loc: value_3.loc } }, args: ([js_ast::Expr]) { js_ast::Expr { loc: value_3.loc, data: js_ast::e_this_shared } }, kind: js_ast::TARGET_WAS_ORIGINALLY_PROPERTY_ACCESS }
                }
                return (value_3, ExprOut {})
            }
            let contains_optional_chain_1 = e.optional_chain != js_ast::OPTIONAL_CHAIN_NONE
            if contains_optional_chain_1 and not in.has_chain_parent {
                return p.lower_optional_chain(expr, in, out_1)
            }
            out_1 = ExprOut { child_contains_optional_chain: contains_optional_chain_1, method_call_must_be_replaced_with_undefined: out_1.method_call_must_be_replaced_with_undefined, this_arg_func: out_1.this_arg_func, this_arg_wrap_func: out_1.this_arg_wrap_func }
            if not in.has_chain_parent {
                out_1.this_arg_func = nil
                out_1.this_arg_wrap_func = nil
            }
            {
                let (str_4, ok_20) = try_as<&js_ast::EString>(e.index.data)
                if ok_20 and (e.optional_chain == js_ast::OPTIONAL_CHAIN_NONE) {
                    let prefer_quoted_key = not p.options.minify_syntax
                    {
                        let (mutable value_4, ok_21) = p.maybe_rewrite_property_access(expr.loc, in.assign_target, is_delete_target_4, e.target, helpers::utf16_to_string(str_4.value), e.index.loc, is_call_target_4, is_template_tag_1, prefer_quoted_key)
                        if ok_21 {
                            return (value_4, out_1)
                        }
                    }
                }
            }
            if (p.options.mode == config::MODE_BUNDLE) and ((in.assign_target != js_ast::ASSIGN_TARGET_NONE) or is_delete_target_4) {
                {
                    let (id, ok_22) = try_as<&js_ast::EIdentifier>(e.target.data)
                    if ok_22 and (p.symbols[id.ref.inner_index].kind == js_ast::SYMBOL_IMPORT) {
                        let mutable r_12 = js_lexer::range_of_identifier(p.source, e.target.loc)
                        p.log.add_error_with_notes(&p.tracker, r_12, fmt::sprintf("Cannot assign to property on import %q", p.symbols[id.ref.inner_index].original_name), ([logger::MsgData]) { logger::MsgData { text: "Imports are immutable in JavaScript. " + "To modify the value of this import, you must export a setter function in the " + "imported file and then import and call that function here instead." } })
                    }
                }
            }
            if p.options.minify_syntax {
                {
                    let (str_5, ok_23) = try_as<&js_ast::EString>(e.index.data)
                    if ok_23 {
                        {
                            let (number_value, ok_24) = js_ast::string_to_equivalent_number_value(str_5.value)
                            if ok_24 {
                                e.index.data = &js_ast::ENumber { value: number_value }
                            }
                        }
                    }
                }
            }
            return (js_ast::Expr { loc: expr.loc, data: e }, out_1)
        }
        &js_ast::EUnary as e => {
            when e.op is {
                js_ast::UN_OP_TYPEOF => {
                    (e.value, _) = p.visit_expr_in_out(e.value, ExprIn { assign_target: e.op.unary_assign_target() })
                    {
                        let (typeof, ok_25) = js_ast::typeof_without_side_effects(e.value.data)
                        if ok_25 {
                            return (js_ast::Expr { loc: expr.loc, data: &js_ast::EString { value: helpers::string_to_utf16(typeof) } }, ExprOut {})
                        }
                    }
                }
                js_ast::UN_OP_DELETE => {
                    let mutable super_prop_loc: logger::Loc = logger::Loc {}
                    when e.value.data is {
                        &js_ast::EDot as e2 => {
                            {
                                let (_, ok_26) = try_as<&js_ast::ESuper>(e2.target.data)
                                if ok_26 {
                                    super_prop_loc = e2.target.loc
                                }
                            }
                        }
                        &js_ast::EIndex as e2 => {
                            {
                                let (_, ok_27) = try_as<&js_ast::ESuper>(e2.target.data)
                                if ok_27 {
                                    super_prop_loc = e2.target.loc
                                }
                            }
                        }
                        &js_ast::EIdentifier => {
                            p.mark_strict_mode_feature(DELETE_BARE_NAME, js_lexer::range_of_identifier(p.source, e.value.loc), "")
                        }
                    }
                    if super_prop_loc.start != 0 {
                        let mutable r_13 = js_lexer::range_of_identifier(p.source, super_prop_loc)
                        let mutable text_1 = "Attempting to delete a property of \"super\" will throw a ReferenceError"
                        let mutable kind_4 = logger::WARNING
                        if p.suppress_warnings_about_weird_code {
                            kind_4 = logger::DEBUG
                        }
                        p.log.add_id(logger::MSG_ID_JS_DELETE_SUPER_PROPERTY, kind_4, &p.tracker, r_13, text_1)
                    }
                    p.delete_target = e.value.data
                    let (mutable value_5, mutable out_2) = p.visit_expr_in_out(e.value, ExprIn { has_chain_parent: true })
                    e.value = value_5
                    if out_2.child_contains_optional_chain {
                        return p.lower_optional_chain(expr, in, out_2)
                    }
                }
                _ => {
                    (e.value, _) = p.visit_expr_in_out(e.value, ExprIn { assign_target: e.op.unary_assign_target() })
                    when e.op is {
                        js_ast::UN_OP_NOT => {
                            if p.options.minify_syntax {
                                e.value = js_ast::simplify_boolean_expr(e.value)
                            }
                            {
                                let (boolean_1, side_effects, ok_28) = js_ast::to_boolean_with_side_effects(e.value.data)
                                if ok_28 and (side_effects == js_ast::NO_SIDE_EFFECTS) {
                                    return (js_ast::Expr { loc: expr.loc, data: &js_ast::EBoolean { value: not boolean_1 } }, ExprOut {})
                                }
                            }
                            if p.options.minify_syntax {
                                {
                                    let (result_3, ok_29) = js_ast::maybe_simplify_not(e.value)
                                    if ok_29 {
                                        return (result_3, ExprOut {})
                                    }
                                }
                            }
                        }
                        js_ast::UN_OP_VOID => {
                            if js_ast::expr_can_be_removed_if_unused(e.value, p.is_unbound) {
                                return (js_ast::Expr { loc: expr.loc, data: js_ast::e_undefined_shared }, ExprOut {})
                            }
                        }
                        js_ast::UN_OP_POS => {
                            {
                                let (number, ok_30) = js_ast::to_number_without_side_effects(e.value.data)
                                if ok_30 {
                                    return (js_ast::Expr { loc: expr.loc, data: &js_ast::ENumber { value: number } }, ExprOut {})
                                }
                            }
                        }
                        js_ast::UN_OP_NEG => {
                            {
                                let (number_1, ok_31) = js_ast::to_number_without_side_effects(e.value.data)
                                if ok_31 {
                                    return (js_ast::Expr { loc: expr.loc, data: &js_ast::ENumber { value: -number_1 } }, ExprOut {})
                                }
                            }
                        }
                        js_ast::UN_OP_CPL => {
                            if p.should_fold_type_script_constant_expressions or p.options.minify_syntax {
                                {
                                    let (number_2, ok_32) = js_ast::to_number_without_side_effects(e.value.data)
                                    if ok_32 {
                                        return (js_ast::Expr { loc: expr.loc, data: &js_ast::ENumber { value: ((~js_ast::to_int32(number_2)) as float) } }, ExprOut {})
                                    }
                                }
                            }
                        }
                        js_ast::UN_OP_PRE_DEC | js_ast::UN_OP_PRE_INC | js_ast::UN_OP_POST_DEC | js_ast::UN_OP_POST_INC => {
                            {
                                let (mutable target_5, loc_1, private__1) = p.extract_private_index(e.value)
                                if private__1 != nil {
                                    return (p.lower_private_set_un_op(target_5, loc_1, private__1, e.op), ExprOut {})
                                }
                            }
                            {
                                let mutable property_3 = p.extract_super_property(e.value)
                                if property_3.data != nil {
                                    e.value = p.call_super_property_wrapper(expr.loc, property_3)
                                }
                            }
                        }
                    }
                }
            }
            if p.options.minify_syntax and (e.op != js_ast::UN_OP_DELETE) and (e.op != js_ast::UN_OP_TYPEOF) {
                {
                    let (comma, ok_33) = try_as<&js_ast::EBinary>(e.value.data)
                    if ok_33 and (comma.op == js_ast::BIN_OP_COMMA) {
                        return (js_ast::join_with_comma(comma.left, js_ast::Expr { loc: comma.right.loc, data: &js_ast::EUnary { op: e.op, value: comma.right } }), ExprOut {})
                    }
                }
            }
        }
        &js_ast::EIf as e => {
            e.test = p.visit_expr(e.test)
            if p.options.minify_syntax {
                e.test = js_ast::simplify_boolean_expr(e.test)
            }
            let child_in = ExprIn { should_mangle_strings_as_props: in.should_mangle_strings_as_props }
            {
                let (boolean_2, side_effects_1, ok_34) = js_ast::to_boolean_with_side_effects(e.test.data)
                if not ok_34 {
                    (e.yes, _) = p.visit_expr_in_out(e.yes, child_in)
                    (e.no, _) = p.visit_expr_in_out(e.no, child_in)
                } else {
                    if boolean_2 {
                        (e.yes, _) = p.visit_expr_in_out(e.yes, child_in)
                        let old = p.is_control_flow_dead
                        p.is_control_flow_dead = true
                        (e.no, _) = p.visit_expr_in_out(e.no, child_in)
                        p.is_control_flow_dead = old
                        if p.options.minify_syntax {
                            if side_effects_1 == js_ast::COULD_HAVE_SIDE_EFFECTS {
                                return (js_ast::join_with_comma(js_ast::simplify_unused_expr(e.test, p.options.unsupported_js_features, p.is_unbound), e.yes), ExprOut {})
                            }
                            return (e.yes, ExprOut {})
                        }
                    } else {
                        let old_1 = p.is_control_flow_dead
                        p.is_control_flow_dead = true
                        (e.yes, _) = p.visit_expr_in_out(e.yes, child_in)
                        p.is_control_flow_dead = old_1
                        (e.no, _) = p.visit_expr_in_out(e.no, child_in)
                        if p.options.minify_syntax {
                            if side_effects_1 == js_ast::COULD_HAVE_SIDE_EFFECTS {
                                return (js_ast::join_with_comma(js_ast::simplify_unused_expr(e.test, p.options.unsupported_js_features, p.is_unbound), e.no), ExprOut {})
                            }
                            return (e.no, ExprOut {})
                        }
                    }
                }
            }
            if p.options.minify_syntax {
                return (js_ast::mangle_if_expr(expr.loc, e, p.options.unsupported_js_features, p.is_unbound), ExprOut {})
            }
        }
        &js_ast::EAwait as e => {
            if p.fn_or_arrow_data_visit.is_outside_fn_or_arrow {
                if p.is_control_flow_dead and (p.options.unsupported_js_features.has(compat::TOP_LEVEL_AWAIT) or not p.options.output_format.keep_esm_import_export_syntax()) {
                    return p.visit_expr_in_out(e.value, in)
                } else {
                    p.live_top_level_await_keyword = logger::Range { loc: expr.loc, len: 5 }
                    p.mark_syntax_feature(compat::TOP_LEVEL_AWAIT, logger::Range { loc: expr.loc, len: 5 })
                }
            }
            p.await_target = e.value.data
            e.value = p.visit_expr(e.value)
            if p.options.unsupported_js_features.has(compat::ASYNC_AWAIT) {
                return (js_ast::Expr { loc: expr.loc, data: &js_ast::EYield { value_or_nil: e.value } }, ExprOut {})
            }
        }
        &js_ast::EYield as e => {
            if e.value_or_nil.data != nil {
                e.value_or_nil = p.visit_expr(e.value_or_nil)
            }
        }
        &js_ast::EArray as e => {
            if in.assign_target != js_ast::ASSIGN_TARGET_NONE {
                if e.comma_after_spread.start != 0 {
                    p.log.add_error(&p.tracker, logger::Range { loc: e.comma_after_spread, len: 1 }, "Unexpected \",\" after rest pattern")
                }
                p.mark_syntax_feature(compat::DESTRUCTURING, logger::Range { loc: expr.loc, len: 1 })
            }
            let mutable has_spread_1 = false
            for (i_3, item) in e.items {
                when item.data is {
                    &js_ast::EMissing => {
                    }
                    &js_ast::ESpread as e2_1 => {
                        (e2_1.value, _) = p.visit_expr_in_out(e2_1.value, ExprIn { assign_target: in.assign_target })
                        has_spread_1 = true
                    }
                    &js_ast::EBinary as e2_1 => {
                        if (in.assign_target != js_ast::ASSIGN_TARGET_NONE) and (e2_1.op == js_ast::BIN_OP_ASSIGN) {
                            let was_anonymous_named_expr = p.is_anonymous_named_expr(e2_1.right)
                            (e2_1.left, _) = p.visit_expr_in_out(e2_1.left, ExprIn { assign_target: js_ast::ASSIGN_TARGET_REPLACE })
                            e2_1.right = p.visit_expr(e2_1.right)
                            {
                                let (id_1, ok_35) = try_as<&js_ast::EIdentifier>(e2_1.left.data)
                                if ok_35 {
                                    e2_1.right = p.maybe_keep_expr_symbol_name(e2_1.right, p.symbols[id_1.ref.inner_index].original_name, was_anonymous_named_expr)
                                }
                            }
                        } else {
                            (item, _) = p.visit_expr_in_out(item, ExprIn { assign_target: in.assign_target })
                        }
                    }
                    _ => {
                        (item, _) = p.visit_expr_in_out(item, ExprIn { assign_target: in.assign_target })
                    }
                }
                e.items[i_3] = item
            }
            if p.options.minify_syntax and has_spread_1 and (in.assign_target == js_ast::ASSIGN_TARGET_NONE) {
                e.items = js_ast::inline_spreads_of_array_literals(e.items)
            }
        }
        &js_ast::EObject as e => {
            if in.assign_target != js_ast::ASSIGN_TARGET_NONE {
                if e.comma_after_spread.start != 0 {
                    p.log.add_error(&p.tracker, logger::Range { loc: e.comma_after_spread, len: 1 }, "Unexpected \",\" after rest pattern")
                }
                p.mark_syntax_feature(compat::DESTRUCTURING, logger::Range { loc: expr.loc, len: 1 })
            }
            let mutable has_spread_2 = false
            let mutable proto_range = logger::Range {}
            let mutable class_name_ref = js_ast::invalid_ref
            for i_4 in 0..<e.properties.length() {
                let mutable property_4 = &e.properties[i_4]
                if property_4.kind != js_ast::PROPERTY_SPREAD {
                    let mutable key_1 = property_4.key
                    {
                        let (mutable mangled_1, ok_36) = try_as<&js_ast::EMangledProp>(key_1.data)
                        if ok_36 {
                            mangled_1.ref = p.symbol_for_mangled_prop(p.load_name_from_ref(mangled_1.ref))
                        } else {
                            (key_1, _) = p.visit_expr_in_out(property_4.key, ExprIn { should_mangle_strings_as_props: true })
                            property_4.key = key_1
                        }
                    }
                    if not property_4.flags.has(js_ast::PROPERTY_IS_COMPUTED) and not property_4.flags.has(js_ast::PROPERTY_WAS_SHORTHAND) and not property_4.flags.has(js_ast::PROPERTY_IS_METHOD) and (in.assign_target == js_ast::ASSIGN_TARGET_NONE) {
                        {
                            let (str_6, ok_37) = try_as<&js_ast::EString>(key_1.data)
                            if ok_37 and helpers::utf16_equals_string(str_6.value, "__proto__") {
                                let mutable r_14 = js_lexer::range_of_identifier(p.source, key_1.loc)
                                if proto_range.len > 0 {
                                    p.log.add_error_with_notes(&p.tracker, r_14, "Cannot specify the \"__proto__\" property more than once per object", ([logger::MsgData]) { p.tracker.msg_data(proto_range, "The earlier \"__proto__\" property is here:") })
                                } else {
                                    proto_range = r_14
                                }
                            }
                        }
                    }
                    if p.options.minify_syntax and property_4.flags.has(js_ast::PROPERTY_IS_COMPUTED) {
                        {
                            let (str_7, ok_38) = try_as<&js_ast::EString>(key_1.data)
                            if ok_38 and js_ast::is_identifier_utf16(str_7.value) and not helpers::utf16_equals_string(str_7.value, "__proto__") {
                                property_4.flags &= ~js_ast::PROPERTY_IS_COMPUTED
                            }
                        }
                    }
                } else {
                    has_spread_2 = true
                }
                if (in.assign_target != js_ast::ASSIGN_TARGET_NONE) and (property_4.initializer_or_nil.data == nil) and (property_4.value_or_nil.data != nil) {
                    {
                        let (binary, ok_39) = try_as<&js_ast::EBinary>(property_4.value_or_nil.data)
                        if ok_39 and (binary.op == js_ast::BIN_OP_ASSIGN) {
                            property_4.initializer_or_nil = binary.right
                            property_4.value_or_nil = binary.left
                        }
                    }
                }
                if property_4.value_or_nil.data != nil {
                    let old_is_in_static_class_context = p.fn_only_data_visit.is_in_static_class_context
                    let old_class_name_ref = p.fn_only_data_visit.class_name_ref
                    if property_4.flags.has(js_ast::PROPERTY_IS_METHOD) and p.options.unsupported_js_features.has(compat::ASYNC_AWAIT) {
                        {
                            let (fn, ok_40) = try_as<&js_ast::EFunction>(property_4.value_or_nil.data)
                            if ok_40 and fn.fn.is_async {
                                if class_name_ref == js_ast::invalid_ref {
                                    class_name_ref = p.generate_temp_ref(TEMP_REF_NEEDS_DECLARE_MAY_BE_CAPTURED_INSIDE_LOOP, "")
                                }
                                p.prop_method_value = property_4.value_or_nil.data
                                p.fn_only_data_visit.is_in_static_class_context = true
                                p.fn_only_data_visit.class_name_ref = &class_name_ref
                            }
                        }
                    }
                    (property_4.value_or_nil, _) = p.visit_expr_in_out(property_4.value_or_nil, ExprIn { assign_target: in.assign_target })
                    p.fn_only_data_visit.class_name_ref = old_class_name_ref
                    p.fn_only_data_visit.is_in_static_class_context = old_is_in_static_class_context
                }
                if property_4.initializer_or_nil.data != nil {
                    let was_anonymous_named_expr_1 = p.is_anonymous_named_expr(property_4.initializer_or_nil)
                    property_4.initializer_or_nil = p.visit_expr(property_4.initializer_or_nil)
                    if property_4.value_or_nil.data != nil {
                        {
                            let (id_2, ok_41) = try_as<&js_ast::EIdentifier>(property_4.value_or_nil.data)
                            if ok_41 {
                                property_4.initializer_or_nil = p.maybe_keep_expr_symbol_name(property_4.initializer_or_nil, p.symbols[id_2.ref.inner_index].original_name, was_anonymous_named_expr_1)
                            }
                        }
                    }
                }
                if p.options.minify_syntax {
                    {
                        let (str_8, ok_42) = try_as<&js_ast::EString>(property_4.key.data)
                        if ok_42 {
                            {
                                let (number_value_1, ok_43) = js_ast::string_to_equivalent_number_value(str_8.value)
                                if ok_43 and (number_value_1 >= 0) {
                                    property_4.key.data = &js_ast::ENumber { value: number_value_1 }
                                }
                            }
                        }
                    }
                }
            }
            if (e.properties.length() > 1) and not p.suppress_warnings_about_weird_code {
                type KeyKind = uint8
                struct ExistingKey {
                    loc: logger::Loc,
                    kind: KeyKind,
                }
                const KEY_MISSING: KeyKind = 0
                const KEY_NORMAL: KeyKind = 1
                const KEY_GET: KeyKind = 2
                const KEY_SET: KeyKind = 3
                const KEY_GET_AND_SET: KeyKind = 4
                let mutable keys = ({string: ExistingKey})::new()
                for property_5 in e.properties {
                    if property_5.kind != js_ast::PROPERTY_SPREAD {
                        {
                            let (str_9, ok_44) = try_as<&js_ast::EString>(property_5.key.data)
                            if ok_44 {
                                let mutable key_2 = helpers::utf16_to_string(str_9.value)
                                let prev_key = keys[key_2]
                                let mutable next_key = ExistingKey { kind: KEY_NORMAL, loc: property_5.key.loc }
                                if property_5.kind == js_ast::PROPERTY_GET {
                                    next_key.kind = KEY_GET
                                } else if property_5.kind == js_ast::PROPERTY_SET {
                                    next_key.kind = KEY_SET
                                }
                                if (prev_key.kind != KEY_MISSING) and (key_2 != "__proto__") {
                                    if ((prev_key.kind == KEY_GET) and (next_key.kind == KEY_SET)) or ((prev_key.kind == KEY_SET) and (next_key.kind == KEY_GET)) {
                                        next_key.kind = KEY_GET_AND_SET
                                    } else {
                                        let mutable r_15 = js_lexer::range_of_identifier(p.source, property_5.key.loc)
                                        p.log.add_id_with_notes(logger::MSG_ID_JS_DUPLICATE_OBJECT_KEY, logger::WARNING, &p.tracker, r_15, fmt::sprintf("Duplicate key %q in object literal", key_2), ([logger::MsgData]) { p.tracker.msg_data(js_lexer::range_of_identifier(p.source, prev_key.loc), fmt::sprintf("The original key %q is here:", key_2)) })
                                    }
                                }
                                keys[key_2] = next_key
                            }
                        }
                    }
                }
            }
            if in.assign_target == js_ast::ASSIGN_TARGET_NONE {
                if p.options.minify_syntax and has_spread_2 {
                    e.properties = js_ast::mangle_object_spread(e.properties)
                }
                let mutable value_6 = p.lower_object_spread(expr.loc, e)
                if (class_name_ref != js_ast::invalid_ref) and (p.symbols[class_name_ref.inner_index].use_count_estimate > 0) {
                    p.record_usage(class_name_ref)
                    value_6 = js_ast::assign(js_ast::Expr { loc: expr.loc, data: &js_ast::EIdentifier { ref: class_name_ref } }, value_6)
                }
                return (value_6, ExprOut {})
            }
        }
        &js_ast::EImportCall as e => {
            let is_await_target = e == p.await_target
            let is_then_catch_target = (e == p.then_catch_chain.next_target) and p.then_catch_chain.has_catch
            e.expr = p.visit_expr(e.expr)
            let mutable assertions: &ast::ImportAssertions = nil
            let mutable flags_1: ast::ImportRecordFlags = 0
            if e.options_or_nil.data != nil {
                e.options_or_nil = p.visit_expr(e.options_or_nil)
                let mutable why = "the second argument was not an object literal"
                let mutable why_loc = e.options_or_nil.loc
                {
                    let (object, ok_45) = try_as<&js_ast::EObject>(e.options_or_nil.data)
                    if ok_45 {
                        if object.properties.length() == 1 {
                            {
                                let prop = object.properties[0]
                                if (prop.kind == js_ast::PROPERTY_NORMAL) and not prop.flags.has(js_ast::PROPERTY_IS_COMPUTED) and not prop.flags.has(js_ast::PROPERTY_IS_METHOD) {
                                    {
                                        let (str_10, ok_46) = try_as<&js_ast::EString>(prop.key.data)
                                        if ok_46 and helpers::utf16_equals_string(str_10.value, "assert") {
                                            {
                                                let (mutable value_7, ok_47) = try_as<&js_ast::EObject>(prop.value_or_nil.data)
                                                if ok_47 {
                                                    let mutable entries = ([ast::AssertEntry])::with_length(0)
                                                    for p_1 in value_7.properties {
                                                        if (p_1.kind == js_ast::PROPERTY_NORMAL) and not p_1.flags.has(js_ast::PROPERTY_IS_COMPUTED) and not p_1.flags.has(js_ast::PROPERTY_IS_METHOD) {
                                                            {
                                                                let (mutable key_3, ok_48) = try_as<&js_ast::EString>(p_1.key.data)
                                                                if ok_48 {
                                                                    {
                                                                        let (mutable value_8, ok_49) = try_as<&js_ast::EString>(p_1.value_or_nil.data)
                                                                        if ok_49 {
                                                                            entries = entries.appending(ast::AssertEntry { key: key_3.value, key_loc: p_1.key.loc, value: value_8.value, value_loc: p_1.value_or_nil.loc, prefer_quoted_key: p_1.flags.has(js_ast::PROPERTY_PREFER_QUOTED_KEY) })
                                                                            if helpers::utf16_equals_string(key_3.value, "type") and helpers::utf16_equals_string(value_8.value, "json") {
                                                                                flags_1 |= ast::ASSERT_TYPE_JSON
                                                                            }
                                                                            continue
                                                                        } else {
                                                                            why = fmt::sprintf("the value for the property %q was not a string literal", helpers::utf16_to_string(key_3.value))
                                                                            why_loc = p_1.value_or_nil.loc
                                                                        }
                                                                    }
                                                                } else {
                                                                    why = "this property was not a string literal"
                                                                    why_loc = p_1.key.loc
                                                                }
                                                            }
                                                        } else {
                                                            why = "this property was invalid"
                                                            why_loc = p_1.key.loc
                                                        }
                                                        entries = nil
                                                        break
                                                    }
                                                    if entries != nil {
                                                        assertions = &ast::ImportAssertions { entries: entries, assert_loc: prop.key.loc, inner_open_brace_loc: prop.value_or_nil.loc, inner_close_brace_loc: value_7.close_brace_loc, outer_open_brace_loc: e.options_or_nil.loc, outer_close_brace_loc: object.close_brace_loc }
                                                        why = ""
                                                    }
                                                } else {
                                                    why = "the value for \"assert\" was not an object literal"
                                                    why_loc = prop.value_or_nil.loc
                                                }
                                            }
                                        } else {
                                            why = "this property was not called \"assert\""
                                            why_loc = prop.key.loc
                                        }
                                    }
                                } else {
                                    why = "this property was invalid"
                                    why_loc = prop.key.loc
                                }
                            }
                        } else {
                            why = "the second argument was not an object literal with a single property called \"assert\""
                            why_loc = e.options_or_nil.loc
                        }
                    }
                }
                if why != "" {
                    if p.options.mode == config::MODE_BUNDLE {
                        let mutable text_2 = "This \"import()\" was not recognized because " + why
                        let mutable kind_5 = logger::WARNING
                        if p.suppress_warnings_about_weird_code {
                            kind_5 = logger::DEBUG
                        }
                        p.log.add_id(logger::MSG_ID_JS_UNSUPPORTED_DYNAMIC_IMPORT, kind_5, &p.tracker, logger::Range { loc: why_loc }, text_2)
                    }
                    if p.options.unsupported_js_features.has(compat::IMPORT_ASSERTIONS) {
                        if js_ast::expr_can_be_removed_if_unused(e.options_or_nil, p.is_unbound) {
                            e.options_or_nil = js_ast::Expr {}
                        } else {
                            p.mark_syntax_feature(compat::IMPORT_ASSERTIONS, logger::Range { loc: e.options_or_nil.loc })
                        }
                    }
                    break
                }
            }
            return (p.maybe_transpose_if_expr_chain(e.expr, function(arg: js_ast::Expr) -> js_ast::Expr {
                {
                    let (str_11, ok_50) = try_as<&js_ast::EString>(arg.data)
                    if ok_50 {
                        if p.is_control_flow_dead {
                            return js_ast::Expr { loc: arg.loc, data: js_ast::e_null_shared }
                        }
                        let import_record_index = p.add_import_record(ast::IMPORT_DYNAMIC, arg.loc, helpers::utf16_to_string(str_11.value), assertions, flags_1)
                        if is_await_target and (p.fn_or_arrow_data_visit.try_body_count != 0) {
                            let mutable record = &p.import_records[import_record_index]
                            record.flags |= ast::HANDLES_IMPORT_ERRORS
                            record.error_handler_loc = p.fn_or_arrow_data_visit.try_catch_loc
                        } else if is_then_catch_target {
                            let mutable record_1 = &p.import_records[import_record_index]
                            record_1.flags |= ast::HANDLES_IMPORT_ERRORS
                            record_1.error_handler_loc = p.then_catch_chain.catch_loc
                        }
                        p.import_records_for_current_part = p.import_records_for_current_part.appending(import_record_index)
                        return js_ast::Expr { loc: expr.loc, data: &js_ast::EImportString { import_record_index: import_record_index, close_paren_loc: e.close_paren_loc } }
                    }
                }
                let r_16 = js_lexer::range_of_identifier(p.source, expr.loc)
                p.log.add_id(logger::MSG_ID_JS_UNSUPPORTED_DYNAMIC_IMPORT, logger::DEBUG, &p.tracker, r_16, "This \"import\" expression will not be bundled because the argument is not a string literal")
                if p.options.unsupported_js_features.has(compat::DYNAMIC_IMPORT) {
                    let mutable then: js_ast::Expr = js_ast::Expr {}
                    let value_9 = p.call_runtime(arg.loc, "__toESM", ([js_ast::Expr]) { js_ast::Expr { loc: expr.loc, data: &js_ast::ECall { target: p.value_to_substitute_for_require(expr.loc), args: ([js_ast::Expr]) { arg }, close_paren_loc: e.close_paren_loc } } })
                    let body = js_ast::FnBody { loc: expr.loc, block: js_ast::SBlock { stmts: ([js_ast::Stmt]) { js_ast::Stmt { loc: expr.loc, data: &js_ast::SReturn { value_or_nil: value_9 } } } } }
                    if p.options.unsupported_js_features.has(compat::ARROW) {
                        then = js_ast::Expr { loc: expr.loc, data: &js_ast::EFunction { fn: js_ast::Fn { body: body } } }
                    } else {
                        then = js_ast::Expr { loc: expr.loc, data: &js_ast::EArrow { body: body, prefer_expr: true } }
                    }
                    return js_ast::Expr { loc: expr.loc, data: &js_ast::ECall { target: js_ast::Expr { loc: expr.loc, data: &js_ast::EDot { target: js_ast::Expr { loc: expr.loc, data: &js_ast::ECall { target: js_ast::Expr { loc: expr.loc, data: &js_ast::EDot { target: js_ast::Expr { loc: expr.loc, data: &js_ast::EIdentifier { ref: p.make_promise_ref() } }, name: "resolve", name_loc: expr.loc } }, kind: js_ast::TARGET_WAS_ORIGINALLY_PROPERTY_ACCESS } }, name: "then", name_loc: expr.loc } }, args: ([js_ast::Expr]) { then }, kind: js_ast::TARGET_WAS_ORIGINALLY_PROPERTY_ACCESS } }
                }
                return js_ast::Expr { loc: expr.loc, data: &js_ast::EImportCall { expr: arg, options_or_nil: e.options_or_nil, close_paren_loc: e.close_paren_loc } }
            }), ExprOut {})
        }
        &js_ast::ECall as e => {
            p.call_target = e.target.data
            p.then_catch_chain = ThenCatchChain { next_target: e.target.data, has_multiple_args: e.args.length() >= 2, has_catch: (p.then_catch_chain.next_target == e) and p.then_catch_chain.has_catch, catch_loc: p.then_catch_chain.catch_loc }
            if p.then_catch_chain.has_multiple_args {
                p.then_catch_chain.catch_loc = e.args[1].loc
            }
            let mutable could_be_require_resolve = false
            let mutable could_be_object_create = false
            if e.args.length() == 1 {
                {
                    let (dot_1, ok_51) = try_as<&js_ast::EDot>(e.target.data)
                    if ok_51 and (dot_1.optional_chain == js_ast::OPTIONAL_CHAIN_NONE) {
                        if (p.options.mode != config::MODE_PASS_THROUGH) and (dot_1.name == "resolve") {
                            could_be_require_resolve = true
                        } else if dot_1.name == "create" {
                            could_be_object_create = true
                        }
                    }
                }
            }
            let mutable was_identifier_before_visit = false
            let mutable is_parenthesized_optional_chain = false
            when e.target.data is {
                &js_ast::EIdentifier => {
                    was_identifier_before_visit = true
                }
                &js_ast::EDot as e2_2 => {
                    is_parenthesized_optional_chain = (e.optional_chain == js_ast::OPTIONAL_CHAIN_NONE) and (e2_2.optional_chain != js_ast::OPTIONAL_CHAIN_NONE)
                }
                &js_ast::EIndex as e2_2 => {
                    is_parenthesized_optional_chain = (e.optional_chain == js_ast::OPTIONAL_CHAIN_NONE) and (e2_2.optional_chain != js_ast::OPTIONAL_CHAIN_NONE)
                }
            }
            let (mutable target_6, mutable out_3) = p.visit_expr_in_out(e.target, ExprIn { has_chain_parent: e.optional_chain == js_ast::OPTIONAL_CHAIN_CONTINUE, store_this_arg_for_parent_optional_chain: (e.optional_chain == js_ast::OPTIONAL_CHAIN_START) or is_parenthesized_optional_chain })
            e.target = target_6
            p.warn_about_import_namespace_call(e.target, EXPR_KIND_CALL)
            let mutable has_spread_3 = false
            let old_is_control_flow_dead = p.is_control_flow_dead
            if out_3.method_call_must_be_replaced_with_undefined {
                if js_ast::is_property_access(e.target) {
                    p.is_control_flow_dead = true
                } else {
                    out_3.method_call_must_be_replaced_with_undefined = false
                }
            }
            for (i_5, arg_1) in e.args {
                arg_1 = p.visit_expr(arg_1)
                {
                    let (_, ok_52) = try_as<&js_ast::ESpread>(arg_1.data)
                    if ok_52 {
                        has_spread_3 = true
                    }
                }
                e.args[i_5] = arg_1
            }
            if p.options.decode_hydrate_runtime_state_yarn_pn_p {
                {
                    let (id_3, ok_53) = try_as<&js_ast::EIdentifier>(e.target.data)
                    if ok_53 and (p.symbols[id_3.ref.inner_index].original_name == "hydrateRuntimeState") and (e.args.length() >= 1) {
                        when e.args[0].data is {
                            &js_ast::EObject => {
                                {
                                    let mutable arg_3 = e.args[0]
                                    if is_valid_json(arg_3) {
                                        p.manifest_for_yarn_pn_p = arg_3
                                    }
                                }
                            }
                            &js_ast::ECall as arg_2 => {
                                if arg_2.args.length() == 1 {
                                    {
                                        let (dot_2, ok_54) = try_as<&js_ast::EDot>(arg_2.target.data)
                                        if ok_54 and (dot_2.name == "parse") {
                                            {
                                                let (id_4, ok_55) = try_as<&js_ast::EIdentifier>(dot_2.target.data)
                                                if ok_55 {
                                                    {
                                                        let symbol = &p.symbols[id_4.ref.inner_index]
                                                        if (symbol.kind == js_ast::SYMBOL_UNBOUND) and (symbol.original_name == "JSON") {
                                                            let mutable arg_4 = arg_2.args[0]
                                                            when arg_4.data is {
                                                                &js_ast::EString as a => {
                                                                    let source = logger::Source { key_path: p.source.key_path, contents: helpers::utf16_to_string(a.value) }
                                                                    let string_in_js_table = logger::generate_string_in_js_table(p.source.contents, arg_4.loc, source.contents)
                                                                    let log = logger::new_string_in_js_log(p.log, &p.tracker, string_in_js_table)
                                                                    (p.manifest_for_yarn_pn_p, _) = parse_json(log, source, JSONOptions {})
                                                                    remap_expr_locs_in_json(&p.manifest_for_yarn_pn_p, string_in_js_table)
                                                                }
                                                                &js_ast::EIdentifier as a => {
                                                                    {
                                                                        let (data_1, ok_56) = p.string_locals_for_yarn_pn_p[a.ref]
                                                                        if ok_56 {
                                                                            let source_1 = logger::Source { key_path: p.source.key_path, contents: helpers::utf16_to_string(data_1.value) }
                                                                            let string_in_js_table_1 = logger::generate_string_in_js_table(p.source.contents, data_1.loc, source_1.contents)
                                                                            let log_1 = logger::new_string_in_js_log(p.log, &p.tracker, string_in_js_table_1)
                                                                            (p.manifest_for_yarn_pn_p, _) = parse_json(log_1, source_1, JSONOptions {})
                                                                            remap_expr_locs_in_json(&p.manifest_for_yarn_pn_p, string_in_js_table_1)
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
                        }
                    }
                }
            }
            if out_3.method_call_must_be_replaced_with_undefined {
                p.is_control_flow_dead = old_is_control_flow_dead
                return (js_ast::Expr { loc: expr.loc, data: js_ast::e_undefined_shared }, ExprOut {})
            }
            if p.options.minify_syntax and has_spread_3 {
                e.args = js_ast::inline_spreads_of_array_literals(e.args)
            }
            when target_6.data is {
                &js_ast::EImportIdentifier as t => {
                    if p.options.minify_syntax and not p.is_control_flow_dead {
                        p.convert_symbol_use_to_call(t.ref, (e.args.length() == 1) and not has_spread_3)
                    }
                }
                &js_ast::EIdentifier as t => {
                    if was_identifier_before_visit and (e.optional_chain == js_ast::OPTIONAL_CHAIN_NONE) {
                        {
                            let symbol_1 = p.symbols[t.ref.inner_index]
                            if symbol_1.original_name == "eval" {
                                e.kind = js_ast::DIRECT_EVAL
                                if (p.options.mode == config::MODE_BUNDLE) and not p.is_file_considered_to_have_esm_exports {
                                    p.record_usage(p.module_ref)
                                    p.record_usage(p.exports_ref)
                                }
                                {
                                    let mutable s = p.current_scope
                                    while s != nil {
                                        s.contains_direct_eval = true
                                        s = s.parent
                                    }
                                }
                                let mutable text_3 = "Using direct eval with a bundler is not recommended and may cause problems"
                                let mutable kind_6 = logger::DEBUG
                                if (p.options.mode == config::MODE_BUNDLE) and p.is_file_considered_esm and not p.suppress_warnings_about_weird_code {
                                    kind_6 = logger::WARNING
                                }
                                p.log.add_id_with_notes(logger::MSG_ID_JS_DIRECT_EVAL, kind_6, &p.tracker, js_lexer::range_of_identifier(p.source, e.target.loc), text_3, ([logger::MsgData]) { logger::MsgData { text: "You can read more about direct eval and bundling here: https://esbuild.github.io/link/direct-eval" } })
                            }
                        }
                    }
                    if p.options.minify_syntax and t.can_be_removed_if_unused and (e.args.length() <= 1) and not has_spread_3 {
                        {
                            let symbol_2 = &p.symbols[t.ref.inner_index]
                            if symbol_2.kind == js_ast::SYMBOL_UNBOUND {
                                when symbol_2.original_name is {
                                    "Boolean" => {
                                        if e.args.length() == 0 {
                                            return (js_ast::Expr { loc: expr.loc, data: &js_ast::EBoolean { value: false } }, ExprOut {})
                                        } else {
                                            expr.data = &js_ast::EUnary { value: js_ast::simplify_boolean_expr(e.args[0]), op: js_ast::UN_OP_NOT }
                                            return (js_ast::not_(expr), ExprOut {})
                                        }
                                    }
                                    "Number" => {
                                        if e.args.length() == 0 {
                                            return (js_ast::Expr { loc: expr.loc, data: &js_ast::ENumber { value: 0 } }, ExprOut {})
                                        } else {
                                            let mutable arg_5 = e.args[0]
                                            when js_ast::known_primitive_type(arg_5.data) is {
                                                js_ast::PRIMITIVE_NUMBER => {
                                                    return (arg_5, ExprOut {})
                                                }
                                                js_ast::PRIMITIVE_UNDEFINED | js_ast::PRIMITIVE_NULL | js_ast::PRIMITIVE_BOOLEAN | js_ast::PRIMITIVE_STRING => {
                                                    {
                                                        let (number_3, ok_57) = js_ast::to_number_without_side_effects(arg_5.data)
                                                        if ok_57 {
                                                            expr.data = &js_ast::ENumber { value: number_3 }
                                                        } else {
                                                            expr.data = &js_ast::EUnary { value: arg_5, op: js_ast::UN_OP_POS }
                                                        }
                                                    }
                                                    return (expr, ExprOut {})
                                                }
                                            }
                                        }
                                    }
                                    "String" => {
                                        if e.args.length() == 0 {
                                            return (js_ast::Expr { loc: expr.loc, data: &js_ast::EString { value: nil } }, ExprOut {})
                                        } else {
                                            let mutable arg_6 = e.args[0]
                                            when js_ast::known_primitive_type(arg_6.data) is {
                                                js_ast::PRIMITIVE_STRING => {
                                                    return (arg_6, ExprOut {})
                                                }
                                            }
                                        }
                                    }
                                    "BigInt" => {
                                        if e.args.length() == 1 {
                                            let mutable arg_7 = e.args[0]
                                            when js_ast::known_primitive_type(arg_7.data) is {
                                                js_ast::PRIMITIVE_BIG_INT => {
                                                    return (arg_7, ExprOut {})
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                    if t.call_can_be_unwrapped_if_unused {
                        e.can_be_unwrapped_if_unused = true
                    }
                    if p.options.minify_syntax and not p.is_control_flow_dead {
                        p.convert_symbol_use_to_call(t.ref, (e.args.length() == 1) and not has_spread_3)
                    }
                }
                &js_ast::EDot as t => {
                    if could_be_require_resolve and (t.name == "resolve") {
                        {
                            let (id_5, ok_58) = try_as<&js_ast::EIdentifier>(t.target.data)
                            if ok_58 and (id_5.ref == p.require_ref) {
                                p.ignore_usage(p.require_ref)
                                return (p.maybe_transpose_if_expr_chain(e.args[0], function(arg_8: js_ast::Expr) -> js_ast::Expr {
                                    {
                                        let (str_12, ok_59) = try_as<&js_ast::EString>(e.args[0].data)
                                        if ok_59 {
                                            if p.is_control_flow_dead {
                                                return js_ast::Expr { loc: expr.loc, data: js_ast::e_null_shared }
                                            }
                                            let import_record_index_1 = p.add_import_record(ast::IMPORT_REQUIRE_RESOLVE, e.args[0].loc, helpers::utf16_to_string(str_12.value), nil, 0)
                                            if p.fn_or_arrow_data_visit.try_body_count != 0 {
                                                let mutable record_2 = &p.import_records[import_record_index_1]
                                                record_2.flags |= ast::HANDLES_IMPORT_ERRORS
                                                record_2.error_handler_loc = p.fn_or_arrow_data_visit.try_catch_loc
                                            }
                                            p.import_records_for_current_part = p.import_records_for_current_part.appending(import_record_index_1)
                                            return js_ast::Expr { loc: expr.loc, data: &js_ast::ERequireResolveString { import_record_index: import_record_index_1, close_paren_loc: e.close_paren_loc } }
                                        }
                                    }
                                    return js_ast::Expr { loc: expr.loc, data: &js_ast::ECall { target: js_ast::Expr { loc: e.target.loc, data: &js_ast::EDot { target: p.value_to_substitute_for_require(t.target.loc), name: t.name, name_loc: t.name_loc } }, args: ([js_ast::Expr]) { arg_8 }, kind: e.kind, close_paren_loc: e.close_paren_loc } }
                                }), ExprOut {})
                            }
                        }
                    }
                    if could_be_object_create and (t.name == "create") {
                        {
                            let (id_6, ok_60) = try_as<&js_ast::EIdentifier>(t.target.data)
                            if ok_60 {
                                {
                                    let symbol_3 = &p.symbols[id_6.ref.inner_index]
                                    if (symbol_3.kind == js_ast::SYMBOL_UNBOUND) and (symbol_3.original_name == "Object") {
                                        when e.args[0].data is {
                                            &js_ast::ENull | &js_ast::EObject => {
                                                e.can_be_unwrapped_if_unused = true
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                    if t.call_can_be_unwrapped_if_unused {
                        e.can_be_unwrapped_if_unused = true
                    }
                }
                &js_ast::EIndex as t => {
                    if t.call_can_be_unwrapped_if_unused {
                        e.can_be_unwrapped_if_unused = true
                    }
                }
                &js_ast::ESuper => {
                    if p.super_ctor_ref != js_ast::invalid_ref {
                        p.record_usage(p.super_ctor_ref)
                        target_6.data = &js_ast::EIdentifier { ref: p.super_ctor_ref }
                        e.target.data = target_6.data
                    }
                }
            }
            if is_parenthesized_optional_chain and (out_3.this_arg_func != nil) and (out_3.this_arg_wrap_func != nil) {
                return (p.lower_parenthesized_optional_chain(expr.loc, e, out_3), ExprOut {})
            }
            let contains_optional_chain_2 = e.optional_chain != js_ast::OPTIONAL_CHAIN_NONE
            if contains_optional_chain_2 and not in.has_chain_parent {
                return p.lower_optional_chain(expr, in, out_3)
            }
            if not contains_optional_chain_2 {
                {
                    let (mutable target_7, loc_2, private__2) = p.extract_private_index(e.target)
                    if private__2 != nil {
                        let (target_func_1, target_wrap_func_1) = p.capture_value_with_possible_side_effects(target_7.loc, 2, target_7, VALUE_COULD_BE_MUTATED)
                        return (target_wrap_func_1(js_ast::Expr { loc: target_7.loc, data: &js_ast::ECall { target: js_ast::Expr { loc: target_7.loc, data: &js_ast::EDot { target: p.lower_private_get(target_func_1(), loc_2, private__2), name: "call", name_loc: target_7.loc } }, args: ([js_ast::Expr]) { target_func_1() }.extend(e.args), can_be_unwrapped_if_unused: e.can_be_unwrapped_if_unused, kind: js_ast::TARGET_WAS_ORIGINALLY_PROPERTY_ACCESS } }), ExprOut {})
                    }
                }
                p.maybe_lower_super_property_get_inside_call(e)
            }
            if (p.options.mode != config::MODE_PASS_THROUGH) and (e.optional_chain == js_ast::OPTIONAL_CHAIN_NONE) {
                {
                    let (id_7, ok_61) = try_as<&js_ast::EIdentifier>(e.target.data)
                    if ok_61 and (id_7.ref == p.require_ref) {
                        let omit_warnings = p.fn_or_arrow_data_visit.try_body_count != 0
                        if p.options.mode != config::MODE_PASS_THROUGH {
                            if e.args.length() == 1 {
                                p.ignore_usage(p.require_ref)
                                return (p.maybe_transpose_if_expr_chain(e.args[0], function(arg_9: js_ast::Expr) -> js_ast::Expr {
                                    {
                                        let (str_13, ok_62) = try_as<&js_ast::EString>(arg_9.data)
                                        if ok_62 {
                                            if p.is_control_flow_dead {
                                                return js_ast::Expr { loc: expr.loc, data: js_ast::e_null_shared }
                                            }
                                            let import_record_index_2 = p.add_import_record(ast::IMPORT_REQUIRE, arg_9.loc, helpers::utf16_to_string(str_13.value), nil, 0)
                                            if p.fn_or_arrow_data_visit.try_body_count != 0 {
                                                let mutable record_3 = &p.import_records[import_record_index_2]
                                                record_3.flags |= ast::HANDLES_IMPORT_ERRORS
                                                record_3.error_handler_loc = p.fn_or_arrow_data_visit.try_catch_loc
                                            }
                                            p.import_records_for_current_part = p.import_records_for_current_part.appending(import_record_index_2)
                                            if (p.options.mode != config::MODE_BUNDLE) and (p.options.output_format == config::FORMAT_ES_MODULE) and not omit_warnings {
                                                let r_17 = js_lexer::range_of_identifier(p.source, e.target.loc)
                                                p.log.add_id(logger::MSG_ID_JS_UNSUPPORTED_REQUIRE_CALL, logger::WARNING, &p.tracker, r_17, "Converting \"require\" to \"esm\" is currently not supported")
                                            }
                                            return js_ast::Expr { loc: expr.loc, data: &js_ast::ERequireString { import_record_index: import_record_index_2, close_paren_loc: e.close_paren_loc } }
                                        }
                                    }
                                    let r_18 = js_lexer::range_of_identifier(p.source, e.target.loc)
                                    p.log.add_id(logger::MSG_ID_JS_UNSUPPORTED_REQUIRE_CALL, logger::DEBUG, &p.tracker, r_18, "This call to \"require\" will not be bundled because the argument is not a string literal")
                                    return js_ast::Expr { loc: expr.loc, data: &js_ast::ECall { target: p.value_to_substitute_for_require(e.target.loc), args: ([js_ast::Expr]) { arg_9 }, close_paren_loc: e.close_paren_loc } }
                                }), ExprOut {})
                            } else {
                                let mutable r_19 = js_lexer::range_of_identifier(p.source, e.target.loc)
                                p.log.add_id_with_notes(logger::MSG_ID_JS_UNSUPPORTED_REQUIRE_CALL, logger::DEBUG, &p.tracker, r_19, fmt::sprintf("This call to \"require\" will not be bundled because it has %d arguments", e.args.length()), ([logger::MsgData]) { logger::MsgData { text: "To be bundled by esbuild, a \"require\" call must have exactly 1 argument." } })
                            }
                            return (js_ast::Expr { loc: expr.loc, data: &js_ast::ECall { target: p.value_to_substitute_for_require(e.target.loc), args: e.args, close_paren_loc: e.close_paren_loc } }, ExprOut {})
                        }
                    }
                }
            }
            out_3 = ExprOut { child_contains_optional_chain: contains_optional_chain_2, this_arg_func: out_3.this_arg_func, this_arg_wrap_func: out_3.this_arg_wrap_func }
            if not in.has_chain_parent {
                out_3.this_arg_func = nil
                out_3.this_arg_wrap_func = nil
            }
            return (expr, out_3)
        }
        &js_ast::ENew as e => {
            let mutable has_spread_4 = false
            e.target = p.visit_expr(e.target)
            p.warn_about_import_namespace_call(e.target, EXPR_KIND_NEW)
            for (i_6, arg_10) in e.args {
                arg_10 = p.visit_expr(arg_10)
                {
                    let (_, ok_63) = try_as<&js_ast::ESpread>(arg_10.data)
                    if ok_63 {
                        has_spread_4 = true
                    }
                }
                e.args[i_6] = arg_10
            }
            if p.options.minify_syntax and has_spread_4 {
                e.args = js_ast::inline_spreads_of_array_literals(e.args)
            }
            p.maybe_mark_known_global_constructor_as_pure(e)
        }
        &js_ast::EArrow as e => {
            let async_arrow_needs_to_be_lowered = e.is_async and p.options.unsupported_js_features.has(compat::ASYNC_AWAIT)
            let old_fn_or_arrow_data = p.fn_or_arrow_data_visit
            p.fn_or_arrow_data_visit = FnOrArrowDataVisit { is_arrow: true, is_async: e.is_async, should_lower_super_property_access: old_fn_or_arrow_data.should_lower_super_property_access or async_arrow_needs_to_be_lowered }
            let old_inside_async_arrow_fn = p.fn_only_data_visit.is_inside_async_arrow_fn
            if e.is_async {
                p.fn_only_data_visit.is_inside_async_arrow_fn = true
            }
            p.push_scope_for_visit_pass(js_ast::SCOPE_FUNCTION_ARGS, expr.loc)
            p.visit_args(e.args, VisitArgsOpts { has_rest_arg: e.has_rest_arg, body: e.body.block.stmts, is_unique_formal_parameters: true })
            p.push_scope_for_visit_pass(js_ast::SCOPE_FUNCTION_BODY, e.body.loc)
            e.body.block.stmts = p.visit_stmts_and_prepend_temp_refs(e.body.block.stmts, PrependTempRefsOpts { kind: STMTS_FN_BODY })
            p.pop_scope()
            p.lower_function(&e.is_async, &e.args, e.body.loc, &e.body.block, &e.prefer_expr, &e.has_rest_arg, true)
            p.pop_scope()
            if p.options.minify_syntax and (e.body.block.stmts.length() == 1) {
                {
                    let (mutable s_1, ok_64) = try_as<&js_ast::SReturn>(e.body.block.stmts[0].data)
                    if ok_64 {
                        if s_1.value_or_nil.data == nil {
                            e.body.block.stmts = ([js_ast::Stmt])::with_length(0)
                        } else {
                            e.prefer_expr = true
                        }
                    }
                }
            }
            p.fn_only_data_visit.is_inside_async_arrow_fn = old_inside_async_arrow_fn
            p.fn_or_arrow_data_visit = old_fn_or_arrow_data
            if p.options.unsupported_js_features.has(compat::ARROW) {
                return (js_ast::Expr { loc: expr.loc, data: &js_ast::EFunction { fn: js_ast::Fn { args: e.args, body: e.body, arguments_ref: js_ast::invalid_ref, is_async: e.is_async, has_rest_arg: e.has_rest_arg } } }, ExprOut {})
            }
        }
        &js_ast::EFunction as e => {
            p.visit_fn(&e.fn, expr.loc, VisitFnOpts { is_class_method: e == p.prop_method_value })
            let name_5 = e.fn.name
            if p.options.minify_syntax and not p.current_scope.contains_direct_eval and (name_5 != nil) and (p.symbols[name_5.ref.inner_index].use_count_estimate == 0) {
                e.fn.name = nil
            }
            if p.options.keep_names and (name_5 != nil) {
                expr = p.keep_expr_symbol_name(expr, p.symbols[name_5.ref.inner_index].original_name)
            }
        }
        &js_ast::EClass as e => {
            let result_4 = p.visit_class(expr.loc, &e.class, js_ast::invalid_ref)
            (_, expr) = p.lower_class(js_ast::Stmt {}, expr, result_4)
        }
        _ => {
            panic(fmt::sprintf("Unexpected expression of type %T", expr.data))
        }
    }
    return (expr, ExprOut {})
}

// This exists to handle very deeply-nested ASTs. For example, the "grapheme-splitter"
// package contains this monstrosity:
//
//	if (
//	  (0x0300 <= code && code <= 0x036F) ||
//	  (0x0483 <= code && code <= 0x0487) ||
//	  (0x0488 <= code && code <= 0x0489) ||
//	  (0x0591 <= code && code <= 0x05BD) ||
//	  ... many hundreds of lines later ...
//	) {
//	  return;
//	}
//
// If "checkAndPrepare" returns non-nil, then the return value is the final
// expression. Otherwise, the final expression can be obtained by manually
// visiting the left child and then calling "visitRightAndFinish":
//
//	if result := v.checkAndPrepare(p); result.Data != nil {
//	  return result
//	}
//	v.e.Left, _ = p.visitExprInOut(v.e.Left, v.leftIn)
//	return v.visitRightAndFinish(p)
//
// This code is convoluted this way so that we can use our own stack on the
// heap instead of the call stack when there are additional levels of nesting.
// Before this transformation, the code previously looked something like this:
//
//	... The code in "checkAndPrepare" ...
//	e.Left, _ = p.visitExprInOut(e.Left, in)
//	... The code in "visitRightAndFinish" ...
//
// If this code is still confusing, it may be helpful to look back in git
// history at the commit that introduced this transformation.
//
// Go normally has growable call stacks so this code transformation normally
// doesn't do anything, but WebAssembly doesn't allow stack pointer manipulation
// so Go's WebAssembly implementation doesn't support growable call stacks and
// is therefore vulnerable to stack overflow. So this code transformation is
// only really relevant for esbuild's WebAssembly-based API.
struct BinaryExprVisitor {
    e: &js_ast::EBinary,
    loc: logger::Loc,
    in: ExprIn,
    left_in: ExprIn,
    is_stmt_expr: boolean,
    was_anonymous_named_expr: boolean,
    old_silence_warning_about_this_being_undefined: boolean,
}

function (mutable v: &BinaryExprVisitor).check_and_prepare(mutable p: &Parser) -> js_ast::Expr {
    let mutable e = v.e
    {
        let (mutable private_, ok) = try_as<&js_ast::EPrivateIdentifier>(e.left.data)
        if ok and (e.op == js_ast::BIN_OP_IN) {
            let name = p.load_name_from_ref(private_.ref)
            let result = p.find_symbol(e.left.loc, name)
            private_.ref = result.ref
            let symbol = &p.symbols[result.ref.inner_index]
            if not symbol.kind.is_private() {
                let r = logger::Range { loc: e.left.loc, len: (name.length() as int32) }
                p.log.add_error(&p.tracker, r, fmt::sprintf("Private name %q must be declared in an enclosing class", name))
            }
            e.right = p.visit_expr(e.right)
            if p.private_symbol_needs_to_be_lowered(private_) {
                return p.lower_private_brand_check(e.right, v.loc, private_)
            }
            return js_ast::Expr { loc: v.loc, data: e }
        }
    }
    v.is_stmt_expr = e == p.stmt_expr_value
    v.was_anonymous_named_expr = p.is_anonymous_named_expr(e.right)
    v.old_silence_warning_about_this_being_undefined = p.fn_only_data_visit.silence_message_about_this_being_undefined
    {
        let (_, ok_1) = try_as<&js_ast::EThis>(e.left.data)
        if ok_1 and (e.op == js_ast::BIN_OP_LOGICAL_AND) {
            p.fn_only_data_visit.silence_message_about_this_being_undefined = true
        }
    }
    v.left_in = ExprIn { assign_target: e.op.binary_assign_target(), should_mangle_strings_as_props: e.op == js_ast::BIN_OP_IN }
    return js_ast::Expr {}
}

function (v: &BinaryExprVisitor).visit_right_and_finish(mutable p: &Parser) -> js_ast::Expr {
    let mutable e = v.e
    when e.op is {
        js_ast::BIN_OP_LOGICAL_OR => {
            {
                let (boolean_1, _, ok) = js_ast::to_boolean_with_side_effects(e.left.data)
                if ok and boolean_1 {
                    let old = p.is_control_flow_dead
                    p.is_control_flow_dead = true
                    e.right = p.visit_expr(e.right)
                    p.is_control_flow_dead = old
                } else {
                    e.right = p.visit_expr(e.right)
                }
            }
        }
        js_ast::BIN_OP_LOGICAL_AND => {
            {
                let (boolean_2, _, ok_1) = js_ast::to_boolean_with_side_effects(e.left.data)
                if ok_1 and not boolean_2 {
                    let old_1 = p.is_control_flow_dead
                    p.is_control_flow_dead = true
                    e.right = p.visit_expr(e.right)
                    p.is_control_flow_dead = old_1
                } else {
                    e.right = p.visit_expr(e.right)
                }
            }
        }
        js_ast::BIN_OP_NULLISH_COALESCING => {
            {
                let (is_null_or_undefined, _, ok_2) = js_ast::to_null_or_undefined_with_side_effects(e.left.data)
                if ok_2 and not is_null_or_undefined {
                    let old_2 = p.is_control_flow_dead
                    p.is_control_flow_dead = true
                    e.right = p.visit_expr(e.right)
                    p.is_control_flow_dead = old_2
                } else {
                    e.right = p.visit_expr(e.right)
                }
            }
        }
        js_ast::BIN_OP_COMMA => {
            (e.right, _) = p.visit_expr_in_out(e.right, ExprIn { should_mangle_strings_as_props: v.in.should_mangle_strings_as_props })
        }
        _ => {
            e.right = p.visit_expr(e.right)
        }
    }
    p.fn_only_data_visit.silence_message_about_this_being_undefined = v.old_silence_warning_about_this_being_undefined
    if p.options.minify_syntax {
        when e.op is {
            js_ast::BIN_OP_LOOSE_EQ | js_ast::BIN_OP_LOOSE_NE | js_ast::BIN_OP_STRICT_EQ | js_ast::BIN_OP_STRICT_NE => {
                if js_ast::is_primitive_literal(e.left.data) and not js_ast::is_primitive_literal(e.right.data) {
                    (e.left, e.right) = (e.right, e.left)
                }
            }
        }
    }
    if p.should_fold_type_script_constant_expressions or (p.options.minify_syntax and js_ast::should_fold_binary_arithmetic_when_minifying(e)) {
        {
            let result = js_ast::fold_binary_arithmetic(v.loc, e)
            if result.data != nil {
                return result
            }
        }
    }
    when e.op is {
        js_ast::BIN_OP_COMMA => {
            if p.options.minify_syntax {
                e.left = js_ast::simplify_unused_expr(e.left, p.options.unsupported_js_features, p.is_unbound)
                if e.left.data == nil {
                    return e.right
                }
            }
        }
        js_ast::BIN_OP_LOOSE_EQ => {
            {
                let (result_1, ok_3) = js_ast::check_equality_if_no_side_effects(e.left.data, e.right.data, js_ast::LOOSE_EQUALITY)
                if ok_3 {
                    return js_ast::Expr { loc: v.loc, data: &js_ast::EBoolean { value: result_1 } }
                }
            }
            let after_op_loc = loc_after_op(e)
            if not p.warn_about_equality_check("==", e.left, after_op_loc) {
                p.warn_about_equality_check("==", e.right, after_op_loc)
            }
            p.warn_about_typeof_and_string(e.left, e.right, CHECK_BOTH_ORDERS)
            if p.options.minify_syntax {
                {
                    let (_, ok_4) = try_as<&js_ast::EUndefined>(e.left.data)
                    if ok_4 {
                        e.left.data = js_ast::e_null_shared
                    } else {
                        {
                            let (_, ok_5) = try_as<&js_ast::EUndefined>(e.right.data)
                            if ok_5 {
                                e.right.data = js_ast::e_null_shared
                            }
                        }
                    }
                }
                {
                    let (result_2, ok_6) = js_ast::maybe_simplify_equality_comparison(v.loc, e, p.options.unsupported_js_features)
                    if ok_6 {
                        return result_2
                    }
                }
            }
        }
        js_ast::BIN_OP_STRICT_EQ => {
            {
                let (result_3, ok_7) = js_ast::check_equality_if_no_side_effects(e.left.data, e.right.data, js_ast::STRICT_EQUALITY)
                if ok_7 {
                    return js_ast::Expr { loc: v.loc, data: &js_ast::EBoolean { value: result_3 } }
                }
            }
            let after_op_loc_1 = loc_after_op(e)
            if not p.warn_about_equality_check("===", e.left, after_op_loc_1) {
                p.warn_about_equality_check("===", e.right, after_op_loc_1)
            }
            p.warn_about_typeof_and_string(e.left, e.right, CHECK_BOTH_ORDERS)
            if p.options.minify_syntax {
                if js_ast::can_change_strict_to_loose(e.left, e.right) {
                    e.op = js_ast::BIN_OP_LOOSE_EQ
                }
                {
                    let (result_4, ok_8) = js_ast::maybe_simplify_equality_comparison(v.loc, e, p.options.unsupported_js_features)
                    if ok_8 {
                        return result_4
                    }
                }
            }
        }
        js_ast::BIN_OP_LOOSE_NE => {
            {
                let (result_5, ok_9) = js_ast::check_equality_if_no_side_effects(e.left.data, e.right.data, js_ast::LOOSE_EQUALITY)
                if ok_9 {
                    return js_ast::Expr { loc: v.loc, data: &js_ast::EBoolean { value: not result_5 } }
                }
            }
            let after_op_loc_2 = loc_after_op(e)
            if not p.warn_about_equality_check("!=", e.left, after_op_loc_2) {
                p.warn_about_equality_check("!=", e.right, after_op_loc_2)
            }
            p.warn_about_typeof_and_string(e.left, e.right, CHECK_BOTH_ORDERS)
            if p.options.minify_syntax {
                {
                    let (_, ok_10) = try_as<&js_ast::EUndefined>(e.left.data)
                    if ok_10 {
                        e.left.data = js_ast::e_null_shared
                    } else {
                        {
                            let (_, ok_11) = try_as<&js_ast::EUndefined>(e.right.data)
                            if ok_11 {
                                e.right.data = js_ast::e_null_shared
                            }
                        }
                    }
                }
                {
                    let (result_6, ok_12) = js_ast::maybe_simplify_equality_comparison(v.loc, e, p.options.unsupported_js_features)
                    if ok_12 {
                        return result_6
                    }
                }
            }
        }
        js_ast::BIN_OP_STRICT_NE => {
            {
                let (result_7, ok_13) = js_ast::check_equality_if_no_side_effects(e.left.data, e.right.data, js_ast::STRICT_EQUALITY)
                if ok_13 {
                    return js_ast::Expr { loc: v.loc, data: &js_ast::EBoolean { value: not result_7 } }
                }
            }
            let after_op_loc_3 = loc_after_op(e)
            if not p.warn_about_equality_check("!==", e.left, after_op_loc_3) {
                p.warn_about_equality_check("!==", e.right, after_op_loc_3)
            }
            p.warn_about_typeof_and_string(e.left, e.right, CHECK_BOTH_ORDERS)
            if p.options.minify_syntax {
                if js_ast::can_change_strict_to_loose(e.left, e.right) {
                    e.op = js_ast::BIN_OP_LOOSE_NE
                }
                {
                    let (result_8, ok_14) = js_ast::maybe_simplify_equality_comparison(v.loc, e, p.options.unsupported_js_features)
                    if ok_14 {
                        return result_8
                    }
                }
            }
        }
        js_ast::BIN_OP_NULLISH_COALESCING => {
            {
                let (is_null_or_undefined_1, side_effects, ok_15) = js_ast::to_null_or_undefined_with_side_effects(e.left.data)
                if ok_15 {
                    if not is_null_or_undefined_1 {
                        return e.left
                    } else if side_effects == js_ast::NO_SIDE_EFFECTS {
                        return e.right
                    }
                }
            }
            if p.options.minify_syntax {
                {
                    let (right, ok_16) = try_as<&js_ast::EBinary>(e.right.data)
                    if ok_16 and (right.op == js_ast::BIN_OP_NULLISH_COALESCING) {
                        e.left = js_ast::join_with_left_associative_op(js_ast::BIN_OP_NULLISH_COALESCING, e.left, right.left)
                        e.right = right.right
                    }
                }
            }
            if p.options.unsupported_js_features.has(compat::NULLISH_COALESCING) {
                return p.lower_nullish_coalescing(v.loc, e.left, e.right)
            }
        }
        js_ast::BIN_OP_LOGICAL_OR => {
            {
                let (boolean_3, side_effects_1, ok_17) = js_ast::to_boolean_with_side_effects(e.left.data)
                if ok_17 {
                    if boolean_3 {
                        return e.left
                    } else if side_effects_1 == js_ast::NO_SIDE_EFFECTS {
                        return e.right
                    }
                }
            }
            if p.options.minify_syntax {
                {
                    let (right_1, ok_18) = try_as<&js_ast::EBinary>(e.right.data)
                    if ok_18 and (right_1.op == js_ast::BIN_OP_LOGICAL_OR) {
                        e.left = js_ast::join_with_left_associative_op(js_ast::BIN_OP_LOGICAL_OR, e.left, right_1.left)
                        e.right = right_1.right
                    }
                }
                {
                    let (left, right_2, ok_19) = js_ast::is_binary_null_and_undefined(e.left, e.right, js_ast::BIN_OP_STRICT_EQ)
                    if ok_19 {
                        e.op = js_ast::BIN_OP_LOOSE_EQ
                        e.left = left
                        e.right = right_2
                    }
                }
            }
        }
        js_ast::BIN_OP_LOGICAL_AND => {
            {
                let (boolean_4, side_effects_2, ok_20) = js_ast::to_boolean_with_side_effects(e.left.data)
                if ok_20 {
                    if not boolean_4 {
                        return e.left
                    } else if side_effects_2 == js_ast::NO_SIDE_EFFECTS {
                        return e.right
                    }
                }
            }
            if p.options.minify_syntax {
                {
                    let (right_3, ok_21) = try_as<&js_ast::EBinary>(e.right.data)
                    if ok_21 and (right_3.op == js_ast::BIN_OP_LOGICAL_AND) {
                        e.left = js_ast::join_with_left_associative_op(js_ast::BIN_OP_LOGICAL_AND, e.left, right_3.left)
                        e.right = right_3.right
                    }
                }
                {
                    let (left_1, right_4, ok_22) = js_ast::is_binary_null_and_undefined(e.left, e.right, js_ast::BIN_OP_STRICT_NE)
                    if ok_22 {
                        e.op = js_ast::BIN_OP_LOOSE_NE
                        e.left = left_1
                        e.right = right_4
                    }
                }
            }
        }
        js_ast::BIN_OP_ADD => {
            {
                let result_9 = js_ast::fold_string_addition(e.left, e.right, js_ast::STRING_ADDITION_NORMAL)
                if result_9.data != nil {
                    return result_9
                }
            }
            {
                let (left_2, ok_23) = try_as<&js_ast::EBinary>(e.left.data)
                if ok_23 and (left_2.op == js_ast::BIN_OP_ADD) {
                    {
                        let result_10 = js_ast::fold_string_addition(left_2.right, e.right, js_ast::STRING_ADDITION_WITH_NESTED_LEFT)
                        if result_10.data != nil {
                            return js_ast::Expr { loc: v.loc, data: &js_ast::EBinary { op: left_2.op, left: left_2.left, right: result_10 } }
                        }
                    }
                }
            }
        }
        js_ast::BIN_OP_POW => {
            if p.options.unsupported_js_features.has(compat::EXPONENT_OPERATOR) {
                return p.call_runtime(v.loc, "__pow", ([js_ast::Expr]) { e.left, e.right })
            }
        }
        js_ast::BIN_OP_ASSIGN => {
            {
                let (id, ok_24) = try_as<&js_ast::EIdentifier>(e.left.data)
                if ok_24 {
                    e.right = p.maybe_keep_expr_symbol_name(e.right, p.symbols[id.ref.inner_index].original_name, v.was_anonymous_named_expr)
                }
            }
            {
                let (target, mutable loc, private_) = p.extract_private_index(e.left)
                if private_ != nil {
                    return p.lower_private_set(target, loc, private_, e.right)
                }
            }
            {
                let property = p.extract_super_property(e.left)
                if property.data != nil {
                    return p.lower_super_property_set(e.left.loc, property, e.right)
                }
            }
            if v.in.assign_target == js_ast::ASSIGN_TARGET_NONE {
                let mutable mode = OBJ_REST_MUST_RETURN_INIT_EXPR
                if v.is_stmt_expr {
                    mode = OBJ_REST_RETURN_VALUE_IS_UNUSED
                }
                {
                    let (result_11, ok_25) = p.lower_assign(e.left, e.right, mode)
                    if ok_25 {
                        return result_11
                    }
                }
                if (p.options.mode != config::MODE_PASS_THROUGH) and p.is_file_considered_to_have_esm_exports and not p.is_control_flow_dead {
                    {
                        let (dot, ok_26) = try_as<&js_ast::EDot>(e.left.data)
                        if ok_26 {
                            let mutable name: string = ""
                            let mutable loc_1: logger::Loc = logger::Loc {}
                            when dot.target.data is {
                                &js_ast::EIdentifier as target_1 => {
                                    {
                                        let mutable symbol = &p.symbols[target_1.ref.inner_index]
                                        if (symbol.kind == js_ast::SYMBOL_UNBOUND) and (((symbol.original_name == "module") and (dot.name == "exports")) or (symbol.original_name == "exports")) and not symbol.flags.has(js_ast::DID_WARN_ABOUT_COMMON_JS_IN_ESM) {
                                            name = symbol.original_name
                                            loc_1 = dot.target.loc
                                            symbol.flags |= js_ast::DID_WARN_ABOUT_COMMON_JS_IN_ESM
                                        }
                                    }
                                }
                                &js_ast::EDot as target_1 => {
                                    if target_1.name == "exports" {
                                        {
                                            let (id_1, ok_27) = try_as<&js_ast::EIdentifier>(target_1.target.data)
                                            if ok_27 {
                                                {
                                                    let mutable symbol_1 = &p.symbols[id_1.ref.inner_index]
                                                    if (symbol_1.kind == js_ast::SYMBOL_UNBOUND) and (symbol_1.original_name == "module") and not symbol_1.flags.has(js_ast::DID_WARN_ABOUT_COMMON_JS_IN_ESM) {
                                                        name = symbol_1.original_name
                                                        loc_1 = target_1.target.loc
                                                        symbol_1.flags |= js_ast::DID_WARN_ABOUT_COMMON_JS_IN_ESM
                                                    }
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                            if name != "" {
                                let mutable kind = logger::WARNING
                                if p.suppress_warnings_about_weird_code {
                                    kind = logger::DEBUG
                                }
                                let (why, mutable notes) = p.why_es_module()
                                if why == WHY_ESM_TYPE_MODULE_PACKAGE_JSON {
                                    let mutable text = "Node's package format requires that CommonJS files in a \"type\": \"module\" package use the \".cjs\" file extension."
                                    if p.options.ts.parse {
                                        text += " If you are using TypeScript, you can use the \".cts\" file extension with esbuild instead."
                                    }
                                    notes = notes.appending(logger::MsgData { text: text })
                                }
                                p.log.add_id_with_notes(logger::MSG_ID_JS_COMMON_JS_VARIABLE_IN_ESM, kind, &p.tracker, js_lexer::range_of_identifier(p.source, loc_1), fmt::sprintf("The CommonJS %q variable is treated as a global variable in an ECMAScript module and may not work as expected", name), notes)
                            }
                        }
                    }
                }
            }
        }
        js_ast::BIN_OP_ADD_ASSIGN => {
            {
                let result_12 = p.maybe_lower_set_bin_op(e.left, js_ast::BIN_OP_ADD, e.right)
                if result_12.data != nil {
                    return result_12
                }
            }
        }
        js_ast::BIN_OP_SUB_ASSIGN => {
            {
                let result_13 = p.maybe_lower_set_bin_op(e.left, js_ast::BIN_OP_SUB, e.right)
                if result_13.data != nil {
                    return result_13
                }
            }
        }
        js_ast::BIN_OP_MUL_ASSIGN => {
            {
                let result_14 = p.maybe_lower_set_bin_op(e.left, js_ast::BIN_OP_MUL, e.right)
                if result_14.data != nil {
                    return result_14
                }
            }
        }
        js_ast::BIN_OP_DIV_ASSIGN => {
            {
                let result_15 = p.maybe_lower_set_bin_op(e.left, js_ast::BIN_OP_DIV, e.right)
                if result_15.data != nil {
                    return result_15
                }
            }
        }
        js_ast::BIN_OP_REM_ASSIGN => {
            {
                let result_16 = p.maybe_lower_set_bin_op(e.left, js_ast::BIN_OP_REM, e.right)
                if result_16.data != nil {
                    return result_16
                }
            }
        }
        js_ast::BIN_OP_POW_ASSIGN => {
            if p.options.unsupported_js_features.has(compat::EXPONENT_OPERATOR) {
                return p.lower_exponentiation_assignment_operator(v.loc, e)
            }
            {
                let result_17 = p.maybe_lower_set_bin_op(e.left, js_ast::BIN_OP_POW, e.right)
                if result_17.data != nil {
                    return result_17
                }
            }
        }
        js_ast::BIN_OP_SHL_ASSIGN => {
            {
                let result_18 = p.maybe_lower_set_bin_op(e.left, js_ast::BIN_OP_SHL, e.right)
                if result_18.data != nil {
                    return result_18
                }
            }
        }
        js_ast::BIN_OP_SHR_ASSIGN => {
            {
                let result_19 = p.maybe_lower_set_bin_op(e.left, js_ast::BIN_OP_SHR, e.right)
                if result_19.data != nil {
                    return result_19
                }
            }
        }
        js_ast::BIN_OP_U_SHR_ASSIGN => {
            {
                let result_20 = p.maybe_lower_set_bin_op(e.left, js_ast::BIN_OP_U_SHR, e.right)
                if result_20.data != nil {
                    return result_20
                }
            }
        }
        js_ast::BIN_OP_BITWISE_OR_ASSIGN => {
            {
                let result_21 = p.maybe_lower_set_bin_op(e.left, js_ast::BIN_OP_BITWISE_OR, e.right)
                if result_21.data != nil {
                    return result_21
                }
            }
        }
        js_ast::BIN_OP_BITWISE_AND_ASSIGN => {
            {
                let result_22 = p.maybe_lower_set_bin_op(e.left, js_ast::BIN_OP_BITWISE_AND, e.right)
                if result_22.data != nil {
                    return result_22
                }
            }
        }
        js_ast::BIN_OP_BITWISE_XOR_ASSIGN => {
            {
                let result_23 = p.maybe_lower_set_bin_op(e.left, js_ast::BIN_OP_BITWISE_XOR, e.right)
                if result_23.data != nil {
                    return result_23
                }
            }
        }
        js_ast::BIN_OP_NULLISH_COALESCING_ASSIGN => {
            {
                let (value, ok_28) = p.lower_nullish_coalescing_assignment_operator(v.loc, e)
                if ok_28 {
                    return value
                }
            }
        }
        js_ast::BIN_OP_LOGICAL_AND_ASSIGN => {
            {
                let (value_1, ok_29) = p.lower_logical_assignment_operator(v.loc, e, js_ast::BIN_OP_LOGICAL_AND)
                if ok_29 {
                    return value_1
                }
            }
        }
        js_ast::BIN_OP_LOGICAL_OR_ASSIGN => {
            {
                let (value_2, ok_30) = p.lower_logical_assignment_operator(v.loc, e, js_ast::BIN_OP_LOGICAL_OR)
                if ok_30 {
                    return value_2
                }
            }
        }
    }
    if p.options.minify_syntax and (e.op != js_ast::BIN_OP_COMMA) {
        {
            let (comma, ok_31) = try_as<&js_ast::EBinary>(e.left.data)
            if ok_31 and (comma.op == js_ast::BIN_OP_COMMA) {
                return js_ast::join_with_comma(comma.left, js_ast::Expr { loc: comma.right.loc, data: &js_ast::EBinary { op: e.op, left: comma.right, right: e.right } })
            }
        }
    }
    return js_ast::Expr { loc: v.loc, data: e }
}

function remap_expr_locs_in_json(mutable expr: &js_ast::Expr, table: [logger::StringInJSTableEntry]) {
    expr.loc = logger::remap_string_in_js_loc(table, expr.loc)
    when expr.data is {
        &js_ast::EArray as e => {
            e.close_bracket_loc = logger::remap_string_in_js_loc(table, e.close_bracket_loc)
            for i in 0..<e.items.length() {
                remap_expr_locs_in_json(&e.items[i], table)
            }
        }
        &js_ast::EObject as e => {
            e.close_brace_loc = logger::remap_string_in_js_loc(table, e.close_brace_loc)
            for i_1 in 0..<e.properties.length() {
                remap_expr_locs_in_json(&e.properties[i_1].key, table)
                remap_expr_locs_in_json(&e.properties[i_1].value_or_nil, table)
            }
        }
    }
}

function (mutable p: &Parser).convert_symbol_use_to_call(ref: js_ast::Ref, is_single_non_spread_arg_call: boolean) {
    let mutable use = p.symbol_uses[ref]
    use.count_estimate -= 1
    if use.count_estimate == 0 {
        p.symbol_uses.remove(ref)
    } else {
        p.symbol_uses[ref] = use
    }
    if p.symbol_call_uses == nil {
        p.symbol_call_uses = ({js_ast::Ref: js_ast::SymbolCallUse})::new()
    }
    let mutable call_use = p.symbol_call_uses[ref]
    call_use.call_count_estimate += 1
    if is_single_non_spread_arg_call {
        call_use.single_arg_non_spread_call_count_estimate += 1
    }
    p.symbol_call_uses[ref] = call_use
}

function (mutable p: &Parser).warn_about_import_namespace_call(target: js_ast::Expr, kind: ImportNamespaceCallKind) {
    if p.options.output_format != config::FORMAT_PRESERVE {
        {
            let (id, ok) = try_as<&js_ast::EIdentifier>(target.data)
            if ok and (p.import_items_for_namespace[id.ref].entries != nil) {
                let key = ImportNamespaceCall { ref: id.ref, kind: kind }
                if p.import_namespace_cc_map == nil {
                    p.import_namespace_cc_map = ({ImportNamespaceCall: boolean})::new()
                }
                {
                    let (_, ok_1) = p.import_namespace_cc_map[key]
                    if ok_1 {
                        return
                    }
                }
                p.import_namespace_cc_map[key] = true
                let r = js_lexer::range_of_identifier(p.source, target.loc)
                let mutable notes: [logger::MsgData] = nil
                let name = p.symbols[id.ref.inner_index].original_name
                {
                    let (member, ok_2) = p.module_scope.members[name]
                    if ok_2 and (member.ref == id.ref) {
                        {
                            let star = p.source.range_of_operator_before(member.loc, "*")
                            if star.len > 0 {
                                {
                                    let as_ = p.source.range_of_operator_before(member.loc, "as")
                                    if (as_.len > 0) and (as_.loc.start > star.loc.start) {
                                        let mutable note = p.tracker.msg_data(logger::Range { loc: star.loc, len: js_lexer::range_of_identifier(p.source, member.loc).end() - star.loc.start }, fmt::sprintf("Consider changing %q to a default import instead:", name))
                                        note.location.suggestion = name
                                        notes = notes.appending(note)
                                    }
                                }
                            }
                        }
                    }
                }
                if p.options.ts.parse {
                    notes = notes.appending(logger::MsgData { text: "Make sure to enable TypeScript's \"esModuleInterop\" setting so that TypeScript's type checker generates an error when you try to do this. " + "You can read more about this setting here: https://www.typescriptlang.org/tsconfig#esModuleInterop" })
                }
                let mutable verb: string = ""
                let mutable where: string = ""
                let mutable noun: string = ""
                when kind is {
                    EXPR_KIND_CALL => {
                        verb = "Calling"
                        noun = "function"
                    }
                    EXPR_KIND_NEW => {
                        verb = "Constructing"
                        noun = "constructor"
                    }
                    EXPR_KIND_JSX_TAG => {
                        verb = "Using"
                        where = " in a JSX expression"
                        noun = "component"
                    }
                }
                p.log.add_id_with_notes(logger::MSG_ID_JS_CALL_IMPORT_NAMESPACE, logger::WARNING, &p.tracker, r, fmt::sprintf("%s %q%s will crash at run-time because it's an import namespace object, not a %s", verb, p.symbols[id.ref.inner_index].original_name, where, noun), notes)
            }
        }
    }
}

function (p: &Parser).maybe_mark_known_global_constructor_as_pure(mutable e: &js_ast::ENew) {
    {
        let (id, ok) = try_as<&js_ast::EIdentifier>(e.target.data)
        if ok {
            {
                let symbol = p.symbols[id.ref.inner_index]
                if symbol.kind == js_ast::SYMBOL_UNBOUND {
                    when symbol.original_name is {
                        "WeakSet" | "WeakMap" => {
                            let n = e.args.length()
                            if n == 0 {
                                e.can_be_unwrapped_if_unused = true
                                break
                            }
                            if n == 1 {
                                when e.args[0].data is {
                                    &js_ast::ENull | &js_ast::EUndefined => {
                                        e.can_be_unwrapped_if_unused = true
                                    }
                                    &js_ast::EArray as arg => {
                                        if arg.items.length() == 0 {
                                            e.can_be_unwrapped_if_unused = true
                                        } else {
                                        }
                                    }
                                    _ => {
                                    }
                                }
                            }
                        }
                        "Date" => {
                            let n_1 = e.args.length()
                            if n_1 == 0 {
                                e.can_be_unwrapped_if_unused = true
                                break
                            }
                            if n_1 == 1 {
                                when js_ast::known_primitive_type(e.args[0].data) is {
                                    js_ast::PRIMITIVE_NULL | js_ast::PRIMITIVE_UNDEFINED | js_ast::PRIMITIVE_BOOLEAN | js_ast::PRIMITIVE_NUMBER | js_ast::PRIMITIVE_STRING => {
                                        e.can_be_unwrapped_if_unused = true
                                    }
                                    _ => {
                                    }
                                }
                            }
                        }
                        "Set" => {
                            let n_2 = e.args.length()
                            if n_2 == 0 {
                                e.can_be_unwrapped_if_unused = true
                                break
                            }
                            if n_2 == 1 {
                                when e.args[0].data is {
                                    &js_ast::EArray | &js_ast::ENull | &js_ast::EUndefined => {
                                        e.can_be_unwrapped_if_unused = true
                                    }
                                    _ => {
                                    }
                                }
                            }
                        }
                        "Map" => {
                            let n_3 = e.args.length()
                            if n_3 == 0 {
                                e.can_be_unwrapped_if_unused = true
                                break
                            }
                            if n_3 == 1 {
                                when e.args[0].data is {
                                    &js_ast::ENull | &js_ast::EUndefined => {
                                        e.can_be_unwrapped_if_unused = true
                                    }
                                    &js_ast::EArray as arg_1 => {
                                        let mutable all_entries_are_arrays = true
                                        for item in arg_1.items {
                                            {
                                                let (_, ok_1) = try_as<&js_ast::EArray>(item.data)
                                                if not ok_1 {
                                                    all_entries_are_arrays = false
                                                    break
                                                }
                                            }
                                        }
                                        if all_entries_are_arrays {
                                            e.can_be_unwrapped_if_unused = true
                                        }
                                    }
                                    _ => {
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

struct IdentifierOpts {
    assign_target: js_ast::AssignTarget,
    is_call_target: boolean,
    is_delete_target: boolean,
    prefer_quoted_key: boolean,
    was_originally_identifier: boolean,
    match_against_defines: boolean,
}

function (mutable p: &Parser).handle_identifier(loc: logger::Loc, e: &js_ast::EIdentifier, opts: IdentifierOpts) -> js_ast::Expr {
    let ref = e.ref
    if p.options.minify_syntax {
        {
            let (value, ok) = p.const_values[ref]
            if ok {
                p.ignore_usage(ref)
                return js_ast::const_value_to_expr(loc, value)
            }
        }
    }
    if (p.fn_only_data_visit.arguments_ref != nil) and (ref == *p.fn_only_data_visit.arguments_ref) {
        let is_inside_unsupported_arrow = p.fn_or_arrow_data_visit.is_arrow and p.options.unsupported_js_features.has(compat::ARROW)
        let is_inside_unsupported_async_arrow = p.fn_only_data_visit.is_inside_async_arrow_fn and p.options.unsupported_js_features.has(compat::ASYNC_AWAIT)
        if is_inside_unsupported_arrow or is_inside_unsupported_async_arrow {
            return js_ast::Expr { loc: loc, data: &js_ast::EIdentifier { ref: p.capture_arguments() } }
        }
    }
    if ((opts.assign_target != js_ast::ASSIGN_TARGET_NONE) or (opts.is_delete_target and (p.symbols[ref.inner_index].import_item_status == js_ast::IMPORT_ITEM_GENERATED))) and (p.symbols[ref.inner_index].kind == js_ast::SYMBOL_IMPORT) {
        let r = js_lexer::range_of_identifier(p.source, loc)
        let mutable setter_hint: string = ""
        let original_name = p.symbols[ref.inner_index].original_name
        if js_ast::is_identifier(original_name) and (original_name != "_") {
            if (original_name.length() == 1) or ((original_name.length() > 1) and (original_name[0] < utf8::RUNE_SELF)) {
                setter_hint = fmt::sprintf(" (e.g. \"set%s%s\")", strings::to_upper(original_name[..<1]), original_name[1..])
            } else {
                setter_hint = fmt::sprintf(" (e.g. \"set_%s\")", original_name)
            }
        }
        let notes = ([logger::MsgData]) { logger::MsgData { text: "Imports are immutable in JavaScript. " + fmt::sprintf("To modify the value of this import, you must export a setter function in the " + "imported file%s and then import and call that function here instead.", setter_hint) } }
        if p.options.mode == config::MODE_BUNDLE {
            p.log.add_error_with_notes(&p.tracker, r, fmt::sprintf("Cannot assign to import %q", original_name), notes)
        } else {
            let mutable kind = logger::WARNING
            if p.suppress_warnings_about_weird_code {
                kind = logger::DEBUG
            }
            p.log.add_id_with_notes(logger::MSG_ID_JS_ASSIGN_TO_IMPORT, kind, &p.tracker, r, fmt::sprintf("This assignment will throw because %q is an import", original_name), notes)
        }
    }
    if (opts.assign_target == js_ast::ASSIGN_TARGET_NONE) and not opts.is_delete_target {
        let symbol = &p.symbols[ref.inner_index]
        {
            let ns_alias = symbol.namespace_alias
            if ns_alias != nil {
                let data = p.dot_or_mangled_prop_visit(js_ast::Expr { loc: loc, data: &js_ast::EIdentifier { ref: ns_alias.namespace_ref } }, symbol.original_name, loc)
                {
                    let (ts_member_data, ok_1) = p.ref_to_ts_namespace_member_data[ns_alias.namespace_ref]
                    if ok_1 {
                        {
                            let (ns, ok_2) = try_as<&js_ast::TSNamespaceMemberNamespace>(ts_member_data)
                            if ok_2 {
                                {
                                    let (member, ok_3) = ns.exported_members[ns_alias.alias]
                                    if ok_3 {
                                        when member.data is {
                                            &js_ast::TSNamespaceMemberEnumNumber as m => {
                                                return p.wrap_inlined_enum(js_ast::Expr { loc: loc, data: &js_ast::ENumber { value: m.value } }, ns_alias.alias)
                                            }
                                            &js_ast::TSNamespaceMemberEnumString as m => {
                                                return p.wrap_inlined_enum(js_ast::Expr { loc: loc, data: &js_ast::EString { value: m.value } }, ns_alias.alias)
                                            }
                                            &js_ast::TSNamespaceMemberNamespace => {
                                                p.ts_namespace_target = data
                                                p.ts_namespace_member_data = member.data
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
                return js_ast::Expr { loc: loc, data: data }
            }
        }
    }
    if p.is_import_item[ref] {
        return js_ast::Expr { loc: loc, data: &js_ast::EImportIdentifier { ref: ref, prefer_quoted_key: opts.prefer_quoted_key, was_originally_identifier: opts.was_originally_identifier } }
    }
    {
        let (ts_member_data_1, ok_4) = p.ref_to_ts_namespace_member_data[ref]
        if ok_4 {
            when ts_member_data_1 is {
                &js_ast::TSNamespaceMemberEnumNumber as m_1 => {
                    return p.wrap_inlined_enum(js_ast::Expr { loc: loc, data: &js_ast::ENumber { value: m_1.value } }, p.symbols[ref.inner_index].original_name)
                }
                &js_ast::TSNamespaceMemberEnumString as m_1 => {
                    return p.wrap_inlined_enum(js_ast::Expr { loc: loc, data: &js_ast::EString { value: m_1.value } }, p.symbols[ref.inner_index].original_name)
                }
                &js_ast::TSNamespaceMemberNamespace => {
                    p.ts_namespace_target = e
                    p.ts_namespace_member_data = ts_member_data_1
                }
            }
        }
    }
    if p.options.ts.parse {
        {
            let (ns_ref, ok_5) = p.is_exported_inside_namespace[ref]
            if ok_5 {
                let name = p.symbols[ref.inner_index].original_name
                p.record_usage(ns_ref)
                let property_access = p.dot_or_mangled_prop_visit(js_ast::Expr { loc: loc, data: &js_ast::EIdentifier { ref: ns_ref } }, name, loc)
                if p.ts_namespace_target == e {
                    p.ts_namespace_target = property_access
                }
                return js_ast::Expr { loc: loc, data: property_access }
            }
        }
    }
    if (ref == p.require_ref) and not opts.is_call_target {
        if (p.options.mode == config::MODE_BUNDLE) and (p.source.index != runtime::SOURCE_INDEX) and (e != p.dot_or_index_target) {
            p.log.add_id(logger::MSG_ID_JS_INDIRECT_REQUIRE, logger::DEBUG, &p.tracker, js_lexer::range_of_identifier(p.source, loc), "Indirect calls to \"require\" will not be bundled")
        }
        return p.value_to_substitute_for_require(loc)
    }
    if opts.assign_target != js_ast::ASSIGN_TARGET_NONE {
        p.symbols[e.ref.inner_index].flags |= js_ast::COULD_POTENTIALLY_BE_MUTATED
    }
    return js_ast::Expr { loc: loc, data: e }
}

struct VisitFnOpts {
    is_class_method: boolean,
}

function (mutable p: &Parser).visit_fn(mutable fn: &js_ast::Fn, scope_loc: logger::Loc, opts: VisitFnOpts) {
    let mutable decorator_scope: &js_ast::Scope = nil
    let old_fn_or_arrow_data = p.fn_or_arrow_data_visit
    let old_fn_only_data = p.fn_only_data_visit
    p.fn_or_arrow_data_visit = FnOrArrowDataVisit { is_async: fn.is_async, is_generator: fn.is_generator, should_lower_super_property_access: fn.is_async and p.options.unsupported_js_features.has(compat::ASYNC_AWAIT) }
    p.fn_only_data_visit = FnOnlyDataVisit { is_this_nested: true, is_new_target_allowed: true, arguments_ref: &fn.arguments_ref }
    if opts.is_class_method {
        decorator_scope = p.prop_method_decorator_scope
        p.fn_only_data_visit.class_name_ref = old_fn_only_data.class_name_ref
        p.fn_only_data_visit.is_in_static_class_context = old_fn_only_data.is_in_static_class_context
        if old_fn_or_arrow_data.should_lower_super_property_access {
            p.fn_or_arrow_data_visit.should_lower_super_property_access = true
        }
    }
    if fn.name != nil {
        p.record_declared_symbol(fn.name.ref)
    }
    p.push_scope_for_visit_pass(js_ast::SCOPE_FUNCTION_ARGS, scope_loc)
    p.visit_args(fn.args, VisitArgsOpts { has_rest_arg: fn.has_rest_arg, body: fn.body.block.stmts, is_unique_formal_parameters: fn.is_unique_formal_parameters, decorator_scope: decorator_scope })
    p.push_scope_for_visit_pass(js_ast::SCOPE_FUNCTION_BODY, fn.body.loc)
    if fn.name != nil {
        p.validate_declared_symbol_name(fn.name.loc, p.symbols[fn.name.ref.inner_index].original_name)
    }
    fn.body.block.stmts = p.visit_stmts_and_prepend_temp_refs(fn.body.block.stmts, PrependTempRefsOpts { fn_body_loc: &fn.body.loc, kind: STMTS_FN_BODY })
    p.pop_scope()
    p.lower_function(&fn.is_async, &fn.args, fn.body.loc, &fn.body.block, nil, &fn.has_rest_arg, false)
    p.pop_scope()
    p.fn_or_arrow_data_visit = old_fn_or_arrow_data
    p.fn_only_data_visit = old_fn_only_data
}

function (mutable p: &Parser).record_export(loc: logger::Loc, alias_: string, ref: js_ast::Ref) {
    {
        let (name, ok) = p.named_exports[alias_]
        if ok {
            p.log.add_error_with_notes(&p.tracker, js_lexer::range_of_identifier(p.source, loc), fmt::sprintf("Multiple exports with the same name %q", alias_), ([logger::MsgData]) { p.tracker.msg_data(js_lexer::range_of_identifier(p.source, name.alias_loc), fmt::sprintf("The name %q was originally exported here:", alias_)) })
        } else {
            p.named_exports[alias_] = js_ast::NamedExport { alias_loc: loc, ref: ref }
        }
    }
}

function (p: &Parser).record_exported_binding(binding: js_ast::Binding) {
    when binding.data is {
        &js_ast::BMissing => {
        }
        &js_ast::BIdentifier as b => {
            p.record_export(binding.loc, p.symbols[b.ref.inner_index].original_name, b.ref)
        }
        &js_ast::BArray as b => {
            for item in b.items {
                p.record_exported_binding(item.binding)
            }
        }
        &js_ast::BObject as b => {
            for item_1 in b.properties {
                p.record_exported_binding(item_1.value)
            }
        }
        _ => {
            panic("Internal error")
        }
    }
}

struct ImportsExportsScanResult {
    stmts: [js_ast::Stmt],
    kept_import_equals: boolean,
    removed_import_equals: boolean,
}

// Returns true if this is an unused TypeScript import-equals statement
function (p: &Parser).check_for_unused_ts_import_equals(s: &js_ast::SLocal, mutable result: &ImportsExportsScanResult) -> boolean {
    if s.was_ts_import_equals and not s.is_export {
        let decl = s.decls[0]
        let mutable value = s.decls[0].value_or_nil
        loop {
            {
                let (dot, ok) = try_as<&js_ast::EDot>(value.data)
                if ok {
                    value = dot.target
                } else {
                    break
                }
            }
        }
        {
            let (id, ok_1) = try_as<&js_ast::EIdentifier>(value.data)
            if ok_1 {
                {
                    let ref = assert_as<&js_ast::BIdentifier>(decl.binding.data).ref
                    if p.symbols[ref.inner_index].use_count_estimate == 0 {
                        p.ignore_usage(id.ref)
                        result.removed_import_equals = true
                        return true
                    } else {
                        result.kept_import_equals = true
                    }
                }
            }
        }
    }
    return false
}

function (p: &Parser).scan_for_unused_ts_import_equals(mutable stmts: [js_ast::Stmt]) -> ImportsExportsScanResult {
    let mutable result: ImportsExportsScanResult = ImportsExportsScanResult {}
    _ = result
    let mutable stmts_end = 0
    for stmt in stmts {
        {
            let (s, ok) = try_as<&js_ast::SLocal>(stmt.data)
            if ok and p.check_for_unused_ts_import_equals(s, &result) {
                continue
            }
        }
        stmts[stmts_end] = stmt
        stmts_end += 1
    }
    result.stmts = stmts[..<stmts_end]
    return result
}

function (mutable p: &Parser).scan_for_imports_and_exports(mutable stmts: [js_ast::Stmt]) -> ImportsExportsScanResult {
    let mutable result: ImportsExportsScanResult = ImportsExportsScanResult {}
    _ = result
    let mutable stmts_end = 0
    for stmt in stmts {
        when stmt.data is {
            &js_ast::SImport as s => {
                let mutable record = &p.import_records[s.import_record_index]
                let keep_unused_imports = p.options.ts.parse and ((p.options.unused_import_flags_ts & config::UNUSED_IMPORT_KEEP_VALUES) != 0) and (p.options.mode != config::MODE_BUNDLE) and not p.options.minify_identifiers
                if ((record.flags & ast::ASSERT_TYPE_JSON) != 0) and (p.options.mode == config::MODE_BUNDLE) and (s.items != nil) {
                    for item in *s.items {
                        if p.options.ts.parse and (p.ts_use_counts[item.name.ref.inner_index] == 0) and ((p.options.unused_import_flags_ts & config::UNUSED_IMPORT_KEEP_VALUES) == 0) {
                            continue
                        }
                        if item.alias != "default" {
                            p.log.add_error_with_notes(&p.tracker, js_lexer::range_of_identifier(p.source, item.alias_loc), fmt::sprintf("Cannot use non-default import %q with a standard JSON module", item.alias), p.notes_for_assert_type_json(record, item.alias))
                        }
                    }
                }
                if (p.options.minify_syntax or p.options.ts.parse) and not keep_unused_imports {
                    let mutable found_imports = false
                    let mutable is_unused_in_type_script = true
                    if s.default_name != nil {
                        found_imports = true
                        let symbol = p.symbols[s.default_name.ref.inner_index]
                        if p.options.ts.parse and ((p.ts_use_counts[s.default_name.ref.inner_index] != 0) or ((p.options.unused_import_flags_ts & config::UNUSED_IMPORT_KEEP_VALUES) != 0)) {
                            is_unused_in_type_script = false
                        }
                        if (symbol.use_count_estimate == 0) and (p.options.ts.parse or not p.module_scope.contains_direct_eval) {
                            s.default_name = nil
                        }
                    }
                    if s.star_name_loc != nil {
                        found_imports = true
                        let symbol_1 = p.symbols[s.namespace_ref.inner_index]
                        if p.options.ts.parse and ((p.ts_use_counts[s.namespace_ref.inner_index] != 0) or ((p.options.unused_import_flags_ts & config::UNUSED_IMPORT_KEEP_VALUES) != 0)) {
                            is_unused_in_type_script = false
                        }
                        if (symbol_1.use_count_estimate == 0) and (p.options.ts.parse or not p.module_scope.contains_direct_eval) {
                            {
                                let (import_items, ok) = p.import_items_for_namespace[s.namespace_ref]
                                if ok and (import_items.entries.length() == 0) {
                                    s.star_name_loc = nil
                                }
                            }
                        }
                    }
                    if s.items != nil {
                        found_imports = true
                        let mutable items_end = 0
                        for item_1 in *s.items {
                            let symbol_2 = p.symbols[item_1.name.ref.inner_index]
                            if p.options.ts.parse and ((p.ts_use_counts[item_1.name.ref.inner_index] != 0) or ((p.options.unused_import_flags_ts & config::UNUSED_IMPORT_KEEP_VALUES) != 0)) {
                                is_unused_in_type_script = false
                            }
                            if (symbol_2.use_count_estimate != 0) or (not p.options.ts.parse and p.module_scope.contains_direct_eval) {
                                (*s.items)[items_end] = item_1
                                items_end += 1
                            }
                        }
                        if items_end == 0 {
                            s.items = nil
                        } else {
                            *s.items = (*s.items)[..<items_end]
                        }
                    }
                    if p.options.ts.parse and found_imports and is_unused_in_type_script and ((p.options.unused_import_flags_ts & config::UNUSED_IMPORT_KEEP_STMT) == 0) {
                        if not record.source_index.is_valid() and not record.copy_source_index.is_valid() {
                            record.flags |= ast::IS_UNUSED
                            continue
                        }
                    }
                }
                if p.options.mode != config::MODE_PASS_THROUGH {
                    if s.star_name_loc != nil {
                        {
                            let (import_items_1, ok_1) = p.import_items_for_namespace[s.namespace_ref]
                            if ok_1 and (import_items_1.entries.length() > 0) {
                                let mutable sorted = ([string])::with_capacity(import_items_1.entries.length())
                                for (alias_, _) in import_items_1.entries {
                                    sorted = sorted.appending(alias_)
                                }
                                sort::strings(sorted)
                                for alias__1 in sorted {
                                    let name = import_items_1.entries[alias__1]
                                    p.named_imports[name.ref] = js_ast::NamedImport { alias: alias__1, alias_loc: name.loc, namespace_ref: s.namespace_ref, import_record_index: s.import_record_index }
                                    p.symbols[name.ref.inner_index].namespace_alias = &js_ast::NamespaceAlias { namespace_ref: s.namespace_ref, alias: alias__1 }
                                    p.declared_symbols = p.declared_symbols.appending(js_ast::DeclaredSymbol { ref: name.ref, is_top_level: true })
                                }
                            }
                        }
                    }
                    if s.default_name != nil {
                        p.named_imports[s.default_name.ref] = js_ast::NamedImport { alias: "default", alias_loc: s.default_name.loc, namespace_ref: s.namespace_ref, import_record_index: s.import_record_index }
                    }
                    if s.star_name_loc != nil {
                        p.named_imports[s.namespace_ref] = js_ast::NamedImport { alias_is_star: true, alias_loc: *s.star_name_loc, namespace_ref: js_ast::invalid_ref, import_record_index: s.import_record_index }
                    }
                    if s.items != nil {
                        for item_2 in *s.items {
                            p.named_imports[item_2.name.ref] = js_ast::NamedImport { alias: item_2.alias, alias_loc: item_2.alias_loc, namespace_ref: s.namespace_ref, import_record_index: s.import_record_index }
                        }
                    }
                }
                p.import_records_for_current_part = p.import_records_for_current_part.appending(s.import_record_index)
                if s.star_name_loc != nil {
                    record.flags |= ast::CONTAINS_IMPORT_STAR
                }
                if s.default_name != nil {
                    record.flags |= ast::CONTAINS_DEFAULT_ALIAS
                } else if s.items != nil {
                    for item_3 in *s.items {
                        if item_3.alias == "default" {
                            record.flags |= ast::CONTAINS_DEFAULT_ALIAS
                        } else if item_3.alias == "__esModule" {
                            record.flags |= ast::CONTAINS_ES_MODULE_ALIAS
                        }
                    }
                }
            }
            &js_ast::SFunction as s => {
                if s.is_export {
                    p.record_export(s.fn.name.loc, p.symbols[s.fn.name.ref.inner_index].original_name, s.fn.name.ref)
                }
            }
            &js_ast::SClass as s => {
                if s.is_export {
                    p.record_export(s.class.name.loc, p.symbols[s.class.name.ref.inner_index].original_name, s.class.name.ref)
                }
            }
            &js_ast::SLocal as s => {
                if s.is_export {
                    for decl in s.decls {
                        p.record_exported_binding(decl.binding)
                    }
                }
                if p.check_for_unused_ts_import_equals(s, &result) {
                    continue
                }
            }
            &js_ast::SExportDefault as s => {
                p.record_export(s.default_name.loc, "default", s.default_name.ref)
            }
            &js_ast::SExportClause as s => {
                for item_4 in s.items {
                    p.record_export(item_4.alias_loc, item_4.alias, item_4.name.ref)
                }
            }
            &js_ast::SExportStar as s => {
                let mutable record_1 = &p.import_records[s.import_record_index]
                p.import_records_for_current_part = p.import_records_for_current_part.appending(s.import_record_index)
                if s.alias != nil {
                    p.named_imports[s.namespace_ref] = js_ast::NamedImport { alias_is_star: true, alias_loc: s.alias.loc, namespace_ref: js_ast::invalid_ref, import_record_index: s.import_record_index, is_exported: true }
                    p.record_export(s.alias.loc, s.alias.original_name, s.namespace_ref)
                    record_1.flags |= ast::CONTAINS_IMPORT_STAR
                } else {
                    p.export_star_import_records = p.export_star_import_records.appending(s.import_record_index)
                }
            }
            &js_ast::SExportFrom as s => {
                let mutable record_2 = &p.import_records[s.import_record_index]
                p.import_records_for_current_part = p.import_records_for_current_part.appending(s.import_record_index)
                for item_5 in s.items {
                    p.named_imports[item_5.name.ref] = js_ast::NamedImport { alias: item_5.original_name, alias_loc: item_5.name.loc, namespace_ref: s.namespace_ref, import_record_index: s.import_record_index, is_exported: true }
                    p.record_export(item_5.name.loc, item_5.alias, item_5.name.ref)
                    if item_5.original_name == "default" {
                        record_2.flags |= ast::CONTAINS_DEFAULT_ALIAS
                    } else if item_5.original_name == "__esModule" {
                        record_2.flags |= ast::CONTAINS_ES_MODULE_ALIAS
                    }
                }
                if ((record_2.flags & ast::ASSERT_TYPE_JSON) != 0) and (p.options.mode == config::MODE_BUNDLE) {
                    for item_6 in s.items {
                        if item_6.original_name != "default" {
                            p.log.add_error_with_notes(&p.tracker, js_lexer::range_of_identifier(p.source, item_6.name.loc), fmt::sprintf("Cannot use non-default import %q with a standard JSON module", item_6.original_name), p.notes_for_assert_type_json(record_2, item_6.original_name))
                        }
                    }
                }
            }
        }
        stmts[stmts_end] = stmt
        stmts_end += 1
    }
    result.stmts = stmts[..<stmts_end]
    return result
}

function (mutable p: &Parser).append_part(mutable parts: [js_ast::Part], stmts: [js_ast::Stmt]) -> [js_ast::Part] {
    p.symbol_uses = ({js_ast::Ref: js_ast::SymbolUse})::new()
    p.import_symbol_property_uses = nil
    p.symbol_call_uses = nil
    p.declared_symbols = nil
    p.import_records_for_current_part = nil
    p.scopes_for_current_part = nil
    let mutable part = js_ast::Part { stmts: p.visit_stmts_and_prepend_temp_refs(stmts, PrependTempRefsOpts {}), symbol_uses: p.symbol_uses }
    if p.relocated_top_level_vars.length() > 0 {
        let mutable already_declared = ({js_ast::Ref: boolean})::new()
        for local in p.relocated_top_level_vars {
            loop {
                let link = p.symbols[local.ref.inner_index].link
                if link == js_ast::invalid_ref {
                    break
                }
                local.ref = link
            }
            if not already_declared[local.ref] {
                already_declared[local.ref] = true
                part.stmts = part.stmts.appending(js_ast::Stmt { loc: local.loc, data: &js_ast::SLocal { decls: ([js_ast::Decl]) { js_ast::Decl { binding: js_ast::Binding { loc: local.loc, data: &js_ast::BIdentifier { ref: local.ref } } } } } })
            }
        }
        p.relocated_top_level_vars = nil
    }
    if part.stmts.length() > 0 {
        let mutable flags: js_ast::StmtsCanBeRemovedIfUnusedFlags = 0
        if p.options.mode == config::MODE_PASS_THROUGH {
            flags |= js_ast::KEEP_EXPORT_CLAUSES
        }
        part.can_be_removed_if_unused = js_ast::stmts_can_be_removed_if_unused(part.stmts, flags, p.is_unbound)
        part.declared_symbols = p.declared_symbols
        part.import_record_indices = p.import_records_for_current_part
        part.import_symbol_property_uses = p.import_symbol_property_uses
        part.symbol_call_uses = p.symbol_call_uses
        part.scopes = p.scopes_for_current_part
        parts = parts.appending(part)
    }
    return parts
}

function new_parser(log: logger::Log, source: logger::Source, lexer: js_lexer::Lexer, mutable options: &Options) -> &Parser {
    if options.defines == nil {
        let default_defines = config::process_defines(nil)
        options.defines = &default_defines
    }
    let mutable p = &Parser { log: log, source: source, tracker: logger::make_line_column_tracker(&source), lexer: lexer, allow_in: true, options: *options, runtime_imports: ({string: js_ast::LocRef})::new(), promise_ref: js_ast::invalid_ref, reg_exp_ref: js_ast::invalid_ref, after_arrow_body_loc: logger::Loc { start: -1 }, first_jsx_element_loc: logger::Loc { start: -1 }, import_meta_ref: js_ast::invalid_ref, super_ctor_ref: js_ast::invalid_ref, weak_map_ref: js_ast::invalid_ref, weak_set_ref: js_ast::invalid_ref, private_getters: ({js_ast::Ref: js_ast::Ref})::new(), private_setters: ({js_ast::Ref: js_ast::Ref})::new(), ref_to_ts_namespace_member_data: ({js_ast::Ref: js_ast::TSNamespaceMemberData})::new(), emitted_namespace_vars: ({js_ast::Ref: boolean})::new(), is_exported_inside_namespace: ({js_ast::Ref: js_ast::Ref})::new(), local_type_names: ({string: boolean})::new(), import_items_for_namespace: ({js_ast::Ref: NamespaceImportItems})::new(), is_import_item: ({js_ast::Ref: boolean})::new(), named_imports: ({js_ast::Ref: js_ast::NamedImport})::new(), named_exports: ({string: js_ast::NamedExport})::new(), jsx_runtime_imports: ({string: js_ast::LocRef})::new(), jsx_legacy_imports: ({string: js_ast::LocRef})::new(), suppress_warnings_about_weird_code: helpers::is_inside_node_modules(source.key_path.text) }
    if not options.minify_whitespace {
        p.expr_comments = ({logger::Loc: [string]})::new()
    }
    p.is_unbound = function(ref: js_ast::Ref) -> boolean {
        return p.symbols[ref.inner_index].kind == js_ast::SYMBOL_UNBOUND
    }
    p.push_scope_for_parse_pass(js_ast::SCOPE_ENTRY, logger::Loc { start: LOC_MODULE_SCOPE })
    return p
}

let default_jsx_factory = ([string]) { "React", "createElement" }

let default_jsx_fragment = ([string]) { "React", "Fragment" }

const DEFAULT_JSX_IMPORT_SOURCE = "react"

export function parse(log: logger::Log, source: logger::Source, mutable options: Options) -> (js_ast::AST, boolean) {
    let mutable result: js_ast::AST = js_ast::AST {}
    let mutable ok: boolean = false
    function() {
        ok = true
        defer function() {
            let r = recover()
            {
                let (_, is_lexer_panic) = try_as<js_lexer::LexerPanic>(r)
                if is_lexer_panic {
                    ok = false
                } else if r != nil {
                    panic(r)
                }
            }
        }()
        if options.jsx.factory.parts.length() == 0 {
            options.jsx.factory = config::DefineExpr { parts: default_jsx_factory }
        }
        if (options.jsx.fragment.parts.length() == 0) and (options.jsx.fragment.constant == nil) {
            options.jsx.fragment = config::DefineExpr { parts: default_jsx_fragment }
        }
        if options.jsx.import_source.length() == 0 {
            options.jsx.import_source = DEFAULT_JSX_IMPORT_SOURCE
        }
        if not options.ts.parse {
            options.use_define_for_class_fields = config::TRUE
        } else if options.use_define_for_class_fields == config::UNSPECIFIED {
            if (options.target_from_api == config::TARGET_WAS_CONFIGURED_AND_AT_LEAST_ES2022) or ((options.ts_target != nil) and options.ts_target.target_is_at_least_es2022) {
                options.use_define_for_class_fields = config::TRUE
            } else {
                options.use_define_for_class_fields = config::FALSE
            }
        }
        if (options.target_from_api == config::TARGET_WAS_UNCONFIGURED) and (options.ts_target != nil) {
            options.unsupported_js_features |= options.ts_target.unsupported_js_features
            options.unsupported_js_features = options.unsupported_js_features.apply_overrides(options.unsupported_js_feature_overrides, options.unsupported_js_feature_overrides_mask)
        }
        let mutable p = new_parser(log, source, js_lexer::new_lexer(log, source, options.ts), &options)
        let mutable hashbang = ""
        if p.lexer.token == js_lexer::T_HASHBANG {
            hashbang = p.lexer.identifier.string
            p.lexer.next()
        }
        p.fn_or_arrow_data_parse.await = ALLOW_EXPR
        p.fn_or_arrow_data_parse.is_top_level = true
        let mutable stmts = p.parse_stmts_up_to(js_lexer::T_END_OF_FILE, ParseStmtOpts { is_module_scope: true, allow_directive_prologue: true })
        p.prepare_for_visit_pass()
        let mutable directives: [string] = nil
        {
            let ts_always_strict = p.options.ts_always_strict
            if (ts_always_strict != nil) and ts_always_strict.value {
                directives = directives.appending("use strict")
            }
        }
        {
            let mutable total_count = 0
            let mutable kept_count = 0
            for stmt in stmts {
                when stmt.data is {
                    &js_ast::SComment => {
                        stmts[kept_count] = stmt
                        kept_count += 1
                        total_count += 1
                        continue
                    }
                    &js_ast::SDirective as s => {
                        if p.is_strict_mode() and (s.legacy_octal_loc.start > 0) {
                            p.mark_strict_mode_feature(LEGACY_OCTAL_ESCAPE, p.source.range_of_legacy_octal_escape(s.legacy_octal_loc), "")
                        }
                        let directive = helpers::utf16_to_string(s.value)
                        let mutable found = false
                        for existing in directives {
                            if existing == directive {
                                found = true
                                break
                            }
                        }
                        if not found {
                            directives = directives.appending(directive)
                        }
                        total_count += 1
                        continue
                    }
                }
                break
            }
            if kept_count < total_count {
                stmts = stmts[..<kept_count].extend(stmts[total_count..])
            }
        }
        let ns_export_part = js_ast::Part { symbol_uses: ({js_ast::Ref: js_ast::SymbolUse})::new(), can_be_removed_if_unused: true }
        let mutable before = ([js_ast::Part]) { ns_export_part }
        let mutable parts: [js_ast::Part] = nil
        let mutable after: [js_ast::Part] = nil
        for file in p.options.injected_files {
            let mutable exports_no_conflict = ([string])::with_capacity(file.exports.length())
            let mutable symbols = ({string: js_ast::LocRef})::new()
            if file.define_name != "" {
                let ref = p.new_symbol(js_ast::SYMBOL_OTHER, file.define_name)
                p.module_scope.generated = p.module_scope.generated.appending(ref)
                symbols["default"] = js_ast::LocRef { ref: ref }
                exports_no_conflict = exports_no_conflict.appending("default")
                p.injected_define_symbols = p.injected_define_symbols.appending(ref)
            } else {
                label 'next_export:
                for export_ in file.exports {
                    {
                        let (_, mutable ok_1) = p.module_scope.members[export_.alias]
                        if ok_1 {
                            continue
                        }
                    }
                    let mutable parts_1 = strings::split(export_.alias, ".")
                    for part in parts_1 {
                        if not js_ast::is_identifier(part) {
                            continue 'next_export
                        }
                    }
                    let ref_1 = p.new_symbol(js_ast::SYMBOL_INJECTED, export_.alias)
                    symbols[export_.alias] = js_ast::LocRef { ref: ref_1 }
                    if parts_1.length() == 1 {
                        p.module_scope.members[export_.alias] = js_ast::ScopeMember { ref: ref_1 }
                    } else {
                        if p.injected_dot_names == nil {
                            p.injected_dot_names = ({string: [InjectedDotName]})::new()
                        }
                        let tail = parts_1[parts_1.length() - 1]
                        p.injected_dot_names[tail] = p.injected_dot_names[tail].appending(InjectedDotName { parts: parts_1, injected_define_index: (p.injected_define_symbols.length() as uint32) })
                        p.injected_define_symbols = p.injected_define_symbols.appending(ref_1)
                    }
                    exports_no_conflict = exports_no_conflict.appending(export_.alias)
                    if p.injected_symbol_sources == nil {
                        p.injected_symbol_sources = ({js_ast::Ref: InjectedSymbolSource})::new()
                    }
                    p.injected_symbol_sources[ref_1] = InjectedSymbolSource { source: file.source, loc: export_.loc }
                }
            }
            if file.is_copy_loader {
                before = p.generate_import_stmt(file.source.key_path.text, exports_no_conflict, before, symbols, nil, &file.source.index)
            } else {
                before = p.generate_import_stmt(file.source.key_path.text, exports_no_conflict, before, symbols, &file.source.index, nil)
            }
        }
        if not p.options.tree_shaking {
            parts = p.append_part(parts, stmts)
        } else {
            let mutable preprocessed_enums: {integer: [js_ast::Part]} = nil
            if p.scopes_in_order_for_enum != nil {
                for (i, stmt_1) in stmts {
                    {
                        let (_, mutable ok_2) = try_as<&js_ast::SEnum>(stmt_1.data)
                        if ok_2 {
                            if preprocessed_enums == nil {
                                preprocessed_enums = ({integer: [js_ast::Part]})::new()
                            }
                            let old_scopes_in_order = p.scopes_in_order
                            p.scopes_in_order = p.scopes_in_order_for_enum[stmt_1.loc]
                            preprocessed_enums[i] = p.append_part(nil, ([js_ast::Stmt]) { stmt_1 })
                            p.scopes_in_order = old_scopes_in_order
                        }
                    }
                }
            }
            for (i_1, stmt_2) in stmts {
                when stmt_2.data is {
                    &js_ast::SLocal as s_1 => {
                        for decl in s_1.decls {
                            let mutable clone = *s_1
                            clone.decls = ([js_ast::Decl]) { decl }
                            parts = p.append_part(parts, ([js_ast::Stmt]) { js_ast::Stmt { loc: stmt_2.loc, data: &clone } })
                        }
                    }
                    &js_ast::SImport | &js_ast::SExportFrom | &js_ast::SExportStar => {
                        if p.options.mode != config::MODE_PASS_THROUGH {
                            before = p.append_part(before, ([js_ast::Stmt]) { stmt_2 })
                        } else {
                            parts = p.append_part(parts, ([js_ast::Stmt]) { stmt_2 })
                        }
                    }
                    &js_ast::SExportEquals => {
                        after = p.append_part(after, ([js_ast::Stmt]) { stmt_2 })
                    }
                    &js_ast::SEnum => {
                        parts = parts.extend(preprocessed_enums[i_1])
                        p.scopes_in_order = p.scopes_in_order[p.scopes_in_order_for_enum[stmt_2.loc].length()..]
                    }
                    _ => {
                        parts = p.append_part(parts, ([js_ast::Stmt]) { stmt_2 })
                    }
                }
            }
        }
        if p.import_meta_ref != js_ast::invalid_ref {
            let import_meta_stmt = js_ast::Stmt { data: &js_ast::SLocal { kind: p.select_local_kind(js_ast::LOCAL_CONST), decls: ([js_ast::Decl]) { js_ast::Decl { binding: js_ast::Binding { data: &js_ast::BIdentifier { ref: p.import_meta_ref } }, value_or_nil: js_ast::Expr { data: &js_ast::EObject {} } } } } }
            before = before.appending(js_ast::Part { stmts: ([js_ast::Stmt]) { import_meta_stmt }, symbol_uses: ({js_ast::Ref: js_ast::SymbolUse})::new(), declared_symbols: ([js_ast::DeclaredSymbol]) { js_ast::DeclaredSymbol { ref: p.import_meta_ref, is_top_level: true } }, can_be_removed_if_unused: true })
        }
        p.pop_scope()
        result = p.to_ast(before, parts, after, hashbang, directives)
        result.source_map_comment = p.lexer.source_mapping_url
        return
    }()
    return (result, ok)
}

export function lazy_export_ast(log: logger::Log, source: logger::Source, options: Options, mutable expr: js_ast::Expr, api_call: string) -> js_ast::AST {
    let mutable p = new_parser(log, source, js_lexer::Lexer {}, &options)
    p.prepare_for_visit_pass()
    if api_call != "" {
        p.symbol_uses = ({js_ast::Ref: js_ast::SymbolUse})::new()
        expr = p.call_runtime(expr.loc, api_call, ([js_ast::Expr]) { expr })
    }
    let ns_export_part = js_ast::Part { symbol_uses: ({js_ast::Ref: js_ast::SymbolUse})::new(), can_be_removed_if_unused: true }
    let part = js_ast::Part { stmts: ([js_ast::Stmt]) { js_ast::Stmt { loc: expr.loc, data: &js_ast::SLazyExport { value: expr } } }, symbol_uses: p.symbol_uses }
    p.symbol_uses = nil
    let mutable ast_1 = p.to_ast(nil, ([js_ast::Part]) { ns_export_part, part }, nil, "", nil)
    ast_1.has_lazy_export = true
    return ast_1
}

export function parse_define_expr_or_json(text: string) -> (config::DefineExpr, js_ast::E) {
    if text == "" {
        return (config::DefineExpr {}, nil)
    }
    let mutable parts = strings::split(text, ".")
    for (i, part) in parts {
        if not js_ast::is_identifier(part) {
            parts = nil
            break
        }
        if i == 0 {
            {
                let (token, ok) = js_lexer::keywords[part]
                if ok and (token != js_lexer::T_NULL) and (token != js_lexer::T_THIS) and ((token != js_lexer::T_IMPORT) or (parts.length() < 2) or (parts[1] != "meta")) {
                    parts = nil
                    break
                }
            }
        }
    }
    if parts != nil {
        return (config::DefineExpr { parts: parts }, nil)
    }
    let log = logger::new_defer_log(logger::DEFER_LOG_NO_VERBOSE_OR_DEBUG, nil)
    let (expr, ok_1) = parse_json(log, logger::Source { contents: text }, JSONOptions {})
    if not ok_1 {
        return (config::DefineExpr {}, nil)
    }
    when expr.data is {
        &js_ast::ENull | &js_ast::EBoolean | &js_ast::EString | &js_ast::ENumber => {
            return (config::DefineExpr { constant: expr.data }, nil)
        }
    }
    return (config::DefineExpr {}, expr.data)
}

type WhyESM = uint8

const WHY_ESM_UNKNOWN: WhyESM = 0
const WHY_ESM_EXPORT_KEYWORD: WhyESM = 1
const WHY_ESM_IMPORT_META: WhyESM = 2
const WHY_ESM_TOP_LEVEL_AWAIT: WhyESM = 3
const WHY_ESM_FILE_MJS: WhyESM = 4
const WHY_ESM_FILE_MTS: WhyESM = 5
const WHY_ESM_TYPE_MODULE_PACKAGE_JSON: WhyESM = 6
const WHY_ESM_IMPORT_STATEMENT: WhyESM = 7

// Say why this the current file is being considered an ES module
function (p: &Parser).why_es_module() -> (WhyESM, [logger::MsgData]) {
    let because = "This file is considered to be an ECMAScript module because"
    when {
        (p.esm_export_keyword.len > 0) => {
            return (WHY_ESM_EXPORT_KEYWORD, ([logger::MsgData]) { p.tracker.msg_data(p.esm_export_keyword, because + " of the \"export\" keyword here:") })
        }
        (p.esm_import_meta.len > 0) => {
            return (WHY_ESM_IMPORT_META, ([logger::MsgData]) { p.tracker.msg_data(p.esm_import_meta, because + " of the use of \"import.meta\" here:") })
        }
        (p.top_level_await_keyword.len > 0) => {
            return (WHY_ESM_TOP_LEVEL_AWAIT, ([logger::MsgData]) { p.tracker.msg_data(p.top_level_await_keyword, because + " of the top-level \"await\" keyword here:") })
        }
        (p.options.module_type_data.type == js_ast::MODULE_ESM_MJS) => {
            return (WHY_ESM_FILE_MJS, ([logger::MsgData]) { logger::MsgData { text: because + " the file name ends in \".mjs\"." } })
        }
        (p.options.module_type_data.type == js_ast::MODULE_ESM_MTS) => {
            return (WHY_ESM_FILE_MTS, ([logger::MsgData]) { logger::MsgData { text: because + " the file name ends in \".mts\"." } })
        }
        (p.options.module_type_data.type == js_ast::MODULE_ESM_PACKAGE_JSON) => {
            let tracker = logger::make_line_column_tracker(p.options.module_type_data.source)
            return (WHY_ESM_TYPE_MODULE_PACKAGE_JSON, ([logger::MsgData]) { tracker.msg_data(p.options.module_type_data.range, because + " the enclosing \"package.json\" file sets the type of this file to \"module\":") })
        }
        (p.esm_import_statement_keyword.len > 0) => {
            return (WHY_ESM_IMPORT_STATEMENT, ([logger::MsgData]) { p.tracker.msg_data(p.esm_import_statement_keyword, because + " of the \"import\" keyword here:") })
        }
    }
    return (WHY_ESM_UNKNOWN, nil)
}

function (mutable p: &Parser).prepare_for_visit_pass() {
    p.push_scope_for_visit_pass(js_ast::SCOPE_ENTRY, logger::Loc { start: LOC_MODULE_SCOPE })
    p.fn_or_arrow_data_visit.is_outside_fn_or_arrow = true
    p.module_scope = p.current_scope
    {
        let ts_always_strict = p.options.ts_always_strict
        if (ts_always_strict != nil) and ts_always_strict.value {
            p.current_scope.strict_mode = js_ast::IMPLICIT_STRICT_MODE_TS_ALWAYS_STRICT
        }
    }
    p.is_file_considered_to_have_esm_exports = (p.esm_export_keyword.len > 0) or (p.esm_import_meta.len > 0) or (p.top_level_await_keyword.len > 0) or p.options.module_type_data.type.is_esm()
    p.is_file_considered_esm = p.is_file_considered_to_have_esm_exports or (p.esm_import_statement_keyword.len > 0)
    if p.is_file_considered_esm and (p.lexer.legacy_html_comment_range.len > 0) {
        let (_, notes) = p.why_es_module()
        p.log.add_error_with_notes(&p.tracker, p.lexer.legacy_html_comment_range, "Legacy HTML single-line comments are not allowed in ECMAScript modules", notes)
    }
    if p.is_file_considered_esm {
        p.module_scope.recursive_set_strict_mode(js_ast::IMPLICIT_STRICT_MODE_ESM)
    }
    p.hoist_symbols(p.module_scope)
    if p.options.mode != config::MODE_PASS_THROUGH {
        p.require_ref = p.declare_common_js_symbol(js_ast::SYMBOL_UNBOUND, "require")
    } else {
        p.require_ref = p.new_symbol(js_ast::SYMBOL_UNBOUND, "require")
    }
    if (p.options.mode != config::MODE_PASS_THROUGH) and not p.is_file_considered_to_have_esm_exports {
        p.exports_ref = p.declare_common_js_symbol(js_ast::SYMBOL_HOISTED, "exports")
        p.module_ref = p.declare_common_js_symbol(js_ast::SYMBOL_HOISTED, "module")
    } else {
        p.exports_ref = p.new_symbol(js_ast::SYMBOL_HOISTED, "exports")
        p.module_ref = p.new_symbol(js_ast::SYMBOL_HOISTED, "module")
    }
    if p.options.jsx.parse {
        {
            let jsx_runtime = p.lexer.jsx_runtime_pragma_comment
            if jsx_runtime.text != "" {
                if jsx_runtime.text == "automatic" {
                    p.options.jsx.automatic_runtime = true
                } else if jsx_runtime.text == "classic" {
                    p.options.jsx.automatic_runtime = false
                } else {
                    p.log.add_id_with_notes(logger::MSG_ID_JS_UNSUPPORTED_JSX_COMMENT, logger::WARNING, &p.tracker, jsx_runtime.range, fmt::sprintf("Invalid JSX runtime: %q", jsx_runtime.text), ([logger::MsgData]) { logger::MsgData { text: "The JSX runtime can only be set to either \"classic\" or \"automatic\"." } })
                }
            }
        }
        {
            let jsx_factory = p.lexer.jsx_factory_pragma_comment
            if jsx_factory.text != "" {
                if p.options.jsx.automatic_runtime {
                    p.log.add_id(logger::MSG_ID_JS_UNSUPPORTED_JSX_COMMENT, logger::WARNING, &p.tracker, jsx_factory.range, "The JSX factory cannot be set when using React's \"automatic\" JSX transform")
                } else {
                    {
                        let (expr, _) = parse_define_expr_or_json(jsx_factory.text)
                        if expr.parts.length() > 0 {
                            p.options.jsx.factory = expr
                        } else {
                            p.log.add_id(logger::MSG_ID_JS_UNSUPPORTED_JSX_COMMENT, logger::WARNING, &p.tracker, jsx_factory.range, fmt::sprintf("Invalid JSX factory: %s", jsx_factory.text))
                        }
                    }
                }
            }
        }
        {
            let jsx_fragment = p.lexer.jsx_fragment_pragma_comment
            if jsx_fragment.text != "" {
                if p.options.jsx.automatic_runtime {
                    p.log.add_id(logger::MSG_ID_JS_UNSUPPORTED_JSX_COMMENT, logger::WARNING, &p.tracker, jsx_fragment.range, "The JSX fragment cannot be set when using React's \"automatic\" JSX transform")
                } else {
                    {
                        let (expr_1, _) = parse_define_expr_or_json(jsx_fragment.text)
                        if (expr_1.parts.length() > 0) or (expr_1.constant != nil) {
                            p.options.jsx.fragment = expr_1
                        } else {
                            p.log.add_id(logger::MSG_ID_JS_UNSUPPORTED_JSX_COMMENT, logger::WARNING, &p.tracker, jsx_fragment.range, fmt::sprintf("Invalid JSX fragment: %s", jsx_fragment.text))
                        }
                    }
                }
            }
        }
        {
            let jsx_import_source = p.lexer.jsx_import_source_pragma_comment
            if jsx_import_source.text != "" {
                if not p.options.jsx.automatic_runtime {
                    p.log.add_id_with_notes(logger::MSG_ID_JS_UNSUPPORTED_JSX_COMMENT, logger::WARNING, &p.tracker, jsx_import_source.range, fmt::sprintf("The JSX import source cannot be set without also enabling React's \"automatic\" JSX transform"), ([logger::MsgData]) { logger::MsgData { text: "You can enable React's \"automatic\" JSX transform for this file by using a \"@jsxRuntime automatic\" comment." } })
                } else {
                    p.options.jsx.import_source = jsx_import_source.text
                }
            }
        }
    }
    if (p.current_scope.strict_mode == js_ast::SLOPPY_MODE) and p.options.jsx.automatic_runtime and (p.first_jsx_element_loc.start != -1) {
        p.current_scope.strict_mode = js_ast::IMPLICIT_STRICT_MODE_JSX_AUTOMATIC_RUNTIME
    }
}

function (mutable p: &Parser).declare_common_js_symbol(kind: js_ast::SymbolKind, name: string) -> js_ast::Ref {
    let (member, ok) = p.module_scope.members[name]
    if ok and (p.symbols[member.ref.inner_index].kind == js_ast::SYMBOL_HOISTED) and (kind == js_ast::SYMBOL_HOISTED) and not p.is_file_considered_to_have_esm_exports {
        return member.ref
    }
    let ref = p.new_symbol(kind, name)
    if not ok {
        p.module_scope.members[name] = js_ast::ScopeMember { ref: ref, loc: logger::Loc { start: -1 } }
        return ref
    }
    p.module_scope.generated = p.module_scope.generated.appending(ref)
    return ref
}

// Compute a character frequency histogram for everything that's not a bound
// symbol. This is used to modify how minified names are generated for slightly
// better gzip compression. Even though it's a very small win, we still do it
// because it's simple to do and very cheap to compute.
function (p: &Parser).compute_character_frequency() -> &js_ast::CharFreq {
    if not p.options.minify_identifiers or (p.source.index == runtime::SOURCE_INDEX) {
        return nil
    }
    let char_freq = (function() -> &js_ast::CharFreq { let mutable v = js_ast::CharFreq {}; return &v })()
    char_freq.scan(p.source.contents, 1)
    for comment_range in p.lexer.all_comments {
        char_freq.scan(p.source.text_for_range(comment_range), -1)
    }
    for record in p.import_records {
        if not record.source_index.is_valid() {
            char_freq.scan(record.path.text, -1)
        }
    }
    let mutable visit: (&js_ast::Scope) -> unit = nil
    visit = function(scope: &js_ast::Scope) {
        for (_, member) in scope.members {
            let symbol = &p.symbols[member.ref.inner_index]
            if symbol.slot_namespace() != js_ast::SLOT_MUST_NOT_BE_RENAMED {
                char_freq.scan(symbol.original_name, -(symbol.use_count_estimate as int32))
            }
        }
        if scope.label.ref != js_ast::invalid_ref {
            let symbol_1 = &p.symbols[scope.label.ref.inner_index]
            if symbol_1.slot_namespace() != js_ast::SLOT_MUST_NOT_BE_RENAMED {
                char_freq.scan(symbol_1.original_name, -(symbol_1.use_count_estimate as int32) - 1)
            }
        }
        for child in scope.children {
            visit(child)
        }
    }
    visit(p.module_scope)
    for (_, ref) in p.mangled_props {
        let symbol_2 = &p.symbols[ref.inner_index]
        char_freq.scan(symbol_2.original_name, -(symbol_2.use_count_estimate as int32))
    }
    return char_freq
}

function (mutable p: &Parser).generate_import_stmt(path: string, imports: [string], parts: [js_ast::Part], symbols: {string: js_ast::LocRef}, source_index: &uint32, copy_source_index: &uint32) -> [js_ast::Part] {
    let mutable loc: logger::Loc = logger::Loc {}
    let mutable is_first = true
    for (_, it) in symbols {
        if is_first or (it.loc.start < loc.start) {
            loc = it.loc
        }
        is_first = false
    }
    let namespace_ref = p.new_symbol(js_ast::SYMBOL_OTHER, "import_" + js_ast::generate_non_unique_name_from_path(path))
    p.module_scope.generated = p.module_scope.generated.appending(namespace_ref)
    let mutable declared_symbols = ([js_ast::DeclaredSymbol])::with_length(1 + imports.length())
    let mutable clause_items = ([js_ast::ClauseItem])::with_length(imports.length())
    let import_record_index = p.add_import_record(ast::IMPORT_STMT, loc, path, nil, 0)
    if source_index != nil {
        p.import_records[import_record_index].source_index = ast::make_index32(*source_index)
    }
    if copy_source_index != nil {
        p.import_records[import_record_index].copy_source_index = ast::make_index32(*copy_source_index)
    }
    declared_symbols[0] = js_ast::DeclaredSymbol { ref: namespace_ref, is_top_level: true }
    for (i, alias_) in imports {
        let it_1 = symbols[alias_]
        declared_symbols[i + 1] = js_ast::DeclaredSymbol { ref: it_1.ref, is_top_level: true }
        clause_items[i] = js_ast::ClauseItem { alias: alias_, alias_loc: it_1.loc, name: js_ast::LocRef { loc: it_1.loc, ref: it_1.ref } }
        p.is_import_item[it_1.ref] = true
        p.named_imports[it_1.ref] = js_ast::NamedImport { alias: alias_, alias_loc: it_1.loc, namespace_ref: namespace_ref, import_record_index: import_record_index }
    }
    return parts.appending(js_ast::Part { declared_symbols: declared_symbols, import_record_indices: ([uint32]) { import_record_index }, stmts: ([js_ast::Stmt]) { js_ast::Stmt { loc: loc, data: &js_ast::SImport { namespace_ref: namespace_ref, items: &clause_items, import_record_index: import_record_index, is_single_line: true } } } })
}

// Sort the keys for determinism
function sorted_keys_of_map_string_loc_ref(in: {string: js_ast::LocRef}) -> [string] {
    let mutable keys = ([string])::with_capacity(in.length())
    for (key, _) in in {
        keys = keys.appending(key)
    }
    sort::strings(keys)
    return keys
}

function (mutable p: &Parser).to_ast(mutable before: [js_ast::Part], mutable parts: [js_ast::Part], after: [js_ast::Part], hashbang: string, directives: [string]) -> js_ast::AST {
    if (p.runtime_imports.length() > 0) and not p.options.omit_runtime_for_tests {
        let keys = sorted_keys_of_map_string_loc_ref(p.runtime_imports)
        let source_index = runtime::SOURCE_INDEX
        before = p.generate_import_stmt("<runtime>", keys, before, p.runtime_imports, &source_index, nil)
    }
    if (p.jsx_runtime_imports.length() > 0) and not p.options.omit_jsx_runtime_for_tests {
        let keys_1 = sorted_keys_of_map_string_loc_ref(p.jsx_runtime_imports)
        let mutable path = p.options.jsx.import_source
        if p.options.jsx.development {
            path = path + "/jsx-dev-runtime"
        } else {
            path = path + "/jsx-runtime"
        }
        before = p.generate_import_stmt(path, keys_1, before, p.jsx_runtime_imports, nil, nil)
    }
    if (p.jsx_legacy_imports.length() > 0) and not p.options.omit_jsx_runtime_for_tests {
        let keys_2 = sorted_keys_of_map_string_loc_ref(p.jsx_legacy_imports)
        let mutable path_1 = p.options.jsx.import_source
        before = p.generate_import_stmt(path_1, keys_2, before, p.jsx_legacy_imports, nil, nil)
    }
    if before.length() > 0 {
        parts = before.extend(parts)
    }
    parts = parts.extend(after)
    let mutable kept_import_equals = false
    let mutable removed_import_equals = false
    let mutable parts_end = 0
    for (part_index, part) in parts {
        p.import_records_for_current_part = nil
        p.declared_symbols = nil
        let result = p.scan_for_imports_and_exports(part.stmts)
        part.stmts = result.stmts
        kept_import_equals = kept_import_equals or result.kept_import_equals
        removed_import_equals = removed_import_equals or result.removed_import_equals
        part.import_record_indices = part.import_record_indices.extend(p.import_records_for_current_part)
        part.declared_symbols = part.declared_symbols.extend(p.declared_symbols)
        if (part.stmts.length() > 0) or ((part_index as uint32) == js_ast::NS_EXPORT_PART_INDEX) {
            if p.module_scope.contains_direct_eval and (part.declared_symbols.length() > 0) {
                part.can_be_removed_if_unused = false
            }
            parts[parts_end] = part
            parts_end += 1
        }
    }
    parts = parts[..<parts_end]
    while kept_import_equals and removed_import_equals {
        kept_import_equals = false
        removed_import_equals = false
        let mutable parts_end_1 = 0
        for (part_index_1, part_1) in parts {
            let result_1 = p.scan_for_unused_ts_import_equals(part_1.stmts)
            part_1.stmts = result_1.stmts
            kept_import_equals = kept_import_equals or result_1.kept_import_equals
            removed_import_equals = removed_import_equals or result_1.removed_import_equals
            if (part_1.stmts.length() > 0) or ((part_index_1 as uint32) == js_ast::NS_EXPORT_PART_INDEX) {
                parts[parts_end_1] = part_1
                parts_end_1 += 1
            }
        }
        parts = parts[..<parts_end_1]
    }
    for part_2 in parts {
        for stmt in part_2.stmts {
            {
                let (s, ok) = try_as<&js_ast::SExportClause>(stmt.data)
                if ok {
                    for item in s.items {
                        {
                            let (mutable named_import, ok_1) = p.named_imports[item.name.ref]
                            if ok_1 {
                                named_import.is_exported = true
                                p.named_imports[item.name.ref] = named_import
                            }
                        }
                    }
                }
            }
        }
    }
    {
        p.top_level_symbol_to_parts = ({js_ast::Ref: [uint32]})::new()
        for (part_index_2, part_3) in parts {
            for declared in part_3.declared_symbols {
                if declared.is_top_level {
                    let mutable ref = declared.ref
                    while p.symbols[ref.inner_index].link != js_ast::invalid_ref {
                        ref = p.symbols[ref.inner_index].link
                    }
                    p.top_level_symbol_to_parts[ref] = p.top_level_symbol_to_parts[ref].appending((part_index_2 as uint32))
                }
            }
        }
        p.top_level_symbol_to_parts[p.exports_ref] = p.top_level_symbol_to_parts[p.exports_ref].appending(js_ast::NS_EXPORT_PART_INDEX)
    }
    let wrapper_ref = p.new_symbol(js_ast::SYMBOL_OTHER, "require_" + p.source.identifier_name)
    let mutable nested_scope_slot_counts: js_ast::SlotCounts = js_ast::SlotCounts::zero()
    if p.options.minify_identifiers {
        nested_scope_slot_counts = renamer::assign_nested_scope_slots(p.module_scope, p.symbols)
    }
    let mutable exports_kind = js_ast::EXPORTS_NONE
    let uses_exports_ref = p.symbols[p.exports_ref.inner_index].use_count_estimate > 0
    let uses_module_ref = p.symbols[p.module_ref.inner_index].use_count_estimate > 0
    if (p.esm_export_keyword.len > 0) or (p.esm_import_meta.len > 0) or (p.top_level_await_keyword.len > 0) {
        exports_kind = js_ast::EXPORTS_ESM
    } else if uses_exports_ref or uses_module_ref or p.has_top_level_return {
        exports_kind = js_ast::EXPORTS_COMMON_JS
    } else {
        when {
            p.options.module_type_data.type.is_common_js() => {
                exports_kind = js_ast::EXPORTS_COMMON_JS
            }
            p.options.module_type_data.type.is_esm() => {
                exports_kind = js_ast::EXPORTS_ESM
            }
            _ => {
                if p.esm_import_statement_keyword.len > 0 {
                    exports_kind = js_ast::EXPORTS_ESM
                }
            }
        }
    }
    return js_ast::AST { parts: parts, module_type_data: p.options.module_type_data, module_scope: p.module_scope, char_freq: p.compute_character_frequency(), symbols: p.symbols, exports_ref: p.exports_ref, module_ref: p.module_ref, wrapper_ref: wrapper_ref, hashbang: hashbang, directives: directives, named_imports: p.named_imports, named_exports: p.named_exports, ts_enums: p.ts_enums, const_values: p.const_values, expr_comments: p.expr_comments, nested_scope_slot_counts: nested_scope_slot_counts, top_level_symbol_to_parts_from_parser: p.top_level_symbol_to_parts, export_star_import_records: p.export_star_import_records, import_records: p.import_records, approximate_line_count: (p.lexer.approximate_newline_count as int32) + 1, mangled_props: p.mangled_props, reserved_props: p.reserved_props, manifest_for_yarn_pn_p: p.manifest_for_yarn_pn_p, uses_exports_ref: uses_exports_ref, uses_module_ref: uses_module_ref, exports_kind: exports_kind, export_keyword: p.esm_export_keyword, top_level_await_keyword: p.top_level_await_keyword, live_top_level_await_keyword: p.live_top_level_await_keyword }
}
