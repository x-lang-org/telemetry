module fs

import archive.zip
import io.ioutil
import strconv
import strings
import sync
import syscall

struct ZipFS {
    inner: FS,
    zip_files_mutex: sync::Mutex,
    zip_files: {string: &ZipFile},
}

struct ZipFile {
    reader: &zip::ReadCloser,
    err: Error,
    dirs: {string: &CompressedDir},
    files: {string: &CompressedFile},
    wait: sync::WaitGroup,
}

struct CompressedDir {
    entries: {string: EntryKind},
    path: string,
    mutex: sync::Mutex,
    dir_entries: DirEntries,
}

struct CompressedFile {
    compressed: &zip::File,
    mutex: sync::Mutex,
    contents: string,
    err: Error,
    was_read: boolean,
}

function (mutable fs: &ZipFS).check_for_zip(mutable path: string, kind: EntryKind) -> (&ZipFile, string) {
    let mutable zip_path: string = ""
    let mutable path_tail: string = ""
    path = strings::replace_all(path, "\\", "/")
    {
        let i = strings::index(path, ".zip/")
        if i != -1 {
            zip_path = path[..<i + ".zip".length()]
            path_tail = path[i + ".zip/".length()..]
        } else if (kind == DIR_ENTRY) and strings::has_suffix(path, ".zip") {
            zip_path = path
        } else {
            return (nil, "")
        }
    }
    fs.zip_files_mutex.lock()
    let mutable archive = fs.zip_files[zip_path]
    if archive != nil {
        fs.zip_files_mutex.unlock()
        archive.wait.wait()
    } else {
        archive = &ZipFile {}
        archive.wait.add(1)
        fs.zip_files[zip_path] = archive
        fs.zip_files_mutex.unlock()
        defer archive.wait.done()
        try_to_read_zip_archive(zip_path, archive)
    }
    if archive.err != nil {
        return (nil, "")
    }
    return (archive, path_tail)
}

function try_to_read_zip_archive(zip_path: string, mutable archive: &ZipFile) {
    let (reader, err) = zip::open_reader(zip_path)
    if err != nil {
        archive.err = err
        return
    }
    let mutable dirs = ({string: &CompressedDir})::new()
    let mutable files = ({string: &CompressedFile})::new()
    let mutable seeds = ([string])::with_length(0)
    for file in reader.reader.file {
        let mutable base_name = file.file_header.name
        if strings::has_suffix(base_name, "/") {
            base_name = base_name[..<base_name.length() - 1]
        }
        let mutable dir_path = ""
        {
            let slash = strings::last_index_byte(base_name, '/')
            if slash != -1 {
                dir_path = base_name[..<slash]
                base_name = base_name[slash + 1..]
            }
        }
        if file.file_info().is_dir() {
            let lower_dir = strings::to_lower(dir_path)
            {
                let (_, ok) = dirs[lower_dir]
                if not ok {
                    let mutable dir = &CompressedDir { path: dir_path, entries: ({string: EntryKind})::new() }
                    dirs[lower_dir] = dir
                    dirs[lower_dir + "/"] = dir
                    seeds = seeds.appending(lower_dir)
                }
            }
        } else {
            files[strings::to_lower(file.file_header.name)] = &CompressedFile { compressed: file }
            let lower_dir_1 = strings::to_lower(dir_path)
            let (mutable dir_1, ok_1) = dirs[lower_dir_1]
            if not ok_1 {
                dir_1 = &CompressedDir { path: dir_path, entries: ({string: EntryKind})::new() }
                dirs[lower_dir_1] = dir_1
                dirs[lower_dir_1 + "/"] = dir_1
                seeds = seeds.appending(lower_dir_1)
            }
            dir_1.entries[base_name] = FILE_ENTRY
        }
    }
    for base_name_1 in seeds {
        while base_name_1 != "" {
            let mutable dir_path_1 = ""
            {
                let slash_1 = strings::last_index_byte(base_name_1, '/')
                if slash_1 != -1 {
                    dir_path_1 = base_name_1[..<slash_1]
                    base_name_1 = base_name_1[slash_1 + 1..]
                }
            }
            let lower_dir_2 = strings::to_lower(dir_path_1)
            let (mutable dir_2, ok_2) = dirs[lower_dir_2]
            if not ok_2 {
                dir_2 = &CompressedDir { path: dir_path_1, entries: ({string: EntryKind})::new() }
                dirs[lower_dir_2] = dir_2
                dirs[lower_dir_2 + "/"] = dir_2
            }
            dir_2.entries[base_name_1] = DIR_ENTRY
            base_name_1 = dir_path_1
        }
    }
    archive.dirs = dirs
    archive.files = files
    archive.reader = reader
}

export function (fs: &ZipFS).read_directory(mutable path: string) -> (DirEntries, Error, Error) {
    let mutable entries: DirEntries = DirEntries {}
    let mutable canonical_error: Error = nil
    let mutable original_error: Error = nil
    function() {
        path = mangle_yarn_pn_p_virtual_path(path)
        (entries, canonical_error, original_error) = fs.inner.read_directory(path)
        if (canonical_error != syscall::ENOENT) and (canonical_error != syscall::ENOTDIR) and (canonical_error != syscall::EINVAL) {
            return
        }
        let (zip_1, path_tail) = fs.check_for_zip(path, DIR_ENTRY)
        if zip_1 == nil {
            return
        }
        let (mutable dir, ok) = zip_1.dirs[strings::to_lower(path_tail)]
        if not ok {
            (entries, canonical_error, original_error) = (DirEntries {}, syscall::ENOENT, syscall::ENOENT)
            return
        }
        dir.mutex.lock()
        defer dir.mutex.unlock()
        if dir.dir_entries.data != nil {
            (entries, canonical_error, original_error) = (dir.dir_entries, nil, nil)
            return
        }
        dir.dir_entries = DirEntries { dir: path, data: ({string: &Entry})::with_capacity(dir.entries.length()) }
        for (name, kind) in dir.entries {
            dir.dir_entries.data[strings::to_lower(name)] = &Entry { dir: path, base: name, kind_field: kind }
        }
        (entries, canonical_error, original_error) = (dir.dir_entries, nil, nil)
        return
    }()
    return (entries, canonical_error, original_error)
}

export function (fs: &ZipFS).read_file(mutable path: string) -> (string, Error, Error) {
    let mutable contents: string = ""
    let mutable canonical_error: Error = nil
    let mutable original_error: Error = nil
    function() {
        path = mangle_yarn_pn_p_virtual_path(path)
        (contents, canonical_error, original_error) = fs.inner.read_file(path)
        if canonical_error != syscall::ENOENT {
            return
        }
        let (zip_1, path_tail) = fs.check_for_zip(path, FILE_ENTRY)
        if zip_1 == nil {
            return
        }
        let (mutable file, ok) = zip_1.files[strings::to_lower(path_tail)]
        if not ok {
            (contents, canonical_error, original_error) = ("", syscall::ENOENT, syscall::ENOENT)
            return
        }
        file.mutex.lock()
        defer file.mutex.unlock()
        if file.was_read {
            (contents, canonical_error, original_error) = (file.contents, file.err, file.err)
            return
        }
        file.was_read = true
        let (reader, mutable err) = file.compressed.open()
        if err != nil {
            file.err = err
            (contents, canonical_error, original_error) = ("", err, err)
            return
        }
        defer reader.close()
        let (bytes, _tmp) = ioutil::read_all(reader)
        err = _tmp
        if err != nil {
            file.err = err
            (contents, canonical_error, original_error) = ("", err, err)
            return
        }
        file.contents = (bytes as string)
        (contents, canonical_error, original_error) = (file.contents, nil, nil)
        return
    }()
    return (contents, canonical_error, original_error)
}

export function (fs: &ZipFS).open_file(mutable path: string) -> (OpenedFile, Error, Error) {
    let mutable result: OpenedFile = nil
    _ = result
    let mutable canonical_error: Error = nil
    _ = canonical_error
    let mutable original_error: Error = nil
    _ = original_error
    path = mangle_yarn_pn_p_virtual_path(path)
    (result, canonical_error, original_error) = fs.inner.open_file(path)
    return (result, canonical_error, original_error)
}

export function (fs: &ZipFS).mod_key(mutable path: string) -> (ModKey, Error) {
    let mutable mod_key_1: ModKey = ModKey {}
    _ = mod_key_1
    let mutable err: Error = nil
    _ = err
    path = mangle_yarn_pn_p_virtual_path(path)
    (mod_key_1, err) = fs.inner.mod_key(path)
    return (mod_key_1, err)
}

export function (fs: &ZipFS).is_abs(path: string) -> boolean {
    return fs.inner.is_abs(path)
}

export function (fs: &ZipFS).abs(path: string) -> (string, boolean) {
    return fs.inner.abs(path)
}

export function (fs: &ZipFS).dir(path: string) -> string {
    {
        let (prefix, suffix, ok) = parse_yarn_pn_p_virtual_path(path)
        if ok and (suffix == "") {
            return prefix
        }
    }
    return fs.inner.dir(path)
}

export function (fs: &ZipFS).base(path: string) -> string {
    return fs.inner.base(path)
}

export function (fs: &ZipFS).ext(path: string) -> string {
    return fs.inner.ext(path)
}

export function (fs: &ZipFS).join(parts: [string]...) -> string {
    return fs.inner.join(parts...)
}

export function (fs: &ZipFS).cwd() -> string {
    return fs.inner.cwd()
}

export function (fs: &ZipFS).rel(base: string, target: string) -> (string, boolean) {
    return fs.inner.rel(base, target)
}

function (fs: &ZipFS).kind_1(dir: string, base: string) -> (string, EntryKind) {
    return fs.inner.kind_1(dir, base)
}

export function (fs: &ZipFS).watch_data() -> WatchData {
    return fs.inner.watch_data()
}

export function parse_yarn_pn_p_virtual_path(path: string) -> (string, string, boolean) {
    let mutable i = 0
    loop {
        let start = i
        let slash = strings::index_any(path[i..], "/\\")
        if slash == -1 {
            break
        }
        i += slash + 1
        {
            let segment = path[start..<i - 1]
            if (segment == "__virtual__") or (segment == "$$virtual") {
                {
                    let slash_1 = strings::index_any(path[i..], "/\\")
                    if slash_1 != -1 {
                        let mutable count: string = ""
                        let mutable suffix: string = ""
                        let j = i + slash_1 + 1
                        {
                            let slash_2 = strings::index_any(path[j..], "/\\")
                            if slash_2 != -1 {
                                count = path[j..<j + slash_2]
                                suffix = path[j + slash_2..]
                            } else {
                                count = path[j..]
                            }
                        }
                        {
                            let (mutable n, err) = strconv::parse_int(count, 10, 64)
                            if err == nil {
                                let mutable prefix = path[..<start]
                                while (n > 0) and (strings::has_suffix(prefix, "/") or strings::has_suffix(prefix, "\\")) {
                                    let slash_3 = strings::last_index_any(prefix[..<prefix.length() - 1], "/\\")
                                    if slash_3 == -1 {
                                        break
                                    }
                                    prefix = prefix[..<slash_3 + 1]
                                    n -= 1
                                }
                                if (suffix == "") and (strings::index_any(prefix, "/\\") != strings::last_index_any(prefix, "/\\")) {
                                    prefix = prefix[..<prefix.length() - 1]
                                } else if prefix == "" {
                                    prefix = "."
                                } else if strings::has_prefix(suffix, "/") or strings::has_prefix(suffix, "\\") {
                                    suffix = suffix[1..]
                                }
                                return (prefix, suffix, true)
                            }
                        }
                    }
                }
            }
        }
    }
    return ("", "", false)
}

function mangle_yarn_pn_p_virtual_path(path: string) -> string {
    {
        let (prefix, suffix, ok) = parse_yarn_pn_p_virtual_path(path)
        if ok {
            return prefix + suffix
        }
    }
    return path
}
