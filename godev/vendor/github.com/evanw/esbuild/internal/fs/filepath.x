// Code in this file has been forked from the "filepath" module in the Go
// source code to work around bugs with the WebAssembly build target. More
// information about why here: https://github.com/golang/go/issues/43768.

////////////////////////////////////////////////////////////////////////////////

// Copyright (c) 2009 The Go Authors. All rights reserved.
//
// Redistribution and use in source and binary forms, with or without
// modification, are permitted provided that the following conditions are
// met:
//
//    * Redistributions of source code must retain the above copyright
// notice, this list of conditions and the following disclaimer.
//    * Redistributions in binary form must reproduce the above
// copyright notice, this list of conditions and the following disclaimer
// in the documentation and/or other materials provided with the
// distribution.
//    * Neither the name of Google Inc. nor the names of its
// contributors may be used to endorse or promote products derived from
// this software without specific prior written permission.
//
// THIS SOFTWARE IS PROVIDED BY THE COPYRIGHT HOLDERS AND CONTRIBUTORS
// "AS IS" AND ANY EXPRESS OR IMPLIED WARRANTIES, INCLUDING, BUT NOT
// LIMITED TO, THE IMPLIED WARRANTIES OF MERCHANTABILITY AND FITNESS FOR
// A PARTICULAR PURPOSE ARE DISCLAIMED. IN NO EVENT SHALL THE COPYRIGHT
// OWNER OR CONTRIBUTORS BE LIABLE FOR ANY DIRECT, INDIRECT, INCIDENTAL,
// SPECIAL, EXEMPLARY, OR CONSEQUENTIAL DAMAGES (INCLUDING, BUT NOT
// LIMITED TO, PROCUREMENT OF SUBSTITUTE GOODS OR SERVICES; LOSS OF USE,
// DATA, OR PROFITS; OR BUSINESS INTERRUPTION) HOWEVER CAUSED AND ON ANY
// THEORY OF LIABILITY, WHETHER IN CONTRACT, STRICT LIABILITY, OR TORT
// (INCLUDING NEGLIGENCE OR OTHERWISE) ARISING IN ANY WAY OUT OF THE USE
// OF THIS SOFTWARE, EVEN IF ADVISED OF THE POSSIBILITY OF SUCH DAMAGE.

module fs

import errors
import os
import strings
import syscall

struct GoFilepath {
    cwd: string,
    is_windows: boolean,
    path_separator: byte,
}

function is_slash(c: uint8) -> boolean {
    return (c == '\\') or (c == '/')
}

// reservedNames lists reserved Windows names. Search for PRN in
// https://docs.microsoft.com/en-us/windows/desktop/fileio/naming-a-file
// for details.
let reserved_names = ([string]) { "CON", "PRN", "AUX", "NUL", "COM1", "COM2", "COM3", "COM4", "COM5", "COM6", "COM7", "COM8", "COM9", "LPT1", "LPT2", "LPT3", "LPT4", "LPT5", "LPT6", "LPT7", "LPT8", "LPT9" }

// isReservedName returns true, if path is Windows reserved name.
// See reservedNames for the full list.
function is_reserved_name(path: string) -> boolean {
    if path.length() == 0 {
        return false
    }
    for reserved in reserved_names {
        if strings::equal_fold(path, reserved) {
            return true
        }
    }
    return false
}

// IsAbs reports whether the path is absolute.
function (fp: GoFilepath).is_abs_1(mutable path: string) -> boolean {
    if not fp.is_windows {
        return strings::has_prefix(path, "/")
    }
    if is_reserved_name(path) {
        return true
    }
    let l = fp.volume_name_len(path)
    if l == 0 {
        return false
    }
    path = path[l..]
    if path == "" {
        return false
    }
    return is_slash(path[0])
}

// Abs returns an absolute representation of path.
// If the path is not absolute it will be joined with the current
// working directory to turn it into an absolute path. The absolute
// path name for a given file is not guaranteed to be unique.
// Abs calls Clean on the result.
function (fp: GoFilepath).abs_1(path: string) -> (string, Error) {
    if fp.is_abs_1(path) {
        return (fp.clean(path), nil)
    }
    return (fp.join_1(([string]) { fp.cwd, path }), nil)
}

// IsPathSeparator reports whether c is a directory separator character.
function (fp: GoFilepath).is_path_separator(c: uint8) -> boolean {
    return (c == '/') or (fp.is_windows and (c == '\\'))
}

// volumeNameLen returns length of the leading volume name on Windows.
// It returns 0 elsewhere.
function (fp: GoFilepath).volume_name_len(path: string) -> integer {
    if not fp.is_windows {
        return 0
    }
    if path.length() < 2 {
        return 0
    }
    let c = path[0]
    if (path[1] == ':') and ((('a' <= c) and (c <= 'z')) or (('A' <= c) and (c <= 'Z'))) {
        return 2
    }
    {
        let l = path.length()
        if (l >= 5) and is_slash(path[0]) and is_slash(path[1]) and not is_slash(path[2]) and (path[2] != '.') {
            {
                let mutable n = 3
                while n < (l - 1) {
                    if is_slash(path[n]) {
                        n += 1
                        if not is_slash(path[n]) {
                            if path[n] == '.' {
                                break
                            }
                            while n < l {
                                if is_slash(path[n]) {
                                    break
                                }
                                n += 1
                            }
                            return n
                        }
                        break
                    }
                    n += 1
                }
            }
        }
    }
    return 0
}

// EvalSymlinks returns the path name after the evaluation of any symbolic
// links.
// If path is relative the result will be relative to the current directory,
// unless one of the components is an absolute symbolic link.
// EvalSymlinks calls Clean on the result.
function (fp: GoFilepath).eval_symlinks(mutable path: string) -> (string, Error) {
    let mutable vol_len = fp.volume_name_len(path)
    let path_separator = (fp.path_separator as string)
    if (vol_len < path.length()) and fp.is_path_separator(path[vol_len]) {
        vol_len += 1
    }
    let mutable vol = path[..<vol_len]
    let mutable dest = vol
    let mutable links_walked = 0
    {
        let (mutable start, mutable end) = (vol_len, vol_len)
        while start < path.length() {
            while (start < path.length()) and fp.is_path_separator(path[start]) {
                start += 1
            }
            end = start
            while (end < path.length()) and not fp.is_path_separator(path[end]) {
                end += 1
            }
            let is_windows_dot = fp.is_windows and (path[fp.volume_name_len(path)..] == ".")
            if end == start {
                break
            } else if (path[start..<end] == ".") and not is_windows_dot {
                start = end
                continue
            } else if path[start..<end] == ".." {
                let mutable r: integer = 0
                {
                    r = dest.length() - 1
                    while r >= vol_len {
                        if fp.is_path_separator(dest[r]) {
                            break
                        }
                        r -= 1
                    }
                }
                if (r < vol_len) or (dest[r + 1..] == "..") {
                    if dest.length() > vol_len {
                        dest += path_separator
                    }
                    dest += ".."
                } else {
                    dest = dest[..<r]
                }
                start = end
                continue
            }
            if (dest.length() > fp.volume_name_len(dest)) and not fp.is_path_separator(dest[dest.length() - 1]) {
                dest += path_separator
            }
            dest += path[start..<end]
            let (fi, mutable err) = os::lstat(dest)
            if err != nil {
                return ("", err)
            }
            if (fi.mode() & os::MODE_SYMLINK) == 0 {
                if not fi.mode().is_dir() and (end < path.length()) {
                    return ("", syscall::ENOTDIR)
                }
                start = end
                continue
            }
            links_walked += 1
            if links_walked > 255 {
                return ("", errors::new("EvalSymlinks: too many links"))
            }
            let (link, _tmp) = os::readlink(dest)
            err = _tmp
            if err != nil {
                return ("", err)
            }
            if is_windows_dot and not fp.is_abs_1(link) {
                break
            }
            path = link + path[end..]
            let mutable v = fp.volume_name_len(link)
            if v > 0 {
                if (v < link.length()) and fp.is_path_separator(link[v]) {
                    v += 1
                }
                vol = link[..<v]
                dest = vol
                end = vol.length()
            } else if (link.length() > 0) and fp.is_path_separator(link[0]) {
                dest = link[..<1]
                end = 1
            } else {
                let mutable r_1: integer = 0
                {
                    r_1 = dest.length() - 1
                    while r_1 >= vol_len {
                        if fp.is_path_separator(dest[r_1]) {
                            break
                        }
                        r_1 -= 1
                    }
                }
                if r_1 < vol_len {
                    dest = vol
                } else {
                    dest = dest[..<r_1]
                }
                end = 0
            }
            start = end
        }
    }
    return (fp.clean(dest), nil)
}

// A lazybuf is a lazily constructed path buffer.
// It supports append, reading previously appended bytes,
// and retrieving the final string. It does not allocate a buffer
// to hold the output until that output diverges from s.
struct Lazybuf {
    path: string,
    vol_and_path: string,
    buf: [byte],
    w: integer,
    vol_len: integer,
}

function (b: &Lazybuf).index(i: integer) -> byte {
    if b.buf != nil {
        return b.buf[i]
    }
    return b.path[i]
}

function (mutable b: &Lazybuf).append(c: byte) {
    if b.buf == nil {
        if (b.w < b.path.length()) and (b.path[b.w] == c) {
            b.w += 1
            return
        }
        b.buf = ([byte])::with_length(b.path.length())
        b.buf.copy_from(b.path[..<b.w])
    }
    b.buf[b.w] = c
    b.w += 1
}

function (b: &Lazybuf).string() -> string {
    if b.buf == nil {
        return b.vol_and_path[..<b.vol_len + b.w]
    }
    return b.vol_and_path[..<b.vol_len] + (b.buf[..<b.w] as string)
}

// FromSlash returns the result of replacing each slash ('/') character
// in path with a separator character. Multiple slashes are replaced
// by multiple separators.
function (fp: GoFilepath).from_slash(path: string) -> string {
    if not fp.is_windows {
        return path
    }
    return strings::replace_all(path, "/", "\\")
}

// Clean returns the shortest path name equivalent to path
// by purely lexical processing. It applies the following rules
// iteratively until no further processing can be done:
//
//  1. Replace multiple Separator elements with a single one.
//  2. Eliminate each . path name element (the current directory).
//  3. Eliminate each inner .. path name element (the parent directory)
//     along with the non-.. element that precedes it.
//  4. Eliminate .. elements that begin a rooted path:
//     that is, replace "/.." by "/" at the beginning of a path,
//     assuming Separator is '/'.
//
// The returned path ends in a slash only if it represents a root directory,
// such as "/" on Unix or `C:\` on Windows.
//
// Finally, any occurrences of slash are replaced by Separator.
//
// If the result of this process is an empty string, Clean
// returns the string ".".
//
// See also Rob Pike, "Lexical File Names in Plan 9 or
// Getting Dot-Dot Right,"
// https://9p.io/sys/doc/lexnames.html
function (fp: GoFilepath).clean(mutable path: string) -> string {
    let original_path = path
    let vol_len = fp.volume_name_len(path)
    path = path[vol_len..]
    if path == "" {
        if (vol_len > 1) and (original_path[1] != ':') {
            return fp.from_slash(original_path)
        }
        return original_path + "."
    }
    let rooted = fp.is_path_separator(path[0])
    let n = path.length()
    let mutable out = Lazybuf { path: path, vol_and_path: original_path, vol_len: vol_len }
    let (mutable r, mutable dotdot) = (0, 0)
    if rooted {
        out.append(fp.path_separator)
        (r, dotdot) = (1, 1)
    }
    while r < n {
        when {
            fp.is_path_separator(path[r]) => {
                r += 1
            }
            ((path[r] == '.') and (((r + 1) == n) or fp.is_path_separator(path[r + 1]))) => {
                r += 1
            }
            ((path[r] == '.') and (path[r + 1] == '.') and (((r + 2) == n) or fp.is_path_separator(path[r + 2]))) => {
                r += 2
                when {
                    (out.w > dotdot) => {
                        out.w -= 1
                        while (out.w > dotdot) and not fp.is_path_separator(out.index(out.w)) {
                            out.w -= 1
                        }
                    }
                    not rooted => {
                        if out.w > 0 {
                            out.append(fp.path_separator)
                        }
                        out.append('.')
                        out.append('.')
                        dotdot = out.w
                    }
                }
            }
            _ => {
                if (rooted and (out.w != 1)) or (not rooted and (out.w != 0)) {
                    out.append(fp.path_separator)
                }
                while (r < n) and not fp.is_path_separator(path[r]) {
                    out.append(path[r])
                    r += 1
                }
            }
        }
    }
    if out.w == 0 {
        out.append('.')
    }
    return fp.from_slash(out.string())
}

// VolumeName returns leading volume name.
// Given "C:\foo\bar" it returns "C:" on Windows.
// Given "\\host\share\foo" it returns "\\host\share".
// On other platforms it returns "".
function (fp: GoFilepath).volume_name(path: string) -> string {
    return path[..<fp.volume_name_len(path)]
}

// Base returns the last element of path.
// Trailing path separators are removed before extracting the last element.
// If the path is empty, Base returns ".".
// If the path consists entirely of separators, Base returns a single separator.
function (fp: GoFilepath).base_1(mutable path: string) -> string {
    if path == "" {
        return "."
    }
    while (path.length() > 0) and fp.is_path_separator(path[path.length() - 1]) {
        path = path[0..<path.length() - 1]
    }
    path = path[fp.volume_name(path).length()..]
    let mutable i = path.length() - 1
    while (i >= 0) and not fp.is_path_separator(path[i]) {
        i -= 1
    }
    if i >= 0 {
        path = path[i + 1..]
    }
    if path == "" {
        return (fp.path_separator as string)
    }
    return path
}

// Dir returns all but the last element of path, typically the path's directory.
// After dropping the final element, Dir calls Clean on the path and trailing
// slashes are removed.
// If the path is empty, Dir returns ".".
// If the path consists entirely of separators, Dir returns a single separator.
// The returned path does not end in a separator unless it is the root directory.
function (fp: GoFilepath).dir_1(path: string) -> string {
    let vol = fp.volume_name(path)
    let mutable i = path.length() - 1
    while (i >= vol.length()) and not fp.is_path_separator(path[i]) {
        i -= 1
    }
    let dir = fp.clean(path[vol.length()..<i + 1])
    if (dir == ".") and (vol.length() > 2) {
        return vol
    }
    return vol + dir
}

// Ext returns the file name extension used by path.
// The extension is the suffix beginning at the final dot
// in the final element of path; it is empty if there is
// no dot.
function (fp: GoFilepath).ext_1(path: string) -> string {
    {
        let mutable i = path.length() - 1
        while (i >= 0) and not fp.is_path_separator(path[i]) {
            if path[i] == '.' {
                return path[i..]
            }
            i -= 1
        }
    }
    return ""
}

// Join joins any number of path elements into a single path,
// separating them with an OS specific Separator. Empty elements
// are ignored. The result is Cleaned. However, if the argument
// list is empty or all its elements are empty, Join returns
// an empty string.
// On Windows, the result will only be a UNC path if the first
// non-empty element is a UNC path.
function (fp: GoFilepath).join_1(elem: [string]) -> string {
    for (i, e) in elem {
        if e != "" {
            if fp.is_windows {
                return fp.join_non_empty(elem[i..])
            }
            return fp.clean(strings::join(elem[i..], (fp.path_separator as string)))
        }
    }
    return ""
}

// joinNonEmpty is like join, but it assumes that the first element is non-empty.
function (fp: GoFilepath).join_non_empty(elem: [string]) -> string {
    if (elem[0].length() == 2) and (elem[0][1] == ':') {
        let mutable i = 1
        while i < elem.length() {
            if elem[i] != "" {
                break
            }
            i += 1
        }
        return fp.clean(elem[0] + strings::join(elem[i..], (fp.path_separator as string)))
    }
    let p = fp.clean(strings::join(elem, (fp.path_separator as string)))
    if not fp.is_unc(p) {
        return p
    }
    let head = fp.clean(elem[0])
    if fp.is_unc(head) {
        return p
    }
    let tail = fp.clean(strings::join(elem[1..], (fp.path_separator as string)))
    if head[head.length() - 1] == fp.path_separator {
        return head + tail
    }
    return head + (fp.path_separator as string) + tail
}

// isUNC reports whether path is a UNC path.
function (fp: GoFilepath).is_unc(path: string) -> boolean {
    return fp.volume_name_len(path) > 2
}

// Rel returns a relative path that is lexically equivalent to targpath when
// joined to basepath with an intervening separator. That is,
// Join(basepath, Rel(basepath, targpath)) is equivalent to targpath itself.
// On success, the returned path will always be relative to basepath,
// even if basepath and targpath share no elements.
// An error is returned if targpath can't be made relative to basepath or if
// knowing the current working directory would be necessary to compute it.
// Rel calls Clean on the result.
function (fp: GoFilepath).rel_1(basepath: string, targpath: string) -> (string, Error) {
    let base_vol = fp.volume_name(basepath)
    let targ_vol = fp.volume_name(targpath)
    let mutable base = fp.clean(basepath)
    let mutable targ = fp.clean(targpath)
    if fp.same_word(targ, base) {
        return (".", nil)
    }
    base = base[base_vol.length()..]
    targ = targ[targ_vol.length()..]
    if base == "." {
        base = ""
    }
    let base_slashed = (base.length() > 0) and (base[0] == fp.path_separator)
    let targ_slashed = (targ.length() > 0) and (targ[0] == fp.path_separator)
    if (base_slashed != targ_slashed) or not fp.same_word(base_vol, targ_vol) {
        return ("", errors::new("Rel: can't make " + targpath + " relative to " + basepath))
    }
    let bl = base.length()
    let tl = targ.length()
    let mutable b0: integer = 0
    let mutable bi: integer = 0
    let mutable t0: integer = 0
    let mutable ti: integer = 0
    loop {
        while (bi < bl) and (base[bi] != fp.path_separator) {
            bi += 1
        }
        while (ti < tl) and (targ[ti] != fp.path_separator) {
            ti += 1
        }
        if not fp.same_word(targ[t0..<ti], base[b0..<bi]) {
            break
        }
        if bi < bl {
            bi += 1
        }
        if ti < tl {
            ti += 1
        }
        b0 = bi
        t0 = ti
    }
    if base[b0..<bi] == ".." {
        return ("", errors::new("Rel: can't make " + targpath + " relative to " + basepath))
    }
    if b0 != bl {
        let seps = strings::count(base[b0..<bl], (fp.path_separator as string))
        let mutable size = 2 + (seps * 3)
        if tl != t0 {
            size += (1 + tl) - t0
        }
        let mutable buf = ([byte])::with_length(size)
        let mutable n = buf.copy_from("..")
        {
            let mutable i = 0
            while i < seps {
                buf[n] = fp.path_separator
                buf[n + 1..].copy_from("..")
                n += 3
                i += 1
            }
        }
        if t0 != tl {
            buf[n] = fp.path_separator
            buf[n + 1..].copy_from(targ[t0..])
        }
        return ((buf as string), nil)
    }
    return (targ[t0..], nil)
}

function (fp: GoFilepath).same_word(a: string, b: string) -> boolean {
    if not fp.is_windows {
        return a == b
    }
    return strings::equal_fold(a, b)
}
