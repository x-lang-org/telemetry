// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module upload

import os
import path.filepath
import strings

// files to handle
struct Work {
    countfiles: [string],
    readyfiles: [string],
    uploaded: {string: boolean},
}

// find all the files that look like counter files or reports
// that need to be uploaded. (There may be unexpected leftover files
// and uploading is supposed to be idempotent.)
function (u: &Uploader).find_work() -> Work {
    let (localdir, uploaddir) = (u.dir.local_dir(), u.dir.upload_dir())
    let mutable ans: Work = Work {}
    let (mutable fis, mutable err) = os::read_dir(localdir)
    if err != nil {
        u.logger.printf("Could not find work: failed to read local dir %s: %v", localdir, err)
        return ans
    }
    let (mode, asof) = u.dir.mode()
    u.logger.printf("Finding work: mode %s asof %s", mode, asof)
    for fi in fis {
        if strings::has_suffix(fi.name(), ".v1.count") {
            let fname = filepath::join(localdir, fi.name())
            let (_, expiry, mutable err_1) = u.counter_date_span(fname)
            when {
                (err_1 != nil) => {
                    u.logger.printf("Error reading expiry for count file %s: %v", fi.name(), err_1)
                }
                expiry.after(u.start_time) => {
                    u.logger.printf("Skipping count file %s: still active", fi.name())
                }
                _ => {
                    u.logger.printf("Collecting count file %s", fi.name())
                    ans.countfiles = ans.countfiles.appending(fname)
                }
            }
        } else if strings::has_prefix(fi.name(), "local.") {
        } else if strings::has_suffix(fi.name(), ".json") and (mode == "on") {
            let report_date = u.upload_report_date(fi.name())
            if not asof.is_zero() and not report_date.is_zero() {
                if asof.before(report_date) {
                    u.logger.printf("Uploadable: %s", fi.name())
                    ans.readyfiles = ans.readyfiles.appending(filepath::join(localdir, fi.name()))
                }
            } else {
                u.logger.printf("Uploadable (missing date): %s", fi.name())
                ans.readyfiles = ans.readyfiles.appending(filepath::join(localdir, fi.name()))
            }
        }
    }
    (fis, err) = os::read_dir(uploaddir)
    if err != nil {
        os::mkdir_all(uploaddir, 0777)
        return ans
    }
    ans.uploaded = ({string: boolean})::new()
    for fi_1 in fis {
        if strings::has_suffix(fi_1.name(), ".json") {
            u.logger.printf("Already uploaded: %s", fi_1.name())
            ans.uploaded[fi_1.name()] = true
        }
    }
    return ans
}
