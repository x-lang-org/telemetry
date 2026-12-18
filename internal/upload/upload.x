// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module upload

import bytes
import net.http
import os
import path.filepath
import regexp
import strings
import time
import "golang.org/x/telemetry/internal/telemetry"

let date_re = regexp::must_compile("(\\d\\d\\d\\d-\\d\\d-\\d\\d)[.]json$")
let date_format = telemetry::DATE_ONLY

// uploadReportDate returns the date component of the upload file name, or "" if the
// date was unmatched.
function (u: &Uploader).upload_report_date(fname: string) -> time::Time {
    let match = date_re.find_string_submatch(fname)
    if (match == nil) or (match.length() < 2) {
        u.logger.printf("malformed report name: missing date: %q", filepath::base(fname))
        return time::Time {}
    }
    let (d, err) = time::parse(date_format, match[1])
    if err != nil {
        u.logger.printf("malformed report name: bad date: %q", filepath::base(fname))
        return time::Time {}
    }
    return d
}

function (u: &Uploader).upload_report(fname: string) {
    let this_instant = u.start_time
    let today = this_instant.format(telemetry::DATE_ONLY)
    let match = date_re.find_string_submatch(fname)
    if (match == nil) or (match.length() < 2) {
        u.logger.printf("Report name %q missing date", filepath::base(fname))
    } else if match[1] > today {
        u.logger.printf("Report date for %q is later than today (%s)", filepath::base(fname), today)
        return
    }
    let (buf, err) = os::read_file(fname)
    if err != nil {
        u.logger.printf("%v reading %s", err, fname)
        return
    }
    if u.upload_report_contents(fname, buf) {
    }
}

// try to upload the report, 'true' if successful
function (u: &Uploader).upload_report_contents(fname: string, buf: [byte]) -> boolean {
    let mutable fdate = strings::trim_suffix(filepath::base(fname), ".json")
    fdate = fdate[fdate.length() - telemetry::DATE_ONLY.length()..]
    let newname = filepath::join(u.dir.upload_dir(), fdate + ".json")
    {
        let lockname = newname + ".lock"
        let (lockfile, err) = os::open_file(lockname, os::O_CREATE | os::O_EXCL, 0666)
        if err != nil {
            u.logger.printf("Failed to acquire lock %s: %v", lockname, err)
            return false
        }
        _ = lockfile.close()
        defer os::remove(lockname)
    }
    {
        let (_, err_1) = os::stat(newname)
        if err_1 == nil {
            u.logger.printf("After acquire: report already uploaded")
            _ = os::remove(fname)
            return false
        }
    }
    let endpoint = u.upload_server_url + "/" + fdate
    let b = bytes::new_reader(buf)
    let (resp, err_2) = http::post(endpoint, "application/json", b)
    if err_2 != nil {
        u.logger.printf("Error upload %s to %s: %v", filepath::base(fname), endpoint, err_2)
        return false
    }
    if resp.status_code != 200 {
        u.logger.printf("Failed to upload %s to %s: %s", filepath::base(fname), endpoint, resp.status)
        if (resp.status_code >= 400) and (resp.status_code < 500) {
            let err_3 = os::remove(fname)
            if err_3 == nil {
                u.logger.printf("Removed local/%s", filepath::base(fname))
            } else {
                u.logger.printf("Error removing local/%s: %v", filepath::base(fname), err_3)
            }
        }
        return false
    }
    {
        let err_4 = os::write_file(newname, buf, 0644)
        if err_4 == nil {
            os::remove(fname)
        }
    }
    u.logger.printf("Uploaded %s to %q", fdate + ".json", endpoint)
    return true
}
