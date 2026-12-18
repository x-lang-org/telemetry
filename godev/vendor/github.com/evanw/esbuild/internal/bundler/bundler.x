module bundler

import bytes
import encoding.base32
import encoding.base64
import fmt
import math.rand
import net.http
import sort
import strings
import sync
import syscall
import time
import unicode
import unicode.utf8
import "github.com/evanw/esbuild/internal/ast"
import "github.com/evanw/esbuild/internal/cache"
import "github.com/evanw/esbuild/internal/compat"
import "github.com/evanw/esbuild/internal/config"
import "github.com/evanw/esbuild/internal/css_parser"
import "github.com/evanw/esbuild/internal/fs"
import "github.com/evanw/esbuild/internal/graph"
import "github.com/evanw/esbuild/internal/helpers"
import "github.com/evanw/esbuild/internal/js_ast"
import "github.com/evanw/esbuild/internal/js_lexer"
import "github.com/evanw/esbuild/internal/js_parser"
import "github.com/evanw/esbuild/internal/logger"
import "github.com/evanw/esbuild/internal/resolver"
import "github.com/evanw/esbuild/internal/runtime"
import "github.com/evanw/esbuild/internal/sourcemap"
import "github.com/evanw/esbuild/internal/xxhash"

struct ScannerFile {
    json_metadata_chunk: string,
    plugin_data: any,
    input_file: graph::InputFile,
}

// This is data related to source maps. It's computed in parallel with linking
// and must be ready by the time printing happens. This is beneficial because
// it is somewhat expensive to produce.
export struct DataForSourceMap {
    export line_offset_tables: [sourcemap::LineOffsetTable] `json:"LineOffsetTables" xml:"LineOffsetTables,xdefault"`,
    export quoted_contents: [[byte]] `json:"QuotedContents" xml:"QuotedContents,xdefault"`,
}

export struct Bundle {
    unique_key_prefix: string,
    fs: fs::FS,
    res: &resolver::Resolver,
    files: [ScannerFile],
    entry_points: [graph::EntryPoint],
    options: config::Options,
}

struct ParseArgs {
    fs: fs::FS,
    log: logger::Log,
    res: &resolver::Resolver,
    caches: &cache::CacheSet,
    pretty_path: string,
    import_source: &logger::Source,
    side_effects: graph::SideEffects,
    plugin_data: any,
    results: Channel<ParseResult>,
    inject: Channel<config::InjectedFile>,
    unique_key_prefix: string,
    key_path: logger::Path,
    options: config::Options,
    import_path_range: logger::Range,
    source_index: uint32,
    skip_resolve: boolean,
}

struct ParseResult {
    resolve_results: [&resolver::ResolveResult],
    file: ScannerFile,
    tla_check: TlaCheck,
    ok: boolean,
}

struct TlaCheck {
    parent: ast::Index32,
    depth: uint32,
    import_record_index: uint32,
}

function parse_file(mutable args: ParseArgs) {
    let mutable source = logger::Source { index: args.source_index, key_path: args.key_path, pretty_path: args.pretty_path, identifier_name: js_ast::generate_non_unique_name_from_path(args.key_path.text) }
    let mutable loader: config::Loader = 0
    let mutable abs_resolve_dir: string = ""
    let mutable plugin_name: string = ""
    let mutable plugin_data: any = nil
    {
        let stdin = args.options.stdin
        if stdin != nil {
            source.contents = stdin.contents
            loader = stdin.loader
            if loader == config::LOADER_NONE {
                loader = config::LOADER_JS
            }
            abs_resolve_dir = args.options.stdin.abs_resolve_dir
        } else {
            let (mutable result, ok) = run_on_load_plugins(args.options.plugins, args.res, args.fs, &args.caches.fs_cache, args.log, &source, args.import_source, args.import_path_range, args.plugin_data, args.options.watch_mode)
            if not ok {
                if args.inject != nil {
                    args.inject.send(config::InjectedFile { source: source })
                }
                args.results.send(ParseResult {})
                return
            }
            loader = result.loader
            abs_resolve_dir = result.abs_resolve_dir
            plugin_name = result.plugin_name
            plugin_data = result.plugin_data
        }
    }
    let (_, base, ext) = logger::platform_independent_path_dir_base_ext(source.key_path.text)
    if loader == config::LOADER_DEFAULT {
        loader = loader_from_file_extension(args.options.extension_to_loader, base + ext)
    }
    if loader == config::LOADER_EMPTY {
        source.contents = ""
    }
    let mutable result_1 = ParseResult { file: ScannerFile { input_file: graph::InputFile { source: source, loader: loader, side_effects: args.side_effects }, plugin_data: plugin_data } }
    defer function() {
        let r = recover()
        if r != nil {
            args.log.add_error_with_notes(nil, logger::Range {}, fmt::sprintf("panic: %v (while parsing %q)", r, source.pretty_path), ([logger::MsgData]) { logger::MsgData { text: helpers::pretty_printed_stack() } })
            args.results.send(result_1)
        }
    }()
    when loader is {
        config::LOADER_JS | config::LOADER_EMPTY => {
            let (mutable ast_1, ok_1) = args.caches.js_cache.parse(args.log, source, js_parser::options_from_config(&args.options))
            if ast_1.parts.length() <= 1 {
                result_1.file.input_file.side_effects.kind = graph::NO_SIDE_EFFECTS_EMPTY_AST
            }
            result_1.file.input_file.repr = &graph::JSRepr { ast: ast_1 }
            result_1.ok = ok_1
        }
        config::LOADER_JSX => {
            args.options.jsx.parse = true
            let (mutable ast_2, ok_2) = args.caches.js_cache.parse(args.log, source, js_parser::options_from_config(&args.options))
            if ast_2.parts.length() <= 1 {
                result_1.file.input_file.side_effects.kind = graph::NO_SIDE_EFFECTS_EMPTY_AST
            }
            result_1.file.input_file.repr = &graph::JSRepr { ast: ast_2 }
            result_1.ok = ok_2
        }
        config::LOADER_TS | config::LOADER_TS_NO_AMBIGUOUS_LESS_THAN => {
            args.options.ts.parse = true
            args.options.ts.no_ambiguous_less_than = loader == config::LOADER_TS_NO_AMBIGUOUS_LESS_THAN
            let (mutable ast_3, ok_3) = args.caches.js_cache.parse(args.log, source, js_parser::options_from_config(&args.options))
            if ast_3.parts.length() <= 1 {
                result_1.file.input_file.side_effects.kind = graph::NO_SIDE_EFFECTS_EMPTY_AST
            }
            result_1.file.input_file.repr = &graph::JSRepr { ast: ast_3 }
            result_1.ok = ok_3
        }
        config::LOADER_TSX => {
            args.options.ts.parse = true
            args.options.jsx.parse = true
            let (mutable ast_4, ok_4) = args.caches.js_cache.parse(args.log, source, js_parser::options_from_config(&args.options))
            if ast_4.parts.length() <= 1 {
                result_1.file.input_file.side_effects.kind = graph::NO_SIDE_EFFECTS_EMPTY_AST
            }
            result_1.file.input_file.repr = &graph::JSRepr { ast: ast_4 }
            result_1.ok = ok_4
        }
        config::LOADER_CSS => {
            let mutable ast_5 = args.caches.css_cache.parse(args.log, source, css_parser::Options { minify_syntax: args.options.minify_syntax, minify_whitespace: args.options.minify_whitespace, unsupported_css_features: args.options.unsupported_css_features, original_target_env: args.options.original_target_env })
            result_1.file.input_file.repr = &graph::CSSRepr { ast: ast_5 }
            result_1.ok = true
        }
        config::LOADER_JSON => {
            let (expr, ok_5) = args.caches.json_cache.parse(args.log, source, js_parser::JSONOptions {})
            let mutable ast_6 = js_parser::lazy_export_ast(args.log, source, js_parser::options_from_config(&args.options), expr, "")
            if plugin_name != "" {
                result_1.file.input_file.side_effects.kind = graph::NO_SIDE_EFFECTS_PURE_DATA_FROM_PLUGIN
            } else {
                result_1.file.input_file.side_effects.kind = graph::NO_SIDE_EFFECTS_PURE_DATA
            }
            result_1.file.input_file.repr = &graph::JSRepr { ast: ast_6 }
            result_1.ok = ok_5
        }
        config::LOADER_TEXT => {
            let encoded = base64::std_encoding.encode_to_string((source.contents as [byte]))
            let expr_1 = js_ast::Expr { data: &js_ast::EString { value: helpers::string_to_utf16(source.contents) } }
            let mutable ast_7 = js_parser::lazy_export_ast(args.log, source, js_parser::options_from_config(&args.options), expr_1, "")
            ast_7.url_for_css = "data:text/plain;base64," + encoded
            if plugin_name != "" {
                result_1.file.input_file.side_effects.kind = graph::NO_SIDE_EFFECTS_PURE_DATA_FROM_PLUGIN
            } else {
                result_1.file.input_file.side_effects.kind = graph::NO_SIDE_EFFECTS_PURE_DATA
            }
            result_1.file.input_file.repr = &graph::JSRepr { ast: ast_7 }
            result_1.ok = true
        }
        config::LOADER_BASE64 => {
            let mime_type = guess_mime_type(ext, source.contents)
            let encoded_1 = base64::std_encoding.encode_to_string((source.contents as [byte]))
            let expr_2 = js_ast::Expr { data: &js_ast::EString { value: helpers::string_to_utf16(encoded_1) } }
            let mutable ast_8 = js_parser::lazy_export_ast(args.log, source, js_parser::options_from_config(&args.options), expr_2, "")
            ast_8.url_for_css = "data:" + mime_type + ";base64," + encoded_1
            if plugin_name != "" {
                result_1.file.input_file.side_effects.kind = graph::NO_SIDE_EFFECTS_PURE_DATA_FROM_PLUGIN
            } else {
                result_1.file.input_file.side_effects.kind = graph::NO_SIDE_EFFECTS_PURE_DATA
            }
            result_1.file.input_file.repr = &graph::JSRepr { ast: ast_8 }
            result_1.ok = true
        }
        config::LOADER_BINARY => {
            let encoded_2 = base64::std_encoding.encode_to_string((source.contents as [byte]))
            let expr_3 = js_ast::Expr { data: &js_ast::EString { value: helpers::string_to_utf16(encoded_2) } }
            let mutable helper = "__toBinary"
            if args.options.platform == config::PLATFORM_NODE {
                helper = "__toBinaryNode"
            }
            let mutable ast_9 = js_parser::lazy_export_ast(args.log, source, js_parser::options_from_config(&args.options), expr_3, helper)
            ast_9.url_for_css = "data:application/octet-stream;base64," + encoded_2
            if plugin_name != "" {
                result_1.file.input_file.side_effects.kind = graph::NO_SIDE_EFFECTS_PURE_DATA_FROM_PLUGIN
            } else {
                result_1.file.input_file.side_effects.kind = graph::NO_SIDE_EFFECTS_PURE_DATA
            }
            result_1.file.input_file.repr = &graph::JSRepr { ast: ast_9 }
            result_1.ok = true
        }
        config::LOADER_DATA_URL => {
            let mime_type_1 = guess_mime_type(ext, source.contents)
            let encoded_3 = base64::std_encoding.encode_to_string((source.contents as [byte]))
            let mutable url = fmt::sprintf("data:%s;base64,%s", mime_type_1, encoded_3)
            {
                let (percent_url, ok_6) = helpers::encode_string_as_percent_escaped_data_url(mime_type_1, source.contents)
                if ok_6 and (percent_url.length() < url.length()) {
                    url = percent_url
                }
            }
            let expr_4 = js_ast::Expr { data: &js_ast::EString { value: helpers::string_to_utf16(url) } }
            let mutable ast_10 = js_parser::lazy_export_ast(args.log, source, js_parser::options_from_config(&args.options), expr_4, "")
            ast_10.url_for_css = url
            if plugin_name != "" {
                result_1.file.input_file.side_effects.kind = graph::NO_SIDE_EFFECTS_PURE_DATA_FROM_PLUGIN
            } else {
                result_1.file.input_file.side_effects.kind = graph::NO_SIDE_EFFECTS_PURE_DATA
            }
            result_1.file.input_file.repr = &graph::JSRepr { ast: ast_10 }
            result_1.ok = true
        }
        config::LOADER_FILE => {
            let unique_key = fmt::sprintf("%sA%08d", args.unique_key_prefix, args.source_index)
            let unique_key_path = unique_key + source.key_path.ignored_suffix
            let expr_5 = js_ast::Expr { data: &js_ast::EString { value: helpers::string_to_utf16(unique_key_path) } }
            let mutable ast_11 = js_parser::lazy_export_ast(args.log, source, js_parser::options_from_config(&args.options), expr_5, "")
            ast_11.url_for_css = unique_key_path
            if plugin_name != "" {
                result_1.file.input_file.side_effects.kind = graph::NO_SIDE_EFFECTS_PURE_DATA_FROM_PLUGIN
            } else {
                result_1.file.input_file.side_effects.kind = graph::NO_SIDE_EFFECTS_PURE_DATA
            }
            result_1.file.input_file.repr = &graph::JSRepr { ast: ast_11 }
            result_1.ok = true
            result_1.file.input_file.unique_key_for_additional_file = unique_key
        }
        config::LOADER_COPY => {
            let unique_key_1 = fmt::sprintf("%sA%08d", args.unique_key_prefix, args.source_index)
            let unique_key_path_1 = unique_key_1 + source.key_path.ignored_suffix
            result_1.file.input_file.repr = &graph::CopyRepr { url_for_code: unique_key_path_1 }
            result_1.ok = true
            result_1.file.input_file.unique_key_for_additional_file = unique_key_1
        }
        _ => {
            let mutable message: string = ""
            if (source.key_path.namespace == "file") and (ext != "") {
                message = fmt::sprintf("No loader is configured for %q files: %s", ext, source.pretty_path)
            } else {
                message = fmt::sprintf("Do not know how to load path: %s", source.pretty_path)
            }
            let tracker = logger::make_line_column_tracker(args.import_source)
            args.log.add_error(&tracker, args.import_path_range, message)
        }
    }
    if result_1.ok {
        {
            let records_ptr = result_1.file.input_file.repr.import_records()
            if (args.options.mode == config::MODE_BUNDLE) and not args.skip_resolve and (records_ptr != nil) {
                let records = ([ast::ImportRecord])::with_length(0).extend(*records_ptr)
                *records_ptr = records
                result_1.resolve_results = ([&resolver::ResolveResult])::with_length(records.length())
                if records.length() > 0 {
                    let mutable resolver_cache = ({ast::ImportKind: {string: &resolver::ResolveResult}})::new()
                    let tracker_1 = logger::make_line_column_tracker(&source)
                    for import_record_index in 0..<records.length() {
                        let record = &records[import_record_index]
                        if record.source_index.is_valid() {
                            continue
                        }
                        if record.flags.has(ast::IS_UNUSED) {
                            continue
                        }
                        let (mutable cache_1, ok_7) = resolver_cache[record.kind]
                        if not ok_7 {
                            cache_1 = ({string: &resolver::ResolveResult})::new()
                            resolver_cache[record.kind] = cache_1
                        }
                        {
                            let (resolve_result, ok_8) = cache_1[record.path.text]
                            if ok_8 {
                                result_1.resolve_results[import_record_index] = resolve_result
                                continue
                            }
                        }
                        let (resolve_result_1, did_log_error, debug) = run_on_resolve_plugins(args.options.plugins, args.res, args.log, args.fs, &args.caches.fs_cache, &source, record.range, source.key_path, record.path.text, record.kind, abs_resolve_dir, plugin_data)
                        cache_1[record.path.text] = resolve_result_1
                        if record.kind == ast::IMPORT_REQUIRE_RESOLVE {
                            if (resolve_result_1 != nil) and resolve_result_1.is_external {
                                result_1.resolve_results[import_record_index] = resolve_result_1
                            } else if not record.flags.has(ast::HANDLES_IMPORT_ERRORS) {
                                args.log.add_id(logger::MSG_ID_BUNDLER_REQUIRE_RESOLVE_NOT_EXTERNAL, logger::WARNING, &tracker_1, record.range, fmt::sprintf("%q should be marked as external for use with \"require.resolve\"", record.path.text))
                            }
                            continue
                        }
                        if resolve_result_1 == nil {
                            if not did_log_error and not record.flags.has(ast::HANDLES_IMPORT_ERRORS) {
                                let (mutable text, suggestion, notes) = resolve_failure_error_text_suggestion_notes(args.res, record.path.text, record.kind, plugin_name, args.fs, abs_resolve_dir, args.options.platform, source.pretty_path, debug.modified_import_path)
                                debug.log_error_msg(args.log, &source, record.range, text, suggestion, notes)
                            } else if not did_log_error and record.flags.has(ast::HANDLES_IMPORT_ERRORS) {
                                args.log.add_id_with_notes(logger::MSG_ID_BUNDLER_IGNORED_DYNAMIC_IMPORT, logger::DEBUG, &tracker_1, record.range, fmt::sprintf("Importing %q was allowed even though it could not be resolved because dynamic import failures appear to be handled here:", record.path.text), ([logger::MsgData]) { tracker_1.msg_data(js_lexer::range_of_identifier(source, record.error_handler_loc), "The handler for dynamic import failures is here:") })
                            }
                            continue
                        }
                        result_1.resolve_results[import_record_index] = resolve_result_1
                    }
                }
            }
        }
        if loader.can_have_source_map() and (args.options.source_map != config::SOURCE_MAP_NONE) {
            let mutable source_map_comment: logger::Span = logger::Span {}
            when result_1.file.input_file.repr is {
                &graph::JSRepr as repr => {
                    source_map_comment = repr.ast.source_map_comment
                }
                &graph::CSSRepr as repr => {
                    source_map_comment = repr.ast.source_map_comment
                }
            }
            if source_map_comment.text != "" {
                let tracker_2 = logger::make_line_column_tracker(&source)
                {
                    let (path, contents) = extract_source_map_from_comment(args.log, args.fs, &args.caches.fs_cache, args.res, &source, &tracker_2, source_map_comment, abs_resolve_dir)
                    if contents != nil {
                        let pretty_path = resolver::pretty_path(args.fs, path)
                        let log = logger::new_defer_log(logger::DEFER_LOG_NO_VERBOSE_OR_DEBUG, args.log.overrides)
                        let mutable source_map = js_parser::parse_source_map(log, logger::Source { key_path: path, pretty_path: pretty_path, contents: *contents })
                        {
                            let msgs = log.done()
                            if msgs.length() > 0 {
                                let mutable text_1: string = ""
                                if path.namespace == "file" {
                                    text_1 = fmt::sprintf("The source map %q was referenced by the file %q here:", pretty_path, args.pretty_path)
                                } else {
                                    text_1 = fmt::sprintf("This source map came from the file %q here:", args.pretty_path)
                                }
                                let note = tracker_2.msg_data(source_map_comment.range, text_1)
                                for msg in msgs {
                                    msg.notes = msg.notes.appending(note)
                                    args.log.add_msg(msg)
                                }
                            }
                        }
                        if (source_map != nil) and (source_map.sources_content == nil) and not args.options.exclude_sources_content {
                            for source_1 in source_map.sources {
                                let mutable abs_path: string = ""
                                if args.fs.is_abs(source_1) {
                                    abs_path = source_1
                                } else if path.namespace == "file" {
                                    abs_path = args.fs.join(args.fs.dir(path.text), source_1)
                                } else {
                                    source_map.sources_content = source_map.sources_content.appending(sourcemap::SourceContent {})
                                    continue
                                }
                                let mutable source_content: sourcemap::SourceContent = sourcemap::SourceContent {}
                                {
                                    let (contents_1, err, _) = args.caches.fs_cache.read_file(args.fs, abs_path)
                                    if err == nil {
                                        source_content.value = helpers::string_to_utf16(contents_1)
                                    }
                                }
                                source_map.sources_content = source_map.sources_content.appending(source_content)
                            }
                        }
                        result_1.file.input_file.input_source_map = source_map
                    }
                }
            }
        }
    }
    if args.inject != nil {
        let mutable exports: [config::InjectableExport] = nil
        {
            let (repr_1, ok_9) = try_as<&graph::JSRepr>(result_1.file.input_file.repr)
            if ok_9 {
                let mutable aliases = ([string])::with_capacity(repr_1.ast.named_exports.length())
                for (alias_, _) in repr_1.ast.named_exports {
                    aliases = aliases.appending(alias_)
                }
                sort::strings(aliases)
                exports = ([config::InjectableExport])::with_length(aliases.length())
                for (i, alias__1) in aliases {
                    exports[i] = config::InjectableExport { alias: alias__1, loc: repr_1.ast.named_exports[alias__1].alias_loc }
                }
            }
        }
        let is_copy_loader = loader == config::LOADER_COPY
        if is_copy_loader and args.skip_resolve {
            args.log.add_error(nil, logger::Range {}, fmt::sprintf("Cannot inject %q with the \"copy\" loader without bundling enabled", source.pretty_path))
        }
        args.inject.send(config::InjectedFile { source: source, exports: exports, is_copy_loader: is_copy_loader })
    }
    args.results.send(result_1)
}

export function resolve_failure_error_text_suggestion_notes(res: &resolver::Resolver, mutable path: string, kind: ast::ImportKind, plugin_name: string, fs_1: fs::FS, abs_resolve_dir: string, platform: config::Platform, originating_file_path: string, modified_import_path: string) -> (string, string, [logger::MsgData]) {
    let mutable text: string = ""
    _ = text
    let mutable suggestion: string = ""
    _ = suggestion
    let mutable notes: [logger::MsgData] = nil
    _ = notes
    if modified_import_path != "" {
        text = fmt::sprintf("Could not resolve %q (originally %q)", modified_import_path, path)
        notes = notes.appending(logger::MsgData { text: fmt::sprintf("The path %q was remapped to %q using the alias feature, which then couldn't be resolved. " + "Keep in mind that import path aliases are resolved in the current working directory.", path, modified_import_path) })
        path = modified_import_path
    } else {
        text = fmt::sprintf("Could not resolve %q", path)
    }
    let mutable hint = ""
    if resolver::is_package_path(path) and not fs_1.is_abs(path) {
        hint = fmt::sprintf("You can mark the path %q as external to exclude it from the bundle, which will remove this error.", path)
        if kind == ast::IMPORT_REQUIRE {
            hint += " You can also surround this \"require\" call with a try/catch block to handle this failure at run-time instead of bundle-time."
        } else if kind == ast::IMPORT_DYNAMIC {
            hint += " You can also add \".catch()\" here to handle this failure at run-time instead of bundle-time."
        }
        if (plugin_name == "") and not fs_1.is_abs(path) {
            {
                let (query, _) = res.probe_resolve_package_as_relative(abs_resolve_dir, path, kind)
                if query != nil {
                    hint = fmt::sprintf("Use the relative path %q to reference the file %q. " + "Without the leading \"./\", the path %q is being interpreted as a package path instead.", "./" + path, resolver::pretty_path(fs_1, query.path_pair.primary), path)
                    suggestion = (helpers::quote_for_json("./" + path, false) as string)
                }
            }
        }
    }
    if platform != config::PLATFORM_NODE {
        let mutable pkg = path
        if strings::has_prefix(pkg, "node:") {
            pkg = pkg[5..]
        }
        if resolver::built_in_node_modules[pkg] {
            let mutable how: string = ""
            when logger::api is {
                logger::CLIAPI => {
                    how = "--platform=node"
                }
                logger::JSAPI => {
                    how = "platform: 'node'"
                }
                logger::GO_API => {
                    how = "Platform: api.PlatformNode"
                }
            }
            hint = fmt::sprintf("The package %q wasn't found on the file system but is built into node. " + "Are you trying to bundle for node? You can use %q to do that, which will remove this error.", path, how)
        }
    }
    if (abs_resolve_dir == "") and (plugin_name != "") {
        let mutable where = ""
        if originating_file_path != "" {
            where = fmt::sprintf(" for the file %q", originating_file_path)
        }
        hint = fmt::sprintf("The plugin %q didn't set a resolve directory%s, " + "so esbuild did not search for %q on the file system.", plugin_name, where, path)
    }
    if hint != "" {
        if modified_import_path != "" {
            notes = notes.appending(logger::MsgData {})
            suggestion = ""
        }
        notes = notes.appending(logger::MsgData { text: hint })
    }
    return (text, suggestion, notes)
}

function is_ascii_only(text: string) -> boolean {
    for c in text {
        if (c < 0x20) or (c > 0x7E) {
            return false
        }
    }
    return true
}

function guess_mime_type(extension: string, contents: string) -> string {
    let mutable mime_type = helpers::mime_type_by_extension(extension)
    if mime_type == "" {
        mime_type = http::detect_content_type((contents as [byte]))
    }
    return strings::replace_all(mime_type, "; ", ";")
}

function extract_source_map_from_comment(log: logger::Log, fs_1: fs::FS, fs_cache: &cache::FSCache, res: &resolver::Resolver, source: &logger::Source, tracker: &logger::LineColumnTracker, comment: logger::Span, abs_resolve_dir: string) -> (logger::Path, &string) {
    {
        let (parsed, ok) = resolver::parse_data_url(comment.text)
        if ok {
            {
                let (contents, err) = parsed.decode_data()
                if err == nil {
                    return (logger::Path { text: source.pretty_path, ignored_suffix: "#sourceMappingURL" }, &contents)
                } else {
                    log.add_id(logger::MSG_ID_SOURCE_MAP_UNSUPPORTED_SOURCE_MAP_COMMENT, logger::WARNING, tracker, comment.range, fmt::sprintf("Unsupported source map comment: %s", err.error()))
                    return (logger::Path {}, nil)
                }
            }
        }
    }
    if abs_resolve_dir != "" {
        let abs_path = fs_1.join(abs_resolve_dir, comment.text)
        let path = logger::Path { text: abs_path, namespace: "file" }
        let (contents_1, err_1, original_error) = fs_cache.read_file(fs_1, abs_path)
        if (log.level <= logger::LEVEL_DEBUG) and (original_error != nil) {
            log.add_id(logger::MSG_ID_NONE, logger::DEBUG, tracker, comment.range, fmt::sprintf("Failed to read file %q: %s", resolver::pretty_path(fs_1, path), original_error.error()))
        }
        if err_1 != nil {
            let mutable kind = logger::WARNING
            if err_1 == syscall::ENOENT {
                kind = logger::DEBUG
            }
            log.add_id(logger::MSG_ID_SOURCE_MAP_MISSING_SOURCE_MAP, kind, tracker, comment.range, fmt::sprintf("Cannot read file %q: %s", resolver::pretty_path(fs_1, path), err_1.error()))
            return (logger::Path {}, nil)
        }
        return (path, &contents_1)
    }
    return (logger::Path {}, nil)
}

function sanitize_location(fs_1: fs::FS, mutable loc: &logger::MsgLocation) {
    if loc != nil {
        if loc.namespace == "" {
            loc.namespace = "file"
        }
        if loc.file != "" {
            loc.file = resolver::pretty_path(fs_1, logger::Path { text: loc.file, namespace: loc.namespace })
        }
    }
}

function log_plugin_messages(fs_1: fs::FS, log: logger::Log, name: string, msgs: [logger::Msg], thrown: Error, import_source: &logger::Source, import_path_range: logger::Range) -> boolean {
    let mutable did_log_error = false
    let tracker = logger::make_line_column_tracker(import_source)
    for msg in msgs {
        if msg.plugin_name == "" {
            msg.plugin_name = name
        }
        if msg.kind == logger::ERROR {
            did_log_error = true
        }
        for note in msg.notes {
            sanitize_location(fs_1, note.location)
        }
        if msg.data.location == nil {
            msg.data.location = tracker.msg_location_or_nil(import_path_range)
        } else {
            sanitize_location(fs_1, msg.data.location)
            if import_source != nil {
                if msg.data.location.file == "" {
                    msg.data.location.file = import_source.pretty_path
                }
                msg.notes = msg.notes.appending(tracker.msg_data(import_path_range, fmt::sprintf("The plugin %q was triggered by this import", name)))
            }
        }
        log.add_msg(msg)
    }
    if thrown != nil {
        did_log_error = true
        let text = thrown.error()
        log.add_msg(logger::Msg { plugin_name: name, kind: logger::ERROR, data: logger::MsgData { text: text, location: tracker.msg_location_or_nil(import_path_range), user_detail: thrown } })
    }
    return did_log_error
}

export function run_on_resolve_plugins(plugins: [config::Plugin], res: &resolver::Resolver, log: logger::Log, fs_1: fs::FS, fs_cache: &cache::FSCache, import_source: &logger::Source, import_path_range: logger::Range, importer: logger::Path, path: string, kind: ast::ImportKind, abs_resolve_dir: string, plugin_data: any) -> (&resolver::ResolveResult, boolean, resolver::DebugMeta) {
    let resolver_args = config::OnResolveArgs { path: path, resolve_dir: abs_resolve_dir, kind: kind, plugin_data: plugin_data, importer: importer }
    let apply_path = logger::Path { text: path, namespace: importer.namespace }
    let tracker = logger::make_line_column_tracker(import_source)
    for plugin in plugins {
        for on_resolve in plugin.on_resolve {
            if not config::plugin_applies_to_path(apply_path, on_resolve.filter, on_resolve.namespace) {
                continue
            }
            let mutable result = on_resolve.callback(resolver_args)
            let mutable plugin_name = result.plugin_name
            if plugin_name == "" {
                plugin_name = plugin.name
            }
            let did_log_error = log_plugin_messages(fs_1, log, plugin_name, result.msgs, result.thrown_error, import_source, import_path_range)
            for file in result.abs_watch_files {
                fs_cache.read_file(fs_1, file)
            }
            for dir in result.abs_watch_dirs {
                {
                    let (entries, err, _) = fs_1.read_directory(dir)
                    if err == nil {
                        entries.sorted_keys()
                    }
                }
            }
            if did_log_error {
                return (nil, true, resolver::DebugMeta {})
            }
            let ns_from_plugin = result.path.namespace
            if (result.path.namespace == "") and not result.external {
                result.path.namespace = "file"
            }
            if result.path.text == "" {
                if result.external {
                    result.path = logger::Path { text: path }
                } else {
                    continue
                }
            }
            if (result.path.namespace == "file") and not fs_1.is_abs(result.path.text) {
                if ns_from_plugin == "file" {
                    log.add_error(&tracker, import_path_range, fmt::sprintf("Plugin %q returned a path in the \"file\" namespace that is not an absolute path: %s", plugin_name, result.path.text))
                } else {
                    log.add_error(&tracker, import_path_range, fmt::sprintf("Plugin %q returned a non-absolute path: %s (set a namespace if this is not a file path)", plugin_name, result.path.text))
                }
                return (nil, true, resolver::DebugMeta {})
            }
            let mutable side_effects_data: &resolver::SideEffectsData = nil
            if result.is_side_effect_free {
                side_effects_data = &resolver::SideEffectsData { plugin_name: plugin_name }
            }
            return (&resolver::ResolveResult { path_pair: resolver::PathPair { primary: result.path }, is_external: result.external, plugin_data: result.plugin_data, primary_side_effects_data: side_effects_data }, false, resolver::DebugMeta {})
        }
    }
    let (mutable result_1, debug) = res.resolve(abs_resolve_dir, path, kind)
    if (result_1 != nil) and (result_1.different_case != nil) and not helpers::is_inside_node_modules(abs_resolve_dir) {
        let diff_case = *result_1.different_case
        log.add_id(logger::MSG_ID_BUNDLER_DIFFERENT_PATH_CASE, logger::WARNING, &tracker, import_path_range, fmt::sprintf("Use %q instead of %q to avoid issues with case-sensitive file systems", resolver::pretty_path(fs_1, logger::Path { text: fs_1.join(diff_case.dir, diff_case.actual), namespace: "file" }), resolver::pretty_path(fs_1, logger::Path { text: fs_1.join(diff_case.dir, diff_case.query), namespace: "file" })))
    }
    return (result_1, false, debug)
}

struct LoaderPluginResult {
    plugin_data: any,
    abs_resolve_dir: string,
    plugin_name: string,
    loader: config::Loader,
}

function run_on_load_plugins(plugins: [config::Plugin], res: &resolver::Resolver, fs_1: fs::FS, fs_cache: &cache::FSCache, log: logger::Log, mutable source: &logger::Source, import_source: &logger::Source, import_path_range: logger::Range, plugin_data: any, is_watch_mode: boolean) -> (LoaderPluginResult, boolean) {
    let loader_args = config::OnLoadArgs { path: source.key_path, plugin_data: plugin_data }
    let tracker = logger::make_line_column_tracker(import_source)
    for plugin in plugins {
        for on_load in plugin.on_load {
            if not config::plugin_applies_to_path(source.key_path, on_load.filter, on_load.namespace) {
                continue
            }
            let mutable result = on_load.callback(loader_args)
            let mutable plugin_name = result.plugin_name
            if plugin_name == "" {
                plugin_name = plugin.name
            }
            let did_log_error = log_plugin_messages(fs_1, log, plugin_name, result.msgs, result.thrown_error, import_source, import_path_range)
            for file in result.abs_watch_files {
                fs_cache.read_file(fs_1, file)
            }
            for dir in result.abs_watch_dirs {
                {
                    let (entries, err, _) = fs_1.read_directory(dir)
                    if err == nil {
                        entries.sorted_keys()
                    }
                }
            }
            if did_log_error {
                if is_watch_mode and (source.key_path.namespace == "file") {
                    fs_cache.read_file(fs_1, source.key_path.text)
                }
                return (LoaderPluginResult {}, false)
            }
            if result.contents == nil {
                continue
            }
            source.contents = *result.contents
            let mutable loader = result.loader
            if loader == config::LOADER_NONE {
                loader = config::LOADER_JS
            }
            if (result.abs_resolve_dir == "") and (source.key_path.namespace == "file") {
                result.abs_resolve_dir = fs_1.dir(source.key_path.text)
            }
            if is_watch_mode and (source.key_path.namespace == "file") {
                fs_cache.read_file(fs_1, source.key_path.text)
            }
            return (LoaderPluginResult { loader: loader, abs_resolve_dir: result.abs_resolve_dir, plugin_name: plugin_name, plugin_data: result.plugin_data }, true)
        }
    }
    if source.key_path.is_disabled() {
        return (LoaderPluginResult { loader: config::LOADER_EMPTY }, true)
    }
    if source.key_path.namespace == "file" {
        {
            let (contents, err_1, original_error) = fs_cache.read_file(fs_1, source.key_path.text)
            if err_1 == nil {
                source.contents = contents
                return (LoaderPluginResult { loader: config::LOADER_DEFAULT, abs_resolve_dir: fs_1.dir(source.key_path.text) }, true)
            } else {
                if (log.level <= logger::LEVEL_DEBUG) and (original_error != nil) {
                    log.add_id(logger::MSG_ID_NONE, logger::DEBUG, nil, logger::Range {}, fmt::sprintf("Failed to read file %q: %s", source.key_path.text, original_error.error()))
                }
                if err_1 == syscall::ENOENT {
                    log.add_error(&tracker, import_path_range, fmt::sprintf("Could not read from file: %s", source.key_path.text))
                    return (LoaderPluginResult {}, false)
                } else {
                    log.add_error(&tracker, import_path_range, fmt::sprintf("Cannot read file %q: %s", resolver::pretty_path(fs_1, source.key_path), err_1.error()))
                    return (LoaderPluginResult {}, false)
                }
            }
        }
    }
    if source.key_path.namespace == "dataurl" {
        {
            let (parsed, ok) = resolver::parse_data_url(source.key_path.text)
            if ok {
                {
                    let mime_type = parsed.decode_mime_type()
                    if mime_type != resolver::MIME_TYPE_UNSUPPORTED {
                        {
                            let (contents_1, err_2) = parsed.decode_data()
                            if err_2 != nil {
                                log.add_error(&tracker, import_path_range, fmt::sprintf("Could not load data URL: %s", err_2.error()))
                                return (LoaderPluginResult { loader: config::LOADER_NONE }, true)
                            } else {
                                source.contents = contents_1
                                when mime_type is {
                                    resolver::MIME_TYPE_TEXT_CSS => {
                                        return (LoaderPluginResult { loader: config::LOADER_CSS }, true)
                                    }
                                    resolver::MIME_TYPE_TEXT_JAVA_SCRIPT => {
                                        return (LoaderPluginResult { loader: config::LOADER_JS }, true)
                                    }
                                    resolver::MIME_TYPE_APPLICATION_JSON => {
                                        return (LoaderPluginResult { loader: config::LOADER_JSON }, true)
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
    return (LoaderPluginResult { loader: config::LOADER_NONE }, true)
}

function loader_from_file_extension(extension_to_loader: {string: config::Loader}, mutable base: string) -> config::Loader {
    {
        let mutable i = strings::index_byte(base, '.')
        if i != -1 {
            loop {
                {
                    let (loader, ok) = extension_to_loader[base[i..]]
                    if ok {
                        return loader
                    }
                }
                base = base[i + 1..]
                i = strings::index_byte(base, '.')
                if i == -1 {
                    break
                }
            }
        } else {
            {
                let (loader_1, ok_1) = extension_to_loader[""]
                if ok_1 {
                    return loader_1
                }
            }
        }
    }
    return config::LOADER_NONE
}

// Identify the path by its lowercase absolute path name with Windows-specific
// slashes substituted for standard slashes. This should hopefully avoid path
// issues on Windows where multiple different paths can refer to the same
// underlying file.
function canonical_file_system_path_for_windows(abs_path: string) -> string {
    return strings::replace_all(strings::to_lower(abs_path), "\\", "/")
}

export function hash_for_file_name(hash_bytes: [byte]) -> string {
    return base32::std_encoding.encode_to_string(hash_bytes)[..<8]
}

struct Scanner {
    log: logger::Log,
    fs: fs::FS,
    res: &resolver::Resolver,
    caches: &cache::CacheSet,
    timer: &helpers::Timer,
    unique_key_prefix: string,
    results: [ParseResult],
    visited: {logger::Path: VisitedFile},
    result_channel: Channel<ParseResult>,
    options: config::Options,
    remaining: integer,
}

struct VisitedFile {
    source_index: uint32,
}

export struct EntryPoint {
    export input_path: string `json:"InputPath" xml:"InputPath,xdefault"`,
    export output_path: string `json:"OutputPath" xml:"OutputPath,xdefault"`,
    export input_path_in_file_namespace: boolean `json:"InputPathInFileNamespace" xml:"InputPathInFileNamespace,xdefault"`,
}

function generate_unique_key_prefix() -> (string, Error) {
    let data: [byte; 12] = ([byte; 12])::zero()
    rand::seed(time::now().unix_nano())
    {
        let (_, err) = rand::read(data[..])
        if err != nil {
            return ("", err)
        }
    }
    return (base64::url_encoding.encode_to_string(data[..]), nil)
}

// This creates a bundle by scanning over the whole module graph starting from
// the entry points until all modules are reached. Each module has some number
// of import paths which are resolved to module identifiers (i.e. "onResolve"
// in the plugin API). Each unique module identifier is loaded once (i.e.
// "onLoad" in the plugin API).
export function scan_bundle(log: logger::Log, fs_1: fs::FS, caches: &cache::CacheSet, entry_points: [EntryPoint], options: config::Options, timer: &helpers::Timer) -> Bundle {
    timer.begin("Scan phase")
    defer timer.end("Scan phase")
    apply_option_defaults(&options)
    timer.begin("On-start callbacks")
    let on_start_wait_group = sync::WaitGroup {}
    for plugin in options.plugins {
        for on_start in plugin.on_start {
            on_start_wait_group.add(1)
            concurrently { function(plugin_1: config::Plugin, on_start_1: config::OnStart) {
                    let result = on_start_1.callback()
                    log_plugin_messages(fs_1, log, plugin_1.name, result.msgs, result.thrown_error, nil, logger::Range {})
                    on_start_wait_group.done()
                }(plugin, on_start) }
        }
    }
    let (unique_key_prefix, err) = generate_unique_key_prefix()
    if err != nil {
        log.add_error(nil, logger::Range {}, fmt::sprintf("Failed to read from randomness source: %s", err.error()))
    }
    let mutable s = Scanner { log: log, fs: fs_1, res: resolver::new_resolver(fs_1, log, caches, options), caches: caches, options: options, timer: timer, results: ([ParseResult])::with_capacity(caches.source_index_cache.len_hint()), visited: ({logger::Path: VisitedFile})::new(), result_channel: Channel<ParseResult>::new(), unique_key_prefix: unique_key_prefix }
    s.results = s.results.appending(ParseResult {})
    s.remaining += 1
    concurrently { function() {
        let (source, ast_1, ok) = global_runtime_cache.parse_runtime(&options)
        s.result_channel.send(ParseResult { file: ScannerFile { input_file: graph::InputFile { source: source, repr: &graph::JSRepr { ast: ast_1 } } }, ok: ok })
    }() }
    on_start_wait_group.wait()
    timer.end("On-start callbacks")
    if options.cancel_flag.did_cancel() {
        return Bundle { options: options }
    }
    s.preprocess_injected_files()
    if options.cancel_flag.did_cancel() {
        return Bundle { options: options }
    }
    let entry_point_meta = s.add_entry_points(entry_points)
    if options.cancel_flag.did_cancel() {
        return Bundle { options: options }
    }
    s.scan_all_dependencies()
    if options.cancel_flag.did_cancel() {
        return Bundle { options: options }
    }
    let files = s.process_scanned_files(entry_point_meta)
    if options.cancel_flag.did_cancel() {
        return Bundle { options: options }
    }
    return Bundle { fs: fs_1, res: s.res, files: files, entry_points: entry_point_meta, unique_key_prefix: unique_key_prefix, options: s.options }
}

type InputKind = uint8

const INPUT_KIND_NORMAL: InputKind = 0
const INPUT_KIND_ENTRY_POINT: InputKind = 1
const INPUT_KIND_STDIN: InputKind = 2

// This returns the source index of the resulting file
function (mutable s: &Scanner).maybe_parse_file(resolve_result: resolver::ResolveResult, mutable pretty_path: string, import_source: &logger::Source, import_path_range: logger::Range, plugin_data: any, kind: InputKind, mutable inject: Channel<config::InjectedFile>) -> uint32 {
    let path = resolve_result.path_pair.primary
    let mutable visited_key = path
    if visited_key.namespace == "file" {
        visited_key.text = canonical_file_system_path_for_windows(visited_key.text)
    }
    let (mutable visited, ok) = s.visited[visited_key]
    if ok {
        if inject != nil {
            inject.send(config::InjectedFile {})
        }
        return visited.source_index
    }
    visited = VisitedFile { source_index: s.allocate_source_index(visited_key, cache::SOURCE_INDEX_NORMAL) }
    s.visited[visited_key] = visited
    s.remaining += 1
    let mutable options_clone = s.options
    if kind != INPUT_KIND_STDIN {
        options_clone.stdin = nil
    }
    if resolve_result.jsx_factory.length() > 0 {
        options_clone.jsx.factory = config::DefineExpr { parts: resolve_result.jsx_factory }
    }
    if resolve_result.jsx_fragment.length() > 0 {
        options_clone.jsx.fragment = config::DefineExpr { parts: resolve_result.jsx_fragment }
    }
    if resolve_result.jsx != config::TSJSX_NONE {
        options_clone.jsx.set_options_from_tsjsx(resolve_result.jsx)
    }
    if resolve_result.jsx_import_source != "" {
        options_clone.jsx.import_source = resolve_result.jsx_import_source
    }
    if resolve_result.use_define_for_class_fields_ts != config::UNSPECIFIED {
        options_clone.use_define_for_class_fields = resolve_result.use_define_for_class_fields_ts
    }
    if resolve_result.unused_import_flags_ts != 0 {
        options_clone.unused_import_flags_ts = resolve_result.unused_import_flags_ts
    }
    if resolve_result.ts_target != nil {
        options_clone.ts_target = resolve_result.ts_target
    }
    if resolve_result.ts_always_strict != nil {
        options_clone.ts_always_strict = resolve_result.ts_always_strict
    }
    if strings::has_suffix(path.text, ".mjs") {
        options_clone.module_type_data.type = js_ast::MODULE_ESM_MJS
    } else if strings::has_suffix(path.text, ".mts") {
        options_clone.module_type_data.type = js_ast::MODULE_ESM_MTS
    } else if strings::has_suffix(path.text, ".cjs") {
        options_clone.module_type_data.type = js_ast::MODULE_COMMON_JS_CJS
    } else if strings::has_suffix(path.text, ".cts") {
        options_clone.module_type_data.type = js_ast::MODULE_COMMON_JS_CTS
    } else if strings::has_suffix(path.text, ".js") or strings::has_suffix(path.text, ".jsx") or strings::has_suffix(path.text, ".ts") or strings::has_suffix(path.text, ".tsx") {
        options_clone.module_type_data = resolve_result.module_type_data
    } else {
        options_clone.module_type_data.type = js_ast::MODULE_UNKNOWN
    }
    let mutable skip_resolve = false
    if (inject != nil) and (options_clone.mode != config::MODE_BUNDLE) {
        options_clone.mode = config::MODE_BUNDLE
        skip_resolve = true
    }
    if path.namespace == "dataurl" {
        {
            let (_, ok_1) = resolver::parse_data_url(path.text)
            if ok_1 {
                pretty_path = path.text
                if pretty_path.length() > 65 {
                    pretty_path = pretty_path[..<65]
                }
                pretty_path = strings::replace_all(pretty_path, "\n", "\\n")
                if pretty_path.length() > 64 {
                    pretty_path = pretty_path[..<64] + "..."
                }
                pretty_path = fmt::sprintf("<%s>", pretty_path)
            }
        }
    }
    let mutable side_effects: graph::SideEffects = graph::SideEffects {}
    if resolve_result.primary_side_effects_data != nil {
        side_effects.kind = graph::NO_SIDE_EFFECTS_PACKAGE_JSON
        side_effects.data = resolve_result.primary_side_effects_data
    }
    concurrently { parse_file(ParseArgs { fs: s.fs, log: s.log, res: s.res, caches: s.caches, key_path: path, pretty_path: pretty_path, source_index: visited.source_index, import_source: import_source, side_effects: side_effects, import_path_range: import_path_range, plugin_data: plugin_data, options: options_clone, results: s.result_channel, inject: inject, skip_resolve: skip_resolve, unique_key_prefix: s.unique_key_prefix }) }
    return visited.source_index
}

function (mutable s: &Scanner).allocate_source_index(path: logger::Path, kind: cache::SourceIndexKind) -> uint32 {
    let source_index = s.caches.source_index_cache.get(path, kind)
    {
        let new_len = (source_index as integer) + 1
        if s.results.length() < new_len {
            if s.results.capacity() < new_len {
                s.results = ([ParseResult])::with_capacity(2 * new_len).extend(s.results)
            }
            s.results = s.results[..<new_len]
        }
    }
    return source_index
}

function (mutable s: &Scanner).preprocess_injected_files() {
    s.timer.begin("Preprocess injected files")
    defer s.timer.end("Preprocess injected files")
    let mutable injected_files = ([config::InjectedFile])::with_capacity(s.options.injected_defines.length() + s.options.inject_paths.length())
    for define in s.options.injected_defines {
        let visited_key = logger::Path { text: fmt::sprintf("<define:%s>", define.name) }
        let source_index = s.allocate_source_index(visited_key, cache::SOURCE_INDEX_NORMAL)
        s.visited[visited_key] = VisitedFile { source_index: source_index }
        let source = logger::Source { index: source_index, key_path: visited_key, pretty_path: resolver::pretty_path(s.fs, visited_key), identifier_name: js_ast::ensure_valid_identifier(visited_key.text) }
        injected_files = injected_files.appending(config::InjectedFile { source: source, define_name: define.name })
        let expr = js_ast::Expr { data: define.data }
        let ast_1 = js_parser::lazy_export_ast(s.log, source, js_parser::options_from_config(&s.options), expr, "")
        let result = ParseResult { ok: true, file: ScannerFile { input_file: graph::InputFile { source: source, repr: &graph::JSRepr { ast: ast_1 }, loader: config::LOADER_JSON, side_effects: graph::SideEffects { kind: graph::NO_SIDE_EFFECTS_PURE_DATA } } } }
        s.remaining += 1
        concurrently { function() {
            s.result_channel.send(result)
        }() }
    }
    let mutable inject_resolve_results = ([&resolver::ResolveResult])::with_length(s.options.inject_paths.length())
    let inject_abs_resolve_dir = s.fs.cwd()
    let inject_resolve_wait_group = sync::WaitGroup {}
    inject_resolve_wait_group.add(s.options.inject_paths.length())
    for (i, import_path) in s.options.inject_paths {
        concurrently { function(i_1: integer, mutable import_path_1: string) {
                let mutable importer: logger::Path = logger::Path {}
                let mutable abs_path = import_path_1
                if not s.fs.is_abs(abs_path) {
                    abs_path = s.fs.join(inject_abs_resolve_dir, abs_path)
                }
                let dir = s.fs.dir(abs_path)
                let base = s.fs.base(abs_path)
                {
                    let (entries, err, original_error) = s.fs.read_directory(dir)
                    if err == nil {
                        {
                            let (entry, _) = entries.get(base)
                            if (entry != nil) and (entry.kind(s.fs) == fs::FILE_ENTRY) {
                                importer.namespace = "file"
                                if not s.fs.is_abs(import_path_1) and resolver::is_package_path(import_path_1) {
                                    import_path_1 = "./" + import_path_1
                                }
                            }
                        }
                    } else if (s.log.level <= logger::LEVEL_DEBUG) and (original_error != nil) {
                        s.log.add_id(logger::MSG_ID_NONE, logger::DEBUG, nil, logger::Range {}, fmt::sprintf("Failed to read directory %q: %s", abs_path, original_error.error()))
                    }
                }
                let (resolve_result, did_log_error, debug) = run_on_resolve_plugins(s.options.plugins, s.res, s.log, s.fs, &s.caches.fs_cache, nil, logger::Range {}, importer, import_path_1, ast::IMPORT_ENTRY_POINT, inject_abs_resolve_dir, nil)
                if resolve_result != nil {
                    if resolve_result.is_external {
                        s.log.add_error(nil, logger::Range {}, fmt::sprintf("The injected path %q cannot be marked as external", import_path_1))
                    } else {
                        inject_resolve_results[i_1] = resolve_result
                    }
                } else if not did_log_error {
                    debug.log_error_msg(s.log, nil, logger::Range {}, fmt::sprintf("Could not resolve %q", import_path_1), "", nil)
                }
                inject_resolve_wait_group.done()
            }(i, import_path) }
    }
    inject_resolve_wait_group.wait()
    if s.options.cancel_flag.did_cancel() {
        return
    }
    let mutable results = ([config::InjectedFile])::with_length(s.options.inject_paths.length())
    let mutable j = 0
    let inject_wait_group: sync::WaitGroup = sync::WaitGroup {}
    for resolve_result_1 in inject_resolve_results {
        if resolve_result_1 != nil {
            let channel = Channel<config::InjectedFile>::new(1)
            s.maybe_parse_file(*resolve_result_1, resolver::pretty_path(s.fs, resolve_result_1.path_pair.primary), nil, logger::Range {}, nil, INPUT_KIND_NORMAL, channel)
            inject_wait_group.add(1)
            concurrently { function(i_2: integer) {
                    results[i_2] = channel.receive()
                    inject_wait_group.done()
                }(j) }
            j += 1
        }
    }
    inject_wait_group.wait()
    injected_files = injected_files.extend(results[..<j])
    s.options.injected_files = injected_files
}

function (mutable s: &Scanner).add_entry_points(entry_points: [EntryPoint]) -> [graph::EntryPoint] {
    s.timer.begin("Add entry points")
    defer s.timer.end("Add entry points")
    let mutable entry_metas = ([graph::EntryPoint])::with_capacity(entry_points.length() + 1)
    {
        let stdin = s.options.stdin
        if stdin != nil {
            let mutable stdin_path = logger::Path { text: "<stdin>" }
            if stdin.source_file != "" {
                if stdin.abs_resolve_dir == "" {
                    stdin_path = logger::Path { text: stdin.source_file }
                } else if s.fs.is_abs(stdin.source_file) {
                    stdin_path = logger::Path { text: stdin.source_file, namespace: "file" }
                } else {
                    stdin_path = logger::Path { text: s.fs.join(stdin.abs_resolve_dir, stdin.source_file), namespace: "file" }
                }
            }
            let resolve_result = resolver::ResolveResult { path_pair: resolver::PathPair { primary: stdin_path } }
            let source_index = s.maybe_parse_file(resolve_result, resolver::pretty_path(s.fs, stdin_path), nil, logger::Range {}, nil, INPUT_KIND_STDIN, nil)
            entry_metas = entry_metas.appending(graph::EntryPoint { output_path: "stdin", source_index: source_index })
        }
    }
    if s.options.cancel_flag.did_cancel() {
        return nil
    }
    let entry_point_abs_resolve_dir = s.fs.cwd()
    for i in 0..<entry_points.length() {
        let mutable entry_point = &entry_points[i]
        let mutable abs_path = entry_point.input_path
        if not s.fs.is_abs(abs_path) {
            abs_path = s.fs.join(entry_point_abs_resolve_dir, abs_path)
        }
        let dir = s.fs.dir(abs_path)
        let base = s.fs.base(abs_path)
        {
            let (entries, err, original_error) = s.fs.read_directory(dir)
            if err == nil {
                {
                    let (entry, _) = entries.get(base)
                    if (entry != nil) and (entry.kind(s.fs) == fs::FILE_ENTRY) {
                        entry_point.input_path_in_file_namespace = true
                        if not s.fs.is_abs(entry_point.input_path) and resolver::is_package_path(entry_point.input_path) {
                            entry_point.input_path = "./" + entry_point.input_path
                        }
                    }
                }
            } else if (s.log.level <= logger::LEVEL_DEBUG) and (original_error != nil) {
                s.log.add_id(logger::MSG_ID_NONE, logger::DEBUG, nil, logger::Range {}, fmt::sprintf("Failed to read directory %q: %s", abs_path, original_error.error()))
            }
        }
    }
    if s.options.cancel_flag.did_cancel() {
        return nil
    }
    let mutable entry_point_resolve_results = ([&resolver::ResolveResult])::with_length(entry_points.length())
    let entry_point_wait_group = sync::WaitGroup {}
    entry_point_wait_group.add(entry_points.length())
    for (i_1, entry_point_1) in entry_points {
        concurrently { function(i_2: integer, entry_point_2: EntryPoint) {
                let mutable importer: logger::Path = logger::Path {}
                if entry_point_2.input_path_in_file_namespace {
                    importer.namespace = "file"
                }
                let (resolve_result_1, did_log_error, debug) = run_on_resolve_plugins(s.options.plugins, s.res, s.log, s.fs, &s.caches.fs_cache, nil, logger::Range {}, importer, entry_point_2.input_path, ast::IMPORT_ENTRY_POINT, entry_point_abs_resolve_dir, nil)
                if resolve_result_1 != nil {
                    if resolve_result_1.is_external {
                        s.log.add_error(nil, logger::Range {}, fmt::sprintf("The entry point %q cannot be marked as external", entry_point_2.input_path))
                    } else {
                        entry_point_resolve_results[i_2] = resolve_result_1
                    }
                } else if not did_log_error {
                    let mutable notes: [logger::MsgData] = nil
                    if not s.fs.is_abs(entry_point_2.input_path) {
                        if strings::contains_rune(entry_point_2.input_path, '*') {
                            notes = notes.appending(logger::MsgData { text: "It looks like you are trying to use glob syntax (i.e. \"*\") with esbuild. " + "This syntax is typically handled by your shell, and isn't handled by esbuild itself. " + "You must expand glob syntax first before passing your paths to esbuild." })
                        } else {
                            {
                                let (query, _) = s.res.probe_resolve_package_as_relative(entry_point_abs_resolve_dir, entry_point_2.input_path, ast::IMPORT_ENTRY_POINT)
                                if query != nil {
                                    notes = notes.appending(logger::MsgData { text: fmt::sprintf("Use the relative path %q to reference the file %q. " + "Without the leading \"./\", the path %q is being interpreted as a package path instead.", "./" + entry_point_2.input_path, resolver::pretty_path(s.fs, query.path_pair.primary), entry_point_2.input_path) })
                                }
                            }
                        }
                    }
                    debug.log_error_msg(s.log, nil, logger::Range {}, fmt::sprintf("Could not resolve %q", entry_point_2.input_path), "", notes)
                }
                entry_point_wait_group.done()
            }(i_1, entry_point_1) }
    }
    entry_point_wait_group.wait()
    if s.options.cancel_flag.did_cancel() {
        return nil
    }
    for (i_3, resolve_result_2) in entry_point_resolve_results {
        if resolve_result_2 != nil {
            let pretty_path = resolver::pretty_path(s.fs, resolve_result_2.path_pair.primary)
            let source_index_1 = s.maybe_parse_file(*resolve_result_2, pretty_path, nil, logger::Range {}, resolve_result_2.plugin_data, INPUT_KIND_ENTRY_POINT, nil)
            let mutable output_path = entry_points[i_3].output_path
            let mutable output_path_was_auto_generated = false
            if output_path == "" {
                output_path = entry_points[i_3].input_path
                let mutable windows_volume_label = ""
                if s.fs.is_abs(output_path) and (output_path.length() >= 3) and (output_path[1] == ':') {
                    {
                        let c = output_path[0]
                        if ((c >= 'a') and (c <= 'z')) or ((c >= 'A') and (c <= 'Z')) {
                            {
                                let c_1 = output_path[2]
                                if (c_1 == '/') or (c_1 == '\\') {
                                    windows_volume_label = output_path[..<3]
                                    output_path = output_path[3..]
                                }
                            }
                        }
                    }
                }
                output_path = sanitize_file_path_for_virtual_module_path(output_path)
                if windows_volume_label != "" {
                    output_path = windows_volume_label + output_path
                }
                output_path_was_auto_generated = true
            }
            entry_metas = entry_metas.appending(graph::EntryPoint { output_path: output_path, source_index: source_index_1, output_path_was_auto_generated: output_path_was_auto_generated })
        }
    }
    for i_4 in 0..<entry_metas.length() {
        let mutable entry_point_3 = &entry_metas[i_4]
        if entry_point_3.output_path_was_auto_generated and not s.fs.is_abs(entry_point_3.output_path) {
            entry_point_3.output_path = s.fs.join(entry_point_abs_resolve_dir, entry_point_3.output_path)
        }
    }
    if s.options.abs_output_base == "" {
        s.options.abs_output_base = lowest_common_ancestor_directory(s.fs, entry_metas)
        if s.options.abs_output_base == "" {
            s.options.abs_output_base = entry_point_abs_resolve_dir
        }
    }
    for i_5 in 0..<entry_metas.length() {
        let mutable entry_point_4 = &entry_metas[i_5]
        if s.fs.is_abs(entry_point_4.output_path) {
            if not entry_point_4.output_path_was_auto_generated {
                {
                    let (rel_path, ok) = s.fs.rel(s.options.abs_output_dir, entry_point_4.output_path)
                    if ok {
                        entry_point_4.output_path = rel_path
                    }
                }
            } else {
                {
                    let (rel_path_1, ok_1) = s.fs.rel(s.options.abs_output_base, entry_point_4.output_path)
                    if ok_1 {
                        entry_point_4.output_path = rel_path_1
                    }
                }
                {
                    let last = strings::last_index_any(entry_point_4.output_path, "/.\\")
                    if (last != -1) and (entry_point_4.output_path[last] == '.') {
                        entry_point_4.output_path = entry_point_4.output_path[..<last]
                    }
                }
            }
        }
    }
    return entry_metas
}

function lowest_common_ancestor_directory(fs_1: fs::FS, entry_points: [graph::EntryPoint]) -> string {
    let mutable abs_paths = ([string])::with_capacity(entry_points.length())
    for entry_point in entry_points {
        if entry_point.output_path_was_auto_generated {
            abs_paths = abs_paths.appending(entry_point.output_path)
        }
    }
    if abs_paths.length() == 0 {
        return ""
    }
    let mutable lowest_abs_dir = fs_1.dir(abs_paths[0])
    for abs_path in abs_paths[1..] {
        let abs_dir = fs_1.dir(abs_path)
        let mutable last_slash = 0
        let mutable a = 0
        let mutable b = 0
        loop {
            let (rune_a, width_a) = utf8::decode_rune_in_string(abs_dir[a..])
            let (rune_b, width_b) = utf8::decode_rune_in_string(lowest_abs_dir[b..])
            let boundary_a = (width_a == 0) or (rune_a == '/') or (rune_a == '\\')
            let boundary_b = (width_b == 0) or (rune_b == '/') or (rune_b == '\\')
            if boundary_a and boundary_b {
                if (width_a == 0) or (width_b == 0) {
                    lowest_abs_dir = abs_dir[..<a]
                    break
                } else {
                    last_slash = a
                }
            } else if (boundary_a != boundary_b) or (unicode::to_lower(rune_a) != unicode::to_lower(rune_b)) {
                if (last_slash < abs_dir.length()) and not strings::contains_any(abs_dir[..<last_slash], "\\/") {
                    last_slash += 1
                }
                lowest_abs_dir = abs_dir[..<last_slash]
                break
            }
            a += width_a
            b += width_b
        }
    }
    return lowest_abs_dir
}

function (mutable s: &Scanner).scan_all_dependencies() {
    s.timer.begin("Scan all dependencies")
    defer s.timer.end("Scan all dependencies")
    while s.remaining > 0 {
        if s.options.cancel_flag.did_cancel() {
            return
        }
        let result = s.result_channel.receive()
        s.remaining -= 1
        if not result.ok {
            continue
        }
        {
            let records_ptr = result.file.input_file.repr.import_records()
            if (s.options.mode == config::MODE_BUNDLE) and (records_ptr != nil) {
                let records = *records_ptr
                for import_record_index in 0..<records.length() {
                    let mutable record = &records[import_record_index]
                    let resolve_result = result.resolve_results[import_record_index]
                    if resolve_result == nil {
                        continue
                    }
                    let path = resolve_result.path_pair.primary
                    if not resolve_result.is_external {
                        let source_index = s.maybe_parse_file(*resolve_result, resolver::pretty_path(s.fs, path), &result.file.input_file.source, record.range, resolve_result.plugin_data, INPUT_KIND_NORMAL, nil)
                        record.source_index = ast::make_index32(source_index)
                    } else {
                        if resolve_result.primary_side_effects_data != nil {
                            record.flags |= ast::IS_EXTERNAL_WITHOUT_SIDE_EFFECTS
                        }
                        if path.namespace == "file" {
                            {
                                let (mutable rel_path, ok) = s.fs.rel(s.options.abs_output_dir, path.text)
                                if ok {
                                    rel_path = strings::replace_all(rel_path, "\\", "/")
                                    if resolver::is_package_path(rel_path) {
                                        rel_path = "./" + rel_path
                                    }
                                    record.path.text = rel_path
                                } else {
                                    record.path = path
                                }
                            }
                        } else {
                            record.path = path
                        }
                    }
                }
            }
        }
        s.results[result.file.input_file.source.index] = result
    }
}

function (mutable s: &Scanner).process_scanned_files(entry_point_meta: [graph::EntryPoint]) -> [ScannerFile] {
    s.timer.begin("Process scanned files")
    defer s.timer.end("Process scanned files")
    let mutable entry_point_source_index_to_meta_index = ({uint32: uint32})::with_capacity(entry_point_meta.length())
    for (i, meta) in entry_point_meta {
        entry_point_source_index_to_meta_index[meta.source_index] = (i as uint32)
    }
    for (source_index, result) in s.results {
        if not result.ok {
            continue
        }
        let sb = strings::Builder {}
        let mutable is_first_import = true
        if s.options.needs_metafile {
            sb.write(helpers::quote_for_json(result.file.input_file.source.pretty_path, s.options.ascii_only))
            sb.write_string(fmt::sprintf(": {\n      \"bytes\": %d,\n      \"imports\": [", result.file.input_file.source.contents.length()))
        }
        {
            let records_ptr = result.file.input_file.repr.import_records()
            if (s.options.mode == config::MODE_BUNDLE) and (records_ptr != nil) {
                let records = *records_ptr
                let tracker = logger::make_line_column_tracker(&result.file.input_file.source)
                for import_record_index in 0..<records.length() {
                    let mutable record = &records[import_record_index]
                    let resolve_result = result.resolve_results[import_record_index]
                    if (resolve_result == nil) or not record.source_index.is_valid() {
                        if s.options.needs_metafile {
                            if is_first_import {
                                is_first_import = false
                                sb.write_string("\n        ")
                            } else {
                                sb.write_string(",\n        ")
                            }
                            sb.write_string(fmt::sprintf("{\n          \"path\": %s,\n          \"kind\": %s,\n          \"external\": true\n        }", helpers::quote_for_json(record.path.text, s.options.ascii_only), helpers::quote_for_json(record.kind.string_for_metafile(), s.options.ascii_only)))
                        }
                        continue
                    }
                    if resolve_result.path_pair.has_secondary() {
                        let mutable secondary_key = resolve_result.path_pair.secondary
                        if secondary_key.namespace == "file" {
                            secondary_key.text = canonical_file_system_path_for_windows(secondary_key.text)
                        }
                        {
                            let (secondary_visited, ok) = s.visited[secondary_key]
                            if ok {
                                record.source_index = ast::make_index32(secondary_visited.source_index)
                            }
                        }
                    }
                    let other_result = &s.results[record.source_index.get_index()]
                    let other_file = &other_result.file
                    if s.options.needs_metafile {
                        if is_first_import {
                            is_first_import = false
                            sb.write_string("\n        ")
                        } else {
                            sb.write_string(",\n        ")
                        }
                        sb.write_string(fmt::sprintf("{\n          \"path\": %s,\n          \"kind\": %s,\n          \"original\": %s\n        }", helpers::quote_for_json(other_file.input_file.source.pretty_path, s.options.ascii_only), helpers::quote_for_json(record.kind.string_for_metafile(), s.options.ascii_only), helpers::quote_for_json(record.path.text, s.options.ascii_only)))
                    }
                    if record.flags.has(ast::ASSERT_TYPE_JSON) and other_result.ok and (other_file.input_file.loader != config::LOADER_JSON) and (other_file.input_file.loader != config::LOADER_COPY) {
                        s.log.add_error_with_notes(&tracker, record.range, fmt::sprintf("The file %q was loaded with the %q loader", other_file.input_file.source.pretty_path, config::loader_to_string[other_file.input_file.loader]), ([logger::MsgData]) { tracker.msg_data(js_lexer::range_of_import_assertion(result.file.input_file.source, *ast::find_assertion(record.assertions.entries, "type")), "This import assertion requires the loader to be \"json\" instead:"), logger::MsgData { text: "You need to either reconfigure esbuild to ensure that the loader for this file is \"json\" or you need to remove this import assertion." } })
                    }
                    when record.kind is {
                        ast::IMPORT_AT | ast::IMPORT_AT_CONDITIONAL => {
                            {
                                let (_, ok_1) = try_as<&graph::JSRepr>(other_file.input_file.repr)
                                if ok_1 and (other_file.input_file.loader != config::LOADER_EMPTY) {
                                    s.log.add_error_with_notes(&tracker, record.range, fmt::sprintf("Cannot import %q into a CSS file", other_file.input_file.source.pretty_path), ([logger::MsgData]) { logger::MsgData { text: fmt::sprintf("An \"@import\" rule can only be used to import another CSS file, and %q is not a CSS file (it was loaded with the %q loader).", other_file.input_file.source.pretty_path, config::loader_to_string[other_file.input_file.loader]) } })
                                } else if record.kind == ast::IMPORT_AT_CONDITIONAL {
                                    s.log.add_error(&tracker, record.range, "Bundling with conditional \"@import\" rules is not currently supported")
                                }
                            }
                        }
                        ast::IMPORT_URL => {
                            when other_file.input_file.repr is {
                                &graph::CSSRepr => {
                                    s.log.add_error_with_notes(&tracker, record.range, fmt::sprintf("Cannot use %q as a URL", other_file.input_file.source.pretty_path), ([logger::MsgData]) { logger::MsgData { text: fmt::sprintf("You can't use a \"url()\" token to reference a CSS file, and %q is a CSS file (it was loaded with the %q loader).", other_file.input_file.source.pretty_path, config::loader_to_string[other_file.input_file.loader]) } })
                                }
                                &graph::JSRepr as other_repr => {
                                    if (other_repr.ast.url_for_css == "") and (other_file.input_file.loader != config::LOADER_EMPTY) {
                                        s.log.add_error_with_notes(&tracker, record.range, fmt::sprintf("Cannot use %q as a URL", other_file.input_file.source.pretty_path), ([logger::MsgData]) { logger::MsgData { text: fmt::sprintf("You can't use a \"url()\" token to reference the file %q because it was loaded with the %q loader, which doesn't provide a URL to embed in the resulting CSS.", other_file.input_file.source.pretty_path, config::loader_to_string[other_file.input_file.loader]) } })
                                    }
                                }
                            }
                        }
                    }
                    {
                        let (_, ok_2) = try_as<&graph::CopyRepr>(other_file.input_file.repr)
                        if ok_2 {
                            record.copy_source_index = record.source_index
                            record.source_index = ast::Index32 {}
                            continue
                        }
                    }
                    {
                        let (_, ok_3) = try_as<&graph::JSRepr>(result.file.input_file.repr)
                        if ok_3 {
                            {
                                let (mutable css, ok_4) = try_as<&graph::CSSRepr>(other_file.input_file.repr)
                                if ok_4 {
                                    if s.options.write_to_stdout {
                                        s.log.add_error(&tracker, record.range, fmt::sprintf("Cannot import %q into a JavaScript file without an output path configured", other_file.input_file.source.pretty_path))
                                    } else if not css.js_source_index.is_valid() {
                                        let mutable stub_key = other_file.input_file.source.key_path
                                        if stub_key.namespace == "file" {
                                            stub_key.text = canonical_file_system_path_for_windows(stub_key.text)
                                        }
                                        let source_index_1 = s.allocate_source_index(stub_key, cache::SOURCE_INDEX_JS_STUB_FOR_CSS)
                                        let source = logger::Source { index: source_index_1, pretty_path: other_file.input_file.source.pretty_path }
                                        s.results[source_index_1] = ParseResult { file: ScannerFile { input_file: graph::InputFile { source: source, repr: &graph::JSRepr { ast: js_parser::lazy_export_ast(s.log, source, js_parser::options_from_config(&s.options), js_ast::Expr { data: &js_ast::EObject {} }, ""), css_source_index: ast::make_index32(record.source_index.get_index()) } } }, ok: true }
                                        css.js_source_index = ast::make_index32(source_index_1)
                                    }
                                    record.source_index = css.js_source_index
                                    if not css.js_source_index.is_valid() {
                                        continue
                                    }
                                }
                            }
                        }
                    }
                    if record.flags.has(ast::WAS_ORIGINALLY_BARE_IMPORT) and not s.options.ignore_dce_annotations and not helpers::is_inside_node_modules(result.file.input_file.source.key_path.text) {
                        {
                            let other_module = &s.results[record.source_index.get_index()].file.input_file
                            if (other_module.side_effects.kind != graph::HAS_SIDE_EFFECTS) and (other_module.side_effects.kind != graph::NO_SIDE_EFFECTS_PURE_DATA_FROM_PLUGIN) and (other_module.side_effects.kind != graph::NO_SIDE_EFFECTS_EMPTY_AST) {
                                let mutable notes: [logger::MsgData] = nil
                                let mutable by: string = ""
                                {
                                    let data = other_module.side_effects.data
                                    if data != nil {
                                        if data.plugin_name != "" {
                                            by = fmt::sprintf(" by plugin %q", data.plugin_name)
                                        } else {
                                            let mutable text: string = ""
                                            if data.is_side_effects_array_in_json {
                                                text = "It was excluded from the \"sideEffects\" array in the enclosing \"package.json\" file:"
                                            } else {
                                                text = "\"sideEffects\" is false in the enclosing \"package.json\" file:"
                                            }
                                            let tracker_1 = logger::make_line_column_tracker(data.source)
                                            notes = notes.appending(tracker_1.msg_data(data.range, text))
                                        }
                                    }
                                }
                                s.log.add_id_with_notes(logger::MSG_ID_BUNDLER_IGNORED_BARE_IMPORT, logger::WARNING, &tracker, record.range, fmt::sprintf("Ignoring this import because %q was marked as having no side effects%s", other_module.source.pretty_path, by), notes)
                            }
                        }
                    }
                }
            }
        }
        if s.options.needs_metafile {
            if not is_first_import {
                sb.write_string("\n      ")
            }
            {
                let (repr, ok_5) = try_as<&graph::JSRepr>(result.file.input_file.repr)
                if ok_5 and ((repr.ast.exports_kind == js_ast::EXPORTS_COMMON_JS) or (repr.ast.exports_kind == js_ast::EXPORTS_ESM)) {
                    let mutable format = "cjs"
                    if repr.ast.exports_kind == js_ast::EXPORTS_ESM {
                        format = "esm"
                    }
                    sb.write_string(fmt::sprintf("],\n      \"format\": %q\n    }", format))
                } else {
                    sb.write_string("]\n    }")
                }
            }
        }
        result.file.json_metadata_chunk = sb.string()
        if result.file.input_file.unique_key_for_additional_file != "" {
            let bytes_1 = (result.file.input_file.source.contents as [byte])
            let mutable template = s.options.asset_path_template
            let mutable custom_file_path = ""
            let mutable use_output_file = false
            if result.file.input_file.loader == config::LOADER_COPY {
                {
                    let (meta_index, ok_6) = entry_point_source_index_to_meta_index[(source_index as uint32)]
                    if ok_6 {
                        template = s.options.entry_path_template
                        custom_file_path = entry_point_meta[meta_index].output_path
                        use_output_file = s.options.abs_output_file != ""
                    }
                }
            }
            let mutable hash: string = ""
            if config::has_placeholder(template, config::HASH_PLACEHOLDER) {
                let h = xxhash::new()
                h.write(bytes_1)
                hash = hash_for_file_name(h.sum(nil))
            }
            let mutable dir: string = ""
            let mutable base: string = ""
            let mutable ext: string = ""
            if use_output_file {
                dir = "/"
                base = s.fs.base(s.options.abs_output_file)
                ext = s.fs.ext(base)
                base = base[..<base.length() - ext.length()]
            } else {
                let (_, _, original_ext) = logger::platform_independent_path_dir_base_ext(result.file.input_file.source.key_path.text)
                (dir, base) = path_relative_to_outbase(&result.file.input_file, &s.options, s.fs, false, custom_file_path)
                ext = original_ext
            }
            let template_ext = strings::trim_prefix(ext, ".")
            let rel_path = config::template_to_string(config::substitute_template(template, config::PathPlaceholders { dir: &dir, name: &base, hash: &hash, ext: &template_ext })) + ext
            let mutable json_metadata_chunk: string = ""
            if s.options.needs_metafile {
                let inputs = fmt::sprintf("{\n        %s: {\n          \"bytesInOutput\": %d\n        }\n      }", helpers::quote_for_json(result.file.input_file.source.pretty_path, s.options.ascii_only), bytes_1.length())
                json_metadata_chunk = fmt::sprintf("{\n      \"imports\": [],\n      \"exports\": [],\n      \"inputs\": %s,\n      \"bytes\": %d\n    }", inputs, bytes_1.length())
            }
            result.file.input_file.additional_files = ([graph::OutputFile]) { graph::OutputFile { abs_path: s.fs.join(s.options.abs_output_dir, rel_path), contents: bytes_1, json_metadata_chunk: json_metadata_chunk } }
        }
        s.results[source_index] = result
    }
    let mutable files = ([ScannerFile])::with_length(s.results.length())
    for source_index_2 in 0..<s.results.length() {
        {
            let mutable result_1 = &s.results[source_index_2]
            if result_1.ok {
                s.validate_tla((source_index_2 as uint32))
                files[source_index_2] = result_1.file
            }
        }
    }
    return files
}

function (s: &Scanner).validate_tla(source_index: uint32) -> TlaCheck {
    let mutable result = &s.results[source_index]
    if result.ok and (result.tla_check.depth == 0) {
        {
            let (mutable repr, ok) = try_as<&graph::JSRepr>(result.file.input_file.repr)
            if ok {
                result.tla_check.depth = 1
                if repr.ast.live_top_level_await_keyword.len > 0 {
                    result.tla_check.parent = ast::make_index32(source_index)
                }
                for (import_record_index, record) in repr.ast.import_records {
                    if record.source_index.is_valid() and ((record.kind == ast::IMPORT_REQUIRE) or (record.kind == ast::IMPORT_STMT)) {
                        let parent = s.validate_tla(record.source_index.get_index())
                        if not parent.parent.is_valid() {
                            continue
                        }
                        if (record.kind == ast::IMPORT_STMT) and (not result.tla_check.parent.is_valid() or (parent.depth < result.tla_check.depth)) {
                            result.tla_check.depth = parent.depth + 1
                            result.tla_check.parent = record.source_index
                            result.tla_check.import_record_index = (import_record_index as uint32)
                            continue
                        }
                        if record.kind == ast::IMPORT_REQUIRE {
                            let mutable notes: [logger::MsgData] = nil
                            let mutable tla_pretty_path: string = ""
                            let mutable other_source_index = record.source_index.get_index()
                            loop {
                                let parent_result = &s.results[other_source_index]
                                let parent_repr = assert_as<&graph::JSRepr>(parent_result.file.input_file.repr)
                                if parent_repr.ast.live_top_level_await_keyword.len > 0 {
                                    tla_pretty_path = parent_result.file.input_file.source.pretty_path
                                    let tracker = logger::make_line_column_tracker(&parent_result.file.input_file.source)
                                    notes = notes.appending(tracker.msg_data(parent_repr.ast.live_top_level_await_keyword, fmt::sprintf("The top-level await in %q is here:", tla_pretty_path)))
                                    break
                                }
                                if not parent_result.tla_check.parent.is_valid() {
                                    notes = notes.appending(logger::MsgData { text: "unexpected invalid index" })
                                    break
                                }
                                other_source_index = parent_result.tla_check.parent.get_index()
                                let tracker_1 = logger::make_line_column_tracker(&parent_result.file.input_file.source)
                                notes = notes.appending(tracker_1.msg_data(parent_repr.ast.import_records[parent.import_record_index].range, fmt::sprintf("The file %q imports the file %q here:", parent_result.file.input_file.source.pretty_path, s.results[other_source_index].file.input_file.source.pretty_path)))
                            }
                            let mutable text: string = ""
                            let imported_pretty_path = s.results[record.source_index.get_index()].file.input_file.source.pretty_path
                            if imported_pretty_path == tla_pretty_path {
                                text = fmt::sprintf("This require call is not allowed because the imported file %q contains a top-level await", imported_pretty_path)
                            } else {
                                text = fmt::sprintf("This require call is not allowed because the transitive dependency %q contains a top-level await", tla_pretty_path)
                            }
                            let tracker_2 = logger::make_line_column_tracker(&result.file.input_file.source)
                            s.log.add_error_with_notes(&tracker_2, record.range, text, notes)
                        }
                    }
                }
                if result.tla_check.parent.is_valid() {
                    repr.meta.is_async_or_has_async_dependency = true
                }
            }
        }
    }
    return result.tla_check
}

export function default_extension_to_loader_map() -> {string: config::Loader} {
    return ({string: config::Loader}) { "": config::LOADER_JS, ".js": config::LOADER_JS, ".mjs": config::LOADER_JS, ".cjs": config::LOADER_JS, ".jsx": config::LOADER_JSX, ".ts": config::LOADER_TS, ".cts": config::LOADER_TS_NO_AMBIGUOUS_LESS_THAN, ".mts": config::LOADER_TS_NO_AMBIGUOUS_LESS_THAN, ".tsx": config::LOADER_TSX, ".css": config::LOADER_CSS, ".json": config::LOADER_JSON, ".txt": config::LOADER_TEXT }
}

function apply_option_defaults(mutable options: &config::Options) {
    if options.extension_to_loader == nil {
        options.extension_to_loader = default_extension_to_loader_map()
    }
    if options.output_extension_js == "" {
        options.output_extension_js = ".js"
    }
    if options.output_extension_css == "" {
        options.output_extension_css = ".css"
    }
    if options.entry_path_template.length() == 0 {
        options.entry_path_template = ([config::PathTemplate]) { config::PathTemplate { data: "./", placeholder: config::DIR_PLACEHOLDER }, config::PathTemplate { data: "/", placeholder: config::NAME_PLACEHOLDER } }
    }
    if options.chunk_path_template.length() == 0 {
        options.chunk_path_template = ([config::PathTemplate]) { config::PathTemplate { data: "./", placeholder: config::NAME_PLACEHOLDER }, config::PathTemplate { data: "-", placeholder: config::HASH_PLACEHOLDER } }
    }
    if options.asset_path_template.length() == 0 {
        options.asset_path_template = ([config::PathTemplate]) { config::PathTemplate { data: "./", placeholder: config::NAME_PLACEHOLDER }, config::PathTemplate { data: "-", placeholder: config::HASH_PLACEHOLDER } }
    }
    options.profiler_names = not options.minify_identifiers
    fix_invalid_unsupported_js_feature_overrides(options, compat::ASYNC_AWAIT, compat::ASYNC_GENERATOR | compat::FOR_AWAIT | compat::TOP_LEVEL_AWAIT)
    fix_invalid_unsupported_js_feature_overrides(options, compat::GENERATOR, compat::ASYNC_GENERATOR)
    fix_invalid_unsupported_js_feature_overrides(options, compat::OBJECT_ACCESSORS, compat::CLASS_PRIVATE_ACCESSOR | compat::CLASS_PRIVATE_STATIC_ACCESSOR)
    fix_invalid_unsupported_js_feature_overrides(options, compat::CLASS_FIELD, compat::CLASS_PRIVATE_FIELD)
    fix_invalid_unsupported_js_feature_overrides(options, compat::CLASS_STATIC_FIELD, compat::CLASS_PRIVATE_STATIC_FIELD)
    fix_invalid_unsupported_js_feature_overrides(options, compat::CLASS, compat::CLASS_FIELD | compat::CLASS_PRIVATE_ACCESSOR | compat::CLASS_PRIVATE_BRAND_CHECK | compat::CLASS_PRIVATE_FIELD | compat::CLASS_PRIVATE_METHOD | compat::CLASS_PRIVATE_STATIC_ACCESSOR | compat::CLASS_PRIVATE_STATIC_FIELD | compat::CLASS_PRIVATE_STATIC_METHOD | compat::CLASS_STATIC_BLOCKS | compat::CLASS_STATIC_FIELD)
    if options.platform != config::PLATFORM_BROWSER {
        if not options.unsupported_js_feature_overrides_mask.has(compat::INLINE_SCRIPT) {
            options.unsupported_js_features |= compat::INLINE_SCRIPT
        }
        if not options.unsupported_css_feature_overrides_mask.has(compat::INLINE_STYLE) {
            options.unsupported_css_features |= compat::INLINE_STYLE
        }
    }
}

function fix_invalid_unsupported_js_feature_overrides(mutable options: &config::Options, implies: compat::JSFeature, implied: compat::JSFeature) {
    if options.unsupported_js_feature_overrides.has(implies) {
        options.unsupported_js_features |= implied
        options.unsupported_js_feature_overrides |= implied
        options.unsupported_js_feature_overrides_mask |= implied
    }
}

export type Linker = (options: &config::Options, timer: &helpers::Timer, log: logger::Log, fs: fs::FS, res: &resolver::Resolver, input_files: [graph::InputFile], entry_points: [graph::EntryPoint], unique_key_prefix: string, reachable_files: [uint32], data_for_source_maps: () -> [DataForSourceMap]) -> [graph::OutputFile]

export function (b: &Bundle).compile(log: logger::Log, timer: &helpers::Timer, mangle_cache: {string: any}, link: Linker) -> ([graph::OutputFile], string) {
    timer.begin("Compile phase")
    defer timer.end("Compile phase")
    if b.options.cancel_flag.did_cancel() {
        return (nil, "")
    }
    let mutable options = b.options
    options.exclusive_mangle_cache_update = function(cb: (mangle_cache: {string: any}) -> unit) {
        cb(mangle_cache)
    }
    let mutable files = ([graph::InputFile])::with_length(b.files.length())
    for (i, file) in b.files {
        files[i] = file.input_file
    }
    let all_reachable_files = find_reachable_files(files, b.entry_points)
    timer.begin("Spawn source map tasks")
    let data_for_source_maps = b.compute_data_for_source_maps_in_parallel(&options, all_reachable_files)
    timer.end("Spawn source map tasks")
    let mutable result_groups: [[graph::OutputFile]] = nil
    if options.code_splitting or (b.entry_points.length() == 1) {
        result_groups = ([[graph::OutputFile]]) { link(&options, timer, log, b.fs, b.res, files, b.entry_points, b.unique_key_prefix, all_reachable_files, data_for_source_maps) }
    } else {
        let wait_group = sync::WaitGroup {}
        result_groups = ([[graph::OutputFile]])::with_length(b.entry_points.length())
        let serializer = helpers::make_serializer(b.entry_points.length())
        for (i_1, entry_point) in b.entry_points {
            wait_group.add(1)
            concurrently { function(i_2: integer, entry_point_1: graph::EntryPoint) {
                    let entry_points = ([graph::EntryPoint]) { entry_point_1 }
                    let forked = timer.fork()
                    let mutable options_ptr: &config::Options = nil
                    if mangle_cache != nil {
                        let mutable options_clone = options
                        options_clone.exclusive_mangle_cache_update = function(cb_1: (mangle_cache: {string: any}) -> unit) {
                            serializer.enter(i_2)
                            defer serializer.leave(i_2)
                            cb_1(mangle_cache)
                        }
                        options_ptr = &options_clone
                    } else {
                        options_ptr = &options
                    }
                    result_groups[i_2] = link(options_ptr, forked, log, b.fs, b.res, files, entry_points, b.unique_key_prefix, find_reachable_files(files, entry_points), data_for_source_maps)
                    timer.join(forked)
                    wait_group.done()
                }(i_1, entry_point) }
        }
        wait_group.wait()
    }
    let mutable output_files: [graph::OutputFile] = nil
    for group in result_groups {
        output_files = output_files.extend(group)
    }
    let mutable metafile_json: string = ""
    if options.needs_metafile {
        timer.begin("Generate metadata JSON")
        metafile_json = b.generate_metadata_json(output_files, all_reachable_files, options.ascii_only)
        timer.end("Generate metadata JSON")
    }
    if not options.write_to_stdout {
        if not options.allow_overwrite {
            let mutable source_abs_paths = ({string: uint32})::new()
            for source_index in all_reachable_files {
                let key_path = b.files[source_index].input_file.source.key_path
                if key_path.namespace == "file" {
                    let abs_path_key = canonical_file_system_path_for_windows(key_path.text)
                    source_abs_paths[abs_path_key] = source_index
                }
            }
            for output_file in output_files {
                let abs_path_key_1 = canonical_file_system_path_for_windows(output_file.abs_path)
                {
                    let (source_index_1, ok) = source_abs_paths[abs_path_key_1]
                    if ok {
                        let mutable hint = ""
                        when logger::api is {
                            logger::CLIAPI => {
                                hint = " (use \"--allow-overwrite\" to allow this)"
                            }
                            logger::JSAPI => {
                                hint = " (use \"allowOverwrite: true\" to allow this)"
                            }
                            logger::GO_API => {
                                hint = " (use \"AllowOverwrite: true\" to allow this)"
                            }
                        }
                        log.add_error(nil, logger::Range {}, fmt::sprintf("Refusing to overwrite input file %q%s", b.files[source_index_1].input_file.source.pretty_path, hint))
                    }
                }
            }
        }
        let mutable output_file_map = ({string: [byte]})::new()
        let mutable end = 0
        for output_file_1 in output_files {
            let abs_path_key_2 = canonical_file_system_path_for_windows(output_file_1.abs_path)
            let (contents, ok_1) = output_file_map[abs_path_key_2]
            if not ok_1 {
                output_file_map[abs_path_key_2] = output_file_1.contents
                output_files[end] = output_file_1
                end += 1
                continue
            }
            if bytes::equal(contents, output_file_1.contents) {
                continue
            }
            let mutable output_path = output_file_1.abs_path
            {
                let (rel_path, ok_2) = b.fs.rel(b.fs.cwd(), output_path)
                if ok_2 {
                    output_path = rel_path
                }
            }
            log.add_error(nil, logger::Range {}, "Two output files share the same path but have different contents: " + output_path)
        }
        output_files = output_files[..<end]
    }
    return (output_files, metafile_json)
}

// Find all files reachable from all entry points. This order should be
// deterministic given that the entry point order is deterministic, since the
// returned order is the postorder of the graph traversal and import record
// order within a given file is deterministic.
function find_reachable_files(files: [graph::InputFile], entry_points: [graph::EntryPoint]) -> [uint32] {
    let mutable visited = ({uint32: boolean})::new()
    let mutable order: [uint32] = nil
    let mutable visit: (uint32) -> unit = nil
    visit = function(source_index: uint32) {
        if not visited[source_index] {
            visited[source_index] = true
            let file = &files[source_index]
            {
                let (repr, ok) = try_as<&graph::JSRepr>(file.repr)
                if ok and repr.css_source_index.is_valid() {
                    visit(repr.css_source_index.get_index())
                }
            }
            {
                let records_ptr = file.repr.import_records()
                if records_ptr != nil {
                    for record in *records_ptr {
                        if record.source_index.is_valid() {
                            visit(record.source_index.get_index())
                        } else if record.copy_source_index.is_valid() {
                            visit(record.copy_source_index.get_index())
                        }
                    }
                }
            }
            order = order.appending(source_index)
        }
    }
    visit(runtime::SOURCE_INDEX)
    for entry_point in entry_points {
        visit(entry_point.source_index)
    }
    return order
}

// This is done in parallel with linking because linking is a mostly serial
// phase and there are extra resources for parallelism. This could also be done
// during parsing but that would slow down parsing and delay the start of the
// linking phase, which then delays the whole bundling process.
//
// However, doing this during parsing would allow it to be cached along with
// the parsed ASTs which would then speed up incremental builds. In the future
// it could be good to optionally have this be computed during the parsing
// phase when incremental builds are active but otherwise still have it be
// computed during linking for optimal speed during non-incremental builds.
function (b: &Bundle).compute_data_for_source_maps_in_parallel(options: &config::Options, reachable_files: [uint32]) -> () -> [DataForSourceMap] {
    if options.source_map == config::SOURCE_MAP_NONE {
        return function() -> [DataForSourceMap] {
            return nil
        }
    }
    let wait_group: sync::WaitGroup = sync::WaitGroup {}
    let results = ([DataForSourceMap])::with_length(b.files.length())
    for source_index in reachable_files {
        {
            let f = &b.files[source_index]
            if f.input_file.loader.can_have_source_map() {
                let mutable approximate_line_count: int32 = 0
                when f.input_file.repr is {
                    &graph::JSRepr as repr => {
                        approximate_line_count = repr.ast.approximate_line_count
                    }
                    &graph::CSSRepr as repr => {
                        approximate_line_count = repr.ast.approximate_line_count
                    }
                }
                wait_group.add(1)
                concurrently { function(source_index_1: uint32, f_1: &ScannerFile, approximate_line_count_1: int32) {
                        let mutable result = &results[source_index_1]
                        result.line_offset_tables = sourcemap::generate_line_offset_tables(f_1.input_file.source.contents, approximate_line_count_1)
                        let sm = f_1.input_file.input_source_map
                        if not options.exclude_sources_content {
                            if sm == nil {
                                result.quoted_contents = ([[byte]]) { helpers::quote_for_json(f_1.input_file.source.contents, options.ascii_only) }
                            } else {
                                result.quoted_contents = ([[byte]])::with_length(sm.sources.length())
                                let null_contents = ("null" as [byte])
                                for i in 0..<sm.sources.length() {
                                    let mutable quoted_contents = null_contents
                                    if i < sm.sources_content.length() {
                                        {
                                            let value = sm.sources_content[i]
                                            if (value.quoted != "") and (not options.ascii_only or not is_ascii_only(value.quoted)) {
                                                quoted_contents = (value.quoted as [byte])
                                            } else if value.value != nil {
                                                quoted_contents = helpers::quote_for_json(helpers::utf16_to_string(value.value), options.ascii_only)
                                            }
                                        }
                                    }
                                    result.quoted_contents[i] = quoted_contents
                                }
                            }
                        }
                        wait_group.done()
                    }(source_index, f, approximate_line_count) }
            }
        }
    }
    return function() -> [DataForSourceMap] {
        wait_group.wait()
        return results
    }
}

function (b: &Bundle).generate_metadata_json(results: [graph::OutputFile], all_reachable_files: [uint32], ascii_only: boolean) -> string {
    let sb = strings::Builder {}
    sb.write_string("{\n  \"inputs\": {")
    let mutable is_first = true
    for source_index in all_reachable_files {
        if source_index == runtime::SOURCE_INDEX {
            continue
        }
        {
            let file = &b.files[source_index]
            if file.json_metadata_chunk.length() > 0 {
                if is_first {
                    is_first = false
                    sb.write_string("\n    ")
                } else {
                    sb.write_string(",\n    ")
                }
                sb.write_string(file.json_metadata_chunk)
            }
        }
    }
    sb.write_string("\n  },\n  \"outputs\": {")
    is_first = true
    let mutable paths = ({string: boolean})::new()
    for result in results {
        if result.json_metadata_chunk.length() > 0 {
            let path = resolver::pretty_path(b.fs, logger::Path { text: result.abs_path, namespace: "file" })
            if paths[path] {
                continue
            }
            if is_first {
                is_first = false
                sb.write_string("\n    ")
            } else {
                sb.write_string(",\n    ")
            }
            paths[path] = true
            sb.write_string(fmt::sprintf("%s: ", helpers::quote_for_json(path, ascii_only)))
            sb.write_string(result.json_metadata_chunk)
        }
    }
    sb.write_string("\n  }\n}\n")
    return sb.string()
}

struct RuntimeCacheKey {
    unsupported_js_features: compat::JSFeature,
    minify_syntax: boolean,
    minify_identifiers: boolean,
}

struct RuntimeCache {
    ast_map: {RuntimeCacheKey: js_ast::AST},
    ast_mutex: sync::Mutex,
}

let mutable global_runtime_cache: RuntimeCache

function (mutable cache_1: &RuntimeCache).parse_runtime(options: &config::Options) -> (logger::Source, js_ast::AST, boolean) {
    let mutable source: logger::Source = logger::Source {}
    let mutable runtime_ast: js_ast::AST = js_ast::AST {}
    let mutable ok: boolean = false
    function() {
        let key = RuntimeCacheKey { unsupported_js_features: options.unsupported_js_features, minify_syntax: options.minify_syntax, minify_identifiers: options.minify_identifiers }
        source = runtime::source(key.unsupported_js_features)
        (function() {
            cache_1.ast_mutex.lock()
            defer cache_1.ast_mutex.unlock()
            if cache_1.ast_map != nil {
                (runtime_ast, ok) = cache_1.ast_map[key]
            }
        })()
        if ok {
            return
        }
        let log = logger::new_defer_log(logger::DEFER_LOG_ALL, nil)
        (runtime_ast, ok) = js_parser::parse(log, source, js_parser::options_from_config(&config::Options { unsupported_js_features: key.unsupported_js_features, minify_syntax: key.minify_syntax, minify_identifiers: key.minify_identifiers, tree_shaking: true }))
        if log.has_errors() {
            let mutable msgs = "Internal error: failed to parse runtime:\n"
            for msg in log.done() {
                msgs += msg.string(logger::OutputOptions { include_source: true }, logger::TerminalInfo {})
            }
            panic(msgs[..<msgs.length() - 1])
        }
        if ok {
            cache_1.ast_mutex.lock()
            defer cache_1.ast_mutex.unlock()
            if cache_1.ast_map == nil {
                cache_1.ast_map = ({RuntimeCacheKey: js_ast::AST})::new()
            }
            cache_1.ast_map[key] = runtime_ast
        }
        return
    }()
    return (source, runtime_ast, ok)
}

// Returns the path of this file relative to "outbase", which is then ready to
// be joined with the absolute output directory path. The directory and name
// components are returned separately for convenience.
export function path_relative_to_outbase(input_file: &graph::InputFile, options: &config::Options, fs_1: fs::FS, avoid_index: boolean, custom_file_path: string) -> (string, string) {
    let mutable rel_dir: string = ""
    _ = rel_dir
    let mutable base_name: string = ""
    _ = base_name
    rel_dir = "/"
    let mutable abs_path = input_file.source.key_path.text
    if custom_file_path != "" {
        abs_path = custom_file_path
        if not fs_1.is_abs(abs_path) {
            abs_path = fs_1.join(options.abs_output_base, abs_path)
        }
    } else if input_file.source.key_path.namespace != "file" {
        let (dir, mutable base, _) = logger::platform_independent_path_dir_base_ext(abs_path)
        if avoid_index and (base == "index") {
            (_, base, _) = logger::platform_independent_path_dir_base_ext(dir)
        }
        base_name = sanitize_file_path_for_virtual_module_path(base)
        return (rel_dir, base_name)
    } else {
        if avoid_index {
            let mutable base_1 = fs_1.base(abs_path)
            base_1 = base_1[..<base_1.length() - fs_1.ext(base_1).length()]
            if base_1 == "index" {
                abs_path = fs_1.dir(abs_path)
            }
        }
    }
    let (rel_path, ok) = fs_1.rel(options.abs_output_base, abs_path)
    if not ok {
        base_name = fs_1.base(abs_path)
    } else {
        rel_dir = fs_1.dir(rel_path) + "/"
        base_name = fs_1.base(rel_path)
        rel_dir = strings::replace_all(rel_dir, "\\", "/")
        let mutable dot_dot_count = 0
        while strings::has_prefix(rel_dir[dot_dot_count * 3..], "../") {
            dot_dot_count += 1
        }
        if dot_dot_count > 0 {
            rel_dir = strings::repeat("_.._/", dot_dot_count) + rel_dir[dot_dot_count * 3..]
        }
        while strings::has_suffix(rel_dir, "/") {
            rel_dir = rel_dir[..<rel_dir.length() - 1]
        }
        rel_dir = "/" + rel_dir
        if strings::has_suffix(rel_dir, "/.") {
            rel_dir = rel_dir[..<rel_dir.length() - 1]
        }
    }
    if custom_file_path == "" {
        let ext = fs_1.ext(base_name)
        base_name = base_name[..<base_name.length() - ext.length()]
    }
    return (rel_dir, base_name)
}

function sanitize_file_path_for_virtual_module_path(path: string) -> string {
    let sb = strings::Builder {}
    let mutable needs_gap = false
    for c in path {
        when c is {
            0 => {
            }
            '<' | '>' | ':' | '"' | '|' | '?' | '*' => {
            }
            _ => {
                if c < 0x20 {
                    break
                }
                if needs_gap {
                    sb.write_byte('_')
                    needs_gap = false
                }
                sb.write_rune(c)
                continue
            }
        }
        if sb.len() > 0 {
            needs_gap = true
        }
    }
    if sb.len() == 0 {
        return "_"
    }
    return sb.string()
}
