// This file contains code for "lowering" syntax, which means converting it to
// older JavaScript. For example, "a ** b" becomes a call to "Math.pow(a, b)"
// when lowered. Which syntax is lowered is determined by the language target.

module js_parser

import fmt
import "github.com/evanw/esbuild/internal/compat"
import "github.com/evanw/esbuild/internal/config"
import "github.com/evanw/esbuild/internal/helpers"
import "github.com/evanw/esbuild/internal/js_ast"
import "github.com/evanw/esbuild/internal/logger"

function (p: &Parser).pretty_print_target_environment(feature: compat::JSFeature) -> (string, [logger::MsgData]) {
    let mutable where: string = ""
    _ = where
    let mutable notes: [logger::MsgData] = nil
    _ = notes
    where = "the configured target environment"
    let mutable overrides = ""
    if p.options.unsupported_js_feature_overrides_mask != 0 {
        let mutable count = 0
        let mutable mask = p.options.unsupported_js_feature_overrides_mask
        while mask != 0 {
            if (mask & 1) != 0 {
                count += 1
            }
            mask >>= 1
        }
        let mutable s = "s"
        if count == 1 {
            s = ""
        }
        overrides = fmt::sprintf(" + %d override%s", count, s)
    }
    {
        let ts_target = p.options.ts_target
        if (ts_target != nil) and (p.options.target_from_api == config::TARGET_WAS_UNCONFIGURED) and ts_target.unsupported_js_features.has(feature) {
            let tracker = logger::make_line_column_tracker(&ts_target.source)
            where = fmt::sprintf("%s (%q%s)", where, ts_target.target, overrides)
            notes = ([logger::MsgData]) { tracker.msg_data(ts_target.range, fmt::sprintf("The target environment was set to %q here:", ts_target.target)) }
        } else if p.options.original_target_env != "" {
            where = fmt::sprintf("%s (%s%s)", where, p.options.original_target_env, overrides)
        }
    }
    return (where, notes)
}

function (p: &Parser).mark_syntax_feature(feature: compat::JSFeature, r: logger::Range) -> boolean {
    let mutable did_generate_error: boolean = false
    _ = did_generate_error
    did_generate_error = true
    if not p.options.unsupported_js_features.has(feature) {
        if (feature == compat::TOP_LEVEL_AWAIT) and not p.options.output_format.keep_esm_import_export_syntax() {
            p.log.add_error(&p.tracker, r, fmt::sprintf("Top-level await is currently not supported with the %q output format", p.options.output_format.string()))
            return did_generate_error
        }
        did_generate_error = false
        return did_generate_error
    }
    let mutable name: string = ""
    let (where, notes) = p.pretty_print_target_environment(feature)
    when feature is {
        compat::DEFAULT_ARGUMENT => {
            name = "default arguments"
        }
        compat::REST_ARGUMENT => {
            name = "rest arguments"
        }
        compat::ARRAY_SPREAD => {
            name = "array spread"
        }
        compat::FOR_OF => {
            name = "for-of loops"
        }
        compat::OBJECT_ACCESSORS => {
            name = "object accessors"
        }
        compat::OBJECT_EXTENSIONS => {
            name = "object literal extensions"
        }
        compat::DESTRUCTURING => {
            name = "destructuring"
        }
        compat::NEW_TARGET => {
            name = "new.target"
        }
        compat::CONST_AND_LET => {
            name = p.source.text_for_range(r)
        }
        compat::CLASS => {
            name = "class syntax"
        }
        compat::GENERATOR => {
            name = "generator functions"
        }
        compat::ASYNC_AWAIT => {
            name = "async functions"
        }
        compat::ASYNC_GENERATOR => {
            name = "async generator functions"
        }
        compat::FOR_AWAIT => {
            name = "for-await loops"
        }
        compat::NESTED_REST_BINDING => {
            name = "non-identifier array rest patterns"
        }
        compat::IMPORT_ASSERTIONS => {
            p.log.add_error_with_notes(&p.tracker, r, fmt::sprintf("Using an arbitrary value as the second argument to \"import()\" is not possible in %s", where), notes)
            return did_generate_error
        }
        compat::TOP_LEVEL_AWAIT => {
            p.log.add_error_with_notes(&p.tracker, r, fmt::sprintf("Top-level await is not available in %s", where), notes)
            return did_generate_error
        }
        compat::ARBITRARY_MODULE_NAMESPACE_NAMES => {
            p.log.add_error_with_notes(&p.tracker, r, fmt::sprintf("Using a string as a module namespace identifier name is not supported in %s", where), notes)
            return did_generate_error
        }
        compat::BIGINT => {
            p.log.add_error_with_notes(&p.tracker, r, fmt::sprintf("Big integer literals are not available in %s", where), notes)
            return did_generate_error
        }
        compat::IMPORT_META => {
            let mutable kind = logger::WARNING
            if p.suppress_warnings_about_weird_code or (p.fn_or_arrow_data_visit.try_body_count > 0) {
                kind = logger::DEBUG
            }
            p.log.add_id_with_notes(logger::MSG_ID_JS_EMPTY_IMPORT_META, kind, &p.tracker, r, fmt::sprintf("\"import.meta\" is not available in %s and will be empty", where), notes)
            return did_generate_error
        }
        _ => {
            p.log.add_error_with_notes(&p.tracker, r, fmt::sprintf("This feature is not available in %s", where), notes)
            return did_generate_error
        }
    }
    p.log.add_error_with_notes(&p.tracker, r, fmt::sprintf("Transforming %s to %s is not supported yet", name, where), notes)
    return did_generate_error
}

function (p: &Parser).is_strict_mode() -> boolean {
    return p.current_scope.strict_mode != js_ast::SLOPPY_MODE
}

function (p: &Parser).is_strict_mode_output_format() -> boolean {
    return p.options.output_format == config::FORMAT_ES_MODULE
}

type StrictModeFeature = uint8

const WITH_STATEMENT: StrictModeFeature = 0
const DELETE_BARE_NAME: StrictModeFeature = 1
const FOR_IN_VAR_INIT: StrictModeFeature = 2
const EVAL_OR_ARGUMENTS: StrictModeFeature = 3
const RESERVED_WORD: StrictModeFeature = 4
const LEGACY_OCTAL_LITERAL: StrictModeFeature = 5
const LEGACY_OCTAL_ESCAPE: StrictModeFeature = 6
const IF_ELSE_FUNCTION_STMT: StrictModeFeature = 7
const LABEL_FUNCTION_STMT: StrictModeFeature = 8
const DUPLICATE_LEXICALLY_DECLARED_NAMES: StrictModeFeature = 9

function (p: &Parser).mark_strict_mode_feature(feature: StrictModeFeature, r: logger::Range, detail: string) {
    let mutable text: string = ""
    let mutable can_be_transformed = false
    when feature is {
        WITH_STATEMENT => {
            text = "With statements"
        }
        DELETE_BARE_NAME => {
            text = "Delete of a bare identifier"
        }
        FOR_IN_VAR_INIT => {
            text = "Variable initializers inside for-in loops"
            can_be_transformed = true
        }
        EVAL_OR_ARGUMENTS => {
            text = fmt::sprintf("Declarations with the name %q", detail)
        }
        RESERVED_WORD => {
            text = fmt::sprintf("%q is a reserved word and", detail)
        }
        LEGACY_OCTAL_LITERAL => {
            text = "Legacy octal literals"
        }
        LEGACY_OCTAL_ESCAPE => {
            text = "Legacy octal escape sequences"
        }
        IF_ELSE_FUNCTION_STMT => {
            text = "Function declarations inside if statements"
        }
        LABEL_FUNCTION_STMT => {
            text = "Function declarations inside labels"
        }
        DUPLICATE_LEXICALLY_DECLARED_NAMES => {
            text = "Duplicate lexically-declared names"
        }
        _ => {
            text = "This feature"
        }
    }
    if p.is_strict_mode() {
        let (where, notes) = p.why_strict_mode(p.current_scope)
        p.log.add_error_with_notes(&p.tracker, r, fmt::sprintf("%s cannot be used %s", text, where), notes)
    } else if not can_be_transformed and p.is_strict_mode_output_format() {
        p.log.add_error(&p.tracker, r, fmt::sprintf("%s cannot be used with the \"esm\" output format due to strict mode", text))
    }
}

function (p: &Parser).why_strict_mode(scope: &js_ast::Scope) -> (string, [logger::MsgData]) {
    let mutable where: string = ""
    _ = where
    let mutable notes: [logger::MsgData] = nil
    _ = notes
    where = "in strict mode"
    when scope.strict_mode is {
        js_ast::IMPLICIT_STRICT_MODE_CLASS => {
            notes = ([logger::MsgData]) { p.tracker.msg_data(p.enclosing_class_keyword, "All code inside a class is implicitly in strict mode") }
        }
        js_ast::IMPLICIT_STRICT_MODE_TS_ALWAYS_STRICT => {
            let ts_always_strict = p.options.ts_always_strict
            let t = logger::make_line_column_tracker(&ts_always_strict.source)
            notes = ([logger::MsgData]) { t.msg_data(ts_always_strict.range, fmt::sprintf("TypeScript's %q setting was enabled here:", ts_always_strict.name)) }
        }
        js_ast::IMPLICIT_STRICT_MODE_JSX_AUTOMATIC_RUNTIME => {
            notes = ([logger::MsgData]) { p.tracker.msg_data(logger::Range { loc: p.first_jsx_element_loc, len: 1 }, "This file is implicitly in strict mode due to the JSX element here:"), logger::MsgData { text: "When React's \"automatic\" JSX transform is enabled, using a JSX element automatically inserts " + "an \"import\" statement at the top of the file for the corresponding the JSX helper function. " + "This means the file is considered an ECMAScript module, and all ECMAScript modules use strict mode." } }
        }
        js_ast::EXPLICIT_STRICT_MODE => {
            notes = ([logger::MsgData]) { p.tracker.msg_data(p.source.range_of_string(scope.use_strict_loc), "Strict mode is triggered by the \"use strict\" directive here:") }
        }
        js_ast::IMPLICIT_STRICT_MODE_ESM => {
            (_, notes) = p.why_es_module()
            where = "in an ECMAScript module"
        }
    }
    return (where, notes)
}

function (p: &Parser).mark_async_fn(async_range: logger::Range, is_generator: boolean) -> boolean {
    if is_generator {
        return p.mark_syntax_feature(compat::ASYNC_GENERATOR, async_range)
    }
    if not p.options.unsupported_js_features.has(compat::GENERATOR) {
        return false
    }
    return p.mark_syntax_feature(compat::ASYNC_AWAIT, async_range)
}

function (p: &Parser).private_symbol_needs_to_be_lowered(private_: &js_ast::EPrivateIdentifier) -> boolean {
    let symbol = &p.symbols[private_.ref.inner_index]
    return p.options.unsupported_js_features.has(symbol.kind.feature()) or symbol.flags.has(js_ast::PRIVATE_SYMBOL_MUST_BE_LOWERED)
}

function (mutable p: &Parser).capture_this() -> js_ast::Ref {
    if p.fn_only_data_visit.this_capture_ref == nil {
        let ref = p.new_symbol(js_ast::SYMBOL_HOISTED, "_this")
        p.fn_only_data_visit.this_capture_ref = &ref
    }
    let ref_1 = *p.fn_only_data_visit.this_capture_ref
    p.record_usage(ref_1)
    return ref_1
}

function (mutable p: &Parser).capture_arguments() -> js_ast::Ref {
    if p.fn_only_data_visit.arguments_capture_ref == nil {
        let ref = p.new_symbol(js_ast::SYMBOL_HOISTED, "_arguments")
        p.fn_only_data_visit.arguments_capture_ref = &ref
    }
    let ref_1 = *p.fn_only_data_visit.arguments_capture_ref
    p.record_usage(ref_1)
    return ref_1
}

function (mutable p: &Parser).lower_function(is_async: &boolean, args: &[js_ast::Arg], body_loc: logger::Loc, mutable body_block: &js_ast::SBlock, prefer_expr: &boolean, has_rest_arg: &boolean, is_arrow: boolean) {
    if p.options.unsupported_js_features.has(compat::OBJECT_REST_SPREAD) {
        let mutable prefix_stmts: [js_ast::Stmt] = nil
        for (i, arg) in *args {
            if binding_has_object_rest(arg.binding) {
                let ref = p.generate_temp_ref(TEMP_REF_NO_DECLARE, "")
                let target = js_ast::convert_binding_to_expr(arg.binding, nil)
                let init = js_ast::Expr { loc: arg.binding.loc, data: &js_ast::EIdentifier { ref: ref } }
                p.record_usage(ref)
                {
                    let (decls, ok) = p.lower_object_rest_to_decls(target, init, nil)
                    if ok {
                        (*args)[i].binding.data = &js_ast::BIdentifier { ref: ref }
                        prefix_stmts = prefix_stmts.appending(js_ast::Stmt { loc: arg.binding.loc, data: &js_ast::SLocal { kind: js_ast::LOCAL_VAR, decls: decls } })
                    }
                }
            }
        }
        if prefix_stmts.length() > 0 {
            body_block.stmts = prefix_stmts.extend(body_block.stmts)
        }
    }
    if p.options.unsupported_js_features.has(compat::ASYNC_AWAIT) and *is_async {
        if prefer_expr != nil {
            *prefer_expr = true
        }
        let (mutable this_value, has_this_value) = p.value_for_this(body_loc, false, js_ast::ASSIGN_TARGET_NONE, false, false)
        if not has_this_value {
            this_value = js_ast::Expr { loc: body_loc, data: js_ast::e_this_shared }
        }
        let mutable fn = js_ast::Fn { is_generator: true, body: js_ast::FnBody { loc: body_loc, block: *body_block } }
        body_block.stmts = nil
        let mutable could_throw_errors = false
        for arg_1 in *args {
            {
                let (_, ok_1) = try_as<&js_ast::BIdentifier>(arg_1.binding.data)
                if not ok_1 or ((arg_1.default_or_nil.data != nil) and could_potentially_throw(arg_1.default_or_nil.data)) {
                    could_throw_errors = true
                    break
                }
            }
        }
        let uses_arguments_ref = not is_arrow and (p.fn_only_data_visit.arguments_ref != nil) and (p.symbol_uses[*p.fn_only_data_visit.arguments_ref].count_estimate > 0)
        let mutable forwarded_args: js_ast::Expr = js_ast::Expr {}
        if not could_throw_errors and not uses_arguments_ref {
            forwarded_args = js_ast::Expr { loc: body_loc, data: js_ast::e_null_shared }
        } else {
            fn.args = *args
            fn.has_rest_arg = *has_rest_arg
            *args = nil
            *has_rest_arg = false
            for (i_1, arg_2) in fn.args {
                if (arg_2.default_or_nil.data != nil) or (fn.has_rest_arg and ((i_1 + 1) == fn.args.length())) {
                    break
                }
                let arg_ref = p.new_symbol(js_ast::SYMBOL_OTHER, fmt::sprintf("_%d", i_1))
                p.current_scope.generated = p.current_scope.generated.appending(arg_ref)
                *args = (*args).appending(js_ast::Arg { binding: js_ast::Binding { loc: arg_2.binding.loc, data: &js_ast::BIdentifier { ref: arg_ref } } })
            }
            if not is_arrow {
                forwarded_args = js_ast::Expr { loc: body_loc, data: &js_ast::EIdentifier { ref: *p.fn_only_data_visit.arguments_ref } }
            } else {
                if (*args).length() < fn.args.length() {
                    let arg_ref_1 = p.new_symbol(js_ast::SYMBOL_OTHER, fmt::sprintf("_%d", (*args).length()))
                    p.current_scope.generated = p.current_scope.generated.appending(arg_ref_1)
                    *args = (*args).appending(js_ast::Arg { binding: js_ast::Binding { loc: body_loc, data: &js_ast::BIdentifier { ref: arg_ref_1 } } })
                    *has_rest_arg = true
                }
                let mutable items = ([js_ast::Expr])::with_capacity((*args).length())
                for (i_2, arg_3) in *args {
                    let id = assert_as<&js_ast::BIdentifier>(arg_3.binding.data)
                    let mutable item = js_ast::Expr { loc: arg_3.binding.loc, data: &js_ast::EIdentifier { ref: id.ref } }
                    if *has_rest_arg and ((i_2 + 1) == (*args).length()) {
                        item.data = &js_ast::ESpread { value: item }
                    }
                    items = items.appending(item)
                }
                forwarded_args = js_ast::Expr { loc: body_loc, data: &js_ast::EArray { items: items, is_single_line: true } }
            }
        }
        *is_async = false
        let call_async = p.call_runtime(body_loc, "__async", ([js_ast::Expr]) { this_value, forwarded_args, js_ast::Expr { loc: body_loc, data: &js_ast::EFunction { fn: fn } } })
        body_block.stmts = ([js_ast::Stmt]) { js_ast::Stmt { loc: body_loc, data: &js_ast::SReturn { value_or_nil: call_async } } }
    }
}

function (p: &Parser).lower_optional_chain(mutable expr: js_ast::Expr, in: ExprIn, child_out: ExprOut) -> (js_ast::Expr, ExprOut) {
    let mutable value_when_undefined = js_ast::Expr { loc: expr.loc, data: js_ast::e_undefined_shared }
    let mutable ends_with_property_access = false
    let mutable contains_private_name = false
    let mutable starts_with_call = false
    let original_expr = expr
    let mutable chain = ([js_ast::Expr])::with_length(0)
    let loc = expr.loc
    label 'flatten:
    loop {
        chain = chain.appending(expr)
        when expr.data is {
            &js_ast::EDot as e => {
                expr = e.target
                if chain.length() == 1 {
                    ends_with_property_access = true
                }
                if e.optional_chain == js_ast::OPTIONAL_CHAIN_START {
                    break 'flatten
                }
            }
            &js_ast::EIndex as e => {
                expr = e.target
                if chain.length() == 1 {
                    ends_with_property_access = true
                }
                {
                    let (private_, ok) = try_as<&js_ast::EPrivateIdentifier>(e.index.data)
                    if ok and p.private_symbol_needs_to_be_lowered(private_) {
                        contains_private_name = true
                    }
                }
                if e.optional_chain == js_ast::OPTIONAL_CHAIN_START {
                    break 'flatten
                }
            }
            &js_ast::ECall as e => {
                expr = e.target
                if e.optional_chain == js_ast::OPTIONAL_CHAIN_START {
                    starts_with_call = true
                    break 'flatten
                }
            }
            &js_ast::EUnary as e => {
                value_when_undefined = js_ast::Expr { loc: loc, data: &js_ast::EBoolean { value: true } }
                expr = e.value
            }
            _ => {
                panic("Internal error")
            }
        }
    }
    if p.options.minify_syntax {
        {
            let (is_null_or_undefined, side_effects, ok_1) = js_ast::to_null_or_undefined_with_side_effects(expr.data)
            if ok_1 and is_null_or_undefined {
                if side_effects == js_ast::COULD_HAVE_SIDE_EFFECTS {
                    return (js_ast::join_with_comma(js_ast::simplify_unused_expr(expr, p.options.unsupported_js_features, p.is_unbound), value_when_undefined), ExprOut {})
                }
                return (value_when_undefined, ExprOut {})
            }
        }
    } else {
        when expr.data is {
            &js_ast::ENull | &js_ast::EUndefined => {
                return (value_when_undefined, ExprOut {})
            }
        }
    }
    {
        let (_, _, private__1) = p.extract_private_index(expr)
        if private__1 != nil {
            contains_private_name = true
        }
    }
    if not p.options.unsupported_js_features.has(compat::OPTIONAL_CHAIN) and not contains_private_name {
        return (original_expr, ExprOut {})
    }
    let mutable this_arg: js_ast::Expr = js_ast::Expr {}
    let mutable target_wrap_func: (js_ast::Expr) -> js_ast::Expr = nil
    if starts_with_call {
        if child_out.this_arg_func != nil {
            this_arg = child_out.this_arg_func()
        } else {
            when expr.data is {
                &js_ast::EDot as e_1 => {
                    {
                        let (_, ok_2) = try_as<&js_ast::ESuper>(e_1.target.data)
                        if ok_2 {
                            if p.should_lower_super_property_access(e_1.target) {
                                let key = js_ast::Expr { loc: e_1.name_loc, data: &js_ast::EString { value: helpers::string_to_utf16(e_1.name) } }
                                expr = p.lower_super_property_get(expr.loc, key)
                            }
                            this_arg = js_ast::Expr { loc: loc, data: js_ast::e_this_shared }
                        } else {
                            let (target_func, wrap_func) = p.capture_value_with_possible_side_effects(loc, 2, e_1.target, VALUE_DEFINITELY_NOT_MUTATED)
                            expr = js_ast::Expr { loc: loc, data: &js_ast::EDot { target: target_func(), name: e_1.name, name_loc: e_1.name_loc } }
                            this_arg = target_func()
                            target_wrap_func = wrap_func
                        }
                    }
                }
                &js_ast::EIndex as e_1 => {
                    {
                        let (_, ok_3) = try_as<&js_ast::ESuper>(e_1.target.data)
                        if ok_3 {
                            if p.should_lower_super_property_access(e_1.target) {
                                expr = p.lower_super_property_get(expr.loc, e_1.index)
                            }
                            this_arg = js_ast::Expr { loc: loc, data: js_ast::e_this_shared }
                        } else {
                            let (target_func_1, wrap_func_1) = p.capture_value_with_possible_side_effects(loc, 2, e_1.target, VALUE_DEFINITELY_NOT_MUTATED)
                            target_wrap_func = wrap_func_1
                            {
                                let (private__2, ok_4) = try_as<&js_ast::EPrivateIdentifier>(e_1.index.data)
                                if ok_4 and p.private_symbol_needs_to_be_lowered(private__2) {
                                    expr = p.lower_private_get(target_func_1(), e_1.index.loc, private__2)
                                    this_arg = target_func_1()
                                    break
                                }
                            }
                            expr = js_ast::Expr { loc: loc, data: &js_ast::EIndex { target: target_func_1(), index: e_1.index } }
                            this_arg = target_func_1()
                        }
                    }
                }
            }
        }
    }
    let (expr_func, expr_wrap_func) = p.capture_value_with_possible_side_effects(loc, 2, expr, VALUE_DEFINITELY_NOT_MUTATED)
    expr = expr_func()
    let mutable result = expr_func()
    let mutable parent_this_arg_func: () -> js_ast::Expr = nil
    let mutable parent_this_arg_wrap_func: (js_ast::Expr) -> js_ast::Expr = nil
    let mutable private_this_func: () -> js_ast::Expr = nil
    let mutable private_this_wrap_func: (js_ast::Expr) -> js_ast::Expr = nil
    {
        let mutable i = chain.length() - 1
        while i >= 0 {
            if (i == 0) and in.store_this_arg_for_parent_optional_chain and ends_with_property_access {
                (parent_this_arg_func, parent_this_arg_wrap_func) = p.capture_value_with_possible_side_effects(result.loc, 2, result, VALUE_DEFINITELY_NOT_MUTATED)
                result = parent_this_arg_func()
            }
            when chain[i].data is {
                &js_ast::EDot as e_2 => {
                    result = js_ast::Expr { loc: loc, data: &js_ast::EDot { target: result, name: e_2.name, name_loc: e_2.name_loc } }
                }
                &js_ast::EIndex as e_2 => {
                    {
                        let (private__3, ok_5) = try_as<&js_ast::EPrivateIdentifier>(e_2.index.data)
                        if ok_5 and p.private_symbol_needs_to_be_lowered(private__3) {
                            if i > 0 {
                                {
                                    let (_, ok_6) = try_as<&js_ast::ECall>(chain[i - 1].data)
                                    if ok_6 {
                                        (private_this_func, private_this_wrap_func) = p.capture_value_with_possible_side_effects(loc, 2, result, VALUE_DEFINITELY_NOT_MUTATED)
                                        result = private_this_func()
                                    }
                                }
                            }
                            result = p.lower_private_get(result, e_2.index.loc, private__3)
                            i -= 1
                            continue
                        }
                    }
                    result = js_ast::Expr { loc: loc, data: &js_ast::EIndex { target: result, index: e_2.index } }
                }
                &js_ast::ECall as e_2 => {
                    if (i == (chain.length() - 1)) and (this_arg.data != nil) {
                        result = js_ast::Expr { loc: loc, data: &js_ast::ECall { target: js_ast::Expr { loc: loc, data: &js_ast::EDot { target: result, name: "call", name_loc: loc } }, args: ([js_ast::Expr]) { this_arg }.extend(e_2.args), can_be_unwrapped_if_unused: e_2.can_be_unwrapped_if_unused, is_multi_line: e_2.is_multi_line, kind: js_ast::TARGET_WAS_ORIGINALLY_PROPERTY_ACCESS } }
                        break
                    }
                    if private_this_func != nil {
                        result = private_this_wrap_func(js_ast::Expr { loc: loc, data: &js_ast::ECall { target: js_ast::Expr { loc: loc, data: &js_ast::EDot { target: result, name: "call", name_loc: loc } }, args: ([js_ast::Expr]) { private_this_func() }.extend(e_2.args), can_be_unwrapped_if_unused: e_2.can_be_unwrapped_if_unused, is_multi_line: e_2.is_multi_line, kind: js_ast::TARGET_WAS_ORIGINALLY_PROPERTY_ACCESS } })
                        private_this_func = nil
                        break
                    }
                    result = js_ast::Expr { loc: loc, data: &js_ast::ECall { target: result, args: e_2.args, can_be_unwrapped_if_unused: e_2.can_be_unwrapped_if_unused, is_multi_line: e_2.is_multi_line, kind: e_2.kind } }
                }
                &js_ast::EUnary as e_2 => {
                    result = js_ast::Expr { loc: loc, data: &js_ast::EUnary { op: js_ast::UN_OP_DELETE, value: result, was_originally_delete_of_identifier_or_property_access: e_2.was_originally_delete_of_identifier_or_property_access } }
                }
                _ => {
                    panic("Internal error")
                }
            }
            i -= 1
        }
    }
    result = js_ast::Expr { loc: loc, data: &js_ast::EIf { test: js_ast::Expr { loc: loc, data: &js_ast::EBinary { op: js_ast::BIN_OP_LOOSE_EQ, left: expr, right: js_ast::Expr { loc: loc, data: js_ast::e_null_shared } } }, yes: value_when_undefined, no: result } }
    if expr_wrap_func != nil {
        result = expr_wrap_func(result)
    }
    if target_wrap_func != nil {
        result = target_wrap_func(result)
    }
    if child_out.this_arg_wrap_func != nil {
        result = child_out.this_arg_wrap_func(result)
    }
    return (result, ExprOut { this_arg_func: parent_this_arg_func, this_arg_wrap_func: parent_this_arg_wrap_func })
}

function (p: &Parser).lower_parenthesized_optional_chain(loc: logger::Loc, e: &js_ast::ECall, child_out: ExprOut) -> js_ast::Expr {
    return child_out.this_arg_wrap_func(js_ast::Expr { loc: loc, data: &js_ast::ECall { target: js_ast::Expr { loc: loc, data: &js_ast::EDot { target: e.target, name: "call", name_loc: loc } }, args: ([js_ast::Expr])::with_capacity(e.args.length() + 1).appending(child_out.this_arg_func()).extend(e.args), is_multi_line: e.is_multi_line, kind: js_ast::TARGET_WAS_ORIGINALLY_PROPERTY_ACCESS } })
}

function (p: &Parser).lower_assignment_operator(value: js_ast::Expr, callback: (js_ast::Expr, js_ast::Expr) -> js_ast::Expr) -> js_ast::Expr {
    when value.data is {
        &js_ast::EDot as left => {
            if left.optional_chain == js_ast::OPTIONAL_CHAIN_NONE {
                let (reference_func, wrap_func) = p.capture_value_with_possible_side_effects(value.loc, 2, left.target, VALUE_DEFINITELY_NOT_MUTATED)
                return wrap_func(callback(js_ast::Expr { loc: value.loc, data: &js_ast::EDot { target: reference_func(), name: left.name, name_loc: left.name_loc } }, js_ast::Expr { loc: value.loc, data: &js_ast::EDot { target: reference_func(), name: left.name, name_loc: left.name_loc } }))
            }
        }
        &js_ast::EIndex as left => {
            if left.optional_chain == js_ast::OPTIONAL_CHAIN_NONE {
                let (target_func, target_wrap_func) = p.capture_value_with_possible_side_effects(value.loc, 2, left.target, VALUE_DEFINITELY_NOT_MUTATED)
                let (index_func, index_wrap_func) = p.capture_value_with_possible_side_effects(value.loc, 2, left.index, VALUE_DEFINITELY_NOT_MUTATED)
                return target_wrap_func(index_wrap_func(callback(js_ast::Expr { loc: value.loc, data: &js_ast::EIndex { target: target_func(), index: index_func() } }, js_ast::Expr { loc: value.loc, data: &js_ast::EIndex { target: target_func(), index: index_func() } })))
            }
        }
        &js_ast::EIdentifier as left => {
            return callback(js_ast::Expr { loc: value.loc, data: &js_ast::EIdentifier { ref: left.ref } }, value)
        }
    }
    return value
}

function (p: &Parser).lower_exponentiation_assignment_operator(loc: logger::Loc, e: &js_ast::EBinary) -> js_ast::Expr {
    {
        let (target, private_loc, private_) = p.extract_private_index(e.left)
        if private_ != nil {
            let (target_func, target_wrap_func) = p.capture_value_with_possible_side_effects(loc, 2, target, VALUE_DEFINITELY_NOT_MUTATED)
            return target_wrap_func(p.lower_private_set(target_func(), private_loc, private_, p.call_runtime(loc, "__pow", ([js_ast::Expr]) { p.lower_private_get(target_func(), private_loc, private_), e.right })))
        }
    }
    return p.lower_assignment_operator(e.left, function(a: js_ast::Expr, b: js_ast::Expr) -> js_ast::Expr {
        return js_ast::assign(a, p.call_runtime(loc, "__pow", ([js_ast::Expr]) { b, e.right }))
    })
}

function (p: &Parser).lower_nullish_coalescing_assignment_operator(loc: logger::Loc, e: &js_ast::EBinary) -> (js_ast::Expr, boolean) {
    {
        let (target, private_loc, private_) = p.extract_private_index(e.left)
        if private_ != nil {
            if p.options.unsupported_js_features.has(compat::NULLISH_COALESCING) {
                let (target_func, target_wrap_func) = p.capture_value_with_possible_side_effects(loc, 2, target, VALUE_DEFINITELY_NOT_MUTATED)
                let left = p.lower_private_get(target_func(), private_loc, private_)
                let right = p.lower_private_set(target_func(), private_loc, private_, e.right)
                return (target_wrap_func(p.lower_nullish_coalescing(loc, left, right)), true)
            }
            let (target_func_1, target_wrap_func_1) = p.capture_value_with_possible_side_effects(loc, 2, target, VALUE_DEFINITELY_NOT_MUTATED)
            return (target_wrap_func_1(js_ast::Expr { loc: loc, data: &js_ast::EBinary { op: js_ast::BIN_OP_NULLISH_COALESCING, left: p.lower_private_get(target_func_1(), private_loc, private_), right: p.lower_private_set(target_func_1(), private_loc, private_, e.right) } }), true)
        }
    }
    if p.options.unsupported_js_features.has(compat::LOGICAL_ASSIGNMENT) {
        return (p.lower_assignment_operator(e.left, function(a: js_ast::Expr, b: js_ast::Expr) -> js_ast::Expr {
            if p.options.unsupported_js_features.has(compat::NULLISH_COALESCING) {
                return p.lower_nullish_coalescing(loc, a, js_ast::assign(b, e.right))
            }
            return js_ast::Expr { loc: loc, data: &js_ast::EBinary { op: js_ast::BIN_OP_NULLISH_COALESCING, left: a, right: js_ast::assign(b, e.right) } }
        }), true)
    }
    return (js_ast::Expr {}, false)
}

function (p: &Parser).lower_logical_assignment_operator(loc: logger::Loc, e: &js_ast::EBinary, op: js_ast::OpCode) -> (js_ast::Expr, boolean) {
    {
        let (target, private_loc, private_) = p.extract_private_index(e.left)
        if private_ != nil {
            let (target_func, target_wrap_func) = p.capture_value_with_possible_side_effects(loc, 2, target, VALUE_DEFINITELY_NOT_MUTATED)
            return (target_wrap_func(js_ast::Expr { loc: loc, data: &js_ast::EBinary { op: op, left: p.lower_private_get(target_func(), private_loc, private_), right: p.lower_private_set(target_func(), private_loc, private_, e.right) } }), true)
        }
    }
    if p.options.unsupported_js_features.has(compat::LOGICAL_ASSIGNMENT) {
        return (p.lower_assignment_operator(e.left, function(a: js_ast::Expr, b: js_ast::Expr) -> js_ast::Expr {
            return js_ast::Expr { loc: loc, data: &js_ast::EBinary { op: op, left: a, right: js_ast::assign(b, e.right) } }
        }), true)
    }
    return (js_ast::Expr {}, false)
}

function (p: &Parser).lower_nullish_coalescing(loc: logger::Loc, left: js_ast::Expr, right: js_ast::Expr) -> js_ast::Expr {
    let (left_func, wrap_func) = p.capture_value_with_possible_side_effects(loc, 2, left, VALUE_DEFINITELY_NOT_MUTATED)
    return wrap_func(js_ast::Expr { loc: loc, data: &js_ast::EIf { test: js_ast::Expr { loc: loc, data: &js_ast::EBinary { op: js_ast::BIN_OP_LOOSE_NE, left: left_func(), right: js_ast::Expr { loc: loc, data: js_ast::e_null_shared } } }, yes: left_func(), no: right } })
}

// Lower object spread for environments that don't support them. Non-spread
// properties are grouped into object literals and then passed to the
// "__spreadValues" and "__spreadProps" functions like this:
//
//	"{a, b, ...c, d, e}" => "__spreadProps(__spreadValues(__spreadProps({a, b}, c), {d, e})"
//
// If the object literal starts with a spread, then we pass an empty object
// literal to "__spreadValues" to make sure we clone the object:
//
//	"{...a, b}" => "__spreadProps(__spreadValues({}, a), {b})"
//
// It's not immediately obvious why we don't compile everything to a single
// call to a function that takes any number of arguments, since that would be
// shorter. The reason is to preserve the order of side effects. Consider
// this code:
//
//	let a = {
//	  get x() {
//	    b = {y: 2}
//	    return 1
//	  }
//	}
//	let b = {}
//	let c = {...a, ...b}
//
// Converting the above code to "let c = __spreadFn({}, a, null, b)" means "c"
// becomes "{x: 1}" which is incorrect. Converting the above code instead to
// "let c = __spreadProps(__spreadProps({}, a), b)" means "c" becomes
// "{x: 1, y: 2}" which is correct.
function (p: &Parser).lower_object_spread(loc: logger::Loc, e: &js_ast::EObject) -> js_ast::Expr {
    let mutable needs_lowering = false
    if p.options.unsupported_js_features.has(compat::OBJECT_REST_SPREAD) {
        for property in e.properties {
            if property.kind == js_ast::PROPERTY_SPREAD {
                needs_lowering = true
                break
            }
        }
    }
    if not needs_lowering {
        return js_ast::Expr { loc: loc, data: e }
    }
    let mutable result: js_ast::Expr = js_ast::Expr {}
    let mutable properties = ([js_ast::Property])::with_length(0)
    for property_1 in e.properties {
        if property_1.kind != js_ast::PROPERTY_SPREAD {
            properties = properties.appending(property_1)
            continue
        }
        if (properties.length() > 0) or (result.data == nil) {
            if result.data == nil {
                result = js_ast::Expr { loc: loc, data: &js_ast::EObject { properties: properties, is_single_line: e.is_single_line } }
            } else {
                result = p.call_runtime(loc, "__spreadProps", ([js_ast::Expr]) { result, js_ast::Expr { loc: loc, data: &js_ast::EObject { properties: properties, is_single_line: e.is_single_line } } })
            }
            properties = ([js_ast::Property])::with_length(0)
        }
        result = p.call_runtime(loc, "__spreadValues", ([js_ast::Expr]) { result, property_1.value_or_nil })
    }
    if properties.length() > 0 {
        result = p.call_runtime(loc, "__spreadProps", ([js_ast::Expr]) { result, js_ast::Expr { loc: loc, data: &js_ast::EObject { properties: properties, is_single_line: e.is_single_line, close_brace_loc: e.close_brace_loc } } })
    }
    return result
}

function (p: &Parser).lower_private_brand_check(target: js_ast::Expr, loc: logger::Loc, private_: &js_ast::EPrivateIdentifier) -> js_ast::Expr {
    return p.call_runtime(loc, "__privateIn", ([js_ast::Expr]) { js_ast::Expr { loc: loc, data: &js_ast::EIdentifier { ref: private_.ref } }, target })
}

function (p: &Parser).lower_private_get(target: js_ast::Expr, loc: logger::Loc, private_: &js_ast::EPrivateIdentifier) -> js_ast::Expr {
    when p.symbols[private_.ref.inner_index].kind is {
        js_ast::SYMBOL_PRIVATE_METHOD | js_ast::SYMBOL_PRIVATE_STATIC_METHOD => {
            let fn_ref = p.private_getters[private_.ref]
            p.record_usage(fn_ref)
            return p.call_runtime(target.loc, "__privateMethod", ([js_ast::Expr]) { target, js_ast::Expr { loc: loc, data: &js_ast::EIdentifier { ref: private_.ref } }, js_ast::Expr { loc: loc, data: &js_ast::EIdentifier { ref: fn_ref } } })
        }
        js_ast::SYMBOL_PRIVATE_GET | js_ast::SYMBOL_PRIVATE_STATIC_GET | js_ast::SYMBOL_PRIVATE_GET_SET_PAIR | js_ast::SYMBOL_PRIVATE_STATIC_GET_SET_PAIR => {
            let fn_ref_1 = p.private_getters[private_.ref]
            p.record_usage(fn_ref_1)
            return p.call_runtime(target.loc, "__privateGet", ([js_ast::Expr]) { target, js_ast::Expr { loc: loc, data: &js_ast::EIdentifier { ref: private_.ref } }, js_ast::Expr { loc: loc, data: &js_ast::EIdentifier { ref: fn_ref_1 } } })
        }
        _ => {
            return p.call_runtime(target.loc, "__privateGet", ([js_ast::Expr]) { target, js_ast::Expr { loc: loc, data: &js_ast::EIdentifier { ref: private_.ref } } })
        }
    }
}

function (p: &Parser).lower_private_set(target: js_ast::Expr, loc: logger::Loc, private_: &js_ast::EPrivateIdentifier, value: js_ast::Expr) -> js_ast::Expr {
    when p.symbols[private_.ref.inner_index].kind is {
        js_ast::SYMBOL_PRIVATE_SET | js_ast::SYMBOL_PRIVATE_STATIC_SET | js_ast::SYMBOL_PRIVATE_GET_SET_PAIR | js_ast::SYMBOL_PRIVATE_STATIC_GET_SET_PAIR => {
            let fn_ref = p.private_setters[private_.ref]
            p.record_usage(fn_ref)
            return p.call_runtime(target.loc, "__privateSet", ([js_ast::Expr]) { target, js_ast::Expr { loc: loc, data: &js_ast::EIdentifier { ref: private_.ref } }, value, js_ast::Expr { loc: loc, data: &js_ast::EIdentifier { ref: fn_ref } } })
        }
        _ => {
            return p.call_runtime(target.loc, "__privateSet", ([js_ast::Expr]) { target, js_ast::Expr { loc: loc, data: &js_ast::EIdentifier { ref: private_.ref } }, value })
        }
    }
}

function (p: &Parser).lower_private_set_un_op(target: js_ast::Expr, loc: logger::Loc, private_: &js_ast::EPrivateIdentifier, op: js_ast::OpCode) -> js_ast::Expr {
    let kind = p.symbols[private_.ref.inner_index].kind
    let mutable setter: js_ast::Expr = js_ast::Expr {}
    when kind is {
        js_ast::SYMBOL_PRIVATE_SET | js_ast::SYMBOL_PRIVATE_STATIC_SET | js_ast::SYMBOL_PRIVATE_GET_SET_PAIR | js_ast::SYMBOL_PRIVATE_STATIC_GET_SET_PAIR => {
            let ref = p.private_setters[private_.ref]
            p.record_usage(ref)
            setter = js_ast::Expr { loc: loc, data: &js_ast::EIdentifier { ref: ref } }
        }
    }
    let mutable getter: js_ast::Expr = js_ast::Expr {}
    when kind is {
        js_ast::SYMBOL_PRIVATE_GET | js_ast::SYMBOL_PRIVATE_STATIC_GET | js_ast::SYMBOL_PRIVATE_GET_SET_PAIR | js_ast::SYMBOL_PRIVATE_STATIC_GET_SET_PAIR => {
            let ref_1 = p.private_getters[private_.ref]
            p.record_usage(ref_1)
            getter = js_ast::Expr { loc: loc, data: &js_ast::EIdentifier { ref: ref_1 } }
        }
    }
    let mutable args = ([js_ast::Expr]) { target, js_ast::Expr { loc: loc, data: &js_ast::EIdentifier { ref: private_.ref } } }
    if setter.data != nil {
        args = args.appending(setter)
    }
    if getter.data != nil {
        if setter.data == nil {
            args = args.appending(js_ast::Expr { loc: loc, data: js_ast::e_null_shared })
        }
        args = args.appending(getter)
    }
    return js_ast::Expr { loc: loc, data: &js_ast::EUnary { op: op, value: js_ast::Expr { loc: target.loc, data: &js_ast::EDot { target: p.call_runtime(target.loc, "__privateWrapper", args), name_loc: target.loc, name: "_" } } } }
}

function (p: &Parser).lower_private_set_bin_op(target: js_ast::Expr, loc: logger::Loc, private_: &js_ast::EPrivateIdentifier, op: js_ast::OpCode, value: js_ast::Expr) -> js_ast::Expr {
    let (target_func, target_wrap_func) = p.capture_value_with_possible_side_effects(target.loc, 2, target, VALUE_DEFINITELY_NOT_MUTATED)
    return target_wrap_func(p.lower_private_set(target_func(), loc, private_, js_ast::Expr { loc: value.loc, data: &js_ast::EBinary { op: op, left: p.lower_private_get(target_func(), loc, private_), right: value } }))
}

// Returns valid data if target is an expression of the form "foo.#bar" and if
// the language target is such that private members must be lowered
function (p: &Parser).extract_private_index(target: js_ast::Expr) -> (js_ast::Expr, logger::Loc, &js_ast::EPrivateIdentifier) {
    {
        let (index, ok) = try_as<&js_ast::EIndex>(target.data)
        if ok {
            {
                let (private_, ok_1) = try_as<&js_ast::EPrivateIdentifier>(index.index.data)
                if ok_1 and p.private_symbol_needs_to_be_lowered(private_) {
                    return (index.target, index.index.loc, private_)
                }
            }
        }
    }
    return (js_ast::Expr {}, logger::Loc {}, nil)
}

// Returns a valid property if target is an expression of the form "super.bar"
// or "super[bar]" and if the situation is such that it must be lowered
function (p: &Parser).extract_super_property(target: js_ast::Expr) -> js_ast::Expr {
    when target.data is {
        &js_ast::EDot as e => {
            if p.should_lower_super_property_access(e.target) {
                return js_ast::Expr { loc: e.name_loc, data: &js_ast::EString { value: helpers::string_to_utf16(e.name) } }
            }
        }
        &js_ast::EIndex as e => {
            if p.should_lower_super_property_access(e.target) {
                return e.index
            }
        }
    }
    return js_ast::Expr {}
}

function (p: &Parser).lower_for_await_loop(loc: logger::Loc, loop_: &js_ast::SForOf, stmts: [js_ast::Stmt]) -> [js_ast::Stmt] {
    let iter_ref = p.generate_temp_ref(TEMP_REF_NO_DECLARE, "iter")
    let more_ref = p.generate_temp_ref(TEMP_REF_NO_DECLARE, "more")
    let temp_ref = p.generate_temp_ref(TEMP_REF_NO_DECLARE, "temp")
    let error_ref = p.generate_temp_ref(TEMP_REF_NO_DECLARE, "error")
    when loop_.init.data is {
        &js_ast::SLocal as init => {
            if init.decls.length() == 1 {
                init.decls[0].value_or_nil = js_ast::Expr { loc: loc, data: &js_ast::EDot { target: js_ast::Expr { loc: loc, data: &js_ast::EIdentifier { ref: temp_ref } }, name_loc: loc, name: "value" } }
            }
        }
        &js_ast::SExpr as init => {
            init.value.data = &js_ast::EBinary { op: js_ast::BIN_OP_ASSIGN, left: init.value, right: js_ast::Expr { loc: loc, data: &js_ast::EDot { target: js_ast::Expr { loc: loc, data: &js_ast::EIdentifier { ref: temp_ref } }, name_loc: loc, name: "value" } } }
        }
    }
    let mutable body: [js_ast::Stmt] = nil
    let mutable close_brace_loc: logger::Loc = logger::Loc {}
    body = body.appending(loop_.init)
    {
        let (block, ok) = try_as<&js_ast::SBlock>(loop_.body.data)
        if ok {
            body = body.extend(block.stmts)
            close_brace_loc = block.close_brace_loc
        } else {
            body = body.appending(loop_.body)
        }
    }
    let mutable await_iter_next = js_ast::Expr { loc: loc, data: &js_ast::ECall { target: js_ast::Expr { loc: loc, data: &js_ast::EDot { target: js_ast::Expr { loc: loc, data: &js_ast::EIdentifier { ref: iter_ref } }, name_loc: loc, name: "next" } }, kind: js_ast::TARGET_WAS_ORIGINALLY_PROPERTY_ACCESS } }
    let mutable await_temp_call_iter = js_ast::Expr { loc: loc, data: &js_ast::ECall { target: js_ast::Expr { loc: loc, data: &js_ast::EDot { target: js_ast::Expr { loc: loc, data: &js_ast::EIdentifier { ref: temp_ref } }, name_loc: loc, name: "call" } }, args: ([js_ast::Expr]) { js_ast::Expr { loc: loc, data: &js_ast::EIdentifier { ref: iter_ref } } }, kind: js_ast::TARGET_WAS_ORIGINALLY_PROPERTY_ACCESS } }
    if p.options.unsupported_js_features.has(compat::ASYNC_AWAIT) {
        await_iter_next.data = &js_ast::EYield { value_or_nil: await_iter_next }
        await_temp_call_iter.data = &js_ast::EYield { value_or_nil: await_temp_call_iter }
    } else {
        await_iter_next.data = &js_ast::EAwait { value: await_iter_next }
        await_temp_call_iter.data = &js_ast::EAwait { value: await_temp_call_iter }
    }
    return stmts.appending(js_ast::Stmt { loc: loc, data: &js_ast::STry { block_loc: loc, block: js_ast::SBlock { stmts: ([js_ast::Stmt]) { js_ast::Stmt { loc: loc, data: &js_ast::SFor { init_or_nil: js_ast::Stmt { loc: loc, data: &js_ast::SLocal { kind: js_ast::LOCAL_VAR, decls: ([js_ast::Decl]) { js_ast::Decl { binding: js_ast::Binding { loc: loc, data: &js_ast::BIdentifier { ref: iter_ref } }, value_or_nil: p.call_runtime(loc, "__forAwait", ([js_ast::Expr]) { loop_.value }) }, js_ast::Decl { binding: js_ast::Binding { loc: loc, data: &js_ast::BIdentifier { ref: more_ref } } }, js_ast::Decl { binding: js_ast::Binding { loc: loc, data: &js_ast::BIdentifier { ref: temp_ref } } }, js_ast::Decl { binding: js_ast::Binding { loc: loc, data: &js_ast::BIdentifier { ref: error_ref } } } } } }, test_or_nil: js_ast::Expr { loc: loc, data: &js_ast::EBinary { op: js_ast::BIN_OP_ASSIGN, left: js_ast::Expr { loc: loc, data: &js_ast::EIdentifier { ref: more_ref } }, right: js_ast::Expr { loc: loc, data: &js_ast::EUnary { op: js_ast::UN_OP_NOT, value: js_ast::Expr { loc: loc, data: &js_ast::EDot { target: js_ast::Expr { loc: loc, data: &js_ast::EBinary { op: js_ast::BIN_OP_ASSIGN, left: js_ast::Expr { loc: loc, data: &js_ast::EIdentifier { ref: temp_ref } }, right: await_iter_next } }, name_loc: loc, name: "done" } } } } } }, update_or_nil: js_ast::Expr { loc: loc, data: &js_ast::EBinary { op: js_ast::BIN_OP_ASSIGN, left: js_ast::Expr { loc: loc, data: &js_ast::EIdentifier { ref: more_ref } }, right: js_ast::Expr { loc: loc, data: &js_ast::EBoolean { value: false } } } }, body: js_ast::Stmt { loc: loop_.body.loc, data: &js_ast::SBlock { stmts: body, close_brace_loc: close_brace_loc } } } } } }, catch: &js_ast::Catch { loc: loc, binding_or_nil: js_ast::Binding { loc: loc, data: &js_ast::BIdentifier { ref: temp_ref } }, block: js_ast::SBlock { stmts: ([js_ast::Stmt]) { js_ast::Stmt { loc: loc, data: &js_ast::SExpr { value: js_ast::Expr { loc: loc, data: &js_ast::EBinary { op: js_ast::BIN_OP_ASSIGN, left: js_ast::Expr { loc: loc, data: &js_ast::EIdentifier { ref: error_ref } }, right: js_ast::Expr { loc: loc, data: &js_ast::EArray { items: ([js_ast::Expr]) { js_ast::Expr { loc: loc, data: &js_ast::EIdentifier { ref: temp_ref } } }, is_single_line: true } } } } } } } } }, finally: &js_ast::Finally { loc: loc, block: js_ast::SBlock { stmts: ([js_ast::Stmt]) { js_ast::Stmt { loc: loc, data: &js_ast::STry { block_loc: loc, block: js_ast::SBlock { stmts: ([js_ast::Stmt]) { js_ast::Stmt { loc: loc, data: &js_ast::SExpr { value: js_ast::Expr { loc: loc, data: &js_ast::EBinary { op: js_ast::BIN_OP_LOGICAL_AND, left: js_ast::Expr { loc: loc, data: &js_ast::EBinary { op: js_ast::BIN_OP_LOGICAL_AND, left: js_ast::Expr { loc: loc, data: &js_ast::EIdentifier { ref: more_ref } }, right: js_ast::Expr { loc: loc, data: &js_ast::EBinary { op: js_ast::BIN_OP_ASSIGN, left: js_ast::Expr { loc: loc, data: &js_ast::EIdentifier { ref: temp_ref } }, right: js_ast::Expr { loc: loc, data: &js_ast::EDot { target: js_ast::Expr { loc: loc, data: &js_ast::EIdentifier { ref: iter_ref } }, name_loc: loc, name: "return" } } } } } }, right: await_temp_call_iter } } } } } }, finally: &js_ast::Finally { loc: loc, block: js_ast::SBlock { stmts: ([js_ast::Stmt]) { js_ast::Stmt { loc: loc, data: &js_ast::SIf { test: js_ast::Expr { loc: loc, data: &js_ast::EIdentifier { ref: error_ref } }, yes: js_ast::Stmt { loc: loc, data: &js_ast::SThrow { value: js_ast::Expr { loc: loc, data: &js_ast::EIndex { target: js_ast::Expr { loc: loc, data: &js_ast::EIdentifier { ref: error_ref } }, index: js_ast::Expr { loc: loc, data: &js_ast::ENumber { value: 0 } } } } } } } } } } } } } } } } } })
}

function binding_has_object_rest(binding: js_ast::Binding) -> boolean {
    when binding.data is {
        &js_ast::BArray as b => {
            for item in b.items {
                if binding_has_object_rest(item.binding) {
                    return true
                }
            }
        }
        &js_ast::BObject as b => {
            for property in b.properties {
                if property.is_spread or binding_has_object_rest(property.value) {
                    return true
                }
            }
        }
    }
    return false
}

function expr_has_object_rest(expr: js_ast::Expr) -> boolean {
    when expr.data is {
        &js_ast::EBinary as e => {
            if (e.op == js_ast::BIN_OP_ASSIGN) and expr_has_object_rest(e.left) {
                return true
            }
        }
        &js_ast::EArray as e => {
            for item in e.items {
                if expr_has_object_rest(item) {
                    return true
                }
            }
        }
        &js_ast::EObject as e => {
            for property in e.properties {
                if (property.kind == js_ast::PROPERTY_SPREAD) or expr_has_object_rest(property.value_or_nil) {
                    return true
                }
            }
        }
    }
    return false
}

function (p: &Parser).lower_object_rest_in_decls(decls: [js_ast::Decl]) -> [js_ast::Decl] {
    if not p.options.unsupported_js_features.has(compat::OBJECT_REST_SPREAD) {
        return decls
    }
    for (i, decl) in decls {
        if (decl.value_or_nil.data != nil) and binding_has_object_rest(decl.binding) {
            let mutable clone = ([js_ast::Decl])::with_length(0).extend(decls[..<i])
            for decl_1 in decls[i..] {
                if decl_1.value_or_nil.data != nil {
                    let target = js_ast::convert_binding_to_expr(decl_1.binding, nil)
                    {
                        let (result, ok) = p.lower_object_rest_to_decls(target, decl_1.value_or_nil, clone)
                        if ok {
                            clone = result
                            continue
                        }
                    }
                }
                clone = clone.appending(decl_1)
            }
            return clone
        }
    }
    return decls
}

function (p: &Parser).lower_object_rest_in_for_loop_init(init: js_ast::Stmt, mutable body: &js_ast::Stmt) {
    if not p.options.unsupported_js_features.has(compat::OBJECT_REST_SPREAD) {
        return
    }
    let mutable body_prefix_stmt: js_ast::Stmt = js_ast::Stmt {}
    when init.data is {
        &js_ast::SExpr as s => {
            if expr_has_object_rest(s.value) {
                let ref = p.generate_temp_ref(TEMP_REF_NEEDS_DECLARE, "")
                {
                    let (expr, ok) = p.lower_assign(s.value, js_ast::Expr { loc: init.loc, data: &js_ast::EIdentifier { ref: ref } }, OBJ_REST_RETURN_VALUE_IS_UNUSED)
                    if ok {
                        p.record_usage(ref)
                        s.value.data = &js_ast::EIdentifier { ref: ref }
                        body_prefix_stmt = js_ast::Stmt { loc: expr.loc, data: &js_ast::SExpr { value: expr } }
                    }
                }
            }
        }
        &js_ast::SLocal as s => {
            if (s.decls.length() == 1) and binding_has_object_rest(s.decls[0].binding) {
                let ref_1 = p.generate_temp_ref(TEMP_REF_NO_DECLARE, "")
                let decl = js_ast::Decl { binding: s.decls[0].binding, value_or_nil: js_ast::Expr { loc: init.loc, data: &js_ast::EIdentifier { ref: ref_1 } } }
                p.record_usage(ref_1)
                let decls = p.lower_object_rest_in_decls(([js_ast::Decl]) { decl })
                s.decls[0].binding.data = &js_ast::BIdentifier { ref: ref_1 }
                body_prefix_stmt = js_ast::Stmt { loc: init.loc, data: &js_ast::SLocal { kind: s.kind, decls: decls } }
            }
        }
    }
    if body_prefix_stmt.data != nil {
        {
            let (mutable block, ok_1) = try_as<&js_ast::SBlock>(body.data)
            if ok_1 {
                let stmts = ([js_ast::Stmt])::with_capacity(1 + block.stmts.length())
                block.stmts = stmts.appending(body_prefix_stmt).extend(block.stmts)
            } else {
                body.data = &js_ast::SBlock { stmts: ([js_ast::Stmt]) { body_prefix_stmt, *body } }
            }
        }
    }
}

function (p: &Parser).lower_object_rest_in_catch_binding(mutable catch: &js_ast::Catch) {
    if not p.options.unsupported_js_features.has(compat::OBJECT_REST_SPREAD) {
        return
    }
    if (catch.binding_or_nil.data != nil) and binding_has_object_rest(catch.binding_or_nil) {
        let ref = p.generate_temp_ref(TEMP_REF_NO_DECLARE, "")
        let decl = js_ast::Decl { binding: catch.binding_or_nil, value_or_nil: js_ast::Expr { loc: catch.binding_or_nil.loc, data: &js_ast::EIdentifier { ref: ref } } }
        p.record_usage(ref)
        let decls = p.lower_object_rest_in_decls(([js_ast::Decl]) { decl })
        catch.binding_or_nil.data = &js_ast::BIdentifier { ref: ref }
        let mutable stmts = ([js_ast::Stmt])::with_capacity(1 + catch.block.stmts.length())
        stmts = stmts.appending(js_ast::Stmt { loc: catch.binding_or_nil.loc, data: &js_ast::SLocal { kind: js_ast::LOCAL_LET, decls: decls } })
        catch.block.stmts = stmts.extend(catch.block.stmts)
    }
}

type ObjRestMode = uint8

const OBJ_REST_RETURN_VALUE_IS_UNUSED: ObjRestMode = 0
const OBJ_REST_MUST_RETURN_INIT_EXPR: ObjRestMode = 1

function (p: &Parser).lower_assign(mutable root_expr: js_ast::Expr, root_init: js_ast::Expr, mode: ObjRestMode) -> (js_ast::Expr, boolean) {
    let (_tmp, did_lower) = p.lower_super_property_or_private_in_assign(root_expr)
    root_expr = _tmp
    let mutable expr: js_ast::Expr = js_ast::Expr {}
    let assign = function(left: js_ast::Expr, right: js_ast::Expr) {
        expr = js_ast::join_with_comma(expr, js_ast::assign(left, right))
    }
    {
        let (init_wrap_func, ok) = p.lower_object_rest_helper(root_expr, root_init, assign, TEMP_REF_NEEDS_DECLARE, mode)
        if ok {
            if init_wrap_func != nil {
                expr = init_wrap_func(expr)
            }
            return (expr, true)
        }
    }
    if did_lower {
        return (js_ast::assign(root_expr, root_init), true)
    }
    return (js_ast::Expr {}, false)
}

function (p: &Parser).lower_super_property_or_private_in_assign(mutable expr: js_ast::Expr) -> (js_ast::Expr, boolean) {
    let mutable did_lower = false
    when expr.data is {
        &js_ast::ESpread as e => {
            {
                let (value, ok) = p.lower_super_property_or_private_in_assign(e.value)
                if ok {
                    e.value = value
                    did_lower = true
                }
            }
        }
        &js_ast::EDot as e => {
            if p.should_lower_super_property_access(e.target) {
                let key = js_ast::Expr { loc: e.name_loc, data: &js_ast::EString { value: helpers::string_to_utf16(e.name) } }
                expr = p.call_super_property_wrapper(expr.loc, key)
                did_lower = true
            }
        }
        &js_ast::EIndex as e => {
            if p.should_lower_super_property_access(e.target) {
                expr = p.call_super_property_wrapper(expr.loc, e.index)
                did_lower = true
                break
            }
            {
                let (private_, ok_1) = try_as<&js_ast::EPrivateIdentifier>(e.index.data)
                if ok_1 and p.private_symbol_needs_to_be_lowered(private_) {
                    let mutable target: js_ast::Expr = js_ast::Expr {}
                    when p.symbols[private_.ref.inner_index].kind is {
                        js_ast::SYMBOL_PRIVATE_SET | js_ast::SYMBOL_PRIVATE_STATIC_SET | js_ast::SYMBOL_PRIVATE_GET_SET_PAIR | js_ast::SYMBOL_PRIVATE_STATIC_GET_SET_PAIR => {
                            let fn_ref = p.private_setters[private_.ref]
                            p.record_usage(fn_ref)
                            target = p.call_runtime(expr.loc, "__privateWrapper", ([js_ast::Expr]) { e.target, js_ast::Expr { loc: expr.loc, data: &js_ast::EIdentifier { ref: private_.ref } }, js_ast::Expr { loc: expr.loc, data: &js_ast::EIdentifier { ref: fn_ref } } })
                        }
                        _ => {
                            target = p.call_runtime(expr.loc, "__privateWrapper", ([js_ast::Expr]) { e.target, js_ast::Expr { loc: expr.loc, data: &js_ast::EIdentifier { ref: private_.ref } } })
                        }
                    }
                    expr.data = &js_ast::EDot { target: target, name: "_", name_loc: expr.loc }
                    did_lower = true
                }
            }
        }
        &js_ast::EArray as e => {
            for (i, item) in e.items {
                {
                    let (item_1, ok_2) = p.lower_super_property_or_private_in_assign(item)
                    if ok_2 {
                        e.items[i] = item_1
                        did_lower = true
                    }
                }
            }
        }
        &js_ast::EObject as e => {
            for (i_1, property) in e.properties {
                if property.value_or_nil.data != nil {
                    {
                        let (value_1, ok_3) = p.lower_super_property_or_private_in_assign(property.value_or_nil)
                        if ok_3 {
                            e.properties[i_1].value_or_nil = value_1
                            did_lower = true
                        }
                    }
                }
            }
        }
    }
    return (expr, did_lower)
}

function (p: &Parser).lower_object_rest_to_decls(root_expr: js_ast::Expr, root_init: js_ast::Expr, mutable decls: [js_ast::Decl]) -> ([js_ast::Decl], boolean) {
    let assign = function(left: js_ast::Expr, right: js_ast::Expr) {
        let (binding, invalid_log) = p.convert_expr_to_binding(left, InvalidLog {})
        if invalid_log.invalid_tokens.length() > 0 {
            panic("Internal error")
        }
        decls = decls.appending(js_ast::Decl { binding: binding, value_or_nil: right })
    }
    {
        let (_, ok) = p.lower_object_rest_helper(root_expr, root_init, assign, TEMP_REF_NO_DECLARE, OBJ_REST_RETURN_VALUE_IS_UNUSED)
        if ok {
            return (decls, true)
        }
    }
    return (nil, false)
}

function (p: &Parser).lower_object_rest_helper(root_expr: js_ast::Expr, mutable root_init: js_ast::Expr, assign: (js_ast::Expr, js_ast::Expr) -> unit, declare: GenerateTempRefArg, mode: ObjRestMode) -> ((js_ast::Expr) -> js_ast::Expr, boolean) {
    let mutable wrap_func: (js_ast::Expr) -> js_ast::Expr = nil
    _ = wrap_func
    if not p.options.unsupported_js_features.has(compat::OBJECT_REST_SPREAD) {
        return (nil, false)
    }
    when root_expr.data is {
        &js_ast::EArray | &js_ast::EObject => {
        }
        _ => {
            return (nil, false)
        }
    }
    let mutable contains_rest_binding = ({js_ast::E: boolean})::new()
    let mutable find_rest_bindings: (js_ast::Expr) -> boolean = nil
    find_rest_bindings = function(expr: js_ast::Expr) -> boolean {
        let mutable found = false
        when expr.data is {
            &js_ast::EBinary as e => {
                if (e.op == js_ast::BIN_OP_ASSIGN) and find_rest_bindings(e.left) {
                    found = true
                }
            }
            &js_ast::EArray as e => {
                for item in e.items {
                    if find_rest_bindings(item) {
                        found = true
                    }
                }
            }
            &js_ast::EObject as e => {
                for property in e.properties {
                    if (property.kind == js_ast::PROPERTY_SPREAD) or find_rest_bindings(property.value_or_nil) {
                        found = true
                    }
                }
            }
        }
        if found {
            contains_rest_binding[expr.data] = true
        }
        return found
    }
    find_rest_bindings(root_expr)
    if contains_rest_binding.length() == 0 {
        return (nil, false)
    }
    let mutable visit: (js_ast::Expr, js_ast::Expr, [() -> js_ast::Expr]) -> unit = nil
    let capture_into_ref = function(expr_1: js_ast::Expr) -> js_ast::Ref {
        let ref = p.generate_temp_ref(declare, "")
        assign(js_ast::Expr { loc: expr_1.loc, data: &js_ast::EIdentifier { ref: ref } }, expr_1)
        p.record_usage(ref)
        return ref
    }
    let lower_object_rest_pattern = function(before: [js_ast::Property], binding: js_ast::Expr, mutable init: js_ast::Expr, captured_keys: [() -> js_ast::Expr], is_single_line: boolean) {
        if before.length() > 0 {
            let ref_1 = capture_into_ref(init)
            assign(js_ast::Expr { loc: before[0].key.loc, data: &js_ast::EObject { properties: before, is_single_line: is_single_line } }, js_ast::Expr { loc: init.loc, data: &js_ast::EIdentifier { ref: ref_1 } })
            init = js_ast::Expr { loc: init.loc, data: &js_ast::EIdentifier { ref: ref_1 } }
            p.record_usage(ref_1)
            p.record_usage(ref_1)
        }
        let mutable keys_to_exclude = ([js_ast::Expr])::with_length(captured_keys.length())
        for (i, captured_key) in captured_keys {
            keys_to_exclude[i] = captured_key()
        }
        assign(binding, p.call_runtime(binding.loc, "__objRest", ([js_ast::Expr]) { init, js_ast::Expr { loc: binding.loc, data: &js_ast::EArray { items: keys_to_exclude, is_single_line: is_single_line } } }))
    }
    let split_array_pattern = function(before_1: [js_ast::Expr], split: js_ast::Expr, after: [js_ast::Expr], init_1: js_ast::Expr, is_single_line_1: boolean) {
        let mutable binding_1 = &split
        {
            let (binary, ok_1) = try_as<&js_ast::EBinary>(binding_1.data)
            if ok_1 and (binary.op == js_ast::BIN_OP_ASSIGN) {
                binding_1 = &binary.left
            }
        }
        let split_ref = p.generate_temp_ref(declare, "")
        let deferred_binding = *binding_1
        binding_1.data = &js_ast::EIdentifier { ref: split_ref }
        let mutable items = before_1.appending(split)
        let mutable tail_expr: js_ast::Expr = js_ast::Expr {}
        let mutable tail_init: js_ast::Expr = js_ast::Expr {}
        if after.length() > 0 {
            let tail_ref = p.generate_temp_ref(declare, "")
            let loc = after[0].loc
            tail_expr = js_ast::Expr { loc: loc, data: &js_ast::EArray { items: after, is_single_line: is_single_line_1 } }
            tail_init = js_ast::Expr { loc: loc, data: &js_ast::EIdentifier { ref: tail_ref } }
            items = items.appending(js_ast::Expr { loc: loc, data: &js_ast::ESpread { value: js_ast::Expr { loc: loc, data: &js_ast::EIdentifier { ref: tail_ref } } } })
            p.record_usage(tail_ref)
            p.record_usage(tail_ref)
        }
        assign(js_ast::Expr { loc: split.loc, data: &js_ast::EArray { items: items, is_single_line: is_single_line_1 } }, init_1)
        visit(deferred_binding, js_ast::Expr { loc: split.loc, data: &js_ast::EIdentifier { ref: split_ref } }, nil)
        p.record_usage(split_ref)
        if after.length() > 0 {
            visit(tail_expr, tail_init, nil)
        }
    }
    let split_object_pattern = function(up_to_split: [js_ast::Property], after_split: [js_ast::Property], mutable init_2: js_ast::Expr, captured_keys_1: [() -> js_ast::Expr], is_single_line_2: boolean) {
        let mutable after_split_init: js_ast::Expr = js_ast::Expr {}
        if after_split.length() > 0 {
            let ref_2 = capture_into_ref(init_2)
            init_2 = js_ast::Expr { loc: init_2.loc, data: &js_ast::EIdentifier { ref: ref_2 } }
            after_split_init = js_ast::Expr { loc: init_2.loc, data: &js_ast::EIdentifier { ref: ref_2 } }
        }
        let split_1 = &up_to_split[up_to_split.length() - 1]
        let mutable binding_2 = &split_1.value_or_nil
        let split_ref_1 = p.generate_temp_ref(declare, "")
        let deferred_binding_1 = *binding_2
        binding_2.data = &js_ast::EIdentifier { ref: split_ref_1 }
        p.record_usage(split_ref_1)
        assign(js_ast::Expr { loc: binding_2.loc, data: &js_ast::EObject { properties: up_to_split, is_single_line: is_single_line_2 } }, init_2)
        visit(deferred_binding_1, js_ast::Expr { loc: binding_2.loc, data: &js_ast::EIdentifier { ref: split_ref_1 } }, nil)
        p.record_usage(split_ref_1)
        if after_split.length() > 0 {
            visit(js_ast::Expr { loc: binding_2.loc, data: &js_ast::EObject { properties: after_split, is_single_line: is_single_line_2 } }, after_split_init, captured_keys_1)
        }
    }
    visit = function(expr_2: js_ast::Expr, init_3: js_ast::Expr, mutable captured_keys_2: [() -> js_ast::Expr]) {
        when expr_2.data is {
            &js_ast::EArray as e_1 => {
                for (i_1, item_1) in e_1.items {
                    if contains_rest_binding[item_1.data] {
                        split_array_pattern(e_1.items[..<i_1], item_1, ([js_ast::Expr])::with_length(0).extend(e_1.items[i_1 + 1..]), init_3, e_1.is_single_line)
                        return
                    }
                }
            }
            &js_ast::EObject as e_1 => {
                let last = e_1.properties.length() - 1
                let ends_with_rest_binding = (last >= 0) and (e_1.properties[last].kind == js_ast::PROPERTY_SPREAD)
                for i_2 in 0..<e_1.properties.length() {
                    let mutable property_1 = &e_1.properties[i_2]
                    if property_1.kind == js_ast::PROPERTY_SPREAD {
                        lower_object_rest_pattern(e_1.properties[..<i_2], property_1.value_or_nil, init_3, captured_keys_2, e_1.is_single_line)
                        return
                    }
                    if ends_with_rest_binding {
                        let (key, captured_key_1) = p.capture_key_for_object_rest(property_1.key)
                        property_1.key = key
                        captured_keys_2 = captured_keys_2.appending(captured_key_1)
                    }
                    if contains_rest_binding[property_1.value_or_nil.data] {
                        split_object_pattern(e_1.properties[..<i_2 + 1], e_1.properties[i_2 + 1..], init_3, captured_keys_2, e_1.is_single_line)
                        return
                    }
                }
            }
        }
        assign(expr_2, init_3)
    }
    if mode == OBJ_REST_MUST_RETURN_INIT_EXPR {
        let (init_func, init_wrap_func) = p.capture_value_with_possible_side_effects(root_init.loc, 2, root_init, VALUE_COULD_BE_MUTATED)
        root_init = init_func()
        wrap_func = function(expr_3: js_ast::Expr) -> js_ast::Expr {
            return init_wrap_func(js_ast::join_with_comma(expr_3, init_func()))
        }
    }
    visit(root_expr, root_init, nil)
    return (wrap_func, true)
}

// Save a copy of the key for the call to "__objRest" later on. Certain
// expressions can be converted to keys more efficiently than others.
function (p: &Parser).capture_key_for_object_rest(original_key: js_ast::Expr) -> (js_ast::Expr, () -> js_ast::Expr) {
    let mutable final_key: js_ast::Expr = js_ast::Expr {}
    _ = final_key
    let mutable captured_key: () -> js_ast::Expr = nil
    _ = captured_key
    let loc = original_key.loc
    final_key = original_key
    when original_key.data is {
        &js_ast::EString as k => {
            captured_key = function() -> js_ast::Expr {
                return js_ast::Expr { loc: loc, data: &js_ast::EString { value: k.value } }
            }
        }
        &js_ast::ENumber as k => {
            captured_key = function() -> js_ast::Expr {
                return js_ast::Expr { loc: loc, data: &js_ast::EBinary { op: js_ast::BIN_OP_ADD, left: js_ast::Expr { loc: loc, data: &js_ast::ENumber { value: k.value } }, right: js_ast::Expr { loc: loc, data: &js_ast::EString {} } } }
            }
        }
        &js_ast::EIdentifier as k => {
            captured_key = function() -> js_ast::Expr {
                p.record_usage(k.ref)
                return p.call_runtime(loc, "__restKey", ([js_ast::Expr]) { js_ast::Expr { loc: loc, data: &js_ast::EIdentifier { ref: k.ref } } })
            }
        }
        _ => {
            let temp_ref = p.generate_temp_ref(TEMP_REF_NEEDS_DECLARE, "")
            final_key = js_ast::assign(js_ast::Expr { loc: loc, data: &js_ast::EIdentifier { ref: temp_ref } }, original_key)
            captured_key = function() -> js_ast::Expr {
                p.record_usage(temp_ref)
                return p.call_runtime(loc, "__restKey", ([js_ast::Expr]) { js_ast::Expr { loc: loc, data: &js_ast::EIdentifier { ref: temp_ref } } })
            }
        }
    }
    return (final_key, captured_key)
}

struct ClassLoweringInfo {
    use_define_for_class_fields: boolean,
    avoid_tdz: boolean,
    lower_all_instance_fields: boolean,
    lower_all_static_fields: boolean,
    shim_super_ctor_calls: boolean,
}

function (p: &Parser).compute_class_lowering_info(class: &js_ast::Class) -> ClassLoweringInfo {
    let mutable result: ClassLoweringInfo = ClassLoweringInfo {}
    _ = result
    result.use_define_for_class_fields = p.options.use_define_for_class_fields != config::FALSE
    result.avoid_tdz = (p.options.mode == config::MODE_BUNDLE) and (p.current_scope.parent == nil)
    for prop in class.properties {
        if prop.kind == js_ast::PROPERTY_CLASS_STATIC_BLOCK {
            if p.options.unsupported_js_features.has(compat::CLASS_STATIC_BLOCKS) and (prop.class_static_block.block.stmts.length() > 0) {
                result.lower_all_static_fields = true
            }
            continue
        }
        {
            let (private_, ok) = try_as<&js_ast::EPrivateIdentifier>(prop.key.data)
            if ok {
                if prop.flags.has(js_ast::PROPERTY_IS_STATIC) {
                    if p.private_symbol_needs_to_be_lowered(private_) {
                        result.lower_all_static_fields = true
                    }
                    if result.avoid_tdz {
                        result.lower_all_static_fields = true
                    }
                } else {
                    if p.private_symbol_needs_to_be_lowered(private_) {
                        result.lower_all_instance_fields = true
                        result.lower_all_static_fields = true
                    }
                }
                continue
            }
        }
        if prop.flags.has(js_ast::PROPERTY_IS_METHOD) {
            if class.extends_or_nil.data != nil {
                {
                    let (key, ok_1) = try_as<&js_ast::EString>(prop.key.data)
                    if ok_1 and helpers::utf16_equals_string(key.value, "constructor") {
                        {
                            let (fn, ok_2) = try_as<&js_ast::EFunction>(prop.value_or_nil.data)
                            if ok_2 {
                                for arg in fn.fn.args {
                                    if arg.is_type_script_ctor_field {
                                        result.shim_super_ctor_calls = true
                                        break
                                    }
                                }
                            }
                        }
                    }
                }
            }
            continue
        }
        if prop.flags.has(js_ast::PROPERTY_IS_STATIC) {
            if p.options.unsupported_js_features.has(compat::CLASS_STATIC_FIELD) {
                result.lower_all_static_fields = true
            }
            if p.options.ts.parse and not result.use_define_for_class_fields {
                result.lower_all_static_fields = true
            }
            if result.avoid_tdz {
                result.lower_all_static_fields = true
            }
        } else {
            if p.options.unsupported_js_features.has(compat::CLASS_FIELD) {
                result.lower_all_instance_fields = true
            }
            if p.options.ts.parse and not result.use_define_for_class_fields {
                result.lower_all_instance_fields = true
            }
        }
    }
    if result.lower_all_instance_fields and (class.extends_or_nil.data != nil) {
        result.shim_super_ctor_calls = true
    }
    return result
}

function property_prevents_keep_names(prop: &js_ast::Property) -> boolean {
    if prop.flags.has(js_ast::PROPERTY_IS_STATIC) {
        {
            let (str, ok) = try_as<&js_ast::EString>(prop.key.data)
            if ok and helpers::utf16_equals_string(str.value, "name") {
                return true
            }
        }
    }
    return false
}

// Lower class fields for environments that don't support them. This either
// takes a statement or an expression.
function (mutable p: &Parser).lower_class(stmt: js_ast::Stmt, mutable expr: js_ast::Expr, result: VisitClassResult) -> ([js_ast::Stmt], js_ast::Expr) {
    type ClassKind = uint8
    const CLASS_KIND_EXPR: ClassKind = 0
    const CLASS_KIND_STMT: ClassKind = 1
    const CLASS_KIND_EXPORT_STMT: ClassKind = 2
    const CLASS_KIND_EXPORT_DEFAULT_STMT: ClassKind = 3
    let mutable kind: ClassKind = 0
    let mutable class: &js_ast::Class = nil
    let mutable class_loc: logger::Loc = logger::Loc {}
    let mutable default_name: js_ast::LocRef = js_ast::LocRef {}
    let mutable name_to_keep: string = ""
    if stmt.data == nil {
        let (e, _) = try_as<&js_ast::EClass>(expr.data)
        class = &e.class
        kind = CLASS_KIND_EXPR
        if class.name != nil {
            let symbol = &p.symbols[class.name.ref.inner_index]
            name_to_keep = symbol.original_name
            if result.shadow_ref != js_ast::invalid_ref {
                p.merge_symbols(result.shadow_ref, class.name.ref)
            }
            if p.options.minify_syntax and (symbol.use_count_estimate == 0) {
                class.name = nil
            }
        }
    } else {
        {
            let (s, ok) = try_as<&js_ast::SClass>(stmt.data)
            if ok {
                class = &s.class
                if s.is_export {
                    kind = CLASS_KIND_EXPORT_STMT
                } else {
                    kind = CLASS_KIND_STMT
                }
                name_to_keep = p.symbols[class.name.ref.inner_index].original_name
            } else {
                let (s_1, _) = try_as<&js_ast::SExportDefault>(stmt.data)
                let (s2, _) = try_as<&js_ast::SClass>(s_1.value.data)
                class = &s2.class
                default_name = s_1.default_name
                kind = CLASS_KIND_EXPORT_DEFAULT_STMT
                if class.name != nil {
                    name_to_keep = p.symbols[class.name.ref.inner_index].original_name
                } else {
                    name_to_keep = "default"
                }
            }
        }
    }
    if stmt.data == nil {
        class_loc = expr.loc
    } else {
        class_loc = stmt.loc
    }
    let mutable ctor: &js_ast::EFunction = nil
    let mutable parameter_fields: [js_ast::Stmt] = nil
    let mutable instance_members: [js_ast::Stmt] = nil
    let mutable instance_private_methods: [js_ast::Stmt] = nil
    let mutable end = 0
    let mutable computed_property_cache: js_ast::Expr = js_ast::Expr {}
    let mutable private_members: [js_ast::Expr] = nil
    let mutable static_members: [js_ast::Expr] = nil
    let mutable static_private_methods: [js_ast::Expr] = nil
    let mutable instance_decorators: [js_ast::Expr] = nil
    let mutable static_decorators: [js_ast::Expr] = nil
    let mutable name_func: () -> js_ast::Expr = nil
    let mutable wrap_func: (js_ast::Expr) -> js_ast::Expr = nil
    let mutable did_capture_class_expr = false
    name_func = function() -> js_ast::Expr {
        if kind == CLASS_KIND_EXPR {
            let class_expr = &js_ast::EClass { class: *class }
            class = &class_expr.class
            (name_func, wrap_func) = p.capture_value_with_possible_side_effects(class_loc, 2, js_ast::Expr { loc: class_loc, data: class_expr }, VALUE_DEFINITELY_NOT_MUTATED)
            expr = name_func()
            did_capture_class_expr = true
            let name = name_func()
            if class.name != nil {
                p.merge_symbols(class.name.ref, assert_as<&js_ast::EIdentifier>(name.data).ref)
                class.name = nil
            }
            return name
        } else {
            if class.name == nil {
                if kind == CLASS_KIND_EXPORT_DEFAULT_STMT {
                    class.name = &default_name
                } else {
                    class.name = &js_ast::LocRef { loc: class_loc, ref: p.generate_temp_ref(TEMP_REF_NO_DECLARE, "") }
                }
            }
            p.record_usage(class.name.ref)
            return js_ast::Expr { loc: class.name.loc, data: &js_ast::EIdentifier { ref: class.name.ref } }
        }
    }
    let class_lowering_info = p.compute_class_lowering_info(class)
    for prop in class.properties {
        if prop.kind == js_ast::PROPERTY_CLASS_STATIC_BLOCK {
            if p.options.unsupported_js_features.has(compat::CLASS_STATIC_BLOCKS) {
                {
                    let block = *prop.class_static_block
                    if block.block.stmts.length() > 0 {
                        static_members = static_members.appending(js_ast::Expr { loc: prop.loc, data: &js_ast::ECall { target: js_ast::Expr { loc: prop.loc, data: &js_ast::EArrow { body: js_ast::FnBody { loc: block.loc, block: block.block } } } } })
                    }
                }
                continue
            }
            class.properties[end] = prop
            end += 1
            continue
        }
        if p.options.keep_names and property_prevents_keep_names(&prop) {
            name_to_keep = ""
        }
        if p.options.ts.parse and prop.flags.has(js_ast::PROPERTY_IS_METHOD) {
            {
                let (fn, ok_1) = try_as<&js_ast::EFunction>(prop.value_or_nil.data)
                if ok_1 {
                    let mutable is_constructor = false
                    {
                        let (key, ok_2) = try_as<&js_ast::EString>(prop.key.data)
                        if ok_2 {
                            is_constructor = helpers::utf16_equals_string(key.value, "constructor")
                        }
                    }
                    let mutable args = fn.fn.args
                    for (i, arg) in args {
                        for decorator in arg.decorators {
                            let mutable decorators: &[js_ast::Expr] = &prop.decorators
                            if is_constructor {
                                decorators = &class.decorators
                            }
                            *decorators = (*decorators).appending(p.call_runtime(decorator.loc, "__decorateParam", ([js_ast::Expr]) { js_ast::Expr { loc: decorator.loc, data: &js_ast::ENumber { value: (i as float) } }, decorator }))
                            args[i].decorators = nil
                        }
                    }
                }
            }
        }
        let (private_, _) = try_as<&js_ast::EPrivateIdentifier>(prop.key.data)
        let must_lower_private = (private_ != nil) and p.private_symbol_needs_to_be_lowered(private_)
        let mutable should_omit_field_initializer = p.options.ts.parse and not prop.flags.has(js_ast::PROPERTY_IS_METHOD) and (prop.initializer_or_nil.data == nil) and not class_lowering_info.use_define_for_class_fields and not must_lower_private
        let mutable must_lower_field = false
        if not prop.flags.has(js_ast::PROPERTY_IS_METHOD) {
            if prop.flags.has(js_ast::PROPERTY_IS_STATIC) {
                must_lower_field = class_lowering_info.lower_all_static_fields
            } else {
                must_lower_field = class_lowering_info.lower_all_instance_fields
            }
        }
        if (prop.kind == js_ast::PROPERTY_DECLARE) and (prop.value_or_nil.data == nil) {
            must_lower_field = true
            should_omit_field_initializer = true
        }
        let mutable key_expr_no_side_effects = prop.key
        if prop.flags.has(js_ast::PROPERTY_IS_COMPUTED) and ((prop.decorators.length() > 0) or must_lower_field or (computed_property_cache.data != nil)) {
            let mutable needs_key = true
            if (prop.decorators.length() == 0) and (prop.flags.has(js_ast::PROPERTY_IS_METHOD) or should_omit_field_initializer or not must_lower_field) {
                needs_key = false
            }
            if not needs_key {
                computed_property_cache = js_ast::join_with_comma(computed_property_cache, prop.key)
            } else {
                {
                    let (_, ok_3) = try_as<&js_ast::EString>(prop.key.data)
                    if not ok_3 {
                        let ref = p.generate_temp_ref(TEMP_REF_NEEDS_DECLARE, "")
                        p.record_usage(ref)
                        computed_property_cache = js_ast::join_with_comma(computed_property_cache, js_ast::assign(js_ast::Expr { loc: prop.key.loc, data: &js_ast::EIdentifier { ref: ref } }, prop.key))
                        prop.key = js_ast::Expr { loc: prop.key.loc, data: &js_ast::EIdentifier { ref: ref } }
                        key_expr_no_side_effects = prop.key
                    }
                }
            }
            if not must_lower_field {
                prop.key = computed_property_cache
                computed_property_cache = js_ast::Expr {}
            }
        }
        if p.options.ts.parse {
            if prop.decorators.length() > 0 {
                let loc = prop.key.loc
                let mutable descriptor_key: js_ast::Expr = js_ast::Expr {}
                when key_expr_no_side_effects.data is {
                    &js_ast::ENumber as k => {
                        descriptor_key = js_ast::Expr { loc: loc, data: &js_ast::ENumber { value: k.value } }
                    }
                    &js_ast::EString as k => {
                        descriptor_key = js_ast::Expr { loc: loc, data: &js_ast::EString { value: k.value } }
                    }
                    &js_ast::EIdentifier as k => {
                        descriptor_key = js_ast::Expr { loc: loc, data: &js_ast::EIdentifier { ref: k.ref } }
                    }
                    _ => {
                        panic("Internal error")
                    }
                }
                let mutable descriptor_kind = (1 as float)
                if not prop.flags.has(js_ast::PROPERTY_IS_METHOD) {
                    descriptor_kind = 2
                }
                let mutable target: js_ast::Expr = js_ast::Expr {}
                if prop.flags.has(js_ast::PROPERTY_IS_STATIC) {
                    target = name_func()
                } else {
                    target = js_ast::Expr { loc: loc, data: &js_ast::EDot { target: name_func(), name: "prototype", name_loc: loc } }
                }
                let decorator_1 = p.call_runtime(loc, "__decorateClass", ([js_ast::Expr]) { js_ast::Expr { loc: loc, data: &js_ast::EArray { items: prop.decorators } }, target, descriptor_key, js_ast::Expr { loc: loc, data: &js_ast::ENumber { value: descriptor_kind } } })
                prop.decorators = nil
                if prop.flags.has(js_ast::PROPERTY_IS_STATIC) {
                    static_decorators = static_decorators.appending(decorator_1)
                } else {
                    instance_decorators = instance_decorators.appending(decorator_1)
                }
            }
        }
        if not prop.flags.has(js_ast::PROPERTY_IS_METHOD) and must_lower_field {
            if not should_omit_field_initializer {
                let loc_1 = prop.loc
                let mutable target_1: js_ast::Expr = js_ast::Expr {}
                if prop.flags.has(js_ast::PROPERTY_IS_STATIC) {
                    target_1 = name_func()
                } else {
                    target_1 = js_ast::Expr { loc: loc_1, data: js_ast::e_this_shared }
                }
                let mutable init: js_ast::Expr = js_ast::Expr {}
                if prop.initializer_or_nil.data != nil {
                    init = prop.initializer_or_nil
                } else {
                    init = js_ast::Expr { loc: loc_1, data: js_ast::e_undefined_shared }
                }
                let mutable member_expr: js_ast::Expr = js_ast::Expr {}
                if must_lower_private {
                    let ref_1 = p.generate_temp_ref(TEMP_REF_NEEDS_DECLARE, "_" + p.symbols[private_.ref.inner_index].original_name[1..])
                    p.symbols[private_.ref.inner_index].link = ref_1
                    if p.weak_map_ref == js_ast::invalid_ref {
                        p.weak_map_ref = p.new_symbol(js_ast::SYMBOL_UNBOUND, "WeakMap")
                        p.module_scope.generated = p.module_scope.generated.appending(p.weak_map_ref)
                    }
                    private_members = private_members.appending(js_ast::assign(js_ast::Expr { loc: prop.key.loc, data: &js_ast::EIdentifier { ref: ref_1 } }, js_ast::Expr { loc: prop.key.loc, data: &js_ast::ENew { target: js_ast::Expr { loc: prop.key.loc, data: &js_ast::EIdentifier { ref: p.weak_map_ref } } } }))
                    p.record_usage(ref_1)
                    member_expr = p.call_runtime(loc_1, "__privateAdd", ([js_ast::Expr]) { target_1, js_ast::Expr { loc: prop.key.loc, data: &js_ast::EIdentifier { ref: ref_1 } }, init })
                    p.record_usage(ref_1)
                } else if (private_ == nil) and class_lowering_info.use_define_for_class_fields {
                    let mutable args_1: [js_ast::Expr] = nil
                    {
                        let (_, ok_4) = try_as<&js_ast::EUndefined>(init.data)
                        if ok_4 {
                            args_1 = ([js_ast::Expr]) { target_1, prop.key }
                        } else {
                            args_1 = ([js_ast::Expr]) { target_1, prop.key, init }
                        }
                    }
                    member_expr = js_ast::Expr { loc: loc_1, data: &js_ast::ECall { target: p.import_from_runtime(loc_1, "__publicField"), args: args_1, kind: js_ast::INTERNAL_PUBLIC_FIELD_CALL } }
                } else {
                    {
                        let (key_1, ok_5) = try_as<&js_ast::EString>(prop.key.data)
                        if ok_5 and not prop.flags.has(js_ast::PROPERTY_IS_COMPUTED) and not prop.flags.has(js_ast::PROPERTY_PREFER_QUOTED_KEY) {
                            target_1 = js_ast::Expr { loc: loc_1, data: &js_ast::EDot { target: target_1, name: helpers::utf16_to_string(key_1.value), name_loc: prop.key.loc } }
                        } else {
                            target_1 = js_ast::Expr { loc: loc_1, data: &js_ast::EIndex { target: target_1, index: prop.key } }
                        }
                    }
                    member_expr = js_ast::assign(target_1, init)
                }
                if prop.flags.has(js_ast::PROPERTY_IS_STATIC) {
                    static_members = static_members.appending(member_expr)
                } else {
                    instance_members = instance_members.appending(js_ast::Stmt { loc: loc_1, data: &js_ast::SExpr { value: member_expr } })
                }
            }
            if (private_ == nil) or must_lower_private {
                continue
            }
            prop.initializer_or_nil = js_ast::Expr {}
        }
        if prop.flags.has(js_ast::PROPERTY_IS_METHOD) {
            if must_lower_private {
                let loc_2 = prop.loc
                if p.symbols[private_.ref.inner_index].link == js_ast::invalid_ref {
                    let ref_2 = p.generate_temp_ref(TEMP_REF_NEEDS_DECLARE, "_" + p.symbols[private_.ref.inner_index].original_name[1..])
                    p.symbols[private_.ref.inner_index].link = ref_2
                    if p.weak_set_ref == js_ast::invalid_ref {
                        p.weak_set_ref = p.new_symbol(js_ast::SYMBOL_UNBOUND, "WeakSet")
                        p.module_scope.generated = p.module_scope.generated.appending(p.weak_set_ref)
                    }
                    private_members = private_members.appending(js_ast::assign(js_ast::Expr { loc: prop.key.loc, data: &js_ast::EIdentifier { ref: ref_2 } }, js_ast::Expr { loc: prop.key.loc, data: &js_ast::ENew { target: js_ast::Expr { loc: prop.key.loc, data: &js_ast::EIdentifier { ref: p.weak_set_ref } } } }))
                    p.record_usage(ref_2)
                    let mutable target_2: js_ast::Expr = js_ast::Expr {}
                    if prop.flags.has(js_ast::PROPERTY_IS_STATIC) {
                        target_2 = name_func()
                    } else {
                        target_2 = js_ast::Expr { loc: loc_2, data: js_ast::e_this_shared }
                    }
                    let method_expr = p.call_runtime(loc_2, "__privateAdd", ([js_ast::Expr]) { target_2, js_ast::Expr { loc: prop.key.loc, data: &js_ast::EIdentifier { ref: ref_2 } } })
                    p.record_usage(ref_2)
                    if prop.flags.has(js_ast::PROPERTY_IS_STATIC) {
                        static_private_methods = static_private_methods.appending(method_expr)
                    } else {
                        instance_private_methods = instance_private_methods.appending(js_ast::Stmt { loc: loc_2, data: &js_ast::SExpr { value: method_expr } })
                    }
                }
                let method_ref = p.generate_temp_ref(TEMP_REF_NEEDS_DECLARE, "_")
                if prop.kind == js_ast::PROPERTY_SET {
                    p.symbols[method_ref.inner_index].link = p.private_setters[private_.ref]
                } else {
                    p.symbols[method_ref.inner_index].link = p.private_getters[private_.ref]
                }
                p.record_usage(method_ref)
                private_members = private_members.appending(js_ast::assign(js_ast::Expr { loc: prop.key.loc, data: &js_ast::EIdentifier { ref: method_ref } }, prop.value_or_nil))
                continue
            } else {
                {
                    let (key_2, ok_6) = try_as<&js_ast::EString>(prop.key.data)
                    if ok_6 and helpers::utf16_equals_string(key_2.value, "constructor") {
                        {
                            let (fn_1, ok_7) = try_as<&js_ast::EFunction>(prop.value_or_nil.data)
                            if ok_7 {
                                ctor = fn_1
                                if p.options.ts.parse {
                                    for arg_1 in ctor.fn.args {
                                        if arg_1.is_type_script_ctor_field {
                                            {
                                                let (id, ok_8) = try_as<&js_ast::BIdentifier>(arg_1.binding.data)
                                                if ok_8 {
                                                    parameter_fields = parameter_fields.appending(js_ast::assign_stmt(js_ast::Expr { loc: arg_1.binding.loc, data: p.dot_or_mangled_prop_visit(js_ast::Expr { loc: arg_1.binding.loc, data: js_ast::e_this_shared }, p.symbols[id.ref.inner_index].original_name, arg_1.binding.loc) }, js_ast::Expr { loc: arg_1.binding.loc, data: &js_ast::EIdentifier { ref: id.ref } }))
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
        class.properties[end] = prop
        end += 1
    }
    class.properties = class.properties[..<end]
    if (parameter_fields.length() > 0) or (instance_private_methods.length() > 0) or (instance_members.length() > 0) or ((ctor != nil) and (result.super_ctor_ref != js_ast::invalid_ref)) {
        if ctor == nil {
            ctor = &js_ast::EFunction { fn: js_ast::Fn { body: js_ast::FnBody { loc: class_loc } } }
            class.properties = class.properties.appending(js_ast::Property { flags: js_ast::PROPERTY_IS_METHOD, loc: class_loc, key: js_ast::Expr { loc: class_loc, data: &js_ast::EString { value: helpers::string_to_utf16("constructor") } }, value_or_nil: js_ast::Expr { loc: class_loc, data: ctor } })
            if class.extends_or_nil.data != nil {
                let mutable target_3 = js_ast::Expr { loc: class_loc, data: js_ast::e_super_shared }
                if class_lowering_info.shim_super_ctor_calls {
                    p.record_usage(result.super_ctor_ref)
                    target_3.data = &js_ast::EIdentifier { ref: result.super_ctor_ref }
                }
                let arguments_ref = p.new_symbol(js_ast::SYMBOL_UNBOUND, "arguments")
                p.current_scope.generated = p.current_scope.generated.appending(arguments_ref)
                ctor.fn.body.block.stmts = ctor.fn.body.block.stmts.appending(js_ast::Stmt { loc: class_loc, data: &js_ast::SExpr { value: js_ast::Expr { loc: class_loc, data: &js_ast::ECall { target: target_3, args: ([js_ast::Expr]) { js_ast::Expr { loc: class_loc, data: &js_ast::ESpread { value: js_ast::Expr { loc: class_loc, data: &js_ast::EIdentifier { ref: arguments_ref } } } } } } } } })
            }
        }
        let mutable generated_stmts = ([js_ast::Stmt])::with_capacity(parameter_fields.length() + instance_private_methods.length() + instance_members.length())
        generated_stmts = generated_stmts.extend(parameter_fields)
        generated_stmts = generated_stmts.extend(instance_private_methods)
        generated_stmts = generated_stmts.extend(instance_members)
        p.insert_stmts_after_super_call(&ctor.fn.body, generated_stmts, result.super_ctor_ref)
        {
            let mutable i_1 = 0
            while i_1 < class.properties.length() {
                if class.properties[i_1].value_or_nil.data == ctor {
                    let ctor_prop = class.properties[i_1]
                    {
                        let mutable j = i_1
                        while j > 0 {
                            class.properties[j] = class.properties[j - 1]
                            j -= 1
                        }
                    }
                    class.properties[0] = ctor_prop
                    break
                }
                i_1 += 1
            }
        }
    }
    if kind == CLASS_KIND_EXPR {
        let mutable name_to_join: js_ast::Expr = js_ast::Expr {}
        if did_capture_class_expr or (computed_property_cache.data != nil) or (private_members.length() > 0) or (static_private_methods.length() > 0) or (static_members.length() > 0) {
            name_to_join = name_func()
        }
        if p.options.keep_names and (name_to_keep != "") {
            expr = p.keep_expr_symbol_name(expr, name_to_keep)
        }
        if computed_property_cache.data != nil {
            expr = js_ast::join_with_comma(expr, computed_property_cache)
        }
        for value in private_members {
            expr = js_ast::join_with_comma(expr, value)
        }
        for value_1 in static_private_methods {
            expr = js_ast::join_with_comma(expr, value_1)
        }
        for value_2 in static_members {
            expr = js_ast::join_with_comma(expr, value_2)
        }
        if name_to_join.data != nil {
            expr = js_ast::join_with_comma(expr, name_to_join)
        }
        if wrap_func != nil {
            expr = wrap_func(expr)
        }
        return (nil, expr)
    }
    let has_potential_shadow_capture_escape = (result.shadow_ref != js_ast::invalid_ref) and ((computed_property_cache.data != nil) or (private_members.length() > 0) or (static_private_methods.length() > 0) or (static_members.length() > 0) or (instance_decorators.length() > 0) or (static_decorators.length() > 0) or (class.decorators.length() > 0))
    let mutable keep_name_stmt: js_ast::Stmt = js_ast::Stmt {}
    if p.options.keep_names and (name_to_keep != "") {
        let name_1 = name_func()
        keep_name_stmt = p.keep_stmt_symbol_name(name_1.loc, assert_as<&js_ast::EIdentifier>(name_1.data).ref, name_to_keep)
    }
    let mutable stmts: [js_ast::Stmt] = nil
    let mutable name_for_class_decorators: js_ast::LocRef = js_ast::LocRef {}
    let mutable generated_local_stmt = false
    if (class.decorators.length() > 0) or has_potential_shadow_capture_escape or class_lowering_info.avoid_tdz {
        generated_local_stmt = true
        let name_2 = name_func()
        let name_ref = assert_as<&js_ast::EIdentifier>(name_2.data).ref
        name_for_class_decorators = js_ast::LocRef { loc: name_2.loc, ref: name_ref }
        let class_expr_1 = js_ast::EClass { class: *class }
        class = &class_expr_1.class
        let mutable init_1 = js_ast::Expr { loc: class_loc, data: &class_expr_1 }
        if has_potential_shadow_capture_escape and (class.decorators.length() == 0) {
            let capture_ref = p.new_symbol(js_ast::SYMBOL_OTHER, p.symbols[result.shadow_ref.inner_index].original_name)
            p.current_scope.generated = p.current_scope.generated.appending(capture_ref)
            p.record_declared_symbol(capture_ref)
            p.merge_symbols(result.shadow_ref, capture_ref)
            stmts = stmts.appending(js_ast::Stmt { loc: class_loc, data: &js_ast::SLocal { kind: p.select_local_kind(js_ast::LOCAL_CONST), decls: ([js_ast::Decl]) { js_ast::Decl { binding: js_ast::Binding { loc: name_2.loc, data: &js_ast::BIdentifier { ref: capture_ref } }, value_or_nil: init_1 } } } })
            init_1 = js_ast::Expr { loc: class_loc, data: &js_ast::EIdentifier { ref: capture_ref } }
            p.record_usage(capture_ref)
        } else {
            if result.shadow_ref != js_ast::invalid_ref {
                p.merge_symbols(result.shadow_ref, name_ref)
            }
        }
        stmts = stmts.appending(js_ast::Stmt { loc: class_loc, data: &js_ast::SLocal { kind: p.select_local_kind(js_ast::LOCAL_LET), is_export: kind == CLASS_KIND_EXPORT_STMT, decls: ([js_ast::Decl]) { js_ast::Decl { binding: js_ast::Binding { loc: name_2.loc, data: &js_ast::BIdentifier { ref: name_ref } }, value_or_nil: init_1 } } } })
        p.record_usage(name_ref)
    } else {
        when kind is {
            CLASS_KIND_STMT => {
                stmts = stmts.appending(js_ast::Stmt { loc: class_loc, data: &js_ast::SClass { class: *class } })
            }
            CLASS_KIND_EXPORT_STMT => {
                stmts = stmts.appending(js_ast::Stmt { loc: class_loc, data: &js_ast::SClass { class: *class, is_export: true } })
            }
            CLASS_KIND_EXPORT_DEFAULT_STMT => {
                stmts = stmts.appending(js_ast::Stmt { loc: class_loc, data: &js_ast::SExportDefault { default_name: default_name, value: js_ast::Stmt { loc: class_loc, data: &js_ast::SClass { class: *class } } } })
            }
        }
        if (class.name != nil) and (result.shadow_ref != js_ast::invalid_ref) {
            p.merge_symbols(result.shadow_ref, class.name.ref)
        }
    }
    if keep_name_stmt.data != nil {
        stmts = stmts.appending(keep_name_stmt)
    }
    if computed_property_cache.data != nil {
        stmts = stmts.appending(js_ast::Stmt { loc: expr.loc, data: &js_ast::SExpr { value: computed_property_cache } })
    }
    for expr_1 in private_members {
        stmts = stmts.appending(js_ast::Stmt { loc: expr_1.loc, data: &js_ast::SExpr { value: expr_1 } })
    }
    for expr_2 in static_private_methods {
        stmts = stmts.appending(js_ast::Stmt { loc: expr_2.loc, data: &js_ast::SExpr { value: expr_2 } })
    }
    for expr_3 in static_members {
        stmts = stmts.appending(js_ast::Stmt { loc: expr_3.loc, data: &js_ast::SExpr { value: expr_3 } })
    }
    for expr_4 in instance_decorators {
        stmts = stmts.appending(js_ast::Stmt { loc: expr_4.loc, data: &js_ast::SExpr { value: expr_4 } })
    }
    for expr_5 in static_decorators {
        stmts = stmts.appending(js_ast::Stmt { loc: expr_5.loc, data: &js_ast::SExpr { value: expr_5 } })
    }
    if class.decorators.length() > 0 {
        stmts = stmts.appending(js_ast::assign_stmt(js_ast::Expr { loc: name_for_class_decorators.loc, data: &js_ast::EIdentifier { ref: name_for_class_decorators.ref } }, p.call_runtime(class_loc, "__decorateClass", ([js_ast::Expr]) { js_ast::Expr { loc: class_loc, data: &js_ast::EArray { items: class.decorators } }, js_ast::Expr { loc: name_for_class_decorators.loc, data: &js_ast::EIdentifier { ref: name_for_class_decorators.ref } } })))
        p.record_usage(name_for_class_decorators.ref)
        p.record_usage(name_for_class_decorators.ref)
        class.decorators = nil
    }
    if generated_local_stmt {
        if kind == CLASS_KIND_EXPORT_DEFAULT_STMT {
            stmts = stmts.appending(js_ast::Stmt { loc: class_loc, data: &js_ast::SExportClause { items: ([js_ast::ClauseItem]) { js_ast::ClauseItem { alias: "default", name: default_name } } } })
        }
        class.name = nil
    }
    return (stmts, js_ast::Expr {})
}

// Replace "super()" calls with our shim so that we can guarantee
// that instance field initialization doesn't happen before "super()"
// is called, since at that point "this" isn't available.
function (mutable p: &Parser).insert_stmts_after_super_call(mutable body: &js_ast::FnBody, mutable stmts_to_insert: [js_ast::Stmt], super_ctor_ref: js_ast::Ref) {
    if (super_ctor_ref == js_ast::invalid_ref) or (p.symbols[super_ctor_ref.inner_index].use_count_estimate == 0) {
        body.block.stmts = stmts_to_insert.extend(body.block.stmts)
        return
    }
    if p.symbols[super_ctor_ref.inner_index].use_count_estimate == 1 {
        for (i, stmt) in body.block.stmts {
            let mutable before: js_ast::Expr = js_ast::Expr {}
            let mutable call_loc: logger::Loc = logger::Loc {}
            let mutable call_data: &js_ast::ECall = nil
            let mutable after: js_ast::Stmt = js_ast::Stmt {}
            when stmt.data is {
                &js_ast::SExpr as s => {
                    {
                        let (b, loc, c, a) = find_first_top_level_super_call(s.value, super_ctor_ref)
                        if c != nil {
                            (before, call_loc, call_data) = (b, loc, c)
                            if a.data != nil {
                                s.value = a
                                after = js_ast::Stmt { loc: a.loc, data: s }
                            }
                        }
                    }
                }
                &js_ast::SReturn as s => {
                    if s.value_or_nil.data != nil {
                        {
                            let (b_1, loc_1, c_1, a_1) = find_first_top_level_super_call(s.value_or_nil, super_ctor_ref)
                            if (c_1 != nil) and (a_1.data != nil) {
                                (before, call_loc, call_data) = (b_1, loc_1, c_1)
                                s.value_or_nil = a_1
                                after = js_ast::Stmt { loc: a_1.loc, data: s }
                            }
                        }
                    }
                }
                &js_ast::SThrow as s => {
                    {
                        let (b_2, loc_2, c_2, a_2) = find_first_top_level_super_call(s.value, super_ctor_ref)
                        if (c_2 != nil) and (a_2.data != nil) {
                            (before, call_loc, call_data) = (b_2, loc_2, c_2)
                            s.value = a_2
                            after = js_ast::Stmt { loc: a_2.loc, data: s }
                        }
                    }
                }
                &js_ast::SIf as s => {
                    {
                        let (b_3, loc_3, c_3, a_3) = find_first_top_level_super_call(s.test, super_ctor_ref)
                        if (c_3 != nil) and (a_3.data != nil) {
                            (before, call_loc, call_data) = (b_3, loc_3, c_3)
                            s.test = a_3
                            after = js_ast::Stmt { loc: a_3.loc, data: s }
                        }
                    }
                }
                &js_ast::SSwitch as s => {
                    {
                        let (b_4, loc_4, c_4, a_4) = find_first_top_level_super_call(s.test, super_ctor_ref)
                        if (c_4 != nil) and (a_4.data != nil) {
                            (before, call_loc, call_data) = (b_4, loc_4, c_4)
                            s.test = a_4
                            after = js_ast::Stmt { loc: a_4.loc, data: s }
                        }
                    }
                }
                &js_ast::SFor as s => {
                    {
                        let (mutable expr, ok) = try_as<&js_ast::SExpr>(s.init_or_nil.data)
                        if ok {
                            {
                                let (b_5, loc_5, c_5, a_5) = find_first_top_level_super_call(expr.value, super_ctor_ref)
                                if c_5 != nil {
                                    (before, call_loc, call_data) = (b_5, loc_5, c_5)
                                    if a_5.data != nil {
                                        expr.value = a_5
                                    } else {
                                        s.init_or_nil.data = nil
                                    }
                                    after = js_ast::Stmt { loc: a_5.loc, data: s }
                                }
                            }
                        }
                    }
                }
            }
            if call_data != nil {
                call_data.target.data = js_ast::e_super_shared
                p.ignore_usage(super_ctor_ref)
                let stmts_before = body.block.stmts[..<i]
                let stmts_after = body.block.stmts[i + 1..]
                let mutable stmts = ([js_ast::Stmt])::with_length(0).extend(stmts_before)
                if before.data != nil {
                    stmts = stmts.appending(js_ast::Stmt { loc: before.loc, data: &js_ast::SExpr { value: before } })
                }
                stmts = stmts.appending(js_ast::Stmt { loc: call_loc, data: &js_ast::SExpr { value: js_ast::Expr { loc: call_loc, data: call_data } } })
                stmts = stmts.extend(stmts_to_insert)
                if after.data != nil {
                    stmts = stmts.appending(after)
                }
                stmts = stmts.extend(stmts_after)
                body.block.stmts = stmts
                return
            }
        }
    }
    let args_ref = p.new_symbol(js_ast::SYMBOL_OTHER, "args")
    p.current_scope.generated = p.current_scope.generated.appending(args_ref)
    stmts_to_insert = ([js_ast::Stmt]) { js_ast::Stmt { loc: body.loc, data: &js_ast::SExpr { value: js_ast::Expr { loc: body.loc, data: &js_ast::ECall { target: js_ast::Expr { loc: body.loc, data: js_ast::e_super_shared }, args: ([js_ast::Expr]) { js_ast::Expr { loc: body.loc, data: &js_ast::ESpread { value: js_ast::Expr { loc: body.loc, data: &js_ast::EIdentifier { ref: args_ref } } } } } } } } } }.extend(stmts_to_insert)
    body.block.stmts = ([js_ast::Stmt]) { js_ast::Stmt { loc: body.loc, data: &js_ast::SLocal { decls: ([js_ast::Decl]) { js_ast::Decl { binding: js_ast::Binding { loc: body.loc, data: &js_ast::BIdentifier { ref: super_ctor_ref } }, value_or_nil: js_ast::Expr { loc: body.loc, data: &js_ast::EArrow { has_rest_arg: true, args: ([js_ast::Arg]) { js_ast::Arg { binding: js_ast::Binding { loc: body.loc, data: &js_ast::BIdentifier { ref: args_ref } } } }, body: js_ast::FnBody { loc: body.loc, block: js_ast::SBlock { stmts: stmts_to_insert } } } } } } } } }.extend(body.block.stmts)
}

function find_first_top_level_super_call(expr: js_ast::Expr, super_ctor_ref: js_ast::Ref) -> (js_ast::Expr, logger::Loc, &js_ast::ECall, js_ast::Expr) {
    {
        let (mutable call, ok) = try_as<&js_ast::ECall>(expr.data)
        if ok {
            {
                let (target, ok_1) = try_as<&js_ast::EIdentifier>(call.target.data)
                if ok_1 and (target.ref == super_ctor_ref) {
                    call.target.data = js_ast::e_super_shared
                    return (js_ast::Expr {}, expr.loc, call, js_ast::Expr {})
                }
            }
        }
    }
    {
        let (comma, ok_2) = try_as<&js_ast::EBinary>(expr.data)
        if ok_2 and (comma.op == js_ast::BIN_OP_COMMA) {
            {
                let (before, loc, mutable call_1, after) = find_first_top_level_super_call(comma.left, super_ctor_ref)
                if call_1 != nil {
                    return (before, loc, call_1, js_ast::join_with_comma(after, comma.right))
                }
            }
            {
                let (before_1, loc_1, mutable call_2, after_1) = find_first_top_level_super_call(comma.right, super_ctor_ref)
                if call_2 != nil {
                    return (js_ast::join_with_comma(comma.left, before_1), loc_1, call_2, after_1)
                }
            }
        }
    }
    return (js_ast::Expr {}, logger::Loc {}, nil, js_ast::Expr {})
}

function (p: &Parser).lower_template_literal(loc: logger::Loc, e: &js_ast::ETemplate, tag_this_func: () -> js_ast::Expr, tag_wrap_func: (js_ast::Expr) -> js_ast::Expr) -> js_ast::Expr {
    if e.tag_or_nil.data == nil {
        let mutable value: js_ast::Expr = js_ast::Expr {}
        value = js_ast::Expr { loc: loc, data: &js_ast::EString { value: e.head_cooked, legacy_octal_loc: e.legacy_octal_loc } }
        for part in e.parts {
            let mutable args: [js_ast::Expr] = nil
            if part.tail_cooked.length() > 0 {
                args = ([js_ast::Expr]) { part.value, js_ast::Expr { loc: part.tail_loc, data: &js_ast::EString { value: part.tail_cooked } } }
            } else {
                args = ([js_ast::Expr]) { part.value }
            }
            value = js_ast::Expr { loc: loc, data: &js_ast::ECall { target: js_ast::Expr { loc: loc, data: &js_ast::EDot { target: value, name: "concat", name_loc: part.value.loc } }, args: args, kind: js_ast::TARGET_WAS_ORIGINALLY_PROPERTY_ACCESS } }
        }
        return value
    }
    let mutable needs_raw = false
    let mutable cooked = ([js_ast::Expr])::with_length(0)
    let mutable raw = ([js_ast::Expr])::with_length(0)
    let mutable args_1 = ([js_ast::Expr])::with_capacity(1 + e.parts.length())
    args_1 = args_1.appending(js_ast::Expr {})
    if e.head_cooked == nil {
        cooked = cooked.appending(js_ast::Expr { loc: e.head_loc, data: js_ast::e_undefined_shared })
        needs_raw = true
    } else {
        cooked = cooked.appending(js_ast::Expr { loc: e.head_loc, data: &js_ast::EString { value: e.head_cooked } })
        if not helpers::utf16_equals_string(e.head_cooked, e.head_raw) {
            needs_raw = true
        }
    }
    raw = raw.appending(js_ast::Expr { loc: e.head_loc, data: &js_ast::EString { value: helpers::string_to_utf16(e.head_raw) } })
    for part_1 in e.parts {
        args_1 = args_1.appending(part_1.value)
        if part_1.tail_cooked == nil {
            cooked = cooked.appending(js_ast::Expr { loc: part_1.tail_loc, data: js_ast::e_undefined_shared })
            needs_raw = true
        } else {
            cooked = cooked.appending(js_ast::Expr { loc: part_1.tail_loc, data: &js_ast::EString { value: part_1.tail_cooked } })
            if not helpers::utf16_equals_string(part_1.tail_cooked, part_1.tail_raw) {
                needs_raw = true
            }
        }
        raw = raw.appending(js_ast::Expr { loc: part_1.tail_loc, data: &js_ast::EString { value: helpers::string_to_utf16(part_1.tail_raw) } })
    }
    let cooked_array = js_ast::Expr { loc: e.head_loc, data: &js_ast::EArray { items: cooked, is_single_line: true } }
    let mutable arrays: [js_ast::Expr] = nil
    if needs_raw {
        arrays = ([js_ast::Expr]) { cooked_array, js_ast::Expr { loc: e.head_loc, data: &js_ast::EArray { items: raw, is_single_line: true } } }
    } else {
        arrays = ([js_ast::Expr]) { cooked_array }
    }
    let template_obj = p.call_runtime(e.head_loc, "__template", arrays)
    let temp_ref = p.generate_top_level_temp_ref()
    p.record_usage(temp_ref)
    p.record_usage(temp_ref)
    args_1[0] = js_ast::Expr { loc: loc, data: &js_ast::EBinary { op: js_ast::BIN_OP_LOGICAL_OR, left: js_ast::Expr { loc: loc, data: &js_ast::EIdentifier { ref: temp_ref } }, right: js_ast::Expr { loc: loc, data: &js_ast::EBinary { op: js_ast::BIN_OP_ASSIGN, left: js_ast::Expr { loc: loc, data: &js_ast::EIdentifier { ref: temp_ref } }, right: template_obj } } } }
    if tag_this_func != nil {
        return tag_wrap_func(js_ast::Expr { loc: loc, data: &js_ast::ECall { target: js_ast::Expr { loc: loc, data: &js_ast::EDot { target: e.tag_or_nil, name: "call", name_loc: e.head_loc } }, args: ([js_ast::Expr]) { tag_this_func() }.extend(args_1), kind: js_ast::TARGET_WAS_ORIGINALLY_PROPERTY_ACCESS } })
    }
    let mutable kind = js_ast::NORMAL_CALL
    if e.tag_was_originally_property_access {
        kind = js_ast::TARGET_WAS_ORIGINALLY_PROPERTY_ACCESS
    }
    return js_ast::Expr { loc: loc, data: &js_ast::ECall { target: e.tag_or_nil, args: args_1, kind: kind } }
}

function (p: &Parser).should_lower_super_property_access(expr: js_ast::Expr) -> boolean {
    if p.fn_or_arrow_data_visit.should_lower_super_property_access {
        let (_, is_super) = try_as<&js_ast::ESuper>(expr.data)
        return is_super
    }
    return false
}

function (p: &Parser).call_super_property_wrapper(loc: logger::Loc, key: js_ast::Expr) -> js_ast::Expr {
    let ref = *p.fn_only_data_visit.class_name_ref
    p.record_usage(ref)
    let mutable class = js_ast::Expr { loc: loc, data: &js_ast::EIdentifier { ref: ref } }
    let mutable this = js_ast::Expr { loc: loc, data: js_ast::e_this_shared }
    if p.fn_only_data_visit.should_replace_this_with_class_name_ref {
        p.record_usage(ref)
        this.data = &js_ast::EIdentifier { ref: ref }
    }
    if not p.fn_only_data_visit.is_in_static_class_context {
        class.data = &js_ast::EDot { target: class, name_loc: loc, name: "prototype" }
    }
    return js_ast::Expr { loc: loc, data: &js_ast::EDot { target: p.call_runtime(loc, "__superWrapper", ([js_ast::Expr]) { class, this, key }), name: "_", name_loc: loc } }
}

function (p: &Parser).lower_super_property_get(loc: logger::Loc, key: js_ast::Expr) -> js_ast::Expr {
    let ref = *p.fn_only_data_visit.class_name_ref
    p.record_usage(ref)
    let mutable class = js_ast::Expr { loc: loc, data: &js_ast::EIdentifier { ref: ref } }
    let mutable this = js_ast::Expr { loc: loc, data: js_ast::e_this_shared }
    if p.fn_only_data_visit.should_replace_this_with_class_name_ref {
        p.record_usage(ref)
        this.data = &js_ast::EIdentifier { ref: ref }
    }
    if not p.fn_only_data_visit.is_in_static_class_context {
        class.data = &js_ast::EDot { target: class, name_loc: loc, name: "prototype" }
    }
    return p.call_runtime(loc, "__superGet", ([js_ast::Expr]) { class, this, key })
}

function (p: &Parser).lower_super_property_set(loc: logger::Loc, key: js_ast::Expr, value: js_ast::Expr) -> js_ast::Expr {
    let ref = *p.fn_only_data_visit.class_name_ref
    p.record_usage(ref)
    let mutable class = js_ast::Expr { loc: loc, data: &js_ast::EIdentifier { ref: ref } }
    let mutable this = js_ast::Expr { loc: loc, data: js_ast::e_this_shared }
    if p.fn_only_data_visit.should_replace_this_with_class_name_ref {
        p.record_usage(ref)
        this.data = &js_ast::EIdentifier { ref: ref }
    }
    if not p.fn_only_data_visit.is_in_static_class_context {
        class.data = &js_ast::EDot { target: class, name_loc: loc, name: "prototype" }
    }
    return p.call_runtime(loc, "__superSet", ([js_ast::Expr]) { class, this, key, value })
}

function (p: &Parser).lower_super_property_set_bin_op(loc: logger::Loc, property: js_ast::Expr, op: js_ast::OpCode, value: js_ast::Expr) -> js_ast::Expr {
    let (target_func, target_wrap_func) = p.capture_value_with_possible_side_effects(property.loc, 2, property, VALUE_DEFINITELY_NOT_MUTATED)
    return target_wrap_func(p.lower_super_property_set(loc, target_func(), js_ast::Expr { loc: value.loc, data: &js_ast::EBinary { op: op, left: p.lower_super_property_get(loc, target_func()), right: value } }))
}

function (p: &Parser).maybe_lower_super_property_get_inside_call(mutable call: &js_ast::ECall) {
    let mutable key: js_ast::Expr = js_ast::Expr {}
    when call.target.data is {
        &js_ast::EDot as e => {
            if not p.should_lower_super_property_access(e.target) {
                return
            }
            key = js_ast::Expr { loc: e.name_loc, data: &js_ast::EString { value: helpers::string_to_utf16(e.name) } }
        }
        &js_ast::EIndex as e => {
            if not p.should_lower_super_property_access(e.target) {
                return
            }
            key = e.index
        }
        _ => {
            return
        }
    }
    call.target.data = &js_ast::EDot { target: p.lower_super_property_get(call.target.loc, key), name_loc: key.loc, name: "call" }
    let this_expr = js_ast::Expr { loc: call.target.loc, data: js_ast::e_this_shared }
    call.args = ([js_ast::Expr]) { this_expr }.extend(call.args)
}

function could_potentially_throw(data: js_ast::E) -> boolean {
    when data is {
        &js_ast::ENull | &js_ast::EUndefined | &js_ast::EBoolean | &js_ast::ENumber | &js_ast::EBigInt | &js_ast::EString | &js_ast::EFunction | &js_ast::EArrow => {
            return false
        }
    }
    return true
}

function (p: &Parser).maybe_lower_set_bin_op(left: js_ast::Expr, op: js_ast::OpCode, right: js_ast::Expr) -> js_ast::Expr {
    {
        let (target, loc, private_) = p.extract_private_index(left)
        if private_ != nil {
            return p.lower_private_set_bin_op(target, loc, private_, op, right)
        }
    }
    {
        let property = p.extract_super_property(left)
        if property.data != nil {
            return p.lower_super_property_set_bin_op(left.loc, property, op, right)
        }
    }
    return js_ast::Expr {}
}
