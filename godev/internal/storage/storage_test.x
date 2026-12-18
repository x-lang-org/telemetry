// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module storage

import context
import encoding.json
import errors
import testing
import "github.com/google/go-cmp/cmp"

struct Jsondata {
    export tars: string `json:"Tars" xml:"Tars,xdefault"`,
    export case: string `json:"Case" xml:"Case,xdefault"`,
    export kipp: {string: integer} `json:"Kipp" xml:"Kipp,xdefault"`,
}

let write_data = Jsondata { tars: "foo", case: "bar", kipp: ({string: integer}) { "plex": 0 } }

export function test_fs_store(t: &testing::T) {
    let ctx = context::background()
    let (s, err) = new_fs_bucket(ctx, t.temp_dir(), "test-bucket")
    if err != nil {
        t.fatal(err)
    }
    run_test(t, ctx, s)
    for invalid in ([string]) { "../escape", "a/../../escape", "/abs" } {
        {
            let err_1 = write(ctx, s, invalid, write_data)
            if err_1 == nil {
                t.errorf("write(%q) succeeded, want error", invalid)
            }
        }
        {
            let (_, err_2) = read(ctx, s, invalid)
            if err_2 == nil {
                t.errorf("read(%q) succeeded, want error", invalid)
            }
        }
    }
}

function run_test(t: &testing::T, ctx: context::Context, s: BucketHandle) {
    {
        let mutable err = write(ctx, s, "prefix/test-object", write_data)
        if err != nil {
            t.fatal(err)
        }
    }
    let (read_data, mutable err_1) = read(ctx, s, "prefix/test-object")
    if err_1 != nil {
        t.fatal(err_1)
    }
    {
        let diff = cmp::diff(write_data, read_data)
        if diff != "" {
            t.errorf("data write read mismatch (-wrote +read):\n%s", diff)
        }
    }
    {
        err_1 = write(ctx, s, "other-prefix/test-object-2", write_data)
        if err_1 != nil {
            t.fatal(err_1)
        }
    }
    let mutable it = s.objects(ctx, "prefix")
    let mutable list1: [string] = nil
    loop {
        let (elem, mutable err_2) = it.next()
        if errors::is(err_2, err_object_iterator_done) {
            break
        }
        if err_2 != nil {
            t.fatal(err_2)
        }
        list1 = list1.appending(elem)
    }
    {
        let diff_1 = cmp::diff(list1, ([string]) { "prefix/test-object" })
        if diff_1 != "" {
            t.errorf("Objects() mismatch (-want +got):\n%s", diff_1)
        }
    }
    it = s.objects(ctx, "prefix/test")
    let mutable list2: [string] = nil
    loop {
        let (elem_1, mutable err_3) = it.next()
        if errors::is(err_3, err_object_iterator_done) {
            break
        }
        if err_3 != nil {
            t.fatal(err_3)
        }
        list2 = list2.appending(elem_1)
    }
    {
        let diff_2 = cmp::diff(list2, ([string]) { "prefix/test-object" })
        if diff_2 != "" {
            t.errorf("Objects() mismatch (-want +got):\n%s", diff_2)
        }
    }
    let copy_data = Jsondata { tars: "foo", case: "bar", kipp: ({string: integer}) { "copy": 1 } }
    {
        let mutable err_4 = write(ctx, s, "prefix/source-file", copy_data)
        if err_4 != nil {
            t.fatal(err_4)
        }
    }
    {
        let mutable err_5 = copy(ctx, s.object("prefix/dest-file"), s.object("prefix/source-file"))
        if err_5 != nil {
            t.errorf("Copy() should not return err: %v", err_5)
        }
    }
    let (mutable got, _tmp) = read(ctx, s, "prefix/dest-file")
    err_1 = _tmp
    if err_1 != nil {
        t.fatal(err_1)
    }
    {
        let diff_3 = cmp::diff(copy_data, got)
        if diff_3 != "" {
            t.errorf("data write read mismatch (-wrote +read):\n%s", diff_3)
        }
    }
    {
        let mutable err_6 = copy(ctx, s.object("prefix/dest-file"), s.object("prefix/source-file"))
        if err_6 != nil {
            t.errorf("Copy() should not return err: %v", err_6)
        }
    }
    (got, err_1) = read(ctx, s, "prefix/dest-file")
    if err_1 != nil {
        t.fatal(err_1)
    }
    {
        let diff_4 = cmp::diff(copy_data, got)
        if diff_4 != "" {
            t.errorf("data write read mismatch (-wrote +read):\n%s", diff_4)
        }
    }
}

function write(ctx: context::Context, s: BucketHandle, object: string, data: any) -> Error {
    let (obj, err) = s.object(object).new_writer(ctx)
    if err != nil {
        return err
    }
    {
        let err_1 = json::new_encoder(obj).encode(data)
        if err_1 != nil {
            return err_1
        }
    }
    return obj.close()
}

function read(ctx: context::Context, s: BucketHandle, object: string) -> (any, Error) {
    let (obj, err) = s.object(object).new_reader(ctx)
    if err != nil {
        return (nil, err)
    }
    let data: Jsondata = Jsondata {}
    {
        let err_1 = json::new_decoder(obj).decode(&data)
        if err_1 != nil {
            return (nil, err_1)
        }
    }
    {
        let err_2 = obj.close()
        if err_2 != nil {
            return (nil, err_2)
        }
    }
    return (data, nil)
}
