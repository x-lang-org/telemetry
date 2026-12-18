// Copyright 2019 Google LLC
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
import time
import "cloud.google.com/go/storage/internal/apiv2/stubs" as storagepb
import "google.golang.org/api/iterator"
import "google.golang.org/api/storage/v1" as raw

// HMACState is the state of the HMAC key.
//
// This type is EXPERIMENTAL and subject to change or removal without notice.
export type HMACState = string

// Active is the status for an active key that can be used to sign
// requests.
export const ACTIVE: HMACState = "ACTIVE"
// Inactive is the status for an inactive key thus requests signed by
// this key will be denied.
export const INACTIVE: HMACState = "INACTIVE"
// Deleted is the status for a key that is deleted.
// Once in this state the key cannot key cannot be recovered
// and does not count towards key limits. Deleted keys will be cleaned
// up later.
export const DELETED: HMACState = "DELETED"

// HMACKey is the representation of a Google Cloud Storage HMAC key.
//
// HMAC keys are used to authenticate signed access to objects. To enable HMAC key
// authentication, please visit https://cloud.google.com/storage/docs/migrating.
//
// This type is EXPERIMENTAL and subject to change or removal without notice.
export struct HMACKey {
    export secret: string `json:"Secret" xml:"Secret,xdefault"`,
    export access_id: string `json:"AccessID" xml:"AccessID,xdefault"`,
    export etag: string `json:"Etag" xml:"Etag,xdefault"`,
    export id: string `json:"ID" xml:"ID,xdefault"`,
    export project_id: string `json:"ProjectID" xml:"ProjectID,xdefault"`,
    export service_account_email: string `json:"ServiceAccountEmail" xml:"ServiceAccountEmail,xdefault"`,
    export created_time: time::Time `json:"CreatedTime" xml:"CreatedTime,xdefault"`,
    export updated_time: time::Time `json:"UpdatedTime" xml:"UpdatedTime,xdefault"`,
    export state: HMACState `json:"State" xml:"State,xdefault"`,
}

// HMACKeyHandle helps provide access and management for HMAC keys.
//
// This type is EXPERIMENTAL and subject to change or removal without notice.
export struct HMACKeyHandle {
    project_id: string,
    access_id: string,
    retry: &RetryConfig,
    tc: StorageClient,
}

// HMACKeyHandle creates a handle that will be used for HMACKey operations.
//
// This method is EXPERIMENTAL and subject to change or removal without notice.
export function (c: &Client).hmac_key_handle(project_id: string, access_id: string) -> &HMACKeyHandle {
    return &HMACKeyHandle { project_id: project_id, access_id: access_id, retry: c.retry, tc: c.tc }
}

// Get invokes an RPC to retrieve the HMAC key referenced by the
// HMACKeyHandle's accessID.
//
// Options such as UserProjectForHMACKeys can be used to set the
// userProject to be billed against for operations.
//
// This method is EXPERIMENTAL and subject to change or removal without notice.
export function (hkh: &HMACKeyHandle).get(ctx: context::Context, opts: [HMACKeyOption]...) -> (&HMACKey, Error) {
    let desc = &HmacKeyDesc {}
    for opt in opts {
        opt.with_hmac_key_desc(desc)
    }
    let o = make_storage_opts(true, hkh.retry, desc.user_project_id)
    let (hk, err) = hkh.tc.get_hmac_key(ctx, hkh.project_id, hkh.access_id, o...)
    return (hk, err)
}

// Delete invokes an RPC to delete the key referenced by accessID, on Google Cloud Storage.
// Only inactive HMAC keys can be deleted.
// After deletion, a key cannot be used to authenticate requests.
//
// This method is EXPERIMENTAL and subject to change or removal without notice.
export function (hkh: &HMACKeyHandle).delete(ctx: context::Context, opts: [HMACKeyOption]...) -> Error {
    let desc = &HmacKeyDesc {}
    for opt in opts {
        opt.with_hmac_key_desc(desc)
    }
    let o = make_storage_opts(true, hkh.retry, desc.user_project_id)
    return hkh.tc.delete_hmac_key(ctx, hkh.project_id, hkh.access_id, o...)
}

function to_hmac_key_from_raw(hk: &raw::HmacKey, updated_time_can_be_nil: boolean) -> (&HMACKey, Error) {
    let hkmd = hk.metadata
    if hkmd == nil {
        return (nil, errors::new("field Metadata cannot be nil"))
    }
    let (created_time, mutable err) = time::parse(time::RFC3339, hkmd.time_created)
    if err != nil {
        return (nil, fmt::errorf("field CreatedTime: %w", err))
    }
    let (updated_time, _tmp) = time::parse(time::RFC3339, hkmd.updated)
    err = _tmp
    if (err != nil) and not updated_time_can_be_nil {
        return (nil, fmt::errorf("field UpdatedTime: %w", err))
    }
    let hm_key = &HMACKey { access_id: hkmd.access_id, secret: hk.secret, etag: hkmd.etag, id: hkmd.id, state: (hkmd.state as HMACState), project_id: hkmd.project_id, created_time: created_time, updated_time: updated_time, service_account_email: hkmd.service_account_email }
    return (hm_key, nil)
}

function to_hmac_key_from_proto(pbmd: &storagepb::HmacKeyMetadata) -> &HMACKey {
    if pbmd == nil {
        return nil
    }
    return &HMACKey { access_id: pbmd.get_access_id(), id: pbmd.get_id(), state: (pbmd.get_state() as HMACState), project_id: pbmd.get_project(), created_time: convert_proto_time(pbmd.get_create_time()), updated_time: convert_proto_time(pbmd.get_update_time()), service_account_email: pbmd.get_service_account_email() }
}

// CreateHMACKey invokes an RPC for Google Cloud Storage to create a new HMACKey.
//
// This method is EXPERIMENTAL and subject to change or removal without notice.
export function (c: &Client).create_hmac_key(ctx: context::Context, project_id: string, service_account_email: string, opts: [HMACKeyOption]...) -> (&HMACKey, Error) {
    if project_id == "" {
        return (nil, errors::new("storage: expecting a non-blank projectID"))
    }
    if service_account_email == "" {
        return (nil, errors::new("storage: expecting a non-blank service account email"))
    }
    let desc = &HmacKeyDesc {}
    for opt in opts {
        opt.with_hmac_key_desc(desc)
    }
    let o = make_storage_opts(false, c.retry, desc.user_project_id)
    let (hk, err) = c.tc.create_hmac_key(ctx, project_id, service_account_email, o...)
    return (hk, err)
}

// HMACKeyAttrsToUpdate defines the attributes of an HMACKey that will be updated.
//
// This type is EXPERIMENTAL and subject to change or removal without notice.
export struct HMACKeyAttrsToUpdate {
    export state: HMACState `json:"State" xml:"State,xdefault"`,
    export etag: string `json:"Etag" xml:"Etag,xdefault"`,
}

// Update mutates the HMACKey referred to by accessID.
//
// This method is EXPERIMENTAL and subject to change or removal without notice.
export function (h: &HMACKeyHandle).update(ctx: context::Context, au: HMACKeyAttrsToUpdate, opts: [HMACKeyOption]...) -> (&HMACKey, Error) {
    if (au.state != ACTIVE) and (au.state != INACTIVE) {
        return (nil, fmt::errorf("storage: invalid state %q for update, must be either %q or %q", au.state, ACTIVE, INACTIVE))
    }
    let desc = &HmacKeyDesc {}
    for opt in opts {
        opt.with_hmac_key_desc(desc)
    }
    let is_idempotent = au.etag.length() > 0
    let o = make_storage_opts(is_idempotent, h.retry, desc.user_project_id)
    let (hk, err) = h.tc.update_hmac_key(ctx, h.project_id, desc.for_service_account_email, h.access_id, &au, o...)
    return (hk, err)
}

// An HMACKeysIterator is an iterator over HMACKeys.
//
// Note: This iterator is not safe for concurrent operations without explicit synchronization.
//
// This type is EXPERIMENTAL and subject to change or removal without notice.
export struct HMACKeysIterator {
    ctx: context::Context,
    raw: &raw::ProjectsHmacKeysService,
    project_id: string,
    hmac_keys: [&HMACKey],
    page_info_field: &iterator::PageInfo,
    next_func: () -> Error,
    index: integer,
    desc: HmacKeyDesc,
    retry: &RetryConfig,
}

// ListHMACKeys returns an iterator for listing HMACKeys.
//
// Note: This iterator is not safe for concurrent operations without explicit synchronization.
//
// This method is EXPERIMENTAL and subject to change or removal without notice.
export function (c: &Client).list_hmac_keys(ctx: context::Context, project_id: string, opts: [HMACKeyOption]...) -> &HMACKeysIterator {
    let desc = &HmacKeyDesc {}
    for opt in opts {
        opt.with_hmac_key_desc(desc)
    }
    let o = make_storage_opts(true, c.retry, desc.user_project_id)
    return c.tc.list_hmac_keys(ctx, project_id, desc.for_service_account_email, desc.show_deleted_keys, o...)
}

// Next returns the next result. Its second return value is iterator.Done if
// there are no more results. Once Next returns iterator.Done, all subsequent
// calls will return iterator.Done.
//
// Note: This iterator is not safe for concurrent operations without explicit synchronization.
//
// This method is EXPERIMENTAL and subject to change or removal without notice.
export function (mutable it: &HMACKeysIterator).next() -> (&HMACKey, Error) {
    {
        let err = it.next_func()
        if err != nil {
            return (nil, err)
        }
    }
    let key = it.hmac_keys[it.index]
    it.index += 1
    return (key, nil)
}

// PageInfo supports pagination. See the google.golang.org/api/iterator package for details.
//
// Note: This iterator is not safe for concurrent operations without explicit synchronization.
//
// This method is EXPERIMENTAL and subject to change or removal without notice.
export function (it: &HMACKeysIterator).page_info() -> &iterator::PageInfo {
    return it.page_info_field
}

function (mutable it: &HMACKeysIterator).fetch(page_size: integer, page_token: string) -> (string, Error) {
    let mutable err: Error = nil
    _ = err
    let mutable call = it.raw.list(it.project_id)
    set_client_header(call.header())
    if page_token != "" {
        call = call.page_token(page_token)
    }
    if it.desc.show_deleted_keys {
        call = call.show_deleted_keys(true)
    }
    if it.desc.user_project_id != "" {
        call = call.user_project(it.desc.user_project_id)
    }
    if it.desc.for_service_account_email != "" {
        call = call.service_account_email(it.desc.for_service_account_email)
    }
    if page_size > 0 {
        call = call.max_results((page_size as int64))
    }
    let ctx = it.ctx
    let mutable resp: &raw::HmacKeysMetadata = nil
    err = run(it.ctx, function() -> Error {
        (resp, err) = call.context(ctx).do()
        return err
    }, it.retry, true, set_retry_header_http(call))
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

struct HmacKeyDesc {
    for_service_account_email: string,
    show_deleted_keys: boolean,
    user_project_id: string,
}

// HMACKeyOption configures the behavior of HMACKey related methods and actions.
//
// This interface is EXPERIMENTAL and subject to change or removal without notice.
export interface HMACKeyOption {
    private function with_hmac_key_desc(&HmacKeyDesc)
}

type HmacKeyDescFunc = (&HmacKeyDesc) -> unit

function (hkdf: HmacKeyDescFunc).with_hmac_key_desc(hkd: &HmacKeyDesc) {
    hkdf(hkd)
}

// ForHMACKeyServiceAccountEmail returns HMAC Keys that are
// associated with the email address of a service account in the project.
//
// Only one service account email can be used as a filter, so if multiple
// of these options are applied, the last email to be set will be used.
//
// This option is EXPERIMENTAL and subject to change or removal without notice.
export function for_hmac_key_service_account_email(service_account_email: string) -> HMACKeyOption {
    return (function(mutable hkd: &HmacKeyDesc) {
        hkd.for_service_account_email = service_account_email
    } as HmacKeyDescFunc)
}

// ShowDeletedHMACKeys will also list keys whose state is "DELETED".
//
// This option is EXPERIMENTAL and subject to change or removal without notice.
export function show_deleted_hmac_keys() -> HMACKeyOption {
    return (function(mutable hkd: &HmacKeyDesc) {
        hkd.show_deleted_keys = true
    } as HmacKeyDescFunc)
}

// UserProjectForHMACKeys will bill the request against userProjectID
// if userProjectID is non-empty.
//
// Note: This is a noop right now and only provided for API compatibility.
//
// This option is EXPERIMENTAL and subject to change or removal without notice.
export function user_project_for_hmac_keys(user_project_id: string) -> HMACKeyOption {
    return (function(mutable hkd: &HmacKeyDesc) {
        hkd.user_project_id = user_project_id
    } as HmacKeyDescFunc)
}
