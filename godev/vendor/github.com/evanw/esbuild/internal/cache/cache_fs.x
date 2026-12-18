module cache

import sync
import "github.com/evanw/esbuild/internal/fs"

export struct FSCache {
    entries: {string: &FsEntry},
    mutex: sync::Mutex,
}

struct FsEntry {
    contents: string,
    mod_key: fs::ModKey,
    is_mod_key_usable: boolean,
}

export function (mutable c: &FSCache).read_file(fs_1: fs::FS, path: string) -> (string, Error, Error) {
    let mutable contents: string = ""
    let mutable canonical_error: Error = nil
    let mutable original_error: Error = nil
    function() {
        let entry = function() -> &FsEntry {
            c.mutex.lock()
            defer c.mutex.unlock()
            return c.entries[path]
        }()
        let (mod_key, mod_key_err) = fs_1.mod_key(path)
        if (entry != nil) and entry.is_mod_key_usable and (mod_key_err == nil) and (entry.mod_key == mod_key) {
            (contents, canonical_error, original_error) = (entry.contents, nil, nil)
            return
        }
        let (_tmp, err, _tmp_1) = fs_1.read_file(path)
        contents = _tmp
        original_error = _tmp_1
        if err != nil {
            (contents, canonical_error, original_error) = ("", err, original_error)
            return
        }
        c.mutex.lock()
        defer c.mutex.unlock()
        c.entries[path] = &FsEntry { contents: contents, mod_key: mod_key, is_mod_key_usable: mod_key_err == nil }
        (contents, canonical_error, original_error) = (contents, nil, nil)
        return
    }()
    return (contents, canonical_error, original_error)
}
