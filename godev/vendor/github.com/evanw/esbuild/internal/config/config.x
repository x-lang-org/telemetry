module config

import fmt
import regexp
import strings
import sync
import sync.atomic
import "github.com/evanw/esbuild/internal/ast"
import "github.com/evanw/esbuild/internal/compat"
import "github.com/evanw/esbuild/internal/js_ast"
import "github.com/evanw/esbuild/internal/logger"

export struct JSXOptions {
    export factory: DefineExpr `json:"Factory" xml:"Factory,xdefault"`,
    export fragment: DefineExpr `json:"Fragment" xml:"Fragment,xdefault"`,
    export parse: boolean `json:"Parse" xml:"Parse,xdefault"`,
    export preserve: boolean `json:"Preserve" xml:"Preserve,xdefault"`,
    export automatic_runtime: boolean `json:"AutomaticRuntime" xml:"AutomaticRuntime,xdefault"`,
    export import_source: string `json:"ImportSource" xml:"ImportSource,xdefault"`,
    export development: boolean `json:"Development" xml:"Development,xdefault"`,
    export side_effects: boolean `json:"SideEffects" xml:"SideEffects,xdefault"`,
}

export type TSJSX = uint8

export const TSJSX_NONE: TSJSX = 0
export const TSJSX_PRESERVE: TSJSX = 1
export const TSJSX_REACT: TSJSX = 2
export const TSJSX_REACT_JSX: TSJSX = 3
export const TSJSX_REACT_JSX_DEV: TSJSX = 4

export function (mutable jsx_options: &JSXOptions).set_options_from_tsjsx(tsx: TSJSX) {
    when tsx is {
        TSJSX_PRESERVE => {
            jsx_options.preserve = true
        }
        TSJSX_REACT => {
            jsx_options.automatic_runtime = false
            jsx_options.development = false
        }
        TSJSX_REACT_JSX => {
            jsx_options.automatic_runtime = true
        }
        TSJSX_REACT_JSX_DEV => {
            jsx_options.automatic_runtime = true
            jsx_options.development = true
        }
    }
}

export struct TSOptions {
    export parse: boolean `json:"Parse" xml:"Parse,xdefault"`,
    export no_ambiguous_less_than: boolean `json:"NoAmbiguousLessThan" xml:"NoAmbiguousLessThan,xdefault"`,
}

export type Platform = uint8

export const PLATFORM_BROWSER: Platform = 0
export const PLATFORM_NODE: Platform = 1
export const PLATFORM_NEUTRAL: Platform = 2

export type SourceMap = uint8

export const SOURCE_MAP_NONE: SourceMap = 0
export const SOURCE_MAP_INLINE: SourceMap = 1
export const SOURCE_MAP_LINKED_WITH_COMMENT: SourceMap = 2
export const SOURCE_MAP_EXTERNAL_WITHOUT_COMMENT: SourceMap = 3
export const SOURCE_MAP_INLINE_AND_EXTERNAL: SourceMap = 4

export type LegalComments = uint8

export const LEGAL_COMMENTS_INLINE: LegalComments = 0
export const LEGAL_COMMENTS_NONE: LegalComments = 1
export const LEGAL_COMMENTS_END_OF_FILE: LegalComments = 2
export const LEGAL_COMMENTS_LINKED_WITH_COMMENT: LegalComments = 3
export const LEGAL_COMMENTS_EXTERNAL_WITHOUT_COMMENT: LegalComments = 4

export function (lc: LegalComments).has_external_file() -> boolean {
    return (lc == LEGAL_COMMENTS_LINKED_WITH_COMMENT) or (lc == LEGAL_COMMENTS_EXTERNAL_WITHOUT_COMMENT)
}

export type Loader = uint8

export const LOADER_NONE: Loader = 0
export const LOADER_BASE64: Loader = 1
export const LOADER_BINARY: Loader = 2
export const LOADER_COPY: Loader = 3
export const LOADER_CSS: Loader = 4
export const LOADER_DATA_URL: Loader = 5
export const LOADER_DEFAULT: Loader = 6
export const LOADER_EMPTY: Loader = 7
export const LOADER_FILE: Loader = 8
export const LOADER_JS: Loader = 9
export const LOADER_JSON: Loader = 10
export const LOADER_JSX: Loader = 11
export const LOADER_TEXT: Loader = 12
export const LOADER_TS: Loader = 13
export const LOADER_TS_NO_AMBIGUOUS_LESS_THAN: Loader = 14
export const LOADER_TSX: Loader = 15

export let loader_to_string = ([string]) { "none", "base64", "binary", "copy", "css", "dataurl", "default", "empty", "file", "js", "json", "jsx", "text", "ts", "ts", "tsx" }

export function (loader: Loader).is_type_script() -> boolean {
    when loader is {
        LOADER_TS | LOADER_TS_NO_AMBIGUOUS_LESS_THAN | LOADER_TSX => {
            return true
        }
        _ => {
            return false
        }
    }
}

export function (loader: Loader).can_have_source_map() -> boolean {
    when loader is {
        LOADER_JS | LOADER_JSX | LOADER_TS | LOADER_TS_NO_AMBIGUOUS_LESS_THAN | LOADER_TSX | LOADER_CSS | LOADER_JSON => {
            return true
        }
        _ => {
            return false
        }
    }
}

export type Format = uint8

// This is used when not bundling. It means to preserve whatever form the
// import or export was originally in. ES6 syntax stays ES6 syntax and
// CommonJS syntax stays CommonJS syntax.
export const FORMAT_PRESERVE: Format = 0
// IIFE stands for immediately-invoked function expression. That looks like
// this:
//
//   (() => {
//     ... bundled code ...
//   })();
//
// If the optional GlobalName is configured, then we'll write out this:
//
//   let globalName = (() => {
//     ... bundled code ...
//     return exports;
//   })();
//
export const FORMAT_IIFE: Format = 1
// The CommonJS format looks like this:
//
//   ... bundled code ...
//   module.exports = exports;
//
export const FORMAT_COMMON_JS: Format = 2
// The ES module format looks like this:
//
//   ... bundled code ...
//   export {...};
//
export const FORMAT_ES_MODULE: Format = 3

export function (f: Format).keep_esm_import_export_syntax() -> boolean {
    return (f == FORMAT_PRESERVE) or (f == FORMAT_ES_MODULE)
}

export function (f: Format).string() -> string {
    when f is {
        FORMAT_IIFE => {
            return "iife"
        }
        FORMAT_COMMON_JS => {
            return "cjs"
        }
        FORMAT_ES_MODULE => {
            return "esm"
        }
    }
    return ""
}

export struct StdinInfo {
    export contents: string `json:"Contents" xml:"Contents,xdefault"`,
    export source_file: string `json:"SourceFile" xml:"SourceFile,xdefault"`,
    export abs_resolve_dir: string `json:"AbsResolveDir" xml:"AbsResolveDir,xdefault"`,
    export loader: Loader `json:"Loader" xml:"Loader,xdefault"`,
}

export struct WildcardPattern {
    export prefix: string `json:"Prefix" xml:"Prefix,xdefault"`,
    export suffix: string `json:"Suffix" xml:"Suffix,xdefault"`,
}

export struct ExternalMatchers {
    export exact: {string: boolean} `json:"Exact" xml:"Exact,xdefault"`,
    export patterns: [WildcardPattern] `json:"Patterns" xml:"Patterns,xdefault"`,
}

export function (matchers: ExternalMatchers).has_matchers() -> boolean {
    return (matchers.exact.length() > 0) or (matchers.patterns.length() > 0)
}

export struct ExternalSettings {
    export pre_resolve: ExternalMatchers `json:"PreResolve" xml:"PreResolve,xdefault"`,
    export post_resolve: ExternalMatchers `json:"PostResolve" xml:"PostResolve,xdefault"`,
}

export type Mode = uint8

export const MODE_PASS_THROUGH: Mode = 0
export const MODE_CONVERT_FORMAT: Mode = 1
export const MODE_BUNDLE: Mode = 2

export type MaybeBool = uint8

export const UNSPECIFIED: MaybeBool = 0
export const TRUE: MaybeBool = 1
export const FALSE: MaybeBool = 2

export struct CancelFlag {
    private uint32,
}

export function (flag: &CancelFlag).cancel() {
    atomic::store_uint32(&flag.uint32, 1)
}

// This checks for nil in one place so we don't have to do that everywhere
export function (flag: &CancelFlag).did_cancel() -> boolean {
    return (flag != nil) and (atomic::load_uint32(&flag.uint32) != 0)
}

export struct Options {
    export module_type_data: js_ast::ModuleTypeData `json:"ModuleTypeData" xml:"ModuleTypeData,xdefault"`,
    export defines: &ProcessedDefines `json:"Defines" xml:"Defines,xdefault"`,
    export ts_target: &TSTarget `json:"TSTarget" xml:"TSTarget,xdefault"`,
    export ts_always_strict: &TSAlwaysStrict `json:"TSAlwaysStrict" xml:"TSAlwaysStrict,xdefault"`,
    export mangle_props: &regexp::Regexp `json:"MangleProps" xml:"MangleProps,xdefault"`,
    export reserve_props: &regexp::Regexp `json:"ReserveProps" xml:"ReserveProps,xdefault"`,
    export cancel_flag: &CancelFlag `json:"CancelFlag" xml:"CancelFlag,xdefault"`,
    export exclusive_mangle_cache_update: (cb: (mangle_cache: {string: any}) -> unit) -> unit `json:"ExclusiveMangleCacheUpdate" xml:"ExclusiveMangleCacheUpdate,xdefault"`,
    export original_target_env: string `json:"OriginalTargetEnv" xml:"OriginalTargetEnv,xdefault"`,
    export extension_order: [string] `json:"ExtensionOrder" xml:"ExtensionOrder,xdefault"`,
    export main_fields: [string] `json:"MainFields" xml:"MainFields,xdefault"`,
    export conditions: [string] `json:"Conditions" xml:"Conditions,xdefault"`,
    export abs_node_paths: [string] `json:"AbsNodePaths" xml:"AbsNodePaths,xdefault"`,
    export external_settings: ExternalSettings `json:"ExternalSettings" xml:"ExternalSettings,xdefault"`,
    export external_packages: boolean `json:"ExternalPackages" xml:"ExternalPackages,xdefault"`,
    export package_aliases: {string: string} `json:"PackageAliases" xml:"PackageAliases,xdefault"`,
    export abs_output_file: string `json:"AbsOutputFile" xml:"AbsOutputFile,xdefault"`,
    export abs_output_dir: string `json:"AbsOutputDir" xml:"AbsOutputDir,xdefault"`,
    export abs_output_base: string `json:"AbsOutputBase" xml:"AbsOutputBase,xdefault"`,
    export output_extension_js: string `json:"OutputExtensionJS" xml:"OutputExtensionJS,xdefault"`,
    export output_extension_css: string `json:"OutputExtensionCSS" xml:"OutputExtensionCSS,xdefault"`,
    export global_name: [string] `json:"GlobalName" xml:"GlobalName,xdefault"`,
    export ts_config_override: string `json:"TsConfigOverride" xml:"TsConfigOverride,xdefault"`,
    export extension_to_loader: {string: Loader} `json:"ExtensionToLoader" xml:"ExtensionToLoader,xdefault"`,
    export public_path: string `json:"PublicPath" xml:"PublicPath,xdefault"`,
    export inject_paths: [string] `json:"InjectPaths" xml:"InjectPaths,xdefault"`,
    export injected_defines: [InjectedDefine] `json:"InjectedDefines" xml:"InjectedDefines,xdefault"`,
    export injected_files: [InjectedFile] `json:"InjectedFiles" xml:"InjectedFiles,xdefault"`,
    export js_banner: string `json:"JSBanner" xml:"JSBanner,xdefault"`,
    export js_footer: string `json:"JSFooter" xml:"JSFooter,xdefault"`,
    export css_banner: string `json:"CSSBanner" xml:"CSSBanner,xdefault"`,
    export css_footer: string `json:"CSSFooter" xml:"CSSFooter,xdefault"`,
    export entry_path_template: [PathTemplate] `json:"EntryPathTemplate" xml:"EntryPathTemplate,xdefault"`,
    export chunk_path_template: [PathTemplate] `json:"ChunkPathTemplate" xml:"ChunkPathTemplate,xdefault"`,
    export asset_path_template: [PathTemplate] `json:"AssetPathTemplate" xml:"AssetPathTemplate,xdefault"`,
    export plugins: [Plugin] `json:"Plugins" xml:"Plugins,xdefault"`,
    export source_root: string `json:"SourceRoot" xml:"SourceRoot,xdefault"`,
    export stdin: &StdinInfo `json:"Stdin" xml:"Stdin,xdefault"`,
    export jsx: JSXOptions `json:"JSX" xml:"JSX,xdefault"`,
    export unsupported_js_features: compat::JSFeature `json:"UnsupportedJSFeatures" xml:"UnsupportedJSFeatures,xdefault"`,
    export unsupported_css_features: compat::CSSFeature `json:"UnsupportedCSSFeatures" xml:"UnsupportedCSSFeatures,xdefault"`,
    export unsupported_js_feature_overrides: compat::JSFeature `json:"UnsupportedJSFeatureOverrides" xml:"UnsupportedJSFeatureOverrides,xdefault"`,
    export unsupported_js_feature_overrides_mask: compat::JSFeature `json:"UnsupportedJSFeatureOverridesMask" xml:"UnsupportedJSFeatureOverridesMask,xdefault"`,
    export unsupported_css_feature_overrides: compat::CSSFeature `json:"UnsupportedCSSFeatureOverrides" xml:"UnsupportedCSSFeatureOverrides,xdefault"`,
    export unsupported_css_feature_overrides_mask: compat::CSSFeature `json:"UnsupportedCSSFeatureOverridesMask" xml:"UnsupportedCSSFeatureOverridesMask,xdefault"`,
    export ts: TSOptions `json:"TS" xml:"TS,xdefault"`,
    export mode: Mode `json:"Mode" xml:"Mode,xdefault"`,
    export preserve_symlinks: boolean `json:"PreserveSymlinks" xml:"PreserveSymlinks,xdefault"`,
    export minify_whitespace: boolean `json:"MinifyWhitespace" xml:"MinifyWhitespace,xdefault"`,
    export minify_identifiers: boolean `json:"MinifyIdentifiers" xml:"MinifyIdentifiers,xdefault"`,
    export minify_syntax: boolean `json:"MinifySyntax" xml:"MinifySyntax,xdefault"`,
    export profiler_names: boolean `json:"ProfilerNames" xml:"ProfilerNames,xdefault"`,
    export code_splitting: boolean `json:"CodeSplitting" xml:"CodeSplitting,xdefault"`,
    export watch_mode: boolean `json:"WatchMode" xml:"WatchMode,xdefault"`,
    export allow_overwrite: boolean `json:"AllowOverwrite" xml:"AllowOverwrite,xdefault"`,
    export legal_comments: LegalComments `json:"LegalComments" xml:"LegalComments,xdefault"`,
    export write_to_stdout: boolean `json:"WriteToStdout" xml:"WriteToStdout,xdefault"`,
    export omit_runtime_for_tests: boolean `json:"OmitRuntimeForTests" xml:"OmitRuntimeForTests,xdefault"`,
    export omit_jsx_runtime_for_tests: boolean `json:"OmitJSXRuntimeForTests" xml:"OmitJSXRuntimeForTests,xdefault"`,
    export unused_import_flags_ts: UnusedImportFlagsTS `json:"UnusedImportFlagsTS" xml:"UnusedImportFlagsTS,xdefault"`,
    export use_define_for_class_fields: MaybeBool `json:"UseDefineForClassFields" xml:"UseDefineForClassFields,xdefault"`,
    export ascii_only: boolean `json:"ASCIIOnly" xml:"ASCIIOnly,xdefault"`,
    export keep_names: boolean `json:"KeepNames" xml:"KeepNames,xdefault"`,
    export ignore_dce_annotations: boolean `json:"IgnoreDCEAnnotations" xml:"IgnoreDCEAnnotations,xdefault"`,
    export tree_shaking: boolean `json:"TreeShaking" xml:"TreeShaking,xdefault"`,
    export drop_debugger: boolean `json:"DropDebugger" xml:"DropDebugger,xdefault"`,
    export mangle_quoted: boolean `json:"MangleQuoted" xml:"MangleQuoted,xdefault"`,
    export platform: Platform `json:"Platform" xml:"Platform,xdefault"`,
    export target_from_api: TargetFromAPI `json:"TargetFromAPI" xml:"TargetFromAPI,xdefault"`,
    export output_format: Format `json:"OutputFormat" xml:"OutputFormat,xdefault"`,
    export needs_metafile: boolean `json:"NeedsMetafile" xml:"NeedsMetafile,xdefault"`,
    export source_map: SourceMap `json:"SourceMap" xml:"SourceMap,xdefault"`,
    export exclude_sources_content: boolean `json:"ExcludeSourcesContent" xml:"ExcludeSourcesContent,xdefault"`,
}

export type TargetFromAPI = uint8

// In this state, the "target" field in "tsconfig.json" is respected
export const TARGET_WAS_UNCONFIGURED: TargetFromAPI = 0
// In this state, the "target" field in "tsconfig.json" is overridden
export const TARGET_WAS_CONFIGURED: TargetFromAPI = 1
// In this state, "useDefineForClassFields" is true unless overridden
export const TARGET_WAS_CONFIGURED_AND_AT_LEAST_ES2022: TargetFromAPI = 2

export type UnusedImportFlagsTS = uint8

// With !UnusedImportKeepStmt && !UnusedImportKeepValues:
//
//	"import 'foo'"                      => "import 'foo'"
//	"import * as unused from 'foo'"     => ""
//	"import { unused } from 'foo'"      => ""
//	"import { type unused } from 'foo'" => ""
//
// With UnusedImportKeepStmt && !UnusedImportKeepValues:
//
//	"import 'foo'"                      => "import 'foo'"
//	"import * as unused from 'foo'"     => "import 'foo'"
//	"import { unused } from 'foo'"      => "import 'foo'"
//	"import { type unused } from 'foo'" => "import 'foo'"
//
// With !UnusedImportKeepStmt && UnusedImportKeepValues:
//
//	"import 'foo'"                      => "import 'foo'"
//	"import * as unused from 'foo'"     => "import * as unused from 'foo'"
//	"import { unused } from 'foo'"      => "import { unused } from 'foo'"
//	"import { type unused } from 'foo'" => ""
//
// With UnusedImportKeepStmt && UnusedImportKeepValues:
//
//	"import 'foo'"                      => "import 'foo'"
//	"import * as unused from 'foo'"     => "import * as unused from 'foo'"
//	"import { unused } from 'foo'"      => "import { unused } from 'foo'"
//	"import { type unused } from 'foo'" => "import {} from 'foo'"
export const UNUSED_IMPORT_KEEP_STMT: UnusedImportFlagsTS = 1 << 0
export const UNUSED_IMPORT_KEEP_VALUES: UnusedImportFlagsTS = 1 << 1

export function unused_import_flags_from_tsconfig_values(preserve_imports_not_used_as_values: boolean, preserve_value_imports: boolean) -> UnusedImportFlagsTS {
    let mutable flags: UnusedImportFlagsTS = 0
    _ = flags
    if preserve_value_imports {
        flags |= UNUSED_IMPORT_KEEP_VALUES
    }
    if preserve_imports_not_used_as_values {
        flags |= UNUSED_IMPORT_KEEP_STMT
    }
    return flags
}

export struct TSTarget {
    export target: string `json:"Target" xml:"Target,xdefault"`,
    export source: logger::Source `json:"Source" xml:"Source,xdefault"`,
    export range: logger::Range `json:"Range" xml:"Range,xdefault"`,
    export unsupported_js_features: compat::JSFeature `json:"UnsupportedJSFeatures" xml:"UnsupportedJSFeatures,xdefault"`,
    export target_is_at_least_es2022: boolean `json:"TargetIsAtLeastES2022" xml:"TargetIsAtLeastES2022,xdefault"`,
}

export struct TSAlwaysStrict {
    export name: string `json:"Name" xml:"Name,xdefault"`,
    export source: logger::Source `json:"Source" xml:"Source,xdefault"`,
    export range: logger::Range `json:"Range" xml:"Range,xdefault"`,
    export value: boolean `json:"Value" xml:"Value,xdefault"`,
}

export type PathPlaceholder = uint8

export const NO_PLACEHOLDER: PathPlaceholder = 0
// The relative path from the original parent directory to the configured
// "outbase" directory, or to the lowest common ancestor directory
export const DIR_PLACEHOLDER: PathPlaceholder = 1
// The original name of the file, or the manual chunk name, or the name of
// the type of output file ("entry" or "chunk" or "asset")
export const NAME_PLACEHOLDER: PathPlaceholder = 2
// A hash of the contents of this file, and the contents and output paths of
// all dependencies (except for their hash placeholders)
export const HASH_PLACEHOLDER: PathPlaceholder = 3
// The original extension of the file, or the name of the output file
// (e.g. "css", "svg", "png")
export const EXT_PLACEHOLDER: PathPlaceholder = 4

export struct PathTemplate {
    export data: string `json:"Data" xml:"Data,xdefault"`,
    export placeholder: PathPlaceholder `json:"Placeholder" xml:"Placeholder,xdefault"`,
}

export struct PathPlaceholders {
    export dir: &string `json:"Dir" xml:"Dir,xdefault"`,
    export name: &string `json:"Name" xml:"Name,xdefault"`,
    export hash: &string `json:"Hash" xml:"Hash,xdefault"`,
    export ext: &string `json:"Ext" xml:"Ext,xdefault"`,
}

export function (placeholders: PathPlaceholders).get(placeholder: PathPlaceholder) -> &string {
    when placeholder is {
        DIR_PLACEHOLDER => {
            return placeholders.dir
        }
        NAME_PLACEHOLDER => {
            return placeholders.name
        }
        HASH_PLACEHOLDER => {
            return placeholders.hash
        }
        EXT_PLACEHOLDER => {
            return placeholders.ext
        }
    }
    return nil
}

export function template_to_string(template: [PathTemplate]) -> string {
    if (template.length() == 1) and (template[0].placeholder == NO_PLACEHOLDER) {
        return template[0].data
    }
    let sb = strings::Builder {}
    for part in template {
        sb.write_string(part.data)
        when part.placeholder is {
            DIR_PLACEHOLDER => {
                sb.write_string("[dir]")
            }
            NAME_PLACEHOLDER => {
                sb.write_string("[name]")
            }
            HASH_PLACEHOLDER => {
                sb.write_string("[hash]")
            }
            EXT_PLACEHOLDER => {
                sb.write_string("[ext]")
            }
        }
    }
    return sb.string()
}

export function has_placeholder(template: [PathTemplate], placeholder: PathPlaceholder) -> boolean {
    for part in template {
        if part.placeholder == placeholder {
            return true
        }
    }
    return false
}

export function substitute_template(template: [PathTemplate], placeholders: PathPlaceholders) -> [PathTemplate] {
    let mutable should_substitute = false
    for (i, part) in template {
        if (placeholders.get(part.placeholder) != nil) or ((part.placeholder == NO_PLACEHOLDER) and ((i + 1) < template.length())) {
            should_substitute = true
            break
        }
    }
    if not should_substitute {
        return template
    }
    let mutable result = ([PathTemplate])::with_capacity(template.length())
    for part_1 in template {
        {
            let sub = placeholders.get(part_1.placeholder)
            if sub != nil {
                part_1.data += *sub
                part_1.placeholder = NO_PLACEHOLDER
            }
        }
        {
            let mutable last = result.length() - 1
            if (last >= 0) and (result[last].placeholder == NO_PLACEHOLDER) {
                let mutable last_1 = &result[last]
                last_1.data += part_1.data
                last_1.placeholder = part_1.placeholder
            } else {
                result = result.appending(part_1)
            }
        }
    }
    return result
}

export function should_call_runtime_require(mode: Mode, output_format: Format) -> boolean {
    return (mode == MODE_BUNDLE) and (output_format != FORMAT_COMMON_JS)
}

export struct InjectedDefine {
    export data: js_ast::E `json:"Data" xml:"Data,xdefault"`,
    export name: string `json:"Name" xml:"Name,xdefault"`,
    export source: logger::Source `json:"Source" xml:"Source,xdefault"`,
}

export struct InjectedFile {
    export exports: [InjectableExport] `json:"Exports" xml:"Exports,xdefault"`,
    export define_name: string `json:"DefineName" xml:"DefineName,xdefault"`,
    export source: logger::Source `json:"Source" xml:"Source,xdefault"`,
    export is_copy_loader: boolean `json:"IsCopyLoader" xml:"IsCopyLoader,xdefault"`,
}

export struct InjectableExport {
    export alias: string `json:"Alias" xml:"Alias,xdefault"`,
    export loc: logger::Loc `json:"Loc" xml:"Loc,xdefault"`,
}

let mutable filter_mutex: sync::Mutex

let mutable filter_cache: {string: &regexp::Regexp}

function compile_filter(filter: string) -> &regexp::Regexp {
    let mutable result: &regexp::Regexp = nil
    function() {
        if filter == "" {
            result = nil
            return
        }
        let mutable ok = false
        (function() {
            filter_mutex.lock()
            defer filter_mutex.unlock()
            if filter_cache != nil {
                (result, ok) = filter_cache[filter]
            }
        })()
        if ok {
            return
        }
        let (_tmp, err) = regexp::compile(filter)
        result = _tmp
        if err != nil {
            result = nil
            return
        }
        filter_mutex.lock()
        defer filter_mutex.unlock()
        if filter_cache == nil {
            filter_cache = ({string: &regexp::Regexp})::new()
        }
        filter_cache[filter] = result
        return
    }()
    return result
}

export function compile_filter_for_plugin(plugin_name: string, kind: string, filter: string) -> (&regexp::Regexp, Error) {
    if filter == "" {
        return (nil, fmt::errorf("[%s] %q is missing a filter", plugin_name, kind))
    }
    let result = compile_filter(filter)
    if result == nil {
        return (nil, fmt::errorf("[%s] %q filter is not a valid Go regular expression: %q", plugin_name, kind, filter))
    }
    return (result, nil)
}

export function plugin_applies_to_path(path: logger::Path, filter: &regexp::Regexp, namespace: string) -> boolean {
    return ((namespace == "") or (path.namespace == namespace)) and filter.match_string(path.text)
}

export struct Plugin {
    export name: string `json:"Name" xml:"Name,xdefault"`,
    export on_start: [OnStart] `json:"OnStart" xml:"OnStart,xdefault"`,
    export on_resolve: [OnResolve] `json:"OnResolve" xml:"OnResolve,xdefault"`,
    export on_load: [OnLoad] `json:"OnLoad" xml:"OnLoad,xdefault"`,
}

export struct OnStart {
    export callback: () -> OnStartResult `json:"Callback" xml:"Callback,xdefault"`,
    export name: string `json:"Name" xml:"Name,xdefault"`,
}

export struct OnStartResult {
    export thrown_error: Error `json:"ThrownError" xml:"ThrownError,xdefault"`,
    export msgs: [logger::Msg] `json:"Msgs" xml:"Msgs,xdefault"`,
}

export struct OnResolve {
    export filter: &regexp::Regexp `json:"Filter" xml:"Filter,xdefault"`,
    export callback: (OnResolveArgs) -> OnResolveResult `json:"Callback" xml:"Callback,xdefault"`,
    export name: string `json:"Name" xml:"Name,xdefault"`,
    export namespace: string `json:"Namespace" xml:"Namespace,xdefault"`,
}

export struct OnResolveArgs {
    export path: string `json:"Path" xml:"Path,xdefault"`,
    export resolve_dir: string `json:"ResolveDir" xml:"ResolveDir,xdefault"`,
    export plugin_data: any `json:"PluginData" xml:"PluginData,xdefault"`,
    export importer: logger::Path `json:"Importer" xml:"Importer,xdefault"`,
    export kind: ast::ImportKind `json:"Kind" xml:"Kind,xdefault"`,
}

export struct OnResolveResult {
    export plugin_name: string `json:"PluginName" xml:"PluginName,xdefault"`,
    export msgs: [logger::Msg] `json:"Msgs" xml:"Msgs,xdefault"`,
    export thrown_error: Error `json:"ThrownError" xml:"ThrownError,xdefault"`,
    export abs_watch_files: [string] `json:"AbsWatchFiles" xml:"AbsWatchFiles,xdefault"`,
    export abs_watch_dirs: [string] `json:"AbsWatchDirs" xml:"AbsWatchDirs,xdefault"`,
    export plugin_data: any `json:"PluginData" xml:"PluginData,xdefault"`,
    export path: logger::Path `json:"Path" xml:"Path,xdefault"`,
    export external: boolean `json:"External" xml:"External,xdefault"`,
    export is_side_effect_free: boolean `json:"IsSideEffectFree" xml:"IsSideEffectFree,xdefault"`,
}

export struct OnLoad {
    export filter: &regexp::Regexp `json:"Filter" xml:"Filter,xdefault"`,
    export callback: (OnLoadArgs) -> OnLoadResult `json:"Callback" xml:"Callback,xdefault"`,
    export name: string `json:"Name" xml:"Name,xdefault"`,
    export namespace: string `json:"Namespace" xml:"Namespace,xdefault"`,
}

export struct OnLoadArgs {
    export plugin_data: any `json:"PluginData" xml:"PluginData,xdefault"`,
    export path: logger::Path `json:"Path" xml:"Path,xdefault"`,
}

export struct OnLoadResult {
    export plugin_name: string `json:"PluginName" xml:"PluginName,xdefault"`,
    export contents: &string `json:"Contents" xml:"Contents,xdefault"`,
    export abs_resolve_dir: string `json:"AbsResolveDir" xml:"AbsResolveDir,xdefault"`,
    export plugin_data: any `json:"PluginData" xml:"PluginData,xdefault"`,
    export msgs: [logger::Msg] `json:"Msgs" xml:"Msgs,xdefault"`,
    export thrown_error: Error `json:"ThrownError" xml:"ThrownError,xdefault"`,
    export abs_watch_files: [string] `json:"AbsWatchFiles" xml:"AbsWatchFiles,xdefault"`,
    export abs_watch_dirs: [string] `json:"AbsWatchDirs" xml:"AbsWatchDirs,xdefault"`,
    export loader: Loader `json:"Loader" xml:"Loader,xdefault"`,
}
