// Copyright 2022 Google LLC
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
import encoding.base64
import errors
import fmt
import io
import io.ioutil
import net.http
import net.url
import os
import reflect
import strconv
import strings
import time
import "cloud.google.com/go/iam/apiv1/iampb"
import "cloud.google.com/go/internal/optional"
import "cloud.google.com/go/internal/trace"
import "golang.org/x/oauth2/google"
import "google.golang.org/api/googleapi"
import "google.golang.org/api/iterator"
import "google.golang.org/api/option"
import "google.golang.org/api/option/internaloption"
import "google.golang.org/api/storage/v1" as raw
import "google.golang.org/api/transport"
import "google.golang.org/api/transport/http" as htransport

// httpStorageClient is the HTTP-JSON API implementation of the transport-agnostic
// storageClient interface.
//
// This is an experimental API and not intended for public use.
struct HttpStorageClient {
    creds: &google::Credentials,
    hc: &http::Client,
    read_host: string,
    raw: &raw::Service,
    scheme: string,
    settings: &Settings,
    config: &StorageConfig,
}

// newHTTPStorageClient initializes a new storageClient that uses the HTTP-JSON
// Storage API.
//
// This is an experimental API and not intended for public use.
function new_http_storage_client(ctx: context::Context, opts: [StorageOption]...) -> (StorageClient, Error) {
    let mutable s = init_settings(opts...)
    let mutable o = s.client_option
    let config = new_storage_config(o...)
    let mutable creds: &google::Credentials = nil
    {
        let host = os::getenv("STORAGE_EMULATOR_HOST")
        if host == "" {
            o = ([option::ClientOption]) { option::with_scopes(SCOPE_FULL_CONTROL, "https://www.googleapis.com/auth/cloud-platform"), option::with_user_agent(user_agent) }.extend(o)
            o = o.appending(internaloption::with_default_endpoint("https://storage.googleapis.com/storage/v1/"))
            o = o.appending(internaloption::with_default_mtls_endpoint("https://storage.mtls.googleapis.com/storage/v1/"))
            let (c, mutable err) = transport::creds(ctx, o...)
            if err == nil {
                creds = c
                o = o.appending(internaloption::with_credentials(creds))
            }
        } else {
            let mutable host_url: &url::URL = nil
            if strings::contains(host, "://") {
                let (h, mutable err_1) = url::parse(host)
                if err_1 != nil {
                    return (nil, err_1)
                }
                host_url = h
            } else {
                host_url = &url::URL { scheme: "http", host: host }
            }
            host_url.path = "storage/v1/"
            let endpoint = host_url.string()
            o = ([option::ClientOption]) { option::without_authentication() }.extend(o)
            o = o.appending(internaloption::with_default_endpoint(endpoint))
            o = o.appending(internaloption::with_default_mtls_endpoint(endpoint))
        }
    }
    s.client_option = o
    let (hc, ep, mutable err_2) = htransport::new_client(ctx, s.client_option...)
    if err_2 != nil {
        return (nil, fmt::errorf("dialing: %w", err_2))
    }
    let (raw_service, _tmp) = raw::new_service(ctx, option::with_endpoint(ep), option::with_http_client(hc))
    err_2 = _tmp
    if err_2 != nil {
        return (nil, fmt::errorf("storage client: %w", err_2))
    }
    let (u, _tmp_1) = url::parse(ep)
    err_2 = _tmp_1
    if err_2 != nil {
        return (nil, fmt::errorf("supplied endpoint %q is not valid: %w", ep, err_2))
    }
    return (&HttpStorageClient { creds: creds, hc: hc, read_host: u.host, raw: raw_service, scheme: u.scheme, settings: s, config: &config }, nil)
}

export function (c: &HttpStorageClient).close() -> Error {
    c.hc.close_idle_connections()
    return nil
}

export function (c: &HttpStorageClient).get_service_account(ctx: context::Context, project: string, opts: [StorageOption]...) -> (string, Error) {
    let s = call_settings(c.settings, opts...)
    let call = c.raw.projects.service_account.get(project)
    let mutable res: &raw::ServiceAccount = nil
    let mutable err_1 = run(ctx, function() -> Error {
        let mutable err: Error = nil
        (res, err) = call.context(ctx).do()
        return err
    }, s.retry, s.idempotent, set_retry_header_http(call))
    if err_1 != nil {
        return ("", err_1)
    }
    return (res.email_address, nil)
}

export function (c: &HttpStorageClient).create_bucket(ctx: context::Context, project: string, bucket: string, attrs: &BucketAttrs, opts: [StorageOption]...) -> (&BucketAttrs, Error) {
    let s = call_settings(c.settings, opts...)
    let mutable bkt: &raw::Bucket = nil
    if attrs != nil {
        bkt = attrs.to_raw_bucket()
    } else {
        bkt = &raw::Bucket {}
    }
    bkt.name = bucket
    if (bkt.location == "") and (bkt.lifecycle != nil) {
        bkt.location = "US"
    }
    let req = c.raw.buckets.insert(project, bkt)
    set_client_header(req.header())
    if (attrs != nil) and (attrs.predefined_acl != "") {
        req.predefined_acl(attrs.predefined_acl)
    }
    if (attrs != nil) and (attrs.predefined_default_object_acl != "") {
        req.predefined_default_object_acl(attrs.predefined_default_object_acl)
    }
    let mutable battrs: &BucketAttrs = nil
    let mutable err_1 = run(ctx, function() -> Error {
        let (b, mutable err) = req.context(ctx).do()
        if err != nil {
            return err
        }
        (battrs, err) = new_bucket(b)
        return err
    }, s.retry, s.idempotent, set_retry_header_http(req))
    return (battrs, err_1)
}

export function (c: &HttpStorageClient).list_buckets(ctx: context::Context, project: string, opts: [StorageOption]...) -> &BucketIterator {
    let s = call_settings(c.settings, opts...)
    let mutable it = &BucketIterator { ctx: ctx, project_id: project }
    let fetch = function(page_size: integer, page_token: string) -> (string, Error) {
        let mutable err: Error = nil
        _ = err
        let req = c.raw.buckets.list(it.project_id)
        set_client_header(req.header())
        req.projection("full")
        req.prefix(it.prefix)
        req.page_token(page_token)
        if page_size > 0 {
            req.max_results((page_size as int64))
        }
        let mutable resp: &raw::Buckets = nil
        err = run(it.ctx, function() -> Error {
            (resp, err) = req.context(it.ctx).do()
            return err
        }, s.retry, s.idempotent, set_retry_header_http(req))
        if err != nil {
            return ("", err)
        }
        for item in resp.items {
            let (b, mutable err_1) = new_bucket(item)
            if err_1 != nil {
                return ("", err_1)
            }
            it.buckets = it.buckets.appending(b)
        }
        return (resp.next_page_token, nil)
    }
    (it.page_info_field, it.next_func) = iterator::new_page_info_1(fetch, function() -> integer {
        return it.buckets.length()
    }, function() -> any {
        let b_1 = it.buckets
        it.buckets = nil
        return b_1
    })
    return it
}

export function (c: &HttpStorageClient).delete_bucket(ctx: context::Context, bucket: string, conds: &BucketConditions, opts: [StorageOption]...) -> Error {
    let s = call_settings(c.settings, opts...)
    let req = c.raw.buckets.delete(bucket)
    set_client_header(req.header())
    {
        let err = apply_bucket_conds("httpStorageClient.DeleteBucket", conds, req)
        if err != nil {
            return err
        }
    }
    if s.user_project != "" {
        req.user_project(s.user_project)
    }
    return run(ctx, function() -> Error {
        return req.context(ctx).do()
    }, s.retry, s.idempotent, set_retry_header_http(req))
}

export function (c: &HttpStorageClient).get_bucket(ctx: context::Context, bucket: string, conds: &BucketConditions, opts: [StorageOption]...) -> (&BucketAttrs, Error) {
    let s = call_settings(c.settings, opts...)
    let req = c.raw.buckets.get(bucket).projection("full")
    set_client_header(req.header())
    let mutable err = apply_bucket_conds("httpStorageClient.GetBucket", conds, req)
    if err != nil {
        return (nil, err)
    }
    if s.user_project != "" {
        req.user_project(s.user_project)
    }
    let mutable resp: &raw::Bucket = nil
    err = run(ctx, function() -> Error {
        (resp, err) = req.context(ctx).do()
        return err
    }, s.retry, s.idempotent, set_retry_header_http(req))
    let e: &googleapi::ErrorValue = nil
    {
        let ok = errors::as(err, &e)
        if ok and (e.code == http::STATUS_NOT_FOUND) {
            return (nil, err_bucket_not_exist)
        }
    }
    if err != nil {
        return (nil, err)
    }
    return new_bucket(resp)
}

export function (c: &HttpStorageClient).update_bucket(ctx: context::Context, bucket: string, uattrs: &BucketAttrsToUpdate, conds: &BucketConditions, opts: [StorageOption]...) -> (&BucketAttrs, Error) {
    let s = call_settings(c.settings, opts...)
    let rb = uattrs.to_raw_bucket()
    let req = c.raw.buckets.patch(bucket, rb).projection("full")
    set_client_header(req.header())
    let mutable err = apply_bucket_conds("httpStorageClient.UpdateBucket", conds, req)
    if err != nil {
        return (nil, err)
    }
    if s.user_project != "" {
        req.user_project(s.user_project)
    }
    if (uattrs != nil) and (uattrs.predefined_acl != "") {
        req.predefined_acl(uattrs.predefined_acl)
    }
    if (uattrs != nil) and (uattrs.predefined_default_object_acl != "") {
        req.predefined_default_object_acl(uattrs.predefined_default_object_acl)
    }
    let mutable raw_bucket: &raw::Bucket = nil
    err = run(ctx, function() -> Error {
        (raw_bucket, err) = req.context(ctx).do()
        return err
    }, s.retry, s.idempotent, set_retry_header_http(req))
    if err != nil {
        return (nil, err)
    }
    return new_bucket(raw_bucket)
}

export function (c: &HttpStorageClient).lock_bucket_retention_policy(ctx: context::Context, bucket: string, conds: &BucketConditions, opts: [StorageOption]...) -> Error {
    let s = call_settings(c.settings, opts...)
    let mutable metageneration: int64 = 0
    if conds != nil {
        metageneration = conds.metageneration_match
    }
    let req = c.raw.buckets.lock_retention_policy(bucket, metageneration)
    return run(ctx, function() -> Error {
        let (_, err) = req.context(ctx).do()
        return err
    }, s.retry, s.idempotent, set_retry_header_http(req))
}

export function (c: &HttpStorageClient).list_objects(ctx: context::Context, bucket: string, q: &Query, opts: [StorageOption]...) -> &ObjectIterator {
    let s = call_settings(c.settings, opts...)
    let mutable it = &ObjectIterator { ctx: ctx }
    if q != nil {
        it.query = *q
    }
    let fetch = function(page_size: integer, page_token: string) -> (string, Error) {
        let req = c.raw.objects.list(bucket)
        set_client_header(req.header())
        let mutable projection = it.query.projection
        if projection == PROJECTION_DEFAULT {
            projection = PROJECTION_FULL
        }
        req.projection(projection.string())
        req.delimiter(it.query.delimiter)
        req.prefix(it.query.prefix)
        req.start_offset(it.query.start_offset)
        req.end_offset(it.query.end_offset)
        req.versions(it.query.versions)
        req.include_trailing_delimiter(it.query.include_trailing_delimiter)
        {
            let selection = it.query.to_field_selection()
            if selection != "" {
                req.fields("nextPageToken", (selection as googleapi::Field))
            }
        }
        req.page_token(page_token)
        if s.user_project != "" {
            req.user_project(s.user_project)
        }
        if page_size > 0 {
            req.max_results((page_size as int64))
        }
        let mutable resp: &raw::Objects = nil
        let mutable err: Error = nil
        err = run(it.ctx, function() -> Error {
            (resp, err) = req.context(it.ctx).do()
            return err
        }, s.retry, s.idempotent, set_retry_header_http(req))
        if err != nil {
            let e: &googleapi::ErrorValue = nil
            {
                let ok = errors::as(err, &e)
                if ok and (e.code == http::STATUS_NOT_FOUND) {
                    err = err_bucket_not_exist
                }
            }
            return ("", err)
        }
        for item in resp.items {
            it.items = it.items.appending(new_object(item))
        }
        for prefix in resp.prefixes {
            it.items = it.items.appending(&ObjectAttrs { prefix: prefix })
        }
        return (resp.next_page_token, nil)
    }
    (it.page_info_field, it.next_func) = iterator::new_page_info_1(fetch, function() -> integer {
        return it.items.length()
    }, function() -> any {
        let b = it.items
        it.items = nil
        return b
    })
    return it
}

export function (c: &HttpStorageClient).delete_object(ctx: context::Context, bucket: string, object: string, gen: int64, conds: &Conditions, opts: [StorageOption]...) -> Error {
    let s = call_settings(c.settings, opts...)
    let req = c.raw.objects.delete(bucket, object).context(ctx)
    {
        let err = apply_conds("Delete", gen, conds, req)
        if err != nil {
            return err
        }
    }
    if s.user_project != "" {
        req.user_project(s.user_project)
    }
    let err_1 = run(ctx, function() -> Error {
        return req.context(ctx).do()
    }, s.retry, s.idempotent, set_retry_header_http(req))
    let e: &googleapi::ErrorValue = nil
    {
        let ok = errors::as(err_1, &e)
        if ok and (e.code == http::STATUS_NOT_FOUND) {
            return err_object_not_exist
        }
    }
    return err_1
}

export function (c: &HttpStorageClient).get_object(ctx: context::Context, bucket: string, object: string, gen: int64, encryption_key: [byte], conds: &Conditions, opts: [StorageOption]...) -> (&ObjectAttrs, Error) {
    let s = call_settings(c.settings, opts...)
    let req = c.raw.objects.get(bucket, object).projection("full").context(ctx)
    {
        let mutable err = apply_conds("Attrs", gen, conds, req)
        if err != nil {
            return (nil, err)
        }
    }
    if s.user_project != "" {
        req.user_project(s.user_project)
    }
    {
        let mutable err_1 = set_encryption_headers(req.header(), encryption_key, false)
        if err_1 != nil {
            return (nil, err_1)
        }
    }
    let mutable obj: &raw::Object = nil
    let mutable err_2: Error = nil
    err_2 = run(ctx, function() -> Error {
        (obj, err_2) = req.context(ctx).do()
        return err_2
    }, s.retry, s.idempotent, set_retry_header_http(req))
    let e: &googleapi::ErrorValue = nil
    {
        let ok = errors::as(err_2, &e)
        if ok and (e.code == http::STATUS_NOT_FOUND) {
            return (nil, err_object_not_exist)
        }
    }
    if err_2 != nil {
        return (nil, err_2)
    }
    return (new_object(obj), nil)
}

export function (c: &HttpStorageClient).update_object(ctx: context::Context, bucket: string, object: string, uattrs: &ObjectAttrsToUpdate, gen: int64, encryption_key: [byte], conds: &Conditions, opts: [StorageOption]...) -> (&ObjectAttrs, Error) {
    let s = call_settings(c.settings, opts...)
    let mutable attrs: ObjectAttrs = ObjectAttrs {}
    let mutable force_send_fields: [string] = nil
    let mutable null_fields: [string] = nil
    if uattrs.content_type != nil {
        attrs.content_type = optional::to_string(uattrs.content_type)
        if attrs.content_type == "" {
            null_fields = null_fields.appending("ContentType")
        } else {
            force_send_fields = force_send_fields.appending("ContentType")
        }
    }
    if uattrs.content_language != nil {
        attrs.content_language = optional::to_string(uattrs.content_language)
        if attrs.content_language == "" {
            null_fields = null_fields.appending("ContentLanguage")
        } else {
            force_send_fields = force_send_fields.appending("ContentLanguage")
        }
    }
    if uattrs.content_encoding != nil {
        attrs.content_encoding = optional::to_string(uattrs.content_encoding)
        force_send_fields = force_send_fields.appending("ContentEncoding")
    }
    if uattrs.content_disposition != nil {
        attrs.content_disposition = optional::to_string(uattrs.content_disposition)
        force_send_fields = force_send_fields.appending("ContentDisposition")
    }
    if uattrs.cache_control != nil {
        attrs.cache_control = optional::to_string(uattrs.cache_control)
        force_send_fields = force_send_fields.appending("CacheControl")
    }
    if uattrs.event_based_hold != nil {
        attrs.event_based_hold = optional::to_bool(uattrs.event_based_hold)
        force_send_fields = force_send_fields.appending("EventBasedHold")
    }
    if uattrs.temporary_hold != nil {
        attrs.temporary_hold = optional::to_bool(uattrs.temporary_hold)
        force_send_fields = force_send_fields.appending("TemporaryHold")
    }
    if not uattrs.custom_time.is_zero() {
        attrs.custom_time = uattrs.custom_time
        force_send_fields = force_send_fields.appending("CustomTime")
    }
    if uattrs.metadata != nil {
        attrs.metadata = uattrs.metadata
        if attrs.metadata.length() == 0 {
            null_fields = null_fields.appending("Metadata")
        } else {
            force_send_fields = force_send_fields.appending("Metadata")
        }
    }
    if uattrs.acl != nil {
        attrs.acl = uattrs.acl
        force_send_fields = force_send_fields.appending("Acl")
    }
    let mutable raw_obj = attrs.to_raw_object(bucket)
    raw_obj.force_send_fields = force_send_fields
    raw_obj.null_fields = null_fields
    let call = c.raw.objects.patch(bucket, object, raw_obj).projection("full").context(ctx)
    {
        let mutable err = apply_conds("Update", gen, conds, call)
        if err != nil {
            return (nil, err)
        }
    }
    if s.user_project != "" {
        call.user_project(s.user_project)
    }
    if uattrs.predefined_acl != "" {
        call.predefined_acl(uattrs.predefined_acl)
    }
    {
        let mutable err_1 = set_encryption_headers(call.header(), encryption_key, false)
        if err_1 != nil {
            return (nil, err_1)
        }
    }
    let mutable obj: &raw::Object = nil
    let mutable err_2: Error = nil
    err_2 = run(ctx, function() -> Error {
        (obj, err_2) = call.do()
        return err_2
    }, s.retry, s.idempotent, set_retry_header_http(call))
    let e: &googleapi::ErrorValue = nil
    if errors::as(err_2, &e) and (e.code == http::STATUS_NOT_FOUND) {
        return (nil, err_object_not_exist)
    }
    if err_2 != nil {
        return (nil, err_2)
    }
    return (new_object(obj), nil)
}

export function (c: &HttpStorageClient).delete_default_object_acl(ctx: context::Context, bucket: string, entity: ACLEntity, opts: [StorageOption]...) -> Error {
    let s = call_settings(c.settings, opts...)
    let req = c.raw.default_object_access_controls.delete(bucket, (entity as string))
    configure_acl_call(ctx, s.user_project, req)
    return run(ctx, function() -> Error {
        return req.context(ctx).do()
    }, s.retry, s.idempotent, set_retry_header_http(req))
}

export function (c: &HttpStorageClient).list_default_object_ac_ls(ctx: context::Context, bucket: string, opts: [StorageOption]...) -> ([ACLRule], Error) {
    let s = call_settings(c.settings, opts...)
    let mutable acls: &raw::ObjectAccessControls = nil
    let mutable err: Error = nil
    let req = c.raw.default_object_access_controls.list(bucket)
    configure_acl_call(ctx, s.user_project, req)
    err = run(ctx, function() -> Error {
        (acls, err) = req.do()
        return err
    }, s.retry, true, set_retry_header_http(req))
    if err != nil {
        return (nil, err)
    }
    return (to_object_acl_rules(acls.items), nil)
}

export function (c: &HttpStorageClient).update_default_object_acl(ctx: context::Context, bucket: string, entity: ACLEntity, role: ACLRole, opts: [StorageOption]...) -> Error {
    let s = call_settings(c.settings, opts...)
    interface SetRequest {
        function do(opts: [googleapi::CallOption]...) -> (&raw::ObjectAccessControl, Error)
        function header() -> http::Header
    }
    let acl = &raw::ObjectAccessControl { bucket: bucket, entity: (entity as string), role: (role as string) }
    let mutable req: SetRequest = nil
    let mutable err: Error = nil
    req = c.raw.default_object_access_controls.update(bucket, (entity as string), acl)
    configure_acl_call(ctx, s.user_project, req)
    return run(ctx, function() -> Error {
        (_, err) = req.do()
        return err
    }, s.retry, s.idempotent, set_retry_header_http(req))
}

export function (c: &HttpStorageClient).delete_bucket_acl(ctx: context::Context, bucket: string, entity: ACLEntity, opts: [StorageOption]...) -> Error {
    let s = call_settings(c.settings, opts...)
    let req = c.raw.bucket_access_controls.delete(bucket, (entity as string))
    configure_acl_call(ctx, s.user_project, req)
    return run(ctx, function() -> Error {
        return req.context(ctx).do()
    }, s.retry, s.idempotent, set_retry_header_http(req))
}

export function (c: &HttpStorageClient).list_bucket_ac_ls(ctx: context::Context, bucket: string, opts: [StorageOption]...) -> ([ACLRule], Error) {
    let s = call_settings(c.settings, opts...)
    let mutable acls: &raw::BucketAccessControls = nil
    let mutable err: Error = nil
    let req = c.raw.bucket_access_controls.list(bucket)
    configure_acl_call(ctx, s.user_project, req)
    err = run(ctx, function() -> Error {
        (acls, err) = req.do()
        return err
    }, s.retry, true, set_retry_header_http(req))
    if err != nil {
        return (nil, err)
    }
    return (to_bucket_acl_rules(acls.items), nil)
}

export function (c: &HttpStorageClient).update_bucket_acl(ctx: context::Context, bucket: string, entity: ACLEntity, role: ACLRole, opts: [StorageOption]...) -> Error {
    let s = call_settings(c.settings, opts...)
    let acl = &raw::BucketAccessControl { bucket: bucket, entity: (entity as string), role: (role as string) }
    let req = c.raw.bucket_access_controls.update(bucket, (entity as string), acl)
    configure_acl_call(ctx, s.user_project, req)
    let mutable err: Error = nil
    return run(ctx, function() -> Error {
        (_, err) = req.do()
        return err
    }, s.retry, s.idempotent, set_retry_header_http(req))
}

// configureACLCall sets the context, user project and headers on the apiary library call.
// This will panic if the call does not have the correct methods.
function configure_acl_call(ctx: context::Context, user_project: string, call: interface { function header() -> http::Header }) {
    let vc = reflect::value_of(call)
    vc.method_by_name("context").call(([reflect::Value]) { reflect::value_of(ctx) })
    if user_project != "" {
        vc.method_by_name("user_project").call(([reflect::Value]) { reflect::value_of(user_project) })
    }
    set_client_header(call.header())
}

export function (c: &HttpStorageClient).delete_object_acl(ctx: context::Context, bucket: string, object: string, entity: ACLEntity, opts: [StorageOption]...) -> Error {
    let s = call_settings(c.settings, opts...)
    let req = c.raw.object_access_controls.delete(bucket, object, (entity as string))
    configure_acl_call(ctx, s.user_project, req)
    return run(ctx, function() -> Error {
        return req.context(ctx).do()
    }, s.retry, s.idempotent, set_retry_header_http(req))
}

// ListObjectACLs retrieves object ACL entries. By default, it operates on the latest generation of this object.
// Selecting a specific generation of this object is not currently supported by the client.
export function (c: &HttpStorageClient).list_object_ac_ls(ctx: context::Context, bucket: string, object: string, opts: [StorageOption]...) -> ([ACLRule], Error) {
    let s = call_settings(c.settings, opts...)
    let mutable acls: &raw::ObjectAccessControls = nil
    let mutable err: Error = nil
    let req = c.raw.object_access_controls.list(bucket, object)
    configure_acl_call(ctx, s.user_project, req)
    err = run(ctx, function() -> Error {
        (acls, err) = req.do()
        return err
    }, s.retry, s.idempotent, set_retry_header_http(req))
    if err != nil {
        return (nil, err)
    }
    return (to_object_acl_rules(acls.items), nil)
}

export function (c: &HttpStorageClient).update_object_acl(ctx: context::Context, bucket: string, object: string, entity: ACLEntity, role: ACLRole, opts: [StorageOption]...) -> Error {
    let s = call_settings(c.settings, opts...)
    interface SetRequest {
        function do(opts: [googleapi::CallOption]...) -> (&raw::ObjectAccessControl, Error)
        function header() -> http::Header
    }
    let acl = &raw::ObjectAccessControl { bucket: bucket, entity: (entity as string), role: (role as string) }
    let mutable req: SetRequest = nil
    let mutable err: Error = nil
    req = c.raw.object_access_controls.update(bucket, object, (entity as string), acl)
    configure_acl_call(ctx, s.user_project, req)
    return run(ctx, function() -> Error {
        (_, err) = req.do()
        return err
    }, s.retry, s.idempotent, set_retry_header_http(req))
}

export function (c: &HttpStorageClient).compose_object(ctx: context::Context, req: &ComposeObjectRequest, opts: [StorageOption]...) -> (&ObjectAttrs, Error) {
    let s = call_settings(c.settings, opts...)
    let mutable raw_req = &raw::ComposeRequest {}
    raw_req.destination = req.dst_object.attrs.to_raw_object(req.dst_bucket)
    if req.send_crc32_c {
        raw_req.destination.crc32c = encode_uint32(req.dst_object.attrs.crc32_c)
    }
    for src in req.srcs {
        let src_obj = &raw::ComposeRequestSourceObjects { name: src.name }
        {
            let mutable err = apply_conds("ComposeFrom source", src.gen, src.conds, ComposeSourceObj { src: src_obj })
            if err != nil {
                return (nil, err)
            }
        }
        raw_req.source_objects = raw_req.source_objects.appending(src_obj)
    }
    let call = c.raw.objects.compose(req.dst_bucket, req.dst_object.name, raw_req).context(ctx)
    {
        let mutable err_1 = apply_conds("ComposeFrom destination", DEFAULT_GEN, req.dst_object.conds, call)
        if err_1 != nil {
            return (nil, err_1)
        }
    }
    if s.user_project != "" {
        call.user_project(s.user_project)
    }
    if req.predefined_acl != "" {
        call.destination_predefined_acl(req.predefined_acl)
    }
    {
        let mutable err_2 = set_encryption_headers(call.header(), req.dst_object.encryption_key, false)
        if err_2 != nil {
            return (nil, err_2)
        }
    }
    let mutable obj: &raw::Object = nil
    set_client_header(call.header())
    let mutable err_3: Error = nil
    let retry_call = function() -> Error {
        (obj, err_3) = call.do()
        return err_3
    }
    {
        let mutable err_4 = run(ctx, retry_call, s.retry, s.idempotent, set_retry_header_http(call))
        if err_4 != nil {
            return (nil, err_4)
        }
    }
    return (new_object(obj), nil)
}

export function (c: &HttpStorageClient).rewrite_object(ctx: context::Context, req: &RewriteObjectRequest, opts: [StorageOption]...) -> (&RewriteObjectResponse, Error) {
    let s = call_settings(c.settings, opts...)
    let raw_object = req.dst_object.attrs.to_raw_object("")
    let call = c.raw.objects.rewrite(req.src_object.bucket, req.src_object.name, req.dst_object.bucket, req.dst_object.name, raw_object)
    call.context(ctx).projection("full")
    if req.token != "" {
        call.rewrite_token(req.token)
    }
    if req.dst_object.key_name != "" {
        call.destination_kms_key_name(req.dst_object.key_name)
    }
    if req.predefined_acl != "" {
        call.destination_predefined_acl(req.predefined_acl)
    }
    {
        let mutable err = apply_conds("Copy destination", DEFAULT_GEN, req.dst_object.conds, call)
        if err != nil {
            return (nil, err)
        }
    }
    {
        let mutable err_1 = apply_source_conds(req.src_object.gen, req.src_object.conds, call)
        if err_1 != nil {
            return (nil, err_1)
        }
    }
    if s.user_project != "" {
        call.user_project(s.user_project)
    }
    {
        let mutable err_2 = set_encryption_headers(call.header(), req.dst_object.encryption_key, false)
        if err_2 != nil {
            return (nil, err_2)
        }
    }
    {
        let mutable err_3 = set_encryption_headers(call.header(), req.src_object.encryption_key, true)
        if err_3 != nil {
            return (nil, err_3)
        }
    }
    if req.max_bytes_rewritten_per_call != 0 {
        call.max_bytes_rewritten_per_call(req.max_bytes_rewritten_per_call)
    }
    let mutable res: &raw::RewriteResponse = nil
    let mutable err_4: Error = nil
    set_client_header(call.header())
    let retry_call = function() -> Error {
        (res, err_4) = call.do()
        return err_4
    }
    {
        let mutable err_5 = run(ctx, retry_call, s.retry, s.idempotent, set_retry_header_http(call))
        if err_5 != nil {
            return (nil, err_5)
        }
    }
    let r = &RewriteObjectResponse { done: res.done, written: res.total_bytes_rewritten, size: res.object_size, token: res.rewrite_token, resource: new_object(res.resource) }
    return (r, nil)
}

export function (c: &HttpStorageClient).new_range_reader(mutable ctx: context::Context, params: &NewRangeReaderParams, opts: [StorageOption]...) -> (&Reader, Error) {
    let mutable r: &Reader = nil
    let mutable err: Error = nil
    function() {
        ctx = trace::start_span(ctx, "cloud.google.com/go/storage.httpStorageClient.NewRangeReader")
        defer function() {
            trace::end_span(ctx, err)
        }()
        let s = call_settings(c.settings, opts...)
        if c.config.use_jso_nfor_reads {
            (r, err) = c.new_range_reader_json(ctx, params, s)
            return
        }
        (r, err) = c.new_range_reader_xml(ctx, params, s)
        return
    }()
    return (r, err)
}

function (c: &HttpStorageClient).new_range_reader_xml(ctx: context::Context, params: &NewRangeReaderParams, s: &Settings) -> (&Reader, Error) {
    let mutable err: Error = nil
    _ = err
    let u = &url::URL { scheme: c.scheme, host: c.read_host, path: fmt::sprintf("/%s/%s", params.bucket, params.object) }
    let mutable verb = "GET"
    if params.length == 0 {
        verb = "HEAD"
    }
    let (mutable req, _tmp) = http::new_request(verb, u.string(), nil)
    err = _tmp
    if err != nil {
        return (nil, err)
    }
    req = req.with_context(ctx)
    if s.user_project != "" {
        req.header.set("X-Goog-User-Project", s.user_project)
    }
    {
        let mutable err_1 = set_range_reader_headers(req.header, params)
        if err_1 != nil {
            return (nil, err_1)
        }
    }
    let reopen = reader_reopen(ctx, req.header, params, s, function() -> (&http::Response, Error) {
        return c.hc.do(req)
    }, function() -> Error {
        return set_conditions_headers(req.header, params.conds)
    }, function() {
        req.url.raw_query = fmt::sprintf("generation=%d", params.gen)
    })
    let (res, _tmp_1) = reopen(0)
    err = _tmp_1
    if err != nil {
        return (nil, err)
    }
    return parse_read_response(res, params, reopen)
}

function (c: &HttpStorageClient).new_range_reader_json(ctx: context::Context, params: &NewRangeReaderParams, s: &Settings) -> (&Reader, Error) {
    let mutable err: Error = nil
    _ = err
    let call = c.raw.objects.get(params.bucket, params.object)
    set_client_header(call.header())
    call.context(ctx)
    call.projection("full")
    if s.user_project != "" {
        call.user_project(s.user_project)
    }
    {
        let mutable err_1 = set_range_reader_headers(call.header(), params)
        if err_1 != nil {
            return (nil, err_1)
        }
    }
    let reopen = reader_reopen(ctx, call.header(), params, s, function() -> (&http::Response, Error) {
        return call.download()
    }, function() -> Error {
        return apply_conds("NewReader", params.gen, params.conds, call)
    }, function() {
        call.generation(params.gen)
    })
    let (res, _tmp) = reopen(0)
    err = _tmp
    if err != nil {
        return (nil, err)
    }
    return parse_read_response(res, params, reopen)
}

export function (c: &HttpStorageClient).open_writer(params: &OpenWriterParams, opts: [StorageOption]...) -> (&io::PipeWriter, Error) {
    let s = call_settings(c.settings, opts...)
    let errorf = params.set_error
    let set_obj = params.set_obj
    let progress = params.progress
    let attrs = params.attrs
    let mutable media_opts = ([googleapi::MediaOption]) { googleapi::chunk_size(params.chunk_size) }
    {
        let c_1 = attrs.content_type
        if c_1 != "" {
            media_opts = media_opts.appending(googleapi::content_type(c_1))
        }
    }
    if params.chunk_retry_deadline != 0 {
        media_opts = media_opts.appending(googleapi::chunk_retry_deadline(params.chunk_retry_deadline))
    }
    let (pr, pw) = io::pipe()
    concurrently { function() {
        defer close(params.donec)
        let mutable raw_obj = attrs.to_raw_object(params.bucket)
        if params.send_crc32_c {
            raw_obj.crc32c = encode_uint32(attrs.crc32_c)
        }
        if attrs.md5 != nil {
            raw_obj.md5_hash = base64::std_encoding.encode_to_string(attrs.md5)
        }
        let call = c.raw.objects.insert(params.bucket, raw_obj).media(pr, media_opts...).projection("full").context(params.ctx).name(params.attrs.name)
        call.progress_updater(function(n: int64, _: int64) {
            progress(n)
        })
        if attrs.kms_key_name != "" {
            call.kms_key_name(attrs.kms_key_name)
        }
        if attrs.predefined_acl != "" {
            call.predefined_acl(attrs.predefined_acl)
        }
        {
            let mutable err = set_encryption_headers(call.header(), params.encryption_key, false)
            if err != nil {
                errorf(err)
                pr.close_with_error(err)
                return
            }
        }
        let mutable resp: &raw::Object = nil
        let mutable err_1 = apply_conds("NewWriter", DEFAULT_GEN, params.conds, call)
        if err_1 == nil {
            if s.user_project != "" {
                call.user_project(s.user_project)
            }
            set_client_header(call.header())
            let mutable use_retry: boolean = false
            if ((s.retry == nil) or (s.retry.policy == RETRY_IDEMPOTENT)) and s.idempotent {
                use_retry = true
            } else if (s.retry != nil) and (s.retry.policy == RETRY_ALWAYS) {
                use_retry = true
            }
            if use_retry {
                if s.retry != nil {
                    call.with_retry(s.retry.backoff, s.retry.should_retry)
                } else {
                    call.with_retry(nil, nil)
                }
            }
            (resp, err_1) = call.do()
        }
        if err_1 != nil {
            errorf(err_1)
            pr.close_with_error(err_1)
            return
        }
        set_obj(new_object(resp))
    }() }
    return (pw, nil)
}

export function (c: &HttpStorageClient).get_iam_policy(ctx: context::Context, resource: string, version: int32, opts: [StorageOption]...) -> (&iampb::Policy, Error) {
    let s = call_settings(c.settings, opts...)
    let call = c.raw.buckets.get_iam_policy(resource).options_requested_policy_version((version as int64))
    set_client_header(call.header())
    if s.user_project != "" {
        call.user_project(s.user_project)
    }
    let mutable rp: &raw::Policy = nil
    let mutable err_1 = run(ctx, function() -> Error {
        let mutable err: Error = nil
        (rp, err) = call.context(ctx).do()
        return err
    }, s.retry, s.idempotent, set_retry_header_http(call))
    if err_1 != nil {
        return (nil, err_1)
    }
    return (iam_from_storage_policy(rp), nil)
}

export function (c: &HttpStorageClient).set_iam_policy(ctx: context::Context, resource: string, policy: &iampb::Policy, opts: [StorageOption]...) -> Error {
    let s = call_settings(c.settings, opts...)
    let rp = iam_to_storage_policy(policy)
    let call = c.raw.buckets.set_iam_policy(resource, rp)
    set_client_header(call.header())
    if s.user_project != "" {
        call.user_project(s.user_project)
    }
    return run(ctx, function() -> Error {
        let (_, err) = call.context(ctx).do()
        return err
    }, s.retry, s.idempotent, set_retry_header_http(call))
}

export function (c: &HttpStorageClient).test_iam_permissions(ctx: context::Context, resource: string, permissions: [string], opts: [StorageOption]...) -> ([string], Error) {
    let s = call_settings(c.settings, opts...)
    let call = c.raw.buckets.test_iam_permissions(resource, permissions)
    set_client_header(call.header())
    if s.user_project != "" {
        call.user_project(s.user_project)
    }
    let mutable res: &raw::TestIamPermissionsResponse = nil
    let mutable err_1 = run(ctx, function() -> Error {
        let mutable err: Error = nil
        (res, err) = call.context(ctx).do()
        return err
    }, s.retry, s.idempotent, set_retry_header_http(call))
    if err_1 != nil {
        return (nil, err_1)
    }
    return (res.permissions, nil)
}

export function (c: &HttpStorageClient).get_hmac_key(ctx: context::Context, project: string, access_id: string, opts: [StorageOption]...) -> (&HMACKey, Error) {
    let s = call_settings(c.settings, opts...)
    let mutable call = c.raw.projects.hmac_keys.get(project, access_id)
    if s.user_project != "" {
        call = call.user_project(s.user_project)
    }
    let mutable metadata: &raw::HmacKeyMetadata = nil
    let mutable err: Error = nil
    {
        let mutable err_1 = run(ctx, function() -> Error {
            (metadata, err) = call.context(ctx).do()
            return err
        }, s.retry, s.idempotent, set_retry_header_http(call))
        if err_1 != nil {
            return (nil, err_1)
        }
    }
    let hk = &raw::HmacKey { metadata: metadata }
    return to_hmac_key_from_raw(hk, false)
}

export function (c: &HttpStorageClient).list_hmac_keys(ctx: context::Context, project: string, service_account_email: string, show_deleted_keys: boolean, opts: [StorageOption]...) -> &HMACKeysIterator {
    let s = call_settings(c.settings, opts...)
    let mutable it = &HMACKeysIterator { ctx: ctx, raw: c.raw.projects.hmac_keys, project_id: project, retry: s.retry }
    let fetch = function(page_size: integer, page_token: string) -> (string, Error) {
        let mutable err: Error = nil
        _ = err
        let mutable call = c.raw.projects.hmac_keys.list(project)
        set_client_header(call.header())
        if page_token != "" {
            call = call.page_token(page_token)
        }
        if page_size > 0 {
            call = call.max_results((page_size as int64))
        }
        if show_deleted_keys {
            call = call.show_deleted_keys(true)
        }
        if s.user_project != "" {
            call = call.user_project(s.user_project)
        }
        if service_account_email != "" {
            call = call.service_account_email(service_account_email)
        }
        let mutable resp: &raw::HmacKeysMetadata = nil
        err = run(it.ctx, function() -> Error {
            (resp, err) = call.context(it.ctx).do()
            return err
        }, s.retry, s.idempotent, set_retry_header_http(call))
        if err != nil {
            return ("", err)
        }
        for metadata in resp.items {
            let hk = &raw::HmacKey { metadata: metadata }
            let (hkey, mutable err_1) = to_hmac_key_from_raw(hk, true)
            if err_1 != nil {
                return ("", err_1)
            }
            it.hmac_keys = it.hmac_keys.appending(hkey)
        }
        return (resp.next_page_token, nil)
    }
    (it.page_info_field, it.next_func) = iterator::new_page_info_1(fetch, function() -> integer {
        return it.hmac_keys.length() - it.index
    }, function() -> any {
        let prev = it.hmac_keys
        it.hmac_keys = it.hmac_keys[..<0]
        it.index = 0
        return prev
    })
    return it
}

export function (c: &HttpStorageClient).update_hmac_key(ctx: context::Context, project: string, service_account_email: string, access_id: string, attrs: &HMACKeyAttrsToUpdate, opts: [StorageOption]...) -> (&HMACKey, Error) {
    let s = call_settings(c.settings, opts...)
    let mutable call = c.raw.projects.hmac_keys.update(project, access_id, &raw::HmacKeyMetadata { etag: attrs.etag, state: (attrs.state as string) })
    if s.user_project != "" {
        call = call.user_project(s.user_project)
    }
    let mutable metadata: &raw::HmacKeyMetadata = nil
    let mutable err: Error = nil
    {
        let mutable err_1 = run(ctx, function() -> Error {
            (metadata, err) = call.context(ctx).do()
            return err
        }, s.retry, s.idempotent, set_retry_header_http(call))
        if err_1 != nil {
            return (nil, err_1)
        }
    }
    let hk = &raw::HmacKey { metadata: metadata }
    return to_hmac_key_from_raw(hk, false)
}

export function (c: &HttpStorageClient).create_hmac_key(ctx: context::Context, project: string, service_account_email: string, opts: [StorageOption]...) -> (&HMACKey, Error) {
    let s = call_settings(c.settings, opts...)
    let mutable call = c.raw.projects.hmac_keys.create(project, service_account_email)
    if s.user_project != "" {
        call = call.user_project(s.user_project)
    }
    let mutable hk: &raw::HmacKey = nil
    {
        let err_1 = run(ctx, function() -> Error {
            let (h, err) = call.context(ctx).do()
            hk = h
            return err
        }, s.retry, s.idempotent, set_retry_header_http(call))
        if err_1 != nil {
            return (nil, err_1)
        }
    }
    return to_hmac_key_from_raw(hk, true)
}

export function (c: &HttpStorageClient).delete_hmac_key(ctx: context::Context, project: string, access_id: string, opts: [StorageOption]...) -> Error {
    let s = call_settings(c.settings, opts...)
    let mutable call = c.raw.projects.hmac_keys.delete(project, access_id)
    if s.user_project != "" {
        call = call.user_project(s.user_project)
    }
    return run(ctx, function() -> Error {
        return call.context(ctx).do()
    }, s.retry, s.idempotent, set_retry_header_http(call))
}

// ListNotifications returns all the Notifications configured for this bucket, as a map indexed by notification ID.
//
// Note: This API does not support pagination. However, entity limits cap the number of notifications on a single bucket,
// so all results will be returned in the first response. See https://cloud.google.com/storage/quotas#buckets.
export function (c: &HttpStorageClient).list_notifications(mutable ctx: context::Context, bucket: string, opts: [StorageOption]...) -> ({string: &Notification}, Error) {
    let mutable n: {string: &Notification} = nil
    let mutable err: Error = nil
    function() {
        ctx = trace::start_span(ctx, "cloud.google.com/go/storage.httpStorageClient.ListNotifications")
        defer function() {
            trace::end_span(ctx, err)
        }()
        let s = call_settings(c.settings, opts...)
        let call = c.raw.notifications.list(bucket)
        if s.user_project != "" {
            call.user_project(s.user_project)
        }
        let mutable res: &raw::Notifications = nil
        err = run(ctx, function() -> Error {
            (res, err) = call.context(ctx).do()
            return err
        }, s.retry, true, set_retry_header_http(call))
        if err != nil {
            (n, err) = (nil, err)
            return
        }
        (n, err) = (notifications_to_map(res.items), nil)
        return
    }()
    return (n, err)
}

export function (c: &HttpStorageClient).create_notification(mutable ctx: context::Context, bucket: string, n: &Notification, opts: [StorageOption]...) -> (&Notification, Error) {
    let mutable ret: &Notification = nil
    let mutable err: Error = nil
    function() {
        ctx = trace::start_span(ctx, "cloud.google.com/go/storage.httpStorageClient.CreateNotification")
        defer function() {
            trace::end_span(ctx, err)
        }()
        let s = call_settings(c.settings, opts...)
        let call = c.raw.notifications.insert(bucket, to_raw_notification(n))
        if s.user_project != "" {
            call.user_project(s.user_project)
        }
        let mutable rn: &raw::Notification = nil
        err = run(ctx, function() -> Error {
            (rn, err) = call.context(ctx).do()
            return err
        }, s.retry, s.idempotent, set_retry_header_http(call))
        if err != nil {
            (ret, err) = (nil, err)
            return
        }
        (ret, err) = (to_notification(rn), nil)
        return
    }()
    return (ret, err)
}

export function (c: &HttpStorageClient).delete_notification(mutable ctx: context::Context, bucket: string, id: string, opts: [StorageOption]...) -> Error {
    let mutable err: Error = nil
    function() {
        ctx = trace::start_span(ctx, "cloud.google.com/go/storage.httpStorageClient.DeleteNotification")
        defer function() {
            trace::end_span(ctx, err)
        }()
        let s = call_settings(c.settings, opts...)
        let call = c.raw.notifications.delete(bucket, id)
        if s.user_project != "" {
            call.user_project(s.user_project)
        }
        err = run(ctx, function() -> Error {
            return call.context(ctx).do()
        }, s.retry, s.idempotent, set_retry_header_http(call))
        return
    }()
    return err
}

struct HttpReader {
    body: io::ReadCloser,
    seen: int64,
    reopen: (seen: int64) -> (&http::Response, Error),
}

export function (mutable r: &HttpReader).read(p: [byte]) -> (integer, Error) {
    let mutable n = 0
    while p[n..].length() > 0 {
        let (m, mutable err) = r.body.read(p[n..])
        n += m
        r.seen += (m as int64)
        if (err == nil) or (err == io::eof) {
            return (n, err)
        }
        let (res, _tmp) = r.reopen(r.seen)
        err = _tmp
        if err != nil {
            return (n, err)
        }
        r.body.close()
        r.body = res.body
    }
    return (n, nil)
}

export function (r: &HttpReader).close() -> Error {
    return r.body.close()
}

function set_range_reader_headers(h: http::Header, params: &NewRangeReaderParams) -> Error {
    if params.read_compressed {
        h.set("Accept-Encoding", "gzip")
    }
    {
        let err = set_encryption_headers(h, params.encryption_key, false)
        if err != nil {
            return err
        }
    }
    return nil
}

// readerReopen initiates a Read with offset and length, assuming we
// have already read seen bytes.
function reader_reopen(ctx: context::Context, header: http::Header, mutable params: &NewRangeReaderParams, s: &Settings, do_download: () -> (&http::Response, Error), apply_conditions: () -> Error, set_generation: () -> unit) -> (int64) -> (&http::Response, Error) {
    return function(seen: int64) -> (&http::Response, Error) {
        {
            let mutable err = ctx.err()
            if err != nil {
                return (nil, err)
            }
        }
        let start = params.offset + seen
        if (params.length < 0) and (start < 0) {
            header.set("Range", fmt::sprintf("bytes=%d", start))
        } else if (params.length < 0) and (start > 0) {
            header.set("Range", fmt::sprintf("bytes=%d-", start))
        } else if params.length > 0 {
            header.set("Range", fmt::sprintf("bytes=%d-%d", start, (params.offset + params.length) - 1))
        }
        {
            let mutable err_1 = apply_conditions()
            if err_1 != nil {
                return (nil, err_1)
            }
        }
        if params.gen >= 0 {
            set_generation()
        }
        let mutable err_2: Error = nil
        let mutable res: &http::Response = nil
        err_2 = run(ctx, function() -> Error {
            (res, err_2) = do_download()
            if err_2 != nil {
                let e: &googleapi::ErrorValue = nil
                if errors::as(err_2, &e) {
                    if e.code == http::STATUS_NOT_FOUND {
                        return err_object_not_exist
                    }
                }
                return err_2
            }
            if res.status_code == http::STATUS_NOT_FOUND {
                res.body.close()
                return err_object_not_exist
            }
            if (res.status_code < 200) or (res.status_code > 299) {
                let (body, _) = ioutil::read_all(res.body)
                res.body.close()
                return &googleapi::ErrorValue { code: res.status_code, header: res.header, body: (body as string) }
            }
            let partial_content_not_satisfied = not decompressive_transcoding(res) and (start > 0) and (params.length != 0) and (res.status_code != http::STATUS_PARTIAL_CONTENT)
            if partial_content_not_satisfied {
                res.body.close()
                return errors::new("storage: partial request not satisfied")
            }
            if decompressive_transcoding(res) and (seen > 0) {
                (_, _) = io::copy_n(ioutil::discard, res.body, seen)
            }
            if (params.gen < 0) and (res.header.get("X-Goog-Generation") != "") {
                let (gen64, mutable err_3) = strconv::parse_int(res.header.get("X-Goog-Generation"), 10, 64)
                if err_3 != nil {
                    return err_3
                }
                params.gen = gen64
            }
            return nil
        }, s.retry, s.idempotent, set_retry_header_http(nil))
        if err_2 != nil {
            return (nil, err_2)
        }
        return (res, nil)
    }
}

function parse_read_response(res: &http::Response, params: &NewRangeReaderParams, reopen: (int64) -> (&http::Response, Error)) -> (&Reader, Error) {
    let mutable err: Error = nil
    let mutable size: int64 = 0
    let mutable check_crc: boolean = false
    let mutable crc: uint32 = 0
    let mutable start_offset: int64 = 0
    if res.status_code == http::STATUS_PARTIAL_CONTENT {
        let cr = strings::trim_space(res.header.get("Content-Range"))
        if not strings::has_prefix(cr, "bytes ") or not strings::contains(cr, "/") {
            return (nil, fmt::errorf("storage: invalid Content-Range %q", cr))
        }
        (size, err) = strconv::parse_int(cr[strings::last_index(cr, "/") + 1..], 10, 64)
        if err != nil {
            return (nil, fmt::errorf("storage: invalid Content-Range %q", cr))
        }
        let dash_index = strings::index(cr, "-")
        if dash_index >= 0 {
            (start_offset, err) = strconv::parse_int(cr["bytes=".length()..<dash_index], 10, 64)
            if err != nil {
                return (nil, fmt::errorf("storage: invalid Content-Range %q: %w", cr, err))
            }
        }
    } else {
        size = res.content_length
        if (params.length != 0) and not res.uncompressed and not uncompressed_by_server(res) {
            (crc, check_crc) = parse_crc32c(res)
        }
    }
    let mutable remain = res.content_length
    let mutable body = res.body
    if params.length == 0 {
        remain = 0
        body.close()
        body = empty_body
    }
    let mutable meta_gen: int64 = 0
    if res.header.get("X-Goog-Metageneration") != "" {
        (meta_gen, err) = strconv::parse_int(res.header.get("X-Goog-Metageneration"), 10, 64)
        if err != nil {
            return (nil, err)
        }
    }
    let mutable lm: time::Time = time::Time {}
    if res.header.get("Last-Modified") != "" {
        (lm, err) = http::parse_time(res.header.get("Last-Modified"))
        if err != nil {
            return (nil, err)
        }
    }
    let attrs = ReaderObjectAttrs { size: size, content_type: res.header.get("Content-Type"), content_encoding: res.header.get("Content-Encoding"), cache_control: res.header.get("Cache-Control"), last_modified: lm, start_offset: start_offset, generation: params.gen, metageneration: meta_gen }
    return (&Reader { attrs: attrs, size_field: size, remain_field: remain, want_crc: crc, check_crc: check_crc, reader: &HttpReader { reopen: reopen, body: body } }, nil)
}
