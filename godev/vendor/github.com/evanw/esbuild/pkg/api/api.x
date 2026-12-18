// This API exposes esbuild's two main operations: building and transforming.
// It's intended for integrating esbuild into other tools as a library.
//
// If you are just trying to run esbuild from Go without the overhead of
// creating a child process, there is also an API for the command-line
// interface itself: https://pkg.go.dev/github.com/evanw/esbuild/pkg/cli.
//
// # Build API
//
// This function runs an end-to-end build operation. It takes an array of file
// paths as entry points, parses them and all of their dependencies, and
// returns the output files to write to the file system. The available options
// roughly correspond to esbuild's command-line flags.
//
// Example usage:
//
//	package main
//
//	import (
//	    "os"
//
//	    "github.com/evanw/esbuild/pkg/api"
//	)
//
//	func main() {
//	    result := api.Build(api.BuildOptions{
//	        EntryPoints: []string{"input.js"},
//	        Outfile:     "output.js",
//	        Bundle:      true,
//	        Write:       true,
//	        LogLevel:    api.LogLevelInfo,
//	    })
//
//	    if len(result.Errors) > 0 {
//	        os.Exit(1)
//	    }
//	}
//
// # Transform API
//
// This function transforms a string of source code into JavaScript. It can be
// used to minify JavaScript, convert TypeScript/JSX to JavaScript, or convert
// newer JavaScript to older JavaScript. The available options roughly
// correspond to esbuild's command-line flags.
//
// Example usage:
//
//	package main
//
//	import (
//	    "fmt"
//	    "os"
//
//	    "github.com/evanw/esbuild/pkg/api"
//	)
//
//	func main() {
//	    jsx := `
//	        import * as React from 'react'
//	        import * as ReactDOM from 'react-dom'
//
//	        ReactDOM.render(
//	            <h1>Hello, world!</h1>,
//	            document.getElementById('root')
//	        );
//	    `
//
//	    result := api.Transform(jsx, api.TransformOptions{
//	        Loader: api.LoaderJSX,
//	    })
//
//	    fmt.Printf("%d errors and %d warnings\n",
//	        len(result.Errors), len(result.Warnings))
//
//	    os.Stdout.Write(result.Code)
//	}

module api

import time
import "github.com/evanw/esbuild/internal/logger"

export type SourceMap = uint8

export const SOURCE_MAP_NONE: SourceMap = 0
export const SOURCE_MAP_INLINE: SourceMap = 1
export const SOURCE_MAP_LINKED: SourceMap = 2
export const SOURCE_MAP_EXTERNAL: SourceMap = 3
export const SOURCE_MAP_INLINE_AND_EXTERNAL: SourceMap = 4

export type SourcesContent = uint8

export const SOURCES_CONTENT_INCLUDE: SourcesContent = 0
export const SOURCES_CONTENT_EXCLUDE: SourcesContent = 1

export type LegalComments = uint8

export const LEGAL_COMMENTS_DEFAULT: LegalComments = 0
export const LEGAL_COMMENTS_NONE: LegalComments = 1
export const LEGAL_COMMENTS_INLINE: LegalComments = 2
export const LEGAL_COMMENTS_END_OF_FILE: LegalComments = 3
export const LEGAL_COMMENTS_LINKED: LegalComments = 4
export const LEGAL_COMMENTS_EXTERNAL: LegalComments = 5

export type JSX = uint8

export const JSX_TRANSFORM: JSX = 0
export const JSX_PRESERVE: JSX = 1
export const JSX_AUTOMATIC: JSX = 2

export type Target = uint8

export const DEFAULT_TARGET: Target = 0
export const ES_NEXT: Target = 1
export const ES5: Target = 2
export const ES2015: Target = 3
export const ES2016: Target = 4
export const ES2017: Target = 5
export const ES2018: Target = 6
export const ES2019: Target = 7
export const ES2020: Target = 8
export const ES2021: Target = 9
export const ES2022: Target = 10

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
export const LOADER_TSX: Loader = 14

export type Platform = uint8

export const PLATFORM_DEFAULT: Platform = 0
export const PLATFORM_BROWSER: Platform = 1
export const PLATFORM_NODE: Platform = 2
export const PLATFORM_NEUTRAL: Platform = 3

export type Format = uint8

export const FORMAT_DEFAULT: Format = 0
export const FORMAT_IIFE: Format = 1
export const FORMAT_COMMON_JS: Format = 2
export const FORMAT_ES_MODULE: Format = 3

export type Packages = uint8

export const PACKAGES_DEFAULT: Packages = 0
export const PACKAGES_EXTERNAL: Packages = 1

export struct Engine {
    export name: EngineName `json:"Name" xml:"Name,xdefault"`,
    export version: string `json:"Version" xml:"Version,xdefault"`,
}

export struct Location {
    export file: string `json:"File" xml:"File,xdefault"`,
    export namespace: string `json:"Namespace" xml:"Namespace,xdefault"`,
    export line: integer `json:"Line" xml:"Line,xdefault"`,
    export column: integer `json:"Column" xml:"Column,xdefault"`,
    export length: integer `json:"Length" xml:"Length,xdefault"`,
    export line_text: string `json:"LineText" xml:"LineText,xdefault"`,
    export suggestion: string `json:"Suggestion" xml:"Suggestion,xdefault"`,
}

export struct Message {
    export id: string `json:"ID" xml:"ID,xdefault"`,
    export plugin_name: string `json:"PluginName" xml:"PluginName,xdefault"`,
    export text: string `json:"Text" xml:"Text,xdefault"`,
    export location: &Location `json:"Location" xml:"Location,xdefault"`,
    export notes: [Note] `json:"Notes" xml:"Notes,xdefault"`,
    export detail: any `json:"Detail" xml:"Detail,xdefault"`,
}

export struct Note {
    export text: string `json:"Text" xml:"Text,xdefault"`,
    export location: &Location `json:"Location" xml:"Location,xdefault"`,
}

export type StderrColor = uint8

export const COLOR_IF_TERMINAL: StderrColor = 0
export const COLOR_NEVER: StderrColor = 1
export const COLOR_ALWAYS: StderrColor = 2

export type LogLevel = uint8

export const LOG_LEVEL_SILENT: LogLevel = 0
export const LOG_LEVEL_VERBOSE: LogLevel = 1
export const LOG_LEVEL_DEBUG: LogLevel = 2
export const LOG_LEVEL_INFO: LogLevel = 3
export const LOG_LEVEL_WARNING: LogLevel = 4
export const LOG_LEVEL_ERROR: LogLevel = 5

export type Charset = uint8

export const CHARSET_DEFAULT: Charset = 0
export const CHARSET_ASCII: Charset = 1
export const CHARSET_UTF8: Charset = 2

export type TreeShaking = uint8

export const TREE_SHAKING_DEFAULT: TreeShaking = 0
export const TREE_SHAKING_FALSE: TreeShaking = 1
export const TREE_SHAKING_TRUE: TreeShaking = 2

export type Drop = uint8

export const DROP_CONSOLE: Drop = 1 << 0
export const DROP_DEBUGGER: Drop = 1 << 1

export type MangleQuoted = uint8

export const MANGLE_QUOTED_FALSE: MangleQuoted = 0
export const MANGLE_QUOTED_TRUE: MangleQuoted = 1

export struct BuildOptions {
    export color: StderrColor `json:"Color" xml:"Color,xdefault"`,
    export log_level: LogLevel `json:"LogLevel" xml:"LogLevel,xdefault"`,
    export log_limit: integer `json:"LogLimit" xml:"LogLimit,xdefault"`,
    export log_override: {string: LogLevel} `json:"LogOverride" xml:"LogOverride,xdefault"`,
    export sourcemap: SourceMap `json:"Sourcemap" xml:"Sourcemap,xdefault"`,
    export source_root: string `json:"SourceRoot" xml:"SourceRoot,xdefault"`,
    export sources_content: SourcesContent `json:"SourcesContent" xml:"SourcesContent,xdefault"`,
    export target: Target `json:"Target" xml:"Target,xdefault"`,
    export engines: [Engine] `json:"Engines" xml:"Engines,xdefault"`,
    export supported: {string: boolean} `json:"Supported" xml:"Supported,xdefault"`,
    export mangle_props: string `json:"MangleProps" xml:"MangleProps,xdefault"`,
    export reserve_props: string `json:"ReserveProps" xml:"ReserveProps,xdefault"`,
    export mangle_quoted: MangleQuoted `json:"MangleQuoted" xml:"MangleQuoted,xdefault"`,
    export mangle_cache: {string: any} `json:"MangleCache" xml:"MangleCache,xdefault"`,
    export drop: Drop `json:"Drop" xml:"Drop,xdefault"`,
    export minify_whitespace: boolean `json:"MinifyWhitespace" xml:"MinifyWhitespace,xdefault"`,
    export minify_identifiers: boolean `json:"MinifyIdentifiers" xml:"MinifyIdentifiers,xdefault"`,
    export minify_syntax: boolean `json:"MinifySyntax" xml:"MinifySyntax,xdefault"`,
    export charset: Charset `json:"Charset" xml:"Charset,xdefault"`,
    export tree_shaking: TreeShaking `json:"TreeShaking" xml:"TreeShaking,xdefault"`,
    export ignore_annotations: boolean `json:"IgnoreAnnotations" xml:"IgnoreAnnotations,xdefault"`,
    export legal_comments: LegalComments `json:"LegalComments" xml:"LegalComments,xdefault"`,
    export jsx: JSX `json:"JSX" xml:"JSX,xdefault"`,
    export jsx_factory: string `json:"JSXFactory" xml:"JSXFactory,xdefault"`,
    export jsx_fragment: string `json:"JSXFragment" xml:"JSXFragment,xdefault"`,
    export jsx_import_source: string `json:"JSXImportSource" xml:"JSXImportSource,xdefault"`,
    export jsx_dev: boolean `json:"JSXDev" xml:"JSXDev,xdefault"`,
    export jsx_side_effects: boolean `json:"JSXSideEffects" xml:"JSXSideEffects,xdefault"`,
    export define: {string: string} `json:"Define" xml:"Define,xdefault"`,
    export pure: [string] `json:"Pure" xml:"Pure,xdefault"`,
    export keep_names: boolean `json:"KeepNames" xml:"KeepNames,xdefault"`,
    export global_name: string `json:"GlobalName" xml:"GlobalName,xdefault"`,
    export bundle: boolean `json:"Bundle" xml:"Bundle,xdefault"`,
    export preserve_symlinks: boolean `json:"PreserveSymlinks" xml:"PreserveSymlinks,xdefault"`,
    export splitting: boolean `json:"Splitting" xml:"Splitting,xdefault"`,
    export outfile: string `json:"Outfile" xml:"Outfile,xdefault"`,
    export metafile: boolean `json:"Metafile" xml:"Metafile,xdefault"`,
    export outdir: string `json:"Outdir" xml:"Outdir,xdefault"`,
    export outbase: string `json:"Outbase" xml:"Outbase,xdefault"`,
    export abs_working_dir: string `json:"AbsWorkingDir" xml:"AbsWorkingDir,xdefault"`,
    export platform: Platform `json:"Platform" xml:"Platform,xdefault"`,
    export format: Format `json:"Format" xml:"Format,xdefault"`,
    export external: [string] `json:"External" xml:"External,xdefault"`,
    export packages: Packages `json:"Packages" xml:"Packages,xdefault"`,
    export alias: {string: string} `json:"Alias" xml:"Alias,xdefault"`,
    export main_fields: [string] `json:"MainFields" xml:"MainFields,xdefault"`,
    export conditions: [string] `json:"Conditions" xml:"Conditions,xdefault"`,
    export loader: {string: Loader} `json:"Loader" xml:"Loader,xdefault"`,
    export resolve_extensions: [string] `json:"ResolveExtensions" xml:"ResolveExtensions,xdefault"`,
    export tsconfig: string `json:"Tsconfig" xml:"Tsconfig,xdefault"`,
    export out_extension: {string: string} `json:"OutExtension" xml:"OutExtension,xdefault"`,
    export public_path: string `json:"PublicPath" xml:"PublicPath,xdefault"`,
    export inject: [string] `json:"Inject" xml:"Inject,xdefault"`,
    export banner: {string: string} `json:"Banner" xml:"Banner,xdefault"`,
    export footer: {string: string} `json:"Footer" xml:"Footer,xdefault"`,
    export node_paths: [string] `json:"NodePaths" xml:"NodePaths,xdefault"`,
    export entry_names: string `json:"EntryNames" xml:"EntryNames,xdefault"`,
    export chunk_names: string `json:"ChunkNames" xml:"ChunkNames,xdefault"`,
    export asset_names: string `json:"AssetNames" xml:"AssetNames,xdefault"`,
    export entry_points: [string] `json:"EntryPoints" xml:"EntryPoints,xdefault"`,
    export entry_points_advanced: [EntryPoint] `json:"EntryPointsAdvanced" xml:"EntryPointsAdvanced,xdefault"`,
    export stdin: &StdinOptions `json:"Stdin" xml:"Stdin,xdefault"`,
    export write: boolean `json:"Write" xml:"Write,xdefault"`,
    export allow_overwrite: boolean `json:"AllowOverwrite" xml:"AllowOverwrite,xdefault"`,
    export plugins: [Plugin] `json:"Plugins" xml:"Plugins,xdefault"`,
}

export struct EntryPoint {
    export input_path: string `json:"InputPath" xml:"InputPath,xdefault"`,
    export output_path: string `json:"OutputPath" xml:"OutputPath,xdefault"`,
}

export struct StdinOptions {
    export contents: string `json:"Contents" xml:"Contents,xdefault"`,
    export resolve_dir: string `json:"ResolveDir" xml:"ResolveDir,xdefault"`,
    export sourcefile: string `json:"Sourcefile" xml:"Sourcefile,xdefault"`,
    export loader: Loader `json:"Loader" xml:"Loader,xdefault"`,
}

export struct BuildResult {
    export errors: [Message] `json:"Errors" xml:"Errors,xdefault"`,
    export warnings: [Message] `json:"Warnings" xml:"Warnings,xdefault"`,
    export output_files: [OutputFile] `json:"OutputFiles" xml:"OutputFiles,xdefault"`,
    export metafile: string `json:"Metafile" xml:"Metafile,xdefault"`,
    export mangle_cache: {string: any} `json:"MangleCache" xml:"MangleCache,xdefault"`,
}

export struct OutputFile {
    export path: string `json:"Path" xml:"Path,xdefault"`,
    export contents: [byte] `json:"Contents" xml:"Contents,xdefault"`,
}

// Documentation: https://esbuild.github.io/api/#build
export function build(options: BuildOptions) -> BuildResult {
    let start = time::now()
    let (ctx, errors) = context_impl(options)
    if ctx == nil {
        return BuildResult { errors: errors }
    }
    let result = ctx.rebuild()
    if (ctx.args.log_options.log_level <= logger::LEVEL_INFO) and not ctx.args.options.write_to_stdout {
        print_summary(ctx.args.log_options.color, result.output_files, start)
    }
    ctx.dispose()
    return result
}

export struct TransformOptions {
    export color: StderrColor `json:"Color" xml:"Color,xdefault"`,
    export log_level: LogLevel `json:"LogLevel" xml:"LogLevel,xdefault"`,
    export log_limit: integer `json:"LogLimit" xml:"LogLimit,xdefault"`,
    export log_override: {string: LogLevel} `json:"LogOverride" xml:"LogOverride,xdefault"`,
    export sourcemap: SourceMap `json:"Sourcemap" xml:"Sourcemap,xdefault"`,
    export source_root: string `json:"SourceRoot" xml:"SourceRoot,xdefault"`,
    export sources_content: SourcesContent `json:"SourcesContent" xml:"SourcesContent,xdefault"`,
    export target: Target `json:"Target" xml:"Target,xdefault"`,
    export engines: [Engine] `json:"Engines" xml:"Engines,xdefault"`,
    export supported: {string: boolean} `json:"Supported" xml:"Supported,xdefault"`,
    export platform: Platform `json:"Platform" xml:"Platform,xdefault"`,
    export format: Format `json:"Format" xml:"Format,xdefault"`,
    export global_name: string `json:"GlobalName" xml:"GlobalName,xdefault"`,
    export mangle_props: string `json:"MangleProps" xml:"MangleProps,xdefault"`,
    export reserve_props: string `json:"ReserveProps" xml:"ReserveProps,xdefault"`,
    export mangle_quoted: MangleQuoted `json:"MangleQuoted" xml:"MangleQuoted,xdefault"`,
    export mangle_cache: {string: any} `json:"MangleCache" xml:"MangleCache,xdefault"`,
    export drop: Drop `json:"Drop" xml:"Drop,xdefault"`,
    export minify_whitespace: boolean `json:"MinifyWhitespace" xml:"MinifyWhitespace,xdefault"`,
    export minify_identifiers: boolean `json:"MinifyIdentifiers" xml:"MinifyIdentifiers,xdefault"`,
    export minify_syntax: boolean `json:"MinifySyntax" xml:"MinifySyntax,xdefault"`,
    export charset: Charset `json:"Charset" xml:"Charset,xdefault"`,
    export tree_shaking: TreeShaking `json:"TreeShaking" xml:"TreeShaking,xdefault"`,
    export ignore_annotations: boolean `json:"IgnoreAnnotations" xml:"IgnoreAnnotations,xdefault"`,
    export legal_comments: LegalComments `json:"LegalComments" xml:"LegalComments,xdefault"`,
    export jsx: JSX `json:"JSX" xml:"JSX,xdefault"`,
    export jsx_factory: string `json:"JSXFactory" xml:"JSXFactory,xdefault"`,
    export jsx_fragment: string `json:"JSXFragment" xml:"JSXFragment,xdefault"`,
    export jsx_import_source: string `json:"JSXImportSource" xml:"JSXImportSource,xdefault"`,
    export jsx_dev: boolean `json:"JSXDev" xml:"JSXDev,xdefault"`,
    export jsx_side_effects: boolean `json:"JSXSideEffects" xml:"JSXSideEffects,xdefault"`,
    export tsconfig_raw: string `json:"TsconfigRaw" xml:"TsconfigRaw,xdefault"`,
    export banner: string `json:"Banner" xml:"Banner,xdefault"`,
    export footer: string `json:"Footer" xml:"Footer,xdefault"`,
    export define: {string: string} `json:"Define" xml:"Define,xdefault"`,
    export pure: [string] `json:"Pure" xml:"Pure,xdefault"`,
    export keep_names: boolean `json:"KeepNames" xml:"KeepNames,xdefault"`,
    export sourcefile: string `json:"Sourcefile" xml:"Sourcefile,xdefault"`,
    export loader: Loader `json:"Loader" xml:"Loader,xdefault"`,
}

export struct TransformResult {
    export errors: [Message] `json:"Errors" xml:"Errors,xdefault"`,
    export warnings: [Message] `json:"Warnings" xml:"Warnings,xdefault"`,
    export code: [byte] `json:"Code" xml:"Code,xdefault"`,
    export map: [byte] `json:"Map" xml:"Map,xdefault"`,
    export legal_comments: [byte] `json:"LegalComments" xml:"LegalComments,xdefault"`,
    export mangle_cache: {string: any} `json:"MangleCache" xml:"MangleCache,xdefault"`,
}

// Documentation: https://esbuild.github.io/api/#transform
export function transform(input: string, options: TransformOptions) -> TransformResult {
    return transform_impl(input, options)
}

// Documentation: https://esbuild.github.io/api/#serve-arguments
export struct ServeOptions {
    export port: uint16 `json:"Port" xml:"Port,xdefault"`,
    export host: string `json:"Host" xml:"Host,xdefault"`,
    export servedir: string `json:"Servedir" xml:"Servedir,xdefault"`,
    export keyfile: string `json:"Keyfile" xml:"Keyfile,xdefault"`,
    export certfile: string `json:"Certfile" xml:"Certfile,xdefault"`,
    export on_request: (ServeOnRequestArgs) -> unit `json:"OnRequest" xml:"OnRequest,xdefault"`,
}

export struct ServeOnRequestArgs {
    export remote_address: string `json:"RemoteAddress" xml:"RemoteAddress,xdefault"`,
    export method: string `json:"Method" xml:"Method,xdefault"`,
    export path: string `json:"Path" xml:"Path,xdefault"`,
    export status: integer `json:"Status" xml:"Status,xdefault"`,
    export time_in_ms: integer `json:"TimeInMS" xml:"TimeInMS,xdefault"`,
}

// Documentation: https://esbuild.github.io/api/#serve-return-values
export struct ServeResult {
    export port: uint16 `json:"Port" xml:"Port,xdefault"`,
    export host: string `json:"Host" xml:"Host,xdefault"`,
}

export struct WatchOptions {
}

export interface BuildContext {
    function rebuild() -> BuildResult
    function watch(options: WatchOptions) -> Error
    function serve(options: ServeOptions) -> (ServeResult, Error)
    function cancel()
    function dispose()
}

export struct ContextError {
    export errors: [Message] `json:"Errors" xml:"Errors,xdefault"`,
}

export function (err: &ContextError).error() -> string {
    if err.errors.length() > 0 {
        return err.errors[0].text
    }
    return "Context creation failed"
}

// Documentation: https://esbuild.github.io/api/#build
export function context(build_options: BuildOptions) -> (BuildContext, &ContextError) {
    let (ctx, errors) = context_impl(build_options)
    if ctx == nil {
        return (nil, &ContextError { errors: errors })
    }
    return (ctx, nil)
}

export type SideEffects = uint8

export const SIDE_EFFECTS_TRUE: SideEffects = 0
export const SIDE_EFFECTS_FALSE: SideEffects = 1

export struct Plugin {
    export name: string `json:"Name" xml:"Name,xdefault"`,
    export setup: (PluginBuild) -> unit `json:"Setup" xml:"Setup,xdefault"`,
}

export struct PluginBuild {
    export initial_options: &BuildOptions `json:"InitialOptions" xml:"InitialOptions,xdefault"`,
    export resolve: (path: string, options: ResolveOptions) -> ResolveResult `json:"Resolve" xml:"Resolve,xdefault"`,
    export on_start: (callback: () -> (OnStartResult, Error)) -> unit `json:"OnStart" xml:"OnStart,xdefault"`,
    export on_end: (callback: (result: &BuildResult) -> (OnEndResult, Error)) -> unit `json:"OnEnd" xml:"OnEnd,xdefault"`,
    export on_resolve: (options: OnResolveOptions, callback: (OnResolveArgs) -> (OnResolveResult, Error)) -> unit `json:"OnResolve" xml:"OnResolve,xdefault"`,
    export on_load: (options: OnLoadOptions, callback: (OnLoadArgs) -> (OnLoadResult, Error)) -> unit `json:"OnLoad" xml:"OnLoad,xdefault"`,
    export on_dispose: (callback: () -> unit) -> unit `json:"OnDispose" xml:"OnDispose,xdefault"`,
}

// Documentation: https://esbuild.github.io/plugins/#resolve-options
export struct ResolveOptions {
    export plugin_name: string `json:"PluginName" xml:"PluginName,xdefault"`,
    export importer: string `json:"Importer" xml:"Importer,xdefault"`,
    export namespace: string `json:"Namespace" xml:"Namespace,xdefault"`,
    export resolve_dir: string `json:"ResolveDir" xml:"ResolveDir,xdefault"`,
    export kind: ResolveKind `json:"Kind" xml:"Kind,xdefault"`,
    export plugin_data: any `json:"PluginData" xml:"PluginData,xdefault"`,
}

// Documentation: https://esbuild.github.io/plugins/#resolve-results
export struct ResolveResult {
    export errors: [Message] `json:"Errors" xml:"Errors,xdefault"`,
    export warnings: [Message] `json:"Warnings" xml:"Warnings,xdefault"`,
    export path: string `json:"Path" xml:"Path,xdefault"`,
    export external: boolean `json:"External" xml:"External,xdefault"`,
    export side_effects: boolean `json:"SideEffects" xml:"SideEffects,xdefault"`,
    export namespace: string `json:"Namespace" xml:"Namespace,xdefault"`,
    export suffix: string `json:"Suffix" xml:"Suffix,xdefault"`,
    export plugin_data: any `json:"PluginData" xml:"PluginData,xdefault"`,
}

export struct OnStartResult {
    export errors: [Message] `json:"Errors" xml:"Errors,xdefault"`,
    export warnings: [Message] `json:"Warnings" xml:"Warnings,xdefault"`,
}

export struct OnEndResult {
    export errors: [Message] `json:"Errors" xml:"Errors,xdefault"`,
    export warnings: [Message] `json:"Warnings" xml:"Warnings,xdefault"`,
}

// Documentation: https://esbuild.github.io/plugins/#on-resolve-options
export struct OnResolveOptions {
    export filter: string `json:"Filter" xml:"Filter,xdefault"`,
    export namespace: string `json:"Namespace" xml:"Namespace,xdefault"`,
}

// Documentation: https://esbuild.github.io/plugins/#on-resolve-arguments
export struct OnResolveArgs {
    export path: string `json:"Path" xml:"Path,xdefault"`,
    export importer: string `json:"Importer" xml:"Importer,xdefault"`,
    export namespace: string `json:"Namespace" xml:"Namespace,xdefault"`,
    export resolve_dir: string `json:"ResolveDir" xml:"ResolveDir,xdefault"`,
    export kind: ResolveKind `json:"Kind" xml:"Kind,xdefault"`,
    export plugin_data: any `json:"PluginData" xml:"PluginData,xdefault"`,
}

// Documentation: https://esbuild.github.io/plugins/#on-resolve-results
export struct OnResolveResult {
    export plugin_name: string `json:"PluginName" xml:"PluginName,xdefault"`,
    export errors: [Message] `json:"Errors" xml:"Errors,xdefault"`,
    export warnings: [Message] `json:"Warnings" xml:"Warnings,xdefault"`,
    export path: string `json:"Path" xml:"Path,xdefault"`,
    export external: boolean `json:"External" xml:"External,xdefault"`,
    export side_effects: SideEffects `json:"SideEffects" xml:"SideEffects,xdefault"`,
    export namespace: string `json:"Namespace" xml:"Namespace,xdefault"`,
    export suffix: string `json:"Suffix" xml:"Suffix,xdefault"`,
    export plugin_data: any `json:"PluginData" xml:"PluginData,xdefault"`,
    export watch_files: [string] `json:"WatchFiles" xml:"WatchFiles,xdefault"`,
    export watch_dirs: [string] `json:"WatchDirs" xml:"WatchDirs,xdefault"`,
}

// Documentation: https://esbuild.github.io/plugins/#on-load-options
export struct OnLoadOptions {
    export filter: string `json:"Filter" xml:"Filter,xdefault"`,
    export namespace: string `json:"Namespace" xml:"Namespace,xdefault"`,
}

// Documentation: https://esbuild.github.io/plugins/#on-load-arguments
export struct OnLoadArgs {
    export path: string `json:"Path" xml:"Path,xdefault"`,
    export namespace: string `json:"Namespace" xml:"Namespace,xdefault"`,
    export suffix: string `json:"Suffix" xml:"Suffix,xdefault"`,
    export plugin_data: any `json:"PluginData" xml:"PluginData,xdefault"`,
}

// Documentation: https://esbuild.github.io/plugins/#on-load-results
export struct OnLoadResult {
    export plugin_name: string `json:"PluginName" xml:"PluginName,xdefault"`,
    export errors: [Message] `json:"Errors" xml:"Errors,xdefault"`,
    export warnings: [Message] `json:"Warnings" xml:"Warnings,xdefault"`,
    export contents: &string `json:"Contents" xml:"Contents,xdefault"`,
    export resolve_dir: string `json:"ResolveDir" xml:"ResolveDir,xdefault"`,
    export loader: Loader `json:"Loader" xml:"Loader,xdefault"`,
    export plugin_data: any `json:"PluginData" xml:"PluginData,xdefault"`,
    export watch_files: [string] `json:"WatchFiles" xml:"WatchFiles,xdefault"`,
    export watch_dirs: [string] `json:"WatchDirs" xml:"WatchDirs,xdefault"`,
}

export type ResolveKind = uint8

export const RESOLVE_NONE: ResolveKind = 0
export const RESOLVE_ENTRY_POINT: ResolveKind = 1
export const RESOLVE_JS_IMPORT_STATEMENT: ResolveKind = 2
export const RESOLVE_JS_REQUIRE_CALL: ResolveKind = 3
export const RESOLVE_JS_DYNAMIC_IMPORT: ResolveKind = 4
export const RESOLVE_JS_REQUIRE_RESOLVE: ResolveKind = 5
export const RESOLVE_CSS_IMPORT_RULE: ResolveKind = 6
export const RESOLVE_CSSURL_TOKEN: ResolveKind = 7

export type MessageKind = uint8

export const ERROR_MESSAGE: MessageKind = 0
export const WARNING_MESSAGE: MessageKind = 1

export struct FormatMessagesOptions {
    export terminal_width: integer `json:"TerminalWidth" xml:"TerminalWidth,xdefault"`,
    export kind: MessageKind `json:"Kind" xml:"Kind,xdefault"`,
    export color: boolean `json:"Color" xml:"Color,xdefault"`,
}

export function format_messages(msgs: [Message], opts: FormatMessagesOptions) -> [string] {
    return format_msgs_impl(msgs, opts)
}

export struct AnalyzeMetafileOptions {
    export color: boolean `json:"Color" xml:"Color,xdefault"`,
    export verbose: boolean `json:"Verbose" xml:"Verbose,xdefault"`,
}

// Documentation: https://esbuild.github.io/api/#analyze
export function analyze_metafile(metafile: string, opts: AnalyzeMetafileOptions) -> string {
    return analyze_metafile_impl(metafile, opts)
}
