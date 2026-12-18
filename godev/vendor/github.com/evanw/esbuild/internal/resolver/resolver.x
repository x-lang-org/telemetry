module resolver

import errors
import fmt
import path
import sort
import strings
import sync
import syscall
import "github.com/evanw/esbuild/internal/ast"
import "github.com/evanw/esbuild/internal/cache"
import "github.com/evanw/esbuild/internal/compat"
import "github.com/evanw/esbuild/internal/config"
import "github.com/evanw/esbuild/internal/fs"
import "github.com/evanw/esbuild/internal/helpers"
import "github.com/evanw/esbuild/internal/js_ast"
import "github.com/evanw/esbuild/internal/logger"

let default_main_fields = ({config::Platform: [string]}) { config::PLATFORM_BROWSER: ([string]) { "browser", "module", "main" }, config::PLATFORM_NODE: ([string]) { "main", "module" }, config::PLATFORM_NEUTRAL: ([string])::with_length(0) }

// These are the main fields to use when the "main fields" setting is configured
// to something unusual, such as something without the "main" field.
let main_fields_for_failure = ([string]) { "main", "module" }

// Path resolution is a mess. One tricky issue is the "module" override for the
// "main" field in "package.json" files. Bundlers generally prefer "module" over
// "main" but that breaks packages that export a function in "main" for use with
// "require()", since resolving to "module" means an object will be returned. We
// attempt to handle this automatically by having import statements resolve to
// "module" but switch that out later for "main" if "require()" is used too.
export struct PathPair {
    export primary: logger::Path `json:"Primary" xml:"Primary,xdefault"`,
    export secondary: logger::Path `json:"Secondary" xml:"Secondary,xdefault"`,
}

function (pp: &PathPair).iter() -> [&logger::Path] {
    let mutable result = ([&logger::Path]) { &pp.primary, &pp.secondary }
    if not pp.has_secondary() {
        result = result[..<1]
    }
    return result
}

export function (pp: &PathPair).has_secondary() -> boolean {
    return pp.secondary.text != ""
}

export struct SideEffectsData {
    export source: &logger::Source `json:"Source" xml:"Source,xdefault"`,
    export plugin_name: string `json:"PluginName" xml:"PluginName,xdefault"`,
    export range: logger::Range `json:"Range" xml:"Range,xdefault"`,
    export is_side_effects_array_in_json: boolean `json:"IsSideEffectsArrayInJSON" xml:"IsSideEffectsArrayInJSON,xdefault"`,
}

export struct ResolveResult {
    export path_pair: PathPair `json:"PathPair" xml:"PathPair,xdefault"`,
    export plugin_data: any `json:"PluginData" xml:"PluginData,xdefault"`,
    export jsx_factory: [string] `json:"JSXFactory" xml:"JSXFactory,xdefault"`,
    export jsx_fragment: [string] `json:"JSXFragment" xml:"JSXFragment,xdefault"`,
    export jsx_import_source: string `json:"JSXImportSource" xml:"JSXImportSource,xdefault"`,
    export jsx: config::TSJSX `json:"JSX" xml:"JSX,xdefault"`,
    export different_case: &fs::DifferentCase `json:"DifferentCase" xml:"DifferentCase,xdefault"`,
    export primary_side_effects_data: &SideEffectsData `json:"PrimarySideEffectsData" xml:"PrimarySideEffectsData,xdefault"`,
    export ts_target: &config::TSTarget `json:"TSTarget" xml:"TSTarget,xdefault"`,
    export ts_always_strict: &config::TSAlwaysStrict `json:"TSAlwaysStrict" xml:"TSAlwaysStrict,xdefault"`,
    export module_type_data: js_ast::ModuleTypeData `json:"ModuleTypeData" xml:"ModuleTypeData,xdefault"`,
    export is_external: boolean `json:"IsExternal" xml:"IsExternal,xdefault"`,
    export use_define_for_class_fields_ts: config::MaybeBool `json:"UseDefineForClassFieldsTS" xml:"UseDefineForClassFieldsTS,xdefault"`,
    export unused_import_flags_ts: config::UnusedImportFlagsTS `json:"UnusedImportFlagsTS" xml:"UnusedImportFlagsTS,xdefault"`,
}

type SuggestionRange = uint8

const SUGGESTION_RANGE_FULL: SuggestionRange = 0
const SUGGESTION_RANGE_END: SuggestionRange = 1

export struct DebugMeta {
    notes: [logger::MsgData],
    suggestion_text: string,
    suggestion_message: string,
    suggestion_range: SuggestionRange,
    export modified_import_path: string `json:"ModifiedImportPath" xml:"ModifiedImportPath,xdefault"`,
}

export function (mutable dm: DebugMeta).log_error_msg(log: logger::Log, source: &logger::Source, r: logger::Range, text: string, suggestion: string, notes: [logger::MsgData]) {
    let tracker = logger::make_line_column_tracker(source)
    if (source != nil) and (dm.suggestion_message != "") {
        let mutable suggestion_range = r
        if dm.suggestion_range == SUGGESTION_RANGE_END {
            suggestion_range = logger::Range { loc: logger::Loc { start: r.end() - 1 } }
        }
        let mutable data = tracker.msg_data(suggestion_range, dm.suggestion_message)
        data.location.suggestion = dm.suggestion_text
        dm.notes = dm.notes.appending(data)
    }
    let mutable msg = logger::Msg { kind: logger::ERROR, data: tracker.msg_data(r, text), notes: dm.notes.extend(notes) }
    if (msg.data.location != nil) and (suggestion != "") {
        msg.data.location.suggestion = suggestion
    }
    log.add_msg(msg)
}

export struct Resolver {
    fs: fs::FS,
    log: logger::Log,
    caches: &cache::CacheSet,
    esm_conditions_default: {string: boolean},
    esm_conditions_import: {string: boolean},
    esm_conditions_require: {string: boolean},
    at_import_extension_order: [string],
    dir_cache: {string: &DirInfo},
    pnp_manifest_was_checked: boolean,
    pnp_manifest: &PnpData,
    options: config::Options,
    mutex: sync::Mutex,
}

struct ResolverQuery {
    export &Resolver,
    module_suffixes: [string],
    debug_meta: &DebugMeta,
    debug_logs: &DebugLogs,
    kind: ast::ImportKind,
}

export function new_resolver(fs_1: fs::FS, log: logger::Log, caches: &cache::CacheSet, options: config::Options) -> &Resolver {
    let mutable at_import_extension_order = ([string])::with_capacity(options.extension_order.length())
    for ext in options.extension_order {
        {
            let (loader, ok) = options.extension_to_loader[ext]
            if ok and (loader != config::LOADER_CSS) {
                continue
            }
        }
        at_import_extension_order = at_import_extension_order.appending(ext)
    }
    let mutable esm_conditions_default = ({string: boolean}) { "default": true }
    let mutable esm_conditions_import = ({string: boolean}) { "import": true }
    let mutable esm_conditions_require = ({string: boolean}) { "require": true }
    for condition in options.conditions {
        esm_conditions_default[condition] = true
    }
    when options.platform is {
        config::PLATFORM_BROWSER => {
            esm_conditions_default["browser"] = true
        }
        config::PLATFORM_NODE => {
            esm_conditions_default["node"] = true
        }
    }
    for (key, _) in esm_conditions_default {
        esm_conditions_import[key] = true
        esm_conditions_require[key] = true
    }
    fs_1.cwd()
    return &Resolver { fs: fs_1, log: log, options: options, caches: caches, dir_cache: ({string: &DirInfo})::new(), at_import_extension_order: at_import_extension_order, esm_conditions_default: esm_conditions_default, esm_conditions_import: esm_conditions_import, esm_conditions_require: esm_conditions_require }
}

export function (res: &Resolver).resolve(mutable source_dir: string, mutable import_path: string, kind: ast::ImportKind) -> (&ResolveResult, DebugMeta) {
    let mutable debug_meta: DebugMeta = DebugMeta {}
    let mutable r = ResolverQuery { Resolver: res, debug_meta: &debug_meta, kind: kind }
    if r.log.level <= logger::LEVEL_DEBUG {
        r.debug_logs = &DebugLogs { what: fmt::sprintf("Resolving import %q in directory %q of type %q", import_path, source_dir, kind.string_for_metafile()) }
    }
    if (r.options.package_aliases != nil) and is_package_path(import_path) {
        if r.debug_logs != nil {
            r.debug_logs.add_note("Checking for package alias matches")
        }
        let mutable longest_key = ""
        let mutable longest_value = ""
        for (key, value) in r.options.package_aliases {
            if (key.length() > longest_key.length()) and strings::has_prefix(import_path, key) and ((import_path.length() == key.length()) or (import_path[key.length()] == '/')) {
                longest_key = key
                longest_value = value
            }
        }
        if longest_key != "" {
            debug_meta.modified_import_path = longest_value
            {
                let tail = import_path[longest_key.length()..]
                if tail != "/" {
                    debug_meta.modified_import_path += tail
                }
            }
            if r.debug_logs != nil {
                r.debug_logs.add_note(fmt::sprintf("  Matched with alias from %q to %q", longest_key, longest_value))
                r.debug_logs.add_note(fmt::sprintf("  Modified import path from %q to %q", import_path, debug_meta.modified_import_path))
            }
            import_path = debug_meta.modified_import_path
            source_dir = r.fs.cwd()
            if r.debug_logs != nil {
                r.debug_logs.add_note(fmt::sprintf("  Changed resolve directory to %q", source_dir))
            }
        } else if r.debug_logs != nil {
            r.debug_logs.add_note("  Failed to find any package alias matches")
        }
    }
    {
        let is_explicitly_external = r.is_external(r.options.external_settings.pre_resolve, import_path, kind)
        if is_explicitly_external or ((kind == ast::IMPORT_URL) and strings::has_prefix(import_path, "#")) or strings::has_prefix(import_path, "http://") or strings::has_prefix(import_path, "https://") or strings::has_prefix(import_path, "//") {
            if r.debug_logs != nil {
                if is_explicitly_external {
                    r.debug_logs.add_note(fmt::sprintf("The path %q was marked as external by the user", import_path))
                } else {
                    r.debug_logs.add_note("Marking this path as implicitly external")
                }
            }
            r.flush_debug_logs(FLUSH_DUE_TO_SUCCESS)
            return (&ResolveResult { path_pair: PathPair { primary: logger::Path { text: import_path } }, is_external: true }, debug_meta)
        }
    }
    if r.options.external_packages and is_package_path(import_path) and not r.fs.is_abs(import_path) and not strings::has_prefix(import_path, "#") {
        if r.debug_logs != nil {
            r.debug_logs.add_note("Marking this path as external because it's a package path")
        }
        r.flush_debug_logs(FLUSH_DUE_TO_SUCCESS)
        return (&ResolveResult { path_pair: PathPair { primary: logger::Path { text: import_path } }, is_external: true }, debug_meta)
    }
    if (r.options.platform == config::PLATFORM_NODE) and built_in_node_modules[import_path] {
        if r.debug_logs != nil {
            r.debug_logs.add_note("Marking this path as implicitly external due to it being a node built-in")
        }
        r.flush_debug_logs(FLUSH_DUE_TO_SUCCESS)
        return (&ResolveResult { path_pair: PathPair { primary: logger::Path { text: import_path } }, is_external: true, primary_side_effects_data: &SideEffectsData {} }, debug_meta)
    }
    if (r.options.platform == config::PLATFORM_NODE) and strings::has_prefix(import_path, "node:") {
        if r.debug_logs != nil {
            r.debug_logs.add_note("Marking this path as implicitly external due to the \"node:\" prefix")
        }
        let mutable side_effects: &SideEffectsData = nil
        if built_in_node_modules[strings::trim_prefix(import_path, "node:")] {
            side_effects = &SideEffectsData {}
        }
        let convert_import_to_require = not r.options.output_format.keep_esm_import_export_syntax()
        let is_import = not convert_import_to_require and ((kind == ast::IMPORT_STMT) or (kind == ast::IMPORT_DYNAMIC))
        let is_require = (kind == ast::IMPORT_REQUIRE) or (kind == ast::IMPORT_REQUIRE_RESOLVE) or (convert_import_to_require and ((kind == ast::IMPORT_STMT) or (kind == ast::IMPORT_DYNAMIC)))
        if is_import and r.options.unsupported_js_features.has(compat::NODE_COLON_PREFIX_IMPORT) {
            if r.debug_logs != nil {
                r.debug_logs.add_note("Removing the \"node:\" prefix because the target environment doesn't support it with \"import\" statements")
            }
            import_path = import_path[5..]
        }
        if is_require and r.options.unsupported_js_features.has(compat::NODE_COLON_PREFIX_REQUIRE) {
            if r.debug_logs != nil {
                r.debug_logs.add_note("Removing the \"node:\" prefix because the target environment doesn't support it with \"require\" calls")
            }
            import_path = import_path[5..]
        }
        r.flush_debug_logs(FLUSH_DUE_TO_SUCCESS)
        return (&ResolveResult { path_pair: PathPair { primary: logger::Path { text: import_path } }, is_external: true, primary_side_effects_data: side_effects }, debug_meta)
    }
    {
        let (parsed, ok) = parse_data_url(import_path)
        if ok {
            if parsed.decode_mime_type() != MIME_TYPE_UNSUPPORTED {
                if r.debug_logs != nil {
                    r.debug_logs.add_note("Putting this path in the \"dataurl\" namespace")
                }
                r.flush_debug_logs(FLUSH_DUE_TO_SUCCESS)
                return (&ResolveResult { path_pair: PathPair { primary: logger::Path { text: import_path, namespace: "dataurl" } } }, debug_meta)
            }
            if r.debug_logs != nil {
                r.debug_logs.add_note("Marking this data URL as external")
            }
            r.flush_debug_logs(FLUSH_DUE_TO_SUCCESS)
            return (&ResolveResult { path_pair: PathPair { primary: logger::Path { text: import_path } }, is_external: true }, debug_meta)
        }
    }
    if source_dir == "" {
        if r.debug_logs != nil {
            r.debug_logs.add_note("Cannot resolve this path without a directory")
        }
        r.flush_debug_logs(FLUSH_DUE_TO_FAILURE)
        return (nil, debug_meta)
    }
    r.mutex.lock()
    defer r.mutex.unlock()
    let source_dir_info = r.load_module_suffixes_for_source_dir(source_dir)
    if not r.pnp_manifest_was_checked {
        r.pnp_manifest_was_checked = true
        {
            let mutable dir_info = r.dir_info_cached(r.fs.cwd())
            while dir_info != nil {
                {
                    let abs_path = dir_info.pnp_manifest_abs_path
                    if abs_path != "" {
                        if strings::has_suffix(abs_path, ".json") {
                            {
                                let (json, source) = r.extract_yarn_pn_p_data_from_json(abs_path, PNP_REPORT_ERRORS_ABOUT_MISSING_FILES)
                                if json.data != nil {
                                    r.pnp_manifest = compile_yarn_pn_p_data(abs_path, r.fs.dir(abs_path), json, source)
                                }
                            }
                        } else {
                            {
                                let (json_1, source_1) = r.try_to_extract_yarn_pn_p_data_from_js(abs_path, PNP_REPORT_ERRORS_ABOUT_MISSING_FILES)
                                if json_1.data != nil {
                                    r.pnp_manifest = compile_yarn_pn_p_data(abs_path, r.fs.dir(abs_path), json_1, source_1)
                                }
                            }
                        }
                        if (r.debug_logs != nil) and (r.pnp_manifest != nil) and (r.pnp_manifest.invalid_ignore_pattern_data != "") {
                            r.debug_logs.add_note("  Invalid Go regular expression for \"ignorePatternData\": " + r.pnp_manifest.invalid_ignore_pattern_data)
                        }
                        break
                    }
                }
                dir_info = dir_info.parent
            }
        }
    }
    let mutable result = r.resolve_without_symlinks(source_dir, source_dir_info, import_path)
    if result == nil {
        let suffix = strings::index_any(import_path, "?#")
        if suffix < 1 {
            r.flush_debug_logs(FLUSH_DUE_TO_FAILURE)
            return (nil, debug_meta)
        }
        if r.debug_logs != nil {
            r.debug_logs.add_note(fmt::sprintf("Retrying resolution after removing the suffix %q", import_path[suffix..]))
        }
        {
            let result2 = r.resolve_without_symlinks(source_dir, source_dir_info, import_path[..<suffix])
            if result2 == nil {
                r.flush_debug_logs(FLUSH_DUE_TO_FAILURE)
                return (nil, debug_meta)
            } else {
                result = result2
                result.path_pair.primary.ignored_suffix = import_path[suffix..]
                if result.path_pair.has_secondary() {
                    result.path_pair.secondary.ignored_suffix = import_path[suffix..]
                }
            }
        }
    }
    r.finalize_resolve(result)
    r.flush_debug_logs(FLUSH_DUE_TO_SUCCESS)
    return (result, debug_meta)
}

function (mutable r: &ResolverQuery).load_module_suffixes_for_source_dir(source_dir: string) -> &DirInfo {
    r.module_suffixes = default_module_suffixes
    let source_dir_info = r.dir_info_cached(source_dir)
    if source_dir_info != nil {
        {
            let ts_config = source_dir_info.enclosing_ts_config_json
            if ts_config != nil {
                {
                    let module_suffixes = ts_config.module_suffixes
                    if module_suffixes != nil {
                        if r.debug_logs != nil {
                            r.debug_logs.add_note(fmt::sprintf("Using \"moduleSuffixes\" value of [%s] from %q", helpers::string_array_to_quoted_comma_separated_string(module_suffixes), ts_config.abs_path))
                        }
                        r.module_suffixes = module_suffixes
                    }
                }
            }
        }
    }
    return source_dir_info
}

function (r: ResolverQuery).is_external(matchers: config::ExternalMatchers, path_1: string, kind: ast::ImportKind) -> boolean {
    if kind == ast::IMPORT_ENTRY_POINT {
        return false
    }
    {
        let (_, ok) = matchers.exact[path_1]
        if ok {
            return true
        }
    }
    for pattern in matchers.patterns {
        if r.debug_logs != nil {
            r.debug_logs.add_note(fmt::sprintf("Checking %q against the external pattern %q", path_1, pattern.prefix + "*" + pattern.suffix))
        }
        if (path_1.length() >= (pattern.prefix.length() + pattern.suffix.length())) and strings::has_prefix(path_1, pattern.prefix) and strings::has_suffix(path_1, pattern.suffix) {
            return true
        }
    }
    return false
}

// This tries to run "Resolve" on a package path as a relative path. If
// successful, the user just forgot a leading "./" in front of the path.
export function (res: &Resolver).probe_resolve_package_as_relative(source_dir: string, import_path: string, kind: ast::ImportKind) -> (&ResolveResult, DebugMeta) {
    let debug_meta: DebugMeta = DebugMeta {}
    let r = ResolverQuery { Resolver: res, debug_meta: &debug_meta, kind: kind }
    let abs_path = r.fs.join(source_dir, import_path)
    r.mutex.lock()
    defer r.mutex.unlock()
    r.load_module_suffixes_for_source_dir(source_dir)
    {
        let (pair, ok, diff_case) = r.load_as_file_or_directory(abs_path)
        if ok {
            let result = &ResolveResult { path_pair: pair, different_case: diff_case }
            r.finalize_resolve(result)
            r.flush_debug_logs(FLUSH_DUE_TO_SUCCESS)
            return (result, debug_meta)
        }
    }
    return (nil, debug_meta)
}

struct DebugLogs {
    what: string,
    indent: string,
    notes: [logger::MsgData],
}

function (mutable d: &DebugLogs).add_note(mutable text: string) {
    if d.indent != "" {
        text = d.indent + text
    }
    d.notes = d.notes.appending(logger::MsgData { text: text, disable_maximum_width: true })
}

function (mutable d: &DebugLogs).increase_indent() {
    d.indent += "  "
}

function (mutable d: &DebugLogs).decrease_indent() {
    d.indent = d.indent[2..]
}

type FlushMode = uint8

const FLUSH_DUE_TO_FAILURE: FlushMode = 0
const FLUSH_DUE_TO_SUCCESS: FlushMode = 1

function (r: ResolverQuery).flush_debug_logs(mode: FlushMode) {
    if r.debug_logs != nil {
        if mode == FLUSH_DUE_TO_FAILURE {
            r.log.add_id_with_notes(logger::MSG_ID_NONE, logger::DEBUG, nil, logger::Range {}, r.debug_logs.what, r.debug_logs.notes)
        } else if r.log.level <= logger::LEVEL_VERBOSE {
            r.log.add_id_with_notes(logger::MSG_ID_NONE, logger::VERBOSE, nil, logger::Range {}, r.debug_logs.what, r.debug_logs.notes)
        }
    }
}

function (r: ResolverQuery).finalize_resolve(mutable result: &ResolveResult) {
    if not result.is_external and r.is_external(r.options.external_settings.post_resolve, result.path_pair.primary.text, r.kind) {
        if r.debug_logs != nil {
            r.debug_logs.add_note(fmt::sprintf("The path %q was marked as external by the user", result.path_pair.primary.text))
        }
        result.is_external = true
        return
    }
    for path_1 in result.path_pair.iter() {
        if path_1.namespace == "file" {
            {
                let dir_info = r.dir_info_cached(r.fs.dir(path_1.text))
                if dir_info != nil {
                    let base = r.fs.base(path_1.text)
                    {
                        let pkg_json = dir_info.enclosing_package_json
                        if (pkg_json != nil) and (*path_1 == result.path_pair.primary) {
                            if pkg_json.side_effects_map != nil {
                                let mutable has_side_effects = false
                                let path_lookup = strings::replace_all(path_1.text, "\\", "/")
                                if pkg_json.side_effects_map[path_lookup] {
                                    has_side_effects = true
                                } else {
                                    for re in pkg_json.side_effects_regexps {
                                        if re.match_string(path_lookup) {
                                            has_side_effects = true
                                            break
                                        }
                                    }
                                }
                                if not has_side_effects {
                                    if r.debug_logs != nil {
                                        r.debug_logs.add_note(fmt::sprintf("Marking this file as having no side effects due to %q", pkg_json.source.key_path.text))
                                    }
                                    result.primary_side_effects_data = pkg_json.side_effects_data
                                }
                            }
                            result.module_type_data = pkg_json.module_type_data
                        }
                    }
                    if (path_1 == &result.path_pair.primary) and (dir_info.enclosing_ts_config_json != nil) {
                        if helpers::is_inside_node_modules(result.path_pair.primary.text) {
                            if r.debug_logs != nil {
                                r.debug_logs.add_note(fmt::sprintf("Ignoring %q because %q is inside \"node_modules\"", dir_info.enclosing_ts_config_json.abs_path, result.path_pair.primary.text))
                            }
                        } else {
                            result.jsx_factory = dir_info.enclosing_ts_config_json.jsx_factory
                            result.jsx_fragment = dir_info.enclosing_ts_config_json.jsx_fragment_factory
                            result.jsx = dir_info.enclosing_ts_config_json.jsx
                            result.jsx_import_source = dir_info.enclosing_ts_config_json.jsx_import_source
                            result.use_define_for_class_fields_ts = dir_info.enclosing_ts_config_json.use_define_for_class_fields
                            result.unused_import_flags_ts = config::unused_import_flags_from_tsconfig_values(dir_info.enclosing_ts_config_json.preserve_imports_not_used_as_values, dir_info.enclosing_ts_config_json.preserve_value_imports)
                            result.ts_target = dir_info.enclosing_ts_config_json.ts_target
                            result.ts_always_strict = dir_info.enclosing_ts_config_json.ts_always_strict_or_strict()
                            if r.debug_logs != nil {
                                r.debug_logs.add_note(fmt::sprintf("This import is under the effect of %q", dir_info.enclosing_ts_config_json.abs_path))
                                if result.jsx_factory != nil {
                                    r.debug_logs.add_note(fmt::sprintf("\"jsxFactory\" is %q due to %q", strings::join(result.jsx_factory, "."), dir_info.enclosing_ts_config_json.abs_path))
                                }
                                if result.jsx_fragment != nil {
                                    r.debug_logs.add_note(fmt::sprintf("\"jsxFragment\" is %q due to %q", strings::join(result.jsx_fragment, "."), dir_info.enclosing_ts_config_json.abs_path))
                                }
                            }
                        }
                    }
                    if not r.options.preserve_symlinks {
                        {
                            let (entry, _) = dir_info.entries.get(base)
                            if entry != nil {
                                {
                                    let symlink = entry.symlink(r.fs)
                                    if symlink != "" {
                                        if r.debug_logs != nil {
                                            r.debug_logs.add_note(fmt::sprintf("Resolved symlink %q to %q", path_1.text, symlink))
                                        }
                                        path_1.text = symlink
                                    } else if dir_info.abs_real_path != "" {
                                        let symlink_1 = r.fs.join(dir_info.abs_real_path, base)
                                        if r.debug_logs != nil {
                                            r.debug_logs.add_note(fmt::sprintf("Resolved symlink %q to %q", path_1.text, symlink_1))
                                        }
                                        path_1.text = symlink_1
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
    if r.debug_logs != nil {
        r.debug_logs.add_note(fmt::sprintf("Primary path is %q in namespace %q", result.path_pair.primary.text, result.path_pair.primary.namespace))
        if result.path_pair.has_secondary() {
            r.debug_logs.add_note(fmt::sprintf("Secondary path is %q in namespace %q", result.path_pair.secondary.text, result.path_pair.secondary.namespace))
        }
    }
}

function (r: ResolverQuery).resolve_without_symlinks(source_dir: string, mutable source_dir_info: &DirInfo, mutable import_path: string) -> &ResolveResult {
    let mutable result: ResolveResult = ResolveResult {}
    if strings::has_prefix(import_path, "/") or r.fs.is_abs(import_path) {
        if r.debug_logs != nil {
            r.debug_logs.add_note(fmt::sprintf("The import %q is being treated as an absolute path", import_path))
        }
        if (source_dir_info != nil) and (source_dir_info.enclosing_ts_config_json != nil) and (source_dir_info.enclosing_ts_config_json.paths != nil) {
            {
                let (mutable absolute, ok, diff_case) = r.match_ts_config_paths(source_dir_info.enclosing_ts_config_json, import_path)
                if ok {
                    return &ResolveResult { path_pair: absolute, different_case: diff_case }
                }
            }
        }
        {
            let (mutable absolute_1, ok_1, diff_case_1) = r.load_as_file_or_directory(import_path)
            if ok_1 {
                return &ResolveResult { path_pair: absolute_1, different_case: diff_case_1 }
            } else {
                return nil
            }
        }
    }
    let is_package_path_1 = is_package_path(import_path)
    let mutable check_relative = not is_package_path_1 or (r.kind == ast::IMPORT_URL) or (r.kind == ast::IMPORT_AT)
    let mutable check_package = is_package_path_1
    if check_relative {
        let abs_path = r.fs.join(source_dir, import_path)
        if r.is_external(r.options.external_settings.post_resolve, abs_path, r.kind) {
            if r.debug_logs != nil {
                r.debug_logs.add_note(fmt::sprintf("The path %q was marked as external by the user", abs_path))
            }
            return &ResolveResult { path_pair: PathPair { primary: logger::Path { text: abs_path, namespace: "file" } }, is_external: true }
        }
        {
            let import_dir_info = r.dir_info_cached(r.fs.dir(abs_path))
            if import_dir_info != nil {
                {
                    let (remapped, ok_2) = r.check_browser_map(import_dir_info, abs_path, ABSOLUTE_PATH_KIND)
                    if ok_2 {
                        if remapped == nil {
                            return &ResolveResult { path_pair: PathPair { primary: logger::Path { text: abs_path, namespace: "file", flags: logger::PATH_DISABLED } } }
                        }
                        {
                            let (remapped_result, ok_3, diff_case_2) = r.resolve_without_remapping(import_dir_info.enclosing_browser_scope, *remapped)
                            if ok_3 {
                                result = ResolveResult { path_pair: remapped_result, different_case: diff_case_2 }
                                check_relative = false
                                check_package = false
                            }
                        }
                    }
                }
            }
        }
        if check_relative {
            {
                let (mutable absolute_2, ok_4, diff_case_3) = r.load_as_file_or_directory(abs_path)
                if ok_4 {
                    check_package = false
                    result = ResolveResult { path_pair: absolute_2, different_case: diff_case_3 }
                } else if not check_package {
                    return nil
                }
            }
        }
    }
    if check_package {
        if source_dir_info == nil {
            return nil
        }
        {
            let (remapped_1, ok_5) = r.check_browser_map(source_dir_info, import_path, PACKAGE_PATH_KIND)
            if ok_5 {
                if remapped_1 == nil {
                    {
                        let (mutable absolute_3, ok_6, diff_case_4) = r.load_node_modules(import_path, source_dir_info, false)
                        if ok_6 {
                            absolute_3.primary = logger::Path { text: absolute_3.primary.text, namespace: "file", flags: logger::PATH_DISABLED }
                            if absolute_3.has_secondary() {
                                absolute_3.secondary = logger::Path { text: absolute_3.secondary.text, namespace: "file", flags: logger::PATH_DISABLED }
                            }
                            return &ResolveResult { path_pair: absolute_3, different_case: diff_case_4 }
                        } else {
                            return &ResolveResult { path_pair: PathPair { primary: logger::Path { text: import_path, flags: logger::PATH_DISABLED } }, different_case: diff_case_4 }
                        }
                    }
                }
                import_path = *remapped_1
                source_dir_info = source_dir_info.enclosing_browser_scope
            }
        }
        {
            let (mutable absolute_4, ok_7, diff_case_5) = r.resolve_without_remapping(source_dir_info, import_path)
            if ok_7 {
                result = ResolveResult { path_pair: absolute_4, different_case: diff_case_5 }
            } else {
                return nil
            }
        }
    }
    return &result
}

function (r: ResolverQuery).resolve_without_remapping(source_dir_info: &DirInfo, import_path: string) -> (PathPair, boolean, &fs::DifferentCase) {
    if is_package_path(import_path) {
        return r.load_node_modules(import_path, source_dir_info, false)
    } else {
        return r.load_as_file_or_directory(r.fs.join(source_dir_info.abs_path, import_path))
    }
}

export function pretty_path(fs_1: fs::FS, mutable path_1: logger::Path) -> string {
    if path_1.namespace == "file" {
        {
            let (rel, ok) = fs_1.rel(fs_1.cwd(), path_1.text)
            if ok {
                path_1.text = rel
            }
        }
        path_1.text = strings::replace_all(path_1.text, "\\", "/")
    } else if path_1.namespace != "" {
        path_1.text = fmt::sprintf("%s:%s", path_1.namespace, path_1.text)
    }
    if path_1.is_disabled() {
        path_1.text = "(disabled):" + path_1.text
    }
    return path_1.text + path_1.ignored_suffix
}

struct DirInfo {
    parent: &DirInfo,
    enclosing_browser_scope: &DirInfo,
    abs_path: string,
    pnp_manifest_abs_path: string,
    entries: fs::DirEntries,
    package_json: &PackageJSON,
    enclosing_package_json: &PackageJSON,
    enclosing_ts_config_json: &TSConfigJSON,
    abs_real_path: string,
    is_node_modules: boolean,
    has_node_modules: boolean,
}

function (mutable r: ResolverQuery).dir_info_cached(path_1: string) -> &DirInfo {
    let (mutable cached, ok) = r.dir_cache[path_1]
    if not ok {
        cached = r.dir_info_uncached(path_1)
        r.dir_cache[path_1] = cached
    }
    if r.debug_logs != nil {
        if cached == nil {
            r.debug_logs.add_note(fmt::sprintf("Failed to read directory %q", path_1))
        } else {
            let count = cached.entries.peek_entry_count()
            let mutable entries = "entries"
            if count == 1 {
                entries = "entry"
            }
            r.debug_logs.add_note(fmt::sprintf("Read %d %s for directory %q", count, entries, path_1))
        }
    }
    return cached
}

let err_parse_error_import_cycle = errors::new("(import cycle)")

let err_parse_error_already_logged = errors::new("(error already logged)")

// This may return "parseErrorAlreadyLogged" in which case there was a syntax
// error, but it's already been reported. No further errors should be logged.
//
// Nested calls may also return "parseErrorImportCycle". In that case the
// caller is responsible for logging an appropriate error message.
function (r: ResolverQuery).parse_ts_config(file: string, mutable visited: {string: boolean}) -> (&TSConfigJSON, Error) {
    if visited[file] {
        return (nil, err_parse_error_import_cycle)
    }
    let is_extends = visited.length() != 0
    visited[file] = true
    let (contents, mutable err, original_error) = r.caches.fs_cache.read_file(r.fs, file)
    if (r.debug_logs != nil) and (original_error != nil) {
        r.debug_logs.add_note(fmt::sprintf("Failed to read file %q: %s", file, original_error.error()))
    }
    if err != nil {
        return (nil, err)
    }
    if r.debug_logs != nil {
        r.debug_logs.add_note(fmt::sprintf("The file %q exists", file))
    }
    let key_path = logger::Path { text: file, namespace: "file" }
    let source = logger::Source { key_path: key_path, pretty_path: pretty_path(r.fs, key_path), contents: contents }
    let tracker = logger::make_line_column_tracker(&source)
    let file_dir = r.fs.dir(file)
    let mutable result_4 = parse_ts_config_json(r.log, source, &r.caches.json_cache, function(mutable extends_: string, extends_range: logger::Range) -> &TSConfigJSON {
        let maybe_finish_our_search = function(base: &TSConfigJSON, err_1: Error, extends_file: string) -> (&TSConfigJSON, boolean) {
            if err_1 == nil {
                return (base, true)
            }
            if err_1 == syscall::ENOENT {
                return (nil, false)
            }
            if err_1 == err_parse_error_import_cycle {
                r.log.add_id(logger::MSG_ID_TSCONFIG_JSON_CYCLE, logger::WARNING, &tracker, extends_range, fmt::sprintf("Base config file %q forms cycle", extends_))
            } else if err_1 != err_parse_error_already_logged {
                r.log.add_error(&tracker, extends_range, fmt::sprintf("Cannot read file %q: %s", pretty_path(r.fs, logger::Path { text: extends_file, namespace: "file" }), err_1.error()))
            }
            return (nil, true)
        }
        if is_package_path(extends_) {
            let mutable pnp_data = r.pnp_manifest
            if pnp_data == nil {
                let mutable current = file_dir
                loop {
                    {
                        let (_, _, ok) = fs::parse_yarn_pn_p_virtual_path(current)
                        if not ok {
                            let mutable abs_path = r.fs.join(current, ".pnp.data.json")
                            {
                                let (json, source_1) = r.extract_yarn_pn_p_data_from_json(abs_path, PNP_IGNORE_ERRORS_ABOUT_MISSING_FILES)
                                if json.data != nil {
                                    pnp_data = compile_yarn_pn_p_data(abs_path, current, json, source_1)
                                    break
                                }
                            }
                            abs_path = r.fs.join(current, ".pnp.cjs")
                            {
                                let (json_1, source_2) = r.try_to_extract_yarn_pn_p_data_from_js(abs_path, PNP_IGNORE_ERRORS_ABOUT_MISSING_FILES)
                                if json_1.data != nil {
                                    pnp_data = compile_yarn_pn_p_data(abs_path, current, json_1, source_2)
                                    break
                                }
                            }
                            abs_path = r.fs.join(current, ".pnp.js")
                            {
                                let (json_2, source_3) = r.try_to_extract_yarn_pn_p_data_from_js(abs_path, PNP_IGNORE_ERRORS_ABOUT_MISSING_FILES)
                                if json_2.data != nil {
                                    pnp_data = compile_yarn_pn_p_data(abs_path, current, json_2, source_3)
                                    break
                                }
                            }
                        }
                    }
                    let next = r.fs.dir(current)
                    if current == next {
                        break
                    }
                    current = next
                }
            }
            if pnp_data != nil {
                {
                    let result = r.resolve_to_unqualified(extends_, file_dir, pnp_data)
                    if result.status == PNP_ERROR_GENERIC {
                        if r.debug_logs != nil {
                            r.debug_logs.add_note("The Yarn PnP path resolution algorithm returned an error")
                        }
                        jump 'pnp_error
                    } else if result.status == PNP_SUCCESS {
                        extends_ = r.fs.join(result.pkg_dir_path, result.pkg_subpath)
                    }
                }
            }
        }
        if is_package_path(extends_) and not r.fs.is_abs(extends_) {
            let (esm_package_name, esm_package_subpath, esm_ok) = esm_parse_package_name(extends_)
            if (r.debug_logs != nil) and esm_ok {
                r.debug_logs.add_note(fmt::sprintf("Parsed tsconfig package name %q and package subpath %q", esm_package_name, esm_package_subpath))
            }
            let mutable current_1 = file_dir
            loop {
                if r.fs.base(current_1) != "node_modules" {
                    let pkg_dir = r.fs.join(current_1, "node_modules", esm_package_name)
                    let pj_file = r.fs.join(pkg_dir, "package.json")
                    {
                        let (_, mutable err_2, original_error_1) = r.fs.read_file(pj_file)
                        if err_2 == nil {
                            {
                                let package_json = r.parse_package_json(pkg_dir)
                                if (package_json != nil) and (package_json.exports_map != nil) {
                                    if r.debug_logs != nil {
                                        r.debug_logs.add_note(fmt::sprintf("Looking for %q in \"exports\" map in %q", esm_package_subpath, package_json.source.key_path.text))
                                        r.debug_logs.increase_indent()
                                        defer r.debug_logs.decrease_indent()
                                    }
                                    let conditions = r.esm_conditions_require
                                    let (mutable resolved_path, mutable status, mutable debug) = r.esm_package_exports_resolve("/", esm_package_subpath, package_json.exports_map.root, conditions)
                                    (resolved_path, status, debug) = r.esm_handle_post_conditions(resolved_path, status, debug)
                                    if (status == PJ_STATUS_EXACT) or (status == PJ_STATUS_EXACT_ENDS_WITH_STAR) {
                                        let file_to_check = r.fs.join(pkg_dir, resolved_path)
                                        let (mutable base_1, mutable err_3) = r.parse_ts_config(file_to_check, visited)
                                        {
                                            let (result_1, should_return) = maybe_finish_our_search(base_1, err_3, file_to_check)
                                            if should_return {
                                                return result_1
                                            }
                                        }
                                    }
                                }
                            }
                        } else if (r.debug_logs != nil) and (original_error_1 != nil) {
                            r.debug_logs.add_note(fmt::sprintf("Failed to read file %q: %s", pj_file, original_error_1.error()))
                        }
                    }
                    let join = r.fs.join(current_1, "node_modules", extends_)
                    let files_to_check = ([string]) { r.fs.join(join, "tsconfig.json"), join, join + ".json" }
                    for file_to_check_1 in files_to_check {
                        let (mutable base_2, mutable err_4) = r.parse_ts_config(file_to_check_1, visited)
                        if (err_4 != nil) and (err_4 != syscall::ENOENT) {
                            {
                                let (entries, _, dir_err) = r.fs.read_directory(r.fs.dir(file_to_check_1))
                                if dir_err == nil {
                                    {
                                        let (entry, _) = entries.get(r.fs.base(file_to_check_1))
                                        if (entry != nil) and (entry.kind(r.fs) == fs::DIR_ENTRY) {
                                            continue
                                        }
                                    }
                                }
                            }
                        }
                        {
                            let (result_2, should_return_1) = maybe_finish_our_search(base_2, err_4, file_to_check_1)
                            if should_return_1 {
                                return result_2
                            }
                        }
                    }
                }
                let next_1 = r.fs.dir(current_1)
                if current_1 == next_1 {
                    break
                }
                current_1 = next_1
            }
        } else {
            let mutable extends_file_1 = extends_
            if (extends_file_1 == ".") or (extends_file_1 == "..") {
                extends_file_1 += "/tsconfig.json"
            }
            if not r.fs.is_abs(extends_file_1) {
                extends_file_1 = r.fs.join(file_dir, extends_file_1)
            }
            let (mutable base_3, mutable err_5) = r.parse_ts_config(extends_file_1, visited)
            if (err_5 != nil) and not strings::has_suffix(extends_file_1, ".json") {
                {
                    let (entries_1, _, dir_err_1) = r.fs.read_directory(r.fs.dir(extends_file_1))
                    if dir_err_1 == nil {
                        let extends_base = r.fs.base(extends_file_1)
                        {
                            let (entry_1, _) = entries_1.get(extends_base)
                            if (entry_1 == nil) or (entry_1.kind(r.fs) != fs::FILE_ENTRY) {
                                {
                                    let (entry_2, _) = entries_1.get(extends_base + ".json")
                                    if (entry_2 != nil) and (entry_2.kind(r.fs) == fs::FILE_ENTRY) {
                                        (base_3, err_5) = r.parse_ts_config(extends_file_1 + ".json", visited)
                                    }
                                }
                            }
                        }
                    }
                }
            }
            {
                let (result_3, should_return_2) = maybe_finish_our_search(base_3, err_5, extends_file_1)
                if should_return_2 {
                    return result_3
                }
            }
        }
        label 'pnp_error:
        if not helpers::is_inside_node_modules(file) {
            r.log.add_id(logger::MSG_ID_TSCONFIG_JSON_MISSING, logger::WARNING, &tracker, extends_range, fmt::sprintf("Cannot find base config file %q", extends_))
        }
        return nil
    })
    if result_4 == nil {
        return (nil, err_parse_error_already_logged)
    }
    if (result_4.base_url != nil) and not r.fs.is_abs(*result_4.base_url) {
        *result_4.base_url = r.fs.join(file_dir, *result_4.base_url)
    }
    if (result_4.paths != nil) and not r.fs.is_abs(result_4.base_url_for_paths) {
        result_4.base_url_for_paths = r.fs.join(file_dir, result_4.base_url_for_paths)
    }
    if not is_extends and (result_4.paths != nil) and (result_4.base_url == nil) {
        let tracker_1: &logger::LineColumnTracker = nil
        for (key, paths) in result_4.paths.map {
            let mutable end = 0
            for path_1 in paths {
                if is_valid_ts_config_path_no_base_url_pattern(path_1.text, r.log, &result_4.paths.source, &tracker_1, path_1.loc) {
                    paths[end] = path_1
                    end += 1
                }
            }
            if end < paths.length() {
                result_4.paths.map[key] = paths[..<end]
            }
        }
    }
    return (result_4, nil)
}

function (r: ResolverQuery).dir_info_uncached(path_1: string) -> &DirInfo {
    let mutable parent_info: &DirInfo = nil
    let parent_dir = r.fs.dir(path_1)
    if parent_dir != path_1 {
        parent_info = r.dir_info_cached(parent_dir)
        if parent_info == nil {
            return nil
        }
    }
    let (mutable entries, mutable err, original_error) = r.fs.read_directory(path_1)
    if (err == syscall::EACCES) or (err == syscall::EPERM) {
        entries = fs::make_empty_dir_entries(path_1)
        err = nil
    }
    if (r.debug_logs != nil) and (original_error != nil) {
        r.debug_logs.add_note(fmt::sprintf("Failed to read directory %q: %s", path_1, original_error.error()))
    }
    if err != nil {
        if (err != syscall::ENOENT) and (err != syscall::ENOTDIR) {
            r.log.add_error(nil, logger::Range {}, fmt::sprintf("Cannot read directory %q: %s", pretty_path(r.fs, logger::Path { text: path_1, namespace: "file" }), err.error()))
        }
        return nil
    }
    let mutable info = &DirInfo { abs_path: path_1, parent: parent_info, entries: entries }
    let base = r.fs.base(path_1)
    if base == "node_modules" {
        info.is_node_modules = true
    } else {
        {
            let (entry, _) = entries.get("node_modules")
            if entry != nil {
                info.has_node_modules = entry.kind(r.fs) == fs::DIR_ENTRY
            }
        }
    }
    if parent_info != nil {
        info.enclosing_package_json = parent_info.enclosing_package_json
        info.enclosing_browser_scope = parent_info.enclosing_browser_scope
        info.enclosing_ts_config_json = parent_info.enclosing_ts_config_json
        if not r.options.preserve_symlinks {
            {
                let (entry_1, _) = parent_info.entries.get(base)
                if entry_1 != nil {
                    {
                        let symlink = entry_1.symlink(r.fs)
                        if symlink != "" {
                            if r.debug_logs != nil {
                                r.debug_logs.add_note(fmt::sprintf("Resolved symlink %q to %q", path_1, symlink))
                            }
                            info.abs_real_path = symlink
                        } else if parent_info.abs_real_path != "" {
                            let symlink_1 = r.fs.join(parent_info.abs_real_path, base)
                            if r.debug_logs != nil {
                                r.debug_logs.add_note(fmt::sprintf("Resolved symlink %q to %q", path_1, symlink_1))
                            }
                            info.abs_real_path = symlink_1
                        }
                    }
                }
            }
        }
    }
    {
        let (entry_2, _) = entries.get("package.json")
        if (entry_2 != nil) and (entry_2.kind(r.fs) == fs::FILE_ENTRY) {
            info.package_json = r.parse_package_json(path_1)
            if info.package_json != nil {
                info.enclosing_package_json = info.package_json
                if info.package_json.browser_map != nil {
                    info.enclosing_browser_scope = info
                }
            }
        }
    }
    {
        let mutable ts_config_path: string = ""
        {
            let force_ts_config = r.options.ts_config_override
            if force_ts_config == "" {
                {
                    let (entry_3, _) = entries.get("tsconfig.json")
                    if (entry_3 != nil) and (entry_3.kind(r.fs) == fs::FILE_ENTRY) {
                        ts_config_path = r.fs.join(path_1, "tsconfig.json")
                    } else {
                        {
                            let (entry_4, _) = entries.get("jsconfig.json")
                            if (entry_4 != nil) and (entry_4.kind(r.fs) == fs::FILE_ENTRY) {
                                ts_config_path = r.fs.join(path_1, "jsconfig.json")
                            }
                        }
                    }
                }
            } else if parent_info == nil {
                ts_config_path = force_ts_config
            }
        }
        if ts_config_path != "" {
            let mutable err_1: Error = nil
            (info.enclosing_ts_config_json, err_1) = r.parse_ts_config(ts_config_path, ({string: boolean})::new())
            if err_1 != nil {
                if err_1 == syscall::ENOENT {
                    r.log.add_error(nil, logger::Range {}, fmt::sprintf("Cannot find tsconfig file %q", pretty_path(r.fs, logger::Path { text: ts_config_path, namespace: "file" })))
                } else if err_1 != err_parse_error_already_logged {
                    r.log.add_id(logger::MSG_ID_TSCONFIG_JSON_MISSING, logger::DEBUG, nil, logger::Range {}, fmt::sprintf("Cannot read file %q: %s", pretty_path(r.fs, logger::Path { text: ts_config_path, namespace: "file" }), err_1.error()))
                }
            }
        }
    }
    if r.pnp_manifest == nil {
        {
            let (_, _, ok) = fs::parse_yarn_pn_p_virtual_path(path_1)
            if not ok {
                {
                    let (pnp, _) = entries.get(".pnp.data.json")
                    if (pnp != nil) and (pnp.kind(r.fs) == fs::FILE_ENTRY) {
                        info.pnp_manifest_abs_path = r.fs.join(path_1, ".pnp.data.json")
                    } else {
                        {
                            let (pnp_1, _) = entries.get(".pnp.cjs")
                            if (pnp_1 != nil) and (pnp_1.kind(r.fs) == fs::FILE_ENTRY) {
                                info.pnp_manifest_abs_path = r.fs.join(path_1, ".pnp.cjs")
                            } else {
                                {
                                    let (pnp_2, _) = entries.get(".pnp.js")
                                    if (pnp_2 != nil) and (pnp_2.kind(r.fs) == fs::FILE_ENTRY) {
                                        info.pnp_manifest_abs_path = r.fs.join(path_1, ".pnp.js")
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
    return info
}

// From: https://devblogs.microsoft.com/typescript/announcing-typescript-4-7-beta/#resolution-customization-with-modulesuffixes
// Note that the empty string "" in moduleSuffixes is necessary for TypeScript to
// also look-up ./foo.ts. In a sense, the default value for moduleSuffixes is [""].
let default_module_suffixes = ([string]) { "" }

let rewritten_file_extensions = ({string: [string]}) { ".js": ([string]) { ".ts", ".tsx" }, ".jsx": ([string]) { ".ts", ".tsx" }, ".mjs": ([string]) { ".mts" }, ".cjs": ([string]) { ".cts" } }

let ts_extensions_to_remove = ({string: boolean}) { ".mjs": true, ".mts": true, ".cjs": true, ".cts": true, ".ts": true, ".js": true, ".tsx": true, ".jsx": true, ".json": true }

function (r: ResolverQuery).load_as_file(path_1: string, extension_order: [string]) -> (string, boolean, &fs::DifferentCase) {
    if r.debug_logs != nil {
        r.debug_logs.add_note(fmt::sprintf("Attempting to load %q as a file", path_1))
        r.debug_logs.increase_indent()
        defer r.debug_logs.decrease_indent()
    }
    let dir_path = r.fs.dir(path_1)
    let (entries, err, original_error) = r.fs.read_directory(dir_path)
    if (r.debug_logs != nil) and (original_error != nil) {
        r.debug_logs.add_note(fmt::sprintf("Failed to read directory %q: %s", dir_path, original_error.error()))
    }
    if err != nil {
        if err != syscall::ENOENT {
            r.log.add_error(nil, logger::Range {}, fmt::sprintf("Cannot read directory %q: %s", pretty_path(r.fs, logger::Path { text: dir_path, namespace: "file" }), err.error()))
        }
        return ("", false, nil)
    }
    let try_file = function(base: string) -> (string, boolean, &fs::DifferentCase) {
        for suffix in r.module_suffixes {
            let mutable base_with_suffix = base
            if suffix != "" {
                {
                    let last_dot = strings::last_index_byte(base, '.')
                    if (last_dot != -1) and ts_extensions_to_remove[base[last_dot..]] {
                        base_with_suffix = base[..<last_dot]
                        suffix += base[last_dot..]
                    }
                }
                base_with_suffix += suffix
            }
            if r.debug_logs != nil {
                r.debug_logs.add_note(fmt::sprintf("Checking for file %q", base_with_suffix))
            }
            {
                let (entry, diff_case) = entries.get(base_with_suffix)
                if (entry != nil) and (entry.kind(r.fs) == fs::FILE_ENTRY) {
                    if r.debug_logs != nil {
                        r.debug_logs.add_note(fmt::sprintf("Found file %q", base_with_suffix))
                    }
                    return (r.fs.join(dir_path, base_with_suffix), true, diff_case)
                }
            }
        }
        return ("", false, nil)
    }
    let base_1 = r.fs.base(path_1)
    {
        let (absolute, ok, diff_case_1) = try_file(base_1)
        if ok {
            return (absolute, ok, diff_case_1)
        }
    }
    for ext in extension_order {
        {
            let (absolute_1, ok_1, diff_case_2) = try_file(base_1 + ext)
            if ok_1 {
                return (absolute_1, ok_1, diff_case_2)
            }
        }
    }
    for (old, exts) in rewritten_file_extensions {
        if not strings::has_suffix(base_1, old) {
            continue
        }
        let last_dot_1 = strings::last_index_byte(base_1, '.')
        for ext_1 in exts {
            {
                let (absolute_2, ok_2, diff_case_3) = try_file(base_1[..<last_dot_1] + ext_1)
                if ok_2 {
                    return (absolute_2, ok_2, diff_case_3)
                }
            }
        }
        break
    }
    if r.debug_logs != nil {
        r.debug_logs.add_note(fmt::sprintf("Failed to find file %q", base_1))
    }
    return ("", false, nil)
}

function (r: ResolverQuery).load_as_index(dir_info: &DirInfo, extension_order: [string]) -> (PathPair, boolean, &fs::DifferentCase) {
    for ext in extension_order {
        let base = "index" + ext
        {
            let (entry, diff_case) = dir_info.entries.get(base)
            if (entry != nil) and (entry.kind(r.fs) == fs::FILE_ENTRY) {
                if r.debug_logs != nil {
                    r.debug_logs.add_note(fmt::sprintf("Found file %q", r.fs.join(dir_info.abs_path, base)))
                }
                return (PathPair { primary: logger::Path { text: r.fs.join(dir_info.abs_path, base), namespace: "file" } }, true, diff_case)
            }
        }
        if r.debug_logs != nil {
            r.debug_logs.add_note(fmt::sprintf("Failed to find file %q", r.fs.join(dir_info.abs_path, base)))
        }
    }
    return (PathPair {}, false, nil)
}

function (r: ResolverQuery).load_as_index_with_browser_remapping(dir_info: &DirInfo, path_1: string, extension_order: [string]) -> (PathPair, boolean, &fs::DifferentCase) {
    let abs_path = r.fs.join(path_1, "index")
    {
        let (remapped, ok) = r.check_browser_map(dir_info, abs_path, ABSOLUTE_PATH_KIND)
        if ok {
            if remapped == nil {
                return (PathPair { primary: logger::Path { text: abs_path, namespace: "file", flags: logger::PATH_DISABLED } }, true, nil)
            }
            let remapped_abs = r.fs.join(path_1, *remapped)
            let (absolute, ok_1, diff_case) = r.load_as_file(remapped_abs, extension_order)
            if ok_1 {
                return (PathPair { primary: logger::Path { text: absolute, namespace: "file" } }, true, diff_case)
            }
            {
                let field_dir_info = r.dir_info_cached(remapped_abs)
                if field_dir_info != nil {
                    {
                        let (absolute_1, ok_2, _) = r.load_as_index(field_dir_info, extension_order)
                        if ok_2 {
                            return (absolute_1, true, nil)
                        }
                    }
                }
            }
            return (PathPair {}, false, nil)
        }
    }
    return r.load_as_index(dir_info, extension_order)
}

function get_property(json: js_ast::Expr, name: string) -> (js_ast::Expr, logger::Loc, boolean) {
    {
        let (obj, ok) = try_as<&js_ast::EObject>(json.data)
        if ok {
            for prop in obj.properties {
                {
                    let (key, ok_1) = try_as<&js_ast::EString>(prop.key.data)
                    if ok_1 and (key.value != nil) and (key.value.length() == name.length()) and (helpers::utf16_to_string(key.value) == name) {
                        return (prop.value_or_nil, prop.key.loc, true)
                    }
                }
            }
        }
    }
    return (js_ast::Expr {}, logger::Loc {}, false)
}

function get_string(json: js_ast::Expr) -> (string, boolean) {
    {
        let (value, ok) = try_as<&js_ast::EString>(json.data)
        if ok {
            return (helpers::utf16_to_string(value.value), true)
        }
    }
    return ("", false)
}

function get_bool(json: js_ast::Expr) -> (boolean, boolean) {
    {
        let (value, ok) = try_as<&js_ast::EBoolean>(json.data)
        if ok {
            return (value.value, true)
        }
    }
    return (false, false)
}

function (r: ResolverQuery).load_as_file_or_directory(path_1: string) -> (PathPair, boolean, &fs::DifferentCase) {
    let mutable extension_order = r.options.extension_order
    if (r.kind == ast::IMPORT_AT) or (r.kind == ast::IMPORT_AT_CONDITIONAL) {
        extension_order = r.at_import_extension_order
    }
    let (absolute, ok, diff_case) = r.load_as_file(path_1, extension_order)
    if ok {
        return (PathPair { primary: logger::Path { text: absolute, namespace: "file" } }, true, diff_case)
    }
    if r.debug_logs != nil {
        r.debug_logs.add_note(fmt::sprintf("Attempting to load %q as a directory", path_1))
        r.debug_logs.increase_indent()
        defer r.debug_logs.decrease_indent()
    }
    let dir_info = r.dir_info_cached(path_1)
    if dir_info == nil {
        return (PathPair {}, false, nil)
    }
    {
        let (absolute_1, ok_1, diff_case_1) = r.load_as_main_field(dir_info, path_1, extension_order)
        if ok_1 {
            return (absolute_1, true, diff_case_1)
        }
    }
    {
        let (absolute_2, ok_2, diff_case_2) = r.load_as_index_with_browser_remapping(dir_info, path_1, extension_order)
        if ok_2 {
            return (absolute_2, true, diff_case_2)
        }
    }
    return (PathPair {}, false, nil)
}

function (mutable r: ResolverQuery).load_as_main_field(dir_info: &DirInfo, path_1: string, extension_order: [string]) -> (PathPair, boolean, &fs::DifferentCase) {
    if dir_info.package_json == nil {
        return (PathPair {}, false, nil)
    }
    let main_field_values = dir_info.package_json.main_fields
    let mutable main_field_keys = r.options.main_fields
    let mutable auto_main = false
    if main_field_keys == nil {
        main_field_keys = default_main_fields[r.options.platform]
        auto_main = true
    }
    let load_main_field = function(field_rel_path: string, field: string) -> (PathPair, boolean, &fs::DifferentCase) {
        if r.debug_logs != nil {
            r.debug_logs.add_note(fmt::sprintf("Found main field %q with path %q", field, field_rel_path))
            r.debug_logs.increase_indent()
            defer r.debug_logs.decrease_indent()
        }
        let mutable field_abs_path = r.fs.join(path_1, field_rel_path)
        {
            let (remapped, ok) = r.check_browser_map(dir_info, field_abs_path, ABSOLUTE_PATH_KIND)
            if ok {
                if remapped == nil {
                    return (PathPair { primary: logger::Path { text: field_abs_path, namespace: "file", flags: logger::PATH_DISABLED } }, true, nil)
                }
                field_abs_path = r.fs.join(path_1, *remapped)
            }
        }
        let (absolute, ok_1, diff_case) = r.load_as_file(field_abs_path, extension_order)
        if ok_1 {
            return (PathPair { primary: logger::Path { text: absolute, namespace: "file" } }, true, diff_case)
        }
        {
            let field_dir_info = r.dir_info_cached(field_abs_path)
            if field_dir_info != nil {
                {
                    let (absolute_1, ok_2, _) = r.load_as_index_with_browser_remapping(field_dir_info, field_abs_path, extension_order)
                    if ok_2 {
                        return (absolute_1, true, nil)
                    }
                }
            }
        }
        return (PathPair {}, false, nil)
    }
    if r.debug_logs != nil {
        r.debug_logs.add_note(fmt::sprintf("Searching for main fields in %q", dir_info.package_json.source.key_path.text))
        r.debug_logs.increase_indent()
        defer r.debug_logs.decrease_indent()
    }
    let mutable found_something = false
    for key in main_field_keys {
        let (value, mutable ok_3) = main_field_values[key]
        if not ok_3 {
            if r.debug_logs != nil {
                r.debug_logs.add_note(fmt::sprintf("Did not find main field %q", key))
            }
            continue
        }
        found_something = true
        let (absolute_2, _tmp, diff_case_1) = load_main_field(value.rel_path, key)
        ok_3 = _tmp
        if not ok_3 {
            continue
        }
        if auto_main and (key == "module") {
            let mutable absolute_main: PathPair = PathPair {}
            let mutable ok_main: boolean = false
            let mutable diff_case_main: &fs::DifferentCase = nil
            {
                let (main, mutable ok_4) = main_field_values["main"]
                if ok_4 {
                    {
                        let (absolute_3, mutable ok_5, diff_case_2) = load_main_field(main.rel_path, "main")
                        if ok_5 {
                            absolute_main = absolute_3
                            ok_main = true
                            diff_case_main = diff_case_2
                        }
                    }
                } else {
                    {
                        let (absolute_4, mutable ok_6, diff_case_3) = r.load_as_index_with_browser_remapping(dir_info, path_1, extension_order)
                        if ok_6 {
                            absolute_main = absolute_4
                            ok_main = true
                            diff_case_main = diff_case_3
                        }
                    }
                }
            }
            if ok_main {
                if r.kind != ast::IMPORT_REQUIRE {
                    if r.debug_logs != nil {
                        r.debug_logs.add_note(fmt::sprintf("Resolved to %q using the \"module\" field in %q", absolute_2.primary.text, dir_info.package_json.source.key_path.text))
                        r.debug_logs.add_note(fmt::sprintf("The fallback path in case of \"require\" is %q", absolute_main.primary.text))
                    }
                    return (PathPair { primary: absolute_2.primary, secondary: absolute_main.primary }, true, diff_case_1)
                } else {
                    if r.debug_logs != nil {
                        r.debug_logs.add_note(fmt::sprintf("Resolved to %q because of \"require\"", absolute_main.primary.text))
                    }
                    return (absolute_main, true, diff_case_main)
                }
            }
        }
        if r.debug_logs != nil {
            r.debug_logs.add_note(fmt::sprintf("Resolved to %q using the %q field in %q", absolute_2.primary.text, key, dir_info.package_json.source.key_path.text))
        }
        return (absolute_2, true, diff_case_1)
    }
    if not found_something {
        for field_1 in main_fields_for_failure {
            {
                let (main_1, mutable ok_7) = main_field_values[field_1]
                if ok_7 {
                    let tracker = logger::make_line_column_tracker(&dir_info.package_json.source)
                    let key_range = dir_info.package_json.source.range_of_string(main_1.key_loc)
                    if (main_field_keys.length() == 0) and (r.options.platform == config::PLATFORM_NEUTRAL) {
                        r.debug_meta.notes = r.debug_meta.notes.appending(tracker.msg_data(key_range, fmt::sprintf("The %q field here was ignored. Main fields must be configured explicitly when using the \"neutral\" platform.", field_1)))
                    } else {
                        r.debug_meta.notes = r.debug_meta.notes.appending(tracker.msg_data(key_range, fmt::sprintf("The %q field here was ignored because the list of main fields to use is currently set to [%s].", field_1, helpers::string_array_to_quoted_comma_separated_string(main_field_keys))))
                    }
                    break
                }
            }
        }
    }
    return (PathPair {}, false, nil)
}

function has_case_insensitive_suffix(s: string, suffix: string) -> boolean {
    return (s.length() >= suffix.length()) and strings::equal_fold(s[s.length() - suffix.length()..], suffix)
}

// This closely follows the behavior of "tryLoadModuleUsingPaths()" in the
// official TypeScript compiler
function (r: ResolverQuery).match_ts_config_paths(ts_config_json: &TSConfigJSON, path_1: string) -> (PathPair, boolean, &fs::DifferentCase) {
    if r.debug_logs != nil {
        r.debug_logs.add_note(fmt::sprintf("Matching %q against \"paths\" in %q", path_1, ts_config_json.abs_path))
        r.debug_logs.increase_indent()
        defer r.debug_logs.decrease_indent()
    }
    let mutable abs_base_url = ts_config_json.base_url_for_paths
    if ts_config_json.base_url != nil {
        abs_base_url = *ts_config_json.base_url
    }
    if r.debug_logs != nil {
        r.debug_logs.add_note(fmt::sprintf("Using %q as \"baseURL\"", abs_base_url))
    }
    for (key, original_paths) in ts_config_json.paths.map {
        if key == path_1 {
            if r.debug_logs != nil {
                r.debug_logs.add_note(fmt::sprintf("Found an exact match for %q in \"paths\"", key))
            }
            for original_path in original_paths {
                if has_case_insensitive_suffix(original_path.text, ".d.ts") {
                    if r.debug_logs != nil {
                        r.debug_logs.add_note(fmt::sprintf("Ignoring substitution %q because it ends in \".d.ts\"", original_path.text))
                    }
                    continue
                }
                let mutable absolute_original_path = original_path.text
                if not r.fs.is_abs(absolute_original_path) {
                    absolute_original_path = r.fs.join(abs_base_url, absolute_original_path)
                }
                {
                    let (absolute, ok, diff_case) = r.load_as_file_or_directory(absolute_original_path)
                    if ok {
                        return (absolute, true, diff_case)
                    }
                }
            }
            return (PathPair {}, false, nil)
        }
    }
    struct Match {
        prefix: string,
        suffix: string,
        original_paths: [TSConfigPath],
    }
    let mutable longest_match_prefix_length = -1
    let mutable longest_match_suffix_length = -1
    let mutable longest_match: Match = Match {}
    for (key_1, original_paths_1) in ts_config_json.paths.map {
        {
            let star_index = strings::index_byte(key_1, '*')
            if star_index != -1 {
                let (prefix, suffix) = (key_1[..<star_index], key_1[star_index + 1..])
                if strings::has_prefix(path_1, prefix) and strings::has_suffix(path_1, suffix) and ((prefix.length() > longest_match_prefix_length) or ((prefix.length() == longest_match_prefix_length) and (suffix.length() > longest_match_suffix_length))) {
                    longest_match_prefix_length = prefix.length()
                    longest_match_suffix_length = suffix.length()
                    longest_match = Match { prefix: prefix, suffix: suffix, original_paths: original_paths_1 }
                }
            }
        }
    }
    if longest_match_prefix_length != -1 {
        if r.debug_logs != nil {
            r.debug_logs.add_note(fmt::sprintf("Found a fuzzy match for %q in \"paths\"", longest_match.prefix + "*" + longest_match.suffix))
        }
        for original_path_1 in longest_match.original_paths {
            let matched_text = path_1[longest_match.prefix.length()..<path_1.length() - longest_match.suffix.length()]
            let original_path_2 = strings::replace(original_path_1.text, "*", matched_text, 1)
            if has_case_insensitive_suffix(original_path_2, ".d.ts") {
                if r.debug_logs != nil {
                    r.debug_logs.add_note(fmt::sprintf("Ignoring substitution %q because it ends in \".d.ts\"", original_path_2))
                }
                continue
            }
            let mutable absolute_original_path_1 = original_path_2
            if not r.fs.is_abs(original_path_2) {
                absolute_original_path_1 = r.fs.join(abs_base_url, original_path_2)
            }
            {
                let (absolute_1, ok_1, diff_case_1) = r.load_as_file_or_directory(absolute_original_path_1)
                if ok_1 {
                    return (absolute_1, true, diff_case_1)
                }
            }
        }
    }
    return (PathPair {}, false, nil)
}

function (mutable r: ResolverQuery).load_package_imports(import_path: string, dir_info_package_json: &DirInfo) -> (PathPair, boolean, &fs::DifferentCase) {
    let package_json = dir_info_package_json.package_json
    if r.debug_logs != nil {
        r.debug_logs.add_note(fmt::sprintf("Looking for %q in \"imports\" map in %q", import_path, package_json.source.key_path.text))
        r.debug_logs.increase_indent()
        defer r.debug_logs.decrease_indent()
    }
    if (import_path == "#") or strings::has_prefix(import_path, "#/") {
        if r.debug_logs != nil {
            r.debug_logs.add_note(fmt::sprintf("The path %q must not equal \"#\" and must not start with \"#/\".", import_path))
        }
        let tracker = logger::make_line_column_tracker(&package_json.source)
        r.debug_meta.notes = r.debug_meta.notes.appending(tracker.msg_data(package_json.imports_map.root.first_token, fmt::sprintf("This \"imports\" map was ignored because the module specifier %q is invalid:", import_path)))
        return (PathPair {}, false, nil)
    }
    let mutable conditions = r.esm_conditions_default
    when r.kind is {
        ast::IMPORT_STMT | ast::IMPORT_DYNAMIC => {
            conditions = r.esm_conditions_import
        }
        ast::IMPORT_REQUIRE | ast::IMPORT_REQUIRE_RESOLVE => {
            conditions = r.esm_conditions_require
        }
    }
    let (mutable resolved_path, mutable status, mutable debug) = r.esm_package_imports_resolve(import_path, package_json.imports_map.root, conditions)
    (resolved_path, status, debug) = r.esm_handle_post_conditions(resolved_path, status, debug)
    if status == PJ_STATUS_PACKAGE_RESOLVE {
        let (absolute, ok, diff_case) = r.load_node_modules(resolved_path, dir_info_package_json, true)
        if not ok {
            let tracker_1 = logger::make_line_column_tracker(&package_json.source)
            r.debug_meta.notes = ([logger::MsgData]) { tracker_1.msg_data(debug.token, fmt::sprintf("The remapped path %q could not be resolved:", resolved_path)) }.extend(r.debug_meta.notes)
        }
        return (absolute, ok, diff_case)
    }
    return r.finalize_imports_exports_result(dir_info_package_json.abs_path, conditions, *package_json.imports_map, package_json, resolved_path, status, debug, "", "", "")
}

function (r: ResolverQuery).esm_resolve_algorithm(esm_package_name: string, esm_package_subpath: string, package_json: &PackageJSON, abs_pkg_path: string, abs_path: string) -> (PathPair, boolean, &fs::DifferentCase) {
    if r.debug_logs != nil {
        r.debug_logs.add_note(fmt::sprintf("Looking for %q in \"exports\" map in %q", esm_package_subpath, package_json.source.key_path.text))
        r.debug_logs.increase_indent()
        defer r.debug_logs.decrease_indent()
    }
    let mutable conditions = r.esm_conditions_default
    when r.kind is {
        ast::IMPORT_STMT | ast::IMPORT_DYNAMIC => {
            conditions = r.esm_conditions_import
        }
        ast::IMPORT_REQUIRE | ast::IMPORT_REQUIRE_RESOLVE => {
            conditions = r.esm_conditions_require
        }
        ast::IMPORT_ENTRY_POINT => {
            conditions = r.esm_conditions_import
        }
    }
    let (mutable resolved_path, mutable status, mutable debug) = r.esm_package_exports_resolve("/", esm_package_subpath, package_json.exports_map.root, conditions)
    (resolved_path, status, debug) = r.esm_handle_post_conditions(resolved_path, status, debug)
    return r.finalize_imports_exports_result(abs_pkg_path, conditions, *package_json.exports_map, package_json, resolved_path, status, debug, esm_package_name, esm_package_subpath, abs_path)
}

function (mutable r: ResolverQuery).load_node_modules(import_path: string, mutable dir_info: &DirInfo, forbid_imports: boolean) -> (PathPair, boolean, &fs::DifferentCase) {
    if r.debug_logs != nil {
        r.debug_logs.add_note(fmt::sprintf("Searching for %q in \"node_modules\" directories starting from %q", import_path, dir_info.abs_path))
        r.debug_logs.increase_indent()
        defer r.debug_logs.decrease_indent()
    }
    if dir_info.enclosing_ts_config_json != nil {
        if dir_info.enclosing_ts_config_json.paths != nil {
            {
                let (absolute, ok, diff_case) = r.match_ts_config_paths(dir_info.enclosing_ts_config_json, import_path)
                if ok {
                    return (absolute, true, diff_case)
                }
            }
        }
        if dir_info.enclosing_ts_config_json.base_url != nil {
            let base_path = r.fs.join(*dir_info.enclosing_ts_config_json.base_url, import_path)
            {
                let (absolute_1, ok_1, diff_case_1) = r.load_as_file_or_directory(base_path)
                if ok_1 {
                    return (absolute_1, true, diff_case_1)
                }
            }
        }
    }
    let mutable dir_info_package_json = dir_info
    while (dir_info_package_json != nil) and (dir_info_package_json.package_json == nil) {
        dir_info_package_json = dir_info_package_json.parent
    }
    if (dir_info_package_json != nil) and strings::has_prefix(import_path, "#") and not forbid_imports and (dir_info_package_json.package_json.imports_map != nil) {
        return r.load_package_imports(import_path, dir_info_package_json)
    }
    if r.pnp_manifest != nil {
        {
            let result = r.resolve_to_unqualified(import_path, dir_info.abs_path, r.pnp_manifest)
            if result.status.is_error() {
                if r.debug_logs != nil {
                    r.debug_logs.add_note("The Yarn PnP path resolution algorithm returned an error")
                }
                when result.status is {
                    PNP_ERROR_DEPENDENCY_NOT_FOUND => {
                        r.debug_meta.notes = ([logger::MsgData]) { r.pnp_manifest.tracker.msg_data(result.error_range, fmt::sprintf("The Yarn Plug'n'Play manifest forbids importing %q here because it's not listed as a dependency of this package:", result.error_ident)) }
                    }
                    PNP_ERROR_UNFULFILLED_PEER_DEPENDENCY => {
                        r.debug_meta.notes = ([logger::MsgData]) { r.pnp_manifest.tracker.msg_data(result.error_range, fmt::sprintf("The Yarn Plug'n'Play manifest says this package has a peer dependency on %q, but the package %q has not been installed:", result.error_ident, result.error_ident)) }
                    }
                }
                return (PathPair {}, false, nil)
            } else if result.status == PNP_SUCCESS {
                let abs_path = r.fs.join(result.pkg_dir_path, result.pkg_subpath)
                {
                    let pkg_dir_info = r.dir_info_cached(result.pkg_dir_path)
                    if pkg_dir_info != nil {
                        {
                            let package_json = pkg_dir_info.package_json
                            if (package_json != nil) and (package_json.exports_map != nil) {
                                return r.esm_resolve_algorithm(result.pkg_ident, "." + result.pkg_subpath, package_json, pkg_dir_info.abs_path, abs_path)
                            }
                        }
                        {
                            let (remapped, ok_2) = r.check_browser_map(pkg_dir_info, abs_path, ABSOLUTE_PATH_KIND)
                            if ok_2 {
                                if remapped == nil {
                                    return (PathPair { primary: logger::Path { text: abs_path, namespace: "file", flags: logger::PATH_DISABLED } }, true, nil)
                                }
                                {
                                    let (remapped_result, ok_3, diff_case_2) = r.resolve_without_remapping(pkg_dir_info.enclosing_browser_scope, *remapped)
                                    if ok_3 {
                                        return (remapped_result, true, diff_case_2)
                                    }
                                }
                            }
                        }
                        {
                            let (absolute_2, ok_4, diff_case_3) = r.load_as_file_or_directory(abs_path)
                            if ok_4 {
                                return (absolute_2, true, diff_case_3)
                            }
                        }
                    }
                }
                if r.debug_logs != nil {
                    r.debug_logs.add_note(fmt::sprintf("Failed to resolve %q to a file", abs_path))
                }
                return (PathPair {}, false, nil)
            }
        }
    }
    let (esm_package_name, esm_package_subpath, esm_ok) = esm_parse_package_name(import_path)
    if (r.debug_logs != nil) and esm_ok {
        r.debug_logs.add_note(fmt::sprintf("Parsed package name %q and package subpath %q", esm_package_name, esm_package_subpath))
    }
    if dir_info_package_json != nil {
        {
            let package_json_1 = dir_info_package_json.package_json
            if (package_json_1.name == esm_package_name) and (package_json_1.exports_map != nil) {
                return r.esm_resolve_algorithm(esm_package_name, esm_package_subpath, package_json_1, dir_info_package_json.abs_path, r.fs.join(dir_info_package_json.abs_path, esm_package_subpath))
            }
        }
    }
    let try_to_resolve_package = function(abs_dir: string) -> (PathPair, boolean, &fs::DifferentCase, boolean) {
        let abs_path_1 = r.fs.join(abs_dir, import_path)
        if r.debug_logs != nil {
            r.debug_logs.add_note(fmt::sprintf("Checking for a package in the directory %q", abs_path_1))
        }
        if esm_ok {
            let abs_pkg_path = r.fs.join(abs_dir, esm_package_name)
            {
                let pkg_dir_info_1 = r.dir_info_cached(abs_pkg_path)
                if pkg_dir_info_1 != nil {
                    {
                        let package_json_2 = pkg_dir_info_1.package_json
                        if (package_json_2 != nil) and (package_json_2.exports_map != nil) {
                            let (absolute_3, ok_5, diff_case_4) = r.esm_resolve_algorithm(esm_package_name, esm_package_subpath, package_json_2, abs_pkg_path, abs_path_1)
                            return (absolute_3, ok_5, diff_case_4, true)
                        }
                    }
                    {
                        let (remapped_1, ok_6) = r.check_browser_map(pkg_dir_info_1, abs_path_1, ABSOLUTE_PATH_KIND)
                        if ok_6 {
                            if remapped_1 == nil {
                                return (PathPair { primary: logger::Path { text: abs_path_1, namespace: "file", flags: logger::PATH_DISABLED } }, true, nil, true)
                            }
                            {
                                let (remapped_result_1, ok_7, diff_case_5) = r.resolve_without_remapping(pkg_dir_info_1.enclosing_browser_scope, *remapped_1)
                                if ok_7 {
                                    return (remapped_result_1, true, diff_case_5, true)
                                }
                            }
                        }
                    }
                }
            }
        }
        {
            let (absolute_4, ok_8, diff_case_6) = r.load_as_file_or_directory(abs_path_1)
            if ok_8 {
                return (absolute_4, true, diff_case_6, true)
            }
        }
        return (PathPair {}, false, nil, false)
    }
    loop {
        if dir_info.has_node_modules {
            {
                let (absolute_5, ok_9, diff_case_7, should_stop) = try_to_resolve_package(r.fs.join(dir_info.abs_path, "node_modules"))
                if should_stop {
                    return (absolute_5, ok_9, diff_case_7)
                }
            }
        }
        dir_info = dir_info.parent
        if dir_info == nil {
            break
        }
    }
    for abs_dir_1 in r.options.abs_node_paths {
        {
            let (absolute_6, ok_10, diff_case_8, should_stop_1) = try_to_resolve_package(abs_dir_1)
            if should_stop_1 {
                return (absolute_6, ok_10, diff_case_8)
            }
        }
    }
    return (PathPair {}, false, nil)
}

function (mutable r: ResolverQuery).finalize_imports_exports_result(abs_dir_path: string, conditions: {string: boolean}, import_export_map: PjMap, package_json: &PackageJSON, mutable resolved_path: string, mutable status: PjStatus, debug: PjDebug, esm_package_name: string, esm_package_subpath: string, abs_import_path: string) -> (PathPair, boolean, &fs::DifferentCase) {
    let mutable missing_suffix = ""
    if ((status == PJ_STATUS_EXACT) or (status == PJ_STATUS_EXACT_ENDS_WITH_STAR) or (status == PJ_STATUS_INEXACT)) and strings::has_prefix(resolved_path, "/") {
        let abs_resolved_path = r.fs.join(abs_dir_path, resolved_path)
        when status is {
            PJ_STATUS_EXACT | PJ_STATUS_EXACT_ENDS_WITH_STAR => {
                if r.debug_logs != nil {
                    r.debug_logs.add_note(fmt::sprintf("The resolved path %q is exact", abs_resolved_path))
                }
                let resolved_dir_info = r.dir_info_cached(r.fs.dir(abs_resolved_path))
                let base = r.fs.base(abs_resolved_path)
                let mutable extension_order = r.options.extension_order
                if (r.kind == ast::IMPORT_AT) or (r.kind == ast::IMPORT_AT_CONDITIONAL) {
                    extension_order = r.at_import_extension_order
                }
                if resolved_dir_info == nil {
                    status = PJ_STATUS_MODULE_NOT_FOUND
                } else {
                    {
                        let (entry, diff_case) = resolved_dir_info.entries.get(base)
                        if entry == nil {
                            let ends_with_star = status == PJ_STATUS_EXACT_ENDS_WITH_STAR
                            status = PJ_STATUS_MODULE_NOT_FOUND
                            if ends_with_star {
                                for ext in extension_order {
                                    {
                                        let (entry_1, _) = resolved_dir_info.entries.get(base + ext)
                                        if entry_1 != nil {
                                            if r.debug_logs != nil {
                                                r.debug_logs.add_note(fmt::sprintf("The import %q is missing the extension %q", path::join(esm_package_name, esm_package_subpath), ext))
                                            }
                                            status = PJ_STATUS_MODULE_NOT_FOUND_MISSING_EXTENSION
                                            missing_suffix = ext
                                            break
                                        }
                                    }
                                }
                            }
                        } else {
                            {
                                let kind = entry.kind(r.fs)
                                if kind == fs::DIR_ENTRY {
                                    if r.debug_logs != nil {
                                        r.debug_logs.add_note(fmt::sprintf("The path %q is a directory, which is not allowed", abs_resolved_path))
                                    }
                                    let ends_with_star_1 = status == PJ_STATUS_EXACT_ENDS_WITH_STAR
                                    status = PJ_STATUS_UNSUPPORTED_DIRECTORY_IMPORT
                                    if ends_with_star_1 {
                                        {
                                            let resolved_dir_info_1 = r.dir_info_cached(abs_resolved_path)
                                            if resolved_dir_info_1 != nil {
                                                for ext_1 in extension_order {
                                                    let base_1 = "index" + ext_1
                                                    {
                                                        let (entry_2, _) = resolved_dir_info_1.entries.get(base_1)
                                                        if (entry_2 != nil) and (entry_2.kind(r.fs) == fs::FILE_ENTRY) {
                                                            status = PJ_STATUS_UNSUPPORTED_DIRECTORY_IMPORT_MISSING_INDEX
                                                            missing_suffix = "/" + base_1
                                                            if r.debug_logs != nil {
                                                                r.debug_logs.add_note(fmt::sprintf("The import %q is missing the suffix %q", path::join(esm_package_name, esm_package_subpath), missing_suffix))
                                                            }
                                                            break
                                                        }
                                                    }
                                                }
                                            }
                                        }
                                    }
                                } else if kind != fs::FILE_ENTRY {
                                    status = PJ_STATUS_MODULE_NOT_FOUND
                                } else {
                                    if r.debug_logs != nil {
                                        r.debug_logs.add_note(fmt::sprintf("Resolved to %q", abs_resolved_path))
                                    }
                                    return (PathPair { primary: logger::Path { text: abs_resolved_path, namespace: "file" } }, true, diff_case)
                                }
                            }
                        }
                    }
                }
            }
            PJ_STATUS_INEXACT => {
                if r.debug_logs != nil {
                    r.debug_logs.add_note(fmt::sprintf("The resolved path %q is inexact", abs_resolved_path))
                }
                {
                    let (absolute, ok, diff_case_1) = r.load_as_file_or_directory(abs_resolved_path)
                    if ok {
                        return (absolute, true, diff_case_1)
                    }
                }
                status = PJ_STATUS_MODULE_NOT_FOUND
            }
        }
    }
    if strings::has_prefix(resolved_path, "/") {
        resolved_path = "." + resolved_path
    }
    let tracker = logger::make_line_column_tracker(&package_json.source)
    when status is {
        PJ_STATUS_INVALID_MODULE_SPECIFIER => {
            r.debug_meta.notes = ([logger::MsgData]) { tracker.msg_data(debug.token, fmt::sprintf("The module specifier %q is invalid%s:", resolved_path, debug.invalid_because)) }
        }
        PJ_STATUS_INVALID_PACKAGE_CONFIGURATION => {
            r.debug_meta.notes = ([logger::MsgData]) { tracker.msg_data(debug.token, "The package configuration has an invalid value here:") }
        }
        PJ_STATUS_INVALID_PACKAGE_TARGET => {
            let mutable why = fmt::sprintf("The package target %q is invalid%s:", resolved_path, debug.invalid_because)
            if resolved_path == "" {
                why = "The package configuration has an invalid value here:"
            }
            r.debug_meta.notes = ([logger::MsgData]) { tracker.msg_data(debug.token, why) }
        }
        PJ_STATUS_PACKAGE_PATH_NOT_EXPORTED => {
            r.debug_meta.notes = ([logger::MsgData]) { tracker.msg_data(debug.token, fmt::sprintf("The path %q is not exported by package %q:", esm_package_subpath, esm_package_name)) }
            {
                let (absolute_1, ok_1, _) = r.load_as_file_or_directory(abs_import_path)
                if ok_1 and (absolute_1.primary.namespace == "file") {
                    {
                        let (rel_path, ok_2) = r.fs.rel(abs_dir_path, absolute_1.primary.text)
                        if ok_2 {
                            let query = "." + path::join("/", strings::replace_all(rel_path, "\\", "/"))
                            {
                                let (ok_3, subpath, token) = r.esm_package_exports_reverse_resolve(query, import_export_map.root, conditions)
                                if ok_3 {
                                    r.debug_meta.notes = r.debug_meta.notes.appending(tracker.msg_data(token, fmt::sprintf("The file %q is exported at path %q:", query, subpath)))
                                    let actual_import_path = path::join(esm_package_name, subpath)
                                    r.debug_meta.suggestion_text = (helpers::quote_for_json(actual_import_path, false) as string)
                                    r.debug_meta.suggestion_message = fmt::sprintf("Import from %q to get the file %q:", actual_import_path, pretty_path(r.fs, absolute_1.primary))
                                }
                            }
                        }
                    }
                }
            }
        }
        PJ_STATUS_PACKAGE_IMPORT_NOT_DEFINED => {
            r.debug_meta.notes = ([logger::MsgData]) { tracker.msg_data(debug.token, fmt::sprintf("The package import %q is not defined in this \"imports\" map:", resolved_path)) }
        }
        PJ_STATUS_MODULE_NOT_FOUND | PJ_STATUS_MODULE_NOT_FOUND_MISSING_EXTENSION => {
            r.debug_meta.notes = ([logger::MsgData]) { tracker.msg_data(debug.token, fmt::sprintf("The module %q was not found on the file system:", resolved_path)) }
            if status == PJ_STATUS_MODULE_NOT_FOUND_MISSING_EXTENSION {
                let actual_import_path_1 = path::join(esm_package_name, esm_package_subpath + missing_suffix)
                r.debug_meta.suggestion_range = SUGGESTION_RANGE_END
                r.debug_meta.suggestion_text = missing_suffix
                r.debug_meta.suggestion_message = fmt::sprintf("Import from %q to get the file %q:", actual_import_path_1, pretty_path(r.fs, logger::Path { text: r.fs.join(abs_dir_path, resolved_path + missing_suffix), namespace: "file" }))
            }
        }
        PJ_STATUS_UNSUPPORTED_DIRECTORY_IMPORT | PJ_STATUS_UNSUPPORTED_DIRECTORY_IMPORT_MISSING_INDEX => {
            r.debug_meta.notes = ([logger::MsgData]) { tracker.msg_data(debug.token, fmt::sprintf("Importing the directory %q is forbidden by this package:", resolved_path)), tracker.msg_data(package_json.source.range_of_string(import_export_map.property_key_loc), fmt::sprintf("The presence of %q here makes importing a directory forbidden:", import_export_map.property_key)) }
            if status == PJ_STATUS_UNSUPPORTED_DIRECTORY_IMPORT_MISSING_INDEX {
                let actual_import_path_2 = path::join(esm_package_name, esm_package_subpath + missing_suffix)
                r.debug_meta.suggestion_range = SUGGESTION_RANGE_END
                r.debug_meta.suggestion_text = missing_suffix
                r.debug_meta.suggestion_message = fmt::sprintf("Import from %q to get the file %q:", actual_import_path_2, pretty_path(r.fs, logger::Path { text: r.fs.join(abs_dir_path, resolved_path + missing_suffix), namespace: "file" }))
            }
        }
        PJ_STATUS_UNDEFINED_NO_CONDITIONS_MATCH => {
            let mutable keys = ([string])::with_capacity(conditions.length())
            for (key, _) in conditions {
                keys = keys.appending(key)
            }
            sort::strings(keys)
            let mutable unmatched_conditions = ([string])::with_length(debug.unmatched_conditions.length())
            for (i, key_1) in debug.unmatched_conditions {
                unmatched_conditions[i] = key_1.text
            }
            r.debug_meta.notes = ([logger::MsgData]) { tracker.msg_data(import_export_map.root.first_token, fmt::sprintf("The path %q is not currently exported by package %q:", esm_package_subpath, esm_package_name)), tracker.msg_data(debug.token, fmt::sprintf("None of the conditions provided (%s) match any of the currently active conditions (%s):", helpers::string_array_to_quoted_comma_separated_string(unmatched_conditions), helpers::string_array_to_quoted_comma_separated_string(keys))) }
            let mutable did_suggest_enabling_condition = false
            for key_2 in debug.unmatched_conditions {
                when key_2.text is {
                    "import" => {
                        if (r.kind == ast::IMPORT_REQUIRE) or (r.kind == ast::IMPORT_REQUIRE_RESOLVE) {
                            r.debug_meta.suggestion_message = "Consider using an \"import\" statement to import this file, " + "which will work because the \"import\" condition is supported by this package:"
                        }
                    }
                    "require" => {
                        if (r.kind == ast::IMPORT_STMT) or (r.kind == ast::IMPORT_DYNAMIC) {
                            r.debug_meta.suggestion_message = "Consider using a \"require()\" call to import this file, " + "which will work because the \"require\" condition is supported by this package:"
                        }
                    }
                    _ => {
                        if not did_suggest_enabling_condition {
                            let mutable how: string = ""
                            when logger::api is {
                                logger::CLIAPI => {
                                    how = fmt::sprintf("\"--conditions=%s\"", key_2.text)
                                }
                                logger::JSAPI => {
                                    how = fmt::sprintf("\"conditions: ['%s']\"", key_2.text)
                                }
                                logger::GO_API => {
                                    how = fmt::sprintf("'Conditions: []string{%q}'", key_2.text)
                                }
                            }
                            r.debug_meta.notes = r.debug_meta.notes.appending(tracker.msg_data(key_2.range, fmt::sprintf("Consider enabling the %q condition if this package expects it to be enabled. " + "You can use %s to do that:", key_2.text, how)))
                            did_suggest_enabling_condition = true
                        }
                    }
                }
            }
        }
    }
    return (PathPair {}, false, nil)
}

// Package paths are loaded from a "node_modules" directory. Non-package paths
// are relative or absolute paths.
export function is_package_path(path_1: string) -> boolean {
    return not strings::has_prefix(path_1, "/") and not strings::has_prefix(path_1, "./") and not strings::has_prefix(path_1, "../") and (path_1 != ".") and (path_1 != "..")
}

// This list can be obtained with the following command:
//
//	node --experimental-wasi-unstable-preview1 -p "[...require('module').builtinModules].join('\n')"
//
// Be sure to use the *LATEST* version of node when updating this list!
export let built_in_node_modules = ({string: boolean}) { "_http_agent": true, "_http_client": true, "_http_common": true, "_http_incoming": true, "_http_outgoing": true, "_http_server": true, "_stream_duplex": true, "_stream_passthrough": true, "_stream_readable": true, "_stream_transform": true, "_stream_wrap": true, "_stream_writable": true, "_tls_common": true, "_tls_wrap": true, "assert": true, "assert/strict": true, "async_hooks": true, "buffer": true, "child_process": true, "cluster": true, "console": true, "constants": true, "crypto": true, "dgram": true, "diagnostics_channel": true, "dns": true, "dns/promises": true, "domain": true, "events": true, "fs": true, "fs/promises": true, "http": true, "http2": true, "https": true, "inspector": true, "module": true, "net": true, "os": true, "path": true, "path/posix": true, "path/win32": true, "perf_hooks": true, "process": true, "punycode": true, "querystring": true, "readline": true, "repl": true, "stream": true, "stream/consumers": true, "stream/promises": true, "stream/web": true, "string_decoder": true, "sys": true, "timers": true, "timers/promises": true, "tls": true, "trace_events": true, "tty": true, "url": true, "util": true, "util/types": true, "v8": true, "vm": true, "wasi": true, "worker_threads": true, "zlib": true }
