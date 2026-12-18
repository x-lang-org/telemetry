module fs

import errors
import path
import strings
import syscall

export type MockKind = uint8

export const MOCK_UNIX: MockKind = 0
export const MOCK_WINDOWS: MockKind = 1

struct MockFS {
    dirs: {string: DirEntries},
    files: {string: string},
    abs_working_dir: string,
    export kind: MockKind `json:"Kind" xml:"Kind,xdefault"`,
}

export function mock_fs(input: {string: string}, kind: MockKind, abs_working_dir: string) -> FS {
    let mutable dirs = ({string: DirEntries})::new()
    let mutable files = ({string: string})::new()
    for (k, v) in input {
        let mutable key = k
        if kind == MOCK_WINDOWS {
            key = "C:" + strings::replace_all(key, "/", "\\")
        }
        files[key] = v
        let original = k
        loop {
            let k_dir = path::dir(k)
            let mutable key_1 = k_dir
            if kind == MOCK_WINDOWS {
                key_1 = "C:" + strings::replace_all(key_1, "/", "\\")
            }
            let (mutable dir, ok) = dirs[key_1]
            if not ok {
                dir = DirEntries { dir: key_1, data: ({string: &Entry})::new() }
                dirs[key_1] = dir
            }
            if k_dir == k {
                break
            }
            let base = path::base(k)
            if k == original {
                dir.data[strings::to_lower(base)] = &Entry { kind_field: FILE_ENTRY, base: base }
            } else {
                dir.data[strings::to_lower(base)] = &Entry { kind_field: DIR_ENTRY, base: base }
            }
            k = k_dir
        }
    }
    return &MockFS { dirs: dirs, files: files, abs_working_dir: abs_working_dir, kind: kind }
}

export function (fs: &MockFS).read_directory(mutable path_1: string) -> (DirEntries, Error, Error) {
    if fs.kind == MOCK_WINDOWS {
        path_1 = strings::replace_all(path_1, "/", "\\")
    }
    {
        let (dir, ok) = fs.dirs[path_1]
        if ok {
            return (dir, nil, nil)
        }
    }
    return (DirEntries {}, syscall::ENOENT, syscall::ENOENT)
}

export function (fs: &MockFS).read_file(mutable path_1: string) -> (string, Error, Error) {
    if fs.kind == MOCK_WINDOWS {
        path_1 = strings::replace_all(path_1, "/", "\\")
    }
    {
        let (contents, ok) = fs.files[path_1]
        if ok {
            return (contents, nil, nil)
        }
    }
    return ("", syscall::ENOENT, syscall::ENOENT)
}

export function (fs: &MockFS).open_file(mutable path_1: string) -> (OpenedFile, Error, Error) {
    if fs.kind == MOCK_WINDOWS {
        path_1 = strings::replace_all(path_1, "/", "\\")
    }
    {
        let (contents, ok) = fs.files[path_1]
        if ok {
            return (&InMemoryOpenedFile { contents: (contents as [byte]) }, nil, nil)
        }
    }
    return (nil, syscall::ENOENT, syscall::ENOENT)
}

export function (fs: &MockFS).mod_key(path_1: string) -> (ModKey, Error) {
    return (ModKey {}, errors::new("This is not available during tests"))
}

function win2unix(mutable p: string) -> string {
    if strings::has_prefix(p, "C:\\") {
        p = p[2..]
    }
    p = strings::replace_all(p, "\\", "/")
    return p
}

function unix2win(mutable p: string) -> string {
    p = strings::replace_all(p, "/", "\\")
    if strings::has_prefix(p, "\\") {
        p = "C:" + p
    }
    return p
}

export function (fs: &MockFS).is_abs(mutable p: string) -> boolean {
    if fs.kind == MOCK_WINDOWS {
        p = win2unix(p)
    }
    return path::is_abs(p)
}

export function (fs: &MockFS).abs(mutable p: string) -> (string, boolean) {
    if fs.kind == MOCK_WINDOWS {
        p = win2unix(p)
    }
    p = path::clean(path::join("/", p))
    if fs.kind == MOCK_WINDOWS {
        p = unix2win(p)
    }
    return (p, true)
}

export function (fs: &MockFS).dir(mutable p: string) -> string {
    if fs.kind == MOCK_WINDOWS {
        p = win2unix(p)
    }
    p = path::dir(p)
    if fs.kind == MOCK_WINDOWS {
        p = unix2win(p)
    }
    return p
}

export function (fs: &MockFS).base(mutable p: string) -> string {
    if fs.kind == MOCK_WINDOWS {
        p = win2unix(p)
    }
    p = path::base(p)
    if (fs.kind == MOCK_WINDOWS) and (p == "/") {
        p = "\\"
    }
    return p
}

export function (fs: &MockFS).ext(mutable p: string) -> string {
    if fs.kind == MOCK_WINDOWS {
        p = win2unix(p)
    }
    return path::ext(p)
}

export function (fs: &MockFS).join(mutable parts: [string]...) -> string {
    if fs.kind == MOCK_WINDOWS {
        let mutable converted = ([string])::with_length(parts.length())
        for (i, part) in parts {
            converted[i] = win2unix(part)
        }
        parts = converted
    }
    let mutable p = path::clean(path::join(parts...))
    if fs.kind == MOCK_WINDOWS {
        p = unix2win(p)
    }
    return p
}

export function (fs: &MockFS).cwd() -> string {
    return fs.abs_working_dir
}

function split_on_slash(path_1: string) -> (string, string) {
    {
        let slash = strings::index_byte(path_1, '/')
        if slash != -1 {
            return (path_1[..<slash], path_1[slash + 1..])
        }
    }
    return (path_1, "")
}

export function (fs: &MockFS).rel(mutable base: string, mutable target: string) -> (string, boolean) {
    if fs.kind == MOCK_WINDOWS {
        base = win2unix(base)
        target = win2unix(target)
    }
    base = path::clean(base)
    target = path::clean(target)
    if base == target {
        return (".", true)
    }
    if base == "." {
        base = ""
    }
    if ((base.length() > 0) and (base[0] == '/')) != ((target.length() > 0) and (target[0] == '/')) {
        return ("", false)
    }
    loop {
        let (b_head, b_tail) = split_on_slash(base)
        let (t_head, t_tail) = split_on_slash(target)
        if b_head != t_head {
            break
        }
        base = b_tail
        target = t_tail
    }
    if base == "" {
        if fs.kind == MOCK_WINDOWS {
            target = unix2win(target)
        }
        return (target, true)
    }
    let common_parent = strings::repeat("../", strings::count(base, "/") + 1)
    if target == "" {
        target = common_parent[..<common_parent.length() - 1]
        if fs.kind == MOCK_WINDOWS {
            target = unix2win(target)
        }
        return (target, true)
    }
    target = common_parent + target
    if fs.kind == MOCK_WINDOWS {
        target = unix2win(target)
    }
    return (target, true)
}

function (fs: &MockFS).kind_1(dir: string, base: string) -> (string, EntryKind) {
    panic("This should never be called")
}

export function (fs: &MockFS).watch_data() -> WatchData {
    panic("This should never be called")
}
