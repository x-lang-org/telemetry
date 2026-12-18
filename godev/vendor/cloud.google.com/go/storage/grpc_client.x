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
import net.url
import os
import "cloud.google.com/go/iam/apiv1/iampb"
import "cloud.google.com/go/internal/trace"
import "cloud.google.com/go/storage/internal/apiv2" as gapic
import "cloud.google.com/go/storage/internal/apiv2/stubs" as storagepb
import "github.com/googleapis/gax-go/v2"
import "google.golang.org/api/iterator"
import "google.golang.org/api/option"
import "google.golang.org/api/option/internaloption"
import "google.golang.org/grpc"
import "google.golang.org/grpc/codes"
import "google.golang.org/grpc/metadata"
import "google.golang.org/grpc/status"
import "google.golang.org/protobuf/types/known/fieldmaskpb" as fieldmaskpb

// defaultConnPoolSize is the default number of connections
// to initialize in the GAPIC gRPC connection pool. A larger
// connection pool may be necessary for jobs that require
// high throughput and/or leverage many concurrent streams.
//
// This is only used for the gRPC client.
const DEFAULT_CONN_POOL_SIZE = 4
// maxPerMessageWriteSize is the maximum amount of content that can be sent
// per WriteObjectRequest message. A buffer reaching this amount will
// precipitate a flush of the buffer. It is only used by the gRPC Writer
// implementation.
const MAX_PER_MESSAGE_WRITE_SIZE: integer = (storagepb::SERVICE_CONSTANTS_MAX_WRITE_CHUNK_BYTES as integer)
// globalProjectAlias is the project ID alias used for global buckets.
//
// This is only used for the gRPC API.
const GLOBAL_PROJECT_ALIAS = "_"
// msgEntityNotSupported indicates ACL entites using project ID are not currently supported.
//
// This is only used for the gRPC API.
const MSG_ENTITY_NOT_SUPPORTED = "The gRPC API currently does not support ACL entities using project ID, use project numbers instead"

// defaultGRPCOptions returns a set of the default client options
// for gRPC client initialization.
function default_grpc_options() -> [option::ClientOption] {
    let mutable defaults = ([option::ClientOption]) { option::with_grpc_connection_pool(DEFAULT_CONN_POOL_SIZE) }
    {
        let mutable host = os::getenv("STORAGE_EMULATOR_HOST_GRPC")
        if host != "" {
            host = strip_scheme(host)
            defaults = defaults.appending_all([option::with_endpoint(host), option::with_grpc_dial_option(grpc::with_insecure()), option::without_authentication()])
        } else {
            defaults = defaults.appending(internaloption::enable_direct_path(true))
        }
    }
    return defaults
}

// grpcStorageClient is the gRPC API implementation of the transport-agnostic
// storageClient interface.
struct GrpcStorageClient {
    raw: &gapic::Client,
    settings: &Settings,
}

// newGRPCStorageClient initializes a new storageClient that uses the gRPC
// Storage API.
function new_grpc_storage_client(ctx: context::Context, opts: [StorageOption]...) -> (StorageClient, Error) {
    let mutable s = init_settings(opts...)
    s.client_option = default_grpc_options().extend(s.client_option)
    let config = new_storage_config(s.client_option...)
    if config.read_api_was_set {
        return (nil, errors::new("storage: GRPC is incompatible with any option that specifies an API for reads"))
    }
    let (g, err) = gapic::new_client(ctx, s.client_option...)
    if err != nil {
        return (nil, err)
    }
    return (&GrpcStorageClient { raw: g, settings: s }, nil)
}

export function (c: &GrpcStorageClient).close() -> Error {
    return c.raw.close()
}

export function (c: &GrpcStorageClient).get_service_account(ctx: context::Context, project: string, opts: [StorageOption]...) -> (string, Error) {
    let s = call_settings(c.settings, opts...)
    let req = &storagepb::GetServiceAccountRequest { project: to_project_resource(project) }
    let mutable resp: &storagepb::ServiceAccount = nil
    let mutable err_1 = run(ctx, function() -> Error {
        let mutable err: Error = nil
        (resp, err) = c.raw.get_service_account(ctx, req, s.gax...)
        return err
    }, s.retry, s.idempotent, set_retry_header_grpc(ctx))
    if err_1 != nil {
        return ("", err_1)
    }
    return (resp.email_address, err_1)
}

export function (c: &GrpcStorageClient).create_bucket(ctx: context::Context, project: string, bucket: string, attrs: &BucketAttrs, opts: [StorageOption]...) -> (&BucketAttrs, Error) {
    let s = call_settings(c.settings, opts...)
    let mutable b = attrs.to_proto_bucket()
    b.name = bucket
    if (b.get_location() == "") and (b.get_lifecycle() != nil) {
        b.location = "US"
    }
    let mutable req = &storagepb::CreateBucketRequest { parent: to_project_resource(project), bucket: b, bucket_id: b.get_name() }
    if attrs != nil {
        req.predefined_acl = attrs.predefined_acl
        req.predefined_default_object_acl = attrs.predefined_default_object_acl
    }
    let mutable battrs: &BucketAttrs = nil
    let err_1 = run(ctx, function() -> Error {
        let (res, err) = c.raw.create_bucket(ctx, req, s.gax...)
        battrs = new_bucket_from_proto(res)
        return err
    }, s.retry, s.idempotent, set_retry_header_grpc(ctx))
    return (battrs, err_1)
}

export function (c: &GrpcStorageClient).list_buckets(ctx: context::Context, project: string, opts: [StorageOption]...) -> &BucketIterator {
    let s = call_settings(c.settings, opts...)
    let mutable it = &BucketIterator { ctx: ctx, project_id: project }
    let mutable gitr: &gapic::BucketIterator = nil
    let fetch = function(page_size: integer, page_token: string) -> (string, Error) {
        let mutable err: Error = nil
        _ = err
        if page_token == "" {
            let req = &storagepb::ListBucketsRequest { parent: to_project_resource(it.project_id), prefix: it.prefix }
            gitr = c.raw.list_buckets(it.ctx, req, s.gax...)
        }
        let mutable buckets: [&storagepb::Bucket] = nil
        let mutable next: string = ""
        err = run(it.ctx, function() -> Error {
            (buckets, next, err) = gitr.internal_fetch(page_size, page_token)
            return err
        }, s.retry, s.idempotent, set_retry_header_grpc(ctx))
        if err != nil {
            return ("", err)
        }
        for bkt in buckets {
            let b = new_bucket_from_proto(bkt)
            it.buckets = it.buckets.appending(b)
        }
        return (next, nil)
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

export function (c: &GrpcStorageClient).delete_bucket(mutable ctx: context::Context, bucket: string, conds: &BucketConditions, opts: [StorageOption]...) -> Error {
    let s = call_settings(c.settings, opts...)
    let req = &storagepb::DeleteBucketRequest { name: bucket_resource_name(GLOBAL_PROJECT_ALIAS, bucket) }
    {
        let err = apply_bucket_conds_proto("grpcStorageClient.DeleteBucket", conds, req)
        if err != nil {
            return err
        }
    }
    if s.user_project != "" {
        ctx = set_user_project_metadata(ctx, s.user_project)
    }
    return run(ctx, function() -> Error {
        return c.raw.delete_bucket(ctx, req, s.gax...)
    }, s.retry, s.idempotent, set_retry_header_grpc(ctx))
}

export function (c: &GrpcStorageClient).get_bucket(mutable ctx: context::Context, bucket: string, conds: &BucketConditions, opts: [StorageOption]...) -> (&BucketAttrs, Error) {
    let s = call_settings(c.settings, opts...)
    let req = &storagepb::GetBucketRequest { name: bucket_resource_name(GLOBAL_PROJECT_ALIAS, bucket), read_mask: &fieldmaskpb::FieldMask { paths: ([string]) { "*" } } }
    {
        let err = apply_bucket_conds_proto("grpcStorageClient.GetBucket", conds, req)
        if err != nil {
            return (nil, err)
        }
    }
    if s.user_project != "" {
        ctx = set_user_project_metadata(ctx, s.user_project)
    }
    let mutable battrs: &BucketAttrs = nil
    let err_2 = run(ctx, function() -> Error {
        let (res, err_1) = c.raw.get_bucket(ctx, req, s.gax...)
        battrs = new_bucket_from_proto(res)
        return err_1
    }, s.retry, s.idempotent, set_retry_header_grpc(ctx))
    {
        let (s_1, ok) = status::from_error(err_2)
        if ok and (s_1.code() == codes::NOT_FOUND) {
            return (nil, err_bucket_not_exist)
        }
    }
    return (battrs, err_2)
}

export function (c: &GrpcStorageClient).update_bucket(mutable ctx: context::Context, bucket: string, uattrs: &BucketAttrsToUpdate, conds: &BucketConditions, opts: [StorageOption]...) -> (&BucketAttrs, Error) {
    let s = call_settings(c.settings, opts...)
    let mutable b = uattrs.to_proto_bucket()
    b.name = bucket_resource_name(GLOBAL_PROJECT_ALIAS, bucket)
    let mutable req = &storagepb::UpdateBucketRequest { bucket: b, predefined_acl: uattrs.predefined_acl, predefined_default_object_acl: uattrs.predefined_default_object_acl }
    {
        let err = apply_bucket_conds_proto("grpcStorageClient.UpdateBucket", conds, req)
        if err != nil {
            return (nil, err)
        }
    }
    if s.user_project != "" {
        ctx = set_user_project_metadata(ctx, s.user_project)
    }
    let paths: [string] = nil
    let mutable field_mask = &fieldmaskpb::FieldMask { paths: paths }
    if uattrs.cors != nil {
        field_mask.paths = field_mask.paths.appending("cors")
    }
    if uattrs.default_event_based_hold != nil {
        field_mask.paths = field_mask.paths.appending("default_event_based_hold")
    }
    if uattrs.retention_policy != nil {
        field_mask.paths = field_mask.paths.appending("retention_policy")
    }
    if uattrs.versioning_enabled != nil {
        field_mask.paths = field_mask.paths.appending("versioning")
    }
    if uattrs.requester_pays != nil {
        field_mask.paths = field_mask.paths.appending("billing")
    }
    if (uattrs.bucket_policy_only != nil) or (uattrs.uniform_bucket_level_access != nil) or (uattrs.public_access_prevention != PUBLIC_ACCESS_PREVENTION_UNKNOWN) {
        field_mask.paths = field_mask.paths.appending("iam_config")
    }
    if uattrs.encryption != nil {
        field_mask.paths = field_mask.paths.appending("encryption")
    }
    if uattrs.lifecycle != nil {
        field_mask.paths = field_mask.paths.appending("lifecycle")
    }
    if uattrs.logging != nil {
        field_mask.paths = field_mask.paths.appending("logging")
    }
    if uattrs.website != nil {
        field_mask.paths = field_mask.paths.appending("website")
    }
    if uattrs.predefined_acl != "" {
        field_mask.paths = field_mask.paths.appending("acl")
    }
    if uattrs.predefined_default_object_acl != "" {
        field_mask.paths = field_mask.paths.appending("default_object_acl")
    }
    if uattrs.acl != nil {
        field_mask.paths = field_mask.paths.appending("acl")
    }
    if uattrs.default_object_acl != nil {
        field_mask.paths = field_mask.paths.appending("default_object_acl")
    }
    if uattrs.storage_class != "" {
        field_mask.paths = field_mask.paths.appending("storage_class")
    }
    if uattrs.rpo != RPO_UNKNOWN {
        field_mask.paths = field_mask.paths.appending("rpo")
    }
    if uattrs.autoclass != nil {
        field_mask.paths = field_mask.paths.appending("autoclass")
    }
    req.update_mask = field_mask
    let mutable battrs: &BucketAttrs = nil
    let err_2 = run(ctx, function() -> Error {
        let (res, err_1) = c.raw.update_bucket(ctx, req, s.gax...)
        battrs = new_bucket_from_proto(res)
        return err_1
    }, s.retry, s.idempotent, set_retry_header_grpc(ctx))
    return (battrs, err_2)
}

export function (c: &GrpcStorageClient).lock_bucket_retention_policy(ctx: context::Context, bucket: string, conds: &BucketConditions, opts: [StorageOption]...) -> Error {
    let s = call_settings(c.settings, opts...)
    let req = &storagepb::LockBucketRetentionPolicyRequest { bucket: bucket_resource_name(GLOBAL_PROJECT_ALIAS, bucket) }
    {
        let err = apply_bucket_conds_proto("grpcStorageClient.LockBucketRetentionPolicy", conds, req)
        if err != nil {
            return err
        }
    }
    return run(ctx, function() -> Error {
        let (_, err_1) = c.raw.lock_bucket_retention_policy(ctx, req, s.gax...)
        return err_1
    }, s.retry, s.idempotent, set_retry_header_grpc(ctx))
}

export function (c: &GrpcStorageClient).list_objects(mutable ctx: context::Context, bucket: string, q: &Query, opts: [StorageOption]...) -> &ObjectIterator {
    let s = call_settings(c.settings, opts...)
    let mutable it = &ObjectIterator { ctx: ctx }
    if q != nil {
        it.query = *q
    }
    let req = &storagepb::ListObjectsRequest { parent: bucket_resource_name(GLOBAL_PROJECT_ALIAS, bucket), prefix: it.query.prefix, delimiter: it.query.delimiter, versions: it.query.versions, lexicographic_start: it.query.start_offset, lexicographic_end: it.query.end_offset, include_trailing_delimiter: it.query.include_trailing_delimiter, read_mask: q.to_field_mask() }
    if s.user_project != "" {
        ctx = set_user_project_metadata(ctx, s.user_project)
    }
    let gitr = c.raw.list_objects(it.ctx, req, s.gax...)
    let fetch = function(page_size: integer, page_token: string) -> (string, Error) {
        let mutable token: string = ""
        _ = token
        let mutable err: Error = nil
        _ = err
        let mutable objects: [&storagepb::Object] = nil
        err = run(it.ctx, function() -> Error {
            (objects, token, err) = gitr.internal_fetch(page_size, page_token)
            return err
        }, s.retry, s.idempotent, set_retry_header_grpc(ctx))
        if err != nil {
            {
                let (st, ok) = status::from_error(err)
                if ok and (st.code() == codes::NOT_FOUND) {
                    err = err_bucket_not_exist
                }
            }
            return ("", err)
        }
        for obj in objects {
            let b = new_object_from_proto(obj)
            it.items = it.items.appending(b)
        }
        let res = assert_as<&storagepb::ListObjectsResponse>(gitr.response)
        for prefix in res.get_prefixes() {
            it.items = it.items.appending(&ObjectAttrs { prefix: prefix })
        }
        return (token, nil)
    }
    (it.page_info_field, it.next_func) = iterator::new_page_info_1(fetch, function() -> integer {
        return it.items.length()
    }, function() -> any {
        let b_1 = it.items
        it.items = nil
        return b_1
    })
    return it
}

export function (c: &GrpcStorageClient).delete_object(mutable ctx: context::Context, bucket: string, object: string, gen: int64, conds: &Conditions, opts: [StorageOption]...) -> Error {
    let s = call_settings(c.settings, opts...)
    let req = &storagepb::DeleteObjectRequest { bucket: bucket_resource_name(GLOBAL_PROJECT_ALIAS, bucket), object: object }
    {
        let err = apply_conds_proto("grpcStorageClient.DeleteObject", gen, conds, req)
        if err != nil {
            return err
        }
    }
    if s.user_project != "" {
        ctx = set_user_project_metadata(ctx, s.user_project)
    }
    let err_1 = run(ctx, function() -> Error {
        return c.raw.delete_object(ctx, req, s.gax...)
    }, s.retry, s.idempotent, set_retry_header_grpc(ctx))
    {
        let (s_1, ok) = status::from_error(err_1)
        if ok and (s_1.code() == codes::NOT_FOUND) {
            return err_object_not_exist
        }
    }
    return err_1
}

export function (c: &GrpcStorageClient).get_object(mutable ctx: context::Context, bucket: string, object: string, gen: int64, encryption_key: [byte], conds: &Conditions, opts: [StorageOption]...) -> (&ObjectAttrs, Error) {
    let s = call_settings(c.settings, opts...)
    let mutable req = &storagepb::GetObjectRequest { bucket: bucket_resource_name(GLOBAL_PROJECT_ALIAS, bucket), object: object, read_mask: &fieldmaskpb::FieldMask { paths: ([string]) { "*" } } }
    {
        let err = apply_conds_proto("grpcStorageClient.GetObject", gen, conds, req)
        if err != nil {
            return (nil, err)
        }
    }
    if s.user_project != "" {
        ctx = set_user_project_metadata(ctx, s.user_project)
    }
    if encryption_key != nil {
        req.common_object_request_params = to_proto_common_object_request_params(encryption_key)
    }
    let mutable attrs: &ObjectAttrs = nil
    let err_2 = run(ctx, function() -> Error {
        let (res, err_1) = c.raw.get_object(ctx, req, s.gax...)
        attrs = new_object_from_proto(res)
        return err_1
    }, s.retry, s.idempotent, set_retry_header_grpc(ctx))
    {
        let (s_1, ok) = status::from_error(err_2)
        if ok and (s_1.code() == codes::NOT_FOUND) {
            return (nil, err_object_not_exist)
        }
    }
    return (attrs, err_2)
}

export function (c: &GrpcStorageClient).update_object(mutable ctx: context::Context, bucket: string, object: string, uattrs: &ObjectAttrsToUpdate, gen: int64, encryption_key: [byte], conds: &Conditions, opts: [StorageOption]...) -> (&ObjectAttrs, Error) {
    let s = call_settings(c.settings, opts...)
    let o = uattrs.to_proto_object(bucket_resource_name(GLOBAL_PROJECT_ALIAS, bucket), object)
    let mutable req = &storagepb::UpdateObjectRequest { object: o, predefined_acl: uattrs.predefined_acl }
    {
        let err = apply_conds_proto("grpcStorageClient.UpdateObject", gen, conds, req)
        if err != nil {
            return (nil, err)
        }
    }
    if s.user_project != "" {
        ctx = set_user_project_metadata(ctx, s.user_project)
    }
    if encryption_key != nil {
        req.common_object_request_params = to_proto_common_object_request_params(encryption_key)
    }
    let mutable field_mask = &fieldmaskpb::FieldMask { paths: nil }
    if uattrs.event_based_hold != nil {
        field_mask.paths = field_mask.paths.appending("event_based_hold")
    }
    if uattrs.temporary_hold != nil {
        field_mask.paths = field_mask.paths.appending("temporary_hold")
    }
    if uattrs.content_type != nil {
        field_mask.paths = field_mask.paths.appending("content_type")
    }
    if uattrs.content_language != nil {
        field_mask.paths = field_mask.paths.appending("content_language")
    }
    if uattrs.content_encoding != nil {
        field_mask.paths = field_mask.paths.appending("content_encoding")
    }
    if uattrs.content_disposition != nil {
        field_mask.paths = field_mask.paths.appending("content_disposition")
    }
    if uattrs.cache_control != nil {
        field_mask.paths = field_mask.paths.appending("cache_control")
    }
    if not uattrs.custom_time.is_zero() {
        field_mask.paths = field_mask.paths.appending("custom_time")
    }
    if (uattrs.acl != nil) or (uattrs.predefined_acl.length() > 0) {
        field_mask.paths = field_mask.paths.appending("acl")
    }
    req.update_mask = field_mask
    let mutable attrs: &ObjectAttrs = nil
    let err_2 = run(ctx, function() -> Error {
        let (res, err_1) = c.raw.update_object(ctx, req, s.gax...)
        attrs = new_object_from_proto(res)
        return err_1
    }, s.retry, s.idempotent, set_retry_header_grpc(ctx))
    {
        let (e, ok) = status::from_error(err_2)
        if ok and (e.code() == codes::NOT_FOUND) {
            return (nil, err_object_not_exist)
        }
    }
    return (attrs, err_2)
}

export function (c: &GrpcStorageClient).delete_default_object_acl(ctx: context::Context, bucket: string, entity: ACLEntity, opts: [StorageOption]...) -> Error {
    let (attrs, mutable err) = c.get_bucket(ctx, bucket, nil, opts...)
    if err != nil {
        return err
    }
    let mutable invalid_entity = true
    let mutable acl: [ACLRule] = nil
    for a in attrs.default_object_acl {
        if a.entity != entity {
            acl = acl.appending(a)
        }
        if a.entity == entity {
            invalid_entity = false
        }
    }
    if invalid_entity {
        return fmt::errorf("storage: entity %v was not found on bucket %v, got %v. %v", entity, bucket, attrs.default_object_acl, MSG_ENTITY_NOT_SUPPORTED)
    }
    let uattrs = &BucketAttrsToUpdate { default_object_acl: acl }
    {
        (_, err) = c.update_bucket(ctx, bucket, uattrs, &BucketConditions { metageneration_match: attrs.meta_generation }, opts...)
        if err != nil {
            return err
        }
    }
    return nil
}

export function (c: &GrpcStorageClient).list_default_object_ac_ls(ctx: context::Context, bucket: string, opts: [StorageOption]...) -> ([ACLRule], Error) {
    let (attrs, err) = c.get_bucket(ctx, bucket, nil, opts...)
    if err != nil {
        return (nil, err)
    }
    return (attrs.default_object_acl, nil)
}

export function (c: &GrpcStorageClient).update_default_object_acl(ctx: context::Context, bucket: string, entity: ACLEntity, role: ACLRole, opts: [StorageOption]...) -> Error {
    let (attrs, mutable err) = c.get_bucket(ctx, bucket, nil, opts...)
    if err != nil {
        return err
    }
    let mutable acl: [ACLRule] = nil
    let acl_rule = ACLRule { entity: entity, role: role }
    acl = attrs.default_object_acl.appending(acl_rule)
    let uattrs = &BucketAttrsToUpdate { default_object_acl: acl }
    {
        (_, err) = c.update_bucket(ctx, bucket, uattrs, &BucketConditions { metageneration_match: attrs.meta_generation }, opts...)
        if err != nil {
            return err
        }
    }
    return nil
}

export function (c: &GrpcStorageClient).delete_bucket_acl(ctx: context::Context, bucket: string, entity: ACLEntity, opts: [StorageOption]...) -> Error {
    let (attrs, mutable err) = c.get_bucket(ctx, bucket, nil, opts...)
    if err != nil {
        return err
    }
    let mutable invalid_entity = true
    let mutable acl: [ACLRule] = nil
    for a in attrs.acl {
        if a.entity != entity {
            acl = acl.appending(a)
        }
        if a.entity == entity {
            invalid_entity = false
        }
    }
    if invalid_entity {
        return fmt::errorf("storage: entity %v was not found on bucket %v, got %v. %v", entity, bucket, attrs.acl, MSG_ENTITY_NOT_SUPPORTED)
    }
    let uattrs = &BucketAttrsToUpdate { acl: acl }
    {
        (_, err) = c.update_bucket(ctx, bucket, uattrs, &BucketConditions { metageneration_match: attrs.meta_generation }, opts...)
        if err != nil {
            return err
        }
    }
    return nil
}

export function (c: &GrpcStorageClient).list_bucket_ac_ls(ctx: context::Context, bucket: string, opts: [StorageOption]...) -> ([ACLRule], Error) {
    let (attrs, err) = c.get_bucket(ctx, bucket, nil, opts...)
    if err != nil {
        return (nil, err)
    }
    return (attrs.acl, nil)
}

export function (c: &GrpcStorageClient).update_bucket_acl(ctx: context::Context, bucket: string, entity: ACLEntity, role: ACLRole, opts: [StorageOption]...) -> Error {
    let (attrs, mutable err) = c.get_bucket(ctx, bucket, nil, opts...)
    if err != nil {
        return err
    }
    let mutable acl: [ACLRule] = nil
    let acl_rule = ACLRule { entity: entity, role: role }
    acl = attrs.acl.appending(acl_rule)
    let uattrs = &BucketAttrsToUpdate { acl: acl }
    {
        (_, err) = c.update_bucket(ctx, bucket, uattrs, &BucketConditions { metageneration_match: attrs.meta_generation }, opts...)
        if err != nil {
            return err
        }
    }
    return nil
}

export function (c: &GrpcStorageClient).delete_object_acl(ctx: context::Context, bucket: string, object: string, entity: ACLEntity, opts: [StorageOption]...) -> Error {
    let (attrs, mutable err) = c.get_object(ctx, bucket, object, DEFAULT_GEN, nil, nil, opts...)
    if err != nil {
        return err
    }
    let mutable invalid_entity = true
    let mutable acl: [ACLRule] = nil
    for a in attrs.acl {
        if a.entity != entity {
            acl = acl.appending(a)
        }
        if a.entity == entity {
            invalid_entity = false
        }
    }
    if invalid_entity {
        return fmt::errorf("storage: entity %v was not found on bucket %v, got %v. %v", entity, bucket, attrs.acl, MSG_ENTITY_NOT_SUPPORTED)
    }
    let uattrs = &ObjectAttrsToUpdate { acl: acl }
    {
        (_, err) = c.update_object(ctx, bucket, object, uattrs, DEFAULT_GEN, nil, &Conditions { metageneration_match: attrs.metageneration }, opts...)
        if err != nil {
            return err
        }
    }
    return nil
}

// ListObjectACLs retrieves object ACL entries. By default, it operates on the latest generation of this object.
// Selecting a specific generation of this object is not currently supported by the client.
export function (c: &GrpcStorageClient).list_object_ac_ls(ctx: context::Context, bucket: string, object: string, opts: [StorageOption]...) -> ([ACLRule], Error) {
    let (o, err) = c.get_object(ctx, bucket, object, DEFAULT_GEN, nil, nil, opts...)
    if err != nil {
        return (nil, err)
    }
    return (o.acl, nil)
}

export function (c: &GrpcStorageClient).update_object_acl(ctx: context::Context, bucket: string, object: string, entity: ACLEntity, role: ACLRole, opts: [StorageOption]...) -> Error {
    let (attrs, mutable err) = c.get_object(ctx, bucket, object, DEFAULT_GEN, nil, nil, opts...)
    if err != nil {
        return err
    }
    let mutable acl: [ACLRule] = nil
    let acl_rule = ACLRule { entity: entity, role: role }
    acl = attrs.acl.appending(acl_rule)
    let uattrs = &ObjectAttrsToUpdate { acl: acl }
    {
        (_, err) = c.update_object(ctx, bucket, object, uattrs, DEFAULT_GEN, nil, &Conditions { metageneration_match: attrs.metageneration }, opts...)
        if err != nil {
            return err
        }
    }
    return nil
}

export function (c: &GrpcStorageClient).compose_object(mutable ctx: context::Context, req: &ComposeObjectRequest, opts: [StorageOption]...) -> (&ObjectAttrs, Error) {
    let s = call_settings(c.settings, opts...)
    if s.user_project != "" {
        ctx = set_user_project_metadata(ctx, s.user_project)
    }
    let mutable dst_obj_pb = req.dst_object.attrs.to_proto_object(req.dst_bucket)
    dst_obj_pb.name = req.dst_object.name
    {
        let mutable err = apply_conds_proto("ComposeObject destination", DEFAULT_GEN, req.dst_object.conds, dst_obj_pb)
        if err != nil {
            return (nil, err)
        }
    }
    if req.send_crc32_c {
        dst_obj_pb.checksums.crc32_c = &req.dst_object.attrs.crc32_c
    }
    let mutable srcs = ([&storagepb::ComposeObjectRequest_SourceObject])::with_length(0)
    for src in req.srcs {
        let src_obj_pb = &storagepb::ComposeObjectRequest_SourceObject { name: src.name }
        {
            let mutable err_1 = apply_conds_proto("ComposeObject source", src.gen, src.conds, src_obj_pb)
            if err_1 != nil {
                return (nil, err_1)
            }
        }
        srcs = srcs.appending(src_obj_pb)
    }
    let mutable raw_req = &storagepb::ComposeObjectRequest { destination: dst_obj_pb, source_objects: srcs }
    if req.predefined_acl != "" {
        raw_req.destination_predefined_acl = req.predefined_acl
    }
    if req.dst_object.encryption_key != nil {
        raw_req.common_object_request_params = to_proto_common_object_request_params(req.dst_object.encryption_key)
    }
    let mutable obj: &storagepb::Object = nil
    let mutable err_2: Error = nil
    {
        let mutable err_3 = run(ctx, function() -> Error {
            (obj, err_2) = c.raw.compose_object(ctx, raw_req, s.gax...)
            return err_2
        }, s.retry, s.idempotent, set_retry_header_grpc(ctx))
        if err_3 != nil {
            return (nil, err_3)
        }
    }
    return (new_object_from_proto(obj), nil)
}

export function (c: &GrpcStorageClient).rewrite_object(mutable ctx: context::Context, req: &RewriteObjectRequest, opts: [StorageOption]...) -> (&RewriteObjectResponse, Error) {
    let s = call_settings(c.settings, opts...)
    let obj = req.dst_object.attrs.to_proto_object("")
    let mutable call = &storagepb::RewriteObjectRequest { source_bucket: bucket_resource_name(GLOBAL_PROJECT_ALIAS, req.src_object.bucket), source_object: req.src_object.name, rewrite_token: req.token, destination_bucket: bucket_resource_name(GLOBAL_PROJECT_ALIAS, req.dst_object.bucket), destination_name: req.dst_object.name, destination: obj, destination_kms_key: req.dst_object.key_name, destination_predefined_acl: req.predefined_acl, common_object_request_params: to_proto_common_object_request_params(req.dst_object.encryption_key) }
    if s.user_project != "" {
        ctx = set_user_project_metadata(ctx, s.user_project)
    }
    {
        let mutable err = apply_conds_proto("Copy destination", DEFAULT_GEN, req.dst_object.conds, call)
        if err != nil {
            return (nil, err)
        }
    }
    {
        let mutable err_1 = apply_source_conds_proto(req.src_object.gen, req.src_object.conds, call)
        if err_1 != nil {
            return (nil, err_1)
        }
    }
    if req.dst_object.encryption_key.length() > 0 {
        call.common_object_request_params = to_proto_common_object_request_params(req.dst_object.encryption_key)
    }
    if req.src_object.encryption_key.length() > 0 {
        let src_params = to_proto_common_object_request_params(req.src_object.encryption_key)
        call.copy_source_encryption_algorithm = src_params.get_encryption_algorithm()
        call.copy_source_encryption_key_bytes = src_params.get_encryption_key_bytes()
        call.copy_source_encryption_key_sha256_bytes = src_params.get_encryption_key_sha256_bytes()
    }
    call.max_bytes_rewritten_per_call = req.max_bytes_rewritten_per_call
    let mutable res: &storagepb::RewriteResponse = nil
    let mutable err_2: Error = nil
    let retry_call = function() -> Error {
        (res, err_2) = c.raw.rewrite_object(ctx, call, s.gax...)
        return err_2
    }
    {
        let mutable err_3 = run(ctx, retry_call, s.retry, s.idempotent, set_retry_header_grpc(ctx))
        if err_3 != nil {
            return (nil, err_3)
        }
    }
    let r = &RewriteObjectResponse { done: res.get_done(), written: res.get_total_bytes_rewritten(), size: res.get_object_size(), token: res.get_rewrite_token(), resource: new_object_from_proto(res.get_resource()) }
    return (r, nil)
}

export function (c: &GrpcStorageClient).new_range_reader(mutable ctx: context::Context, mutable params: &NewRangeReaderParams, opts: [StorageOption]...) -> (&Reader, Error) {
    let mutable r: &Reader = nil
    let mutable err: Error = nil
    function() {
        ctx = trace::start_span(ctx, "cloud.google.com/go/storage.grpcStorageClient.NewRangeReader")
        defer function() {
            trace::end_span(ctx, err)
        }()
        let s = call_settings(c.settings, opts...)
        if s.user_project != "" {
            ctx = set_user_project_metadata(ctx, s.user_project)
        }
        let b = bucket_resource_name(GLOBAL_PROJECT_ALIAS, params.bucket)
        let mutable req = &storagepb::ReadObjectRequest { bucket: b, object: params.object, common_object_request_params: to_proto_common_object_request_params(params.encryption_key) }
        if params.gen >= 0 {
            req.generation = params.gen
        }
        let reopen = function(seen: int64) -> (&ReadStreamResponse, context::CancelFunc, Error) {
            {
                let mutable err_1 = ctx.err()
                if err_1 != nil {
                    return (nil, nil, err_1)
                }
            }
            let (cc, cancel) = context::with_cancel(ctx)
            req.read_offset = params.offset + seen
            if params.length < 0 {
                params.length = 0
            }
            if params.length > 0 {
                req.read_limit = params.length - seen
            }
            {
                let mutable err_2 = apply_conds_proto("gRPCReader.reopen", params.gen, params.conds, req)
                if err_2 != nil {
                    cancel()
                    return (nil, nil, err_2)
                }
            }
            let mutable stream: storagepb::Storage_ReadObjectClient = nil
            let mutable msg: &storagepb::ReadObjectResponse = nil
            let mutable err_3: Error = nil
            err_3 = run(cc, function() -> Error {
                (stream, err_3) = c.raw.read_object(cc, req, s.gax...)
                if err_3 != nil {
                    return err_3
                }
                (msg, err_3) = stream.recv()
                {
                    let (s_1, ok) = status::from_error(err_3)
                    if ok and (s_1.code() == codes::NOT_FOUND) {
                        return err_object_not_exist
                    }
                }
                return err_3
            }, s.retry, s.idempotent, set_retry_header_grpc(ctx))
            if err_3 != nil {
                cancel()
                return (nil, nil, err_3)
            }
            return (&ReadStreamResponse { stream: stream, response: msg }, cancel, nil)
        }
        let (res, cancel_1, _tmp) = reopen(0)
        err = _tmp
        if err != nil {
            (r, err) = (nil, err)
            return
        }
        let mutable msg_1 = res.response
        let obj = msg_1.get_metadata()
        let size = obj.get_size()
        r = &Reader { attrs: ReaderObjectAttrs { size: size, content_type: obj.get_content_type(), content_encoding: obj.get_content_encoding(), cache_control: obj.get_cache_control(), last_modified: obj.get_update_time().as_time(), metageneration: obj.get_metageneration(), generation: obj.get_generation() }, reader: &GRPCReader { stream: res.stream, reopen: reopen, cancel: cancel_1, size: size, leftovers: msg_1.get_checksummed_data().get_content(), settings: s } }
        let cr = msg_1.get_content_range()
        if cr != nil {
            r.attrs.start_offset = cr.get_start()
            r.remain_field = cr.get_end() - cr.get_start()
        } else {
            r.remain_field = size
        }
        {
            let checksums = msg_1.get_object_checksums()
            if (checksums != nil) and (checksums.crc32_c != nil) and (params.offset == 0) and (params.length == 0) {
                r.want_crc = checksums.get_crc32_c()
                r.check_crc = true
            }
        }
        (r, err) = (r, nil)
        return
    }()
    return (r, err)
}

export function (c: &GrpcStorageClient).open_writer(params: &OpenWriterParams, opts: [StorageOption]...) -> (&io::PipeWriter, Error) {
    let s = call_settings(c.settings, opts...)
    let mutable offset: int64 = 0
    let errorf = params.set_error
    let progress = params.progress
    let set_obj = params.set_obj
    let (pr, pw) = io::pipe()
    let mutable gw = new_grpc_writer(c, params, pr)
    gw.settings = s
    if s.user_project != "" {
        gw.ctx = set_user_project_metadata(gw.ctx, s.user_project)
    }
    concurrently { function() {
        defer close(params.donec)
        loop {
            let (recvd, done_reading, mutable err) = gw.read_1()
            if err != nil {
                err = check_canceled(err)
                errorf(err)
                pr.close_with_error(err)
                return
            }
            if not done_reading and (gw.upid == "") {
                err = gw.start_resumable_upload()
                if err != nil {
                    err = check_canceled(err)
                    errorf(err)
                    pr.close_with_error(err)
                    return
                }
            }
            let (o, off, finalized, _tmp) = gw.upload_buffer(recvd, offset, done_reading)
            err = _tmp
            if err != nil {
                err = check_canceled(err)
                errorf(err)
                pr.close_with_error(err)
                return
            }
            offset = off
            progress(offset)
            if done_reading and finalized {
                set_obj(new_object_from_proto(o))
                return
            }
        }
    }() }
    return (pw, nil)
}

export function (c: &GrpcStorageClient).get_iam_policy(ctx: context::Context, resource: string, version: int32, opts: [StorageOption]...) -> (&iampb::Policy, Error) {
    let s = call_settings(c.settings, opts...)
    let req = &iampb::GetIamPolicyRequest { resource: bucket_resource_name(GLOBAL_PROJECT_ALIAS, resource), options: &iampb::GetPolicyOptions { requested_policy_version: version } }
    let mutable rp: &iampb::Policy = nil
    let mutable err_1 = run(ctx, function() -> Error {
        let mutable err: Error = nil
        (rp, err) = c.raw.get_iam_policy(ctx, req, s.gax...)
        return err
    }, s.retry, s.idempotent, set_retry_header_grpc(ctx))
    return (rp, err_1)
}

export function (c: &GrpcStorageClient).set_iam_policy(ctx: context::Context, resource: string, policy: &iampb::Policy, opts: [StorageOption]...) -> Error {
    let s = call_settings(c.settings, opts...)
    let req = &iampb::SetIamPolicyRequest { resource: bucket_resource_name(GLOBAL_PROJECT_ALIAS, resource), policy: policy }
    return run(ctx, function() -> Error {
        let (_, err) = c.raw.set_iam_policy(ctx, req, s.gax...)
        return err
    }, s.retry, s.idempotent, set_retry_header_grpc(ctx))
}

export function (c: &GrpcStorageClient).test_iam_permissions(ctx: context::Context, resource: string, permissions: [string], opts: [StorageOption]...) -> ([string], Error) {
    let s = call_settings(c.settings, opts...)
    let req = &iampb::TestIamPermissionsRequest { resource: bucket_resource_name(GLOBAL_PROJECT_ALIAS, resource), permissions: permissions }
    let mutable res: &iampb::TestIamPermissionsResponse = nil
    let mutable err_1 = run(ctx, function() -> Error {
        let mutable err: Error = nil
        (res, err) = c.raw.test_iam_permissions(ctx, req, s.gax...)
        return err
    }, s.retry, s.idempotent, set_retry_header_grpc(ctx))
    if err_1 != nil {
        return (nil, err_1)
    }
    return (res.permissions, nil)
}

export function (c: &GrpcStorageClient).get_hmac_key(mutable ctx: context::Context, project: string, access_id: string, opts: [StorageOption]...) -> (&HMACKey, Error) {
    let s = call_settings(c.settings, opts...)
    let req = &storagepb::GetHmacKeyRequest { access_id: access_id, project: to_project_resource(project) }
    if s.user_project != "" {
        ctx = set_user_project_metadata(ctx, s.user_project)
    }
    let mutable metadata_1: &storagepb::HmacKeyMetadata = nil
    let mutable err_1 = run(ctx, function() -> Error {
        let mutable err: Error = nil
        (metadata_1, err) = c.raw.get_hmac_key(ctx, req, s.gax...)
        return err
    }, s.retry, s.idempotent, set_retry_header_grpc(ctx))
    if err_1 != nil {
        return (nil, err_1)
    }
    return (to_hmac_key_from_proto(metadata_1), nil)
}

export function (c: &GrpcStorageClient).list_hmac_keys(mutable ctx: context::Context, project: string, service_account_email: string, show_deleted_keys: boolean, opts: [StorageOption]...) -> &HMACKeysIterator {
    let s = call_settings(c.settings, opts...)
    let req = &storagepb::ListHmacKeysRequest { project: to_project_resource(project), service_account_email: service_account_email, show_deleted_keys: show_deleted_keys }
    if s.user_project != "" {
        ctx = set_user_project_metadata(ctx, s.user_project)
    }
    let mutable it = &HMACKeysIterator { ctx: ctx, project_id: project, retry: s.retry }
    let gitr = c.raw.list_hmac_keys(it.ctx, req, s.gax...)
    let fetch = function(page_size: integer, page_token: string) -> (string, Error) {
        let mutable token: string = ""
        _ = token
        let mutable err: Error = nil
        _ = err
        let mutable hmac_keys: [&storagepb::HmacKeyMetadata] = nil
        err = run(it.ctx, function() -> Error {
            (hmac_keys, token, err) = gitr.internal_fetch(page_size, page_token)
            return err
        }, s.retry, s.idempotent, set_retry_header_grpc(ctx))
        if err != nil {
            return ("", err)
        }
        for hkmd in hmac_keys {
            let hk = to_hmac_key_from_proto(hkmd)
            it.hmac_keys = it.hmac_keys.appending(hk)
        }
        return (token, nil)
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

export function (c: &GrpcStorageClient).update_hmac_key(mutable ctx: context::Context, project: string, service_account_email: string, access_id: string, attrs: &HMACKeyAttrsToUpdate, opts: [StorageOption]...) -> (&HMACKey, Error) {
    let s = call_settings(c.settings, opts...)
    let hk = &storagepb::HmacKeyMetadata { access_id: access_id, project: to_project_resource(project), service_account_email: service_account_email, state_1: (attrs.state as string), etag: attrs.etag }
    let paths: [string] = nil
    let mutable field_mask = &fieldmaskpb::FieldMask { paths: paths }
    if attrs.state != "" {
        field_mask.paths = field_mask.paths.appending("state")
    }
    let req = &storagepb::UpdateHmacKeyRequest { hmac_key: hk, update_mask: field_mask }
    if s.user_project != "" {
        ctx = set_user_project_metadata(ctx, s.user_project)
    }
    let mutable metadata_1: &storagepb::HmacKeyMetadata = nil
    let mutable err_1 = run(ctx, function() -> Error {
        let mutable err: Error = nil
        (metadata_1, err) = c.raw.update_hmac_key(ctx, req, s.gax...)
        return err
    }, s.retry, s.idempotent, set_retry_header_grpc(ctx))
    if err_1 != nil {
        return (nil, err_1)
    }
    return (to_hmac_key_from_proto(metadata_1), nil)
}

export function (c: &GrpcStorageClient).create_hmac_key(mutable ctx: context::Context, project: string, service_account_email: string, opts: [StorageOption]...) -> (&HMACKey, Error) {
    let s = call_settings(c.settings, opts...)
    let req = &storagepb::CreateHmacKeyRequest { project: to_project_resource(project), service_account_email: service_account_email }
    if s.user_project != "" {
        ctx = set_user_project_metadata(ctx, s.user_project)
    }
    let mutable res: &storagepb::CreateHmacKeyResponse = nil
    let mutable err_1 = run(ctx, function() -> Error {
        let mutable err: Error = nil
        (res, err) = c.raw.create_hmac_key(ctx, req, s.gax...)
        return err
    }, s.retry, s.idempotent, set_retry_header_grpc(ctx))
    if err_1 != nil {
        return (nil, err_1)
    }
    let mutable key = to_hmac_key_from_proto(res.metadata)
    key.secret = base64::std_encoding.encode_to_string(res.secret_key_bytes)
    return (key, nil)
}

export function (c: &GrpcStorageClient).delete_hmac_key(mutable ctx: context::Context, project: string, access_id: string, opts: [StorageOption]...) -> Error {
    let s = call_settings(c.settings, opts...)
    let req = &storagepb::DeleteHmacKeyRequest { access_id: access_id, project: to_project_resource(project) }
    if s.user_project != "" {
        ctx = set_user_project_metadata(ctx, s.user_project)
    }
    return run(ctx, function() -> Error {
        return c.raw.delete_hmac_key(ctx, req, s.gax...)
    }, s.retry, s.idempotent, set_retry_header_grpc(ctx))
}

export function (c: &GrpcStorageClient).list_notifications(mutable ctx: context::Context, bucket: string, opts: [StorageOption]...) -> ({string: &Notification}, Error) {
    let mutable n: {string: &Notification} = nil
    let mutable err: Error = nil
    function() {
        ctx = trace::start_span(ctx, "cloud.google.com/go/storage.grpcStorageClient.ListNotifications")
        defer function() {
            trace::end_span(ctx, err)
        }()
        let s = call_settings(c.settings, opts...)
        if s.user_project != "" {
            ctx = set_user_project_metadata(ctx, s.user_project)
        }
        let mutable req = &storagepb::ListNotificationConfigsRequest { parent: bucket_resource_name(GLOBAL_PROJECT_ALIAS, bucket) }
        let mutable notifications: [&storagepb::NotificationConfig] = nil
        err = run(ctx, function() -> Error {
            let gitr = c.raw.list_notification_configs(ctx, req, s.gax...)
            loop {
                let (items, next_page_token, err_1) = gitr.internal_fetch((req.get_page_size() as integer), req.get_page_token())
                if err_1 != nil {
                    return err_1
                }
                notifications = notifications.extend(items)
                if next_page_token == "" {
                    return err_1
                }
                req.page_token = next_page_token
            }
        }, s.retry, s.idempotent, set_retry_header_grpc(ctx))
        if err != nil {
            (n, err) = (nil, err)
            return
        }
        (n, err) = (notifications_to_map_from_proto(notifications), nil)
        return
    }()
    return (n, err)
}

export function (c: &GrpcStorageClient).create_notification(mutable ctx: context::Context, bucket: string, n: &Notification, opts: [StorageOption]...) -> (&Notification, Error) {
    let mutable ret: &Notification = nil
    let mutable err: Error = nil
    function() {
        ctx = trace::start_span(ctx, "cloud.google.com/go/storage.grpcStorageClient.CreateNotification")
        defer function() {
            trace::end_span(ctx, err)
        }()
        let s = call_settings(c.settings, opts...)
        let req = &storagepb::CreateNotificationConfigRequest { parent: bucket_resource_name(GLOBAL_PROJECT_ALIAS, bucket), notification_config: to_proto_notification(n) }
        let mutable pbn: &storagepb::NotificationConfig = nil
        err = run(ctx, function() -> Error {
            let mutable err_1: Error = nil
            (pbn, err_1) = c.raw.create_notification_config(ctx, req, s.gax...)
            return err_1
        }, s.retry, s.idempotent, set_retry_header_grpc(ctx))
        if err != nil {
            (ret, err) = (nil, err)
            return
        }
        (ret, err) = (to_notification_from_proto(pbn), err)
        return
    }()
    return (ret, err)
}

export function (c: &GrpcStorageClient).delete_notification(mutable ctx: context::Context, bucket: string, id: string, opts: [StorageOption]...) -> Error {
    let mutable err: Error = nil
    function() {
        ctx = trace::start_span(ctx, "cloud.google.com/go/storage.grpcStorageClient.DeleteNotification")
        defer function() {
            trace::end_span(ctx, err)
        }()
        let s = call_settings(c.settings, opts...)
        let req = &storagepb::DeleteNotificationConfigRequest { name: id }
        err = run(ctx, function() -> Error {
            return c.raw.delete_notification_config(ctx, req, s.gax...)
        }, s.retry, s.idempotent, set_retry_header_grpc(ctx))
        return
    }()
    return err
}

// setUserProjectMetadata appends a project ID to the outgoing Context metadata
// via the x-goog-user-project system parameter defined at
// https://cloud.google.com/apis/docs/system-parameters. This is only for
// billing purposes, and is generally optional, except for requester-pays
// buckets.
function set_user_project_metadata(ctx: context::Context, project: string) -> context::Context {
    return metadata::append_to_outgoing_context(ctx, "x-goog-user-project", project)
}

struct ReadStreamResponse {
    stream: storagepb::Storage_ReadObjectClient,
    response: &storagepb::ReadObjectResponse,
}

struct GRPCReader {
    seen: int64,
    size: int64,
    stream: storagepb::Storage_ReadObjectClient,
    reopen: (seen: int64) -> (&ReadStreamResponse, context::CancelFunc, Error),
    leftovers: [byte],
    cancel: context::CancelFunc,
    settings: &Settings,
}

// Read reads bytes into the user's buffer from an open gRPC stream.
export function (mutable r: &GRPCReader).read(p: [byte]) -> (integer, Error) {
    if r.stream == nil {
        return (0, fmt::errorf("reader has been closed"))
    }
    if (r.size != 0) and (r.size == r.seen) {
        return (0, io::eof)
    }
    let mutable n: integer = 0
    if r.leftovers.length() > 0 {
        n = p.copy_from(r.leftovers)
        r.seen += (n as int64)
        r.leftovers = r.leftovers[n..]
        return (n, nil)
    }
    let (msg, err) = r.recv()
    if err != nil {
        return (0, err)
    }
    let content = msg.get_checksummed_data().get_content()
    n = p[n..].copy_from(content)
    let leftover = content.length() - n
    if leftover > 0 {
        r.leftovers = content[n..]
    }
    r.seen += (n as int64)
    return (n, nil)
}

// Close cancels the read stream's context in order for it to be closed and
// collected.
export function (mutable r: &GRPCReader).close() -> Error {
    if r.cancel != nil {
        r.cancel()
    }
    r.stream = nil
    return nil
}

// recv attempts to Recv the next message on the stream. In the event
// that a retryable error is encountered, the stream will be closed, reopened,
// and Recv again. This will attempt to Recv until one of the following is true:
//
// * Recv is successful
// * A non-retryable error is encountered
// * The Reader's context is canceled
//
// The last error received is the one that is returned, which could be from
// an attempt to reopen the stream.
function (r: &GRPCReader).recv() -> (&storagepb::ReadObjectResponse, Error) {
    let (mutable msg, mutable err) = r.stream.recv()
    let mutable should_retry_1 = should_retry
    if (r.settings.retry != nil) and (r.settings.retry.should_retry != nil) {
        should_retry_1 = r.settings.retry.should_retry
    }
    if (err != nil) and should_retry_1(err) {
        (msg, err) = r.reopen_stream()
    }
    return (msg, err)
}

// reopenStream "closes" the existing stream and attempts to reopen a stream and
// sets the Reader's stream and cancelStream properties in the process.
function (mutable r: &GRPCReader).reopen_stream() -> (&storagepb::ReadObjectResponse, Error) {
    r.close()
    let (res, cancel, err) = r.reopen(r.seen)
    if err != nil {
        return (nil, err)
    }
    r.stream = res.stream
    r.cancel = cancel
    return (res.response, nil)
}

function new_grpc_writer(c: &GrpcStorageClient, params: &OpenWriterParams, r: io::Reader) -> &GRPCWriter {
    let mutable size = params.chunk_size
    if params.chunk_size == 0 {
        size = MAX_PER_MESSAGE_WRITE_SIZE
    }
    return &GRPCWriter { buf: ([byte])::with_length(size), c: c, ctx: params.ctx, reader: r, bucket: params.bucket, attrs: params.attrs, conds: params.conds, encryption_key: params.encryption_key, send_crc32_c: params.send_crc32_c }
}

// gRPCWriter is a wrapper around the the gRPC client-stream API that manages
// sending chunks of data provided by the user over the stream.
struct GRPCWriter {
    c: &GrpcStorageClient,
    buf: [byte],
    reader: io::Reader,
    ctx: context::Context,
    bucket: string,
    attrs: &ObjectAttrs,
    conds: &Conditions,
    encryption_key: [byte],
    settings: &Settings,
    send_crc32_c: boolean,
    stream: storagepb::Storage_WriteObjectClient,
    upid: string,
}

// startResumableUpload initializes a Resumable Upload with gRPC and sets the
// upload ID on the Writer.
function (mutable w: &GRPCWriter).start_resumable_upload() -> Error {
    let (spec, err) = w.write_object_spec()
    if err != nil {
        return err
    }
    let mutable req = &storagepb::StartResumableWriteRequest { write_object_spec: spec, common_object_request_params: to_proto_common_object_request_params(w.encryption_key) }
    req.object_checksums = to_proto_checksums(w.send_crc32_c, w.attrs)
    return run(w.ctx, function() -> Error {
        let (upres, err_1) = w.c.raw.start_resumable_write(w.ctx, req)
        w.upid = upres.get_upload_id()
        return err_1
    }, w.settings.retry, w.settings.idempotent, set_retry_header_grpc(w.ctx))
}

// queryProgress is a helper that queries the status of the resumable upload
// associated with the given upload ID.
function (w: &GRPCWriter).query_progress() -> (int64, Error) {
    let mutable persisted_size: int64 = 0
    let err_1 = run(w.ctx, function() -> Error {
        let (q, err) = w.c.raw.query_write_status(w.ctx, &storagepb::QueryWriteStatusRequest { upload_id: w.upid })
        persisted_size = q.get_persisted_size()
        return err
    }, w.settings.retry, true, set_retry_header_grpc(w.ctx))
    return (persisted_size, err_1)
}

// uploadBuffer opens a Write stream and uploads the buffer at the given offset (if
// uploading a chunk for a resumable uploadBuffer), and will mark the write as
// finished if we are done receiving data from the user. The resulting write
// offset after uploading the buffer is returned, as well as a boolean
// indicating if the Object has been finalized. If it has been finalized, the
// final Object will be returned as well. Finalizing the upload is primarily
// important for Resumable Uploads. A simple or multi-part upload will always
// be finalized once the entire buffer has been written.
function (mutable w: &GRPCWriter).upload_buffer(recvd: integer, start: int64, done_reading: boolean) -> (&storagepb::Object, int64, boolean, Error) {
    let mutable err: Error = nil
    let mutable finish_write: boolean = false
    let mutable sent: integer = 0
    let mutable limit: integer = MAX_PER_MESSAGE_WRITE_SIZE
    let mutable should_retry_1 = should_retry
    if (w.settings.retry != nil) and (w.settings.retry.should_retry != nil) {
        should_retry_1 = w.settings.retry.should_retry
    }
    let mutable offset = start
    let to_write = w.buf[..<recvd]
    loop {
        let first = sent == 0
        let below_limit = (recvd - sent) <= limit
        if below_limit {
            limit = recvd - sent
        }
        if below_limit and done_reading {
            finish_write = true
        }
        let data = to_write[sent..<sent + limit]
        let mutable req = &storagepb::WriteObjectRequest { data: &storagepb::WriteObjectRequest_ChecksummedData { checksummed_data: &storagepb::ChecksummedData { content: data } }, write_offset: offset, finish_write: finish_write }
        if first {
            let ctx = gapic::insert_metadata(w.ctx, metadata::pairs("x-goog-request-params", "bucket=" + url::query_escape(w.bucket)))
            (w.stream, err) = w.c.raw.write_object(ctx)
            if err != nil {
                return (nil, 0, false, err)
            }
            if w.upid != "" {
                req.first_message = &storagepb::WriteObjectRequest_UploadId { upload_id: w.upid }
            } else {
                let (spec, mutable err_1) = w.write_object_spec()
                if err_1 != nil {
                    return (nil, 0, false, err_1)
                }
                req.first_message = &storagepb::WriteObjectRequest_WriteObjectSpec { write_object_spec: spec }
                req.common_object_request_params = to_proto_common_object_request_params(w.encryption_key)
                req.object_checksums = to_proto_checksums(w.send_crc32_c, w.attrs)
            }
        }
        err = w.stream.send(req)
        if err == io::eof {
            (_, err) = w.stream.close_and_recv()
            if should_retry_1(err) {
                sent = 0
                finish_write = false
                (offset, err) = w.determine_offset(start)
                if err == nil {
                    continue
                }
            }
        }
        if err != nil {
            return (nil, 0, false, err)
        }
        sent += data.length()
        offset += (data.length() as int64)
        if (recvd - sent) > 0 {
            continue
        }
        let (resp, finalized, mutable err_2) = w.commit()
        if should_retry_1(err_2) {
            sent = 0
            finish_write = false
            (offset, err_2) = w.determine_offset(start)
            if err_2 == nil {
                continue
            }
        }
        if err_2 != nil {
            return (nil, 0, false, err_2)
        }
        return (resp.get_resource(), offset, finalized, nil)
    }
}

// determineOffset either returns the offset given to it in the case of a simple
// upload, or queries the write status in the case a resumable upload is being
// used.
function (w: &GRPCWriter).determine_offset(mutable offset: int64) -> (int64, Error) {
    if w.upid != "" {
        let (committed, err) = w.query_progress()
        if err != nil {
            return (0, err)
        }
        offset = committed
    }
    return (offset, nil)
}

// commit closes the stream to commit the data sent and potentially receive
// the finalized object if finished uploading. If the last request sent
// indicated that writing was finished, the Object will be finalized and
// returned. If not, then the Object will be nil, and the boolean returned will
// be false.
function (mutable w: &GRPCWriter).commit() -> (&storagepb::WriteObjectResponse, boolean, Error) {
    let mutable finalized = true
    let (resp, mutable err) = w.stream.close_and_recv()
    if err == io::eof {
        finalized = false
        err = nil
    }
    w.stream = nil
    return (resp, finalized, err)
}

// writeObjectSpec constructs a WriteObjectSpec proto using the Writer's
// ObjectAttrs and applies its Conditions. This is only used for gRPC.
function (w: &GRPCWriter).write_object_spec() -> (&storagepb::WriteObjectSpec, Error) {
    let attrs = *w.attrs
    let spec = &storagepb::WriteObjectSpec { resource: attrs.to_proto_object(w.bucket) }
    {
        let err = apply_conds_proto("WriteObject", DEFAULT_GEN, w.conds, spec)
        if err != nil {
            return (nil, err)
        }
    }
    return (spec, nil)
}

// read copies the data in the reader to the given buffer and reports how much
// data was read into the buffer and if there is no more data to read (EOF).
// Furthermore, if the attrs.ContentType is unset, the first bytes of content
// will be sniffed for a matching content type.
function (mutable w: &GRPCWriter).read_1() -> (integer, boolean, Error) {
    if w.attrs.content_type == "" {
        (w.reader, w.attrs.content_type) = gax::determine_content_type(w.reader)
    }
    let mutable n: integer = -1
    let mutable recvd: integer = 0
    let mutable err: Error = nil
    while (err == nil) and (n != 0) {
        (n, err) = w.reader.read(w.buf[recvd..])
        recvd += n
    }
    let mutable done: boolean = false
    if err == io::eof {
        done = true
        err = nil
    }
    return (recvd, done, err)
}

function check_canceled(err: Error) -> Error {
    if status::code(err) == codes::CANCELED {
        return context::canceled
    }
    return err
}
