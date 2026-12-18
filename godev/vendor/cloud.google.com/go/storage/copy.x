// Copyright 2016 Google LLC
//
// Licensed under the Apache License, Version 2.0 (the "License");
// you may not use this file except in compliance with the License.
// You may obtain a copy of the License at
//
//      http://www.apache.org/licenses/LICENSE-2.0
//
// Unless required by applicable law or agreed to in writing, software
// distributed under the License is distributed on an "AS IS" BASIS,
// WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
// See the License for the specific language governing permissions and
// limitations under the License.

module storage

import context
import errors
import fmt
import "cloud.google.com/go/internal/trace"

// CopierFrom creates a Copier that can copy src to dst.
// You can immediately call Run on the returned Copier, or
// you can configure it first.
//
// For Requester Pays buckets, the user project of dst is billed, unless it is empty,
// in which case the user project of src is billed.
export function (dst: &ObjectHandle).copier_from(src: &ObjectHandle) -> &Copier {
    return &Copier { dst: dst, src: src }
}

// A Copier copies a source object to a destination.
export struct Copier {
    export ObjectAttrs,
    export rewrite_token: string `json:"RewriteToken" xml:"RewriteToken,xdefault"`,
    export progress_func: (copied_bytes: uint64, total_bytes: uint64) -> unit `json:"ProgressFunc" xml:"ProgressFunc,xdefault"`,
    export destination_kms_key_name: string `json:"DestinationKMSKeyName" xml:"DestinationKMSKeyName,xdefault"`,
    dst: &ObjectHandle,
    src: &ObjectHandle,
    max_bytes_rewritten_per_call: int64,
}

// Run performs the copy.
export function (mutable c: &Copier).run(mutable ctx: context::Context) -> (&ObjectAttrs, Error) {
    let mutable attrs: &ObjectAttrs = nil
    let mutable err: Error = nil
    function() {
        ctx = trace::start_span(ctx, "cloud.google.com/go/storage.Copier.Run")
        defer function() {
            trace::end_span(ctx, err)
        }()
        {
            let err_1 = c.src.validate()
            if err_1 != nil {
                (attrs, err) = (nil, err_1)
                return
            }
        }
        {
            let err_2 = c.dst.validate()
            if err_2 != nil {
                (attrs, err) = (nil, err_2)
                return
            }
        }
        if (c.destination_kms_key_name != "") and (c.dst.encryption_key != nil) {
            (attrs, err) = (nil, errors::new("storage: cannot use DestinationKMSKeyName with a customer-supplied encryption key"))
            return
        }
        if c.dst.gen != DEFAULT_GEN {
            (attrs, err) = (nil, fmt::errorf("storage: generation cannot be specified on copy destination, got %v", c.dst.gen))
            return
        }
        let mutable req = &RewriteObjectRequest { src_object: SourceObject { name: c.src.object, bucket: c.src.bucket, gen: c.src.gen, conds: c.src.conds, encryption_key: c.src.encryption_key }, dst_object: DestinationObject { name: c.dst.object, bucket: c.dst.bucket, conds: c.dst.conds, attrs: &c.ObjectAttrs, encryption_key: c.dst.encryption_key, key_name: c.destination_kms_key_name }, predefined_acl: c.predefined_acl, token: c.rewrite_token, max_bytes_rewritten_per_call: c.max_bytes_rewritten_per_call }
        let is_idempotent = (c.dst.conds != nil) and ((c.dst.conds.generation_match != 0) or c.dst.conds.does_not_exist)
        let mutable user_project: string = ""
        if c.dst.user_project != "" {
            user_project = c.dst.user_project
        } else if c.src.user_project != "" {
            user_project = c.src.user_project
        }
        let opts = make_storage_opts(is_idempotent, c.dst.retry, user_project)
        loop {
            let (res, err_3) = c.dst.c.tc.rewrite_object(ctx, req, opts...)
            if err_3 != nil {
                (attrs, err) = (nil, err_3)
                return
            }
            c.rewrite_token = res.token
            req.token = res.token
            if c.progress_func != nil {
                c.progress_func((res.written as uint64), (res.size as uint64))
            }
            if res.done {
                (attrs, err) = (res.resource, nil)
                return
            }
        }
    }()
    return (attrs, err)
}

// ComposerFrom creates a Composer that can compose srcs into dst.
// You can immediately call Run on the returned Composer, or you can
// configure it first.
//
// The encryption key for the destination object will be used to decrypt all
// source objects and encrypt the destination object. It is an error
// to specify an encryption key for any of the source objects.
export function (dst: &ObjectHandle).composer_from(srcs: [&ObjectHandle]...) -> &Composer {
    return &Composer { dst: dst, srcs: srcs }
}

// A Composer composes source objects into a destination object.
//
// For Requester Pays buckets, the user project of dst is billed.
export struct Composer {
    export ObjectAttrs,
    export send_crc32_c: boolean `json:"SendCRC32C" xml:"SendCRC32C,xdefault"`,
    dst: &ObjectHandle,
    srcs: [&ObjectHandle],
}

// Run performs the compose operation.
export function (c: &Composer).run(mutable ctx: context::Context) -> (&ObjectAttrs, Error) {
    let mutable attrs: &ObjectAttrs = nil
    let mutable err: Error = nil
    function() {
        ctx = trace::start_span(ctx, "cloud.google.com/go/storage.Composer.Run")
        defer function() {
            trace::end_span(ctx, err)
        }()
        {
            let err_1 = c.dst.validate()
            if err_1 != nil {
                (attrs, err) = (nil, err_1)
                return
            }
        }
        if c.dst.gen != DEFAULT_GEN {
            (attrs, err) = (nil, fmt::errorf("storage: generation cannot be specified on compose destination, got %v", c.dst.gen))
            return
        }
        if c.srcs.length() == 0 {
            (attrs, err) = (nil, errors::new("storage: at least one source object must be specified"))
            return
        }
        for src in c.srcs {
            {
                let err_2 = src.validate()
                if err_2 != nil {
                    (attrs, err) = (nil, err_2)
                    return
                }
            }
            if src.bucket != c.dst.bucket {
                (attrs, err) = (nil, fmt::errorf("storage: all source objects must be in bucket %q, found %q", c.dst.bucket, src.bucket))
                return
            }
            if src.encryption_key != nil {
                (attrs, err) = (nil, fmt::errorf("storage: compose source %s.%s must not have encryption key", src.bucket, src.object))
                return
            }
        }
        let mutable req = &ComposeObjectRequest { dst_bucket: c.dst.bucket, predefined_acl: c.predefined_acl, send_crc32_c: c.send_crc32_c }
        req.dst_object = DestinationObject { name: c.dst.object, bucket: c.dst.bucket, conds: c.dst.conds, attrs: &c.ObjectAttrs, encryption_key: c.dst.encryption_key }
        for src_1 in c.srcs {
            let s = SourceObject { name: src_1.object, bucket: src_1.bucket, gen: src_1.gen, conds: src_1.conds }
            req.srcs = req.srcs.appending(s)
        }
        let is_idempotent = (c.dst.conds != nil) and ((c.dst.conds.generation_match != 0) or c.dst.conds.does_not_exist)
        let opts = make_storage_opts(is_idempotent, c.dst.retry, c.dst.user_project)
        (attrs, err) = c.dst.c.tc.compose_object(ctx, req, opts...)
        return
    }()
    return (attrs, err)
}
