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
import io
import time
import "cloud.google.com/go/iam/apiv1/iampb"
import "github.com/googleapis/gax-go/v2" as gax
import "google.golang.org/api/option"

// storageClient is an internal-only interface designed to separate the
// transport-specific logic of making Storage API calls from the logic of the
// client library.
//
// Implementation requirements beyond implementing the interface include:
// * factory method(s) must accept a `userProject string` param
// * `settings` must be retained per instance
// * `storageOption`s must be resolved in the order they are received
// * all API errors must be wrapped in the gax-go APIError type
// * any unimplemented interface methods must return a StorageUnimplementedErr
//
// TODO(noahdietz): This interface is currently not used in the production code
// paths
interface StorageClient {
    function get_service_account(ctx: context::Context, project: string, opts: [StorageOption]...) -> (string, Error)
    function create_bucket(ctx: context::Context, project: string, bucket: string, attrs: &BucketAttrs, opts: [StorageOption]...) -> (&BucketAttrs, Error)
    function list_buckets(ctx: context::Context, project: string, opts: [StorageOption]...) -> &BucketIterator
    function close() -> Error
    function delete_bucket(ctx: context::Context, bucket: string, conds: &BucketConditions, opts: [StorageOption]...) -> Error
    function get_bucket(ctx: context::Context, bucket: string, conds: &BucketConditions, opts: [StorageOption]...) -> (&BucketAttrs, Error)
    function update_bucket(ctx: context::Context, bucket: string, uattrs: &BucketAttrsToUpdate, conds: &BucketConditions, opts: [StorageOption]...) -> (&BucketAttrs, Error)
    function lock_bucket_retention_policy(ctx: context::Context, bucket: string, conds: &BucketConditions, opts: [StorageOption]...) -> Error
    function list_objects(ctx: context::Context, bucket: string, q: &Query, opts: [StorageOption]...) -> &ObjectIterator
    function delete_object(ctx: context::Context, bucket: string, object: string, gen: int64, conds: &Conditions, opts: [StorageOption]...) -> Error
    function get_object(ctx: context::Context, bucket: string, object: string, gen: int64, encryption_key: [byte], conds: &Conditions, opts: [StorageOption]...) -> (&ObjectAttrs, Error)
    function update_object(ctx: context::Context, bucket: string, object: string, uattrs: &ObjectAttrsToUpdate, gen: int64, encryption_key: [byte], conds: &Conditions, opts: [StorageOption]...) -> (&ObjectAttrs, Error)
    function delete_default_object_acl(ctx: context::Context, bucket: string, entity: ACLEntity, opts: [StorageOption]...) -> Error
    function list_default_object_ac_ls(ctx: context::Context, bucket: string, opts: [StorageOption]...) -> ([ACLRule], Error)
    function update_default_object_acl(ctx: context::Context, bucket: string, entity: ACLEntity, role: ACLRole, opts: [StorageOption]...) -> Error
    function delete_bucket_acl(ctx: context::Context, bucket: string, entity: ACLEntity, opts: [StorageOption]...) -> Error
    function list_bucket_ac_ls(ctx: context::Context, bucket: string, opts: [StorageOption]...) -> ([ACLRule], Error)
    function update_bucket_acl(ctx: context::Context, bucket: string, entity: ACLEntity, role: ACLRole, opts: [StorageOption]...) -> Error
    function delete_object_acl(ctx: context::Context, bucket: string, object: string, entity: ACLEntity, opts: [StorageOption]...) -> Error
    function list_object_ac_ls(ctx: context::Context, bucket: string, object: string, opts: [StorageOption]...) -> ([ACLRule], Error)
    function update_object_acl(ctx: context::Context, bucket: string, object: string, entity: ACLEntity, role: ACLRole, opts: [StorageOption]...) -> Error
    function compose_object(ctx: context::Context, req: &ComposeObjectRequest, opts: [StorageOption]...) -> (&ObjectAttrs, Error)
    function rewrite_object(ctx: context::Context, req: &RewriteObjectRequest, opts: [StorageOption]...) -> (&RewriteObjectResponse, Error)
    function new_range_reader(ctx: context::Context, params: &NewRangeReaderParams, opts: [StorageOption]...) -> (&Reader, Error)
    function open_writer(params: &OpenWriterParams, opts: [StorageOption]...) -> (&io::PipeWriter, Error)
    function get_iam_policy(ctx: context::Context, resource: string, version: int32, opts: [StorageOption]...) -> (&iampb::Policy, Error)
    function set_iam_policy(ctx: context::Context, resource: string, policy: &iampb::Policy, opts: [StorageOption]...) -> Error
    function test_iam_permissions(ctx: context::Context, resource: string, permissions: [string], opts: [StorageOption]...) -> ([string], Error)
    function get_hmac_key(ctx: context::Context, project: string, access_id: string, opts: [StorageOption]...) -> (&HMACKey, Error)
    function list_hmac_keys(ctx: context::Context, project: string, service_account_email: string, show_deleted_keys: boolean, opts: [StorageOption]...) -> &HMACKeysIterator
    function update_hmac_key(ctx: context::Context, project: string, service_account_email: string, access_id: string, attrs: &HMACKeyAttrsToUpdate, opts: [StorageOption]...) -> (&HMACKey, Error)
    function create_hmac_key(ctx: context::Context, project: string, service_account_email: string, opts: [StorageOption]...) -> (&HMACKey, Error)
    function delete_hmac_key(ctx: context::Context, project: string, access_id: string, opts: [StorageOption]...) -> Error
    function list_notifications(ctx: context::Context, bucket: string, opts: [StorageOption]...) -> ({string: &Notification}, Error)
    function create_notification(ctx: context::Context, bucket: string, n: &Notification, opts: [StorageOption]...) -> (&Notification, Error)
    function delete_notification(ctx: context::Context, bucket: string, id: string, opts: [StorageOption]...) -> Error
}

// settings contains transport-agnostic configuration for API calls made via
// the storageClient inteface. All implementations must utilize settings
// and respect those that are applicable.
struct Settings {
    retry: &RetryConfig,
    gax: [gax::CallOption],
    idempotent: boolean,
    client_option: [option::ClientOption],
    user_project: string,
}

function init_settings(opts: [StorageOption]...) -> &Settings {
    let s = &Settings {}
    resolve_options(s, opts...)
    return s
}

function resolve_options(s: &Settings, opts: [StorageOption]...) {
    for o in opts {
        o.apply(s)
    }
}

// callSettings is a helper for resolving storage options against the settings
// in the context of an individual call. This is to ensure that client-level
// default settings are not mutated by two different calls getting options.
//
// Example: s := callSettings(c.settings, opts...)
function call_settings(defaults: &Settings, opts: [StorageOption]...) -> &Settings {
    if defaults == nil {
        return nil
    }
    let cs = *defaults
    resolve_options(&cs, opts...)
    return &cs
}

// makeStorageOpts is a helper for generating a set of storageOption based on
// idempotency, retryConfig, and userProject. All top-level client operations
// will generally have to pass these options through the interface.
function make_storage_opts(is_idempotent: boolean, retry: &RetryConfig, user_project: string) -> [StorageOption] {
    let mutable opts = ([StorageOption]) { idempotent(is_idempotent) }
    if retry != nil {
        opts = opts.appending(with_retry_config(retry))
    }
    if user_project != "" {
        opts = opts.appending(with_user_project(user_project))
    }
    return opts
}

// storageOption is the transport-agnostic call option for the storageClient
// interface.
interface StorageOption {
    function apply(s: &Settings)
}

function with_gax_options(opts: [gax::CallOption]...) -> StorageOption {
    return &GaxOption { opts: opts }
}

struct GaxOption {
    opts: [gax::CallOption],
}

export function (o: &GaxOption).apply(mutable s: &Settings) {
    s.gax = o.opts
}

function with_retry_config(rc: &RetryConfig) -> StorageOption {
    return &RetryOption_1 { rc: rc }
}

struct RetryOption_1 {
    rc: &RetryConfig,
}

export function (o: &RetryOption_1).apply(mutable s: &Settings) {
    s.retry = o.rc
}

function idempotent(i: boolean) -> StorageOption {
    return &IdempotentOption { idempotency: i }
}

struct IdempotentOption {
    idempotency: boolean,
}

export function (o: &IdempotentOption).apply(mutable s: &Settings) {
    s.idempotent = o.idempotency
}

function with_client_options(opts: [option::ClientOption]...) -> StorageOption {
    return &ClientOption { opts: opts }
}

struct ClientOption {
    opts: [option::ClientOption],
}

export function (o: &ClientOption).apply(mutable s: &Settings) {
    s.client_option = o.opts
}

function with_user_project(project: string) -> StorageOption {
    return &UserProjectOption { project: project }
}

struct UserProjectOption {
    project: string,
}

export function (o: &UserProjectOption).apply(mutable s: &Settings) {
    s.user_project = o.project
}

struct OpenWriterParams {
    ctx: context::Context,
    chunk_size: integer,
    chunk_retry_deadline: time::Duration,
    bucket: string,
    attrs: &ObjectAttrs,
    conds: &Conditions,
    encryption_key: [byte],
    send_crc32_c: boolean,
    donec: Channel<struct {}>,
    set_error: (Error) -> unit,
    progress: (int64) -> unit,
    set_obj: (&ObjectAttrs) -> unit,
}

struct NewRangeReaderParams {
    bucket: string,
    conds: &Conditions,
    encryption_key: [byte],
    gen: int64,
    length: int64,
    object: string,
    offset: int64,
    read_compressed: boolean,
}

struct ComposeObjectRequest {
    dst_bucket: string,
    dst_object: DestinationObject,
    srcs: [SourceObject],
    predefined_acl: string,
    send_crc32_c: boolean,
}

struct SourceObject {
    name: string,
    bucket: string,
    gen: int64,
    conds: &Conditions,
    encryption_key: [byte],
}

struct DestinationObject {
    name: string,
    bucket: string,
    conds: &Conditions,
    attrs: &ObjectAttrs,
    encryption_key: [byte],
    key_name: string,
}

struct RewriteObjectRequest {
    src_object: SourceObject,
    dst_object: DestinationObject,
    predefined_acl: string,
    token: string,
    max_bytes_rewritten_per_call: int64,
}

struct RewriteObjectResponse {
    resource: &ObjectAttrs,
    done: boolean,
    written: int64,
    size: int64,
    token: string,
}
