// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Package unionfs allows multiple file systems to be read as a union.

module unionfs

import io.fs

let _: fs::ReadDirFS = FS::with_length(0)

// A FS is an FS presenting the union of the file systems in the slice. If
// multiple file systems provide a particular file, Open uses the FS listed
// earlier in the slice.
export type FS = [fs::FS]

// Sub returns an FS corresponding to the merged subtree rooted at a set of
// fsys's dirs.
export function sub(fsys: fs::FS, dirs: [string]...) -> (FS, Error) {
    let mutable subs: FS = nil
    for dir in dirs {
        {
            let (_, err) = fs::stat(fsys, dir)
            if err != nil {
                return (nil, err)
            }
        }
        let (sub_1, err_1) = fs::sub(fsys, dir)
        if err_1 != nil {
            return (nil, err_1)
        }
        subs = subs.appending(sub_1)
    }
    return (subs, nil)
}

export function (fsys: FS).open(name: string) -> (fs::File, Error) {
    let mutable err_out: Error = nil
    for sub_1 in fsys {
        let (f, err) = sub_1.open(name)
        if err == nil {
            return (f, nil)
        }
        if err_out == nil {
            err_out = err
        }
    }
    return (nil, err_out)
}

export function (fsys: FS).read_dir(name: string) -> ([fs::DirEntry], Error) {
    let mutable all: [fs::DirEntry] = nil
    let mutable seen: {string: boolean} = nil
    let mutable err_out: Error = nil
    for sub_1 in fsys {
        let (list, err) = fs::read_dir(sub_1, name)
        if err != nil {
            err_out = err
        }
        if all.length() == 0 {
            all = all.extend(list)
        } else {
            if seen == nil {
                seen = ({string: boolean})::new()
                for d in all {
                    seen[d.name()] = true
                }
            }
            for d_1 in list {
                let name_1 = d_1.name()
                if not seen[name_1] {
                    seen[name_1] = true
                    all = all.appending(d_1)
                }
            }
        }
    }
    if all.length() > 0 {
        return (all, nil)
    }
    return (nil, err_out)
}
