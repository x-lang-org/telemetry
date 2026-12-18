module linker

import bytes
import encoding.base64
import encoding.binary
import fmt
import hash
import path
import sort
import strings
import sync
import "github.com/evanw/esbuild/internal/ast"
import "github.com/evanw/esbuild/internal/bundler"
import "github.com/evanw/esbuild/internal/compat"
import "github.com/evanw/esbuild/internal/config"
import "github.com/evanw/esbuild/internal/css_ast"
import "github.com/evanw/esbuild/internal/css_parser"
import "github.com/evanw/esbuild/internal/css_printer"
import "github.com/evanw/esbuild/internal/fs"
import "github.com/evanw/esbuild/internal/graph"
import "github.com/evanw/esbuild/internal/helpers"
import "github.com/evanw/esbuild/internal/js_ast"
import "github.com/evanw/esbuild/internal/js_lexer"
import "github.com/evanw/esbuild/internal/js_printer"
import "github.com/evanw/esbuild/internal/logger"
import "github.com/evanw/esbuild/internal/renamer"
import "github.com/evanw/esbuild/internal/resolver"
import "github.com/evanw/esbuild/internal/runtime"
import "github.com/evanw/esbuild/internal/sourcemap"
import "github.com/evanw/esbuild/internal/xxhash"

struct LinkerContext {
    options: &config::Options,
    timer: &helpers::Timer,
    log: logger::Log,
    fs: fs::FS,
    res: &resolver::Resolver,
    graph: graph::LinkerGraph,
    chunks: [ChunkInfo],
    cycle_detector: [ImportTracker],
    data_for_source_maps: () -> [bundler::DataForSourceMap],
    unique_key_prefix: string,
    unique_key_prefix_bytes: [byte],
    mangled_props: {js_ast::Ref: string},
    unbound_module_ref: js_ast::Ref,
    cjs_runtime_ref: js_ast::Ref,
    esm_runtime_ref: js_ast::Ref,
}

struct PartRange {
    source_index: uint32,
    part_index_begin: uint32,
    part_index_end: uint32,
}

struct ChunkInfo {
    unique_key: string,
    files_with_parts_in_chunk: {uint32: boolean},
    entry_bits: helpers::BitSet,
    cross_chunk_imports: [ChunkImport],
    chunk_repr: ChunkRepr,
    final_template: [config::PathTemplate],
    final_rel_path: string,
    external_legal_comments: [byte],
    wait_for_isolated_hash: () -> [byte],
    json_metadata_chunk_callback: (final_output_size: integer) -> helpers::Joiner,
    output_source_map: sourcemap::SourceMapPieces,
    intermediate_output: IntermediateOutput,
    entry_point_bit: uint,
    source_index: uint32,
    is_entry_point: boolean,
    is_executable: boolean,
}

struct ChunkImport {
    chunk_index: uint32,
    import_kind: ast::ImportKind,
}

type OutputPieceIndexKind = uint8

const OUTPUT_PIECE_NONE: OutputPieceIndexKind = 0
const OUTPUT_PIECE_ASSET_INDEX: OutputPieceIndexKind = 1
const OUTPUT_PIECE_CHUNK_INDEX: OutputPieceIndexKind = 2

// This is a chunk of source code followed by a reference to another chunk. For
// example, the file "@import 'CHUNK0001'; body { color: black; }" would be
// represented by two pieces, one with the data "@import '" and another with the
// data "'; body { color: black; }". The first would have the chunk index 1 and
// the second would have an invalid chunk index.
struct OutputPiece {
    data: [byte],
    index: uint32,
    kind: OutputPieceIndexKind,
}

struct IntermediateOutput {
    pieces: [OutputPiece],
    joiner: helpers::Joiner,
}

interface ChunkRepr {
    private function is_chunk()
}

function (self_recv: &ChunkReprJS).is_chunk() {
}

function (self_recv: &ChunkReprCSS).is_chunk() {
}

struct ChunkReprJS {
    files_in_chunk_in_order: [uint32],
    parts_in_chunk_in_order: [PartRange],
    exports_to_other_chunks: {js_ast::Ref: string},
    imports_from_other_chunks: {uint32: CrossChunkImportItemArray},
    cross_chunk_prefix_stmts: [js_ast::Stmt],
    cross_chunk_suffix_stmts: [js_ast::Stmt],
    css_chunk_index: uint32,
    has_css_chunk: boolean,
}

struct ChunkReprCSS {
    external_imports_in_order: [ExternalImportCSS],
    files_in_chunk_in_order: [uint32],
}

struct ExternalImportCSS {
    path: logger::Path,
    conditions: [css_ast::Token],
    condition_import_records: [ast::ImportRecord],
}

// Returns a log where "log.HasErrors()" only returns true if any errors have
// been logged since this call. This is useful when there have already been
// errors logged by other linkers that share the same log.
function wrapped_log(mutable log: logger::Log) -> logger::Log {
    let mutex: sync::Mutex = sync::Mutex {}
    let mutable has_errors: boolean = false
    let add_msg = log.add_msg
    log.add_msg = function(msg: logger::Msg) {
        if msg.kind == logger::ERROR {
            mutex.lock()
            defer mutex.unlock()
            has_errors = true
        }
        add_msg(msg)
    }
    log.has_errors = function() -> boolean {
        mutex.lock()
        defer mutex.unlock()
        return has_errors
    }
    return log
}

export function link(options: &config::Options, timer: &helpers::Timer, mutable log: logger::Log, fs_1: fs::FS, res: &resolver::Resolver, input_files: [graph::InputFile], entry_points: [graph::EntryPoint], unique_key_prefix: string, reachable_files: [uint32], data_for_source_maps: () -> [bundler::DataForSourceMap]) -> [graph::OutputFile] {
    timer.begin("Link")
    defer timer.end("Link")
    log = wrapped_log(log)
    timer.begin("Clone linker graph")
    let mutable c = LinkerContext { options: options, timer: timer, log: log, fs: fs_1, res: res, data_for_source_maps: data_for_source_maps, unique_key_prefix: unique_key_prefix, unique_key_prefix_bytes: (unique_key_prefix as [byte]), graph: graph::clone_linker_graph(input_files, reachable_files, entry_points, options.code_splitting) }
    timer.end("Clone linker graph")
    let runtime_repr = assert_as<&graph::JSRepr>(c.graph.files[runtime::SOURCE_INDEX].input_file.repr)
    if c.options.profiler_names {
        c.cjs_runtime_ref = runtime_repr.ast.named_exports["__commonJS"].ref
        c.esm_runtime_ref = runtime_repr.ast.named_exports["__esm"].ref
    } else {
        c.cjs_runtime_ref = runtime_repr.ast.named_exports["__commonJSMin"].ref
        c.esm_runtime_ref = runtime_repr.ast.named_exports["__esmMin"].ref
    }
    let mutable additional_files: [graph::OutputFile] = nil
    for entry_point in entry_points {
        let file = &c.graph.files[entry_point.source_index].input_file
        when file.repr is {
            &graph::JSRepr as repr => {
                if repr.ast.has_lazy_export and ((c.options.mode == config::MODE_PASS_THROUGH) or ((c.options.mode == config::MODE_CONVERT_FORMAT) and not c.options.output_format.keep_esm_import_export_syntax())) {
                    repr.ast.exports_kind = js_ast::EXPORTS_COMMON_JS
                }
                if (repr.ast.export_keyword.len > 0) and ((options.output_format == config::FORMAT_COMMON_JS) or ((options.output_format == config::FORMAT_IIFE) and (options.global_name.length() > 0))) {
                    repr.ast.uses_exports_ref = true
                    repr.meta.force_include_exports_for_entry_point = true
                }
            }
            &graph::CopyRepr => {
                additional_files = additional_files.extend(file.additional_files)
            }
        }
    }
    if c.options.output_format == config::FORMAT_COMMON_JS {
        c.unbound_module_ref = c.graph.generate_new_symbol(runtime::SOURCE_INDEX, js_ast::SYMBOL_UNBOUND, "module")
    } else {
        c.unbound_module_ref = js_ast::invalid_ref
    }
    c.scan_imports_and_exports()
    if c.log.has_errors() {
        return ([graph::OutputFile])::with_length(0)
    }
    c.tree_shaking_and_code_splitting()
    if c.options.mode == config::MODE_PASS_THROUGH {
        for entry_point_1 in c.graph.entry_points() {
            c.prevent_exports_from_being_renamed(entry_point_1.source_index)
        }
    }
    c.compute_chunks()
    c.compute_cross_chunk_dependencies()
    if c.options.mangle_props != nil {
        c.timer.begin("Waiting for mangle cache")
        c.options.exclusive_mangle_cache_update(function(mangle_cache: {string: any}) {
            c.timer.end("Waiting for mangle cache")
            c.mangle_props(mangle_cache)
        })
    }
    js_ast::follow_all_symbols(c.graph.symbols)
    return c.generate_chunks_in_parallel(additional_files)
}

function (mutable c: &LinkerContext).mangle_props(mutable mangle_cache: {string: any}) {
    c.timer.begin("Mangle props")
    defer c.timer.end("Mangle props")
    let mutable mangled_props = ({js_ast::Ref: string})::new()
    c.mangled_props = mangled_props
    let mutable reserved_props = ({string: boolean})::new()
    for (keyword, _) in js_lexer::keywords {
        reserved_props[keyword] = true
    }
    for (original, remapped) in mangle_cache {
        if remapped == false {
            reserved_props[original] = true
        } else {
            reserved_props[assert_as<string>(remapped)] = true
        }
    }
    let freq = js_ast::CharFreq {}
    let mutable merged_props = ({string: js_ast::Ref})::new()
    for source_index in c.graph.reachable_files {
        if source_index == runtime::SOURCE_INDEX {
            continue
        }
        {
            let (repr, ok) = try_as<&graph::JSRepr>(c.graph.files[source_index].input_file.repr)
            if ok {
                for (prop, _) in repr.ast.reserved_props {
                    reserved_props[prop] = true
                }
                for (name, ref) in repr.ast.mangled_props {
                    {
                        let (existing, ok_1) = merged_props[name]
                        if ok_1 {
                            js_ast::merge_symbols(c.graph.symbols, ref, existing)
                        } else {
                            merged_props[name] = ref
                        }
                    }
                }
                if repr.ast.char_freq != nil {
                    freq.include(repr.ast.char_freq)
                }
            }
        }
    }
    let mutable sorted = make(renamer::StableSymbolCountArray, 0, merged_props.length())
    let stable_source_indices = c.graph.stable_source_indices
    for (_, ref_1) in merged_props {
        sorted = sorted.appending(renamer::StableSymbolCount { stable_source_index: stable_source_indices[ref_1.source_index], ref: ref_1, count: c.graph.symbols.get(ref_1).use_count_estimate })
    }
    sort::sort(sorted)
    let minifier = freq.compile()
    let mutable next_name = 0
    for symbol_count in sorted {
        let symbol = c.graph.symbols.get(symbol_count.ref)
        {
            let (existing_1, ok_2) = mangle_cache[symbol.original_name]
            if ok_2 {
                if existing_1 != false {
                    mangled_props[symbol_count.ref] = assert_as<string>(existing_1)
                }
                continue
            }
        }
        let mutable name_1 = minifier.number_to_minified_name(next_name)
        next_name += 1
        while reserved_props[name_1] {
            name_1 = minifier.number_to_minified_name(next_name)
            next_name += 1
        }
        if mangle_cache != nil {
            mangle_cache[symbol.original_name] = name_1
        }
        mangled_props[symbol_count.ref] = name_1
    }
}

// Currently the automatic chunk generation algorithm should by construction
// never generate chunks that import each other since files are allocated to
// chunks based on which entry points they are reachable from.
//
// This will change in the future when we allow manual chunk labels. But before
// we allow manual chunk labels, we'll need to rework module initialization to
// allow code splitting chunks to be lazily-initialized.
//
// Since that work hasn't been finished yet, cycles in the chunk import graph
// can cause initialization bugs. So let's forbid these cycles for now to guard
// against code splitting bugs that could cause us to generate buggy chunks.
function (c: &LinkerContext).enforce_no_cyclic_chunk_imports() {
    let mutable validate: (integer, {integer: integer}) -> boolean = nil
    let mutable colors = ({integer: integer})::new()
    validate = function(chunk_index: integer, mutable colors_1: {integer: integer}) -> boolean {
        if colors_1[chunk_index] == 1 {
            c.log.add_error(nil, logger::Range {}, "Internal error: generated chunks contain a circular import")
            return true
        }
        if colors_1[chunk_index] == 2 {
            return false
        }
        colors_1[chunk_index] = 1
        for chunk_import in c.chunks[chunk_index].cross_chunk_imports {
            if chunk_import.import_kind != ast::IMPORT_DYNAMIC {
                if validate((chunk_import.chunk_index as integer), colors_1) {
                    return true
                }
            }
        }
        colors_1[chunk_index] = 2
        return false
    }
    for i in 0..<c.chunks.length() {
        if validate(i, colors) {
            break
        }
    }
}

function (c: &LinkerContext).generate_chunks_in_parallel(additional_files: [graph::OutputFile]) -> [graph::OutputFile] {
    c.timer.begin("Generate chunks")
    defer c.timer.end("Generate chunks")
    let generate_wait_group = sync::WaitGroup {}
    generate_wait_group.add(c.chunks.length())
    for chunk_index in 0..<c.chunks.length() {
        when c.chunks[chunk_index].chunk_repr is {
            &ChunkReprJS => {
                concurrently { c.generate_chunk_js(chunk_index, &generate_wait_group) }
            }
            &ChunkReprCSS => {
                concurrently { c.generate_chunk_css(chunk_index, &generate_wait_group) }
            }
        }
    }
    c.enforce_no_cyclic_chunk_imports()
    generate_wait_group.wait()
    let visited = ([uint32])::with_length(c.chunks.length())
    let mutable final_bytes: [byte] = nil
    for chunk_index_1 in 0..<c.chunks.length() {
        let mutable chunk = &c.chunks[chunk_index_1]
        let mutable hash_substitution: &string = nil
        if config::has_placeholder(chunk.final_template, config::HASH_PLACEHOLDER) {
            let hash_1 = xxhash::new()
            c.append_isolated_hashes_for_imported_chunks(hash_1, (chunk_index_1 as uint32), visited, ~(chunk_index_1 as uint32))
            final_bytes = hash_1.sum(final_bytes[..<0])
            let final_string = bundler::hash_for_file_name(final_bytes)
            hash_substitution = &final_string
        }
        chunk.final_rel_path = config::template_to_string(config::substitute_template(chunk.final_template, config::PathPlaceholders { hash: hash_substitution }))
    }
    c.timer.begin("Generate final output files")
    let results_wait_group: sync::WaitGroup = sync::WaitGroup {}
    let mutable results = ([[graph::OutputFile]])::with_length(c.chunks.length())
    results_wait_group.add(c.chunks.length())
    for (chunk_index_2, chunk_1) in c.chunks {
        concurrently { function(chunk_index_3: integer, chunk_2: ChunkInfo) {
                let mutable output_files: [graph::OutputFile] = nil
                let mutable comment_prefix: string = ""
                let mutable comment_suffix: string = ""
                when chunk_2.chunk_repr is {
                    &ChunkReprJS as chunk_repr => {
                        for source_index in chunk_repr.files_in_chunk_in_order {
                            output_files = output_files.extend(c.graph.files[source_index].input_file.additional_files)
                        }
                        comment_prefix = "//"
                    }
                    &ChunkReprCSS as chunk_repr => {
                        for source_index_1 in chunk_repr.files_in_chunk_in_order {
                            output_files = output_files.extend(c.graph.files[source_index_1].input_file.additional_files)
                        }
                        comment_prefix = "/*"
                        comment_suffix = " */"
                    }
                }
                let final_rel_dir = c.fs.dir(chunk_2.final_rel_path)
                let (output_contents_joiner, output_source_map_shifts) = c.substitute_final_paths(chunk_2.intermediate_output, function(final_rel_path_for_import: string) -> string {
                    return c.path_between_chunks(final_rel_dir, final_rel_path_for_import)
                })
                if chunk_2.external_legal_comments != nil {
                    let final_rel_path_for_legal_comments = chunk_2.final_rel_path + ".LEGAL.txt"
                    if c.options.legal_comments == config::LEGAL_COMMENTS_LINKED_WITH_COMMENT {
                        let mutable import_path = c.path_between_chunks(final_rel_dir, final_rel_path_for_legal_comments)
                        import_path = strings::trim_prefix(import_path, "./")
                        output_contents_joiner.ensure_newline_at_end()
                        output_contents_joiner.add_string("/*! For license information please see ")
                        output_contents_joiner.add_string(import_path)
                        output_contents_joiner.add_string(" */\n")
                    }
                    output_files = output_files.appending(graph::OutputFile { abs_path: c.fs.join(c.options.abs_output_dir, final_rel_path_for_legal_comments), contents: chunk_2.external_legal_comments, json_metadata_chunk: fmt::sprintf("{\n      \"imports\": [],\n      \"exports\": [],\n      \"inputs\": {},\n      \"bytes\": %d\n    }", chunk_2.external_legal_comments.length()) })
                }
                if (c.options.source_map != config::SOURCE_MAP_NONE) and chunk_2.output_source_map.has_content() {
                    let output_source_map = chunk_2.output_source_map.finalize(output_source_map_shifts)
                    let final_rel_path_for_source_map = chunk_2.final_rel_path + ".map"
                    when c.options.source_map is {
                        config::SOURCE_MAP_LINKED_WITH_COMMENT => {
                            let mutable import_path_1 = c.path_between_chunks(final_rel_dir, final_rel_path_for_source_map)
                            import_path_1 = strings::trim_prefix(import_path_1, "./")
                            output_contents_joiner.ensure_newline_at_end()
                            output_contents_joiner.add_string(comment_prefix)
                            output_contents_joiner.add_string("# sourceMappingURL=")
                            output_contents_joiner.add_string(import_path_1)
                            output_contents_joiner.add_string(comment_suffix)
                            output_contents_joiner.add_string("\n")
                        }
                        config::SOURCE_MAP_INLINE | config::SOURCE_MAP_INLINE_AND_EXTERNAL => {
                            output_contents_joiner.ensure_newline_at_end()
                            output_contents_joiner.add_string(comment_prefix)
                            output_contents_joiner.add_string("# sourceMappingURL=data:application/json;base64,")
                            output_contents_joiner.add_string(base64::std_encoding.encode_to_string(output_source_map))
                            output_contents_joiner.add_string(comment_suffix)
                            output_contents_joiner.add_string("\n")
                        }
                    }
                    when c.options.source_map is {
                        config::SOURCE_MAP_LINKED_WITH_COMMENT | config::SOURCE_MAP_INLINE_AND_EXTERNAL | config::SOURCE_MAP_EXTERNAL_WITHOUT_COMMENT => {
                            output_files = output_files.appending(graph::OutputFile { abs_path: c.fs.join(c.options.abs_output_dir, final_rel_path_for_source_map), contents: output_source_map, json_metadata_chunk: fmt::sprintf("{\n      \"imports\": [],\n      \"exports\": [],\n      \"inputs\": {},\n      \"bytes\": %d\n    }", output_source_map.length()) })
                        }
                    }
                }
                let output_contents = output_contents_joiner.done()
                let mutable json_metadata_chunk: string = ""
                if c.options.needs_metafile {
                    let json_metadata_chunk_pieces = c.break_joiner_into_pieces(chunk_2.json_metadata_chunk_callback(output_contents.length()))
                    let (json_metadata_chunk_bytes, _) = c.substitute_final_paths(json_metadata_chunk_pieces, function(final_rel_path_for_import_1: string) -> string {
                        return resolver::pretty_path(c.fs, logger::Path { text: c.fs.join(c.options.abs_output_dir, final_rel_path_for_import_1), namespace: "file" })
                    })
                    json_metadata_chunk = (json_metadata_chunk_bytes.done() as string)
                }
                output_files = output_files.appending(graph::OutputFile { abs_path: c.fs.join(c.options.abs_output_dir, chunk_2.final_rel_path), contents: output_contents, json_metadata_chunk: json_metadata_chunk, is_executable: chunk_2.is_executable })
                results[chunk_index_3] = output_files
                results_wait_group.done()
            }(chunk_index_2, chunk_1) }
    }
    results_wait_group.wait()
    c.timer.end("Generate final output files")
    let mutable output_files_len = additional_files.length()
    for result in results {
        output_files_len += result.length()
    }
    let mutable output_files_1 = ([graph::OutputFile])::with_capacity(output_files_len)
    output_files_1 = output_files_1.extend(additional_files)
    for result_1 in results {
        output_files_1 = output_files_1.extend(result_1)
    }
    return output_files_1
}

// Given a set of output pieces (i.e. a buffer already divided into the spans
// between import paths), substitute the final import paths in and then join
// everything into a single byte buffer.
function (c: &LinkerContext).substitute_final_paths(intermediate_output: IntermediateOutput, modify_path: (string) -> string) -> (helpers::Joiner, [sourcemap::SourceMapShift]) {
    let mutable j: helpers::Joiner = helpers::Joiner {}
    _ = j
    let mutable shifts: [sourcemap::SourceMapShift] = nil
    _ = shifts
    if intermediate_output.pieces == nil {
        return (intermediate_output.joiner, ([sourcemap::SourceMapShift]) { sourcemap::SourceMapShift {} })
    }
    let shift: sourcemap::SourceMapShift = sourcemap::SourceMapShift {}
    shifts = ([sourcemap::SourceMapShift])::with_capacity(intermediate_output.pieces.length())
    shifts = shifts.appending(shift)
    for piece in intermediate_output.pieces {
        let data_offset: sourcemap::LineColumnOffset = sourcemap::LineColumnOffset {}
        j.add_bytes(piece.data)
        data_offset.advance_bytes(piece.data)
        shift.before.add(data_offset)
        shift.after.add(data_offset)
        when piece.kind is {
            OUTPUT_PIECE_ASSET_INDEX => {
                let file = c.graph.files[piece.index]
                if file.input_file.additional_files.length() != 1 {
                    panic("Internal error")
                }
                let (mutable rel_path, _) = c.fs.rel(c.options.abs_output_dir, file.input_file.additional_files[0].abs_path)
                rel_path = strings::replace_all(rel_path, "\\", "/")
                let import_path = modify_path(rel_path)
                j.add_string(import_path)
                shift.before.advance_string(file.input_file.unique_key_for_additional_file)
                shift.after.advance_string(import_path)
                shifts = shifts.appending(shift)
            }
            OUTPUT_PIECE_CHUNK_INDEX => {
                let chunk = c.chunks[piece.index]
                let import_path_1 = modify_path(chunk.final_rel_path)
                j.add_string(import_path_1)
                shift.before.advance_string(chunk.unique_key)
                shift.after.advance_string(import_path_1)
                shifts = shifts.appending(shift)
            }
        }
    }
    return (j, shifts)
}

function (c: &LinkerContext).accurate_final_byte_count(output: IntermediateOutput, chunk_final_rel_dir: string) -> integer {
    let mutable count = 0
    for piece in output.pieces {
        count += piece.data.length()
        when piece.kind is {
            OUTPUT_PIECE_ASSET_INDEX => {
                let file = c.graph.files[piece.index]
                if file.input_file.additional_files.length() != 1 {
                    panic("Internal error")
                }
                let (mutable rel_path, _) = c.fs.rel(c.options.abs_output_dir, file.input_file.additional_files[0].abs_path)
                rel_path = strings::replace_all(rel_path, "\\", "/")
                let import_path = c.path_between_chunks(chunk_final_rel_dir, rel_path)
                count += import_path.length()
            }
            OUTPUT_PIECE_CHUNK_INDEX => {
                let chunk = c.chunks[piece.index]
                let import_path_1 = c.path_between_chunks(chunk_final_rel_dir, chunk.final_rel_path)
                count += import_path_1.length()
            }
        }
    }
    return count
}

function (c: &LinkerContext).path_between_chunks(from_rel_dir: string, to_rel_path: string) -> string {
    if c.options.public_path != "" {
        return join_with_public_path(c.options.public_path, to_rel_path)
    }
    let (mutable rel_path, ok) = c.fs.rel(from_rel_dir, to_rel_path)
    if not ok {
        c.log.add_error(nil, logger::Range {}, fmt::sprintf("Cannot traverse from directory %q to chunk %q", from_rel_dir, to_rel_path))
        return ""
    }
    rel_path = strings::replace_all(rel_path, "\\", "/")
    if not strings::has_prefix(rel_path, "./") and not strings::has_prefix(rel_path, "../") {
        rel_path = "./" + rel_path
    }
    return rel_path
}

function (c: &LinkerContext).compute_cross_chunk_dependencies() {
    c.timer.begin("Compute cross-chunk dependencies")
    defer c.timer.end("Compute cross-chunk dependencies")
    if not c.options.code_splitting {
        return
    }
    struct ChunkMeta {
        imports: {js_ast::Ref: boolean},
        exports: {js_ast::Ref: boolean},
        dynamic_imports: {integer: boolean},
    }
    let mutable chunk_metas = ([ChunkMeta])::with_length(c.chunks.length())
    let wait_group = sync::WaitGroup {}
    wait_group.add(c.chunks.length())
    for (chunk_index, chunk) in c.chunks {
        concurrently { function(chunk_index_1: integer, chunk_1: ChunkInfo) {
                let mutable chunk_meta = &chunk_metas[chunk_index_1]
                let mutable imports = ({js_ast::Ref: boolean})::new()
                chunk_meta.imports = imports
                chunk_meta.exports = ({js_ast::Ref: boolean})::new()
                for (source_index, _) in chunk_1.files_with_parts_in_chunk {
                    when c.graph.files[source_index].input_file.repr is {
                        &graph::JSRepr as repr => {
                            for (part_index, part_meta) in repr.ast.parts {
                                if not part_meta.is_live {
                                    continue
                                }
                                let part = &repr.ast.parts[part_index]
                                for import_record_index in part.import_record_indices {
                                    let mutable record = &repr.ast.import_records[import_record_index]
                                    if record.source_index.is_valid() and c.is_external_dynamic_import(record, source_index) {
                                        let other_chunk_index = c.graph.files[record.source_index.get_index()].entry_point_chunk_index
                                        record.path.text = c.chunks[other_chunk_index].unique_key
                                        record.source_index = ast::Index32 {}
                                        record.flags |= ast::SHOULD_NOT_BE_EXTERNAL_IN_METAFILE
                                        if (other_chunk_index as integer) != chunk_index_1 {
                                            if chunk_meta.dynamic_imports == nil {
                                                chunk_meta.dynamic_imports = ({integer: boolean})::new()
                                            }
                                            chunk_meta.dynamic_imports[(other_chunk_index as integer)] = true
                                        }
                                    }
                                }
                                for declared in part.declared_symbols {
                                    if declared.is_top_level {
                                        c.graph.symbols.get(declared.ref).chunk_index = ast::make_index32((chunk_index_1 as uint32))
                                    }
                                }
                                for (ref, _) in part.symbol_uses {
                                    let mutable symbol = c.graph.symbols.get(ref)
                                    if symbol.kind == js_ast::SYMBOL_UNBOUND {
                                        continue
                                    }
                                    if symbol.import_item_status == js_ast::IMPORT_ITEM_MISSING {
                                        continue
                                    }
                                    {
                                        let (import_data, ok) = repr.meta.imports_to_bind[ref]
                                        if ok {
                                            ref = import_data.ref
                                            symbol = c.graph.symbols.get(ref)
                                        } else if (repr.meta.wrap == graph::WRAP_CJS) and (ref != repr.ast.wrapper_ref) {
                                            continue
                                        }
                                    }
                                    if symbol.namespace_alias != nil {
                                        ref = symbol.namespace_alias.namespace_ref
                                    }
                                    imports[ref] = true
                                }
                            }
                        }
                    }
                }
                if chunk_1.is_entry_point {
                    {
                        let (repr_1, ok_1) = try_as<&graph::JSRepr>(c.graph.files[chunk_1.source_index].input_file.repr)
                        if ok_1 {
                            if repr_1.meta.wrap != graph::WRAP_CJS {
                                for alias_ in repr_1.meta.sorted_and_filtered_export_aliases {
                                    let export_ = repr_1.meta.resolved_exports[alias_]
                                    let mutable target_ref = export_.ref
                                    {
                                        let (import_data_1, ok_2) = assert_as<&graph::JSRepr>(c.graph.files[export_.source_index].input_file.repr).meta.imports_to_bind[target_ref]
                                        if ok_2 {
                                            target_ref = import_data_1.ref
                                        }
                                    }
                                    {
                                        let mutable symbol_1 = c.graph.symbols.get(target_ref)
                                        if symbol_1.namespace_alias != nil {
                                            target_ref = symbol_1.namespace_alias.namespace_ref
                                        }
                                    }
                                    imports[target_ref] = true
                                }
                            }
                            if repr_1.meta.force_include_exports_for_entry_point {
                                imports[repr_1.ast.exports_ref] = true
                            }
                            if repr_1.meta.wrap != graph::WRAP_NONE {
                                imports[repr_1.ast.wrapper_ref] = true
                            }
                        }
                    }
                }
                wait_group.done()
            }(chunk_index, chunk) }
    }
    wait_group.wait()
    for chunk_index_2 in 0..<c.chunks.length() {
        let mutable chunk_2 = &c.chunks[chunk_index_2]
        let (mutable chunk_repr, ok_3) = try_as<&ChunkReprJS>(chunk_2.chunk_repr)
        if not ok_3 {
            continue
        }
        let mutable chunk_meta_1 = chunk_metas[chunk_index_2]
        chunk_repr.imports_from_other_chunks = ({uint32: CrossChunkImportItemArray})::new()
        for (import_ref, _) in chunk_meta_1.imports {
            {
                let other_chunk_index_1 = c.graph.symbols.get(import_ref).chunk_index
                if other_chunk_index_1.is_valid() {
                    {
                        let other_chunk_index_2 = other_chunk_index_1.get_index()
                        if other_chunk_index_2 != (chunk_index_2 as uint32) {
                            chunk_repr.imports_from_other_chunks[other_chunk_index_2] = chunk_repr.imports_from_other_chunks[other_chunk_index_2].appending(CrossChunkImportItem { ref: import_ref })
                            chunk_metas[other_chunk_index_2].exports[import_ref] = true
                        }
                    }
                }
            }
        }
        if chunk_2.is_entry_point {
            for (other_chunk_index_3, other_chunk) in c.chunks {
                {
                    let (_, ok_4) = try_as<&ChunkReprJS>(other_chunk.chunk_repr)
                    if ok_4 and (chunk_index_2 != other_chunk_index_3) and other_chunk.entry_bits.has_bit(chunk_2.entry_point_bit) {
                        let mutable imports_1 = chunk_repr.imports_from_other_chunks[(other_chunk_index_3 as uint32)]
                        chunk_repr.imports_from_other_chunks[(other_chunk_index_3 as uint32)] = imports_1
                    }
                }
            }
        }
        if chunk_meta_1.dynamic_imports != nil {
            let mutable sorted_dynamic_imports = ([integer])::with_capacity(chunk_meta_1.dynamic_imports.length())
            for (chunk_index_3, _) in chunk_meta_1.dynamic_imports {
                sorted_dynamic_imports = sorted_dynamic_imports.appending(chunk_index_3)
            }
            sort::ints(sorted_dynamic_imports)
            for chunk_index_4 in sorted_dynamic_imports {
                chunk_2.cross_chunk_imports = chunk_2.cross_chunk_imports.appending(ChunkImport { import_kind: ast::IMPORT_DYNAMIC, chunk_index: (chunk_index_4 as uint32) })
            }
        }
    }
    for chunk_index_5 in 0..<c.chunks.length() {
        let mutable chunk_3 = &c.chunks[chunk_index_5]
        let (mutable chunk_repr_1, ok_5) = try_as<&ChunkReprJS>(chunk_3.chunk_repr)
        if not ok_5 {
            continue
        }
        chunk_repr_1.exports_to_other_chunks = ({js_ast::Ref: string})::new()
        when c.options.output_format is {
            config::FORMAT_ES_MODULE => {
                let r = renamer::ExportRenamer {}
                let mutable items: [js_ast::ClauseItem] = nil
                for export__1 in c.sorted_cross_chunk_export_items(chunk_metas[chunk_index_5].exports) {
                    let mutable alias__1: string = ""
                    if c.options.minify_identifiers {
                        alias__1 = r.next_minified_name()
                    } else {
                        alias__1 = r.next_renamed_name(c.graph.symbols.get(export__1.ref).original_name)
                    }
                    items = items.appending(js_ast::ClauseItem { name: js_ast::LocRef { ref: export__1.ref }, alias: alias__1 })
                    chunk_repr_1.exports_to_other_chunks[export__1.ref] = alias__1
                }
                if items.length() > 0 {
                    chunk_repr_1.cross_chunk_suffix_stmts = ([js_ast::Stmt]) { js_ast::Stmt { data: &js_ast::SExportClause { items: items } } }
                }
            }
            _ => {
                panic("Internal error")
            }
        }
    }
    for chunk_index_6 in 0..<c.chunks.length() {
        let mutable chunk_4 = &c.chunks[chunk_index_6]
        let (mutable chunk_repr_2, ok_6) = try_as<&ChunkReprJS>(chunk_4.chunk_repr)
        if not ok_6 {
            continue
        }
        let mutable cross_chunk_prefix_stmts: [js_ast::Stmt] = nil
        for cross_chunk_import in c.sorted_cross_chunk_imports(chunk_repr_2.imports_from_other_chunks) {
            when c.options.output_format is {
                config::FORMAT_ES_MODULE => {
                    let mutable items_1: [js_ast::ClauseItem] = nil
                    for item in cross_chunk_import.sorted_import_items {
                        items_1 = items_1.appending(js_ast::ClauseItem { name: js_ast::LocRef { ref: item.ref }, alias: item.export_alias })
                    }
                    let import_record_index_1 = (chunk_4.cross_chunk_imports.length() as uint32)
                    chunk_4.cross_chunk_imports = chunk_4.cross_chunk_imports.appending(ChunkImport { import_kind: ast::IMPORT_STMT, chunk_index: cross_chunk_import.chunk_index })
                    if items_1.length() > 0 {
                        cross_chunk_prefix_stmts = cross_chunk_prefix_stmts.appending(js_ast::Stmt { data: &js_ast::SImport { items: &items_1, import_record_index: import_record_index_1 } })
                    } else {
                        cross_chunk_prefix_stmts = cross_chunk_prefix_stmts.appending(js_ast::Stmt { data: &js_ast::SImport { import_record_index: import_record_index_1 } })
                    }
                }
                _ => {
                    panic("Internal error")
                }
            }
        }
        chunk_repr_2.cross_chunk_prefix_stmts = cross_chunk_prefix_stmts
    }
}

struct CrossChunkImport {
    sorted_import_items: CrossChunkImportItemArray,
    chunk_index: uint32,
}

// This type is just so we can use Go's native sort function
type CrossChunkImportArray = [CrossChunkImport]

export function (a: CrossChunkImportArray).len() -> integer {
    return a.length()
}

export function (mutable a: CrossChunkImportArray).swap(i: integer, j: integer) {
    (a[i], a[j]) = (a[j], a[i])
}

export function (a: CrossChunkImportArray).less(i: integer, j: integer) -> boolean {
    return a[i].chunk_index < a[j].chunk_index
}

// Sort cross-chunk imports by chunk name for determinism
function (c: &LinkerContext).sorted_cross_chunk_imports(imports_from_other_chunks: {uint32: CrossChunkImportItemArray}) -> CrossChunkImportArray {
    let mutable result = make(CrossChunkImportArray, 0, imports_from_other_chunks.length())
    for (other_chunk_index, import_items) in imports_from_other_chunks {
        let other_chunk = &c.chunks[other_chunk_index]
        let exports_to_other_chunks = assert_as<&ChunkReprJS>(other_chunk.chunk_repr).exports_to_other_chunks
        for (i, item) in import_items {
            import_items[i].export_alias = exports_to_other_chunks[item.ref]
        }
        sort::sort(import_items)
        result = result.appending(CrossChunkImport { chunk_index: other_chunk_index, sorted_import_items: import_items })
    }
    sort::sort(result)
    return result
}

struct CrossChunkImportItem {
    export_alias: string,
    ref: js_ast::Ref,
}

// This type is just so we can use Go's native sort function
type CrossChunkImportItemArray = [CrossChunkImportItem]

export function (a: CrossChunkImportItemArray).len() -> integer {
    return a.length()
}

export function (mutable a: CrossChunkImportItemArray).swap(i: integer, j: integer) {
    (a[i], a[j]) = (a[j], a[i])
}

export function (a: CrossChunkImportItemArray).less(i: integer, j: integer) -> boolean {
    return a[i].export_alias < a[j].export_alias
}

// The sort order here is arbitrary but needs to be consistent between builds.
// The InnerIndex should be stable because the parser for a single file is
// single-threaded and deterministically assigns out InnerIndex values
// sequentially. But the SourceIndex should be unstable because the main thread
// assigns out source index values sequentially to newly-discovered dependencies
// in a multi-threaded producer/consumer relationship. So instead we use the
// index of the source in the DFS order over all entry points for stability.
struct StableRef {
    export stable_source_index: uint32 `json:"StableSourceIndex" xml:"StableSourceIndex,xdefault"`,
    export ref: js_ast::Ref `json:"Ref" xml:"Ref,xdefault"`,
}

// This type is just so we can use Go's native sort function
type StableRefArray = [StableRef]

export function (a: StableRefArray).len() -> integer {
    return a.length()
}

export function (mutable a: StableRefArray).swap(i: integer, j: integer) {
    (a[i], a[j]) = (a[j], a[i])
}

export function (a: StableRefArray).less(i: integer, j: integer) -> boolean {
    let (ai, aj) = (a[i], a[j])
    return (ai.stable_source_index < aj.stable_source_index) or ((ai.stable_source_index == aj.stable_source_index) and (ai.ref.inner_index < aj.ref.inner_index))
}

// Sort cross-chunk exports by chunk name for determinism
function (c: &LinkerContext).sorted_cross_chunk_export_items(export_refs: {js_ast::Ref: boolean}) -> StableRefArray {
    let mutable result = make(StableRefArray, 0, export_refs.length())
    for (ref, _) in export_refs {
        result = result.appending(StableRef { stable_source_index: c.graph.stable_source_indices[ref.source_index], ref: ref })
    }
    sort::sort(result)
    return result
}

function (c: &LinkerContext).scan_imports_and_exports() {
    c.timer.begin("Scan imports and exports")
    defer c.timer.end("Scan imports and exports")
    c.timer.begin("Step 1")
    for source_index in c.graph.reachable_files {
        let mutable file = &c.graph.files[source_index]
        let mutable additional_files = file.input_file.additional_files
        when file.input_file.repr is {
            &graph::CSSRepr as repr => {
                for import_record_index in 0..<repr.ast.import_records.length() {
                    {
                        let mutable record = &repr.ast.import_records[import_record_index]
                        if record.source_index.is_valid() {
                            let other_file = &c.graph.files[record.source_index.get_index()]
                            {
                                let (mutable other_repr, ok) = try_as<&graph::JSRepr>(other_file.input_file.repr)
                                if ok {
                                    record.path.text = other_repr.ast.url_for_css
                                    record.path.namespace = ""
                                    record.source_index = ast::Index32 {}
                                    if other_file.input_file.loader == config::LOADER_EMPTY {
                                        record.flags |= ast::WAS_LOADED_WITH_EMPTY_LOADER
                                    } else {
                                        record.flags |= ast::SHOULD_NOT_BE_EXTERNAL_IN_METAFILE
                                    }
                                    additional_files = additional_files.extend(other_file.input_file.additional_files)
                                }
                            }
                        } else if record.copy_source_index.is_valid() {
                            let other_file_1 = &c.graph.files[record.copy_source_index.get_index()]
                            {
                                let (mutable other_repr_1, ok_1) = try_as<&graph::CopyRepr>(other_file_1.input_file.repr)
                                if ok_1 {
                                    record.path.text = other_repr_1.url_for_code
                                    record.path.namespace = ""
                                    record.copy_source_index = ast::Index32 {}
                                    record.flags |= ast::SHOULD_NOT_BE_EXTERNAL_IN_METAFILE
                                    additional_files = additional_files.extend(other_file_1.input_file.additional_files)
                                }
                            }
                        }
                    }
                }
            }
            &graph::JSRepr as repr => {
                for import_record_index_1 in 0..<repr.ast.import_records.length() {
                    let mutable record_1 = &repr.ast.import_records[import_record_index_1]
                    if not record_1.source_index.is_valid() {
                        if record_1.copy_source_index.is_valid() {
                            let other_file_2 = &c.graph.files[record_1.copy_source_index.get_index()]
                            {
                                let (mutable other_repr_2, ok_2) = try_as<&graph::CopyRepr>(other_file_2.input_file.repr)
                                if ok_2 {
                                    record_1.path.text = other_repr_2.url_for_code
                                    record_1.path.namespace = ""
                                    record_1.copy_source_index = ast::Index32 {}
                                    record_1.flags |= ast::SHOULD_NOT_BE_EXTERNAL_IN_METAFILE
                                    additional_files = additional_files.extend(other_file_2.input_file.additional_files)
                                }
                            }
                        }
                        continue
                    }
                    let other_file_3 = &c.graph.files[record_1.source_index.get_index()]
                    let mutable other_repr_3 = assert_as<&graph::JSRepr>(other_file_3.input_file.repr)
                    when record_1.kind is {
                        ast::IMPORT_STMT => {
                            if (record_1.flags.has(ast::CONTAINS_IMPORT_STAR) or record_1.flags.has(ast::CONTAINS_DEFAULT_ALIAS)) and (other_repr_3.ast.exports_kind == js_ast::EXPORTS_NONE) and not other_repr_3.ast.has_lazy_export {
                                other_repr_3.meta.wrap = graph::WRAP_CJS
                                other_repr_3.ast.exports_kind = js_ast::EXPORTS_COMMON_JS
                            }
                        }
                        ast::IMPORT_REQUIRE => {
                            if other_repr_3.ast.exports_kind == js_ast::EXPORTS_ESM {
                                other_repr_3.meta.wrap = graph::WRAP_ESM
                            } else {
                                other_repr_3.meta.wrap = graph::WRAP_CJS
                                other_repr_3.ast.exports_kind = js_ast::EXPORTS_COMMON_JS
                            }
                        }
                        ast::IMPORT_DYNAMIC => {
                            if not c.options.code_splitting {
                                if other_repr_3.ast.exports_kind == js_ast::EXPORTS_ESM {
                                    other_repr_3.meta.wrap = graph::WRAP_ESM
                                } else {
                                    other_repr_3.meta.wrap = graph::WRAP_CJS
                                    other_repr_3.ast.exports_kind = js_ast::EXPORTS_COMMON_JS
                                }
                            }
                        }
                    }
                }
                if (repr.ast.exports_kind == js_ast::EXPORTS_COMMON_JS) and (not file.is_entry_point() or (c.options.output_format == config::FORMAT_IIFE) or (c.options.output_format == config::FORMAT_ES_MODULE)) {
                    repr.meta.wrap = graph::WRAP_CJS
                }
            }
        }
        file.input_file.additional_files = additional_files
    }
    c.timer.end("Step 1")
    c.timer.begin("Step 2")
    for source_index_1 in c.graph.reachable_files {
        let (mutable repr_1, ok_3) = try_as<&graph::JSRepr>(c.graph.files[source_index_1].input_file.repr)
        if not ok_3 {
            continue
        }
        if repr_1.meta.wrap != graph::WRAP_NONE {
            c.recursively_wrap_dependencies(source_index_1)
        }
        if repr_1.ast.export_star_import_records.length() > 0 {
            let visited = ({uint32: boolean})::new()
            c.has_dynamic_exports_due_to_export_star(source_index_1, visited)
        }
        for record_2 in repr_1.ast.import_records {
            if record_2.source_index.is_valid() {
                let mutable other_repr_4 = assert_as<&graph::JSRepr>(c.graph.files[record_2.source_index.get_index()].input_file.repr)
                if other_repr_4.ast.exports_kind == js_ast::EXPORTS_COMMON_JS {
                    c.recursively_wrap_dependencies(record_2.source_index.get_index())
                }
            }
        }
    }
    c.timer.end("Step 2")
    c.timer.begin("Step 3")
    let export_star_stack = ([uint32])::with_capacity(32)
    for source_index_2 in c.graph.reachable_files {
        let (mutable repr_2, ok_4) = try_as<&graph::JSRepr>(c.graph.files[source_index_2].input_file.repr)
        if not ok_4 {
            continue
        }
        if repr_2.ast.has_lazy_export {
            c.generate_code_for_lazy_export(source_index_2)
        }
        if repr_2.ast.export_star_import_records.length() > 0 {
            c.add_exports_for_export_star(repr_2.meta.resolved_exports, source_index_2, export_star_stack)
        }
        repr_2.meta.resolved_export_star = &graph::ExportData { ref: repr_2.ast.exports_ref, source_index: source_index_2 }
    }
    c.timer.end("Step 3")
    c.timer.begin("Step 4")
    for source_index_3 in c.graph.reachable_files {
        let mutable file_1 = &c.graph.files[source_index_3]
        let (mutable repr_3, ok_5) = try_as<&graph::JSRepr>(file_1.input_file.repr)
        if not ok_5 {
            continue
        }
        if repr_3.ast.named_imports.length() > 0 {
            c.match_imports_with_exports_for_file((source_index_3 as uint32))
        }
        if file_1.is_entry_point() and (repr_3.ast.exports_kind == js_ast::EXPORTS_COMMON_JS) and (repr_3.meta.wrap == graph::WRAP_NONE) and ((c.options.output_format == config::FORMAT_PRESERVE) or (c.options.output_format == config::FORMAT_COMMON_JS)) {
            let exports_ref = js_ast::follow_symbols(c.graph.symbols, repr_3.ast.exports_ref)
            let module_ref = js_ast::follow_symbols(c.graph.symbols, repr_3.ast.module_ref)
            c.graph.symbols.get(exports_ref).kind = js_ast::SYMBOL_UNBOUND
            c.graph.symbols.get(module_ref).kind = js_ast::SYMBOL_UNBOUND
        } else if repr_3.meta.force_include_exports_for_entry_point or (repr_3.ast.exports_kind != js_ast::EXPORTS_COMMON_JS) {
            repr_3.meta.needs_exports_variable = true
        }
        c.create_wrapper_for_file((source_index_3 as uint32))
    }
    c.timer.end("Step 4")
    c.timer.begin("Step 5")
    let wait_group = sync::WaitGroup {}
    for source_index_4 in c.graph.reachable_files {
        let (mutable repr_4, ok_6) = try_as<&graph::JSRepr>(c.graph.files[source_index_4].input_file.repr)
        if not ok_6 {
            continue
        }
        wait_group.add(1)
        concurrently { function(source_index_5: uint32, mutable repr_5: &graph::JSRepr) {
                let mutable aliases = ([string])::with_capacity(repr_5.meta.resolved_exports.length())
                label 'next_alias:
                for (alias_, export_) in repr_5.meta.resolved_exports {
                    let other_file_4 = &c.graph.files[export_.source_index].input_file
                    let other_repr_5 = assert_as<&graph::JSRepr>(other_file_4.repr)
                    if export_.potentially_ambiguous_export_star_refs.length() > 0 {
                        let mutable main_ref = export_.ref
                        let mutable main_loc = export_.name_loc
                        {
                            let (imported, ok_7) = other_repr_5.meta.imports_to_bind[export_.ref]
                            if ok_7 {
                                main_ref = imported.ref
                                main_loc = imported.name_loc
                            }
                        }
                        for ambiguous_export in export_.potentially_ambiguous_export_star_refs {
                            let ambiguous_file = &c.graph.files[ambiguous_export.source_index].input_file
                            let ambiguous_repr = assert_as<&graph::JSRepr>(ambiguous_file.repr)
                            let mutable ambiguous_ref = ambiguous_export.ref
                            let mutable ambiguous_loc = ambiguous_export.name_loc
                            {
                                let (imported_1, ok_8) = ambiguous_repr.meta.imports_to_bind[ambiguous_export.ref]
                                if ok_8 {
                                    ambiguous_ref = imported_1.ref
                                    ambiguous_loc = imported_1.name_loc
                                }
                            }
                            if main_ref != ambiguous_ref {
                                let file_2 = &c.graph.files[source_index_5].input_file
                                let other_tracker = logger::make_line_column_tracker(&other_file_4.source)
                                let ambiguous_tracker = logger::make_line_column_tracker(&ambiguous_file.source)
                                c.log.add_id_with_notes(logger::MSG_ID_BUNDLER_AMBIGUOUS_REEXPORT, logger::DEBUG, nil, logger::Range {}, fmt::sprintf("Re-export of %q in %q is ambiguous and has been removed", alias_, file_2.source.pretty_path), ([logger::MsgData]) { other_tracker.msg_data(js_lexer::range_of_identifier(other_file_4.source, main_loc), fmt::sprintf("One definition of %q comes from %q here:", alias_, other_file_4.source.pretty_path)), ambiguous_tracker.msg_data(js_lexer::range_of_identifier(ambiguous_file.source, ambiguous_loc), fmt::sprintf("Another definition of %q comes from %q here:", alias_, ambiguous_file.source.pretty_path)) })
                                continue 'next_alias
                            }
                        }
                    }
                    if other_repr_5.meta.is_probably_type_script_type[export_.ref] {
                        continue
                    }
                    aliases = aliases.appending(alias_)
                }
                sort::strings(aliases)
                repr_5.meta.sorted_and_filtered_export_aliases = aliases
                c.create_exports_for_file((source_index_5 as uint32))
                let mutable local_dependencies = ({uint32: uint32})::new()
                let parts = repr_5.ast.parts
                let mutable named_imports = repr_5.ast.named_imports
                let graph_1 = c.graph
                for part_index in 0..<parts.length() {
                    let mutable part = &parts[part_index]
                    for (ref, properties) in part.import_symbol_property_uses {
                        let mutable use = part.symbol_uses[ref]
                        {
                            let (import_data, ok_9) = repr_5.meta.imports_to_bind[ref]
                            if ok_9 {
                                {
                                    let mutable symbol = graph_1.symbols.get(import_data.ref)
                                    if symbol.kind == js_ast::SYMBOL_TS_ENUM {
                                        {
                                            let (enum, ok_10) = graph_1.ts_enums[import_data.ref]
                                            if ok_10 {
                                                let mutable found_non_inlined_enum = false
                                                for (name, property_use) in properties {
                                                    {
                                                        let (_, ok_11) = enum[name]
                                                        if not ok_11 {
                                                            found_non_inlined_enum = true
                                                            use.count_estimate += property_use.count_estimate
                                                        }
                                                    }
                                                }
                                                if found_non_inlined_enum {
                                                    part.symbol_uses[ref] = use
                                                }
                                            }
                                        }
                                        continue
                                    }
                                }
                            }
                        }
                        for (_, property_use_1) in properties {
                            use.count_estimate += property_use_1.count_estimate
                        }
                        part.symbol_uses[ref] = use
                    }
                    for (ref_1, call_use) in part.symbol_call_uses {
                        let mutable use_1 = part.symbol_uses[ref_1]
                        let mutable symbol_1 = graph_1.symbols.get(ref_1)
                        if symbol_1.kind == js_ast::SYMBOL_IMPORT {
                            {
                                let (import_data_1, ok_12) = repr_5.meta.imports_to_bind[ref_1]
                                if ok_12 {
                                    symbol_1 = graph_1.symbols.get(import_data_1.ref)
                                }
                            }
                        }
                        let flags = symbol_1.flags
                        if (flags & (js_ast::IS_EMPTY_FUNCTION | js_ast::COULD_POTENTIALLY_BE_MUTATED)) == js_ast::IS_EMPTY_FUNCTION {
                            continue
                        } else if (flags & (js_ast::IS_IDENTITY_FUNCTION | js_ast::COULD_POTENTIALLY_BE_MUTATED)) == js_ast::IS_IDENTITY_FUNCTION {
                            call_use.call_count_estimate -= call_use.single_arg_non_spread_call_count_estimate
                            if call_use.call_count_estimate == 0 {
                                continue
                            }
                        }
                        use_1.count_estimate += call_use.call_count_estimate
                        part.symbol_uses[ref_1] = use_1
                    }
                    for (ref_2, _) in part.symbol_uses {
                        if graph_1.const_values != nil {
                            {
                                let (import_data_2, ok_13) = repr_5.meta.imports_to_bind[ref_2]
                                if ok_13 {
                                    {
                                        let (_, is_const_value) = graph_1.const_values[import_data_2.ref]
                                        if is_const_value {
                                            part.symbol_uses.remove(import_data_2.ref)
                                            continue
                                        }
                                    }
                                }
                            }
                        }
                        for other_part_index in repr_5.top_level_symbol_to_parts(ref_2) {
                            {
                                let (old_part_index, ok_14) = local_dependencies[other_part_index]
                                if not ok_14 or (old_part_index != (part_index as uint32)) {
                                    local_dependencies[other_part_index] = (part_index as uint32)
                                    part.dependencies = part.dependencies.appending(js_ast::Dependency { source_index: source_index_5, part_index: other_part_index })
                                }
                            }
                        }
                        {
                            let (mutable named_import, ok_15) = named_imports[ref_2]
                            if ok_15 {
                                named_import.local_parts_with_uses = named_import.local_parts_with_uses.appending((part_index as uint32))
                                named_imports[ref_2] = named_import
                            }
                        }
                    }
                }
                wait_group.done()
            }(source_index_4, repr_4) }
    }
    wait_group.wait()
    c.timer.end("Step 5")
    c.timer.begin("Step 6")
    for source_index_6 in c.graph.reachable_files {
        let mutable file_3 = &c.graph.files[source_index_6]
        let (mutable repr_6, ok_16) = try_as<&graph::JSRepr>(file_3.input_file.repr)
        if not ok_16 {
            continue
        }
        if file_3.is_entry_point() and (c.options.output_format == config::FORMAT_ES_MODULE) {
            let mutable copies = ([js_ast::Ref])::with_length(repr_6.meta.sorted_and_filtered_export_aliases.length())
            for (i, alias__1) in repr_6.meta.sorted_and_filtered_export_aliases {
                copies[i] = c.graph.generate_new_symbol(source_index_6, js_ast::SYMBOL_OTHER, "export_" + alias__1)
            }
            repr_6.meta.cjs_export_copies = copies
        }
        if repr_6.meta.wrap == graph::WRAP_ESM {
            c.graph.symbols.get(repr_6.ast.wrapper_ref).original_name = "init_" + file_3.input_file.source.identifier_name
        }
        if (repr_6.meta.wrap != graph::WRAP_CJS) and (repr_6.ast.exports_kind != js_ast::EXPORTS_COMMON_JS) {
            let name_1 = file_3.input_file.source.identifier_name
            c.graph.symbols.get(repr_6.ast.exports_ref).original_name = name_1 + "_exports"
            c.graph.symbols.get(repr_6.ast.module_ref).original_name = name_1 + "_module"
        }
        if repr_6.meta.needs_export_symbol_from_runtime {
            let runtime_repr = assert_as<&graph::JSRepr>(c.graph.files[runtime::SOURCE_INDEX].input_file.repr)
            let export_ref = runtime_repr.ast.module_scope.members["__export"].ref
            c.graph.generate_symbol_import_and_use(source_index_6, js_ast::NS_EXPORT_PART_INDEX, export_ref, 1, runtime::SOURCE_INDEX)
        }
        for (import_ref, import_data_3) in repr_6.meta.imports_to_bind {
            let resolved_repr = assert_as<&graph::JSRepr>(c.graph.files[import_data_3.source_index].input_file.repr)
            let parts_declaring_symbol = resolved_repr.top_level_symbol_to_parts(import_data_3.ref)
            for part_index_1 in repr_6.ast.named_imports[import_ref].local_parts_with_uses {
                let mutable part_1 = &repr_6.ast.parts[part_index_1]
                for resolved_part_index in parts_declaring_symbol {
                    part_1.dependencies = part_1.dependencies.appending(js_ast::Dependency { source_index: import_data_3.source_index, part_index: resolved_part_index })
                }
                part_1.dependencies = part_1.dependencies.extend(import_data_3.re_exports)
            }
            js_ast::merge_symbols(c.graph.symbols, import_ref, import_data_3.ref)
        }
        if file_3.is_entry_point() {
            let mutable dependencies: [js_ast::Dependency] = nil
            for alias__2 in repr_6.meta.sorted_and_filtered_export_aliases {
                let export__1 = repr_6.meta.resolved_exports[alias__2]
                let mutable target_source_index = export__1.source_index
                let mutable target_ref = export__1.ref
                let mutable target_repr = assert_as<&graph::JSRepr>(c.graph.files[target_source_index].input_file.repr)
                {
                    let (import_data_4, ok_17) = target_repr.meta.imports_to_bind[target_ref]
                    if ok_17 {
                        target_source_index = import_data_4.source_index
                        target_ref = import_data_4.ref
                        target_repr = assert_as<&graph::JSRepr>(c.graph.files[target_source_index].input_file.repr)
                        dependencies = dependencies.extend(import_data_4.re_exports)
                    }
                }
                for part_index_2 in target_repr.top_level_symbol_to_parts(target_ref) {
                    dependencies = dependencies.appending(js_ast::Dependency { source_index: target_source_index, part_index: part_index_2 })
                }
            }
            if repr_6.meta.force_include_exports_for_entry_point {
                dependencies = dependencies.appending(js_ast::Dependency { source_index: source_index_6, part_index: js_ast::NS_EXPORT_PART_INDEX })
            }
            if repr_6.meta.wrap != graph::WRAP_NONE {
                dependencies = dependencies.appending(js_ast::Dependency { source_index: source_index_6, part_index: repr_6.meta.wrapper_part_index.get_index() })
            }
            let entry_point_part_index = c.graph.add_part_to_file(source_index_6, js_ast::Part { dependencies: dependencies, can_be_removed_if_unused: false })
            repr_6.meta.entry_point_part_index = ast::make_index32(entry_point_part_index)
            if repr_6.meta.force_include_exports_for_entry_point {
                c.graph.generate_runtime_symbol_import_and_use(source_index_6, entry_point_part_index, "__toCommonJS", 1)
            }
        }
        for (part_index_3, part_2) in repr_6.ast.parts {
            let mutable to_esm_uses = (0 as uint32)
            let mutable to_common_js_uses = (0 as uint32)
            let mutable runtime_require_uses = (0 as uint32)
            for import_record_index_2 in part_2.import_record_indices {
                let mutable record_3 = &repr_6.ast.import_records[import_record_index_2]
                if not record_3.source_index.is_valid() or c.is_external_dynamic_import(record_3, source_index_6) {
                    if (record_3.kind == ast::IMPORT_REQUIRE) or not c.options.output_format.keep_esm_import_export_syntax() or ((record_3.kind == ast::IMPORT_DYNAMIC) and c.options.unsupported_js_features.has(compat::DYNAMIC_IMPORT)) {
                        if config::should_call_runtime_require(c.options.mode, c.options.output_format) {
                            record_3.flags |= ast::CALL_RUNTIME_REQUIRE
                            runtime_require_uses += 1
                        }
                        if (record_3.kind != ast::IMPORT_REQUIRE) and ((record_3.kind != ast::IMPORT_STMT) or record_3.flags.has(ast::CONTAINS_IMPORT_STAR) or record_3.flags.has(ast::CONTAINS_DEFAULT_ALIAS) or record_3.flags.has(ast::CONTAINS_ES_MODULE_ALIAS)) {
                            record_3.flags |= ast::WRAP_WITH_TO_ESM
                            to_esm_uses += 1
                        }
                    }
                    continue
                }
                let other_source_index = record_3.source_index.get_index()
                let mutable other_repr_6 = assert_as<&graph::JSRepr>(c.graph.files[other_source_index].input_file.repr)
                if other_repr_6.meta.wrap != graph::WRAP_NONE {
                    let wrapper_ref = other_repr_6.ast.wrapper_ref
                    c.graph.generate_symbol_import_and_use(source_index_6, (part_index_3 as uint32), wrapper_ref, 1, other_source_index)
                    if (record_3.kind != ast::IMPORT_REQUIRE) and (other_repr_6.ast.exports_kind == js_ast::EXPORTS_COMMON_JS) {
                        record_3.flags |= ast::WRAP_WITH_TO_ESM
                        to_esm_uses += 1
                    }
                    if (other_repr_6.meta.wrap == graph::WRAP_ESM) and (record_3.kind != ast::IMPORT_STMT) {
                        c.graph.generate_symbol_import_and_use(source_index_6, (part_index_3 as uint32), other_repr_6.ast.exports_ref, 1, other_source_index)
                        if record_3.kind == ast::IMPORT_REQUIRE {
                            record_3.flags |= ast::WRAP_WITH_TO_CJS
                            to_common_js_uses += 1
                        }
                    }
                } else if (record_3.kind == ast::IMPORT_STMT) and (other_repr_6.ast.exports_kind == js_ast::EXPORTS_ESM_WITH_DYNAMIC_FALLBACK) {
                    c.graph.generate_symbol_import_and_use(source_index_6, (part_index_3 as uint32), other_repr_6.ast.exports_ref, 1, other_source_index)
                }
            }
            c.graph.generate_runtime_symbol_import_and_use(source_index_6, (part_index_3 as uint32), "__toESM", to_esm_uses)
            c.graph.generate_runtime_symbol_import_and_use(source_index_6, (part_index_3 as uint32), "__toCommonJS", to_common_js_uses)
            c.graph.generate_runtime_symbol_import_and_use(source_index_6, (part_index_3 as uint32), "__require", runtime_require_uses)
            let mutable re_export_uses = (0 as uint32)
            for import_record_index_3 in repr_6.ast.export_star_import_records {
                let mutable record_4 = &repr_6.ast.import_records[import_record_index_3]
                let mutable happens_at_run_time = not record_4.source_index.is_valid() and (not file_3.is_entry_point() or not c.options.output_format.keep_esm_import_export_syntax())
                if record_4.source_index.is_valid() {
                    let other_source_index_1 = record_4.source_index.get_index()
                    let mutable other_repr_7 = assert_as<&graph::JSRepr>(c.graph.files[other_source_index_1].input_file.repr)
                    if (other_source_index_1 != source_index_6) and other_repr_7.ast.exports_kind.is_dynamic() {
                        happens_at_run_time = true
                    }
                    if other_repr_7.ast.exports_kind == js_ast::EXPORTS_ESM_WITH_DYNAMIC_FALLBACK {
                        c.graph.generate_symbol_import_and_use(source_index_6, (part_index_3 as uint32), other_repr_7.ast.exports_ref, 1, other_source_index_1)
                    }
                }
                if happens_at_run_time {
                    c.graph.generate_symbol_import_and_use(source_index_6, (part_index_3 as uint32), repr_6.ast.exports_ref, 1, source_index_6)
                    record_4.flags |= ast::CALLS_RUN_TIME_RE_EXPORT_FN
                    repr_6.ast.uses_exports_ref = true
                    re_export_uses += 1
                }
            }
            c.graph.generate_runtime_symbol_import_and_use(source_index_6, (part_index_3 as uint32), "__reExport", re_export_uses)
        }
    }
    c.timer.end("Step 6")
}

function (c: &LinkerContext).generate_code_for_lazy_export(source_index: uint32) {
    let file = &c.graph.files[source_index]
    let mutable repr = assert_as<&graph::JSRepr>(file.input_file.repr)
    if repr.ast.parts.length() < 1 {
        panic("Internal error")
    }
    let mutable part = &repr.ast.parts[1]
    if part.stmts.length() != 1 {
        panic("Internal error")
    }
    let (lazy, ok) = try_as<&js_ast::SLazyExport>(part.stmts[0].data)
    if not ok {
        panic("Internal error")
    }
    if repr.ast.exports_kind == js_ast::EXPORTS_COMMON_JS {
        part.stmts = ([js_ast::Stmt]) { js_ast::assign_stmt(js_ast::Expr { loc: lazy.value.loc, data: &js_ast::EDot { target: js_ast::Expr { loc: lazy.value.loc, data: &js_ast::EIdentifier { ref: repr.ast.module_ref } }, name: "exports", name_loc: lazy.value.loc } }, lazy.value) }
        c.graph.generate_symbol_import_and_use(source_index, 0, repr.ast.module_ref, 1, source_index)
        return
    }
    part.stmts = nil
    let generate_export = function(name: string, alias_: string) -> (js_ast::Ref, uint32) {
        let ref = c.graph.generate_new_symbol(source_index, js_ast::SYMBOL_OTHER, name)
        let part_index = c.graph.add_part_to_file(source_index, js_ast::Part { declared_symbols: ([js_ast::DeclaredSymbol]) { js_ast::DeclaredSymbol { ref: ref, is_top_level: true } }, can_be_removed_if_unused: true })
        c.graph.generate_symbol_import_and_use(source_index, part_index, repr.ast.module_ref, 1, source_index)
        repr.meta.top_level_symbol_to_parts_overlay[ref] = ([uint32]) { part_index }
        repr.meta.resolved_exports[alias_] = graph::ExportData { ref: ref, source_index: source_index }
        return (ref, part_index)
    }
    let json_value = lazy.value
    {
        let (object, ok_1) = try_as<&js_ast::EObject>(json_value.data)
        if ok_1 {
            for property in object.properties {
                {
                    let (str, ok_2) = try_as<&js_ast::EString>(property.key.data)
                    if ok_2 and (not file.is_entry_point() or js_ast::is_identifier_utf16(str.value) or not c.options.unsupported_js_features.has(compat::ARBITRARY_MODULE_NAMESPACE_NAMES)) {
                        {
                            let name_1 = helpers::utf16_to_string(str.value)
                            if name_1 != "default" {
                                let (ref_1, part_index_1) = generate_export(name_1, name_1)
                                repr.ast.parts[part_index_1].stmts = ([js_ast::Stmt]) { js_ast::Stmt { loc: property.key.loc, data: &js_ast::SLocal { is_export: true, decls: ([js_ast::Decl]) { js_ast::Decl { binding: js_ast::Binding { loc: property.key.loc, data: &js_ast::BIdentifier { ref: ref_1 } }, value_or_nil: property.value_or_nil } } } } }
                            }
                        }
                    }
                }
            }
        }
    }
    let (ref_2, part_index_2) = generate_export(file.input_file.source.identifier_name + "_default", "default")
    repr.ast.parts[part_index_2].stmts = ([js_ast::Stmt]) { js_ast::Stmt { loc: json_value.loc, data: &js_ast::SExportDefault { default_name: js_ast::LocRef { loc: json_value.loc, ref: ref_2 }, value: js_ast::Stmt { loc: json_value.loc, data: &js_ast::SExpr { value: json_value } } } } }
}

function (c: &LinkerContext).create_exports_for_file(source_index: uint32) {
    let file = &c.graph.files[source_index]
    let mutable repr = assert_as<&graph::JSRepr>(file.input_file.repr)
    let mutable properties = ([js_ast::Property])::with_length(0)
    let mutable ns_export_dependencies = ([js_ast::Dependency])::with_length(0)
    let mutable ns_export_symbol_uses = ({js_ast::Ref: js_ast::SymbolUse})::new()
    for alias_ in repr.meta.sorted_and_filtered_export_aliases {
        let mutable export_ = repr.meta.resolved_exports[alias_]
        {
            let (import_data, ok) = assert_as<&graph::JSRepr>(c.graph.files[export_.source_index].input_file.repr).meta.imports_to_bind[export_.ref]
            if ok {
                export_.ref = import_data.ref
                export_.source_index = import_data.source_index
                ns_export_dependencies = ns_export_dependencies.extend(import_data.re_exports)
            }
        }
        let mutable value: js_ast::Expr = js_ast::Expr {}
        if c.graph.symbols.get(export_.ref).namespace_alias != nil {
            value = js_ast::Expr { data: &js_ast::EImportIdentifier { ref: export_.ref } }
        } else {
            value = js_ast::Expr { data: &js_ast::EIdentifier { ref: export_.ref } }
        }
        let mutable getter: js_ast::Expr = js_ast::Expr {}
        let body = js_ast::FnBody { block: js_ast::SBlock { stmts: ([js_ast::Stmt]) { js_ast::Stmt { loc: value.loc, data: &js_ast::SReturn { value_or_nil: value } } } } }
        if c.options.unsupported_js_features.has(compat::ARROW) {
            getter = js_ast::Expr { data: &js_ast::EFunction { fn: js_ast::Fn { body: body } } }
        } else {
            getter = js_ast::Expr { data: &js_ast::EArrow { prefer_expr: true, body: body } }
        }
        properties = properties.appending(js_ast::Property { key: js_ast::Expr { data: &js_ast::EString { value: helpers::string_to_utf16(alias_) } }, value_or_nil: getter })
        ns_export_symbol_uses[export_.ref] = js_ast::SymbolUse { count_estimate: 1 }
        for part_index in assert_as<&graph::JSRepr>(c.graph.files[export_.source_index].input_file.repr).top_level_symbol_to_parts(export_.ref) {
            ns_export_dependencies = ns_export_dependencies.appending(js_ast::Dependency { source_index: export_.source_index, part_index: part_index })
        }
    }
    let mutable declared_symbols = ([js_ast::DeclaredSymbol])::with_length(0)
    let mutable ns_export_stmts: [js_ast::Stmt] = nil
    if repr.meta.needs_exports_variable {
        ns_export_stmts = ns_export_stmts.appending(js_ast::Stmt { data: &js_ast::SLocal { decls: ([js_ast::Decl]) { js_ast::Decl { binding: js_ast::Binding { data: &js_ast::BIdentifier { ref: repr.ast.exports_ref } }, value_or_nil: js_ast::Expr { data: &js_ast::EObject {} } } } } })
        declared_symbols = declared_symbols.appending(js_ast::DeclaredSymbol { ref: repr.ast.exports_ref, is_top_level: true })
    }
    let mutable export_ref = js_ast::invalid_ref
    if properties.length() > 0 {
        let runtime_repr = assert_as<&graph::JSRepr>(c.graph.files[runtime::SOURCE_INDEX].input_file.repr)
        export_ref = runtime_repr.ast.module_scope.members["__export"].ref
        ns_export_stmts = ns_export_stmts.appending(js_ast::Stmt { data: &js_ast::SExpr { value: js_ast::Expr { data: &js_ast::ECall { target: js_ast::Expr { data: &js_ast::EIdentifier { ref: export_ref } }, args: ([js_ast::Expr]) { js_ast::Expr { data: &js_ast::EIdentifier { ref: repr.ast.exports_ref } }, js_ast::Expr { data: &js_ast::EObject { properties: properties } } } } } } })
        for part_index_1 in runtime_repr.top_level_symbol_to_parts(export_ref) {
            ns_export_dependencies = ns_export_dependencies.appending(js_ast::Dependency { source_index: runtime::SOURCE_INDEX, part_index: part_index_1 })
        }
        repr.ast.uses_exports_ref = true
    }
    if repr.meta.force_include_exports_for_entry_point and (c.options.output_format == config::FORMAT_COMMON_JS) {
        let runtime_repr_1 = assert_as<&graph::JSRepr>(c.graph.files[runtime::SOURCE_INDEX].input_file.repr)
        let to_common_js_ref = runtime_repr_1.ast.named_exports["__toCommonJS"].ref
        ns_export_stmts = ns_export_stmts.appending(js_ast::assign_stmt(js_ast::Expr { data: &js_ast::EDot { target: js_ast::Expr { data: &js_ast::EIdentifier { ref: c.unbound_module_ref } }, name: "exports" } }, js_ast::Expr { data: &js_ast::ECall { target: js_ast::Expr { data: &js_ast::EIdentifier { ref: to_common_js_ref } }, args: ([js_ast::Expr]) { js_ast::Expr { data: &js_ast::EIdentifier { ref: repr.ast.exports_ref } } } } }))
    }
    if ns_export_stmts.length() > 0 {
        repr.ast.parts[js_ast::NS_EXPORT_PART_INDEX] = js_ast::Part { stmts: ns_export_stmts, symbol_uses: ns_export_symbol_uses, dependencies: ns_export_dependencies, declared_symbols: declared_symbols, can_be_removed_if_unused: true, force_tree_shaking: true }
        if export_ref != js_ast::invalid_ref {
            repr.meta.needs_export_symbol_from_runtime = true
        }
    }
}

function (c: &LinkerContext).create_wrapper_for_file(source_index: uint32) {
    let mutable repr = assert_as<&graph::JSRepr>(c.graph.files[source_index].input_file.repr)
    when repr.meta.wrap is {
        graph::WRAP_CJS => {
            let runtime_repr = assert_as<&graph::JSRepr>(c.graph.files[runtime::SOURCE_INDEX].input_file.repr)
            let common_js_parts = runtime_repr.top_level_symbol_to_parts(c.cjs_runtime_ref)
            let mutable dependencies = ([js_ast::Dependency])::with_length(common_js_parts.length())
            for (i, part_index) in common_js_parts {
                dependencies[i] = js_ast::Dependency { source_index: runtime::SOURCE_INDEX, part_index: part_index }
            }
            let part_index_1 = c.graph.add_part_to_file(source_index, js_ast::Part { symbol_uses: ({js_ast::Ref: js_ast::SymbolUse}) { repr.ast.wrapper_ref: js_ast::SymbolUse { count_estimate: 1 } }, declared_symbols: ([js_ast::DeclaredSymbol]) { js_ast::DeclaredSymbol { ref: repr.ast.exports_ref, is_top_level: true }, js_ast::DeclaredSymbol { ref: repr.ast.module_ref, is_top_level: true }, js_ast::DeclaredSymbol { ref: repr.ast.wrapper_ref, is_top_level: true } }, dependencies: dependencies })
            repr.meta.wrapper_part_index = ast::make_index32(part_index_1)
            c.graph.generate_symbol_import_and_use(source_index, part_index_1, c.cjs_runtime_ref, 1, runtime::SOURCE_INDEX)
        }
        graph::WRAP_ESM => {
            let runtime_repr_1 = assert_as<&graph::JSRepr>(c.graph.files[runtime::SOURCE_INDEX].input_file.repr)
            let esm_parts = runtime_repr_1.top_level_symbol_to_parts(c.esm_runtime_ref)
            let mutable dependencies_1 = ([js_ast::Dependency])::with_length(esm_parts.length())
            for (i_1, part_index_2) in esm_parts {
                dependencies_1[i_1] = js_ast::Dependency { source_index: runtime::SOURCE_INDEX, part_index: part_index_2 }
            }
            let part_index_3 = c.graph.add_part_to_file(source_index, js_ast::Part { symbol_uses: ({js_ast::Ref: js_ast::SymbolUse}) { repr.ast.wrapper_ref: js_ast::SymbolUse { count_estimate: 1 } }, declared_symbols: ([js_ast::DeclaredSymbol]) { js_ast::DeclaredSymbol { ref: repr.ast.wrapper_ref, is_top_level: true } }, dependencies: dependencies_1 })
            repr.meta.wrapper_part_index = ast::make_index32(part_index_3)
            c.graph.generate_symbol_import_and_use(source_index, part_index_3, c.esm_runtime_ref, 1, runtime::SOURCE_INDEX)
        }
    }
}

function (mutable c: &LinkerContext).match_imports_with_exports_for_file(source_index: uint32) {
    let file = &c.graph.files[source_index]
    let mutable repr = assert_as<&graph::JSRepr>(file.input_file.repr)
    let mutable sorted_import_refs = ([integer])::with_capacity(repr.ast.named_imports.length())
    for (ref, _) in repr.ast.named_imports {
        sorted_import_refs = sorted_import_refs.appending((ref.inner_index as integer))
    }
    sort::ints(sorted_import_refs)
    for inner_index in sorted_import_refs {
        c.cycle_detector = c.cycle_detector[..<0]
        let import_ref = js_ast::Ref { source_index: source_index, inner_index: (inner_index as uint32) }
        let (result, re_exports) = c.match_import_with_export(ImportTracker { source_index: source_index, import_ref: import_ref }, nil)
        when result.kind is {
            MATCH_IMPORT_IGNORE => {
            }
            MATCH_IMPORT_NORMAL => {
                repr.meta.imports_to_bind[import_ref] = graph::ImportData { re_exports: re_exports, source_index: result.source_index, ref: result.ref }
            }
            MATCH_IMPORT_NAMESPACE => {
                c.graph.symbols.get(import_ref).namespace_alias = &js_ast::NamespaceAlias { namespace_ref: result.namespace_ref, alias: result.alias }
            }
            MATCH_IMPORT_NORMAL_AND_NAMESPACE => {
                repr.meta.imports_to_bind[import_ref] = graph::ImportData { re_exports: re_exports, source_index: result.source_index, ref: result.ref }
                c.graph.symbols.get(import_ref).namespace_alias = &js_ast::NamespaceAlias { namespace_ref: result.namespace_ref, alias: result.alias }
            }
            MATCH_IMPORT_CYCLE => {
                let named_import = repr.ast.named_imports[import_ref]
                c.log.add_error(file.line_column_tracker(), js_lexer::range_of_identifier(file.input_file.source, named_import.alias_loc), fmt::sprintf("Detected cycle while resolving import %q", named_import.alias))
            }
            MATCH_IMPORT_PROBABLY_TYPE_SCRIPT_TYPE => {
                repr.meta.is_probably_type_script_type[import_ref] = true
            }
            MATCH_IMPORT_AMBIGUOUS => {
                let named_import_1 = repr.ast.named_imports[import_ref]
                let r = js_lexer::range_of_identifier(file.input_file.source, named_import_1.alias_loc)
                let mutable notes: [logger::MsgData] = nil
                if (result.name_loc.start != 0) and (result.other_name_loc.start != 0) {
                    let a = c.graph.files[result.source_index]
                    let b = c.graph.files[result.other_source_index]
                    let ra = js_lexer::range_of_identifier(a.input_file.source, result.name_loc)
                    let rb = js_lexer::range_of_identifier(b.input_file.source, result.other_name_loc)
                    notes = ([logger::MsgData]) { a.line_column_tracker().msg_data(ra, "One matching export is here:"), b.line_column_tracker().msg_data(rb, "Another matching export is here:") }
                }
                let mutable symbol = c.graph.symbols.get(import_ref)
                if symbol.import_item_status == js_ast::IMPORT_ITEM_GENERATED {
                    symbol.import_item_status = js_ast::IMPORT_ITEM_MISSING
                    let msg = fmt::sprintf("Import %q will always be undefined because there are multiple matching exports", named_import_1.alias)
                    c.log.add_id_with_notes(logger::MSG_ID_BUNDLER_IMPORT_IS_UNDEFINED, logger::WARNING, file.line_column_tracker(), r, msg, notes)
                } else {
                    let msg_1 = fmt::sprintf("Ambiguous import %q has multiple matching exports", named_import_1.alias)
                    c.log.add_error_with_notes(file.line_column_tracker(), r, msg_1, notes)
                }
            }
        }
    }
}

type MatchImportKind = uint8

// The import is either external or undefined
const MATCH_IMPORT_IGNORE: MatchImportKind = 0
// "sourceIndex" and "ref" are in use
const MATCH_IMPORT_NORMAL: MatchImportKind = 1
// "namespaceRef" and "alias" are in use
const MATCH_IMPORT_NAMESPACE: MatchImportKind = 2
// Both "matchImportNormal" and "matchImportNamespace"
const MATCH_IMPORT_NORMAL_AND_NAMESPACE: MatchImportKind = 3
// The import could not be evaluated due to a cycle
const MATCH_IMPORT_CYCLE: MatchImportKind = 4
// The import is missing but came from a TypeScript file
const MATCH_IMPORT_PROBABLY_TYPE_SCRIPT_TYPE: MatchImportKind = 5
// The import resolved to multiple symbols via "export * from"
const MATCH_IMPORT_AMBIGUOUS: MatchImportKind = 6

struct MatchImportResult {
    alias: string,
    kind: MatchImportKind,
    namespace_ref: js_ast::Ref,
    source_index: uint32,
    name_loc: logger::Loc,
    other_source_index: uint32,
    other_name_loc: logger::Loc,
    ref: js_ast::Ref,
}

function (mutable c: &LinkerContext).match_import_with_export(mutable tracker: ImportTracker, re_exports_in: [js_ast::Dependency]) -> (MatchImportResult, [js_ast::Dependency]) {
    let mutable result: MatchImportResult = MatchImportResult {}
    _ = result
    let mutable re_exports: [js_ast::Dependency] = nil
    _ = re_exports
    let mutable ambiguous_results: [MatchImportResult] = nil
    re_exports = re_exports_in
    label 'loop_:
    loop {
        for previous_tracker in c.cycle_detector {
            if tracker == previous_tracker {
                result = MatchImportResult { kind: MATCH_IMPORT_CYCLE }
                break 'loop_
            }
        }
        c.cycle_detector = c.cycle_detector.appending(tracker)
        let (next_tracker, status, potentially_ambiguous_export_star_refs) = c.advance_import_tracker(tracker)
        when status is {
            IMPORT_COMMON_JS | IMPORT_COMMON_JS_WITHOUT_EXPORTS | IMPORT_EXTERNAL | IMPORT_DISABLED => {
                if (status == IMPORT_EXTERNAL) and c.options.output_format.keep_esm_import_export_syntax() {
                    break
                }
                let tracker_file = &c.graph.files[tracker.source_index]
                let named_import = assert_as<&graph::JSRepr>(tracker_file.input_file.repr).ast.named_imports[tracker.import_ref]
                if named_import.namespace_ref != js_ast::invalid_ref {
                    if result.kind == MATCH_IMPORT_NORMAL {
                        result.kind = MATCH_IMPORT_NORMAL_AND_NAMESPACE
                        result.namespace_ref = named_import.namespace_ref
                        result.alias = named_import.alias
                    } else {
                        result = MatchImportResult { kind: MATCH_IMPORT_NAMESPACE, namespace_ref: named_import.namespace_ref, alias: named_import.alias }
                    }
                }
                if status == IMPORT_COMMON_JS_WITHOUT_EXPORTS {
                    let mutable symbol = c.graph.symbols.get(tracker.import_ref)
                    symbol.import_item_status = js_ast::IMPORT_ITEM_MISSING
                    c.log.add_id(logger::MSG_ID_BUNDLER_IMPORT_IS_UNDEFINED, logger::WARNING, tracker_file.line_column_tracker(), js_lexer::range_of_identifier(tracker_file.input_file.source, named_import.alias_loc), fmt::sprintf("Import %q will always be undefined because the file %q has no exports", named_import.alias, c.graph.files[next_tracker.source_index].input_file.source.pretty_path))
                }
            }
            IMPORT_DYNAMIC_FALLBACK => {
                let tracker_file_1 = &c.graph.files[tracker.source_index]
                let named_import_1 = assert_as<&graph::JSRepr>(tracker_file_1.input_file.repr).ast.named_imports[tracker.import_ref]
                if result.kind == MATCH_IMPORT_NORMAL {
                    result.kind = MATCH_IMPORT_NORMAL_AND_NAMESPACE
                    result.namespace_ref = next_tracker.import_ref
                    result.alias = named_import_1.alias
                } else {
                    result = MatchImportResult { kind: MATCH_IMPORT_NAMESPACE, namespace_ref: next_tracker.import_ref, alias: named_import_1.alias }
                }
            }
            IMPORT_NO_MATCH => {
                let mutable symbol_1 = c.graph.symbols.get(tracker.import_ref)
                let tracker_file_2 = &c.graph.files[tracker.source_index]
                let named_import_2 = assert_as<&graph::JSRepr>(tracker_file_2.input_file.repr).ast.named_imports[tracker.import_ref]
                let r = js_lexer::range_of_identifier(tracker_file_2.input_file.source, named_import_2.alias_loc)
                if symbol_1.import_item_status == js_ast::IMPORT_ITEM_GENERATED {
                    symbol_1.import_item_status = js_ast::IMPORT_ITEM_MISSING
                    c.log.add_id(logger::MSG_ID_BUNDLER_IMPORT_IS_UNDEFINED, logger::DEBUG, tracker_file_2.line_column_tracker(), r, fmt::sprintf("Import %q will always be undefined because there is no matching export in %q", named_import_2.alias, c.graph.files[next_tracker.source_index].input_file.source.pretty_path))
                } else {
                    c.log.add_error(tracker_file_2.line_column_tracker(), r, fmt::sprintf("No matching export in %q for import %q", c.graph.files[next_tracker.source_index].input_file.source.pretty_path, named_import_2.alias))
                }
            }
            IMPORT_PROBABLY_TYPE_SCRIPT_TYPE => {
                result = MatchImportResult { kind: MATCH_IMPORT_PROBABLY_TYPE_SCRIPT_TYPE }
            }
            IMPORT_FOUND => {
                for ambiguous_tracker in potentially_ambiguous_export_star_refs {
                    {
                        let (_, ok) = assert_as<&graph::JSRepr>(c.graph.files[ambiguous_tracker.source_index].input_file.repr).ast.named_imports[ambiguous_tracker.ref]
                        if ok {
                            let old_cycle_detector = c.cycle_detector
                            let (ambiguous_result, new_re_export_files) = c.match_import_with_export(ImportTracker { source_index: ambiguous_tracker.source_index, import_ref: ambiguous_tracker.ref }, re_exports)
                            c.cycle_detector = old_cycle_detector
                            ambiguous_results = ambiguous_results.appending(ambiguous_result)
                            re_exports = new_re_export_files
                        } else {
                            ambiguous_results = ambiguous_results.appending(MatchImportResult { kind: MATCH_IMPORT_NORMAL, source_index: ambiguous_tracker.source_index, ref: ambiguous_tracker.ref, name_loc: ambiguous_tracker.name_loc })
                        }
                    }
                }
                result = MatchImportResult { kind: MATCH_IMPORT_NORMAL, source_index: next_tracker.source_index, ref: next_tracker.import_ref, name_loc: next_tracker.name_loc }
                for resolved_part_index in assert_as<&graph::JSRepr>(c.graph.files[tracker.source_index].input_file.repr).top_level_symbol_to_parts(tracker.import_ref) {
                    re_exports = re_exports.appending(js_ast::Dependency { source_index: tracker.source_index, part_index: resolved_part_index })
                }
                {
                    let (_, ok_1) = assert_as<&graph::JSRepr>(c.graph.files[next_tracker.source_index].input_file.repr).ast.named_imports[next_tracker.import_ref]
                    if ok_1 {
                        tracker = next_tracker
                        continue
                    }
                }
            }
            _ => {
                panic("Internal error")
            }
        }
        break
    }
    for ambiguous_result_1 in ambiguous_results {
        if ambiguous_result_1 != result {
            if (result.kind == MATCH_IMPORT_NORMAL) and (ambiguous_result_1.kind == MATCH_IMPORT_NORMAL) and (result.name_loc.start != 0) and (ambiguous_result_1.name_loc.start != 0) {
                return (MatchImportResult { kind: MATCH_IMPORT_AMBIGUOUS, source_index: result.source_index, name_loc: result.name_loc, other_source_index: ambiguous_result_1.source_index, other_name_loc: ambiguous_result_1.name_loc }, nil)
            }
            return (MatchImportResult { kind: MATCH_IMPORT_AMBIGUOUS }, nil)
        }
    }
    return (result, re_exports)
}

function (c: &LinkerContext).recursively_wrap_dependencies(source_index: uint32) {
    let mutable repr = assert_as<&graph::JSRepr>(c.graph.files[source_index].input_file.repr)
    if repr.meta.did_wrap_dependencies {
        return
    }
    repr.meta.did_wrap_dependencies = true
    if source_index == runtime::SOURCE_INDEX {
        return
    }
    if repr.meta.wrap == graph::WRAP_NONE {
        if repr.ast.exports_kind == js_ast::EXPORTS_COMMON_JS {
            repr.meta.wrap = graph::WRAP_CJS
        } else {
            repr.meta.wrap = graph::WRAP_ESM
        }
    }
    for record in repr.ast.import_records {
        if record.source_index.is_valid() {
            c.recursively_wrap_dependencies(record.source_index.get_index())
        }
    }
}

function (c: &LinkerContext).has_dynamic_exports_due_to_export_star(source_index: uint32, mutable visited: {uint32: boolean}) -> boolean {
    let mutable repr = assert_as<&graph::JSRepr>(c.graph.files[source_index].input_file.repr)
    if (repr.ast.exports_kind == js_ast::EXPORTS_COMMON_JS) or (repr.ast.exports_kind == js_ast::EXPORTS_ESM_WITH_DYNAMIC_FALLBACK) {
        return true
    }
    if visited[source_index] {
        return false
    }
    visited[source_index] = true
    for import_record_index in repr.ast.export_star_import_records {
        let record = &repr.ast.import_records[import_record_index]
        if (not record.source_index.is_valid() and (not c.graph.files[source_index].is_entry_point() or not c.options.output_format.keep_esm_import_export_syntax())) or (record.source_index.is_valid() and (record.source_index.get_index() != source_index) and c.has_dynamic_exports_due_to_export_star(record.source_index.get_index(), visited)) {
            repr.ast.exports_kind = js_ast::EXPORTS_ESM_WITH_DYNAMIC_FALLBACK
            return true
        }
    }
    return false
}

function (c: &LinkerContext).add_exports_for_export_star(mutable resolved_exports: {string: graph::ExportData}, source_index: uint32, mutable source_index_stack: [uint32]) {
    for prev_source_index in source_index_stack {
        if prev_source_index == source_index {
            return
        }
    }
    source_index_stack = source_index_stack.appending(source_index)
    let mutable repr = assert_as<&graph::JSRepr>(c.graph.files[source_index].input_file.repr)
    for import_record_index in repr.ast.export_star_import_records {
        let record = &repr.ast.import_records[import_record_index]
        if not record.source_index.is_valid() {
            continue
        }
        let other_source_index = record.source_index.get_index()
        let other_repr = assert_as<&graph::JSRepr>(c.graph.files[other_source_index].input_file.repr)
        if other_repr.ast.exports_kind == js_ast::EXPORTS_COMMON_JS {
            continue
        }
        label 'next_export:
        for (alias_, name) in other_repr.ast.named_exports {
            if alias_ == "default" {
                continue
            }
            for prev_source_index_1 in source_index_stack {
                let prev_repr = assert_as<&graph::JSRepr>(c.graph.files[prev_source_index_1].input_file.repr)
                {
                    let (_, ok) = prev_repr.ast.named_exports[alias_]
                    if ok {
                        continue 'next_export
                    }
                }
            }
            {
                let (mutable existing, ok_1) = resolved_exports[alias_]
                if not ok_1 {
                    resolved_exports[alias_] = graph::ExportData { ref: name.ref, source_index: other_source_index, name_loc: name.alias_loc }
                    repr.meta.imports_to_bind[name.ref] = graph::ImportData { ref: name.ref, source_index: other_source_index }
                } else if existing.source_index != other_source_index {
                    existing.potentially_ambiguous_export_star_refs = existing.potentially_ambiguous_export_star_refs.appending(graph::ImportData { source_index: other_source_index, ref: name.ref, name_loc: name.alias_loc })
                    resolved_exports[alias_] = existing
                }
            }
        }
        c.add_exports_for_export_star(resolved_exports, other_source_index, source_index_stack)
    }
}

struct ImportTracker {
    source_index: uint32,
    name_loc: logger::Loc,
    import_ref: js_ast::Ref,
}

type ImportStatus = uint8

// The imported file has no matching export
const IMPORT_NO_MATCH: ImportStatus = 0
// The imported file has a matching export
const IMPORT_FOUND: ImportStatus = 1
// The imported file is CommonJS and has unknown exports
const IMPORT_COMMON_JS: ImportStatus = 2
// The import is missing but there is a dynamic fallback object
const IMPORT_DYNAMIC_FALLBACK: ImportStatus = 3
// The import was treated as a CommonJS import but the file is known to have no exports
const IMPORT_COMMON_JS_WITHOUT_EXPORTS: ImportStatus = 4
// The imported file was disabled by mapping it to false in the "browser"
// field of package.json
const IMPORT_DISABLED: ImportStatus = 5
// The imported file is external and has unknown exports
const IMPORT_EXTERNAL: ImportStatus = 6
// This is a missing re-export in a TypeScript file, so it's probably a type
const IMPORT_PROBABLY_TYPE_SCRIPT_TYPE: ImportStatus = 7

function (c: &LinkerContext).advance_import_tracker(tracker: ImportTracker) -> (ImportTracker, ImportStatus, [graph::ImportData]) {
    let file = &c.graph.files[tracker.source_index]
    let repr = assert_as<&graph::JSRepr>(file.input_file.repr)
    let named_import = repr.ast.named_imports[tracker.import_ref]
    let record = &repr.ast.import_records[named_import.import_record_index]
    if not record.source_index.is_valid() {
        return (ImportTracker {}, IMPORT_EXTERNAL, nil)
    }
    let other_source_index = record.source_index.get_index()
    let other_repr = assert_as<&graph::JSRepr>(c.graph.files[other_source_index].input_file.repr)
    if not named_import.alias_is_star and not other_repr.ast.has_lazy_export and (other_repr.ast.export_keyword.len == 0) and (named_import.alias != "default") and not other_repr.ast.uses_exports_ref and not other_repr.ast.uses_module_ref {
        return (ImportTracker { source_index: other_source_index, import_ref: js_ast::invalid_ref }, IMPORT_COMMON_JS_WITHOUT_EXPORTS, nil)
    }
    if other_repr.ast.exports_kind == js_ast::EXPORTS_COMMON_JS {
        return (ImportTracker { source_index: other_source_index, import_ref: js_ast::invalid_ref }, IMPORT_COMMON_JS, nil)
    }
    {
        let matching_export = other_repr.meta.resolved_export_star
        if named_import.alias_is_star and (matching_export != nil) {
            return (ImportTracker { source_index: matching_export.source_index, import_ref: matching_export.ref, name_loc: matching_export.name_loc }, IMPORT_FOUND, matching_export.potentially_ambiguous_export_star_refs)
        }
    }
    {
        let (matching_export_1, ok) = other_repr.meta.resolved_exports[named_import.alias]
        if ok {
            return (ImportTracker { source_index: matching_export_1.source_index, import_ref: matching_export_1.ref, name_loc: matching_export_1.name_loc }, IMPORT_FOUND, matching_export_1.potentially_ambiguous_export_star_refs)
        }
    }
    if other_repr.ast.exports_kind == js_ast::EXPORTS_ESM_WITH_DYNAMIC_FALLBACK {
        return (ImportTracker { source_index: other_source_index, import_ref: other_repr.ast.exports_ref }, IMPORT_DYNAMIC_FALLBACK, nil)
    }
    if file.input_file.loader.is_type_script() and named_import.is_exported {
        return (ImportTracker {}, IMPORT_PROBABLY_TYPE_SCRIPT_TYPE, nil)
    }
    return (ImportTracker { source_index: other_source_index }, IMPORT_NO_MATCH, nil)
}

function (c: &LinkerContext).tree_shaking_and_code_splitting() {
    c.timer.begin("Tree shaking")
    for entry_point in c.graph.entry_points() {
        c.mark_file_live_for_tree_shaking(entry_point.source_index)
    }
    c.timer.end("Tree shaking")
    c.timer.begin("Code splitting")
    for (i, entry_point_1) in c.graph.entry_points() {
        c.mark_file_reachable_for_code_splitting(entry_point_1.source_index, (i as uint), 0)
    }
    c.timer.end("Code splitting")
}

function (c: &LinkerContext).mark_file_reachable_for_code_splitting(source_index: uint32, entry_point_bit: uint, mutable distance_from_entry_point: uint32) {
    let mutable file = &c.graph.files[source_index]
    if not file.is_live {
        return
    }
    let mutable traverse_again = false
    if distance_from_entry_point < file.distance_from_entry_point {
        file.distance_from_entry_point = distance_from_entry_point
        traverse_again = true
    }
    distance_from_entry_point += 1
    if file.entry_bits.has_bit(entry_point_bit) and not traverse_again {
        return
    }
    file.entry_bits.set_bit(entry_point_bit)
    when file.input_file.repr is {
        &graph::JSRepr as repr => {
            if repr.css_source_index.is_valid() {
                c.mark_file_reachable_for_code_splitting(repr.css_source_index.get_index(), entry_point_bit, distance_from_entry_point)
            }
            for record in repr.ast.import_records {
                if record.source_index.is_valid() and not c.is_external_dynamic_import(&record, source_index) {
                    c.mark_file_reachable_for_code_splitting(record.source_index.get_index(), entry_point_bit, distance_from_entry_point)
                }
            }
            for part in repr.ast.parts {
                for dependency in part.dependencies {
                    if dependency.source_index != source_index {
                        c.mark_file_reachable_for_code_splitting(dependency.source_index, entry_point_bit, distance_from_entry_point)
                    }
                }
            }
        }
        &graph::CSSRepr as repr => {
            for record_1 in repr.ast.import_records {
                if record_1.source_index.is_valid() {
                    c.mark_file_reachable_for_code_splitting(record_1.source_index.get_index(), entry_point_bit, distance_from_entry_point)
                }
            }
        }
    }
}

function (c: &LinkerContext).mark_file_live_for_tree_shaking(source_index: uint32) {
    let mutable file = &c.graph.files[source_index]
    if file.is_live {
        return
    }
    file.is_live = true
    when file.input_file.repr is {
        &graph::JSRepr as repr => {
            if repr.css_source_index.is_valid() {
                c.mark_file_live_for_tree_shaking(repr.css_source_index.get_index())
            }
            for (part_index, part) in repr.ast.parts {
                let mutable can_be_removed_if_unused = part.can_be_removed_if_unused
                for import_record_index in part.import_record_indices {
                    let record = &repr.ast.import_records[import_record_index]
                    if record.kind != ast::IMPORT_STMT {
                        continue
                    }
                    if record.source_index.is_valid() {
                        let other_source_index = record.source_index.get_index()
                        {
                            let other_file = &c.graph.files[other_source_index]
                            if (other_file.input_file.side_effects.kind != graph::HAS_SIDE_EFFECTS) and not c.options.ignore_dce_annotations {
                                continue
                            }
                        }
                        c.mark_file_live_for_tree_shaking(other_source_index)
                    } else if record.flags.has(ast::IS_EXTERNAL_WITHOUT_SIDE_EFFECTS) {
                        continue
                    }
                    can_be_removed_if_unused = false
                }
                if not can_be_removed_if_unused or (not part.force_tree_shaking and not c.options.tree_shaking and file.is_entry_point()) {
                    c.mark_part_live_for_tree_shaking(source_index, (part_index as uint32))
                }
            }
        }
        &graph::CSSRepr as repr => {
            for record_1 in repr.ast.import_records {
                if record_1.source_index.is_valid() {
                    c.mark_file_live_for_tree_shaking(record_1.source_index.get_index())
                }
            }
        }
    }
}

function (c: &LinkerContext).is_external_dynamic_import(record: &ast::ImportRecord, source_index: uint32) -> boolean {
    return c.options.code_splitting and (record.kind == ast::IMPORT_DYNAMIC) and c.graph.files[record.source_index.get_index()].is_entry_point() and (record.source_index.get_index() != source_index)
}

function (c: &LinkerContext).mark_part_live_for_tree_shaking(source_index: uint32, part_index: uint32) {
    let file = &c.graph.files[source_index]
    let repr = assert_as<&graph::JSRepr>(file.input_file.repr)
    let mutable part = &repr.ast.parts[part_index]
    if part.is_live {
        return
    }
    part.is_live = true
    c.mark_file_live_for_tree_shaking(source_index)
    for dep in part.dependencies {
        c.mark_part_live_for_tree_shaking(dep.source_index, dep.part_index)
    }
}

// JavaScript modules are traversed in depth-first postorder. This is the
// order that JavaScript modules were evaluated in before the top-level await
// feature was introduced.
//
//	  A
//	 / \
//	B   C
//	 \ /
//	  D
//
// If A imports B and then C, B imports D, and C imports D, then the JavaScript
// traversal order is D B C A.
//
// This function may deviate from ESM import order for dynamic imports (both
// "require()" and "import()"). This is because the import order is impossible
// to determine since the imports happen at run-time instead of compile-time.
// In this case we just pick an arbitrary but consistent order.
function (c: &LinkerContext).find_imported_css_files_in_js_order(entry_point: uint32) -> [uint32] {
    let mutable order: [uint32] = nil
    _ = order
    let mutable visited = ({uint32: boolean})::new()
    let mutable visit: (uint32) -> unit = nil
    visit = function(source_index: uint32) {
        if visited[source_index] {
            return
        }
        visited[source_index] = true
        let file = &c.graph.files[source_index]
        let repr = assert_as<&graph::JSRepr>(file.input_file.repr)
        for part in repr.ast.parts {
            for import_record_index in part.import_record_indices {
                {
                    let record = &repr.ast.import_records[import_record_index]
                    if record.source_index.is_valid() {
                        visit(record.source_index.get_index())
                    }
                }
            }
        }
        if repr.css_source_index.is_valid() {
            order = order.appending(repr.css_source_index.get_index())
        }
    }
    visit(entry_point)
    return order
}

// CSS files are traversed in depth-first reversed reverse preorder. This is
// because unlike JavaScript import statements, CSS "@import" rules are
// evaluated every time instead of just the first time. However, evaluating a
// CSS file multiple times is equivalent to evaluating it once at the last
// location. So we drop all but the last evaluation in the order.
//
//	  A
//	 / \
//	B   C
//	 \ /
//	  D
//
// If A imports B and then C, B imports D, and C imports D, then the CSS
// traversal order is B D C A.
function (c: &LinkerContext).find_imported_files_in_css_order(entry_points: [uint32]) -> ([ExternalImportCSS], [uint32]) {
    let mutable external_order: [ExternalImportCSS] = nil
    _ = external_order
    let mutable internal_order: [uint32] = nil
    _ = internal_order
    struct ExternalImportsCSS {
        conditions: [[css_ast::Token]],
        unconditional: boolean,
    }
    let mutable visited = ({uint32: boolean})::new()
    let mutable externals = ({logger::Path: ExternalImportsCSS})::new()
    let mutable visit: (uint32) -> unit = nil
    visit = function(source_index: uint32) {
        if not visited[source_index] {
            visited[source_index] = true
            let repr = assert_as<&graph::CSSRepr>(c.graph.files[source_index].input_file.repr)
            let top_level_rules = repr.ast.rules
            internal_order = internal_order.appending(source_index)
            {
                let mutable i = top_level_rules.length() - 1
                label 'outer:
                while i >= 0 {
                    {
                        let (at_import, ok) = try_as<&css_ast::RAtImport>(top_level_rules[i].data)
                        if ok {
                            {
                                let record = &repr.ast.import_records[at_import.import_record_index]
                                if record.source_index.is_valid() {
                                    visit(record.source_index.get_index())
                                } else if (record.flags & ast::WAS_LOADED_WITH_EMPTY_LOADER) == 0 {
                                    let mutable external = externals[record.path]
                                    if external.unconditional {
                                        i -= 1
                                        continue
                                    }
                                    if at_import.import_conditions.length() == 0 {
                                        external.unconditional = true
                                    } else {
                                        for tokens in external.conditions {
                                            if css_ast::tokens_equal_ignoring_whitespace(tokens, at_import.import_conditions) {
                                                i -= 1
                                                continue 'outer
                                            }
                                        }
                                        external.conditions = external.conditions.appending(at_import.import_conditions)
                                    }
                                    let (conditions, condition_import_records) = css_ast::clone_tokens_with_import_records(at_import.import_conditions, repr.ast.import_records, nil, nil)
                                    externals[record.path] = external
                                    external_order = external_order.appending(ExternalImportCSS { path: record.path, conditions: conditions, condition_import_records: condition_import_records })
                                }
                            }
                        }
                    }
                    i -= 1
                }
            }
        }
    }
    {
        let mutable i_1 = entry_points.length() - 1
        while i_1 >= 0 {
            visit(entry_points[i_1])
            i_1 -= 1
        }
    }
    {
        let (mutable i_2, mutable j) = (0, internal_order.length() - 1)
        while i_2 < j {
            (internal_order[i_2], internal_order[j]) = (internal_order[j], internal_order[i_2])
            (i_2, j) = (i_2 + 1, j - 1)
        }
    }
    {
        let (mutable i_3, mutable j_1) = (0, external_order.length() - 1)
        while i_3 < j_1 {
            (external_order[i_3], external_order[j_1]) = (external_order[j_1], external_order[i_3])
            (i_3, j_1) = (i_3 + 1, j_1 - 1)
        }
    }
    return (external_order, internal_order)
}

function (mutable c: &LinkerContext).compute_chunks() {
    c.timer.begin("Compute chunks")
    defer c.timer.end("Compute chunks")
    let mutable js_chunks = ({string: ChunkInfo})::new()
    let mutable css_chunks = ({string: ChunkInfo})::new()
    for (i, entry_point) in c.graph.entry_points() {
        let mutable file = &c.graph.files[entry_point.source_index]
        let entry_bits = helpers::new_bit_set((c.graph.entry_points().length() as uint))
        entry_bits.set_bit((i as uint))
        let key = entry_bits.string()
        let mutable chunk = ChunkInfo { entry_bits: entry_bits, is_entry_point: true, source_index: entry_point.source_index, entry_point_bit: (i as uint), files_with_parts_in_chunk: ({uint32: boolean})::new() }
        when file.input_file.repr is {
            &graph::JSRepr => {
                let mutable chunk_repr = &ChunkReprJS {}
                chunk.chunk_repr = chunk_repr
                js_chunks[key] = chunk
                {
                    let css_source_indices = c.find_imported_css_files_in_js_order(entry_point.source_index)
                    if css_source_indices.length() > 0 {
                        let (external_order, internal_order) = c.find_imported_files_in_css_order(css_source_indices)
                        let mutable css_files_with_parts_in_chunk = ({uint32: boolean})::new()
                        for source_index in internal_order {
                            css_files_with_parts_in_chunk[(source_index as uint32)] = true
                        }
                        css_chunks[key] = ChunkInfo { entry_bits: entry_bits, is_entry_point: true, source_index: entry_point.source_index, entry_point_bit: (i as uint), files_with_parts_in_chunk: css_files_with_parts_in_chunk, chunk_repr: &ChunkReprCSS { external_imports_in_order: external_order, files_in_chunk_in_order: internal_order } }
                        chunk_repr.has_css_chunk = true
                    }
                }
            }
            &graph::CSSRepr => {
                let (external_order_1, internal_order_1) = c.find_imported_files_in_css_order(([uint32]) { entry_point.source_index })
                for source_index_1 in internal_order_1 {
                    chunk.files_with_parts_in_chunk[(source_index_1 as uint32)] = true
                }
                chunk.chunk_repr = &ChunkReprCSS { external_imports_in_order: external_order_1, files_in_chunk_in_order: internal_order_1 }
                css_chunks[key] = chunk
            }
        }
    }
    for source_index_2 in c.graph.reachable_files {
        {
            let mutable file_1 = &c.graph.files[source_index_2]
            if file_1.is_live {
                {
                    let (_, ok) = try_as<&graph::JSRepr>(file_1.input_file.repr)
                    if ok {
                        let key_1 = file_1.entry_bits.string()
                        let (mutable chunk_1, ok_1) = js_chunks[key_1]
                        if not ok_1 {
                            chunk_1.entry_bits = file_1.entry_bits
                            chunk_1.files_with_parts_in_chunk = ({uint32: boolean})::new()
                            chunk_1.chunk_repr = &ChunkReprJS {}
                            js_chunks[key_1] = chunk_1
                        }
                        chunk_1.files_with_parts_in_chunk[(source_index_2 as uint32)] = true
                    }
                }
            }
        }
    }
    let mutable sorted_chunks = ([ChunkInfo])::with_capacity(js_chunks.length() + css_chunks.length())
    let mutable sorted_keys = ([string])::with_capacity(js_chunks.length() + css_chunks.length())
    for (key_2, _) in js_chunks {
        sorted_keys = sorted_keys.appending(key_2)
    }
    sort::strings(sorted_keys)
    let mutable js_chunk_indices_for_css = ({string: uint32})::new()
    for key_3 in sorted_keys {
        let mutable chunk_2 = js_chunks[key_3]
        if assert_as<&ChunkReprJS>(chunk_2.chunk_repr).has_css_chunk {
            js_chunk_indices_for_css[key_3] = (sorted_chunks.length() as uint32)
        }
        sorted_chunks = sorted_chunks.appending(chunk_2)
    }
    sorted_keys = sorted_keys[..<0]
    for (key_4, _) in css_chunks {
        sorted_keys = sorted_keys.appending(key_4)
    }
    sort::strings(sorted_keys)
    for key_5 in sorted_keys {
        let mutable chunk_3 = css_chunks[key_5]
        {
            let (js_chunk_index, ok_2) = js_chunk_indices_for_css[key_5]
            if ok_2 {
                assert_as<&ChunkReprJS>(sorted_chunks[js_chunk_index].chunk_repr).css_chunk_index = (sorted_chunks.length() as uint32)
            }
        }
        sorted_chunks = sorted_chunks.appending(chunk_3)
    }
    for (chunk_index, chunk_4) in sorted_chunks {
        if chunk_4.is_entry_point {
            let mutable file_2 = &c.graph.files[chunk_4.source_index]
            {
                let (_, ok_3) = try_as<&ChunkReprCSS>(chunk_4.chunk_repr)
                if ok_3 {
                    {
                        let (_, ok_4) = try_as<&graph::JSRepr>(file_2.input_file.repr)
                        if ok_4 {
                            continue
                        }
                    }
                }
            }
            file_2.entry_point_chunk_index = (chunk_index as uint32)
        }
    }
    for chunk_5 in sorted_chunks {
        {
            let (mutable chunk_repr_1, ok_5) = try_as<&ChunkReprJS>(chunk_5.chunk_repr)
            if ok_5 {
                (chunk_repr_1.files_in_chunk_in_order, chunk_repr_1.parts_in_chunk_in_order) = c.find_imported_parts_in_js_order(&chunk_5)
            }
        }
    }
    for chunk_index_1 in 0..<sorted_chunks.length() {
        let mutable chunk_6 = &sorted_chunks[chunk_index_1]
        chunk_6.unique_key = fmt::sprintf("%sC%08d", c.unique_key_prefix, chunk_index_1)
        let mutable std_ext: string = ""
        when chunk_6.chunk_repr is {
            &ChunkReprJS => {
                std_ext = c.options.output_extension_js
            }
            &ChunkReprCSS => {
                std_ext = c.options.output_extension_css
            }
        }
        let mutable dir: string = ""
        let mutable base: string = ""
        let mutable ext: string = ""
        let mutable template: [config::PathTemplate] = nil
        if chunk_6.is_entry_point {
            let mutable file_3 = &c.graph.files[chunk_6.source_index]
            if file_3.is_user_specified_entry_point() {
                template = c.options.entry_path_template
            } else {
                template = c.options.chunk_path_template
            }
            if c.options.abs_output_file != "" {
                dir = "/"
                base = c.fs.base(c.options.abs_output_file)
                let original_ext = c.fs.ext(base)
                base = base[..<base.length() - original_ext.length()]
                {
                    let (_, ok_6) = try_as<&graph::CSSRepr>(file_3.input_file.repr)
                    if ok_6 or (std_ext != c.options.output_extension_css) {
                        ext = original_ext
                    } else {
                        ext = std_ext
                    }
                }
            } else {
                (dir, base) = bundler::path_relative_to_outbase(&c.graph.files[chunk_6.source_index].input_file, c.options, c.fs, not file_3.is_user_specified_entry_point(), c.graph.entry_points()[chunk_6.entry_point_bit].output_path)
                ext = std_ext
            }
        } else {
            dir = "/"
            base = "chunk"
            ext = std_ext
            template = c.options.chunk_path_template
        }
        let template_ext = strings::trim_prefix(ext, ".")
        template = ([config::PathTemplate])::with_capacity(template.length() + 1).extend(template).appending(config::PathTemplate { data: ext })
        chunk_6.final_template = config::substitute_template(template, config::PathPlaceholders { dir: &dir, name: &base, ext: &template_ext })
    }
    c.chunks = sorted_chunks
}

struct ChunkOrder {
    source_index: uint32,
    distance: uint32,
    tie_breaker: uint32,
}

// This type is just so we can use Go's native sort function
type ChunkOrderArray = [ChunkOrder]

export function (a: ChunkOrderArray).len() -> integer {
    return a.length()
}

export function (mutable a: ChunkOrderArray).swap(i: integer, j: integer) {
    (a[i], a[j]) = (a[j], a[i])
}

export function (a: ChunkOrderArray).less(i: integer, j: integer) -> boolean {
    let ai = a[i]
    let aj = a[j]
    return (ai.distance < aj.distance) or ((ai.distance == aj.distance) and (ai.tie_breaker < aj.tie_breaker))
}

function append_or_extend_part_range(ranges: [PartRange], source_index: uint32, part_index: uint32) -> [PartRange] {
    {
        let i = ranges.length() - 1
        if i >= 0 {
            {
                let mutable r = &ranges[i]
                if (r.source_index == source_index) and (r.part_index_end == part_index) {
                    r.part_index_end = part_index + 1
                    return ranges
                }
            }
        }
    }
    return ranges.appending(PartRange { source_index: source_index, part_index_begin: part_index, part_index_end: part_index + 1 })
}

function (c: &LinkerContext).should_include_part(repr: &graph::JSRepr, part: js_ast::Part) -> boolean {
    if part.stmts.length() == 1 {
        {
            let (s, ok) = try_as<&js_ast::SImport>(part.stmts[0].data)
            if ok {
                let record = &repr.ast.import_records[s.import_record_index]
                if record.source_index.is_valid() and (assert_as<&graph::JSRepr>(c.graph.files[record.source_index.get_index()].input_file.repr).meta.wrap == graph::WRAP_NONE) {
                    return false
                }
            }
        }
    }
    return true
}

function (c: &LinkerContext).find_imported_parts_in_js_order(chunk: &ChunkInfo) -> ([uint32], [PartRange]) {
    let mutable js: [uint32] = nil
    _ = js
    let mutable js_parts: [PartRange] = nil
    _ = js_parts
    let mutable sorted = make(ChunkOrderArray, 0, chunk.files_with_parts_in_chunk.length())
    for (source_index, _) in chunk.files_with_parts_in_chunk {
        let file = &c.graph.files[source_index]
        sorted = sorted.appending(ChunkOrder { source_index: source_index, distance: file.distance_from_entry_point, tie_breaker: c.graph.stable_source_indices[source_index] })
    }
    sort::sort(sorted)
    let mutable visited = ({uint32: boolean})::new()
    let mutable js_parts_prefix = ([PartRange])::with_length(0)
    let mutable visit: (uint32) -> unit = nil
    visit = function(source_index_1: uint32) {
        if visited[source_index_1] {
            return
        }
        visited[source_index_1] = true
        let file_1 = &c.graph.files[source_index_1]
        {
            let (repr, ok) = try_as<&graph::JSRepr>(file_1.input_file.repr)
            if ok {
                let mutable is_file_in_this_chunk = chunk.entry_bits.equals(file_1.entry_bits)
                let can_file_be_split = repr.meta.wrap == graph::WRAP_NONE
                if can_file_be_split and is_file_in_this_chunk and repr.ast.parts[js_ast::NS_EXPORT_PART_INDEX].is_live {
                    js_parts = append_or_extend_part_range(js_parts, source_index_1, js_ast::NS_EXPORT_PART_INDEX)
                }
                for (part_index, part) in repr.ast.parts {
                    let is_part_in_this_chunk = is_file_in_this_chunk and repr.ast.parts[part_index].is_live
                    for import_record_index in part.import_record_indices {
                        let record = &repr.ast.import_records[import_record_index]
                        if record.source_index.is_valid() and ((record.kind == ast::IMPORT_STMT) or is_part_in_this_chunk) {
                            if c.is_external_dynamic_import(record, source_index_1) {
                                continue
                            }
                            visit(record.source_index.get_index())
                        }
                    }
                    if is_part_in_this_chunk {
                        is_file_in_this_chunk = true
                        if can_file_be_split and ((part_index as uint32) != js_ast::NS_EXPORT_PART_INDEX) and c.should_include_part(repr, part) {
                            if source_index_1 == runtime::SOURCE_INDEX {
                                js_parts_prefix = append_or_extend_part_range(js_parts_prefix, source_index_1, (part_index as uint32))
                            } else {
                                js_parts = append_or_extend_part_range(js_parts, source_index_1, (part_index as uint32))
                            }
                        }
                    }
                }
                if is_file_in_this_chunk {
                    js = js.appending(source_index_1)
                    if not can_file_be_split {
                        js_parts_prefix = js_parts_prefix.appending(PartRange { source_index: source_index_1, part_index_begin: 0, part_index_end: (repr.ast.parts.length() as uint32) })
                    }
                }
            }
        }
    }
    visit(runtime::SOURCE_INDEX)
    for data in sorted {
        visit(data.source_index)
    }
    js_parts = js_parts_prefix.extend(js_parts)
    return (js, js_parts)
}

function (c: &LinkerContext).should_remove_import_export_stmt(source_index: uint32, mutable stmt_list: &StmtList, loc: logger::Loc, namespace_ref: js_ast::Ref, import_record_index: uint32) -> boolean {
    let repr = assert_as<&graph::JSRepr>(c.graph.files[source_index].input_file.repr)
    let record = &repr.ast.import_records[import_record_index]
    if not record.source_index.is_valid() {
        if c.options.output_format.keep_esm_import_export_syntax() {
            return false
        }
        stmt_list.inside_wrapper_prefix = stmt_list.inside_wrapper_prefix.appending(js_ast::Stmt { loc: loc, data: &js_ast::SLocal { decls: ([js_ast::Decl]) { js_ast::Decl { binding: js_ast::Binding { loc: loc, data: &js_ast::BIdentifier { ref: namespace_ref } }, value_or_nil: js_ast::Expr { loc: record.range.loc, data: &js_ast::ERequireString { import_record_index: import_record_index } } } } } })
        return true
    }
    if (repr.ast.exports_kind == js_ast::EXPORTS_COMMON_JS) and (js_ast::follow_symbols(c.graph.symbols, namespace_ref) == repr.ast.exports_ref) {
        return true
    }
    let other_file = &c.graph.files[record.source_index.get_index()]
    let other_repr = assert_as<&graph::JSRepr>(other_file.input_file.repr)
    when other_repr.meta.wrap is {
        graph::WRAP_NONE => {
        }
        graph::WRAP_CJS => {
            stmt_list.inside_wrapper_prefix = stmt_list.inside_wrapper_prefix.appending(js_ast::Stmt { loc: loc, data: &js_ast::SLocal { decls: ([js_ast::Decl]) { js_ast::Decl { binding: js_ast::Binding { loc: loc, data: &js_ast::BIdentifier { ref: namespace_ref } }, value_or_nil: js_ast::Expr { loc: record.range.loc, data: &js_ast::ERequireString { import_record_index: import_record_index } } } } } })
        }
        graph::WRAP_ESM => {
            if not other_file.is_live {
                break
            }
            let mutable value = js_ast::Expr { loc: loc, data: &js_ast::ECall { target: js_ast::Expr { loc: loc, data: &js_ast::EIdentifier { ref: other_repr.ast.wrapper_ref } } } }
            if other_repr.meta.is_async_or_has_async_dependency {
                value.data = &js_ast::EAwait { value: value }
            }
            stmt_list.inside_wrapper_prefix = stmt_list.inside_wrapper_prefix.appending(js_ast::Stmt { loc: loc, data: &js_ast::SExpr { value: value } })
        }
    }
    return true
}

function (c: &LinkerContext).convert_stmts_for_chunk(source_index: uint32, mutable stmt_list: &StmtList, part_stmts: [js_ast::Stmt]) {
    let file = &c.graph.files[source_index]
    let should_strip_exports = (c.options.mode != config::MODE_PASS_THROUGH) or not file.is_entry_point()
    let repr = assert_as<&graph::JSRepr>(file.input_file.repr)
    let should_extract_esm_stmts_for_wrap = repr.meta.wrap != graph::WRAP_NONE
    let mutable module_exports_for_re_export_or_nil: js_ast::Expr = js_ast::Expr {}
    if (c.options.output_format == config::FORMAT_COMMON_JS) and file.is_entry_point() {
        module_exports_for_re_export_or_nil = js_ast::Expr { data: &js_ast::EDot { target: js_ast::Expr { data: &js_ast::EIdentifier { ref: c.unbound_module_ref } }, name: "exports" } }
    }
    for stmt in part_stmts {
        when stmt.data is {
            &js_ast::SImport as s => {
                if c.should_remove_import_export_stmt(source_index, stmt_list, stmt.loc, s.namespace_ref, s.import_record_index) {
                    continue
                }
                if should_extract_esm_stmts_for_wrap {
                    stmt_list.outside_wrapper_prefix = stmt_list.outside_wrapper_prefix.appending(stmt)
                    continue
                }
            }
            &js_ast::SExportStar as s => {
                if s.alias != nil {
                    if c.should_remove_import_export_stmt(source_index, stmt_list, stmt.loc, s.namespace_ref, s.import_record_index) {
                        continue
                    }
                    if should_strip_exports {
                        stmt.data = &js_ast::SImport { namespace_ref: s.namespace_ref, star_name_loc: &s.alias.loc, import_record_index: s.import_record_index }
                    }
                    if should_extract_esm_stmts_for_wrap {
                        stmt_list.outside_wrapper_prefix = stmt_list.outside_wrapper_prefix.appending(stmt)
                        continue
                    }
                    break
                }
                if not should_strip_exports {
                    break
                }
                let record = &repr.ast.import_records[s.import_record_index]
                if not record.source_index.is_valid() and c.options.output_format.keep_esm_import_export_syntax() {
                    if record.flags.has(ast::CALLS_RUN_TIME_RE_EXPORT_FN) {
                        stmt.data = &js_ast::SImport { namespace_ref: s.namespace_ref, star_name_loc: &logger::Loc { start: stmt.loc.start }, import_record_index: s.import_record_index }
                        let export_star_ref = assert_as<&graph::JSRepr>(c.graph.files[runtime::SOURCE_INDEX].input_file.repr).ast.module_scope.members["__reExport"].ref
                        let mutable args = ([js_ast::Expr]) { js_ast::Expr { loc: stmt.loc, data: &js_ast::EIdentifier { ref: repr.ast.exports_ref } }, js_ast::Expr { loc: stmt.loc, data: &js_ast::EIdentifier { ref: s.namespace_ref } } }
                        if module_exports_for_re_export_or_nil.data != nil {
                            args = args.appending(module_exports_for_re_export_or_nil)
                        }
                        stmt_list.inside_wrapper_prefix = stmt_list.inside_wrapper_prefix.appending(js_ast::Stmt { loc: stmt.loc, data: &js_ast::SExpr { value: js_ast::Expr { loc: stmt.loc, data: &js_ast::ECall { target: js_ast::Expr { loc: stmt.loc, data: &js_ast::EIdentifier { ref: export_star_ref } }, args: args } } } })
                        if should_extract_esm_stmts_for_wrap {
                            stmt_list.outside_wrapper_prefix = stmt_list.outside_wrapper_prefix.appending(stmt)
                            continue
                        }
                    }
                } else {
                    if record.source_index.is_valid() {
                        {
                            let other_repr = assert_as<&graph::JSRepr>(c.graph.files[record.source_index.get_index()].input_file.repr)
                            if other_repr.meta.wrap == graph::WRAP_ESM {
                                stmt_list.inside_wrapper_prefix = stmt_list.inside_wrapper_prefix.appending(js_ast::Stmt { loc: stmt.loc, data: &js_ast::SExpr { value: js_ast::Expr { loc: stmt.loc, data: &js_ast::ECall { target: js_ast::Expr { loc: stmt.loc, data: &js_ast::EIdentifier { ref: other_repr.ast.wrapper_ref } } } } } })
                            }
                        }
                    }
                    if record.flags.has(ast::CALLS_RUN_TIME_RE_EXPORT_FN) {
                        let mutable target: js_ast::E = nil
                        if record.source_index.is_valid() {
                            {
                                let other_repr_1 = assert_as<&graph::JSRepr>(c.graph.files[record.source_index.get_index()].input_file.repr)
                                if other_repr_1.ast.exports_kind == js_ast::EXPORTS_ESM_WITH_DYNAMIC_FALLBACK {
                                    target = &js_ast::EIdentifier { ref: other_repr_1.ast.exports_ref }
                                }
                            }
                        }
                        if target == nil {
                            target = &js_ast::ERequireString { import_record_index: s.import_record_index }
                        }
                        let export_star_ref_1 = assert_as<&graph::JSRepr>(c.graph.files[runtime::SOURCE_INDEX].input_file.repr).ast.module_scope.members["__reExport"].ref
                        let mutable args_1 = ([js_ast::Expr]) { js_ast::Expr { loc: stmt.loc, data: &js_ast::EIdentifier { ref: repr.ast.exports_ref } }, js_ast::Expr { loc: record.range.loc, data: target } }
                        if module_exports_for_re_export_or_nil.data != nil {
                            args_1 = args_1.appending(module_exports_for_re_export_or_nil)
                        }
                        stmt_list.inside_wrapper_prefix = stmt_list.inside_wrapper_prefix.appending(js_ast::Stmt { loc: stmt.loc, data: &js_ast::SExpr { value: js_ast::Expr { loc: stmt.loc, data: &js_ast::ECall { target: js_ast::Expr { loc: stmt.loc, data: &js_ast::EIdentifier { ref: export_star_ref_1 } }, args: args_1 } } } })
                    }
                    continue
                }
            }
            &js_ast::SExportFrom as s => {
                if c.should_remove_import_export_stmt(source_index, stmt_list, stmt.loc, s.namespace_ref, s.import_record_index) {
                    continue
                }
                if should_strip_exports {
                    for (i, item) in s.items {
                        s.items[i].alias = item.original_name
                    }
                    stmt.data = &js_ast::SImport { namespace_ref: s.namespace_ref, items: &s.items, import_record_index: s.import_record_index, is_single_line: s.is_single_line }
                }
                if should_extract_esm_stmts_for_wrap {
                    stmt_list.outside_wrapper_prefix = stmt_list.outside_wrapper_prefix.appending(stmt)
                    continue
                }
            }
            &js_ast::SExportClause => {
                if should_strip_exports {
                    continue
                }
                if should_extract_esm_stmts_for_wrap {
                    stmt_list.outside_wrapper_prefix = stmt_list.outside_wrapper_prefix.appending(stmt)
                    continue
                }
            }
            &js_ast::SFunction as s => {
                if should_strip_exports and s.is_export {
                    let mutable clone = *s
                    clone.is_export = false
                    stmt.data = &clone
                }
            }
            &js_ast::SClass as s => {
                if should_strip_exports and s.is_export {
                    let mutable clone_1 = *s
                    clone_1.is_export = false
                    stmt.data = &clone_1
                }
            }
            &js_ast::SLocal as s => {
                if should_strip_exports and s.is_export {
                    let mutable clone_2 = *s
                    clone_2.is_export = false
                    stmt.data = &clone_2
                }
            }
            &js_ast::SExportDefault as s => {
                if should_strip_exports {
                    when s.value.data is {
                        &js_ast::SExpr as s2 => {
                            stmt = js_ast::Stmt { loc: stmt.loc, data: &js_ast::SLocal { decls: ([js_ast::Decl]) { js_ast::Decl { binding: js_ast::Binding { loc: s.default_name.loc, data: &js_ast::BIdentifier { ref: s.default_name.ref } }, value_or_nil: s2.value } } } }
                        }
                        &js_ast::SFunction as s2 => {
                            s2 = &js_ast::SFunction { fn: s2.fn }
                            s2.fn.name = &s.default_name
                            stmt = js_ast::Stmt { loc: s.value.loc, data: s2 }
                        }
                        &js_ast::SClass as s2 => {
                            s2 = &js_ast::SClass { class: s2.class }
                            s2.class.name = &s.default_name
                            stmt = js_ast::Stmt { loc: s.value.loc, data: s2 }
                        }
                        _ => {
                            panic("Internal error")
                        }
                    }
                }
            }
        }
        stmt_list.inside_wrapper_suffix = stmt_list.inside_wrapper_suffix.appending(stmt)
    }
}

// "var a = 1; var b = 2;" => "var a = 1, b = 2;"
function merge_adjacent_local_stmts(mutable stmts: [js_ast::Stmt]) -> [js_ast::Stmt] {
    if stmts.length() == 0 {
        return stmts
    }
    let mutable did_merge_with_previous_local = false
    let mutable end = 1
    for stmt in stmts[1..] {
        {
            let (after, ok) = try_as<&js_ast::SLocal>(stmt.data)
            if ok {
                {
                    let (mutable before, ok_1) = try_as<&js_ast::SLocal>(stmts[end - 1].data)
                    if ok_1 {
                        if (before.kind == after.kind) and (before.is_export == after.is_export) {
                            if did_merge_with_previous_local {
                                before.decls = before.decls.extend(after.decls)
                            } else {
                                did_merge_with_previous_local = true
                                let mutable clone = *before
                                clone.decls = ([js_ast::Decl])::with_capacity(before.decls.length() + after.decls.length())
                                clone.decls = clone.decls.extend(before.decls)
                                clone.decls = clone.decls.extend(after.decls)
                                stmts[end - 1].data = &clone
                            }
                            continue
                        }
                    }
                }
            }
        }
        did_merge_with_previous_local = false
        stmts[end] = stmt
        end += 1
    }
    return stmts[..<end]
}

struct StmtList {
    inside_wrapper_prefix: [js_ast::Stmt],
    inside_wrapper_suffix: [js_ast::Stmt],
    outside_wrapper_prefix: [js_ast::Stmt],
}

struct CompileResultJS {
    export js_printer::PrintResult,
    source_index: uint32,
    generated_offset: sourcemap::LineColumnOffset,
}

function (c: &LinkerContext).require_or_import_meta_for_source(source_index: uint32) -> js_printer::RequireOrImportMeta {
    let mutable meta: js_printer::RequireOrImportMeta = js_printer::RequireOrImportMeta {}
    _ = meta
    let repr = assert_as<&graph::JSRepr>(c.graph.files[source_index].input_file.repr)
    meta.wrapper_ref = repr.ast.wrapper_ref
    meta.is_wrapper_async = repr.meta.is_async_or_has_async_dependency
    if repr.meta.wrap == graph::WRAP_ESM {
        meta.exports_ref = repr.ast.exports_ref
    } else {
        meta.exports_ref = js_ast::invalid_ref
    }
    return meta
}

function (c: &LinkerContext).generate_code_for_file_in_chunk_js(r: renamer::Renamer, wait_group: &sync::WaitGroup, part_range: PartRange, entry_bits: helpers::BitSet, chunk_abs_dir: string, to_common_js_ref: js_ast::Ref, to_esm_ref: js_ast::Ref, runtime_require_ref: js_ast::Ref, mutable result: &CompileResultJS, data_for_source_maps: [bundler::DataForSourceMap]) {
    defer c.recover_internal_error(wait_group, part_range.source_index)
    let file = &c.graph.files[part_range.source_index]
    let repr = assert_as<&graph::JSRepr>(file.input_file.repr)
    let ns_export_part_index = js_ast::NS_EXPORT_PART_INDEX
    let mutable needs_wrapper = false
    let mutable stmt_list = StmtList {}
    if (repr.meta.wrap != graph::WRAP_NONE) and not file.is_entry_point() {
        for directive in repr.ast.directives {
            stmt_list.inside_wrapper_prefix = stmt_list.inside_wrapper_prefix.appending(js_ast::Stmt { data: &js_ast::SDirective { value: helpers::string_to_utf16(directive) } })
        }
    }
    if (ns_export_part_index >= part_range.part_index_begin) and (ns_export_part_index < part_range.part_index_end) and repr.ast.parts[ns_export_part_index].is_live {
        c.convert_stmts_for_chunk(part_range.source_index, &stmt_list, repr.ast.parts[ns_export_part_index].stmts)
        if repr.meta.wrap == graph::WRAP_ESM {
            stmt_list.outside_wrapper_prefix = stmt_list.outside_wrapper_prefix.extend(stmt_list.inside_wrapper_suffix)
        } else {
            stmt_list.inside_wrapper_prefix = stmt_list.inside_wrapper_prefix.extend(stmt_list.inside_wrapper_suffix)
        }
        stmt_list.inside_wrapper_suffix = nil
    }
    let mutable part_index_for_lazy_default_export: ast::Index32 = ast::Index32 {}
    if repr.ast.has_lazy_export {
        {
            let (default_export, ok) = repr.meta.resolved_exports["default"]
            if ok {
                part_index_for_lazy_default_export = ast::make_index32(repr.top_level_symbol_to_parts(default_export.ref)[0])
            }
        }
    }
    {
        let mutable part_index = part_range.part_index_begin
        while part_index < part_range.part_index_end {
            let part = repr.ast.parts[part_index]
            if not repr.ast.parts[part_index].is_live {
                part_index += 1
                continue
            }
            if (part_index as uint32) == ns_export_part_index {
                part_index += 1
                continue
            }
            if (part_index as uint32) == repr.meta.wrapper_part_index.get_index() {
                needs_wrapper = true
                part_index += 1
                continue
            }
            let mutable stmts = part.stmts
            if part_index_for_lazy_default_export.is_valid() and (part_index == part_index_for_lazy_default_export.get_index()) {
                let mutable stmt = stmts[0]
                let default_export_1 = assert_as<&js_ast::SExportDefault>(stmt.data)
                let default_expr = assert_as<&js_ast::SExpr>(default_export_1.value.data)
                {
                    let (object, ok_1) = try_as<&js_ast::EObject>(default_expr.value.data)
                    if ok_1 {
                        let mutable object_clone = *object
                        object_clone.properties = ([js_ast::Property])::with_length(0).extend(object_clone.properties)
                        for (i, property) in object.properties {
                            {
                                let (str, ok_2) = try_as<&js_ast::EString>(property.key.data)
                                if ok_2 {
                                    {
                                        let name = helpers::utf16_to_string(str.value)
                                        if name != "default" {
                                            {
                                                let (export_, ok_3) = repr.meta.resolved_exports[name]
                                                if ok_3 {
                                                    {
                                                        let part_1 = repr.ast.parts[repr.top_level_symbol_to_parts(export_.ref)[0]]
                                                        if part_1.is_live {
                                                            let ref = assert_as<&js_ast::BIdentifier>(assert_as<&js_ast::SLocal>(part_1.stmts[0].data).decls[0].binding.data).ref
                                                            object_clone.properties[i].value_or_nil = js_ast::Expr { loc: property.key.loc, data: &js_ast::EIdentifier { ref: ref } }
                                                        }
                                                    }
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }
                        let mutable default_expr_clone = *default_expr
                        default_expr_clone.value.data = &object_clone
                        let mutable default_export_clone = *default_export_1
                        default_export_clone.value.data = &default_expr_clone
                        stmt.data = &default_export_clone
                        stmts = ([js_ast::Stmt]) { stmt }
                    }
                }
            }
            c.convert_stmts_for_chunk(part_range.source_index, &stmt_list, stmts)
            part_index += 1
        }
    }
    let mutable stmts_1 = stmt_list.inside_wrapper_suffix
    if stmt_list.inside_wrapper_prefix.length() > 0 {
        stmts_1 = stmt_list.inside_wrapper_prefix.extend(stmts_1)
    }
    if c.options.minify_syntax {
        stmts_1 = merge_adjacent_local_stmts(stmts_1)
    }
    if needs_wrapper {
        when repr.meta.wrap is {
            graph::WRAP_CJS => {
                let mutable args = ([js_ast::Arg])::with_length(0)
                if repr.ast.uses_exports_ref or repr.ast.uses_module_ref {
                    args = args.appending(js_ast::Arg { binding: js_ast::Binding { data: &js_ast::BIdentifier { ref: repr.ast.exports_ref } } })
                    if repr.ast.uses_module_ref {
                        args = args.appending(js_ast::Arg { binding: js_ast::Binding { data: &js_ast::BIdentifier { ref: repr.ast.module_ref } } })
                    }
                }
                let mutable cjs_args: [js_ast::Expr] = nil
                if c.options.profiler_names {
                    let mutable flags: js_ast::PropertyFlags = 0
                    if not c.options.unsupported_js_features.has(compat::OBJECT_EXTENSIONS) {
                        flags |= js_ast::PROPERTY_IS_METHOD
                    }
                    cjs_args = ([js_ast::Expr]) { js_ast::Expr { data: &js_ast::EObject { properties: ([js_ast::Property]) { js_ast::Property { flags: flags, key: js_ast::Expr { data: &js_ast::EString { value: helpers::string_to_utf16(file.input_file.source.pretty_path) } }, value_or_nil: js_ast::Expr { data: &js_ast::EFunction { fn: js_ast::Fn { args: args, body: js_ast::FnBody { block: js_ast::SBlock { stmts: stmts_1 } } } } } } } } } }
                } else if c.options.unsupported_js_features.has(compat::ARROW) {
                    cjs_args = ([js_ast::Expr]) { js_ast::Expr { data: &js_ast::EFunction { fn: js_ast::Fn { args: args, body: js_ast::FnBody { block: js_ast::SBlock { stmts: stmts_1 } } } } } }
                } else {
                    cjs_args = ([js_ast::Expr]) { js_ast::Expr { data: &js_ast::EArrow { args: args, body: js_ast::FnBody { block: js_ast::SBlock { stmts: stmts_1 } } } } }
                }
                let mutable value = js_ast::Expr { data: &js_ast::ECall { target: js_ast::Expr { data: &js_ast::EIdentifier { ref: c.cjs_runtime_ref } }, args: cjs_args } }
                stmts_1 = stmt_list.outside_wrapper_prefix.appending(js_ast::Stmt { data: &js_ast::SLocal { decls: ([js_ast::Decl]) { js_ast::Decl { binding: js_ast::Binding { data: &js_ast::BIdentifier { ref: repr.ast.wrapper_ref } }, value_or_nil: value } } } })
            }
            graph::WRAP_ESM => {
                let is_async = repr.meta.is_async_or_has_async_dependency
                let mutable decls: [js_ast::Decl] = nil
                let mutable end = 0
                for stmt_1 in stmts_1 {
                    when stmt_1.data is {
                        &js_ast::SLocal as s => {
                            let wrap_identifier = function(loc: logger::Loc, ref_1: js_ast::Ref) -> js_ast::Expr {
                                decls = decls.appending(js_ast::Decl { binding: js_ast::Binding { loc: loc, data: &js_ast::BIdentifier { ref: ref_1 } } })
                                return js_ast::Expr { loc: loc, data: &js_ast::EIdentifier { ref: ref_1 } }
                            }
                            let mutable value_1: js_ast::Expr = js_ast::Expr {}
                            for decl in s.decls {
                                let binding = js_ast::convert_binding_to_expr(decl.binding, wrap_identifier)
                                if decl.value_or_nil.data != nil {
                                    value_1 = js_ast::join_with_comma(value_1, js_ast::assign(binding, decl.value_or_nil))
                                }
                            }
                            if value_1.data == nil {
                                continue
                            }
                            stmt_1 = js_ast::Stmt { loc: stmt_1.loc, data: &js_ast::SExpr { value: value_1 } }
                        }
                        &js_ast::SFunction => {
                            stmt_list.outside_wrapper_prefix = stmt_list.outside_wrapper_prefix.appending(stmt_1)
                            continue
                        }
                    }
                    stmts_1[end] = stmt_1
                    end += 1
                }
                stmts_1 = stmts_1[..<end]
                let mutable esm_args: [js_ast::Expr] = nil
                if c.options.profiler_names {
                    let mutable flags_1: js_ast::PropertyFlags = 0
                    if not c.options.unsupported_js_features.has(compat::OBJECT_EXTENSIONS) {
                        flags_1 |= js_ast::PROPERTY_IS_METHOD
                    }
                    esm_args = ([js_ast::Expr]) { js_ast::Expr { data: &js_ast::EObject { properties: ([js_ast::Property]) { js_ast::Property { flags: flags_1, key: js_ast::Expr { data: &js_ast::EString { value: helpers::string_to_utf16(file.input_file.source.pretty_path) } }, value_or_nil: js_ast::Expr { data: &js_ast::EFunction { fn: js_ast::Fn { body: js_ast::FnBody { block: js_ast::SBlock { stmts: stmts_1 } }, is_async: is_async } } } } } } } }
                } else if c.options.unsupported_js_features.has(compat::ARROW) {
                    esm_args = ([js_ast::Expr]) { js_ast::Expr { data: &js_ast::EFunction { fn: js_ast::Fn { body: js_ast::FnBody { block: js_ast::SBlock { stmts: stmts_1 } }, is_async: is_async } } } }
                } else {
                    esm_args = ([js_ast::Expr]) { js_ast::Expr { data: &js_ast::EArrow { body: js_ast::FnBody { block: js_ast::SBlock { stmts: stmts_1 } }, is_async: is_async } } }
                }
                let mutable value_2 = js_ast::Expr { data: &js_ast::ECall { target: js_ast::Expr { data: &js_ast::EIdentifier { ref: c.esm_runtime_ref } }, args: esm_args } }
                if not c.options.minify_syntax and (decls.length() > 0) {
                    stmt_list.outside_wrapper_prefix = stmt_list.outside_wrapper_prefix.appending(js_ast::Stmt { data: &js_ast::SLocal { decls: decls } })
                    decls = nil
                }
                stmts_1 = stmt_list.outside_wrapper_prefix.appending(js_ast::Stmt { data: &js_ast::SLocal { decls: decls.appending(js_ast::Decl { binding: js_ast::Binding { data: &js_ast::BIdentifier { ref: repr.ast.wrapper_ref } }, value_or_nil: value_2 }) } })
            }
        }
    }
    let mutable add_source_mappings: boolean = false
    let mutable input_source_map: &sourcemap::SourceMap = nil
    let mutable line_offset_tables: [sourcemap::LineOffsetTable] = nil
    if file.input_file.loader.can_have_source_map() and (c.options.source_map != config::SOURCE_MAP_NONE) {
        add_source_mappings = true
        input_source_map = file.input_file.input_source_map
        line_offset_tables = data_for_source_maps[part_range.source_index].line_offset_tables
    }
    let mutable indent = 0
    if c.options.output_format == config::FORMAT_IIFE {
        indent += 1
    }
    let print_options = js_printer::Options { indent: indent, output_format: c.options.output_format, minify_identifiers: c.options.minify_identifiers, minify_whitespace: c.options.minify_whitespace, minify_syntax: c.options.minify_syntax, ascii_only: c.options.ascii_only, to_common_js_ref: to_common_js_ref, to_esm_ref: to_esm_ref, runtime_require_ref: runtime_require_ref, ts_enums: c.graph.ts_enums, const_values: c.graph.const_values, legal_comments: c.options.legal_comments, unsupported_features: c.options.unsupported_js_features, source_map: c.options.source_map, add_source_mappings: add_source_mappings, input_source_map: input_source_map, line_offset_tables: line_offset_tables, require_or_import_meta_for_source: c.require_or_import_meta_for_source, mangled_props: c.mangled_props, needs_metafile: c.options.needs_metafile }
    let mutable tree = repr.ast
    tree.directives = nil
    tree.parts = ([js_ast::Part]) { js_ast::Part { stmts: stmts_1 } }
    *result = CompileResultJS { PrintResult: js_printer::print(tree, c.graph.symbols, r, print_options), source_index: part_range.source_index }
    if file.input_file.loader == config::LOADER_FILE {
        result.json_metadata_imports = result.json_metadata_imports.appending(fmt::sprintf("\n        {\n          \"path\": %s,\n          \"kind\": \"file-loader\"\n        }", helpers::quote_for_json(file.input_file.unique_key_for_additional_file, c.options.ascii_only)))
    }
    wait_group.done()
}

function (c: &LinkerContext).generate_entry_point_tail_js(r: renamer::Renamer, to_common_js_ref: js_ast::Ref, to_esm_ref: js_ast::Ref, source_index: uint32) -> CompileResultJS {
    let mutable result: CompileResultJS = CompileResultJS {}
    _ = result
    let file = &c.graph.files[source_index]
    let repr = assert_as<&graph::JSRepr>(file.input_file.repr)
    let mutable stmts: [js_ast::Stmt] = nil
    when c.options.output_format is {
        config::FORMAT_PRESERVE => {
            if repr.meta.wrap != graph::WRAP_NONE {
                stmts = stmts.appending(js_ast::Stmt { data: &js_ast::SExpr { value: js_ast::Expr { data: &js_ast::ECall { target: js_ast::Expr { data: &js_ast::EIdentifier { ref: repr.ast.wrapper_ref } } } } } })
            }
        }
        config::FORMAT_IIFE => {
            if repr.meta.wrap == graph::WRAP_CJS {
                if c.options.global_name.length() > 0 {
                    stmts = stmts.appending(js_ast::Stmt { data: &js_ast::SReturn { value_or_nil: js_ast::Expr { data: &js_ast::ECall { target: js_ast::Expr { data: &js_ast::EIdentifier { ref: repr.ast.wrapper_ref } } } } } })
                } else {
                    stmts = stmts.appending(js_ast::Stmt { data: &js_ast::SExpr { value: js_ast::Expr { data: &js_ast::ECall { target: js_ast::Expr { data: &js_ast::EIdentifier { ref: repr.ast.wrapper_ref } } } } } })
                }
            } else {
                if repr.meta.wrap == graph::WRAP_ESM {
                    stmts = stmts.appending(js_ast::Stmt { data: &js_ast::SExpr { value: js_ast::Expr { data: &js_ast::ECall { target: js_ast::Expr { data: &js_ast::EIdentifier { ref: repr.ast.wrapper_ref } } } } } })
                }
                if repr.meta.force_include_exports_for_entry_point {
                    stmts = stmts.appending(js_ast::Stmt { data: &js_ast::SReturn { value_or_nil: js_ast::Expr { data: &js_ast::ECall { target: js_ast::Expr { data: &js_ast::EIdentifier { ref: to_common_js_ref } }, args: ([js_ast::Expr]) { js_ast::Expr { data: &js_ast::EIdentifier { ref: repr.ast.exports_ref } } } } } } })
                }
            }
        }
        config::FORMAT_COMMON_JS => {
            if repr.meta.wrap == graph::WRAP_CJS {
                stmts = stmts.appending(js_ast::assign_stmt(js_ast::Expr { data: &js_ast::EDot { target: js_ast::Expr { data: &js_ast::EIdentifier { ref: c.unbound_module_ref } }, name: "exports" } }, js_ast::Expr { data: &js_ast::ECall { target: js_ast::Expr { data: &js_ast::EIdentifier { ref: repr.ast.wrapper_ref } } } }))
            } else {
                if repr.meta.wrap == graph::WRAP_ESM {
                    stmts = stmts.appending(js_ast::Stmt { data: &js_ast::SExpr { value: js_ast::Expr { data: &js_ast::ECall { target: js_ast::Expr { data: &js_ast::EIdentifier { ref: repr.ast.wrapper_ref } } } } } })
                }
            }
            if c.options.platform == config::PLATFORM_NODE {
                let mutable module_exports: [js_ast::Property] = nil
                for export_ in repr.meta.sorted_and_filtered_export_aliases {
                    if export_ == "default" {
                        continue
                    }
                    let mutable value_or_nil: js_ast::Expr = js_ast::Expr {}
                    {
                        let (_, ok) = js_lexer::keywords[export_]
                        if ok {
                            value_or_nil = js_ast::Expr { data: js_ast::e_null_shared }
                        }
                    }
                    module_exports = module_exports.appending(js_ast::Property { key: js_ast::Expr { data: &js_ast::EString { value: helpers::string_to_utf16(export_) } }, value_or_nil: value_or_nil })
                }
                for import_record_index in repr.ast.export_star_import_records {
                    {
                        let record = &repr.ast.import_records[import_record_index]
                        if not record.source_index.is_valid() {
                            module_exports = module_exports.appending(js_ast::Property { kind: js_ast::PROPERTY_SPREAD, value_or_nil: js_ast::Expr { data: &js_ast::ERequireString { import_record_index: import_record_index } } })
                        }
                    }
                }
                if module_exports.length() > 0 {
                    let expr = js_ast::Expr { data: &js_ast::EBinary { op: js_ast::BIN_OP_LOGICAL_AND, left: js_ast::Expr { data: &js_ast::ENumber { value: 0 } }, right: js_ast::assign(js_ast::Expr { data: &js_ast::EDot { target: js_ast::Expr { data: &js_ast::EIdentifier { ref: c.unbound_module_ref } }, name: "exports" } }, js_ast::Expr { data: &js_ast::EObject { properties: module_exports } }) } }
                    if not c.options.minify_whitespace {
                        stmts = stmts.appending(js_ast::Stmt { data: &js_ast::SComment { text: "// Annotate the CommonJS export names for ESM import in node:" } })
                    }
                    stmts = stmts.appending(js_ast::Stmt { data: &js_ast::SExpr { value: expr } })
                }
            }
        }
        config::FORMAT_ES_MODULE => {
            if repr.meta.wrap == graph::WRAP_CJS {
                stmts = stmts.appending(js_ast::Stmt { data: &js_ast::SExportDefault { value: js_ast::Stmt { data: &js_ast::SExpr { value: js_ast::Expr { data: &js_ast::ECall { target: js_ast::Expr { data: &js_ast::EIdentifier { ref: repr.ast.wrapper_ref } } } } } } } })
            } else {
                if repr.meta.wrap == graph::WRAP_ESM {
                    if repr.meta.is_async_or_has_async_dependency {
                        stmts = stmts.appending(js_ast::Stmt { data: &js_ast::SExpr { value: js_ast::Expr { data: &js_ast::EAwait { value: js_ast::Expr { data: &js_ast::ECall { target: js_ast::Expr { data: &js_ast::EIdentifier { ref: repr.ast.wrapper_ref } } } } } } } })
                    } else {
                        stmts = stmts.appending(js_ast::Stmt { data: &js_ast::SExpr { value: js_ast::Expr { data: &js_ast::ECall { target: js_ast::Expr { data: &js_ast::EIdentifier { ref: repr.ast.wrapper_ref } } } } } })
                    }
                }
                if repr.meta.sorted_and_filtered_export_aliases.length() > 0 {
                    let mutable items: [js_ast::ClauseItem] = nil
                    for (i, alias_) in repr.meta.sorted_and_filtered_export_aliases {
                        let mutable export__1 = repr.meta.resolved_exports[alias_]
                        {
                            let (import_data, ok_1) = assert_as<&graph::JSRepr>(c.graph.files[export__1.source_index].input_file.repr).meta.imports_to_bind[export__1.ref]
                            if ok_1 {
                                export__1.ref = import_data.ref
                                export__1.source_index = import_data.source_index
                            }
                        }
                        if c.graph.symbols.get(export__1.ref).namespace_alias != nil {
                            let temp_ref = repr.meta.cjs_export_copies[i]
                            stmts = stmts.appending(js_ast::Stmt { data: &js_ast::SLocal { decls: ([js_ast::Decl]) { js_ast::Decl { binding: js_ast::Binding { data: &js_ast::BIdentifier { ref: temp_ref } }, value_or_nil: js_ast::Expr { data: &js_ast::EImportIdentifier { ref: export__1.ref } } } } } })
                            items = items.appending(js_ast::ClauseItem { name: js_ast::LocRef { ref: temp_ref }, alias: alias_ })
                        } else {
                            items = items.appending(js_ast::ClauseItem { name: js_ast::LocRef { ref: export__1.ref }, alias: alias_ })
                        }
                    }
                    stmts = stmts.appending(js_ast::Stmt { data: &js_ast::SExportClause { items: items } })
                }
            }
        }
    }
    if stmts.length() == 0 {
        return result
    }
    let mutable tree = repr.ast
    tree.directives = nil
    tree.parts = ([js_ast::Part]) { js_ast::Part { stmts: stmts } }
    let mutable indent = 0
    if c.options.output_format == config::FORMAT_IIFE {
        indent += 1
    }
    let print_options = js_printer::Options { indent: indent, output_format: c.options.output_format, minify_identifiers: c.options.minify_identifiers, minify_whitespace: c.options.minify_whitespace, minify_syntax: c.options.minify_syntax, ascii_only: c.options.ascii_only, to_common_js_ref: to_common_js_ref, to_esm_ref: to_esm_ref, legal_comments: c.options.legal_comments, unsupported_features: c.options.unsupported_js_features, require_or_import_meta_for_source: c.require_or_import_meta_for_source, mangled_props: c.mangled_props }
    result.PrintResult = js_printer::print(tree, c.graph.symbols, r, print_options)
    return result
}

function (c: &LinkerContext).rename_symbols_in_chunk(chunk: &ChunkInfo, files_in_order: [uint32], timer: &helpers::Timer) -> renamer::Renamer {
    if c.options.minify_identifiers {
        timer.begin("Minify symbols")
        defer timer.end("Minify symbols")
    } else {
        timer.begin("Rename symbols")
        defer timer.end("Rename symbols")
    }
    timer.begin("Compute reserved names")
    let mutable module_scopes = ([&js_ast::Scope])::with_length(files_in_order.length())
    for (i, source_index) in files_in_order {
        module_scopes[i] = assert_as<&graph::JSRepr>(c.graph.files[source_index].input_file.repr).ast.module_scope
    }
    let mutable reserved_names = renamer::compute_reserved_names(module_scopes, c.graph.symbols)
    if c.options.mode != config::MODE_PASS_THROUGH {
        reserved_names["require"] = 1
        reserved_names["Promise"] = 1
    }
    timer.end("Compute reserved names")
    let mutable sorted_imports_from_other_chunks: StableRefArray = nil
    for (_, imports) in assert_as<&ChunkReprJS>(chunk.chunk_repr).imports_from_other_chunks {
        for item in imports {
            sorted_imports_from_other_chunks = sorted_imports_from_other_chunks.appending(StableRef { stable_source_index: c.graph.stable_source_indices[item.ref.source_index], ref: item.ref })
        }
    }
    sort::sort(sorted_imports_from_other_chunks)
    if c.options.minify_identifiers {
        let first_top_level_slots: js_ast::SlotCounts = js_ast::SlotCounts::zero()
        for source_index_1 in files_in_order {
            first_top_level_slots.union_max(assert_as<&graph::JSRepr>(c.graph.files[source_index_1].input_file.repr).ast.nested_scope_slot_counts)
        }
        let r = renamer::new_minify_renamer(c.graph.symbols, first_top_level_slots, reserved_names)
        timer.begin("Accumulate symbol counts")
        timer.begin("Parallel phase")
        let all_top_level_symbols = ([renamer::StableSymbolCountArray])::with_length(files_in_order.length())
        let stable_source_indices = c.graph.stable_source_indices
        let freq = js_ast::CharFreq {}
        let wait_group = sync::WaitGroup {}
        wait_group.add(files_in_order.length())
        for (i_1, source_index_2) in files_in_order {
            let repr = assert_as<&graph::JSRepr>(c.graph.files[source_index_2].input_file.repr)
            if repr.ast.char_freq != nil {
                freq.include(repr.ast.char_freq)
            }
            concurrently { function(top_level_symbols: &renamer::StableSymbolCountArray, repr_1: &graph::JSRepr) {
                    if repr_1.ast.uses_exports_ref {
                        r.accumulate_symbol_count(top_level_symbols, repr_1.ast.exports_ref, 1, stable_source_indices)
                    }
                    if repr_1.ast.uses_module_ref {
                        r.accumulate_symbol_count(top_level_symbols, repr_1.ast.module_ref, 1, stable_source_indices)
                    }
                    for (part_index, part) in repr_1.ast.parts {
                        if not repr_1.ast.parts[part_index].is_live {
                            continue
                        }
                        r.accumulate_symbol_use_counts(top_level_symbols, part.symbol_uses, stable_source_indices)
                        for declared in part.declared_symbols {
                            r.accumulate_symbol_count(top_level_symbols, declared.ref, 1, stable_source_indices)
                        }
                    }
                    sort::sort(top_level_symbols)
                    wait_group.done()
                }(&all_top_level_symbols[i_1], repr) }
        }
        wait_group.wait()
        timer.end("Parallel phase")
        timer.begin("Serial phase")
        let mutable capacity = sorted_imports_from_other_chunks.length()
        for array in all_top_level_symbols {
            capacity += array.length()
        }
        let mutable top_level_symbols_1 = make(renamer::StableSymbolCountArray, 0, capacity)
        for stable in sorted_imports_from_other_chunks {
            r.accumulate_symbol_count(&top_level_symbols_1, stable.ref, 1, stable_source_indices)
        }
        for array_1 in all_top_level_symbols {
            top_level_symbols_1 = top_level_symbols_1.extend(array_1)
        }
        r.allocate_top_level_symbol_slots(top_level_symbols_1)
        timer.end("Serial phase")
        timer.end("Accumulate symbol counts")
        let minifier = freq.compile()
        timer.begin("Assign names by frequency")
        r.assign_names_by_frequency(&minifier)
        timer.end("Assign names by frequency")
        return r
    }
    let r_1 = renamer::new_number_renamer(c.graph.symbols, reserved_names)
    let mutable nested_scopes = ({uint32: [&js_ast::Scope]})::new()
    timer.begin("Add top-level symbols")
    for stable_1 in sorted_imports_from_other_chunks {
        r_1.add_top_level_symbol(stable_1.ref)
    }
    for source_index_3 in files_in_order {
        let repr_2 = assert_as<&graph::JSRepr>(c.graph.files[source_index_3].input_file.repr)
        let mutable scopes: [&js_ast::Scope] = nil
        if repr_2.meta.wrap == graph::WRAP_CJS {
            r_1.add_top_level_symbol(repr_2.ast.wrapper_ref)
            if c.options.output_format.keep_esm_import_export_syntax() {
                for part_1 in repr_2.ast.parts {
                    for stmt in part_1.stmts {
                        when stmt.data is {
                            &js_ast::SImport as s => {
                                if not repr_2.ast.import_records[s.import_record_index].source_index.is_valid() {
                                    r_1.add_top_level_symbol(s.namespace_ref)
                                    if s.default_name != nil {
                                        r_1.add_top_level_symbol(s.default_name.ref)
                                    }
                                    if s.items != nil {
                                        for item_1 in *s.items {
                                            r_1.add_top_level_symbol(item_1.name.ref)
                                        }
                                    }
                                }
                            }
                            &js_ast::SExportStar as s => {
                                if not repr_2.ast.import_records[s.import_record_index].source_index.is_valid() {
                                    r_1.add_top_level_symbol(s.namespace_ref)
                                }
                            }
                            &js_ast::SExportFrom as s => {
                                if not repr_2.ast.import_records[s.import_record_index].source_index.is_valid() {
                                    r_1.add_top_level_symbol(s.namespace_ref)
                                    for item_2 in s.items {
                                        r_1.add_top_level_symbol(item_2.name.ref)
                                    }
                                }
                            }
                        }
                    }
                }
            }
            nested_scopes[source_index_3] = ([&js_ast::Scope]) { repr_2.ast.module_scope }
            continue
        }
        if repr_2.meta.wrap == graph::WRAP_ESM {
            r_1.add_top_level_symbol(repr_2.ast.wrapper_ref)
        }
        for (part_index_1, part_2) in repr_2.ast.parts {
            if repr_2.ast.parts[part_index_1].is_live {
                for declared_1 in part_2.declared_symbols {
                    if declared_1.is_top_level {
                        r_1.add_top_level_symbol(declared_1.ref)
                    }
                }
                scopes = scopes.extend(part_2.scopes)
            }
        }
        nested_scopes[source_index_3] = scopes
    }
    timer.end("Add top-level symbols")
    timer.begin("Assign names by scope")
    r_1.assign_names_by_scope(nested_scopes)
    timer.end("Assign names by scope")
    return r_1
}

function (c: &LinkerContext).generate_chunk_js(chunk_index: integer, chunk_wait_group: &sync::WaitGroup) {
    defer c.recover_internal_error(chunk_wait_group, runtime::SOURCE_INDEX)
    let mutable chunk = &c.chunks[chunk_index]
    let timer = c.timer.fork()
    if timer != nil {
        let time_name = fmt::sprintf("Generate chunk %q", path::clean(config::template_to_string(chunk.final_template)))
        timer.begin(time_name)
        defer c.timer.join(timer)
        defer timer.end(time_name)
    }
    let chunk_repr = assert_as<&ChunkReprJS>(chunk.chunk_repr)
    let mutable compile_results = ([CompileResultJS])::with_capacity(chunk_repr.parts_in_chunk_in_order.length())
    let runtime_members = assert_as<&graph::JSRepr>(c.graph.files[runtime::SOURCE_INDEX].input_file.repr).ast.module_scope.members
    let to_common_js_ref = js_ast::follow_symbols(c.graph.symbols, runtime_members["__toCommonJS"].ref)
    let to_esm_ref = js_ast::follow_symbols(c.graph.symbols, runtime_members["__toESM"].ref)
    let runtime_require_ref = js_ast::follow_symbols(c.graph.symbols, runtime_members["__require"].ref)
    let r = c.rename_symbols_in_chunk(chunk, chunk_repr.files_in_chunk_in_order, timer)
    let data_for_source_maps = c.data_for_source_maps()
    let chunk_abs_dir = c.fs.dir(c.fs.join(c.options.abs_output_dir, config::template_to_string(chunk.final_template)))
    timer.begin("Print JavaScript files")
    let wait_group = sync::WaitGroup {}
    for part_range in chunk_repr.parts_in_chunk_in_order {
        if (part_range.source_index == runtime::SOURCE_INDEX) and c.options.omit_runtime_for_tests {
            continue
        }
        compile_results = compile_results.appending(CompileResultJS {})
        let mutable compile_result = &compile_results[compile_results.length() - 1]
        wait_group.add(1)
        concurrently { c.generate_code_for_file_in_chunk_js(r, &wait_group, part_range, chunk.entry_bits, chunk_abs_dir, to_common_js_ref, to_esm_ref, runtime_require_ref, compile_result, data_for_source_maps) }
    }
    let mutable cross_chunk_prefix: [byte] = nil
    let mutable cross_chunk_suffix: [byte] = nil
    let mutable json_metadata_imports: [string] = nil
    {
        let mutable indent = 0
        if c.options.output_format == config::FORMAT_IIFE {
            indent += 1
        }
        let print_options = js_printer::Options { indent: indent, output_format: c.options.output_format, minify_identifiers: c.options.minify_identifiers, minify_whitespace: c.options.minify_whitespace, minify_syntax: c.options.minify_syntax, needs_metafile: c.options.needs_metafile }
        let mutable cross_chunk_import_records = ([ast::ImportRecord])::with_length(chunk.cross_chunk_imports.length())
        for (i, chunk_import) in chunk.cross_chunk_imports {
            cross_chunk_import_records[i] = ast::ImportRecord { kind: chunk_import.import_kind, path: logger::Path { text: c.chunks[chunk_import.chunk_index].unique_key }, flags: ast::SHOULD_NOT_BE_EXTERNAL_IN_METAFILE }
        }
        let cross_chunk_result = js_printer::print(js_ast::AST { import_records: cross_chunk_import_records, parts: ([js_ast::Part]) { js_ast::Part { stmts: chunk_repr.cross_chunk_prefix_stmts } } }, c.graph.symbols, r, print_options)
        cross_chunk_prefix = cross_chunk_result.js
        json_metadata_imports = cross_chunk_result.json_metadata_imports
        cross_chunk_suffix = js_printer::print(js_ast::AST { parts: ([js_ast::Part]) { js_ast::Part { stmts: chunk_repr.cross_chunk_suffix_stmts } } }, c.graph.symbols, r, print_options).js
    }
    let mutable entry_point_tail: CompileResultJS = CompileResultJS {}
    if chunk.is_entry_point {
        entry_point_tail = c.generate_entry_point_tail_js(r, to_common_js_ref, to_esm_ref, chunk.source_index)
    }
    wait_group.wait()
    timer.end("Print JavaScript files")
    timer.begin("Join JavaScript files")
    let j = helpers::Joiner {}
    let mutable prev_offset = sourcemap::LineColumnOffset {}
    let mutable indent_1 = ""
    let mutable space = " "
    let mutable newline = "\n"
    if c.options.minify_whitespace {
        space = ""
        newline = ""
    }
    let mutable newline_before_comment = false
    let mutable is_executable = false
    if chunk.is_entry_point {
        {
            let repr = assert_as<&graph::JSRepr>(c.graph.files[chunk.source_index].input_file.repr)
            if repr.ast.hashbang != "" {
                let hashbang = repr.ast.hashbang + "\n"
                prev_offset.advance_string(hashbang)
                j.add_string(hashbang)
                newline_before_comment = true
                is_executable = true
            }
        }
    }
    if c.options.js_banner.length() > 0 {
        prev_offset.advance_string(c.options.js_banner)
        prev_offset.advance_string("\n")
        j.add_string(c.options.js_banner)
        j.add_string("\n")
        newline_before_comment = true
    }
    if chunk.is_entry_point {
        let repr_1 = assert_as<&graph::JSRepr>(c.graph.files[chunk.source_index].input_file.repr)
        for directive in repr_1.ast.directives {
            if (directive != "use strict") or (c.options.output_format != config::FORMAT_ES_MODULE) {
                let quoted = (helpers::quote_for_json(directive, c.options.ascii_only) as string) + ";" + newline
                prev_offset.advance_string(quoted)
                j.add_string(quoted)
                newline_before_comment = true
            }
        }
    }
    if c.options.output_format == config::FORMAT_IIFE {
        let mutable text: string = ""
        indent_1 = "  "
        if c.options.global_name.length() > 0 {
            text = c.generate_global_name_prefix()
        }
        if c.options.unsupported_js_features.has(compat::ARROW) {
            text += "(function()" + space + "{" + newline
        } else {
            text += "(()" + space + "=>" + space + "{" + newline
        }
        prev_offset.advance_string(text)
        j.add_string(text)
        newline_before_comment = false
    }
    if cross_chunk_prefix.length() > 0 {
        newline_before_comment = true
        prev_offset.advance_bytes(cross_chunk_prefix)
        j.add_bytes(cross_chunk_prefix)
    }
    let j_meta = helpers::Joiner {}
    if c.options.needs_metafile {
        let mutable is_first_meta = true
        j_meta.add_string("{\n      \"imports\": [")
        for json in json_metadata_imports {
            if is_first_meta {
                is_first_meta = false
            } else {
                j_meta.add_string(",")
            }
            j_meta.add_string(json)
        }
        for compile_result_1 in compile_results {
            for json_1 in compile_result_1.json_metadata_imports {
                if is_first_meta {
                    is_first_meta = false
                } else {
                    j_meta.add_string(",")
                }
                j_meta.add_string(json_1)
            }
        }
        if not is_first_meta {
            j_meta.add_string("\n      ")
        }
        j_meta.add_string("],\n      \"exports\": [")
        let mutable aliases: [string] = nil
        if c.options.output_format.keep_esm_import_export_syntax() {
            if chunk.is_entry_point {
                {
                    let file_repr = assert_as<&graph::JSRepr>(c.graph.files[chunk.source_index].input_file.repr)
                    if file_repr.meta.wrap == graph::WRAP_CJS {
                        aliases = ([string]) { "default" }
                    } else {
                        let resolved_exports = file_repr.meta.resolved_exports
                        aliases = ([string])::with_capacity(resolved_exports.length())
                        for (alias_, _) in resolved_exports {
                            aliases = aliases.appending(alias_)
                        }
                    }
                }
            } else {
                aliases = ([string])::with_capacity(chunk_repr.exports_to_other_chunks.length())
                for (_, alias__1) in chunk_repr.exports_to_other_chunks {
                    aliases = aliases.appending(alias__1)
                }
            }
        }
        is_first_meta = true
        sort::strings(aliases)
        for alias__2 in aliases {
            if is_first_meta {
                is_first_meta = false
            } else {
                j_meta.add_string(",")
            }
            j_meta.add_string(fmt::sprintf("\n        %s", helpers::quote_for_json(alias__2, c.options.ascii_only)))
        }
        if not is_first_meta {
            j_meta.add_string("\n      ")
        }
        j_meta.add_string("],\n")
        if chunk.is_entry_point {
            let entry_point = c.graph.files[chunk.source_index].input_file.source.pretty_path
            j_meta.add_string(fmt::sprintf("      \"entryPoint\": %s,\n", helpers::quote_for_json(entry_point, c.options.ascii_only)))
        }
        if chunk_repr.has_css_chunk {
            j_meta.add_string(fmt::sprintf("      \"cssBundle\": %s,\n", helpers::quote_for_json(c.chunks[chunk_repr.css_chunk_index].unique_key, c.options.ascii_only)))
        }
        j_meta.add_string("      \"inputs\": {")
    }
    let mutable compile_results_for_source_map: [CompileResultForSourceMap] = nil
    let mutable legal_comment_list: [LegalCommentEntry] = nil
    let mutable meta_order: [uint32] = nil
    let mutable meta_bytes: {uint32: [[byte]]} = nil
    let mutable prev_file_name_comment = (0 as uint32)
    if c.options.needs_metafile {
        meta_order = ([uint32])::with_capacity(compile_results.length())
        meta_bytes = ({uint32: [[byte]]})::with_capacity(compile_results.length())
    }
    for compile_result_2 in compile_results {
        let is_runtime = compile_result_2.source_index == runtime::SOURCE_INDEX
        if compile_result_2.extracted_legal_comments.length() > 0 {
            legal_comment_list = legal_comment_list.appending(LegalCommentEntry { source_index: compile_result_2.source_index, comments: compile_result_2.extracted_legal_comments })
        }
        if (c.options.mode == config::MODE_BUNDLE) and not c.options.minify_whitespace and (prev_file_name_comment != compile_result_2.source_index) and (compile_result_2.js.length() > 0) {
            if newline_before_comment {
                prev_offset.advance_string("\n")
                j.add_string("\n")
            }
            let mutable path_1 = c.graph.files[compile_result_2.source_index].input_file.source.pretty_path
            path_1 = strings::replace_all(path_1, "\r", "\\r")
            path_1 = strings::replace_all(path_1, "\n", "\\n")
            path_1 = strings::replace_all(path_1, "\u2028", "\\u2028")
            path_1 = strings::replace_all(path_1, "\u2029", "\\u2029")
            let mutable text_1 = fmt::sprintf("%s// %s\n", indent_1, path_1)
            prev_offset.advance_string(text_1)
            j.add_string(text_1)
            prev_file_name_comment = compile_result_2.source_index
        }
        if is_runtime {
            prev_offset.advance_string((compile_result_2.js as string))
            j.add_bytes(compile_result_2.js)
        } else {
            compile_result_2.generated_offset = prev_offset
            j.add_bytes(compile_result_2.js)
            if compile_result_2.source_map_chunk.should_ignore {
                prev_offset.advance_bytes(compile_result_2.js)
            } else {
                prev_offset = sourcemap::LineColumnOffset {}
                if c.options.source_map != config::SOURCE_MAP_NONE {
                    compile_results_for_source_map = compile_results_for_source_map.appending(CompileResultForSourceMap { source_map_chunk: compile_result_2.source_map_chunk, generated_offset: compile_result_2.generated_offset, source_index: compile_result_2.source_index })
                }
            }
            if c.options.needs_metafile {
                let (bytes_1, ok) = meta_bytes[compile_result_2.source_index]
                if not ok {
                    meta_order = meta_order.appending(compile_result_2.source_index)
                }
                meta_bytes[compile_result_2.source_index] = bytes_1.appending(compile_result_2.js)
            }
        }
        if compile_result_2.js.length() > 0 {
            newline_before_comment = true
        }
    }
    j.add_bytes(entry_point_tail.js)
    if cross_chunk_suffix.length() > 0 {
        if newline_before_comment {
            j.add_string(newline)
        }
        j.add_bytes(cross_chunk_suffix)
    }
    if c.options.output_format == config::FORMAT_IIFE {
        j.add_string("})();" + newline)
    }
    j.ensure_newline_at_end()
    let mutable slash_tag = "/script"
    if c.options.unsupported_js_features.has(compat::INLINE_SCRIPT) {
        slash_tag = ""
    }
    c.maybe_append_legal_comments(c.options.legal_comments, legal_comment_list, chunk, &j, slash_tag)
    if c.options.js_footer.length() > 0 {
        j.add_string(c.options.js_footer)
        j.add_string("\n")
    }
    chunk.intermediate_output = c.break_joiner_into_pieces(j)
    timer.end("Join JavaScript files")
    if c.options.source_map != config::SOURCE_MAP_NONE {
        timer.begin("Generate source map")
        let can_have_shifts = chunk.intermediate_output.pieces != nil
        chunk.output_source_map = c.generate_source_map_for_chunk(compile_results_for_source_map, chunk_abs_dir, data_for_source_maps, can_have_shifts)
        timer.end("Generate source map")
    }
    if c.options.needs_metafile {
        let mutable pieces = ([[IntermediateOutput]])::with_length(meta_order.length())
        for (i_1, source_index) in meta_order {
            let slices = meta_bytes[source_index]
            let mutable outputs = ([IntermediateOutput])::with_length(slices.length())
            for (j_1, slice) in slices {
                outputs[j_1] = c.break_output_into_pieces(slice)
            }
            pieces[i_1] = outputs
        }
        chunk.json_metadata_chunk_callback = function(final_output_size: integer) -> helpers::Joiner {
            let final_rel_dir = c.fs.dir(chunk.final_rel_path)
            for (i_2, source_index_1) in meta_order {
                if i_2 > 0 {
                    j_meta.add_string(",")
                }
                let mutable count = 0
                for output in pieces[i_2] {
                    count += c.accurate_final_byte_count(output, final_rel_dir)
                }
                j_meta.add_string(fmt::sprintf("\n        %s: {\n          \"bytesInOutput\": %d\n        }", helpers::quote_for_json(c.graph.files[source_index_1].input_file.source.pretty_path, c.options.ascii_only), count))
            }
            if meta_order.length() > 0 {
                j_meta.add_string("\n      ")
            }
            j_meta.add_string(fmt::sprintf("},\n      \"bytes\": %d\n    }", final_output_size))
            return j_meta
        }
    }
    c.generate_isolated_hash_in_parallel(chunk)
    chunk.is_executable = is_executable
    chunk_wait_group.done()
}

function (c: &LinkerContext).generate_global_name_prefix() -> string {
    let mutable text: string = ""
    let global_name = c.options.global_name
    let mutable prefix = global_name[0]
    let mutable space = " "
    let mutable join = ";\n"
    if c.options.minify_whitespace {
        space = ""
        join = ";"
    }
    if (global_name.length() > 1) and not c.options.unsupported_js_features.has(compat::LOGICAL_ASSIGNMENT) {
        if js_printer::can_escape_identifier(prefix, c.options.unsupported_js_features, c.options.ascii_only) {
            if c.options.ascii_only {
                prefix = (js_printer::quote_identifier(nil, prefix, c.options.unsupported_js_features) as string)
            }
            text = fmt::sprintf("var %s%s", prefix, join)
        } else {
            prefix = fmt::sprintf("this[%s]", helpers::quote_for_json(prefix, c.options.ascii_only))
        }
        for name in global_name[1..] {
            let mutable dot_or_index: string = ""
            if js_printer::can_escape_identifier(name, c.options.unsupported_js_features, c.options.ascii_only) {
                if c.options.ascii_only {
                    name = (js_printer::quote_identifier(nil, name, c.options.unsupported_js_features) as string)
                }
                dot_or_index = fmt::sprintf(".%s", name)
            } else {
                dot_or_index = fmt::sprintf("[%s]", helpers::quote_for_json(name, c.options.ascii_only))
            }
            prefix = fmt::sprintf("(%s%s||=%s{})%s", prefix, space, space, dot_or_index)
        }
        return fmt::sprintf("%s%s%s=%s", text, prefix, space, space)
    }
    if js_printer::can_escape_identifier(prefix, c.options.unsupported_js_features, c.options.ascii_only) {
        if c.options.ascii_only {
            prefix = (js_printer::quote_identifier(nil, prefix, c.options.unsupported_js_features) as string)
        }
        text = fmt::sprintf("var %s%s=%s", prefix, space, space)
    } else {
        prefix = fmt::sprintf("this[%s]", helpers::quote_for_json(prefix, c.options.ascii_only))
        text = fmt::sprintf("%s%s=%s", prefix, space, space)
    }
    for name_1 in global_name[1..] {
        let old_prefix = prefix
        if js_printer::can_escape_identifier(name_1, c.options.unsupported_js_features, c.options.ascii_only) {
            if c.options.ascii_only {
                name_1 = (js_printer::quote_identifier(nil, name_1, c.options.unsupported_js_features) as string)
            }
            prefix = fmt::sprintf("%s.%s", prefix, name_1)
        } else {
            prefix = fmt::sprintf("%s[%s]", prefix, helpers::quote_for_json(name_1, c.options.ascii_only))
        }
        text += fmt::sprintf("%s%s||%s{}%s%s%s=%s", old_prefix, space, space, join, prefix, space, space)
    }
    return text
}

struct CompileResultCSS {
    export css_printer::PrintResult,
    generated_offset: sourcemap::LineColumnOffset,
    source_index: uint32,
    has_charset: boolean,
}

function (c: &LinkerContext).generate_chunk_css(chunk_index: integer, chunk_wait_group: &sync::WaitGroup) {
    defer c.recover_internal_error(chunk_wait_group, runtime::SOURCE_INDEX)
    let mutable chunk = &c.chunks[chunk_index]
    let timer = c.timer.fork()
    if timer != nil {
        let time_name = fmt::sprintf("Generate chunk %q", path::clean(config::template_to_string(chunk.final_template)))
        timer.begin(time_name)
        defer c.timer.join(timer)
        defer timer.end(time_name)
    }
    let chunk_repr = assert_as<&ChunkReprCSS>(chunk.chunk_repr)
    let mutable compile_results = ([CompileResultCSS])::with_length(chunk_repr.files_in_chunk_in_order.length())
    let data_for_source_maps = c.data_for_source_maps()
    let chunk_abs_dir = c.fs.dir(c.fs.join(c.options.abs_output_dir, config::template_to_string(chunk.final_template)))
    timer.begin("Prepare CSS ASTs")
    let mutable asts = ([css_ast::AST])::with_length(chunk_repr.files_in_chunk_in_order.length())
    let mutable remover: css_parser::DuplicateRuleRemover = css_parser::DuplicateRuleRemover {}
    if c.options.minify_syntax {
        remover = css_parser::make_duplicate_rule_mangler()
    }
    {
        let mutable i = chunk_repr.files_in_chunk_in_order.length() - 1
        while i >= 0 {
            let source_index = chunk_repr.files_in_chunk_in_order[i]
            let file = &c.graph.files[source_index]
            let mutable ast_1 = assert_as<&graph::CSSRepr>(file.input_file.repr).ast
            let mutable rules = ([css_ast::Rule])::with_capacity(ast_1.rules.length())
            for rule in ast_1.rules {
                when rule.data is {
                    &css_ast::RAtCharset => {
                        compile_results[i].has_charset = true
                        continue
                    }
                    &css_ast::RAtImport => {
                        continue
                    }
                }
                rules = rules.appending(rule)
            }
            if c.options.minify_syntax {
                rules = remover.remove_duplicate_rules_in_place(rules, ast_1.import_records)
            }
            ast_1.rules = rules
            asts[i] = ast_1
            i -= 1
        }
    }
    timer.end("Prepare CSS ASTs")
    timer.begin("Print CSS files")
    let wait_group = sync::WaitGroup {}
    for (i_1, source_index_1) in chunk_repr.files_in_chunk_in_order {
        wait_group.add(1)
        concurrently { function(i_2: integer, source_index_2: uint32, mutable compile_result: &CompileResultCSS) {
                defer c.recover_internal_error(&wait_group, source_index_2)
                let file_1 = &c.graph.files[source_index_2]
                let mutable add_source_mappings: boolean = false
                let mutable input_source_map: &sourcemap::SourceMap = nil
                let mutable line_offset_tables: [sourcemap::LineOffsetTable] = nil
                if file_1.input_file.loader.can_have_source_map() and (c.options.source_map != config::SOURCE_MAP_NONE) {
                    add_source_mappings = true
                    input_source_map = file_1.input_file.input_source_map
                    line_offset_tables = data_for_source_maps[source_index_2].line_offset_tables
                }
                let css_options = css_printer::Options { minify_whitespace: c.options.minify_whitespace, ascii_only: c.options.ascii_only, legal_comments: c.options.legal_comments, source_map: c.options.source_map, unsupported_features: c.options.unsupported_css_features, add_source_mappings: add_source_mappings, input_source_map: input_source_map, line_offset_tables: line_offset_tables, needs_metafile: c.options.needs_metafile }
                compile_result.PrintResult = css_printer::print(asts[i_2], css_options)
                compile_result.source_index = source_index_2
                wait_group.done()
            }(i_1, source_index_1, &compile_results[i_1]) }
    }
    wait_group.wait()
    timer.end("Print CSS files")
    timer.begin("Join CSS files")
    let j = helpers::Joiner {}
    let mutable prev_offset = sourcemap::LineColumnOffset {}
    let mutable newline_before_comment = false
    if c.options.css_banner.length() > 0 {
        prev_offset.advance_string(c.options.css_banner)
        j.add_string(c.options.css_banner)
        prev_offset.advance_string("\n")
        j.add_string("\n")
    }
    let mutable json_metadata_imports: [string] = nil
    {
        let mutable tree = css_ast::AST {}
        for compile_result_1 in compile_results {
            if compile_result_1.has_charset {
                tree.rules = tree.rules.appending(css_ast::Rule { data: &css_ast::RAtCharset { encoding: "UTF-8" } })
                break
            }
        }
        for external in chunk_repr.external_imports_in_order {
            let mutable conditions: [css_ast::Token] = nil
            (conditions, tree.import_records) = css_ast::clone_tokens_with_import_records(external.conditions, external.condition_import_records, conditions, tree.import_records)
            tree.rules = tree.rules.appending(css_ast::Rule { data: &css_ast::RAtImport { import_record_index: (tree.import_records.length() as uint32), import_conditions: conditions } })
            tree.import_records = tree.import_records.appending(ast::ImportRecord { kind: ast::IMPORT_AT, path: external.path })
        }
        if tree.rules.length() > 0 {
            let result = css_printer::print(tree, css_printer::Options { minify_whitespace: c.options.minify_whitespace, ascii_only: c.options.ascii_only, needs_metafile: c.options.needs_metafile })
            json_metadata_imports = result.json_metadata_imports
            if result.css.length() > 0 {
                prev_offset.advance_bytes(result.css)
                j.add_bytes(result.css)
                newline_before_comment = true
            }
        }
    }
    let j_meta = helpers::Joiner {}
    if c.options.needs_metafile {
        let mutable is_first_meta = true
        j_meta.add_string("{\n      \"imports\": [")
        for json in json_metadata_imports {
            if is_first_meta {
                is_first_meta = false
            } else {
                j_meta.add_string(",")
            }
            j_meta.add_string(json)
        }
        for compile_result_2 in compile_results {
            for json_1 in compile_result_2.json_metadata_imports {
                if is_first_meta {
                    is_first_meta = false
                } else {
                    j_meta.add_string(",")
                }
                j_meta.add_string(json_1)
            }
        }
        if not is_first_meta {
            j_meta.add_string("\n      ")
        }
        if chunk.is_entry_point {
            let file_2 = &c.graph.files[chunk.source_index]
            {
                let (_, ok) = try_as<&graph::CSSRepr>(file_2.input_file.repr)
                if ok {
                    j_meta.add_string(fmt::sprintf("],\n      \"entryPoint\": %s,\n      \"inputs\": {", helpers::quote_for_json(file_2.input_file.source.pretty_path, c.options.ascii_only)))
                } else {
                    j_meta.add_string("],\n      \"inputs\": {")
                }
            }
        } else {
            j_meta.add_string("],\n      \"inputs\": {")
        }
    }
    let mutable compile_results_for_source_map: [CompileResultForSourceMap] = nil
    let mutable legal_comment_list: [LegalCommentEntry] = nil
    for compile_result_3 in compile_results {
        if compile_result_3.extracted_legal_comments.length() > 0 {
            legal_comment_list = legal_comment_list.appending(LegalCommentEntry { source_index: compile_result_3.source_index, comments: compile_result_3.extracted_legal_comments })
        }
        if (c.options.mode == config::MODE_BUNDLE) and not c.options.minify_whitespace {
            let mutable newline: string = ""
            if newline_before_comment {
                newline = "\n"
            }
            let comment = fmt::sprintf("%s/* %s */\n", newline, c.graph.files[compile_result_3.source_index].input_file.source.pretty_path)
            prev_offset.advance_string(comment)
            j.add_string(comment)
        }
        if compile_result_3.css.length() > 0 {
            newline_before_comment = true
        }
        compile_result_3.generated_offset = prev_offset
        j.add_bytes(compile_result_3.css)
        if compile_result_3.source_map_chunk.should_ignore {
            prev_offset.advance_bytes(compile_result_3.css)
        } else {
            prev_offset = sourcemap::LineColumnOffset {}
            if c.options.source_map != config::SOURCE_MAP_NONE {
                compile_results_for_source_map = compile_results_for_source_map.appending(CompileResultForSourceMap { source_map_chunk: compile_result_3.source_map_chunk, generated_offset: compile_result_3.generated_offset, source_index: compile_result_3.source_index })
            }
        }
    }
    j.ensure_newline_at_end()
    let mutable slash_tag = "/style"
    if c.options.unsupported_css_features.has(compat::INLINE_STYLE) {
        slash_tag = ""
    }
    c.maybe_append_legal_comments(c.options.legal_comments, legal_comment_list, chunk, &j, slash_tag)
    if c.options.css_footer.length() > 0 {
        j.add_string(c.options.css_footer)
        j.add_string("\n")
    }
    chunk.intermediate_output = c.break_joiner_into_pieces(j)
    timer.end("Join CSS files")
    if c.options.source_map != config::SOURCE_MAP_NONE {
        timer.begin("Generate source map")
        let can_have_shifts = chunk.intermediate_output.pieces != nil
        chunk.output_source_map = c.generate_source_map_for_chunk(compile_results_for_source_map, chunk_abs_dir, data_for_source_maps, can_have_shifts)
        timer.end("Generate source map")
    }
    if c.options.needs_metafile {
        let mutable pieces = ([IntermediateOutput])::with_length(compile_results.length())
        for (i_3, compile_result_4) in compile_results {
            pieces[i_3] = c.break_output_into_pieces(compile_result_4.css)
        }
        chunk.json_metadata_chunk_callback = function(final_output_size: integer) -> helpers::Joiner {
            let final_rel_dir = c.fs.dir(chunk.final_rel_path)
            for (i_4, compile_result_5) in compile_results {
                if i_4 > 0 {
                    j_meta.add_string(",")
                }
                j_meta.add_string(fmt::sprintf("\n        %s: {\n          \"bytesInOutput\": %d\n        }", helpers::quote_for_json(c.graph.files[compile_result_5.source_index].input_file.source.pretty_path, c.options.ascii_only), c.accurate_final_byte_count(pieces[i_4], final_rel_dir)))
            }
            if compile_results.length() > 0 {
                j_meta.add_string("\n      ")
            }
            j_meta.add_string(fmt::sprintf("},\n      \"bytes\": %d\n    }", final_output_size))
            return j_meta
        }
    }
    c.generate_isolated_hash_in_parallel(chunk)
    chunk_wait_group.done()
}

struct LegalCommentEntry {
    source_index: uint32,
    comments: [string],
}

// Add all unique legal comments to the end of the file. These are
// deduplicated because some projects have thousands of files with the same
// comment. The comment must be preserved in the output for legal reasons but
// at the same time we want to generate a small bundle when minifying.
function (c: &LinkerContext).maybe_append_legal_comments(legal_comments: config::LegalComments, legal_comment_list: [LegalCommentEntry], mutable chunk: &ChunkInfo, j: &helpers::Joiner, slash_tag: string) {
    when legal_comments is {
        config::LEGAL_COMMENTS_NONE | config::LEGAL_COMMENTS_INLINE => {
            return
        }
    }
    struct ThirdPartyEntry {
        package_path: string,
        comments: [string],
    }
    let mutable unique_first_party_comments: [string] = nil
    let mutable third_party_comments: [ThirdPartyEntry] = nil
    let mutable has_first_party_comment = ({string: struct {}})::new()
    for entry in legal_comment_list {
        let source = c.graph.files[entry.source_index].input_file.source
        let mutable package_path = ""
        if source.key_path.namespace != "dataurl" {
            let path_1 = source.key_path.text
            let mutable previous = path_1.length()
            while previous > 0 {
                let slash = strings::last_index_any(path_1[..<previous], "\\/")
                let component = path_1[slash + 1..<previous]
                if component == "node_modules" {
                    if previous < path_1.length() {
                        package_path = strings::replace_all(path_1[previous + 1..], "\\", "/")
                    }
                    break
                }
                previous = slash
            }
        }
        if package_path != "" {
            third_party_comments = third_party_comments.appending(ThirdPartyEntry { package_path: package_path, comments: entry.comments })
        } else {
            for comment in entry.comments {
                {
                    let (_, ok) = has_first_party_comment[comment]
                    if not ok {
                        has_first_party_comment[comment] = struct {} {}
                        unique_first_party_comments = unique_first_party_comments.appending(comment)
                    }
                }
            }
        }
    }
    when legal_comments is {
        config::LEGAL_COMMENTS_END_OF_FILE => {
            for comment_1 in unique_first_party_comments {
                j.add_string(helpers::escape_closing_tag(comment_1, slash_tag))
                j.add_string("\n")
            }
            if third_party_comments.length() > 0 {
                j.add_string("/*! Bundled license information:\n")
                for entry_1 in third_party_comments {
                    j.add_string(fmt::sprintf("\n%s:\n", helpers::escape_closing_tag(entry_1.package_path, slash_tag)))
                    for comment_2 in entry_1.comments {
                        comment_2 = helpers::escape_closing_tag(comment_2, slash_tag)
                        if strings::has_prefix(comment_2, "//") {
                            j.add_string(fmt::sprintf("  (*%s *)\n", comment_2[2..]))
                        } else if strings::has_prefix(comment_2, "/*") and strings::has_suffix(comment_2, "*/") {
                            j.add_string(fmt::sprintf("  (%s)\n", strings::replace_all(comment_2[1..<comment_2.length() - 1], "\n", "\n  ")))
                        }
                    }
                }
                j.add_string("*/\n")
            }
        }
        config::LEGAL_COMMENTS_LINKED_WITH_COMMENT | config::LEGAL_COMMENTS_EXTERNAL_WITHOUT_COMMENT => {
            let j_comments: helpers::Joiner = helpers::Joiner {}
            for comment_3 in unique_first_party_comments {
                j_comments.add_string(comment_3)
                j_comments.add_string("\n")
            }
            if third_party_comments.length() > 0 {
                if unique_first_party_comments.length() > 0 {
                    j_comments.add_string("\n")
                }
                j_comments.add_string("Bundled license information:\n")
                for entry_2 in third_party_comments {
                    j_comments.add_string(fmt::sprintf("\n%s:\n", entry_2.package_path))
                    for comment_4 in entry_2.comments {
                        j_comments.add_string(fmt::sprintf("  %s\n", strings::replace_all(comment_4, "\n", "\n  ")))
                    }
                }
            }
            chunk.external_legal_comments = j_comments.done()
        }
    }
}

function (c: &LinkerContext).append_isolated_hashes_for_imported_chunks(hash_1: hash::Hash, chunk_index: uint32, mutable visited: [uint32], visited_key: uint32) {
    if visited[chunk_index] == visited_key {
        return
    }
    visited[chunk_index] = visited_key
    let chunk = &c.chunks[chunk_index]
    for chunk_import in chunk.cross_chunk_imports {
        c.append_isolated_hashes_for_imported_chunks(hash_1, chunk_import.chunk_index, visited, visited_key)
    }
    for piece in chunk.intermediate_output.pieces {
        if piece.kind == OUTPUT_PIECE_ASSET_INDEX {
            let file = c.graph.files[piece.index]
            if file.input_file.additional_files.length() != 1 {
                panic("Internal error")
            }
            let (mutable rel_path, _) = c.fs.rel(c.options.abs_output_dir, file.input_file.additional_files[0].abs_path)
            rel_path = strings::replace_all(rel_path, "\\", "/")
            hash_write_length_prefixed(hash_1, (rel_path as [byte]))
        }
    }
    hash_1.write(chunk.wait_for_isolated_hash())
}

function (c: &LinkerContext).break_joiner_into_pieces(j: helpers::Joiner) -> IntermediateOutput {
    if not j.contains(c.unique_key_prefix, c.unique_key_prefix_bytes) {
        return IntermediateOutput { joiner: j }
    }
    return c.break_output_into_pieces(j.done())
}

function (c: &LinkerContext).break_output_into_pieces(mutable output: [byte]) -> IntermediateOutput {
    let mutable pieces: [OutputPiece] = nil
    let prefix = c.unique_key_prefix_bytes
    loop {
        let mutable boundary = bytes::index(output, prefix)
        let mutable kind: OutputPieceIndexKind = 0
        let mutable index: uint32 = 0
        if boundary != -1 {
            {
                let start = boundary + prefix.length()
                if (start + 9) > output.length() {
                    boundary = -1
                } else {
                    when output[start] is {
                        'A' => {
                            kind = OUTPUT_PIECE_ASSET_INDEX
                        }
                        'C' => {
                            kind = OUTPUT_PIECE_CHUNK_INDEX
                        }
                    }
                    {
                        let mutable j = 1
                        while j < 9 {
                            let c_1 = output[start + j]
                            if (c_1 < '0') or (c_1 > '9') {
                                boundary = -1
                                break
                            }
                            index = ((index * 10) + (c_1 as uint32)) - '0'
                            j += 1
                        }
                    }
                }
            }
        }
        when kind is {
            OUTPUT_PIECE_ASSET_INDEX => {
                if index >= (c.graph.files.length() as uint32) {
                    boundary = -1
                }
            }
            OUTPUT_PIECE_CHUNK_INDEX => {
                if index >= (c.chunks.length() as uint32) {
                    boundary = -1
                }
            }
            _ => {
                boundary = -1
            }
        }
        if boundary == -1 {
            pieces = pieces.appending(OutputPiece { data: output })
            break
        }
        pieces = pieces.appending(OutputPiece { data: output[..<boundary], index: index, kind: kind })
        output = output[boundary + prefix.length() + 9..]
    }
    return IntermediateOutput { pieces: pieces }
}

function (c: &LinkerContext).generate_isolated_hash_in_parallel(mutable chunk: &ChunkInfo) {
    let mutable channel = Channel<[byte]>::new(1)
    chunk.wait_for_isolated_hash = function() -> [byte] {
        let data = channel.receive()
        channel.send(data)
        return data
    }
    concurrently { c.generate_isolated_hash(chunk, channel) }
}

function (c: &LinkerContext).generate_isolated_hash(chunk: &ChunkInfo, mutable channel: Channel<[byte]>) {
    let hash_1 = xxhash::new()
    {
        let (chunk_repr, ok) = try_as<&ChunkReprJS>(chunk.chunk_repr)
        if ok {
            for part_range in chunk_repr.parts_in_chunk_in_order {
                let mutable file_path: string = ""
                let file = &c.graph.files[part_range.source_index]
                if file.input_file.source.key_path.namespace == "file" {
                    file_path = file.input_file.source.pretty_path
                } else {
                    file_path = file.input_file.source.key_path.text
                }
                hash_write_length_prefixed(hash_1, (file.input_file.source.key_path.namespace as [byte]))
                hash_write_length_prefixed(hash_1, (file_path as [byte]))
                hash_write_uint32(hash_1, part_range.part_index_begin)
                hash_write_uint32(hash_1, part_range.part_index_end)
            }
        }
    }
    for part in chunk.final_template {
        hash_write_length_prefixed(hash_1, (part.data as [byte]))
    }
    if c.options.public_path != "" {
        hash_write_length_prefixed(hash_1, (c.options.public_path as [byte]))
    }
    if chunk.intermediate_output.pieces != nil {
        for piece in chunk.intermediate_output.pieces {
            hash_write_length_prefixed(hash_1, piece.data)
        }
    } else {
        let bytes_1 = chunk.intermediate_output.joiner.done()
        hash_write_length_prefixed(hash_1, bytes_1)
    }
    hash_write_length_prefixed(hash_1, chunk.output_source_map.prefix)
    hash_write_length_prefixed(hash_1, chunk.output_source_map.mappings)
    hash_write_length_prefixed(hash_1, chunk.output_source_map.suffix)
    channel.send(hash_1.sum(nil))
}

function hash_write_uint32(hash_1: hash::Hash, value: uint32) {
    let length_bytes: [byte; 4] = ([byte; 4])::zero()
    binary::little_endian.put_uint32(length_bytes[..], value)
    hash_1.write(length_bytes[..])
}

// Hash the data in length-prefixed form because boundary locations are
// important. We don't want "a" + "bc" to hash the same as "ab" + "c".
function hash_write_length_prefixed(hash_1: hash::Hash, bytes_1: [byte]) {
    hash_write_uint32(hash_1, (bytes_1.length() as uint32))
    hash_1.write(bytes_1)
}

function prevent_bindings_from_being_renamed(binding: js_ast::Binding, symbols: js_ast::SymbolMap) {
    when binding.data is {
        &js_ast::BMissing => {
        }
        &js_ast::BIdentifier as b => {
            symbols.get(b.ref).flags |= js_ast::MUST_NOT_BE_RENAMED
        }
        &js_ast::BArray as b => {
            for i in b.items {
                prevent_bindings_from_being_renamed(i.binding, symbols)
            }
        }
        &js_ast::BObject as b => {
            for p in b.properties {
                prevent_bindings_from_being_renamed(p.value, symbols)
            }
        }
        _ => {
            panic(fmt::sprintf("Unexpected binding of type %T", binding.data))
        }
    }
}

// Marking a symbol as unbound prevents it from being renamed or minified.
// This is only used when a module is compiled independently. We use a very
// different way of handling exports and renaming/minifying when bundling.
function (c: &LinkerContext).prevent_exports_from_being_renamed(source_index: uint32) {
    let (repr, ok) = try_as<&graph::JSRepr>(c.graph.files[source_index].input_file.repr)
    if not ok {
        return
    }
    let mutable has_import_or_export = false
    for part in repr.ast.parts {
        for stmt in part.stmts {
            when stmt.data is {
                &js_ast::SImport as s => {
                    if repr.ast.import_records[s.import_record_index].source_index.is_valid() {
                        continue
                    }
                    has_import_or_export = true
                }
                &js_ast::SLocal as s => {
                    if s.is_export {
                        for decl in s.decls {
                            prevent_bindings_from_being_renamed(decl.binding, c.graph.symbols)
                        }
                        has_import_or_export = true
                    }
                }
                &js_ast::SFunction as s => {
                    if s.is_export {
                        c.graph.symbols.get(s.fn.name.ref).kind = js_ast::SYMBOL_UNBOUND
                        has_import_or_export = true
                    }
                }
                &js_ast::SClass as s => {
                    if s.is_export {
                        c.graph.symbols.get(s.class.name.ref).kind = js_ast::SYMBOL_UNBOUND
                        has_import_or_export = true
                    }
                }
                &js_ast::SExportClause | &js_ast::SExportDefault | &js_ast::SExportStar => {
                    has_import_or_export = true
                }
                &js_ast::SExportFrom => {
                    has_import_or_export = true
                }
            }
        }
    }
    if not has_import_or_export {
        for (_, member) in repr.ast.module_scope.members {
            c.graph.symbols.get(member.ref).flags |= js_ast::MUST_NOT_BE_RENAMED
        }
    }
}

struct CompileResultForSourceMap {
    source_map_chunk: sourcemap::Chunk,
    generated_offset: sourcemap::LineColumnOffset,
    source_index: uint32,
}

function (c: &LinkerContext).generate_source_map_for_chunk(results: [CompileResultForSourceMap], chunk_abs_dir: string, data_for_source_maps: [bundler::DataForSourceMap], can_have_shifts: boolean) -> sourcemap::SourceMapPieces {
    let mutable pieces: sourcemap::SourceMapPieces = sourcemap::SourceMapPieces {}
    _ = pieces
    let j = helpers::Joiner {}
    j.add_string("{\n  \"version\": 3")
    let mutable source_index_to_sources_index = ({uint32: integer})::new()
    struct Item {
        path: logger::Path,
        pretty_path: string,
        quoted_contents: [byte],
    }
    let mutable items = ([Item])::with_capacity(results.length())
    let mutable next_sources_index = 0
    for result in results {
        {
            let (_, ok) = source_index_to_sources_index[result.source_index]
            if ok {
                continue
            }
        }
        source_index_to_sources_index[result.source_index] = next_sources_index
        let file = &c.graph.files[result.source_index]
        if file.input_file.input_source_map == nil {
            let mutable quoted_contents: [byte] = nil
            if not c.options.exclude_sources_content {
                quoted_contents = data_for_source_maps[result.source_index].quoted_contents[0]
            }
            items = items.appending(Item { path: file.input_file.source.key_path, pretty_path: file.input_file.source.pretty_path, quoted_contents: quoted_contents })
            next_sources_index += 1
            continue
        }
        let sm = file.input_file.input_source_map
        for (i, source) in sm.sources {
            let mutable path_1 = logger::Path { namespace: file.input_file.source.key_path.namespace, text: source }
            if path_1.namespace == "file" {
                path_1.text = c.fs.join(c.fs.dir(file.input_file.source.key_path.text), source)
            }
            let mutable quoted_contents_1: [byte] = nil
            if not c.options.exclude_sources_content {
                quoted_contents_1 = data_for_source_maps[result.source_index].quoted_contents[i]
            }
            items = items.appending(Item { path: path_1, pretty_path: source, quoted_contents: quoted_contents_1 })
        }
        next_sources_index += sm.sources.length()
    }
    j.add_string(",\n  \"sources\": [")
    for (i_1, item) in items {
        if i_1 != 0 {
            j.add_string(", ")
        }
        if item.path.namespace == "file" {
            {
                let (rel_path, ok_1) = c.fs.rel(chunk_abs_dir, item.path.text)
                if ok_1 {
                    item.pretty_path = strings::replace_all(rel_path, "\\", "/")
                }
            }
        }
        j.add_bytes(helpers::quote_for_json(item.pretty_path, c.options.ascii_only))
    }
    j.add_string("]")
    if c.options.source_root != "" {
        j.add_string(",\n  \"sourceRoot\": ")
        j.add_bytes(helpers::quote_for_json(c.options.source_root, c.options.ascii_only))
    }
    if not c.options.exclude_sources_content {
        j.add_string(",\n  \"sourcesContent\": [")
        for (i_2, item_1) in items {
            if i_2 != 0 {
                j.add_string(", ")
            }
            j.add_bytes(item_1.quoted_contents)
        }
        j.add_string("]")
    }
    j.add_string(",\n  \"mappings\": \"")
    let mappings_start = j.length()
    let mutable prev_end_state = sourcemap::SourceMapState {}
    let mutable prev_column_offset = 0
    let mutable total_quoted_name_len = 0
    for result_1 in results {
        let chunk = result_1.source_map_chunk
        let offset = result_1.generated_offset
        let sources_index = source_index_to_sources_index[result_1.source_index]
        if chunk.should_ignore {
            panic("Internal error")
        }
        let mutable start_state = sourcemap::SourceMapState { source_index: sources_index, generated_line: offset.lines, generated_column: offset.columns, original_name: total_quoted_name_len }
        if offset.lines == 0 {
            start_state.generated_column += prev_column_offset
        }
        sourcemap::append_source_map_chunk(&j, prev_end_state, start_state, chunk.buffer)
        let prev_original_name = prev_end_state.original_name
        prev_end_state = chunk.end_state
        prev_end_state.source_index += sources_index
        if chunk.buffer.first_name_offset.is_valid() {
            prev_end_state.original_name += total_quoted_name_len
        } else {
            prev_end_state.original_name = prev_original_name
        }
        prev_column_offset = chunk.final_generated_column
        total_quoted_name_len += chunk.quoted_names.length()
        if prev_end_state.generated_line == 0 {
            prev_end_state.generated_column += start_state.generated_column
            prev_column_offset += start_state.generated_column
        }
    }
    let mappings_end = j.length()
    let mutable is_first_name = true
    j.add_string("\",\n  \"names\": [")
    for result_2 in results {
        for quoted_name in result_2.source_map_chunk.quoted_names {
            if is_first_name {
                is_first_name = false
            } else {
                j.add_string(", ")
            }
            j.add_bytes(quoted_name)
        }
    }
    j.add_string("]")
    j.add_string("\n}\n")
    let bytes_1 = j.done()
    if not can_have_shifts {
        pieces.prefix = bytes_1
    } else {
        pieces.prefix = bytes_1[..<mappings_start]
        pieces.mappings = bytes_1[mappings_start..<mappings_end]
        pieces.suffix = bytes_1[mappings_end..]
    }
    return pieces
}

// Recover from a panic by logging it as an internal error instead of crashing
function (c: &LinkerContext).recover_internal_error(wait_group: &sync::WaitGroup, source_index: uint32) {
    {
        let r = recover()
        if r != nil {
            let mutable text = fmt::sprintf("panic: %v", r)
            if source_index != runtime::SOURCE_INDEX {
                text = fmt::sprintf("%s (while printing %q)", text, c.graph.files[source_index].input_file.source.pretty_path)
            }
            c.log.add_error_with_notes(nil, logger::Range {}, text, ([logger::MsgData]) { logger::MsgData { text: helpers::pretty_printed_stack() } })
            wait_group.done()
        }
    }
}

function join_with_public_path(mutable public_path: string, mutable rel_path: string) -> string {
    if strings::has_prefix(rel_path, "./") {
        rel_path = rel_path[2..]
        loop {
            if strings::has_prefix(rel_path, "/") {
                rel_path = rel_path[1..]
            } else if strings::has_prefix(rel_path, "./") {
                rel_path = rel_path[2..]
            } else {
                break
            }
        }
    }
    if public_path == "" {
        public_path = "."
    }
    let mutable slash = "/"
    if strings::has_suffix(public_path, "/") {
        slash = ""
    }
    return fmt::sprintf("%s%s%s", public_path, slash, rel_path)
}
