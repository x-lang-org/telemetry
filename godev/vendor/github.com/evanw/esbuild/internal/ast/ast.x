module ast

import "github.com/evanw/esbuild/internal/helpers"
import "github.com/evanw/esbuild/internal/logger"

export type ImportKind = uint8

// An entry point provided by the user
export const IMPORT_ENTRY_POINT: ImportKind = 0
// An ES6 import or re-export statement
export const IMPORT_STMT: ImportKind = 1
// A call to "require()"
export const IMPORT_REQUIRE: ImportKind = 2
// An "import()" expression with a string argument
export const IMPORT_DYNAMIC: ImportKind = 3
// A call to "require.resolve()"
export const IMPORT_REQUIRE_RESOLVE: ImportKind = 4
// A CSS "@import" rule
export const IMPORT_AT: ImportKind = 5
// A CSS "@import" rule with import conditions
export const IMPORT_AT_CONDITIONAL: ImportKind = 6
// A CSS "url(...)" token
export const IMPORT_URL: ImportKind = 7

export function (kind: ImportKind).string_for_metafile() -> string {
    when kind is {
        IMPORT_STMT => {
            return "import-statement"
        }
        IMPORT_REQUIRE => {
            return "require-call"
        }
        IMPORT_DYNAMIC => {
            return "dynamic-import"
        }
        IMPORT_REQUIRE_RESOLVE => {
            return "require-resolve"
        }
        IMPORT_AT | IMPORT_AT_CONDITIONAL => {
            return "import-rule"
        }
        IMPORT_URL => {
            return "url-token"
        }
        IMPORT_ENTRY_POINT => {
            return "entry-point"
        }
        _ => {
            panic("Internal error")
        }
    }
}

export function (kind: ImportKind).is_from_css() -> boolean {
    return (kind == IMPORT_AT) or (kind == IMPORT_URL)
}

export type ImportRecordFlags = uint16

// Sometimes the parser creates an import record and decides it isn't needed.
// For example, TypeScript code may have import statements that later turn
// out to be type-only imports after analyzing the whole file.
export const IS_UNUSED: ImportRecordFlags = 1 << 0
// If this is true, the import contains syntax like "* as ns". This is used
// to determine whether modules that have no exports need to be wrapped in a
// CommonJS wrapper or not.
export const CONTAINS_IMPORT_STAR: ImportRecordFlags = 1 << 1
// If this is true, the import contains an import for the alias "default",
// either via the "import x from" or "import {default as x} from" syntax.
export const CONTAINS_DEFAULT_ALIAS: ImportRecordFlags = 1 << 2
// If this is true, the import contains an import for the alias "__esModule",
// via the "import {__esModule} from" syntax.
export const CONTAINS_ES_MODULE_ALIAS: ImportRecordFlags = 1 << 3
// If true, this "export * from 'path'" statement is evaluated at run-time by
// calling the "__reExport()" helper function
export const CALLS_RUN_TIME_RE_EXPORT_FN: ImportRecordFlags = 1 << 4
// Tell the printer to wrap this call to "require()" in "__toESM(...)"
export const WRAP_WITH_TO_ESM: ImportRecordFlags = 1 << 5
// Tell the printer to wrap this ESM exports object in "__toCJS(...)"
export const WRAP_WITH_TO_CJS: ImportRecordFlags = 1 << 6
// Tell the printer to use the runtime "__require()" instead of "require()"
export const CALL_RUNTIME_REQUIRE: ImportRecordFlags = 1 << 7
// True for the following cases:
//
//   try { require('x') } catch { handle }
//   try { await import('x') } catch { handle }
//   try { require.resolve('x') } catch { handle }
//   import('x').catch(handle)
//   import('x').then(_, handle)
//
// In these cases we shouldn't generate an error if the path could not be
// resolved.
export const HANDLES_IMPORT_ERRORS: ImportRecordFlags = 1 << 8
// If true, this was originally written as a bare "import 'file'" statement
export const WAS_ORIGINALLY_BARE_IMPORT: ImportRecordFlags = 1 << 9
// If true, this import can be removed if it's unused
export const IS_EXTERNAL_WITHOUT_SIDE_EFFECTS: ImportRecordFlags = 1 << 10
// If true, "assert { type: 'json' }" was present
export const ASSERT_TYPE_JSON: ImportRecordFlags = 1 << 11
// If true, do not generate "external": true in the metafile
export const SHOULD_NOT_BE_EXTERNAL_IN_METAFILE: ImportRecordFlags = 1 << 12
// CSS "@import" of an empty file should be removed
export const WAS_LOADED_WITH_EMPTY_LOADER: ImportRecordFlags = 1 << 13

export function (flags: ImportRecordFlags).has(flag: ImportRecordFlags) -> boolean {
    return (flags & flag) != 0
}

export struct ImportRecord {
    export assertions: &ImportAssertions `json:"Assertions" xml:"Assertions,xdefault"`,
    export path: logger::Path `json:"Path" xml:"Path,xdefault"`,
    export range: logger::Range `json:"Range" xml:"Range,xdefault"`,
    export error_handler_loc: logger::Loc `json:"ErrorHandlerLoc" xml:"ErrorHandlerLoc,xdefault"`,
    export source_index: Index32 `json:"SourceIndex" xml:"SourceIndex,xdefault"`,
    export copy_source_index: Index32 `json:"CopySourceIndex" xml:"CopySourceIndex,xdefault"`,
    export flags: ImportRecordFlags `json:"Flags" xml:"Flags,xdefault"`,
    export kind: ImportKind `json:"Kind" xml:"Kind,xdefault"`,
}

export struct ImportAssertions {
    export entries: [AssertEntry] `json:"Entries" xml:"Entries,xdefault"`,
    export assert_loc: logger::Loc `json:"AssertLoc" xml:"AssertLoc,xdefault"`,
    export inner_open_brace_loc: logger::Loc `json:"InnerOpenBraceLoc" xml:"InnerOpenBraceLoc,xdefault"`,
    export inner_close_brace_loc: logger::Loc `json:"InnerCloseBraceLoc" xml:"InnerCloseBraceLoc,xdefault"`,
    export outer_open_brace_loc: logger::Loc `json:"OuterOpenBraceLoc" xml:"OuterOpenBraceLoc,xdefault"`,
    export outer_close_brace_loc: logger::Loc `json:"OuterCloseBraceLoc" xml:"OuterCloseBraceLoc,xdefault"`,
}

export struct AssertEntry {
    export key: [uint16] `json:"Key" xml:"Key,xdefault"`,
    export value: [uint16] `json:"Value" xml:"Value,xdefault"`,
    export key_loc: logger::Loc `json:"KeyLoc" xml:"KeyLoc,xdefault"`,
    export value_loc: logger::Loc `json:"ValueLoc" xml:"ValueLoc,xdefault"`,
    export prefer_quoted_key: boolean `json:"PreferQuotedKey" xml:"PreferQuotedKey,xdefault"`,
}

export function find_assertion(assertions: [AssertEntry], name: string) -> &AssertEntry {
    for assertion in assertions {
        if helpers::utf16_equals_string(assertion.key, name) {
            return &assertion
        }
    }
    return nil
}

// This stores a 32-bit index where the zero value is an invalid index. This is
// a better alternative to storing the index as a pointer since that has the
// same properties but takes up more space and costs an extra pointer traversal.
export struct Index32 {
    flipped_bits: uint32,
}

export function make_index32(index: uint32) -> Index32 {
    return Index32 { flipped_bits: ~index }
}

export function (i: Index32).is_valid() -> boolean {
    return i.flipped_bits != 0
}

export function (i: Index32).get_index() -> uint32 {
    return ~i.flipped_bits
}
