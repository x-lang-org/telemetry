module cache

import sync
import "github.com/evanw/esbuild/internal/logger"
import "github.com/evanw/esbuild/internal/runtime"

// This is a cache of the parsed contents of a set of files. The idea is to be
// able to reuse the results of parsing between builds and make subsequent
// builds faster by avoiding redundant parsing work. This only works if:
//
//   - The AST information in the cache must be considered immutable. There is
//     no way to enforce this in Go, but please be disciplined about this. The
//     ASTs are shared in between builds. Any information that must be mutated
//     in the AST during a build must be done on a shallow clone of the data if
//     the mutation happens after parsing (i.e. a clone that clones everything
//     that will be mutated and shares only the parts that won't be mutated).
//
//   - The information in the cache must not depend at all on the contents of
//     any file other than the file being cached. Invalidating an entry in the
//     cache does not also invalidate any entries that depend on that file, so
//     caching information that depends on other files can result in incorrect
//     results due to reusing stale data. For example, do not "bake in" some
//     value imported from another file.
//
//   - Cached ASTs must only be reused if the parsing options are identical
//     between builds. For example, it would be bad if the AST parser depended
//     on options inherited from a nearby "package.json" file but those options
//     were not part of the cache key. Then the cached AST could incorrectly be
//     reused even if the contents of that "package.json" file have changed.
export struct CacheSet {
    export fs_cache: FSCache `json:"FSCache" xml:"FSCache,xdefault"`,
    export css_cache: CSSCache `json:"CSSCache" xml:"CSSCache,xdefault"`,
    export json_cache: JSONCache `json:"JSONCache" xml:"JSONCache,xdefault"`,
    export js_cache: JSCache `json:"JSCache" xml:"JSCache,xdefault"`,
    export source_index_cache: SourceIndexCache `json:"SourceIndexCache" xml:"SourceIndexCache,xdefault"`,
}

export function make_cache_set() -> &CacheSet {
    return &CacheSet { source_index_cache: SourceIndexCache { entries: ({SourceIndexKey: uint32})::new(), next_source_index: runtime::SOURCE_INDEX + 1 }, fs_cache: FSCache { entries: ({string: &FsEntry})::new() }, css_cache: CSSCache { entries: ({logger::Path: &CssCacheEntry})::new() }, json_cache: JSONCache { entries: ({logger::Path: &JsonCacheEntry})::new() }, js_cache: JSCache { entries: ({logger::Path: &JsCacheEntry})::new() } }
}

export struct SourceIndexCache {
    entries: {SourceIndexKey: uint32},
    mutex: sync::Mutex,
    next_source_index: uint32,
}

export type SourceIndexKind = uint8

export const SOURCE_INDEX_NORMAL: SourceIndexKind = 0
export const SOURCE_INDEX_JS_STUB_FOR_CSS: SourceIndexKind = 1

struct SourceIndexKey {
    path: logger::Path,
    kind: SourceIndexKind,
}

export function (c: &SourceIndexCache).len_hint() -> uint32 {
    c.mutex.lock()
    defer c.mutex.unlock()
    const SOME_EXTRA_ROOM = 16
    return c.next_source_index + SOME_EXTRA_ROOM
}

export function (mutable c: &SourceIndexCache).get(path: logger::Path, kind: SourceIndexKind) -> uint32 {
    let key = SourceIndexKey { path: path, kind: kind }
    c.mutex.lock()
    defer c.mutex.unlock()
    {
        let (source_index, ok) = c.entries[key]
        if ok {
            return source_index
        }
    }
    let source_index_1 = c.next_source_index
    c.next_source_index += 1
    c.entries[key] = source_index_1
    return source_index_1
}
