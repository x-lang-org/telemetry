module fs

import errors
import os
import sort
import strings
import sync
import syscall

export type EntryKind = uint8

export const DIR_ENTRY: EntryKind = 1
export const FILE_ENTRY: EntryKind = 2

export struct Entry {
    symlink_field: string,
    dir: string,
    base: string,
    mutex: sync::Mutex,
    kind_field: EntryKind,
    need_stat: boolean,
}

export function (mutable e: &Entry).kind(fs: FS) -> EntryKind {
    e.mutex.lock()
    defer e.mutex.unlock()
    if e.need_stat {
        e.need_stat = false
        (e.symlink_field, e.kind_field) = fs.kind_1(e.dir, e.base)
    }
    return e.kind_field
}

export function (mutable e: &Entry).symlink(fs: FS) -> string {
    e.mutex.lock()
    defer e.mutex.unlock()
    if e.need_stat {
        e.need_stat = false
        (e.symlink_field, e.kind_field) = fs.kind_1(e.dir, e.base)
    }
    return e.symlink_field
}

struct AccessedEntries {
    was_present: {string: boolean},
    all_entries: [string],
    mutex: sync::Mutex,
}

export struct DirEntries {
    data: {string: &Entry},
    accessed_entries: &AccessedEntries,
    dir: string,
}

export function make_empty_dir_entries(dir: string) -> DirEntries {
    return DirEntries { dir: dir, data: ({string: &Entry})::new() }
}

export struct DifferentCase {
    export dir: string `json:"Dir" xml:"Dir,xdefault"`,
    export query: string `json:"Query" xml:"Query,xdefault"`,
    export actual: string `json:"Actual" xml:"Actual,xdefault"`,
}

export function (entries: DirEntries).get(query: string) -> (&Entry, &DifferentCase) {
    if entries.data != nil {
        let key = strings::to_lower(query)
        let entry = entries.data[key]
        {
            let mutable accessed = entries.accessed_entries
            if accessed != nil {
                accessed.mutex.lock()
                accessed.was_present[key] = entry != nil
                accessed.mutex.unlock()
            }
        }
        if entry != nil {
            if entry.base != query {
                return (entry, &DifferentCase { dir: entries.dir, query: query, actual: entry.base })
            }
            return (entry, nil)
        }
    }
    return (nil, nil)
}

// This function lets you "peek" at the number of entries without watch mode
// considering the number of entries as having been observed. This is used when
// generating debug log messages to log the number of entries without causing
// watch mode to rebuild when the number of entries has been changed.
export function (entries: DirEntries).peek_entry_count() -> integer {
    if entries.data != nil {
        return entries.data.length()
    }
    return 0
}

export function (mutable entries: DirEntries).sorted_keys() -> [string] {
    let mutable keys: [string] = nil
    _ = keys
    if entries.data != nil {
        keys = ([string])::with_capacity(entries.data.length())
        for (_, entry) in entries.data {
            keys = keys.appending(entry.base)
        }
        sort::strings(keys)
        if entries.accessed_entries != nil {
            entries.accessed_entries.mutex.lock()
            entries.accessed_entries.all_entries = keys
            entries.accessed_entries.mutex.unlock()
        }
        return keys
    }
    return keys
}

export interface OpenedFile {
    function len() -> integer
    function read(start: integer, end: integer) -> ([byte], Error)
    function close() -> Error
}

export struct InMemoryOpenedFile {
    export contents: [byte] `json:"Contents" xml:"Contents,xdefault"`,
}

export function (f: &InMemoryOpenedFile).len() -> integer {
    return f.contents.length()
}

export function (f: &InMemoryOpenedFile).read(start: integer, end: integer) -> ([byte], Error) {
    return ((f.contents[start..<end] as [byte]), nil)
}

export function (f: &InMemoryOpenedFile).close() -> Error {
    return nil
}

export interface FS {
    function read_directory(path: string) -> (DirEntries, Error, Error)
    function read_file(path: string) -> (string, Error, Error)
    function open_file(path: string) -> (OpenedFile, Error, Error)
    function mod_key(path: string) -> (ModKey, Error)
    function is_abs(path: string) -> boolean
    function abs(path: string) -> (string, boolean)
    function dir(path: string) -> string
    function base(path: string) -> string
    function ext(path: string) -> string
    function join(parts: [string]...) -> string
    function cwd() -> string
    function rel(base: string, target: string) -> (string, boolean)
    private function kind_1(dir: string, base: string) -> (string, EntryKind)
    function watch_data() -> WatchData
}

export struct WatchData {
    export paths: {string: () -> string} `json:"Paths" xml:"Paths,xdefault"`,
}

export struct ModKey {
    inode: uint64,
    size: int64,
    mtime_sec: int64,
    mtime_nsec: int64,
    mode: uint32,
    uid: uint32,
}

// Some file systems have a time resolution of only a few seconds. If a mtime
// value is too new, we won't be able to tell if it has been recently modified
// or not. So we only use mtimes for comparison if they are sufficiently old.
// Apparently the FAT file system has a resolution of two seconds according to
// this article: https://en.wikipedia.org/wiki/Stat_(system_call).
const MOD_KEY_SAFETY_GAP = 3

let mod_key_unusable = errors::new("The modification key is unusable")

// Limit the number of files open simultaneously to avoid ulimit issues
let mutable file_open_limit = Channel<boolean>::new(32)

export function before_file_open() {
    file_open_limit.send(false)
}

export function after_file_close() {
    file_open_limit.receive()
}

// This is a fork of "os.MkdirAll" to work around bugs with the WebAssembly
// build target. More information here: https://github.com/golang/go/issues/43768.
export function mkdir_all(fs: FS, path: string, perm: os::FileMode) -> Error {
    return mkdir_all_1(fs, fs.join(path), perm)
}

function mkdir_all_1(fs: FS, path: string, perm: os::FileMode) -> Error {
    {
        let (dir, err) = os::stat(path)
        if err == nil {
            if dir.is_dir() {
                return nil
            }
            return (function() -> &os::PathError { let mutable v = os::PathError { op: "mkdir", path: path, err: syscall::ENOTDIR }; return &v })()
        }
    }
    {
        let parent = fs.dir(path)
        if parent != path {
            {
                let err_1 = mkdir_all_1(fs, parent, perm)
                if err_1 != nil {
                    return err_1
                }
            }
        }
    }
    {
        let err_2 = os::mkdir(path, perm)
        if err_2 != nil {
            let (dir_1, err1) = os::lstat(path)
            if (err1 == nil) and dir_1.is_dir() {
                return nil
            }
            return err_2
        }
    }
    return nil
}
