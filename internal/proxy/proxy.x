// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Package proxy provides functions for writing module data to a directory
// in proxy format, so that it can be used as a module proxy by setting
// GOPROXY="file://<dir>".
// This is copied from golang.org/x/tools/gopls/internal/{proxydir,proxy}.

module proxy

import archive.zip
import fmt
import io
import os
import path.filepath
import strings
import "golang.org/x/mod/module" as module_val

// WriteProxy creates a new proxy file tree using the provided content,
// and returns its URL.
export function write_proxy(tmpdir: string, files: {string: [byte]}) -> (string, Error) {
    struct ModuleVersion {
        module_path: string,
        version: string,
    }
    let mutable files_by_module = ({ModuleVersion: {string: [byte]}})::new()
    for (name, data) in files {
        let (module_path, version, suffix) = split_module_version_path(name)
        let mv = ModuleVersion { module_path: module_path, version: version }
        {
            let (_, ok) = files_by_module[mv]
            if not ok {
                files_by_module[mv] = ({string: [byte]})::new()
            }
        }
        files_by_module[mv][suffix] = data
    }
    for (mv_1, files_1) in files_by_module {
        {
            let err = write_module_version(tmpdir, mv_1.module_path, mv_1.version, files_1)
            if err != nil {
                return ("", fmt::errorf("error writing %s@%s: %v", mv_1.module_path, mv_1.version, err))
            }
        }
    }
    return (to_url(tmpdir), nil)
}

// splitModuleVersionPath extracts module information from files stored in the
// directory structure modulePath@version/suffix.
// For example:
//
//	splitModuleVersionPath("mod.com@v1.2.3/package") = ("mod.com", "v1.2.3", "package")
function split_module_version_path(path: string) -> (string, string, string) {
    let parts = strings::split(path, "/")
    let mutable module_path_parts: [string] = nil
    for (i, p) in parts {
        if strings::contains(p, "@") {
            let mv = strings::split_n(p, "@", 2)
            module_path_parts = module_path_parts.appending(mv[0])
            return (strings::join(module_path_parts, "/"), mv[1], strings::join(parts[i + 1..], "/"))
        }
        module_path_parts = module_path_parts.appending(p)
    }
    return (path, "", "")
}

// writeModuleVersion creates a directory in the proxy dir for a module.
function write_module_version(root_dir: string, mod: string, ver: string, files: {string: [byte]}) -> Error {
    let mutable rerr: Error = nil
    function() {
        let dir = filepath::join(root_dir, mod, "@v")
        {
            let mutable err = os::mkdir_all(dir, 0755)
            if err != nil {
                rerr = err
                return
            }
        }
        let (mutable f, mutable err_1) = os::open_file(filepath::join(dir, "list"), os::O_APPEND | os::O_CREATE | os::O_WRONLY, 0644)
        if err_1 != nil {
            rerr = err_1
            return
        }
        defer check_close("list file", f, &rerr)
        {
            let (_, mutable err_2) = f.write_string(ver + "\n")
            if err_2 != nil {
                rerr = err_2
                return
            }
        }
        let (mutable mod_contents, ok) = files["go.mod"]
        if not ok {
            mod_contents = (("module " + mod) as [byte])
        }
        {
            let mutable err_3 = os::write_file(filepath::join(dir, ver + ".mod"), mod_contents, 0644)
            if err_3 != nil {
                rerr = err_3
                return
            }
        }
        let info_contents = (fmt::sprintf("{\"Version\": \"%v\", \"Time\":\"2017-12-14T13:08:43Z\"}", ver) as [byte])
        {
            let mutable err_4 = os::write_file(filepath::join(dir, ver + ".info"), info_contents, 0644)
            if err_4 != nil {
                rerr = err_4
                return
            }
        }
        (f, err_1) = os::open_file(filepath::join(dir, ver + ".zip"), os::O_CREATE | os::O_WRONLY, 0644)
        if err_1 != nil {
            rerr = err_1
            return
        }
        defer check_close("zip file", f, &rerr)
        let z = zip::new_writer(f)
        defer check_close("zip writer", z, &rerr)
        for (name, contents) in files {
            let (zf, mutable err_5) = z.create(mod + "@" + ver + "/" + name)
            if err_5 != nil {
                rerr = err_5
                return
            }
            {
                let (_, mutable err_6) = zf.write(contents)
                if err_6 != nil {
                    rerr = err_6
                    return
                }
            }
        }
        if module_val::is_pseudo_version(ver) {
            let latest_file = filepath::join(root_dir, mod, "@latest")
            {
                let mutable err_7 = os::write_file(latest_file, info_contents, 0644)
                if err_7 != nil {
                    rerr = err_7
                    return
                }
            }
        }
        rerr = nil
        return
    }()
    return rerr
}

function check_close(name: string, closer: io::Closer, err: &Error) {
    {
        let cerr = closer.close()
        if (cerr != nil) and (*err == nil) {
            *err = fmt::errorf("closing %s: %v", name, cerr)
        }
    }
}

// toURL returns the file uri for a proxy directory.
function to_url(dir: string) -> string {
    let mutable path = filepath::to_slash(dir)
    if not strings::has_prefix(path, "/") {
        path = "/" + path
    }
    return "file://" + path
}
