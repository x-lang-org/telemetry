module resolver

import fmt
import strings
import "github.com/evanw/esbuild/internal/cache"
import "github.com/evanw/esbuild/internal/compat"
import "github.com/evanw/esbuild/internal/config"
import "github.com/evanw/esbuild/internal/helpers"
import "github.com/evanw/esbuild/internal/js_ast"
import "github.com/evanw/esbuild/internal/js_lexer"
import "github.com/evanw/esbuild/internal/js_parser"
import "github.com/evanw/esbuild/internal/logger"

export struct TSConfigJSON {
    export abs_path: string `json:"AbsPath" xml:"AbsPath,xdefault"`,
    export base_url: &string `json:"BaseURL" xml:"BaseURL,xdefault"`,
    export base_url_for_paths: string `json:"BaseURLForPaths" xml:"BaseURLForPaths,xdefault"`,
    export paths: &TSConfigPaths `json:"Paths" xml:"Paths,xdefault"`,
    export ts_target: &config::TSTarget `json:"TSTarget" xml:"TSTarget,xdefault"`,
    export ts_strict: &config::TSAlwaysStrict `json:"TSStrict" xml:"TSStrict,xdefault"`,
    export ts_always_strict: &config::TSAlwaysStrict `json:"TSAlwaysStrict" xml:"TSAlwaysStrict,xdefault"`,
    export jsx: config::TSJSX `json:"JSX" xml:"JSX,xdefault"`,
    export jsx_factory: [string] `json:"JSXFactory" xml:"JSXFactory,xdefault"`,
    export jsx_fragment_factory: [string] `json:"JSXFragmentFactory" xml:"JSXFragmentFactory,xdefault"`,
    export jsx_import_source: string `json:"JSXImportSource" xml:"JSXImportSource,xdefault"`,
    export module_suffixes: [string] `json:"ModuleSuffixes" xml:"ModuleSuffixes,xdefault"`,
    export use_define_for_class_fields: config::MaybeBool `json:"UseDefineForClassFields" xml:"UseDefineForClassFields,xdefault"`,
    export preserve_imports_not_used_as_values: boolean `json:"PreserveImportsNotUsedAsValues" xml:"PreserveImportsNotUsedAsValues,xdefault"`,
    export preserve_value_imports: boolean `json:"PreserveValueImports" xml:"PreserveValueImports,xdefault"`,
}

export function (config_1: &TSConfigJSON).ts_always_strict_or_strict() -> &config::TSAlwaysStrict {
    if config_1.ts_always_strict != nil {
        return config_1.ts_always_strict
    }
    return config_1.ts_strict
}

export struct TSConfigPath {
    export text: string `json:"Text" xml:"Text,xdefault"`,
    export loc: logger::Loc `json:"Loc" xml:"Loc,xdefault"`,
}

export struct TSConfigPaths {
    export map: {string: [TSConfigPath]} `json:"Map" xml:"Map,xdefault"`,
    export source: logger::Source `json:"Source" xml:"Source,xdefault"`,
}

export function parse_ts_config_json(log: logger::Log, source: logger::Source, json_cache: &cache::JSONCache, extends_: (string, logger::Range) -> &TSConfigJSON) -> &TSConfigJSON {
    let (json, mutable ok) = json_cache.parse(log, source, js_parser::JSONOptions { flavor: js_lexer::TS_CONFIG_JSON })
    if not ok {
        return nil
    }
    let mutable result: TSConfigJSON = TSConfigJSON {}
    result.abs_path = source.key_path.text
    let tracker = logger::make_line_column_tracker(&source)
    if extends_ != nil {
        {
            let (value_json, _, mutable ok_1) = get_property(json, "extends")
            if ok_1 {
                {
                    let (value, mutable ok_2) = get_string(value_json)
                    if ok_2 {
                        {
                            let base = extends_(value, source.range_of_string(value_json.loc))
                            if base != nil {
                                result = *base
                            }
                        }
                    }
                }
            }
        }
    }
    {
        let (compiler_options_json, _, mutable ok_3) = get_property(json, "compilerOptions")
        if ok_3 {
            {
                let (value_json_1, _, mutable ok_4) = get_property(compiler_options_json, "baseUrl")
                if ok_4 {
                    {
                        let (value_1, mutable ok_5) = get_string(value_json_1)
                        if ok_5 {
                            result.base_url = &value_1
                        }
                    }
                }
            }
            {
                let (value_json_2, _, mutable ok_6) = get_property(compiler_options_json, "jsx")
                if ok_6 {
                    {
                        let (value_2, mutable ok_7) = get_string(value_json_2)
                        if ok_7 {
                            when strings::to_lower(value_2) is {
                                "none" => {
                                    result.jsx = config::TSJSX_NONE
                                }
                                "preserve" | "react-native" => {
                                    result.jsx = config::TSJSX_PRESERVE
                                }
                                "react" => {
                                    result.jsx = config::TSJSX_REACT
                                }
                                "react-jsx" => {
                                    result.jsx = config::TSJSX_REACT_JSX
                                }
                                "react-jsxdev" => {
                                    result.jsx = config::TSJSX_REACT_JSX_DEV
                                }
                            }
                        }
                    }
                }
            }
            {
                let (value_json_3, _, mutable ok_8) = get_property(compiler_options_json, "jsxFactory")
                if ok_8 {
                    {
                        let (value_3, mutable ok_9) = get_string(value_json_3)
                        if ok_9 {
                            result.jsx_factory = parse_member_expression_for_jsx(log, &source, &tracker, value_json_3.loc, value_3)
                        }
                    }
                }
            }
            {
                let (value_json_4, _, mutable ok_10) = get_property(compiler_options_json, "jsxFragmentFactory")
                if ok_10 {
                    {
                        let (value_4, mutable ok_11) = get_string(value_json_4)
                        if ok_11 {
                            result.jsx_fragment_factory = parse_member_expression_for_jsx(log, &source, &tracker, value_json_4.loc, value_4)
                        }
                    }
                }
            }
            {
                let (value_json_5, _, mutable ok_12) = get_property(compiler_options_json, "jsxImportSource")
                if ok_12 {
                    {
                        let (value_5, mutable ok_13) = get_string(value_json_5)
                        if ok_13 {
                            result.jsx_import_source = value_5
                        }
                    }
                }
            }
            {
                let (value_json_6, _, mutable ok_14) = get_property(compiler_options_json, "moduleSuffixes")
                if ok_14 {
                    {
                        let (value_6, mutable ok_15) = try_as<&js_ast::EArray>(value_json_6.data)
                        if ok_15 {
                            result.module_suffixes = ([string])::with_capacity(value_6.items.length())
                            for item in value_6.items {
                                {
                                    let (str, mutable ok_16) = try_as<&js_ast::EString>(item.data)
                                    if ok_16 {
                                        result.module_suffixes = result.module_suffixes.appending(helpers::utf16_to_string(str.value))
                                    } else {
                                        log.add_id(logger::MSG_ID_TSCONFIG_JSON_INVALID_MODULE_SUFFIXES, logger::WARNING, &tracker, logger::Range { loc: item.loc }, "Expected module suffix to be a string")
                                        result.module_suffixes = nil
                                        break
                                    }
                                }
                            }
                        }
                    }
                }
            }
            {
                let (value_json_7, _, mutable ok_17) = get_property(compiler_options_json, "useDefineForClassFields")
                if ok_17 {
                    {
                        let (value_7, mutable ok_18) = get_bool(value_json_7)
                        if ok_18 {
                            if value_7 {
                                result.use_define_for_class_fields = config::TRUE
                            } else {
                                result.use_define_for_class_fields = config::FALSE
                            }
                        }
                    }
                }
            }
            {
                let (value_json_8, _, mutable ok_19) = get_property(compiler_options_json, "target")
                if ok_19 {
                    {
                        let (value_8, mutable ok_20) = get_string(value_json_8)
                        if ok_20 {
                            let mutable constraints = ({compat::Engine: [integer]})::new()
                            let r = source.range_of_string(value_json_8.loc)
                            let mutable ok_21 = true
                            let mutable target_is_at_least_es2022 = false
                            when strings::to_lower(value_8) is {
                                "es5" => {
                                    constraints[compat::ES] = ([integer]) { 5 }
                                }
                                "es6" | "es2015" => {
                                    constraints[compat::ES] = ([integer]) { 2015 }
                                }
                                "es2016" => {
                                    constraints[compat::ES] = ([integer]) { 2016 }
                                }
                                "es2017" => {
                                    constraints[compat::ES] = ([integer]) { 2017 }
                                }
                                "es2018" => {
                                    constraints[compat::ES] = ([integer]) { 2018 }
                                }
                                "es2019" => {
                                    constraints[compat::ES] = ([integer]) { 2019 }
                                }
                                "es2020" => {
                                    constraints[compat::ES] = ([integer]) { 2020 }
                                }
                                "es2021" => {
                                    constraints[compat::ES] = ([integer]) { 2021 }
                                }
                                "es2022" => {
                                    constraints[compat::ES] = ([integer]) { 2022 }
                                    target_is_at_least_es2022 = true
                                }
                                "esnext" => {
                                    target_is_at_least_es2022 = true
                                }
                                _ => {
                                    ok_21 = false
                                    if not helpers::is_inside_node_modules(source.key_path.text) {
                                        log.add_id(logger::MSG_ID_TSCONFIG_JSON_INVALID_TARGET, logger::WARNING, &tracker, r, fmt::sprintf("Unrecognized target environment %q", value_8))
                                    }
                                }
                            }
                            if ok_21 {
                                result.ts_target = &config::TSTarget { source: source, range: r, target: value_8, unsupported_js_features: compat::unsupported_js_features(constraints), target_is_at_least_es2022: target_is_at_least_es2022 }
                            }
                        }
                    }
                }
            }
            {
                let (value_json_9, key_loc, mutable ok_22) = get_property(compiler_options_json, "strict")
                if ok_22 {
                    {
                        let (value_9, mutable ok_23) = get_bool(value_json_9)
                        if ok_23 {
                            let value_range = js_lexer::range_of_identifier(source, value_json_9.loc)
                            result.ts_strict = &config::TSAlwaysStrict { name: "strict", value: value_9, source: source, range: logger::Range { loc: key_loc, len: value_range.end() - key_loc.start } }
                        }
                    }
                }
            }
            {
                let (value_json_10, key_loc_1, mutable ok_24) = get_property(compiler_options_json, "alwaysStrict")
                if ok_24 {
                    {
                        let (value_10, mutable ok_25) = get_bool(value_json_10)
                        if ok_25 {
                            let value_range_1 = js_lexer::range_of_identifier(source, value_json_10.loc)
                            result.ts_always_strict = &config::TSAlwaysStrict { name: "alwaysStrict", value: value_10, source: source, range: logger::Range { loc: key_loc_1, len: value_range_1.end() - key_loc_1.start } }
                        }
                    }
                }
            }
            {
                let (value_json_11, _, mutable ok_26) = get_property(compiler_options_json, "importsNotUsedAsValues")
                if ok_26 {
                    {
                        let (value_11, mutable ok_27) = get_string(value_json_11)
                        if ok_27 {
                            when value_11 is {
                                "preserve" | "error" => {
                                    result.preserve_imports_not_used_as_values = true
                                }
                                "remove" => {
                                    result.preserve_imports_not_used_as_values = false
                                }
                                _ => {
                                    log.add_id(logger::MSG_ID_TSCONFIG_JSON_INVALID_IMPORTS_NOT_USED_AS_VALUES, logger::WARNING, &tracker, source.range_of_string(value_json_11.loc), fmt::sprintf("Invalid value %q for \"importsNotUsedAsValues\"", value_11))
                                }
                            }
                        }
                    }
                }
            }
            {
                let (value_json_12, _, mutable ok_28) = get_property(compiler_options_json, "preserveValueImports")
                if ok_28 {
                    {
                        let (value_12, mutable ok_29) = get_bool(value_json_12)
                        if ok_29 {
                            result.preserve_value_imports = value_12
                        }
                    }
                }
            }
            {
                let (value_json_13, _, mutable ok_30) = get_property(compiler_options_json, "paths")
                if ok_30 {
                    {
                        let (paths, mutable ok_31) = try_as<&js_ast::EObject>(value_json_13.data)
                        if ok_31 {
                            let has_base_url = result.base_url != nil
                            if has_base_url {
                                result.base_url_for_paths = *result.base_url
                            } else {
                                result.base_url_for_paths = "."
                            }
                            result.paths = &TSConfigPaths { source: source, map: ({string: [TSConfigPath]})::new() }
                            for prop in paths.properties {
                                {
                                    let (key, mutable ok_32) = get_string(prop.key)
                                    if ok_32 {
                                        if not is_valid_ts_config_path_pattern(key, log, &source, &tracker, prop.key.loc) {
                                            continue
                                        }
                                        {
                                            let (array, mutable ok_33) = try_as<&js_ast::EArray>(prop.value_or_nil.data)
                                            if ok_33 {
                                                for item_1 in array.items {
                                                    {
                                                        let (str_1, mutable ok_34) = get_string(item_1)
                                                        if ok_34 {
                                                            if is_valid_ts_config_path_pattern(str_1, log, &source, &tracker, item_1.loc) {
                                                                result.paths.map[key] = result.paths.map[key].appending(TSConfigPath { text: str_1, loc: item_1.loc })
                                                            }
                                                        }
                                                    }
                                                }
                                            } else {
                                                log.add_id(logger::MSG_ID_TSCONFIG_JSON_INVALID_PATHS, logger::WARNING, &tracker, source.range_of_string(prop.value_or_nil.loc), fmt::sprintf("Substitutions for pattern %q should be an array", key))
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
    return &result
}

function parse_member_expression_for_jsx(log: logger::Log, source: &logger::Source, tracker: &logger::LineColumnTracker, loc: logger::Loc, text: string) -> [string] {
    if text == "" {
        return nil
    }
    let parts = strings::split(text, ".")
    for part in parts {
        if not js_ast::is_identifier(part) {
            let warn_range = source.range_of_string(loc)
            log.add_id(logger::MSG_ID_TSCONFIG_JSON_INVALID_JSX, logger::WARNING, tracker, warn_range, fmt::sprintf("Invalid JSX member expression: %q", text))
            return nil
        }
    }
    return parts
}

function is_valid_ts_config_path_pattern(text: string, log: logger::Log, source: &logger::Source, tracker: &logger::LineColumnTracker, loc: logger::Loc) -> boolean {
    let mutable found_asterisk = false
    {
        let mutable i = 0
        while i < text.length() {
            if text[i] == '*' {
                if found_asterisk {
                    let r = source.range_of_string(loc)
                    log.add_id(logger::MSG_ID_TSCONFIG_JSON_INVALID_PATHS, logger::WARNING, tracker, r, fmt::sprintf("Invalid pattern %q, must have at most one \"*\" character", text))
                    return false
                }
                found_asterisk = true
            }
            i += 1
        }
    }
    return true
}

function is_slash(c: byte) -> boolean {
    return (c == '/') or (c == '\\')
}

function is_valid_ts_config_path_no_base_url_pattern(text: string, log: logger::Log, source: &logger::Source, tracker: &&logger::LineColumnTracker, loc: logger::Loc) -> boolean {
    let mutable c0: byte = 0
    let mutable c1: byte = 0
    let mutable c2: byte = 0
    let n = text.length()
    if n > 0 {
        c0 = text[0]
        if n > 1 {
            c1 = text[1]
            if n > 2 {
                c2 = text[2]
            }
        }
    }
    if (c0 == '.') and ((n == 1) or ((n == 2) and (c1 == '.'))) {
        return true
    }
    if (c0 == '.') and (is_slash(c1) or ((c1 == '.') and is_slash(c2))) {
        return true
    }
    if is_slash(c0) {
        return true
    }
    if (((c0 >= 'a') and (c0 <= 'z')) or ((c0 >= 'A') and (c0 <= 'Z'))) and (c1 == ':') and is_slash(c2) {
        return true
    }
    let r = source.range_of_string(loc)
    if *tracker == nil {
        let t = logger::make_line_column_tracker(source)
        *tracker = &t
    }
    log.add_id(logger::MSG_ID_TSCONFIG_JSON_INVALID_PATHS, logger::WARNING, *tracker, r, fmt::sprintf("Non-relative path %q is not allowed when \"baseUrl\" is not set (did you forget a leading \"./\"?)", text))
    return false
}
