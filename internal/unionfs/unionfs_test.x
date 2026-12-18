// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module unionfs

import io
import os
import reflect
import testing

export function test_fs_open(t: &testing::T) {
    let (fsys, err) = sub(os::dir_fs("testdata"), "dir1", "dir2")
    if err != nil {
        t.fatal(err)
    }
    struct Args {
        name: string,
    }
    let tests = ([struct { name: string, args: Args, want: string, want_err: boolean }]) { struct { name: string, args: Args, want: string, want_err: boolean } { name: "file1 from dir1", args: Args { name: "file1" }, want: "file 1 content from dir 1\n", want_err: false }, struct { name: string, args: Args, want: string, want_err: boolean } { name: "file2 from dir2", args: Args { name: "file2" }, want: "file 2 content\n", want_err: false }, struct { name: string, args: Args, want: string, want_err: boolean } { name: "file not found", args: Args { name: "file3" }, want: "file3", want_err: true } }
    for tt in tests {
        t.run(tt.name, function(t_1: &testing::T) {
            let (file, err_1) = fsys.open(tt.args.name)
            if (err_1 != nil) != tt.want_err {
                t_1.errorf("FS.Open() error = %v, wantErr %v", err_1, tt.want_err)
                return
            }
            if not tt.want_err {
                let (bytes, err_2) = io::read_all(file)
                if err_2 != nil {
                    t_1.fatal(err_2)
                }
                let got = (bytes as string)
                if got != tt.want {
                    t_1.errorf("FS.Open() = %v, want %v", got, tt.want)
                }
            }
        })
    }
}

export function test_fs_read_dir(t: &testing::T) {
    let mutable err: Error = nil
    let (fsys, _tmp) = sub(os::dir_fs("testdata"), "dir1", "dir2")
    err = _tmp
    if err != nil {
        t.fatal(err)
    }
    struct Args {
        name: string,
    }
    let tests = ([struct { name: string, args: Args, fsys: FS, want_files: [string] }]) { struct { name: string, args: Args, fsys: FS, want_files: [string] } { name: "", args: Args { name: "." }, fsys: fsys, want_files: ([string]) { "file1", "file2" } } }
    for tt in tests {
        t.run(tt.name, function(t_1: &testing::T) {
            let (dirs, err_1) = tt.fsys.read_dir(tt.args.name)
            if err_1 != nil {
                t_1.errorf("FS.ReadDir() error = %v", err_1)
                return
            }
            let mutable got: [string] = nil
            for v in dirs {
                got = got.appending(v.name())
            }
            if not reflect::deep_equal(got, tt.want_files) {
                t_1.errorf("FS.ReadDir() = %v, want %v", got, tt.want_files)
            }
        })
    }
}
