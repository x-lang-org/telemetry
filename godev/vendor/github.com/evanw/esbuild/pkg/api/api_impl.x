module api

import bytes
import errors
import fmt
import io.ioutil
import math
import os
import path
import regexp
import sort
import strconv
import strings
import sync
import time
import unicode.utf8
import "github.com/evanw/esbuild/internal/api_helpers"
import "github.com/evanw/esbuild/internal/ast"
import "github.com/evanw/esbuild/internal/bundler"
import "github.com/evanw/esbuild/internal/cache"
import "github.com/evanw/esbuild/internal/compat"
import "github.com/evanw/esbuild/internal/config"
import "github.com/evanw/esbuild/internal/fs"
import "github.com/evanw/esbuild/internal/graph"
import "github.com/evanw/esbuild/internal/helpers"
import "github.com/evanw/esbuild/internal/js_ast"
import "github.com/evanw/esbuild/internal/js_parser"
import "github.com/evanw/esbuild/internal/linker"
import "github.com/evanw/esbuild/internal/logger"
import "github.com/evanw/esbuild/internal/resolver"
import "github.com/evanw/esbuild/internal/xxhash"

function validate_path_template(mutable template: string) -> [config::PathTemplate] {
    if template == "" {
        return nil
    }
    template = "./" + strings::replace_all(template, "\\", "/")
    let mutable parts = ([config::PathTemplate])::with_capacity(4)
    let mutable search = 0
    while search < template.length() {
        {
            let found = strings::index_byte(template[search..], '[')
            if found == -1 {
                break
            } else {
                search += found
            }
        }
        let (head, tail) = (template[..<search], template[search..])
        let mutable placeholder = config::NO_PLACEHOLDER
        when {
            strings::has_prefix(tail, "[dir]") => {
                placeholder = config::DIR_PLACEHOLDER
                search += "[dir]".length()
            }
            strings::has_prefix(tail, "[name]") => {
                placeholder = config::NAME_PLACEHOLDER
                search += "[name]".length()
            }
            strings::has_prefix(tail, "[hash]") => {
                placeholder = config::HASH_PLACEHOLDER
                search += "[hash]".length()
            }
            strings::has_prefix(tail, "[ext]") => {
                placeholder = config::EXT_PLACEHOLDER
                search += "[ext]".length()
            }
            _ => {
                search += 1
                continue
            }
        }
        parts = parts.appending(config::PathTemplate { data: head, placeholder: placeholder })
        template = template[search..]
        search = 0
    }
    if search < template.length() {
        parts = parts.appending(config::PathTemplate { data: template, placeholder: config::NO_PLACEHOLDER })
    }
    return parts
}

function validate_platform(value: Platform) -> config::Platform {
    when value is {
        PLATFORM_DEFAULT | PLATFORM_BROWSER => {
            return config::PLATFORM_BROWSER
        }
        PLATFORM_NODE => {
            return config::PLATFORM_NODE
        }
        PLATFORM_NEUTRAL => {
            return config::PLATFORM_NEUTRAL
        }
        _ => {
            panic("Invalid platform")
        }
    }
}

function validate_format(value: Format) -> config::Format {
    when value is {
        FORMAT_DEFAULT => {
            return config::FORMAT_PRESERVE
        }
        FORMAT_IIFE => {
            return config::FORMAT_IIFE
        }
        FORMAT_COMMON_JS => {
            return config::FORMAT_COMMON_JS
        }
        FORMAT_ES_MODULE => {
            return config::FORMAT_ES_MODULE
        }
        _ => {
            panic("Invalid format")
        }
    }
}

function validate_source_map(value: SourceMap) -> config::SourceMap {
    when value is {
        SOURCE_MAP_NONE => {
            return config::SOURCE_MAP_NONE
        }
        SOURCE_MAP_LINKED => {
            return config::SOURCE_MAP_LINKED_WITH_COMMENT
        }
        SOURCE_MAP_INLINE => {
            return config::SOURCE_MAP_INLINE
        }
        SOURCE_MAP_EXTERNAL => {
            return config::SOURCE_MAP_EXTERNAL_WITHOUT_COMMENT
        }
        SOURCE_MAP_INLINE_AND_EXTERNAL => {
            return config::SOURCE_MAP_INLINE_AND_EXTERNAL
        }
        _ => {
            panic("Invalid source map")
        }
    }
}

function validate_legal_comments(value: LegalComments, bundle: boolean) -> config::LegalComments {
    when value is {
        LEGAL_COMMENTS_DEFAULT => {
            if bundle {
                return config::LEGAL_COMMENTS_END_OF_FILE
            } else {
                return config::LEGAL_COMMENTS_INLINE
            }
        }
        LEGAL_COMMENTS_NONE => {
            return config::LEGAL_COMMENTS_NONE
        }
        LEGAL_COMMENTS_INLINE => {
            return config::LEGAL_COMMENTS_INLINE
        }
        LEGAL_COMMENTS_END_OF_FILE => {
            return config::LEGAL_COMMENTS_END_OF_FILE
        }
        LEGAL_COMMENTS_LINKED => {
            return config::LEGAL_COMMENTS_LINKED_WITH_COMMENT
        }
        LEGAL_COMMENTS_EXTERNAL => {
            return config::LEGAL_COMMENTS_EXTERNAL_WITHOUT_COMMENT
        }
        _ => {
            panic("Invalid source map")
        }
    }
}

function validate_color(value: StderrColor) -> logger::UseColor {
    when value is {
        COLOR_IF_TERMINAL => {
            return logger::COLOR_IF_TERMINAL
        }
        COLOR_NEVER => {
            return logger::COLOR_NEVER
        }
        COLOR_ALWAYS => {
            return logger::COLOR_ALWAYS
        }
        _ => {
            panic("Invalid color")
        }
    }
}

function validate_log_level(value: LogLevel) -> logger::LogLevel {
    when value is {
        LOG_LEVEL_VERBOSE => {
            return logger::LEVEL_VERBOSE
        }
        LOG_LEVEL_DEBUG => {
            return logger::LEVEL_DEBUG
        }
        LOG_LEVEL_INFO => {
            return logger::LEVEL_INFO
        }
        LOG_LEVEL_WARNING => {
            return logger::LEVEL_WARNING
        }
        LOG_LEVEL_ERROR => {
            return logger::LEVEL_ERROR
        }
        LOG_LEVEL_SILENT => {
            return logger::LEVEL_SILENT
        }
        _ => {
            panic("Invalid log level")
        }
    }
}

function validate_ascii_only(value: Charset) -> boolean {
    when value is {
        CHARSET_DEFAULT | CHARSET_ASCII => {
            return true
        }
        CHARSET_UTF8 => {
            return false
        }
        _ => {
            panic("Invalid charset")
        }
    }
}

function validate_tree_shaking(value: TreeShaking, bundle: boolean, format: Format) -> boolean {
    when value is {
        TREE_SHAKING_DEFAULT => {
            return bundle or (format == FORMAT_IIFE)
        }
        TREE_SHAKING_FALSE => {
            return false
        }
        TREE_SHAKING_TRUE => {
            return true
        }
        _ => {
            panic("Invalid tree shaking")
        }
    }
}

function validate_loader(value: Loader) -> config::Loader {
    when value is {
        LOADER_BASE64 => {
            return config::LOADER_BASE64
        }
        LOADER_BINARY => {
            return config::LOADER_BINARY
        }
        LOADER_COPY => {
            return config::LOADER_COPY
        }
        LOADER_CSS => {
            return config::LOADER_CSS
        }
        LOADER_DATA_URL => {
            return config::LOADER_DATA_URL
        }
        LOADER_DEFAULT => {
            return config::LOADER_DEFAULT
        }
        LOADER_EMPTY => {
            return config::LOADER_EMPTY
        }
        LOADER_FILE => {
            return config::LOADER_FILE
        }
        LOADER_JS => {
            return config::LOADER_JS
        }
        LOADER_JSON => {
            return config::LOADER_JSON
        }
        LOADER_JSX => {
            return config::LOADER_JSX
        }
        LOADER_NONE => {
            return config::LOADER_NONE
        }
        LOADER_TEXT => {
            return config::LOADER_TEXT
        }
        LOADER_TS => {
            return config::LOADER_TS
        }
        LOADER_TSX => {
            return config::LOADER_TSX
        }
        _ => {
            panic("Invalid loader")
        }
    }
}

function validate_engine(value: EngineName) -> compat::Engine {
    when value is {
        ENGINE_CHROME => {
            return compat::CHROME
        }
        ENGINE_EDGE => {
            return compat::EDGE
        }
        ENGINE_FIREFOX => {
            return compat::FIREFOX
        }
        ENGINE_IOS => {
            return compat::IOS
        }
        ENGINE_NODE => {
            return compat::NODE
        }
        ENGINE_SAFARI => {
            return compat::SAFARI
        }
        _ => {
            panic("Invalid loader")
        }
    }
}

let version_regex = regexp::must_compile("^([0-9]+)(?:\\.([0-9]+))?(?:\\.([0-9]+))?$")

let pre_release_version_regex = regexp::must_compile("^([0-9]+)(?:\\.([0-9]+))?(?:\\.([0-9]+))?-")

function validate_features(log: logger::Log, target: Target, engines: [Engine]) -> (config::TargetFromAPI, compat::JSFeature, compat::CSSFeature, string) {
    if (target == DEFAULT_TARGET) and (engines.length() == 0) {
        return (config::TARGET_WAS_UNCONFIGURED, 0, 0, "")
    }
    let mutable constraints = ({compat::Engine: [integer]})::new()
    let mutable targets = ([string])::with_capacity(1 + engines.length())
    let mutable target_from_api = config::TARGET_WAS_CONFIGURED
    when target is {
        ES5 => {
            constraints[compat::ES] = ([integer]) { 5 }
        }
        ES2015 => {
            constraints[compat::ES] = ([integer]) { 2015 }
        }
        ES2016 => {
            constraints[compat::ES] = ([integer]) { 2016 }
        }
        ES2017 => {
            constraints[compat::ES] = ([integer]) { 2017 }
        }
        ES2018 => {
            constraints[compat::ES] = ([integer]) { 2018 }
        }
        ES2019 => {
            constraints[compat::ES] = ([integer]) { 2019 }
        }
        ES2020 => {
            constraints[compat::ES] = ([integer]) { 2020 }
        }
        ES2021 => {
            constraints[compat::ES] = ([integer]) { 2021 }
        }
        ES2022 => {
            constraints[compat::ES] = ([integer]) { 2022 }
            target_from_api = config::TARGET_WAS_CONFIGURED_AND_AT_LEAST_ES2022
        }
        ES_NEXT => {
            target_from_api = config::TARGET_WAS_CONFIGURED_AND_AT_LEAST_ES2022
        }
        DEFAULT_TARGET => {
        }
        _ => {
            panic("Invalid target")
        }
    }
    for engine in engines {
        {
            let match = version_regex.find_string_submatch(engine.version)
            if match != nil {
                {
                    let (major, err) = strconv::atoi(match[1])
                    if err == nil {
                        let mutable version = ([integer]) { major }
                        {
                            let (minor, err_1) = strconv::atoi(match[2])
                            if err_1 == nil {
                                version = version.appending(minor)
                            }
                        }
                        {
                            let (patch, err_2) = strconv::atoi(match[3])
                            if err_2 == nil {
                                version = version.appending(patch)
                            }
                        }
                        constraints[convert_engine_name(engine.name)] = version
                        continue
                    }
                }
            }
        }
        let mutable text = "All version numbers passed to esbuild must be in the format \"X\", \"X.Y\", or \"X.Y.Z\" where X, Y, and Z are non-negative integers."
        if pre_release_version_regex.match_string(engine.version) {
            text += " Pre-release versions are not supported and cannot be used."
        }
        log.add_error_with_notes(nil, logger::Range {}, fmt::sprintf("Invalid version: %q", engine.version), ([logger::MsgData]) { logger::MsgData { text: text } })
    }
    for (engine_1, version_1) in constraints {
        let mutable text_1: string = ""
        when version_1.length() is {
            1 => {
                text_1 = fmt::sprintf("%s%d", engine_1.string(), version_1[0])
            }
            2 => {
                text_1 = fmt::sprintf("%s%d.%d", engine_1.string(), version_1[0], version_1[1])
            }
            3 => {
                text_1 = fmt::sprintf("%s%d.%d.%d", engine_1.string(), version_1[0], version_1[1], version_1[2])
            }
        }
        targets = targets.appending(text_1)
    }
    sort::strings(targets)
    let target_env = helpers::string_array_to_quoted_comma_separated_string(targets)
    return (target_from_api, compat::unsupported_js_features(constraints), compat::unsupported_css_features(constraints), target_env)
}

function validate_supported(log: logger::Log, supported: {string: boolean}) -> (compat::JSFeature, compat::JSFeature, compat::CSSFeature, compat::CSSFeature) {
    let mutable js_feature: compat::JSFeature = 0
    _ = js_feature
    let mutable js_mask: compat::JSFeature = 0
    _ = js_mask
    let mutable css_feature: compat::CSSFeature = 0
    _ = css_feature
    let mutable css_mask: compat::CSSFeature = 0
    _ = css_mask
    for (k, v) in supported {
        {
            let (js, ok) = compat::string_to_js_feature[k]
            if ok {
                js_mask |= js
                if not v {
                    js_feature |= js
                }
            } else {
                {
                    let (css, ok_1) = compat::string_to_css_feature[k]
                    if ok_1 {
                        css_mask |= css
                        if not v {
                            css_feature |= css
                        }
                    } else {
                        log.add_error(nil, logger::Range {}, fmt::sprintf("%q is not a valid feature name for the \"supported\" setting", k))
                    }
                }
            }
        }
    }
    return (js_feature, js_mask, css_feature, css_mask)
}

function validate_global_name(log: logger::Log, text: string) -> [string] {
    if text != "" {
        let source = logger::Source { key_path: logger::Path { text: "(global path)" }, pretty_path: "(global name)", contents: text }
        {
            let (result, ok) = js_parser::parse_global_name(log, source)
            if ok {
                return result
            }
        }
    }
    return nil
}

function validate_regex(log: logger::Log, what: string, value: string) -> &regexp::Regexp {
    if value == "" {
        return nil
    }
    let (regex, err) = regexp::compile(value)
    if err != nil {
        log.add_error(nil, logger::Range {}, fmt::sprintf("The %q setting is not a valid Go regular expression: %s", what, value))
        return nil
    }
    return regex
}

function validate_externals(log: logger::Log, fs_1: fs::FS, paths: [string]) -> config::ExternalSettings {
    let mutable result = config::ExternalSettings { pre_resolve: config::ExternalMatchers { exact: ({string: boolean})::new() }, post_resolve: config::ExternalMatchers { exact: ({string: boolean})::new() } }
    for path_1 in paths {
        {
            let index = strings::index_byte(path_1, '*')
            if index != -1 {
                if strings::contains_rune(path_1[index + 1..], '*') {
                    log.add_error(nil, logger::Range {}, fmt::sprintf("External path %q cannot have more than one \"*\" wildcard", path_1))
                } else {
                    result.pre_resolve.patterns = result.pre_resolve.patterns.appending(config::WildcardPattern { prefix: path_1[..<index], suffix: path_1[index + 1..] })
                    if not resolver::is_package_path(path_1) {
                        {
                            let abs_path = validate_path(log, fs_1, path_1, "external path")
                            if abs_path != "" {
                                {
                                    let abs_index = strings::index_byte(abs_path, '*')
                                    if (abs_index != -1) and not strings::contains_rune(abs_path[abs_index + 1..], '*') {
                                        result.post_resolve.patterns = result.post_resolve.patterns.appending(config::WildcardPattern { prefix: abs_path[..<abs_index], suffix: abs_path[abs_index + 1..] })
                                    }
                                }
                            }
                        }
                    }
                }
            } else {
                result.pre_resolve.exact[path_1] = true
                if resolver::is_package_path(path_1) {
                    result.pre_resolve.patterns = result.pre_resolve.patterns.appending(config::WildcardPattern { prefix: path_1 + "/" })
                } else {
                    {
                        let abs_path_1 = validate_path(log, fs_1, path_1, "external path")
                        if abs_path_1 != "" {
                            result.post_resolve.exact[abs_path_1] = true
                        }
                    }
                }
            }
        }
    }
    return result
}

function esm_parse_package_name(package_specifier: string) -> (string, string, boolean) {
    let mutable package_name: string = ""
    _ = package_name
    let mutable package_subpath: string = ""
    _ = package_subpath
    let mutable ok: boolean = false
    _ = ok
    if package_specifier == "" {
        return (package_name, package_subpath, ok)
    }
    let mutable slash = strings::index_byte(package_specifier, '/')
    if not strings::has_prefix(package_specifier, "@") {
        if slash == -1 {
            slash = package_specifier.length()
        }
        package_name = package_specifier[..<slash]
    } else {
        if slash == -1 {
            return (package_name, package_subpath, ok)
        }
        let mutable slash2 = strings::index_byte(package_specifier[slash + 1..], '/')
        if slash2 == -1 {
            slash2 = package_specifier[slash + 1..].length()
        }
        package_name = package_specifier[..<slash + 1 + slash2]
    }
    if strings::has_prefix(package_name, ".") or strings::contains_any(package_name, "\\%") {
        return (package_name, package_subpath, ok)
    }
    package_subpath = "." + package_specifier[package_name.length()..]
    ok = true
    return (package_name, package_subpath, ok)
}

function validate_alias(log: logger::Log, fs_1: fs::FS, alias_: {string: string}) -> {string: string} {
    let mutable valid = ({string: string})::with_capacity(alias_.length())
    for (old, new_1) in alias_ {
        if new_1 == "" {
            log.add_error(nil, logger::Range {}, fmt::sprintf("Invalid alias substitution: %q", new_1))
            continue
        }
        if not strings::has_prefix(old, ".") and not strings::has_prefix(old, "/") and not fs_1.is_abs(old) and (path::clean(strings::replace_all(old, "\\", "/")) == old) {
            valid[old] = new_1
            continue
        }
        log.add_error(nil, logger::Range {}, fmt::sprintf("Invalid alias name: %q", old))
    }
    return valid
}

function is_valid_extension(ext: string) -> boolean {
    return (ext.length() >= 2) and (ext[0] == '.') and (ext[ext.length() - 1] != '.')
}

function validate_resolve_extensions(log: logger::Log, order: [string]) -> [string] {
    if order == nil {
        return ([string]) { ".tsx", ".ts", ".jsx", ".js", ".css", ".json" }
    }
    for ext in order {
        if not is_valid_extension(ext) {
            log.add_error(nil, logger::Range {}, fmt::sprintf("Invalid file extension: %q", ext))
        }
    }
    return order
}

function validate_loaders(log: logger::Log, loaders: {string: Loader}) -> {string: config::Loader} {
    let mutable result = bundler::default_extension_to_loader_map()
    if loaders != nil {
        for (ext, loader) in loaders {
            if (ext != "") and not is_valid_extension(ext) {
                log.add_error(nil, logger::Range {}, fmt::sprintf("Invalid file extension: %q", ext))
            }
            result[ext] = validate_loader(loader)
        }
    }
    return result
}

function validate_jsx_expr(log: logger::Log, text: string, name: string) -> config::DefineExpr {
    if text != "" {
        {
            let (expr, _) = js_parser::parse_define_expr_or_json(text)
            if (expr.parts.length() > 0) or ((name == "fragment") and (expr.constant != nil)) {
                return expr
            }
        }
        log.add_error(nil, logger::Range {}, fmt::sprintf("Invalid JSX %s: %q", name, text))
    }
    return config::DefineExpr {}
}

function validate_defines(log: logger::Log, defines: {string: string}, pure_fns: [string], platform: config::Platform, is_build_api: boolean, minify: boolean, drop: Drop) -> (&config::ProcessedDefines, [config::InjectedDefine]) {
    let mutable raw_defines = ({string: config::DefineData})::new()
    let mutable value_to_inject: {string: config::InjectedDefine} = nil
    let mutable defines_to_inject: [string] = nil
    for (key, value) in defines {
        for part in strings::split(key, ".") {
            if not js_ast::is_identifier(part) {
                if part == key {
                    log.add_error(nil, logger::Range {}, fmt::sprintf("The define key %q must be a valid identifier", key))
                } else {
                    log.add_error(nil, logger::Range {}, fmt::sprintf("The define key %q contains invalid identifier %q", key, part))
                }
                continue
            }
        }
        let (define_expr, inject_expr) = js_parser::parse_define_expr_or_json(value)
        if (define_expr.constant != nil) or (define_expr.parts.length() > 0) {
            raw_defines[key] = config::DefineData { define_expr: &define_expr }
            if (define_expr.parts.length() == 1) and (key == "process.env.NODE_ENV") {
                let mutable data = logger::MsgData { text: fmt::sprintf("%q is defined as an identifier instead of a string (surround %q with quotes to get a string)", key, value) }
                let part_1 = define_expr.parts[0]
                when logger::api is {
                    logger::CLIAPI => {
                        data.location = &logger::MsgLocation { file: "<cli>", line: 1, column: 30, length: part_1.length(), line_text: fmt::sprintf("--define:process.env.NODE_ENV=%s", part_1), suggestion: fmt::sprintf("\\\"%s\\\"", part_1) }
                    }
                    logger::JSAPI => {
                        data.location = &logger::MsgLocation { file: "<js>", line: 1, column: 34, length: part_1.length() + 2, line_text: fmt::sprintf("define: { 'process.env.NODE_ENV': '%s' }", part_1), suggestion: fmt::sprintf("'\"%s\"'", part_1) }
                    }
                    logger::GO_API => {
                        data.location = &logger::MsgLocation { file: "<go>", line: 1, column: 50, length: part_1.length() + 2, line_text: fmt::sprintf("Define: map[string]string{\"process.env.NODE_ENV\": \"%s\"}", part_1), suggestion: fmt::sprintf("\"\\\"%s\\\"\"", part_1) }
                    }
                }
                log.add_msg_id(logger::MSG_ID_JS_SUSPICIOUS_DEFINE, logger::Msg { kind: logger::WARNING, data: data })
            }
            continue
        }
        if inject_expr != nil {
            defines_to_inject = defines_to_inject.appending(key)
            if value_to_inject == nil {
                value_to_inject = ({string: config::InjectedDefine})::new()
            }
            value_to_inject[key] = config::InjectedDefine { source: logger::Source { contents: value }, data: inject_expr, name: key }
            continue
        }
        log.add_error(nil, logger::Range {}, fmt::sprintf("Invalid define value (must be an entity name or valid JSON syntax): %s", value))
    }
    let mutable injected_defines: [config::InjectedDefine] = nil
    if defines_to_inject.length() > 0 {
        injected_defines = ([config::InjectedDefine])::with_length(defines_to_inject.length())
        sort::strings(defines_to_inject)
        for (i, key_1) in defines_to_inject {
            injected_defines[i] = value_to_inject[key_1]
            raw_defines[key_1] = config::DefineData { define_expr: &config::DefineExpr { injected_define_index: ast::make_index32((i as uint32)) } }
        }
    }
    if is_build_api and (platform == config::PLATFORM_BROWSER) {
        {
            let (_, process) = raw_defines["process"]
            if not process {
                {
                    let (_, process_env) = raw_defines["process.env"]
                    if not process_env {
                        {
                            let (_, process_env_node_env) = raw_defines["process.env.NODE_ENV"]
                            if not process_env_node_env {
                                let mutable value_1: [uint16] = nil
                                if minify {
                                    value_1 = helpers::string_to_utf16("production")
                                } else {
                                    value_1 = helpers::string_to_utf16("development")
                                }
                                raw_defines["process.env.NODE_ENV"] = config::DefineData { define_expr: &config::DefineExpr { constant: &js_ast::EString { value: value_1 } } }
                            }
                        }
                    }
                }
            }
        }
    }
    if (drop & DROP_CONSOLE) != 0 {
        let mutable define = raw_defines["console"]
        define.method_calls_must_be_replaced_with_undefined = true
        raw_defines["console"] = define
    }
    for key_2 in pure_fns {
        for part_2 in strings::split(key_2, ".") {
            if not js_ast::is_identifier(part_2) {
                log.add_error(nil, logger::Range {}, fmt::sprintf("Invalid pure function: %q", key_2))
                continue
            }
        }
        let mutable define_1 = raw_defines[key_2]
        define_1.call_can_be_unwrapped_if_unused = true
        raw_defines[key_2] = define_1
    }
    let processed = config::process_defines(raw_defines)
    return (&processed, injected_defines)
}

function validate_log_overrides(input: {string: LogLevel}) -> {logger::MsgID: logger::LogLevel} {
    let mutable output: {logger::MsgID: logger::LogLevel} = nil
    _ = output
    output = ({uint8: logger::LogLevel})::new()
    for (k, v) in input {
        logger::string_to_msg_i_ds(k, validate_log_level(v), output)
    }
    return output
}

function validate_path(log: logger::Log, fs_1: fs::FS, rel_path: string, path_kind: string) -> string {
    if rel_path == "" {
        return ""
    }
    let (abs_path, ok) = fs_1.abs(rel_path)
    if not ok {
        log.add_error(nil, logger::Range {}, fmt::sprintf("Invalid %s: %s", path_kind, rel_path))
    }
    return abs_path
}

function validate_output_extensions(log: logger::Log, out_extensions: {string: string}) -> (string, string) {
    let mutable js: string = ""
    _ = js
    let mutable css: string = ""
    _ = css
    for (key, value) in out_extensions {
        if not is_valid_extension(value) {
            log.add_error(nil, logger::Range {}, fmt::sprintf("Invalid output extension: %q", value))
        }
        when key is {
            ".js" => {
                js = value
            }
            ".css" => {
                css = value
            }
            _ => {
                log.add_error(nil, logger::Range {}, fmt::sprintf("Invalid output extension: %q (valid: .css, .js)", key))
            }
        }
    }
    return (js, css)
}

function validate_banner_or_footer(log: logger::Log, name: string, values: {string: string}) -> (string, string) {
    let mutable js: string = ""
    _ = js
    let mutable css: string = ""
    _ = css
    for (key, value) in values {
        when key is {
            "js" => {
                js = value
            }
            "css" => {
                css = value
            }
            _ => {
                log.add_error(nil, logger::Range {}, fmt::sprintf("Invalid %s file type: %q (valid: css, js)", name, key))
            }
        }
    }
    return (js, css)
}

function convert_location_to_public(loc: &logger::MsgLocation) -> &Location {
    if loc != nil {
        return &Location { file: loc.file, namespace: loc.namespace, line: loc.line, column: loc.column, length: loc.length, line_text: loc.line_text, suggestion: loc.suggestion }
    }
    return nil
}

function convert_messages_to_public(kind: logger::MsgKind, msgs: [logger::Msg]) -> [Message] {
    let mutable filtered: [Message] = nil
    for msg in msgs {
        if msg.kind == kind {
            let mutable notes: [Note] = nil
            for note in msg.notes {
                notes = notes.appending(Note { text: note.text, location: convert_location_to_public(note.location) })
            }
            filtered = filtered.appending(Message { id: logger::msg_id_to_string(msg.id), plugin_name: msg.plugin_name, text: msg.data.text, location: convert_location_to_public(msg.data.location), notes: notes, detail: msg.data.user_detail })
        }
    }
    return filtered
}

function convert_location_to_internal(loc: &Location) -> &logger::MsgLocation {
    if loc != nil {
        let mutable namespace = loc.namespace
        if namespace == "" {
            namespace = "file"
        }
        return &logger::MsgLocation { file: loc.file, namespace: namespace, line: loc.line, column: loc.column, length: loc.length, line_text: loc.line_text, suggestion: loc.suggestion }
    }
    return nil
}

function convert_messages_to_internal(mutable msgs: [logger::Msg], kind: logger::MsgKind, messages: [Message]) -> [logger::Msg] {
    for message in messages {
        let mutable notes: [logger::MsgData] = nil
        for note in message.notes {
            notes = notes.appending(logger::MsgData { text: note.text, location: convert_location_to_internal(note.location) })
        }
        msgs = msgs.appending(logger::Msg { id: logger::string_to_maximum_msg_id(message.id), plugin_name: message.plugin_name, kind: kind, data: logger::MsgData { text: message.text, location: convert_location_to_internal(message.location), user_detail: message.detail }, notes: notes })
    }
    return msgs
}

function convert_errors_and_warnings_to_internal(errors_1: [Message], warnings: [Message]) -> [logger::Msg] {
    if (errors_1.length() + warnings.length()) > 0 {
        let mutable msgs = make(logger::SortableMsgs, 0, errors_1.length() + warnings.length())
        msgs = convert_messages_to_internal(msgs, logger::ERROR, errors_1)
        msgs = convert_messages_to_internal(msgs, logger::WARNING, warnings)
        sort::stable(msgs)
        return msgs
    }
    return nil
}

function clone_mangle_cache(log: logger::Log, mangle_cache: {string: any}) -> {string: any} {
    if mangle_cache == nil {
        return nil
    }
    let mutable clone = ({string: any})::with_capacity(mangle_cache.length())
    for (k, v) in mangle_cache {
        if v == "__proto__" {
            log.add_error(nil, logger::Range {}, fmt::sprintf("Invalid identifier name %q in mangle cache", k))
        } else {
            {
                let (_, ok) = try_as<string>(v)
                if ok or (v == false) {
                    clone[k] = v
                } else {
                    log.add_error(nil, logger::Range {}, fmt::sprintf("Expected %q in mangle cache to map to either a string or false", k))
                }
            }
        }
    }
    return clone
}

function context_impl(build_opts: BuildOptions) -> (&InternalContext, [Message]) {
    let log_options = logger::OutputOptions { include_source: true, message_limit: build_opts.log_limit, color: validate_color(build_opts.color), log_level: validate_log_level(build_opts.log_level), overrides: validate_log_overrides(build_opts.log_override) }
    let abs_working_dir = build_opts.abs_working_dir
    let (real_fs, err) = fs::real_fs(fs::RealFSOptions { abs_working_dir: abs_working_dir, do_not_cache: true })
    if err != nil {
        let log = logger::new_stderr_log(log_options)
        log.add_error(nil, logger::Range {}, err.error())
        return (nil, convert_messages_to_public(logger::ERROR, log.done()))
    }
    let caches = cache::make_cache_set()
    let log_1 = logger::new_defer_log(logger::DEFER_LOG_NO_VERBOSE_OR_DEBUG, log_options.overrides)
    let (on_end_callbacks, on_dispose_callbacks, finalize_build_options) = load_plugins(&build_opts, real_fs, log_1, caches)
    let (options, entry_points) = validate_build_options(build_opts, log_1, real_fs)
    finalize_build_options(&options)
    if build_opts.abs_working_dir != abs_working_dir {
        panic("Mutating \"AbsWorkingDir\" is not allowed")
    }
    let msgs = log_1.done()
    if log_1.has_errors() {
        if log_options.log_level < logger::LEVEL_SILENT {
            let stderr = logger::new_stderr_log(log_options)
            for msg in msgs {
                stderr.add_msg(msg)
            }
            stderr.done()
        }
        return (nil, convert_messages_to_public(logger::ERROR, msgs))
    }
    let args = RebuildArgs { caches: caches, on_end_callbacks: on_end_callbacks, on_dispose_callbacks: on_dispose_callbacks, log_options: log_options, log_warnings: msgs, entry_points: entry_points, options: options, mangle_cache: build_opts.mangle_cache, abs_working_dir: abs_working_dir, write: build_opts.write }
    return (&InternalContext { args: args, real_fs: real_fs, abs_working_dir: abs_working_dir }, nil)
}

struct BuildInProgress {
    state: RebuildState,
    wait_group: sync::WaitGroup,
    cancel: config::CancelFlag,
}

struct InternalContext {
    mutex: sync::Mutex,
    args: RebuildArgs,
    active_build: &BuildInProgress,
    recent_build: &BuildResult,
    latest_summary: BuildSummary,
    real_fs: fs::FS,
    abs_working_dir: string,
    watcher: &Watcher,
    handler: &ApiHandler,
    did_dispose: boolean,
}

function (mutable ctx: &InternalContext).rebuild_1() -> RebuildState {
    ctx.mutex.lock()
    if ctx.did_dispose {
        ctx.mutex.unlock()
        return RebuildState {}
    }
    {
        let mutable build_1 = ctx.active_build
        if build_1 != nil {
            ctx.mutex.unlock()
            build_1.wait_group.wait()
            return build_1.state
        }
    }
    let mutable build_2 = &BuildInProgress {}
    build_2.wait_group.add(1)
    ctx.active_build = build_2
    let mutable args = ctx.args
    let watcher = ctx.watcher
    let handler = ctx.handler
    let old_summary = ctx.latest_summary
    args.options.cancel_flag = &build_2.cancel
    ctx.mutex.unlock()
    build_2.state = rebuild_impl(args, old_summary)
    if handler != nil {
        handler.broadcast_build_result(build_2.state.result, build_2.state.summary)
    }
    if watcher != nil {
        watcher.set_watch_data(build_2.state.watch_data)
    }
    let recent_build = &build_2.state.result
    ctx.mutex.lock()
    ctx.active_build = nil
    ctx.recent_build = recent_build
    ctx.latest_summary = build_2.state.summary
    ctx.mutex.unlock()
    concurrently { function() {
        time::sleep(250 * time::MILLISECOND)
        ctx.mutex.lock()
        if ctx.recent_build == recent_build {
            ctx.recent_build = nil
        }
        ctx.mutex.unlock()
    }() }
    build_2.wait_group.done()
    return build_2.state
}

// This is used by the dev server. The dev server does a rebuild on each
// incoming request since a) we want incoming requests to always be up to
// date and b) we don't necessarily know what output paths to even serve
// without running another build (e.g. the hashes may have changed).
//
// However, there is a small period of time where we reuse old build results
// instead of generating new ones. This is because page loads likely involve
// multiple requests, and don't want to rebuild separately for each of those
// requests.
function (ctx: &InternalContext).active_build_or_recent_build_or_rebuild() -> BuildResult {
    ctx.mutex.lock()
    {
        let build_1 = ctx.active_build
        if build_1 != nil {
            ctx.mutex.unlock()
            build_1.wait_group.wait()
            return build_1.state.result
        }
    }
    {
        let build_2 = ctx.recent_build
        if build_2 != nil {
            ctx.mutex.unlock()
            return *build_2
        }
    }
    ctx.mutex.unlock()
    return ctx.rebuild()
}

export function (ctx: &InternalContext).rebuild() -> BuildResult {
    return ctx.rebuild_1().result
}

export function (mutable ctx: &InternalContext).watch(options: WatchOptions) -> Error {
    ctx.mutex.lock()
    defer ctx.mutex.unlock()
    if ctx.did_dispose {
        return errors::new("Cannot watch a disposed context")
    }
    if ctx.watcher != nil {
        return errors::new("Watch mode has already been enabled")
    }
    ctx.watcher = &Watcher { fs: ctx.real_fs, rebuild: function() -> fs::WatchData {
        return ctx.rebuild_1().watch_data
    } }
    ctx.args.options.watch_mode = true
    ctx.watcher.start(ctx.args.log_options.log_level, ctx.args.log_options.color)
    concurrently { function() {
        ctx.mutex.lock()
        let build_1 = ctx.active_build
        ctx.mutex.unlock()
        if build_1 != nil {
            build_1.wait_group.wait()
        }
        ctx.rebuild()
    }() }
    return nil
}

export function (ctx: &InternalContext).cancel() {
    ctx.mutex.lock()
    if ctx.did_dispose {
        ctx.mutex.unlock()
        return
    }
    let build_1 = ctx.active_build
    ctx.mutex.unlock()
    if build_1 != nil {
        build_1.cancel.cancel()
        build_1.wait_group.wait()
    }
}

export function (mutable ctx: &InternalContext).dispose() {
    ctx.mutex.lock()
    if ctx.did_dispose {
        ctx.mutex.unlock()
        return
    }
    ctx.did_dispose = true
    ctx.recent_build = nil
    let build_1 = ctx.active_build
    ctx.mutex.unlock()
    if ctx.watcher != nil {
        ctx.watcher.stop()
    }
    if ctx.handler != nil {
        ctx.handler.stop()
    }
    if build_1 != nil {
        build_1.wait_group.wait()
    }
    for fn in ctx.args.on_dispose_callbacks {
        concurrently { fn() }
    }
}

function pretty_print_byte_count(n: integer) -> string {
    let mutable size: string = ""
    if n < 1024 {
        size = fmt::sprintf("%db ", n)
    } else if n < (1024 * 1024) {
        size = fmt::sprintf("%.1fkb", (n as float) / (1024))
    } else if n < (1024 * 1024 * 1024) {
        size = fmt::sprintf("%.1fmb", (n as float) / (1024 * 1024))
    } else {
        size = fmt::sprintf("%.1fgb", (n as float) / (1024 * 1024 * 1024))
    }
    return size
}

function print_summary(color: logger::UseColor, output_files: [OutputFile], start: time::Time) {
    if output_files.length() == 0 {
        return
    }
    let mutable table: logger::SummaryTable = ([logger::SummaryTableEntry])::with_length(output_files.length())
    {
        let (cwd, err) = os::getwd()
        if err == nil {
            {
                let (real_fs, err_1) = fs::real_fs(fs::RealFSOptions { abs_working_dir: cwd })
                if err_1 == nil {
                    for (i, file) in output_files {
                        let (mutable path_1, ok) = real_fs.rel(real_fs.cwd(), file.path)
                        if not ok {
                            path_1 = file.path
                        }
                        let base = real_fs.base(path_1)
                        let n = file.contents.length()
                        table[i] = logger::SummaryTableEntry { dir: path_1[..<path_1.length() - base.length()], base: base, size: pretty_print_byte_count(n), bytes: n, is_source_map: strings::has_suffix(base, ".map") }
                    }
                }
            }
        }
    }
    {
        let (user_agent, ok_1) = os::lookup_env("npm_config_user_agent")
        if ok_1 {
            if strings::contains(user_agent, "yarn/1.") {
                logger::print_summary(color, table, nil)
                return
            }
        }
    }
    logger::print_summary(color, table, &start)
}

function validate_build_options(build_opts: BuildOptions, log: logger::Log, real_fs: fs::FS) -> (config::Options, [bundler::EntryPoint]) {
    let mutable options: config::Options = config::Options {}
    _ = options
    let mutable entry_points: [bundler::EntryPoint] = nil
    _ = entry_points
    let (target_from_api, js_features, css_features, target_env) = validate_features(log, build_opts.target, build_opts.engines)
    let (js_overrides, js_mask, css_overrides, css_mask) = validate_supported(log, build_opts.supported)
    let (out_js, out_css) = validate_output_extensions(log, build_opts.out_extension)
    let (banner_js, banner_css) = validate_banner_or_footer(log, "banner", build_opts.banner)
    let (footer_js, footer_css) = validate_banner_or_footer(log, "footer", build_opts.footer)
    let minify = build_opts.minify_whitespace and build_opts.minify_identifiers and build_opts.minify_syntax
    let platform = validate_platform(build_opts.platform)
    let (defines, injected_defines) = validate_defines(log, build_opts.define, build_opts.pure, platform, true, minify, build_opts.drop)
    options = config::Options { target_from_api: target_from_api, unsupported_js_features: js_features.apply_overrides(js_overrides, js_mask), unsupported_css_features: css_features.apply_overrides(css_overrides, css_mask), unsupported_js_feature_overrides: js_overrides, unsupported_js_feature_overrides_mask: js_mask, unsupported_css_feature_overrides: css_overrides, unsupported_css_feature_overrides_mask: css_mask, original_target_env: target_env, jsx: config::JSXOptions { preserve: build_opts.jsx == JSX_PRESERVE, automatic_runtime: build_opts.jsx == JSX_AUTOMATIC, factory: validate_jsx_expr(log, build_opts.jsx_factory, "factory"), fragment: validate_jsx_expr(log, build_opts.jsx_fragment, "fragment"), development: build_opts.jsx_dev, import_source: build_opts.jsx_import_source, side_effects: build_opts.jsx_side_effects }, defines: defines, injected_defines: injected_defines, platform: platform, source_map: validate_source_map(build_opts.sourcemap), legal_comments: validate_legal_comments(build_opts.legal_comments, build_opts.bundle), source_root: build_opts.source_root, exclude_sources_content: build_opts.sources_content == SOURCES_CONTENT_EXCLUDE, minify_syntax: build_opts.minify_syntax, minify_whitespace: build_opts.minify_whitespace, minify_identifiers: build_opts.minify_identifiers, mangle_props: validate_regex(log, "mangle props", build_opts.mangle_props), reserve_props: validate_regex(log, "reserve props", build_opts.reserve_props), mangle_quoted: build_opts.mangle_quoted == MANGLE_QUOTED_TRUE, drop_debugger: (build_opts.drop & DROP_DEBUGGER) != 0, allow_overwrite: build_opts.allow_overwrite, ascii_only: validate_ascii_only(build_opts.charset), ignore_dce_annotations: build_opts.ignore_annotations, tree_shaking: validate_tree_shaking(build_opts.tree_shaking, build_opts.bundle, build_opts.format), global_name: validate_global_name(log, build_opts.global_name), code_splitting: build_opts.splitting, output_format: validate_format(build_opts.format), abs_output_file: validate_path(log, real_fs, build_opts.outfile, "outfile path"), abs_output_dir: validate_path(log, real_fs, build_opts.outdir, "outdir path"), abs_output_base: validate_path(log, real_fs, build_opts.outbase, "outbase path"), needs_metafile: build_opts.metafile, entry_path_template: validate_path_template(build_opts.entry_names), chunk_path_template: validate_path_template(build_opts.chunk_names), asset_path_template: validate_path_template(build_opts.asset_names), output_extension_js: out_js, output_extension_css: out_css, extension_to_loader: validate_loaders(log, build_opts.loader), extension_order: validate_resolve_extensions(log, build_opts.resolve_extensions), external_settings: validate_externals(log, real_fs, build_opts.external), external_packages: build_opts.packages == PACKAGES_EXTERNAL, package_aliases: validate_alias(log, real_fs, build_opts.alias), ts_config_override: validate_path(log, real_fs, build_opts.tsconfig, "tsconfig path"), main_fields: build_opts.main_fields, public_path: build_opts.public_path, keep_names: build_opts.keep_names, inject_paths: ([string])::with_length(0).extend(build_opts.inject), abs_node_paths: ([string])::with_length(build_opts.node_paths.length()), js_banner: banner_js, js_footer: footer_js, css_banner: banner_css, css_footer: footer_css, preserve_symlinks: build_opts.preserve_symlinks }
    if build_opts.conditions != nil {
        options.conditions = ([string])::with_length(0).extend(build_opts.conditions)
    }
    if options.main_fields != nil {
        options.main_fields = ([string])::with_length(0).extend(options.main_fields)
    }
    for (i, path_1) in build_opts.node_paths {
        options.abs_node_paths[i] = validate_path(log, real_fs, path_1, "node path")
    }
    entry_points = ([bundler::EntryPoint])::with_capacity(build_opts.entry_points.length() + build_opts.entry_points_advanced.length())
    for ep in build_opts.entry_points {
        entry_points = entry_points.appending(bundler::EntryPoint { input_path: ep })
    }
    for ep_1 in build_opts.entry_points_advanced {
        entry_points = entry_points.appending(bundler::EntryPoint { input_path: ep_1.input_path, output_path: ep_1.output_path })
    }
    let mutable entry_point_count = entry_points.length()
    if build_opts.stdin != nil {
        entry_point_count += 1
        options.stdin = &config::StdinInfo { loader: validate_loader(build_opts.stdin.loader), contents: build_opts.stdin.contents, source_file: build_opts.stdin.sourcefile, abs_resolve_dir: validate_path(log, real_fs, build_opts.stdin.resolve_dir, "resolve directory path") }
    }
    if (options.abs_output_dir == "") and (entry_point_count > 1) {
        log.add_error(nil, logger::Range {}, "Must use \"outdir\" when there are multiple input files")
    } else if (options.abs_output_dir == "") and options.code_splitting {
        log.add_error(nil, logger::Range {}, "Must use \"outdir\" when code splitting is enabled")
    } else if (options.abs_output_file != "") and (options.abs_output_dir != "") {
        log.add_error(nil, logger::Range {}, "Cannot use both \"outfile\" and \"outdir\"")
    } else if options.abs_output_file != "" {
        options.abs_output_dir = real_fs.dir(options.abs_output_file)
    } else if options.abs_output_dir == "" {
        options.write_to_stdout = true
        if (options.source_map != config::SOURCE_MAP_NONE) and (options.source_map != config::SOURCE_MAP_INLINE) {
            log.add_error(nil, logger::Range {}, "Cannot use an external source map without an output path")
        }
        if options.legal_comments.has_external_file() {
            log.add_error(nil, logger::Range {}, "Cannot use linked or external legal comments without an output path")
        }
        for (_, loader) in options.extension_to_loader {
            if loader == config::LOADER_FILE {
                log.add_error(nil, logger::Range {}, "Cannot use the \"file\" loader without an output path")
                break
            }
            if loader == config::LOADER_COPY {
                log.add_error(nil, logger::Range {}, "Cannot use the \"copy\" loader without an output path")
                break
            }
        }
        options.abs_output_dir = real_fs.cwd()
    }
    if not build_opts.bundle {
        if options.external_settings.pre_resolve.has_matchers() or options.external_settings.post_resolve.has_matchers() {
            log.add_error(nil, logger::Range {}, "Cannot use \"external\" without \"bundle\"")
        }
        if options.package_aliases.length() > 0 {
            log.add_error(nil, logger::Range {}, "Cannot use \"alias\" without \"bundle\"")
        }
    } else if options.output_format == config::FORMAT_PRESERVE {
        when options.platform is {
            config::PLATFORM_BROWSER => {
                options.output_format = config::FORMAT_IIFE
            }
            config::PLATFORM_NODE => {
                options.output_format = config::FORMAT_COMMON_JS
            }
            config::PLATFORM_NEUTRAL => {
                options.output_format = config::FORMAT_ES_MODULE
            }
        }
    }
    if build_opts.bundle {
        options.mode = config::MODE_BUNDLE
    } else if options.output_format != config::FORMAT_PRESERVE {
        options.mode = config::MODE_CONVERT_FORMAT
    }
    if (options.conditions == nil) and (options.platform != config::PLATFORM_NEUTRAL) {
        options.conditions = ([string]) { "module" }
    }
    if options.code_splitting and (options.output_format != config::FORMAT_ES_MODULE) {
        log.add_error(nil, logger::Range {}, "Splitting currently only works with the \"esm\" format")
    }
    if not build_opts.write {
        options.allow_overwrite = true
    }
    return (options, entry_points)
}

struct OnEndCallback {
    plugin_name: string,
    fn: (&BuildResult) -> (OnEndResult, Error),
}

struct RebuildArgs {
    caches: &cache::CacheSet,
    on_end_callbacks: [OnEndCallback],
    on_dispose_callbacks: [() -> unit],
    log_options: logger::OutputOptions,
    log_warnings: [logger::Msg],
    entry_points: [bundler::EntryPoint],
    options: config::Options,
    mangle_cache: {string: any},
    abs_working_dir: string,
    write: boolean,
}

struct RebuildState {
    result: BuildResult,
    summary: BuildSummary,
    watch_data: fs::WatchData,
    options: config::Options,
}

function rebuild_impl(args: RebuildArgs, old_summary: BuildSummary) -> RebuildState {
    let log = logger::new_stderr_log(args.log_options)
    for msg in args.log_warnings {
        log.add_msg(msg)
    }
    let (real_fs, err) = fs::real_fs(fs::RealFSOptions { abs_working_dir: args.abs_working_dir, want_watch_data: args.options.watch_mode })
    if err != nil {
        panic(err.error())
    }
    let mutable result: BuildResult = BuildResult {}
    let mutable watch_data: fs::WatchData = fs::WatchData {}
    let mutable to_write_to_stdout: [byte] = nil
    let mutable timer: &helpers::Timer = nil
    if api_helpers::use_timer {
        timer = &helpers::Timer {}
    }
    let bundle = bundler::scan_bundle(log, real_fs, args.caches, args.entry_points, args.options, timer)
    watch_data = real_fs.watch_data()
    let mutable new_summary = old_summary
    if not log.has_errors() {
        result.mangle_cache = clone_mangle_cache(log, args.mangle_cache)
        let (results, metafile) = bundle.compile(log, timer, result.mangle_cache, linker::link)
        if args.options.cancel_flag.did_cancel() {
            log.add_error(nil, logger::Range {}, "The build was canceled")
        }
        if not log.has_errors() {
            result.metafile = metafile
            result.output_files = ([OutputFile])::with_length(results.length())
            for (i, item) in results {
                if args.options.write_to_stdout {
                    item.abs_path = "<stdout>"
                }
                result.output_files[i] = OutputFile { path: item.abs_path, contents: item.contents }
            }
            new_summary = summarize_output_files(result.output_files)
            if args.write {
                timer.begin("Write output files")
                if args.options.write_to_stdout {
                    if results.length() != 1 {
                        log.add_error(nil, logger::Range {}, fmt::sprintf("Internal error: did not expect to generate %d files when writing to stdout", results.length()))
                    } else {
                        to_write_to_stdout = results[0].contents
                    }
                } else {
                    let mutable to_delete: [string] = nil
                    for (abs_path, _) in old_summary {
                        {
                            let (_, ok) = new_summary[abs_path]
                            if not ok {
                                to_delete = to_delete.appending(abs_path)
                            }
                        }
                    }
                    let wait_group = sync::WaitGroup {}
                    wait_group.add(results.length() + to_delete.length())
                    for result_1 in results {
                        concurrently { function(result_2: graph::OutputFile) {
                                defer wait_group.done()
                                fs::before_file_open()
                                defer fs::after_file_close()
                                {
                                    let (old_hash, ok_1) = old_summary[result_2.abs_path]
                                    if ok_1 and (old_hash == new_summary[result_2.abs_path]) {
                                        {
                                            let (contents, err_1) = ioutil::read_file(result_2.abs_path)
                                            if (err_1 == nil) and bytes::equal(contents, result_2.contents) {
                                                return
                                            }
                                        }
                                    }
                                }
                                {
                                    let err_2 = fs::mkdir_all(real_fs, real_fs.dir(result_2.abs_path), 0755)
                                    if err_2 != nil {
                                        log.add_error(nil, logger::Range {}, fmt::sprintf("Failed to create output directory: %s", err_2.error()))
                                    } else {
                                        let mutable mode: os::FileMode = 0644
                                        if result_2.is_executable {
                                            mode = 0755
                                        }
                                        {
                                            let err_3 = ioutil::write_file(result_2.abs_path, result_2.contents, mode)
                                            if err_3 != nil {
                                                log.add_error(nil, logger::Range {}, fmt::sprintf("Failed to write to output file: %s", err_3.error()))
                                            }
                                        }
                                    }
                                }
                            }(result_1) }
                    }
                    for abs_path_1 in to_delete {
                        concurrently { function(abs_path_2: string) {
                                defer wait_group.done()
                                fs::before_file_open()
                                defer fs::after_file_close()
                                os::remove(abs_path_2)
                            }(abs_path_1) }
                    }
                    wait_group.wait()
                }
                timer.end("Write output files")
            }
        }
    }
    if log.has_errors() {
        result.mangle_cache = nil
    }
    let msgs = log.peek()
    result.errors = convert_messages_to_public(logger::ERROR, msgs)
    result.warnings = convert_messages_to_public(logger::WARNING, msgs)
    timer.begin("On-end callbacks")
    for on_end in args.on_end_callbacks {
        let (mutable from_plugin, thrown) = on_end.fn(&result)
        for i_1 in 0..<from_plugin.errors.length() {
            if from_plugin.errors[i_1].plugin_name == "" {
                from_plugin.errors[i_1].plugin_name = on_end.plugin_name
            }
        }
        for i_2 in 0..<from_plugin.warnings.length() {
            if from_plugin.warnings[i_2].plugin_name == "" {
                from_plugin.warnings[i_2].plugin_name = on_end.plugin_name
            }
        }
        if thrown != nil {
            from_plugin.errors = from_plugin.errors.appending(Message { plugin_name: on_end.plugin_name, text: thrown.error() })
        }
        for msg_1 in convert_errors_and_warnings_to_internal(from_plugin.errors, from_plugin.warnings) {
            log.add_msg(msg_1)
        }
        result.errors = result.errors.extend(from_plugin.errors)
        result.warnings = result.warnings.extend(from_plugin.warnings)
        if from_plugin.errors.length() > 0 {
            break
        }
    }
    timer.end("On-end callbacks")
    timer.log(log)
    log.done()
    if to_write_to_stdout != nil {
        os::stdout.write(to_write_to_stdout)
    }
    return RebuildState { result: result, summary: new_summary, options: args.options, watch_data: watch_data }
}

function transform_impl(input: string, mutable transform_opts: TransformOptions) -> TransformResult {
    let log = logger::new_stderr_log(logger::OutputOptions { include_source: true, message_limit: transform_opts.log_limit, color: validate_color(transform_opts.color), log_level: validate_log_level(transform_opts.log_level), overrides: validate_log_overrides(transform_opts.log_override) })
    let mutable unused_import_flags_ts: config::UnusedImportFlagsTS = 0
    let mutable use_define_for_class_fields_ts = config::UNSPECIFIED
    let mutable jsx = config::JSXOptions { preserve: transform_opts.jsx == JSX_PRESERVE, automatic_runtime: transform_opts.jsx == JSX_AUTOMATIC, factory: validate_jsx_expr(log, transform_opts.jsx_factory, "factory"), fragment: validate_jsx_expr(log, transform_opts.jsx_fragment, "fragment"), development: transform_opts.jsx_dev, import_source: transform_opts.jsx_import_source, side_effects: transform_opts.jsx_side_effects }
    let mutable ts_target: &config::TSTarget = nil
    let mutable ts_always_strict: &config::TSAlwaysStrict = nil
    let caches = cache::make_cache_set()
    if transform_opts.tsconfig_raw != "" {
        let source = logger::Source { key_path: logger::Path { text: "tsconfig.json" }, pretty_path: "tsconfig.json", contents: transform_opts.tsconfig_raw }
        {
            let result = resolver::parse_ts_config_json(log, source, &caches.json_cache, nil)
            if result != nil {
                if result.jsx != config::TSJSX_NONE {
                    jsx.set_options_from_tsjsx(result.jsx)
                }
                if result.jsx_factory.length() > 0 {
                    jsx.factory = config::DefineExpr { parts: result.jsx_factory }
                }
                if result.jsx_fragment_factory.length() > 0 {
                    jsx.fragment = config::DefineExpr { parts: result.jsx_fragment_factory }
                }
                if result.jsx_import_source.length() > 0 {
                    jsx.import_source = result.jsx_import_source
                }
                if result.use_define_for_class_fields != config::UNSPECIFIED {
                    use_define_for_class_fields_ts = result.use_define_for_class_fields
                }
                unused_import_flags_ts = config::unused_import_flags_from_tsconfig_values(result.preserve_imports_not_used_as_values, result.preserve_value_imports)
                ts_target = result.ts_target
                ts_always_strict = result.ts_always_strict_or_strict()
            }
        }
    }
    if transform_opts.sourcefile == "" {
        transform_opts.sourcefile = "<stdin>"
    }
    if transform_opts.loader == LOADER_NONE {
        transform_opts.loader = LOADER_JS
    }
    let (target_from_api, js_features, css_features, target_env) = validate_features(log, transform_opts.target, transform_opts.engines)
    let (js_overrides, js_mask, css_overrides, css_mask) = validate_supported(log, transform_opts.supported)
    let platform = validate_platform(transform_opts.platform)
    let (defines, injected_defines) = validate_defines(log, transform_opts.define, transform_opts.pure, platform, false, false, transform_opts.drop)
    let mutable mangle_cache = clone_mangle_cache(log, transform_opts.mangle_cache)
    let mutable options = config::Options { target_from_api: target_from_api, unsupported_js_features: js_features.apply_overrides(js_overrides, js_mask), unsupported_css_features: css_features.apply_overrides(css_overrides, css_mask), unsupported_js_feature_overrides: js_overrides, unsupported_js_feature_overrides_mask: js_mask, unsupported_css_feature_overrides: css_overrides, unsupported_css_feature_overrides_mask: css_mask, original_target_env: target_env, ts_target: ts_target, ts_always_strict: ts_always_strict, jsx: jsx, defines: defines, injected_defines: injected_defines, platform: platform, source_map: validate_source_map(transform_opts.sourcemap), legal_comments: validate_legal_comments(transform_opts.legal_comments, false), source_root: transform_opts.source_root, exclude_sources_content: transform_opts.sources_content == SOURCES_CONTENT_EXCLUDE, output_format: validate_format(transform_opts.format), global_name: validate_global_name(log, transform_opts.global_name), minify_syntax: transform_opts.minify_syntax, minify_whitespace: transform_opts.minify_whitespace, minify_identifiers: transform_opts.minify_identifiers, mangle_props: validate_regex(log, "mangle props", transform_opts.mangle_props), reserve_props: validate_regex(log, "reserve props", transform_opts.reserve_props), mangle_quoted: transform_opts.mangle_quoted == MANGLE_QUOTED_TRUE, drop_debugger: (transform_opts.drop & DROP_DEBUGGER) != 0, ascii_only: validate_ascii_only(transform_opts.charset), ignore_dce_annotations: transform_opts.ignore_annotations, tree_shaking: validate_tree_shaking(transform_opts.tree_shaking, false, transform_opts.format), abs_output_file: transform_opts.sourcefile + "-out", keep_names: transform_opts.keep_names, use_define_for_class_fields: use_define_for_class_fields_ts, unused_import_flags_ts: unused_import_flags_ts, stdin: &config::StdinInfo { loader: validate_loader(transform_opts.loader), contents: input, source_file: transform_opts.sourcefile } }
    if options.stdin.loader == config::LOADER_CSS {
        options.css_banner = transform_opts.banner
        options.css_footer = transform_opts.footer
    } else {
        options.js_banner = transform_opts.banner
        options.js_footer = transform_opts.footer
    }
    if options.source_map == config::SOURCE_MAP_LINKED_WITH_COMMENT {
        log.add_error(nil, logger::Range {}, "Cannot transform with linked source maps")
    }
    if (options.source_map != config::SOURCE_MAP_NONE) and (options.stdin.source_file == "") {
        log.add_error(nil, logger::Range {}, "Must use \"sourcefile\" with \"sourcemap\" to set the original file name")
    }
    if logger::api == logger::CLIAPI {
        if options.legal_comments.has_external_file() {
            log.add_error(nil, logger::Range {}, "Cannot transform with linked or external legal comments")
        }
    } else if options.legal_comments == config::LEGAL_COMMENTS_LINKED_WITH_COMMENT {
        log.add_error(nil, logger::Range {}, "Cannot transform with linked legal comments")
    }
    if options.output_format != config::FORMAT_PRESERVE {
        options.mode = config::MODE_CONVERT_FORMAT
    }
    let mutable results: [graph::OutputFile] = nil
    if not log.has_errors() {
        let mutable timer: &helpers::Timer = nil
        if api_helpers::use_timer {
            timer = &helpers::Timer {}
        }
        let mock_fs = fs::mock_fs(({string: string})::new(), fs::MOCK_UNIX, "/")
        let bundle = bundler::scan_bundle(log, mock_fs, caches, nil, options, timer)
        if not log.has_errors() {
            (results, _) = bundle.compile(log, timer, mangle_cache, linker::link)
        }
        timer.log(log)
    }
    let mutable code: [byte] = nil
    let mutable source_map: [byte] = nil
    let mutable legal_comments: [byte] = nil
    let mutable shortest_abs_path: string = ""
    for result_1 in results {
        if (shortest_abs_path == "") or (result_1.abs_path.length() < shortest_abs_path.length()) {
            shortest_abs_path = result_1.abs_path
        }
    }
    for result_2 in results {
        when result_2.abs_path is {
            shortest_abs_path => {
                code = result_2.contents
            }
            (shortest_abs_path + ".map") => {
                source_map = result_2.contents
            }
            (shortest_abs_path + ".LEGAL.txt") => {
                legal_comments = result_2.contents
            }
        }
    }
    if log.has_errors() {
        mangle_cache = nil
    }
    let msgs = log.done()
    return TransformResult { errors: convert_messages_to_public(logger::ERROR, msgs), warnings: convert_messages_to_public(logger::WARNING, msgs), code: code, map: source_map, legal_comments: legal_comments, mangle_cache: mangle_cache }
}

struct PluginImpl {
    log: logger::Log,
    fs: fs::FS,
    plugin: config::Plugin,
}

function (mutable impl: &PluginImpl).on_start(callback: () -> (OnStartResult, Error)) {
    impl.plugin.on_start = impl.plugin.on_start.appending(config::OnStart { name: impl.plugin.name, callback: function() -> config::OnStartResult {
        let mutable result: config::OnStartResult = config::OnStartResult {}
        _ = result
        let (response, err) = callback()
        if err != nil {
            result.thrown_error = err
            return result
        }
        result.msgs = convert_errors_and_warnings_to_internal(response.errors, response.warnings)
        return result
    } })
}

function import_kind_to_resolve_kind(kind: ast::ImportKind) -> ResolveKind {
    when kind is {
        ast::IMPORT_ENTRY_POINT => {
            return RESOLVE_ENTRY_POINT
        }
        ast::IMPORT_STMT => {
            return RESOLVE_JS_IMPORT_STATEMENT
        }
        ast::IMPORT_REQUIRE => {
            return RESOLVE_JS_REQUIRE_CALL
        }
        ast::IMPORT_DYNAMIC => {
            return RESOLVE_JS_DYNAMIC_IMPORT
        }
        ast::IMPORT_REQUIRE_RESOLVE => {
            return RESOLVE_JS_REQUIRE_RESOLVE
        }
        ast::IMPORT_AT | ast::IMPORT_AT_CONDITIONAL => {
            return RESOLVE_CSS_IMPORT_RULE
        }
        ast::IMPORT_URL => {
            return RESOLVE_CSSURL_TOKEN
        }
        _ => {
            panic("Internal error")
        }
    }
}

function resolve_kind_to_import_kind(kind: ResolveKind) -> ast::ImportKind {
    when kind is {
        RESOLVE_ENTRY_POINT => {
            return ast::IMPORT_ENTRY_POINT
        }
        RESOLVE_JS_IMPORT_STATEMENT => {
            return ast::IMPORT_STMT
        }
        RESOLVE_JS_REQUIRE_CALL => {
            return ast::IMPORT_REQUIRE
        }
        RESOLVE_JS_DYNAMIC_IMPORT => {
            return ast::IMPORT_DYNAMIC
        }
        RESOLVE_JS_REQUIRE_RESOLVE => {
            return ast::IMPORT_REQUIRE_RESOLVE
        }
        RESOLVE_CSS_IMPORT_RULE => {
            return ast::IMPORT_AT
        }
        RESOLVE_CSSURL_TOKEN => {
            return ast::IMPORT_URL
        }
        _ => {
            panic("Internal error")
        }
    }
}

function (mutable impl: &PluginImpl).on_resolve(options: OnResolveOptions, callback: (OnResolveArgs) -> (OnResolveResult, Error)) {
    let (filter, mutable err) = config::compile_filter_for_plugin(impl.plugin.name, "OnResolve", options.filter)
    if filter == nil {
        impl.log.add_error(nil, logger::Range {}, err.error())
        return
    }
    impl.plugin.on_resolve = impl.plugin.on_resolve.appending(config::OnResolve { name: impl.plugin.name, filter: filter, namespace: options.namespace, callback: function(args: config::OnResolveArgs) -> config::OnResolveResult {
        let mutable result: config::OnResolveResult = config::OnResolveResult {}
        _ = result
        let (response, mutable err_1) = callback(OnResolveArgs { path: args.path, importer: args.importer.text, namespace: args.importer.namespace, resolve_dir: args.resolve_dir, kind: import_kind_to_resolve_kind(args.kind), plugin_data: args.plugin_data })
        result.plugin_name = response.plugin_name
        result.abs_watch_files = impl.validate_paths_array(response.watch_files, "watch file")
        result.abs_watch_dirs = impl.validate_paths_array(response.watch_dirs, "watch directory")
        if (err_1 == nil) and (response.suffix != "") and (response.suffix[0] != '?') and (response.suffix[0] != '#') {
            err_1 = fmt::errorf("Invalid path suffix %q returned from plugin (must start with \"?\" or \"#\")", response.suffix)
        }
        if err_1 != nil {
            result.thrown_error = err_1
            return result
        }
        result.path = logger::Path { text: response.path, namespace: response.namespace, ignored_suffix: response.suffix }
        result.external = response.external
        result.is_side_effect_free = response.side_effects == SIDE_EFFECTS_FALSE
        result.plugin_data = response.plugin_data
        result.msgs = convert_errors_and_warnings_to_internal(response.errors, response.warnings)
        return result
    } })
}

function (mutable impl: &PluginImpl).on_load(options: OnLoadOptions, callback: (OnLoadArgs) -> (OnLoadResult, Error)) {
    let (filter, err) = config::compile_filter_for_plugin(impl.plugin.name, "OnLoad", options.filter)
    if filter == nil {
        impl.log.add_error(nil, logger::Range {}, err.error())
        return
    }
    impl.plugin.on_load = impl.plugin.on_load.appending(config::OnLoad { filter: filter, namespace: options.namespace, callback: function(args: config::OnLoadArgs) -> config::OnLoadResult {
        let mutable result: config::OnLoadResult = config::OnLoadResult {}
        _ = result
        let (response, err_1) = callback(OnLoadArgs { path: args.path.text, namespace: args.path.namespace, plugin_data: args.plugin_data, suffix: args.path.ignored_suffix })
        result.plugin_name = response.plugin_name
        result.abs_watch_files = impl.validate_paths_array(response.watch_files, "watch file")
        result.abs_watch_dirs = impl.validate_paths_array(response.watch_dirs, "watch directory")
        if err_1 != nil {
            result.thrown_error = err_1
            return result
        }
        result.contents = response.contents
        result.loader = validate_loader(response.loader)
        result.plugin_data = response.plugin_data
        let path_kind = fmt::sprintf("resolve directory path for plugin %q", impl.plugin.name)
        {
            let abs_path = validate_path(impl.log, impl.fs, response.resolve_dir, path_kind)
            if abs_path != "" {
                result.abs_resolve_dir = abs_path
            }
        }
        result.msgs = convert_errors_and_warnings_to_internal(response.errors, response.warnings)
        return result
    } })
}

function (impl: &PluginImpl).validate_paths_array(paths_in: [string], name: string) -> [string] {
    let mutable paths_out: [string] = nil
    _ = paths_out
    if paths_in.length() > 0 {
        let path_kind = fmt::sprintf("%s path for plugin %q", name, impl.plugin.name)
        for rel_path in paths_in {
            {
                let abs_path = validate_path(impl.log, impl.fs, rel_path, path_kind)
                if abs_path != "" {
                    paths_out = paths_out.appending(abs_path)
                }
            }
        }
    }
    return paths_out
}

function load_plugins(initial_options: &BuildOptions, fs_1: fs::FS, log: logger::Log, caches: &cache::CacheSet) -> ([OnEndCallback], [() -> unit], (&config::Options) -> unit) {
    let mutable on_end_callbacks: [OnEndCallback] = nil
    _ = on_end_callbacks
    let mutable on_dispose_callbacks: [() -> unit] = nil
    _ = on_dispose_callbacks
    let mutable finalize_build_options: (&config::Options) -> unit = nil
    _ = finalize_build_options
    let clone = ([Plugin])::with_capacity(initial_options.plugins.length()).extend(initial_options.plugins)
    let mutable options_for_resolve: &config::Options = nil
    let mutable plugins: [config::Plugin] = nil
    finalize_build_options = function(mutable options: &config::Options) {
        options.plugins = plugins
        options_for_resolve = options
    }
    for (i, item) in clone {
        if item.name == "" {
            log.add_error(nil, logger::Range {}, fmt::sprintf("Plugin at index %d is missing a name", i))
            continue
        }
        let impl = &PluginImpl { fs: fs_1, log: log, plugin: config::Plugin { name: item.name } }
        let resolve = function(path_1: string, options_1: ResolveOptions) -> ResolveResult {
            let mutable result: ResolveResult = ResolveResult {}
            _ = result
            if options_for_resolve == nil {
                return ResolveResult { errors: ([Message]) { Message { text: "Cannot call \"resolve\" before plugin setup has completed" } } }
            }
            if options_1.kind == RESOLVE_NONE {
                return ResolveResult { errors: ([Message]) { Message { text: "Must specify \"kind\" when calling \"resolve\"" } } }
            }
            let log_1 = logger::new_defer_log(logger::DEFER_LOG_NO_VERBOSE_OR_DEBUG, validate_log_overrides(initial_options.log_override))
            let resolver_1 = resolver::new_resolver(fs_1, log_1, caches, *options_for_resolve)
            let abs_resolve_dir = validate_path(log_1, fs_1, options_1.resolve_dir, "resolve directory")
            if log_1.has_errors() {
                let msgs = log_1.done()
                result.errors = convert_messages_to_public(logger::ERROR, msgs)
                result.warnings = convert_messages_to_public(logger::WARNING, msgs)
                return result
            }
            let kind = resolve_kind_to_import_kind(options_1.kind)
            let (resolve_result, _, _) = bundler::run_on_resolve_plugins(plugins, resolver_1, log_1, fs_1, &caches.fs_cache, nil, logger::Range {}, logger::Path { text: options_1.importer, namespace: options_1.namespace }, path_1, kind, abs_resolve_dir, options_1.plugin_data)
            let msgs_1 = log_1.done()
            result.errors = convert_messages_to_public(logger::ERROR, msgs_1)
            result.warnings = convert_messages_to_public(logger::WARNING, msgs_1)
            if resolve_result != nil {
                result.path = resolve_result.path_pair.primary.text
                result.external = resolve_result.is_external
                result.side_effects = resolve_result.primary_side_effects_data == nil
                result.namespace = resolve_result.path_pair.primary.namespace
                result.suffix = resolve_result.path_pair.primary.ignored_suffix
                result.plugin_data = resolve_result.plugin_data
            } else if result.errors.length() == 0 {
                let mutable plugin_name = item.name
                if options_1.plugin_name != "" {
                    plugin_name = options_1.plugin_name
                }
                let (text, _, notes) = bundler::resolve_failure_error_text_suggestion_notes(resolver_1, path_1, kind, plugin_name, fs_1, abs_resolve_dir, options_for_resolve.platform, "", "")
                result.errors = result.errors.extend(convert_messages_to_public(logger::ERROR, ([logger::Msg]) { logger::Msg { data: logger::MsgData { text: text }, notes: notes } }))
            }
            return result
        }
        let on_end = function(fn: (&BuildResult) -> (OnEndResult, Error)) {
            on_end_callbacks = on_end_callbacks.appending(OnEndCallback { plugin_name: item.name, fn: fn })
        }
        let on_dispose = function(fn_1: () -> unit) {
            on_dispose_callbacks = on_dispose_callbacks.appending(fn_1)
        }
        item.setup(PluginBuild { initial_options: initial_options, resolve: resolve, on_start: impl.on_start, on_end: on_end, on_dispose: on_dispose, on_resolve: impl.on_resolve, on_load: impl.on_load })
        plugins = plugins.appending(impl.plugin)
    }
    return (on_end_callbacks, on_dispose_callbacks, finalize_build_options)
}

function format_msgs_impl(msgs: [Message], opts: FormatMessagesOptions) -> [string] {
    let mutable kind = logger::ERROR
    if opts.kind == WARNING_MESSAGE {
        kind = logger::WARNING
    }
    let log_msgs = convert_messages_to_internal(nil, kind, msgs)
    let mutable strings_1 = ([string])::with_length(log_msgs.length())
    for (i, msg) in log_msgs {
        strings_1[i] = msg.string(logger::OutputOptions { include_source: true }, logger::TerminalInfo { use_color_escapes: opts.color, width: opts.terminal_width })
    }
    return strings_1
}

struct MetafileEntry {
    name: string,
    entry_point: string,
    entries: [MetafileEntry],
    size: integer,
}

// This type is just so we can use Go's native sort function
type MetafileArray = [MetafileEntry]

export function (a: MetafileArray).len() -> integer {
    return a.length()
}

export function (mutable a: MetafileArray).swap(i: integer, j: integer) {
    (a[i], a[j]) = (a[j], a[i])
}

export function (a: MetafileArray).less(i: integer, j: integer) -> boolean {
    let ai = a[i]
    let aj = a[j]
    return (ai.size > aj.size) or ((ai.size == aj.size) and (ai.name < aj.name))
}

function get_object_property(expr: js_ast::Expr, key: string) -> js_ast::Expr {
    {
        let (obj, ok) = try_as<&js_ast::EObject>(expr.data)
        if ok {
            for prop in obj.properties {
                if helpers::utf16_equals_string(assert_as<&js_ast::EString>(prop.key.data).value, key) {
                    return prop.value_or_nil
                }
            }
        }
    }
    return js_ast::Expr {}
}

function get_object_property_number(expr: js_ast::Expr, key: string) -> &js_ast::ENumber {
    let (value, _) = try_as<&js_ast::ENumber>(get_object_property(expr, key).data)
    return value
}

function get_object_property_string(expr: js_ast::Expr, key: string) -> &js_ast::EString {
    let (value, _) = try_as<&js_ast::EString>(get_object_property(expr, key).data)
    return value
}

function get_object_property_object(expr: js_ast::Expr, key: string) -> &js_ast::EObject {
    let (value, _) = try_as<&js_ast::EObject>(get_object_property(expr, key).data)
    return value
}

function get_object_property_array(expr: js_ast::Expr, key: string) -> &js_ast::EArray {
    let (value, _) = try_as<&js_ast::EArray>(get_object_property(expr, key).data)
    return value
}

function analyze_metafile_impl(metafile: string, opts: AnalyzeMetafileOptions) -> string {
    let log = logger::new_defer_log(logger::DEFER_LOG_NO_VERBOSE_OR_DEBUG, nil)
    let source = logger::Source { contents: metafile }
    {
        let (result, ok) = js_parser::parse_json(log, source, js_parser::JSONOptions {})
        if ok {
            {
                let outputs = get_object_property_object(result, "outputs")
                if outputs != nil {
                    let mutable entries: MetafileArray = nil
                    let mutable entry_points: [string] = nil
                    for output in outputs.properties {
                        {
                            let key = helpers::utf16_to_string(assert_as<&js_ast::EString>(output.key.data).value)
                            if not strings::has_suffix(key, ".map") {
                                let mutable entry_point_path = ""
                                {
                                    let entry_point = get_object_property_string(output.value_or_nil, "entryPoint")
                                    if entry_point != nil {
                                        entry_point_path = helpers::utf16_to_string(entry_point.value)
                                        entry_points = entry_points.appending(entry_point_path)
                                    }
                                }
                                {
                                    let bytes_1 = get_object_property_number(output.value_or_nil, "bytes")
                                    if bytes_1 != nil {
                                        {
                                            let inputs = get_object_property_object(output.value_or_nil, "inputs")
                                            if inputs != nil {
                                                let mutable children: MetafileArray = nil
                                                for input in inputs.properties {
                                                    {
                                                        let bytes_in_output = get_object_property_number(input.value_or_nil, "bytesInOutput")
                                                        if (bytes_in_output != nil) and (bytes_in_output.value > 0) {
                                                            children = children.appending(MetafileEntry { name: helpers::utf16_to_string(assert_as<&js_ast::EString>(input.key.data).value), size: (bytes_in_output.value as integer) })
                                                        }
                                                    }
                                                }
                                                sort::sort(children)
                                                entries = entries.appending(MetafileEntry { name: key, size: (bytes_1.value as integer), entries: children, entry_point: entry_point_path })
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                    sort::sort(entries)
                    struct ImportData {
                        imports: [string],
                    }
                    struct GraphData {
                        parent: string,
                        depth: uint32,
                    }
                    let mutable imports_for_path = ({string: ImportData})::new()
                    {
                        let inputs_1 = get_object_property_object(result, "inputs")
                        if inputs_1 != nil {
                            for prop in inputs_1.properties {
                                {
                                    let imports = get_object_property_array(prop.value_or_nil, "imports")
                                    if imports != nil {
                                        let mutable data: ImportData = ImportData {}
                                        for item in imports.items {
                                            {
                                                let path_1 = get_object_property_string(item, "path")
                                                if path_1 != nil {
                                                    data.imports = data.imports.appending(helpers::utf16_to_string(path_1.value))
                                                }
                                            }
                                        }
                                        imports_for_path[helpers::utf16_to_string(assert_as<&js_ast::EString>(prop.key.data).value)] = data
                                    }
                                }
                            }
                        }
                    }
                    let graph_for_entry_points = function(mutable worklist: [string]) -> {string: GraphData} {
                        if not opts.verbose {
                            return nil
                        }
                        let mutable graph_1 = ({string: GraphData})::new()
                        for entry_point_1 in worklist {
                            graph_1[entry_point_1] = GraphData {}
                        }
                        while worklist.length() > 0 {
                            let top = worklist[worklist.length() - 1]
                            worklist = worklist[..<worklist.length() - 1]
                            let child_depth = graph_1[top].depth + 1
                            for import_path in imports_for_path[top].imports {
                                let (mutable imported, ok_1) = graph_1[import_path]
                                if not ok_1 {
                                    imported.depth = math::MAX_UINT32
                                }
                                if imported.depth > child_depth {
                                    imported.depth = child_depth
                                    imported.parent = top
                                    graph_1[import_path] = imported
                                    worklist = worklist.appending(import_path)
                                }
                            }
                        }
                        return graph_1
                    }
                    let graph_for_all_entry_points = graph_for_entry_points(entry_points)
                    struct TableEntry {
                        first: string,
                        second: string,
                        third: string,
                        first_len: integer,
                        second_len: integer,
                        third_len: integer,
                        is_top_level: boolean,
                    }
                    let mutable table: [TableEntry] = nil
                    let mutable colors: logger::Colors = logger::Colors {}
                    if opts.color {
                        colors = logger::terminal_colors
                    }
                    for entry in entries {
                        let second = pretty_print_byte_count(entry.size)
                        let third = "100.0%"
                        table = table.appending(TableEntry { first: fmt::sprintf("%s%s%s", colors.bold, entry.name, colors.reset), first_len: utf8::rune_count_in_string(entry.name), second: fmt::sprintf("%s%s%s", colors.bold, second, colors.reset), second_len: second.length(), third: fmt::sprintf("%s%s%s", colors.bold, third, colors.reset), third_len: third.length(), is_top_level: true })
                        let mutable graph_2 = graph_for_all_entry_points
                        if entry.entry_point != "" {
                            graph_2 = graph_for_entry_points(([string]) { entry.entry_point })
                        }
                        for (j, child) in entry.entries {
                            let mutable indent = " ├ "
                            if (j + 1) == entry.entries.length() {
                                indent = " └ "
                            }
                            let percent = (100.0 * (child.size as float)) / (entry.size as float)
                            let first = indent + child.name
                            let second_1 = pretty_print_byte_count(child.size)
                            let third_1 = fmt::sprintf("%.1f%%", percent)
                            table = table.appending(TableEntry { first: first, first_len: utf8::rune_count_in_string(first), second: second_1, second_len: second_1.length(), third: third_1, third_len: third_1.length() })
                            if opts.verbose {
                                indent = " │ "
                                if (j + 1) == entry.entries.length() {
                                    indent = "   "
                                }
                                let mutable data_1 = graph_2[child.name]
                                let mutable depth = 0
                                while data_1.depth != 0 {
                                    table = table.appending(TableEntry { first: fmt::sprintf("%s%s%s └ %s%s", indent, colors.dim, strings::repeat(" ", depth), data_1.parent, colors.reset) })
                                    data_1 = graph_2[data_1.parent]
                                    depth += 3
                                }
                            }
                        }
                    }
                    let mutable max_first_len = 0
                    let mutable max_second_len = 0
                    let mutable max_third_len = 0
                    for entry_1 in table {
                        if max_first_len < entry_1.first_len {
                            max_first_len = entry_1.first_len
                        }
                        if max_second_len < entry_1.second_len {
                            max_second_len = entry_1.second_len
                        }
                        if max_third_len < entry_1.third_len {
                            max_third_len = entry_1.third_len
                        }
                    }
                    let sb = strings::Builder {}
                    for entry_2 in table {
                        let mutable prefix = "\n"
                        if not entry_2.is_top_level {
                            prefix = ""
                        }
                        if (entry_2.second == "") and (entry_2.third == "") {
                            sb.write_string(fmt::sprintf("%s  %s\n", prefix, entry_2.first))
                            continue
                        }
                        let second_2 = entry_2.second
                        let second_trimmed = strings::trim_right(second_2, " ")
                        let mutable line_char = " "
                        let mutable extra_space = 0
                        if opts.verbose {
                            line_char = "─"
                            extra_space = 1
                        }
                        sb.write_string(fmt::sprintf("%s  %s %s%s%s %s %s%s%s %s\n", prefix, entry_2.first, colors.dim, strings::repeat(line_char, (((extra_space + max_first_len) - entry_2.first_len) + max_second_len) - entry_2.second_len), colors.reset, second_trimmed, colors.dim, strings::repeat(line_char, (((extra_space + max_third_len) - entry_2.third_len) + second_2.length()) - second_trimmed.length()), colors.reset, entry_2.third))
                    }
                    return sb.string()
                }
            }
        }
    }
    return ""
}

type BuildSummary = {string: uint64}

// This saves just enough information to be able to compute a useful diff
// between two sets of output files. That way we don't need to hold both
// sets of output files in memory at once to compute a diff.
function summarize_output_files(output_files: [OutputFile]) -> BuildSummary {
    let mutable summary = ({string: uint64})::new()
    for output_file in output_files {
        let hash = xxhash::new()
        hash.write(output_file.contents)
        summary[output_file.path] = hash.sum64()
    }
    return summary
}

function strip_dir_prefix(path_1: string, prefix: string, allowed_slashes: string) -> (string, boolean) {
    if strings::has_prefix(path_1, prefix) {
        let path_len = path_1.length()
        let prefix_len = prefix.length()
        if prefix_len == 0 {
            return (path_1, true)
        }
        if path_len == prefix_len {
            return ("", true)
        }
        if strings::index_byte(allowed_slashes, prefix[prefix_len - 1]) >= 0 {
            return (path_1[prefix_len..], true)
        } else if strings::index_byte(allowed_slashes, path_1[prefix_len]) >= 0 {
            return (path_1[prefix_len + 1..], true)
        }
    }
    return ("", false)
}
