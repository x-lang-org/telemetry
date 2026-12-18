// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module proxy

import archive.zip
import fmt
import io
import os
import path.filepath
import strings
import testing

export function test_write_module_version(t: &testing::T) {
    let tests = ([struct { module_path: string, version: string, files: {string: [byte]} }]) { struct { module_path: string, version: string, files: {string: [byte]} } { module_path: "mod.test/module", version: "v1.2.3", files: ({string: [byte]}) { "go.mod": ("module mod.com\n\ngo 1.12" as [byte]), "const.go": ("package module\n\nconst Answer = 42" as [byte]) } }, struct { module_path: string, version: string, files: {string: [byte]} } { module_path: "mod.test/module", version: "v1.2.4", files: ({string: [byte]}) { "go.mod": ("module mod.com\n\ngo 1.12" as [byte]), "const.go": ("package module\n\nconst Answer = 43" as [byte]) } }, struct { module_path: string, version: string, files: {string: [byte]} } { module_path: "mod.test/nogomod", version: "v0.9.0", files: ({string: [byte]}) { "const.go": ("package module\n\nconst Other = \"Other\"" as [byte]) } } }
    let dir = t.temp_dir()
    defer os::remove_all(dir)
    for test in tests {
        {
            let mutable err = write_module_version(dir, test.module_path, test.version, test.files)
            if err != nil {
                t.fatal(err)
            }
        }
        let root_dir = filepath::join(dir, filepath::from_slash(test.module_path), "@v")
        let (gomod, mutable err_1) = os::read_file(filepath::join(root_dir, test.version + ".mod"))
        if err_1 != nil {
            t.fatal(err_1)
        }
        let (mutable want_mod, ok) = test.files["go.mod"]
        if not ok {
            want_mod = (("module " + test.module_path) as [byte])
        }
        {
            let (got, want) = ((gomod as string), (want_mod as string))
            if got != want {
                t.errorf("reading %s/@v/%s.mod: got %q, want %q", test.module_path, test.version, got, want)
            }
        }
        let (zr, _tmp) = zip::open_reader(filepath::join(root_dir, test.version + ".zip"))
        err_1 = _tmp
        if err_1 != nil {
            t.fatal(err_1)
        }
        defer zr.close()
        for zf in zr.reader.file {
            let (r, mutable err_2) = zf.open()
            if err_2 != nil {
                t.fatal(err_2)
            }
            defer r.close()
            let (content, _tmp_1) = io::read_all(r)
            err_2 = _tmp_1
            if err_2 != nil {
                t.fatal(err_2)
            }
            let name = strings::trim_prefix(zf.file_header.name, fmt::sprintf("%s@%s/", test.module_path, test.version))
            {
                let (got_1, want_1) = ((content as string), (test.files[name] as string))
                if got_1 != want_1 {
                    t.errorf("unzipping %q: got %q, want %q", zf.file_header.name, got_1, want_1)
                }
            }
            test.files.remove(name)
        }
        for (name_1, _) in test.files {
            t.errorf("file %q not present in the module zip", name_1)
        }
    }
    let lists = ([struct { module_path: string, want: string }]) { struct { module_path: string, want: string } { module_path: "mod.test/module", want: "v1.2.3\nv1.2.4\n" }, struct { module_path: string, want: string } { module_path: "mod.test/nogomod", want: "v0.9.0\n" } }
    for test_1 in lists {
        let fp = filepath::join(dir, filepath::from_slash(test_1.module_path), "@v", "list")
        let (list, mutable err_3) = os::read_file(fp)
        if err_3 != nil {
            t.fatal(err_3)
        }
        {
            let got_2 = (list as string)
            if got_2 != test_1.want {
                t.errorf("%q/@v/list: got %q, want %q", test_1.module_path, got_2, test_1.want)
            }
        }
    }
}
