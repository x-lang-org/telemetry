module fs

import fmt
import io
import io.ioutil
import os
import sort
import strings
import sync
import syscall

struct RealFS {
    entries: {string: EntriesOrErr},
    watch_data_field: {string: PrivateWatchData},
    fp: GoFilepath,
    entries_mutex: sync::Mutex,
    watch_mutex: sync::Mutex,
    do_not_cache_entries: boolean,
}

struct EntriesOrErr {
    canonical_error: Error,
    original_error: Error,
    entries: DirEntries,
}

type WatchState = uint8

const STATE_NONE: WatchState = 0
const STATE_DIR_HAS_ACCESSED_ENTRIES: WatchState = 1
const STATE_DIR_UNREADABLE: WatchState = 2
const STATE_FILE_HAS_MOD_KEY: WatchState = 3
const STATE_FILE_NEED_MOD_KEY: WatchState = 4
const STATE_FILE_MISSING: WatchState = 5
const STATE_FILE_UNUSABLE_MOD_KEY: WatchState = 6

struct PrivateWatchData {
    accessed_entries: &AccessedEntries,
    file_contents: string,
    mod_key: ModKey,
    state: WatchState,
}

export struct RealFSOptions {
    export abs_working_dir: string `json:"AbsWorkingDir" xml:"AbsWorkingDir,xdefault"`,
    export want_watch_data: boolean `json:"WantWatchData" xml:"WantWatchData,xdefault"`,
    export do_not_cache: boolean `json:"DoNotCache" xml:"DoNotCache,xdefault"`,
}

export function real_fs(options: RealFSOptions) -> (FS, Error) {
    let mutable fp: GoFilepath = GoFilepath {}
    if check_if_windows() {
        fp.is_windows = true
        fp.path_separator = '\\'
    } else {
        fp.is_windows = false
        fp.path_separator = '/'
    }
    fp.cwd = options.abs_working_dir
    if fp.cwd == "" {
        {
            let (cwd, err) = os::getwd()
            if err == nil {
                fp.cwd = cwd
            } else if fp.is_windows {
                fp.cwd = "C:\\"
            } else {
                fp.cwd = "/"
            }
        }
    } else if not fp.is_abs_1(fp.cwd) {
        return (nil, fmt::errorf("The working directory %q is not an absolute path", fp.cwd))
    }
    {
        let (path, err_1) = fp.eval_symlinks(fp.cwd)
        if err_1 == nil {
            fp.cwd = path
        }
    }
    let mutable watch_data: {string: PrivateWatchData} = nil
    if options.want_watch_data {
        watch_data = ({string: PrivateWatchData})::new()
    }
    let mutable result: FS = &RealFS { entries: ({string: EntriesOrErr})::new(), fp: fp, watch_data_field: watch_data, do_not_cache_entries: options.do_not_cache }
    result = &ZipFS { inner: result, zip_files: ({string: &ZipFile})::new() }
    return (result, nil)
}

export function (mutable fs: &RealFS).read_directory(dir: string) -> (DirEntries, Error, Error) {
    let mutable entries: DirEntries = DirEntries {}
    let mutable canonical_error: Error = nil
    let mutable original_error: Error = nil
    function() {
        if not fs.do_not_cache_entries {
            let (mutable cached_1, mutable ok_1) = function() -> (EntriesOrErr, boolean) {
                let mutable cached: EntriesOrErr = EntriesOrErr {}
                let mutable ok: boolean = false
                function() {
                    fs.entries_mutex.lock()
                    defer fs.entries_mutex.unlock()
                    (cached, ok) = fs.entries[dir]
                    return
                }()
                return (cached, ok)
            }()
            if ok_1 {
                (entries, canonical_error, original_error) = (cached_1.entries, cached_1.canonical_error, cached_1.original_error)
                return
            }
        }
        let (names, _tmp, _tmp_1) = fs.readdir(dir)
        canonical_error = _tmp
        original_error = _tmp_1
        entries = DirEntries { dir: dir, data: ({string: &Entry})::new() }
        {
            let (path_err, mutable ok_2) = try_as<&os::PathError>(canonical_error)
            if ok_2 {
                canonical_error = path_err.unwrap()
            }
        }
        if canonical_error == nil {
            for name in names {
                entries.data[strings::to_lower(name)] = &Entry { dir: dir, base: name, need_stat: true }
            }
        }
        if fs.watch_data_field != nil {
            defer fs.watch_mutex.unlock()
            fs.watch_mutex.lock()
            let mutable state = STATE_DIR_HAS_ACCESSED_ENTRIES
            if canonical_error != nil {
                state = STATE_DIR_UNREADABLE
            }
            entries.accessed_entries = &AccessedEntries { was_present: ({string: boolean})::new() }
            fs.watch_data_field[dir] = PrivateWatchData { accessed_entries: entries.accessed_entries, state: state }
        }
        if canonical_error != nil {
            entries.data = nil
        }
        if not fs.do_not_cache_entries {
            fs.entries_mutex.lock()
            defer fs.entries_mutex.unlock()
            fs.entries[dir] = EntriesOrErr { entries: entries, canonical_error: canonical_error, original_error: original_error }
        }
        (entries, canonical_error, original_error) = (entries, canonical_error, original_error)
        return
    }()
    return (entries, canonical_error, original_error)
}

export function (mutable fs: &RealFS).read_file(path: string) -> (string, Error, Error) {
    let mutable contents: string = ""
    let mutable canonical_error: Error = nil
    let mutable original_error: Error = nil
    function() {
        before_file_open()
        defer after_file_close()
        let (buffer, _tmp) = ioutil::read_file(path)
        original_error = _tmp
        canonical_error = fs.canonicalize_error(original_error)
        let file_contents = (buffer as string)
        if fs.watch_data_field != nil {
            defer fs.watch_mutex.unlock()
            fs.watch_mutex.lock()
            let (mutable data, ok) = fs.watch_data_field[path]
            if canonical_error != nil {
                data.state = STATE_FILE_MISSING
            } else if not ok or (data.state == STATE_DIR_UNREADABLE) {
                data.state = STATE_FILE_NEED_MOD_KEY
            }
            data.file_contents = file_contents
            fs.watch_data_field[path] = data
        }
        (contents, canonical_error, original_error) = (file_contents, canonical_error, original_error)
        return
    }()
    return (contents, canonical_error, original_error)
}

struct RealOpenedFile {
    handle: &os::File,
    len_field: integer,
}

export function (f: &RealOpenedFile).len() -> integer {
    return f.len_field
}

export function (f: &RealOpenedFile).read(start: integer, end: integer) -> ([byte], Error) {
    let bytes = ([byte])::with_length(end - start)
    let mutable remaining = bytes
    let (_, err) = f.handle.seek((start as int64), io::SEEK_START)
    if err != nil {
        return (nil, err)
    }
    while remaining.length() > 0 {
        let (n, err_1) = f.handle.read(remaining)
        if (err_1 != nil) and (n <= 0) {
            return (nil, err_1)
        }
        remaining = remaining[n..]
    }
    return (bytes, nil)
}

export function (f: &RealOpenedFile).close() -> Error {
    return f.handle.close()
}

export function (fs: &RealFS).open_file(path: string) -> (OpenedFile, Error, Error) {
    before_file_open()
    defer after_file_close()
    let (f, mutable err) = os::open(path)
    if err != nil {
        return (nil, fs.canonicalize_error(err), err)
    }
    let (info, _tmp) = f.stat()
    err = _tmp
    if err != nil {
        f.close()
        return (nil, fs.canonicalize_error(err), err)
    }
    return (&RealOpenedFile { handle: f, len_field: (info.size() as integer) }, nil, nil)
}

export function (mutable fs: &RealFS).mod_key(path: string) -> (ModKey, Error) {
    before_file_open()
    defer after_file_close()
    let (key, err) = mod_key(path)
    if fs.watch_data_field != nil {
        defer fs.watch_mutex.unlock()
        fs.watch_mutex.lock()
        let (mutable data, ok) = fs.watch_data_field[path]
        if not ok {
            if err == mod_key_unusable {
                data.state = STATE_FILE_UNUSABLE_MOD_KEY
            } else if err != nil {
                data.state = STATE_FILE_MISSING
            } else {
                data.state = STATE_FILE_HAS_MOD_KEY
            }
        } else if data.state == STATE_FILE_NEED_MOD_KEY {
            data.state = STATE_FILE_HAS_MOD_KEY
        }
        data.mod_key = key
        fs.watch_data_field[path] = data
    }
    return (key, err)
}

export function (fs: &RealFS).is_abs(p: string) -> boolean {
    return fs.fp.is_abs_1(p)
}

export function (fs: &RealFS).abs(p: string) -> (string, boolean) {
    let (abs, err) = fs.fp.abs_1(p)
    return (abs, err == nil)
}

export function (fs: &RealFS).dir(p: string) -> string {
    return fs.fp.dir_1(p)
}

export function (fs: &RealFS).base(p: string) -> string {
    return fs.fp.base_1(p)
}

export function (fs: &RealFS).ext(p: string) -> string {
    return fs.fp.ext_1(p)
}

export function (fs: &RealFS).join(parts: [string]...) -> string {
    return fs.fp.clean(fs.fp.join_1(parts))
}

export function (fs: &RealFS).cwd() -> string {
    return fs.fp.cwd
}

export function (fs: &RealFS).rel(base: string, target: string) -> (string, boolean) {
    {
        let (rel, err) = fs.fp.rel_1(base, target)
        if err == nil {
            return (rel, true)
        }
    }
    return ("", false)
}

function (fs: &RealFS).readdir(dirname: string) -> ([string], Error, Error) {
    let mutable entries: [string] = nil
    let mutable canonical_error: Error = nil
    let mutable original_error: Error = nil
    function() {
        before_file_open()
        defer after_file_close()
        let (f, _tmp) = os::open(dirname)
        original_error = _tmp
        canonical_error = fs.canonicalize_error(original_error)
        if canonical_error != nil {
            (entries, canonical_error, original_error) = (nil, canonical_error, original_error)
            return
        }
        defer f.close()
        (entries, original_error) = f.readdirnames(-1)
        canonical_error = original_error
        {
            let (syscall_err, ok) = try_as<&os::SyscallError>(canonical_error)
            if ok {
                canonical_error = syscall_err.unwrap()
            }
        }
        {
            let (path_err, ok_1) = try_as<&os::PathError>(canonical_error)
            if ok_1 and (path_err.unwrap() == syscall::EINVAL) {
                canonical_error = syscall::ENOTDIR
            }
        }
        (entries, canonical_error, original_error) = (entries, canonical_error, original_error)
        return
    }()
    return (entries, canonical_error, original_error)
}

function (fs: &RealFS).canonicalize_error(mutable err: Error) -> Error {
    {
        let (path_err, ok) = try_as<&os::PathError>(err)
        if ok {
            err = path_err.unwrap()
        }
    }
    const ERROR_INVALID_NAME: syscall::Errno = 123
    if fs.fp.is_windows and (err == ERROR_INVALID_NAME) {
        err = syscall::ENOENT
    }
    if err == syscall::ENOTDIR {
        err = syscall::ENOENT
    }
    return err
}

function (fs: &RealFS).kind_1(dir: string, base: string) -> (string, EntryKind) {
    let mutable symlink: string = ""
    let mutable kind: EntryKind = 0
    function() {
        let entry_path = fs.fp.join_1(([string]) { dir, base })
        before_file_open()
        defer after_file_close()
        let (stat, err) = os::lstat(entry_path)
        if err != nil {
            return
        }
        let mutable mode = stat.mode()
        if (mode & os::MODE_SYMLINK) != 0 {
            let (link, err_1) = fs.fp.eval_symlinks(entry_path)
            if err_1 != nil {
                return
            }
            let (stat2, err2) = os::lstat(link)
            if err2 != nil {
                return
            }
            mode = stat2.mode()
            if (mode & os::MODE_SYMLINK) != 0 {
                return
            }
            symlink = link
        }
        if (mode & os::MODE_DIR) != 0 {
            kind = DIR_ENTRY
        } else {
            kind = FILE_ENTRY
        }
        return
    }()
    return (symlink, kind)
}

export function (fs: &RealFS).watch_data() -> WatchData {
    let mutable paths = ({string: () -> string})::new()
    for (path, data) in fs.watch_data_field {
        let path_1 = path
        let mutable data_1 = data
        if data_1.state == STATE_FILE_NEED_MOD_KEY {
            let (key, err) = mod_key(path_1)
            if err == mod_key_unusable {
                data_1.state = STATE_FILE_UNUSABLE_MOD_KEY
            } else if err != nil {
                data_1.state = STATE_FILE_MISSING
            } else {
                data_1.state = STATE_FILE_HAS_MOD_KEY
                data_1.mod_key = key
            }
        }
        when data_1.state is {
            STATE_DIR_UNREADABLE => {
                paths[path_1] = function() -> string {
                    let (_, err_1, _) = fs.readdir(path_1)
                    if err_1 == nil {
                        return path_1
                    }
                    return ""
                }
            }
            STATE_DIR_HAS_ACCESSED_ENTRIES => {
                paths[path_1] = function() -> string {
                    let (names, err_2, _) = fs.readdir(path_1)
                    if err_2 != nil {
                        return path_1
                    }
                    data_1.accessed_entries.mutex.lock()
                    defer data_1.accessed_entries.mutex.unlock()
                    {
                        let all_entries = data_1.accessed_entries.all_entries
                        if all_entries != nil {
                            if names.length() != all_entries.length() {
                                return path_1
                            }
                            sort::strings(names)
                            for (i, s) in names {
                                if s != all_entries[i] {
                                    return path_1
                                }
                            }
                        } else {
                            let mutable lookup = ({string: string})::with_capacity(names.length())
                            for name in names {
                                lookup[strings::to_lower(name)] = name
                            }
                            for (name_1, was_present) in data_1.accessed_entries.was_present {
                                {
                                    let (original_name, is_present) = lookup[name_1]
                                    if was_present != is_present {
                                        return fs.join(path_1, original_name)
                                    }
                                }
                            }
                        }
                    }
                    return ""
                }
            }
            STATE_FILE_MISSING => {
                paths[path_1] = function() -> string {
                    {
                        let (info, err_3) = os::stat(path_1)
                        if (err_3 == nil) and not info.is_dir() {
                            return path_1
                        }
                    }
                    return ""
                }
            }
            STATE_FILE_HAS_MOD_KEY => {
                paths[path_1] = function() -> string {
                    {
                        let (key_1, err_4) = mod_key(path_1)
                        if (err_4 != nil) or (key_1 != data_1.mod_key) {
                            return path_1
                        }
                    }
                    return ""
                }
            }
            STATE_FILE_UNUSABLE_MOD_KEY => {
                paths[path_1] = function() -> string {
                    {
                        let (buffer, err_5) = ioutil::read_file(path_1)
                        if (err_5 != nil) or ((buffer as string) != data_1.file_contents) {
                            return path_1
                        }
                    }
                    return ""
                }
            }
        }
    }
    return WatchData { paths: paths }
}
