module graph

import "github.com/evanw/esbuild/internal/ast"
import "github.com/evanw/esbuild/internal/config"
import "github.com/evanw/esbuild/internal/css_ast"
import "github.com/evanw/esbuild/internal/js_ast"
import "github.com/evanw/esbuild/internal/logger"
import "github.com/evanw/esbuild/internal/resolver"
import "github.com/evanw/esbuild/internal/sourcemap"

export struct InputFile {
    export repr: InputFileRepr `json:"Repr" xml:"Repr,xdefault"`,
    export input_source_map: &sourcemap::SourceMap `json:"InputSourceMap" xml:"InputSourceMap,xdefault"`,
    export additional_files: [OutputFile] `json:"AdditionalFiles" xml:"AdditionalFiles,xdefault"`,
    export unique_key_for_additional_file: string `json:"UniqueKeyForAdditionalFile" xml:"UniqueKeyForAdditionalFile,xdefault"`,
    export side_effects: SideEffects `json:"SideEffects" xml:"SideEffects,xdefault"`,
    export source: logger::Source `json:"Source" xml:"Source,xdefault"`,
    export loader: config::Loader `json:"Loader" xml:"Loader,xdefault"`,
}

export struct OutputFile {
    export json_metadata_chunk: string `json:"JSONMetadataChunk" xml:"JSONMetadataChunk,xdefault"`,
    export abs_path: string `json:"AbsPath" xml:"AbsPath,xdefault"`,
    export contents: [byte] `json:"Contents" xml:"Contents,xdefault"`,
    export is_executable: boolean `json:"IsExecutable" xml:"IsExecutable,xdefault"`,
}

export struct SideEffects {
    export data: &resolver::SideEffectsData `json:"Data" xml:"Data,xdefault"`,
    export kind: SideEffectsKind `json:"Kind" xml:"Kind,xdefault"`,
}

export type SideEffectsKind = uint8

// The default value conservatively considers all files to have side effects.
export const HAS_SIDE_EFFECTS: SideEffectsKind = 0
// This file was listed as not having side effects by a "package.json"
// file in one of our containing directories with a "sideEffects" field.
export const NO_SIDE_EFFECTS_PACKAGE_JSON: SideEffectsKind = 1
// This file is considered to have no side effects because the AST was empty
// after parsing finished. This should be the case for ".d.ts" files.
export const NO_SIDE_EFFECTS_EMPTY_AST: SideEffectsKind = 2
// This file was loaded using a data-oriented loader (e.g. "text") that is
// known to not have side effects.
export const NO_SIDE_EFFECTS_PURE_DATA: SideEffectsKind = 3
// Same as above but it came from a plugin. We don't want to warn about
// unused imports to these files since running the plugin is a side effect.
// Removing the import would not call the plugin which is observable.
export const NO_SIDE_EFFECTS_PURE_DATA_FROM_PLUGIN: SideEffectsKind = 4

export interface InputFileRepr {
    function import_records() -> &[ast::ImportRecord]
}

export struct JSRepr {
    export meta: JSReprMeta `json:"Meta" xml:"Meta,xdefault"`,
    export ast: js_ast::AST `json:"AST" xml:"AST,xdefault"`,
    export css_source_index: ast::Index32 `json:"CSSSourceIndex" xml:"CSSSourceIndex,xdefault"`,
}

export function (repr: &JSRepr).import_records() -> &[ast::ImportRecord] {
    return &repr.ast.import_records
}

export function (repr: &JSRepr).top_level_symbol_to_parts(ref: js_ast::Ref) -> [uint32] {
    {
        let (parts, ok) = repr.meta.top_level_symbol_to_parts_overlay[ref]
        if ok {
            return parts
        }
    }
    return repr.ast.top_level_symbol_to_parts_from_parser[ref]
}

export struct CSSRepr {
    export ast: css_ast::AST `json:"AST" xml:"AST,xdefault"`,
    export js_source_index: ast::Index32 `json:"JSSourceIndex" xml:"JSSourceIndex,xdefault"`,
}

export function (repr: &CSSRepr).import_records() -> &[ast::ImportRecord] {
    return &repr.ast.import_records
}

export struct CopyRepr {
    export url_for_code: string `json:"URLForCode" xml:"URLForCode,xdefault"`,
}

export function (repr: &CopyRepr).import_records() -> &[ast::ImportRecord] {
    return nil
}
