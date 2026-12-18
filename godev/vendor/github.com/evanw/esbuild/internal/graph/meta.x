module graph

import "github.com/evanw/esbuild/internal/ast"
import "github.com/evanw/esbuild/internal/js_ast"
import "github.com/evanw/esbuild/internal/logger"

export type WrapKind = uint8

export const WRAP_NONE: WrapKind = 0
// The module will be bundled CommonJS-style like this:
//
//   // foo.ts
//   let require_foo = __commonJS((exports, module) => {
//     exports.foo = 123;
//   });
//
//   // bar.ts
//   let foo = flag ? require_foo() : null;
//
export const WRAP_CJS: WrapKind = 1
// The module will be bundled ESM-style like this:
//
//   // foo.ts
//   var foo, foo_exports = {};
//   __export(foo_exports, {
//     foo: () => foo
//   });
//   let init_foo = __esm(() => {
//     foo = 123;
//   });
//
//   // bar.ts
//   let foo = flag ? (init_foo(), __toCommonJS(foo_exports)) : null;
//
export const WRAP_ESM: WrapKind = 2

// This contains linker-specific metadata corresponding to a "file" struct
// from the initial scan phase of the bundler. It's separated out because it's
// conceptually only used for a single linking operation and because multiple
// linking operations may be happening in parallel with different metadata for
// the same file.
export struct JSReprMeta {
    export is_probably_type_script_type: {js_ast::Ref: boolean} `json:"IsProbablyTypeScriptType" xml:"IsProbablyTypeScriptType,xdefault"`,
    export imports_to_bind: {js_ast::Ref: ImportData} `json:"ImportsToBind" xml:"ImportsToBind,xdefault"`,
    export resolved_exports: {string: ExportData} `json:"ResolvedExports" xml:"ResolvedExports,xdefault"`,
    export resolved_export_star: &ExportData `json:"ResolvedExportStar" xml:"ResolvedExportStar,xdefault"`,
    export sorted_and_filtered_export_aliases: [string] `json:"SortedAndFilteredExportAliases" xml:"SortedAndFilteredExportAliases,xdefault"`,
    export top_level_symbol_to_parts_overlay: {js_ast::Ref: [uint32]} `json:"TopLevelSymbolToPartsOverlay" xml:"TopLevelSymbolToPartsOverlay,xdefault"`,
    export cjs_export_copies: [js_ast::Ref] `json:"CJSExportCopies" xml:"CJSExportCopies,xdefault"`,
    export wrapper_part_index: ast::Index32 `json:"WrapperPartIndex" xml:"WrapperPartIndex,xdefault"`,
    export entry_point_part_index: ast::Index32 `json:"EntryPointPartIndex" xml:"EntryPointPartIndex,xdefault"`,
    export is_async_or_has_async_dependency: boolean `json:"IsAsyncOrHasAsyncDependency" xml:"IsAsyncOrHasAsyncDependency,xdefault"`,
    export wrap: WrapKind `json:"Wrap" xml:"Wrap,xdefault"`,
    export needs_exports_variable: boolean `json:"NeedsExportsVariable" xml:"NeedsExportsVariable,xdefault"`,
    export force_include_exports_for_entry_point: boolean `json:"ForceIncludeExportsForEntryPoint" xml:"ForceIncludeExportsForEntryPoint,xdefault"`,
    export needs_export_symbol_from_runtime: boolean `json:"NeedsExportSymbolFromRuntime" xml:"NeedsExportSymbolFromRuntime,xdefault"`,
    export did_wrap_dependencies: boolean `json:"DidWrapDependencies" xml:"DidWrapDependencies,xdefault"`,
}

export struct ImportData {
    export re_exports: [js_ast::Dependency] `json:"ReExports" xml:"ReExports,xdefault"`,
    export name_loc: logger::Loc `json:"NameLoc" xml:"NameLoc,xdefault"`,
    export ref: js_ast::Ref `json:"Ref" xml:"Ref,xdefault"`,
    export source_index: uint32 `json:"SourceIndex" xml:"SourceIndex,xdefault"`,
}

export struct ExportData {
    export potentially_ambiguous_export_star_refs: [ImportData] `json:"PotentiallyAmbiguousExportStarRefs" xml:"PotentiallyAmbiguousExportStarRefs,xdefault"`,
    export ref: js_ast::Ref `json:"Ref" xml:"Ref,xdefault"`,
    export name_loc: logger::Loc `json:"NameLoc" xml:"NameLoc,xdefault"`,
    export source_index: uint32 `json:"SourceIndex" xml:"SourceIndex,xdefault"`,
}
