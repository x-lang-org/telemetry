// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Package storage provides an interface and types for reading and writing
// files to Cloud Storage or a filesystem.

module storage

import context
import errors
import fmt
import io
import io.fs
import os
import path.filepath
import strings
import "cloud.google.com/go/storage"
import "google.golang.org/api/iterator"

let _: BucketHandle = &GCSBucket {}
let _: BucketHandle = &FSBucket {}

export let err_object_iterator_done = errors::new("object iterator done")
export let err_object_not_exist = errors::new("object not exist")

export interface BucketHandle {
    function object(name: string) -> ObjectHandle
    function objects(ctx: context::Context, prefix: string) -> ObjectIterator
    function uri() -> string
}

export interface ObjectHandle {
    function new_reader(ctx: context::Context) -> (io::ReadCloser, Error)
    function new_writer(ctx: context::Context) -> (io::WriteCloser, Error)
}

export interface ObjectIterator {
    function next() -> (string, Error)
}

export struct GCSBucket {
    export &storage::BucketHandle,
    url: string,
}

// Copy read the content from the source and write the content to the
// destination.
export function copy(ctx: context::Context, dst: ObjectHandle, src: ObjectHandle) -> Error {
    let (src_gcs, src_ok) = try_as<&GCSObject>(src)
    let (dst_gcs, dst_ok) = try_as<&GCSObject>(dst)
    if src_ok and dst_ok {
        {
            let (_, mutable err) = dst_gcs.copier_from(src_gcs.ObjectHandle).run(ctx)
            if err != nil {
                return fmt::errorf("failed to use gcs copier to copy from %s to %s: %w", src_gcs.object_name(), dst_gcs.object_name(), err)
            }
        }
        return nil
    }
    let (reader, mutable err_1) = src.new_reader(ctx)
    if err_1 != nil {
        return fmt::errorf("failed to create reader for source: %w", err_1)
    }
    defer reader.close()
    let (writer, _tmp) = dst.new_writer(ctx)
    err_1 = _tmp
    if err_1 != nil {
        return fmt::errorf("failed to create writer for destination: %w", err_1)
    }
    defer writer.close()
    {
        let (_, mutable err_2) = io::copy(writer, reader)
        if err_2 != nil {
            return err_2
        }
    }
    return nil
}

export function new_gcs_bucket(ctx: context::Context, project: string, bucket: string) -> (BucketHandle, Error) {
    let (client, mutable err) = storage::new_client(ctx)
    if err != nil {
        return (nil, err)
    }
    let bkt = client.bucket(bucket)
    (_, err) = bkt.attrs(ctx)
    if err != nil {
        {
            let mutable err_1 = bkt.create(ctx, project, nil)
            if err_1 != nil {
                return (nil, err_1)
            }
        }
    }
    let url = "https://storage.googleapis.com/" + bucket
    return (&GCSBucket { BucketHandle: bkt, url: url }, nil)
}

export function (b: &GCSBucket).object(name: string) -> ObjectHandle {
    return new_gcs_object(b, name)
}

export struct GCSObject {
    export &storage::ObjectHandle,
}

export function new_gcs_object(b: &GCSBucket, name: string) -> ObjectHandle {
    return &GCSObject { ObjectHandle: b.BucketHandle.object(name) }
}

export function (o: &GCSObject).new_reader(ctx: context::Context) -> (io::ReadCloser, Error) {
    let (r, err) = o.ObjectHandle.new_reader(ctx)
    if errors::is(err, storage::err_object_not_exist) {
        return (nil, err_object_not_exist)
    }
    return (r, err)
}

export function (o: &GCSObject).new_writer(ctx: context::Context) -> (io::WriteCloser, Error) {
    return (o.ObjectHandle.new_writer(ctx), nil)
}

export function (b: &GCSBucket).objects(ctx: context::Context, prefix: string) -> ObjectIterator {
    return &GCSObjectIterator { ObjectIterator: b.BucketHandle.objects(ctx, &storage::Query { prefix: prefix }) }
}

export struct GCSObjectIterator {
    export &storage::ObjectIterator,
}

export function (it: &GCSObjectIterator).next() -> (string, Error) {
    let mutable err: Error = nil
    _ = err
    let (o, _tmp) = it.ObjectIterator.next()
    err = _tmp
    if errors::is(err, iterator::done) {
        return ("", err_object_iterator_done)
    }
    if err != nil {
        return ("", err)
    }
    return (o.name, nil)
}

export function (b: &GCSBucket).uri() -> string {
    return b.url
}

export struct FSBucket {
    dir: string,
    bucket: string,
    uri_field: string,
}

export function new_fs_bucket(ctx: context::Context, dir: string, bucket: string) -> (BucketHandle, Error) {
    {
        let err = os::mkdir_all(filepath::join(dir, bucket), os::MODE_PERM)
        if err != nil {
            return (nil, err)
        }
    }
    let (uri, err_1) = filepath::abs(filepath::join(dir, filepath::clean(bucket)))
    if err_1 != nil {
        return (nil, err_1)
    }
    return (&FSBucket { dir: dir, bucket: bucket, uri_field: uri }, nil)
}

export function (b: &FSBucket).object(name: string) -> ObjectHandle {
    return new_fs_object(b, name)
}

export struct FSObject {
    filename_field: string,
    err: Error,
}

export function new_fs_object(b: &FSBucket, name: string) -> ObjectHandle {
    let (local_name, err) = filepath::localize(name)
    if err != nil {
        return &FSObject { err: fmt::errorf("invalid object name %q: %w", name, err) }
    }
    let filename = filepath::join(b.dir, b.bucket, local_name)
    return &FSObject { filename_field: filename }
}

export function (o: &FSObject).filename() -> string {
    return o.filename_field
}

export function (o: &FSObject).new_reader(ctx: context::Context) -> (io::ReadCloser, Error) {
    if o.err != nil {
        return (nil, o.err)
    }
    let (r, err) = os::open(o.filename_field)
    if errors::is(err, os::err_not_exist) {
        return (nil, err_object_not_exist)
    }
    return (r, err)
}

export function (o: &FSObject).new_writer(ctx: context::Context) -> (io::WriteCloser, Error) {
    if o.err != nil {
        return (nil, o.err)
    }
    {
        let err = os::mkdir_all(filepath::dir(o.filename_field), os::MODE_PERM)
        if err != nil {
            return (nil, err)
        }
    }
    return os::create(o.filename_field)
}

export function (b: &FSBucket).objects(ctx: context::Context, prefix: string) -> ObjectIterator {
    let mutable names: [string] = nil
    let err_1 = fs::walk_dir(os::dir_fs(filepath::join(b.dir, b.bucket)), ".", function(path: string, d: fs::DirEntry, err: Error) -> Error {
        if d.is_dir() {
            return nil
        }
        let name = filepath::to_slash(path)
        if strings::has_prefix(name, prefix) {
            names = names.appending(name)
        }
        return nil
    })
    return &FSObjectIterator { names: names, err: err_1, index: 0 }
}

export struct FSObjectIterator {
    names: [string],
    err: Error,
    index: integer,
}

export function (mutable it: &FSObjectIterator).next() -> (string, Error) {
    let mutable name: string = ""
    _ = name
    if it.index >= it.names.length() {
        return ("", err_object_iterator_done)
    }
    name = it.names[it.index]
    it.index += 1
    return (name, nil)
}

export function (b: &FSBucket).uri() -> string {
    return b.uri_field
}
