// Copyright 2014 Google LLC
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
import encoding.json
import errors
import fmt
import reflect
import strings
import time
import "cloud.google.com/go/compute/metadata"
import "cloud.google.com/go/internal/optional"
import "cloud.google.com/go/internal/trace"
import "cloud.google.com/go/storage/internal/apiv2/stubs" as storagepb
import "google.golang.org/api/googleapi"
import "google.golang.org/api/iamcredentials/v1"
import "google.golang.org/api/iterator"
import "google.golang.org/api/option"
import "google.golang.org/api/storage/v1" as raw
import "google.golang.org/genproto/googleapis/type/date" as dpb
import "google.golang.org/protobuf/proto"
import "google.golang.org/protobuf/types/known/durationpb"

// BucketHandle provides operations on a Google Cloud Storage bucket.
// Use Client.Bucket to get a handle.
export struct BucketHandle {
    c: &Client,
    name: string,
    acl_field: ACLHandle,
    default_object_acl_field: ACLHandle,
    conds: &BucketConditions,
    user_project_field: string,
    retry: &RetryConfig,
}

// Bucket returns a BucketHandle, which provides operations on the named bucket.
// This call does not perform any network operations.
//
// The supplied name must contain only lowercase letters, numbers, dashes,
// underscores, and dots. The full specification for valid bucket names can be
// found at:
//
//	https://cloud.google.com/storage/docs/bucket-naming
export function (c: &Client).bucket(name: string) -> &BucketHandle {
    let retry = c.retry.clone()
    return &BucketHandle { c: c, name: name, acl_field: ACLHandle { c: c, bucket: name, retry: retry }, default_object_acl_field: ACLHandle { c: c, bucket: name, is_default: true, retry: retry }, retry: retry }
}

// Create creates the Bucket in the project.
// If attrs is nil the API defaults will be used.
export function (b: &BucketHandle).create(mutable ctx: context::Context, project_id: string, attrs: &BucketAttrs) -> Error {
    let mutable err: Error = nil
    function() {
        ctx = trace::start_span(ctx, "cloud.google.com/go/storage.Bucket.Create")
        defer function() {
            trace::end_span(ctx, err)
        }()
        let o = make_storage_opts(true, b.retry, b.user_project_field)
        {
            let (_, err_1) = b.c.tc.create_bucket(ctx, project_id, b.name, attrs, o...)
            if err_1 != nil {
                err = err_1
                return
            }
        }
        err = nil
        return
    }()
    return err
}

// Delete deletes the Bucket.
export function (b: &BucketHandle).delete(mutable ctx: context::Context) -> Error {
    let mutable err: Error = nil
    function() {
        ctx = trace::start_span(ctx, "cloud.google.com/go/storage.Bucket.Delete")
        defer function() {
            trace::end_span(ctx, err)
        }()
        let o = make_storage_opts(true, b.retry, b.user_project_field)
        err = b.c.tc.delete_bucket(ctx, b.name, b.conds, o...)
        return
    }()
    return err
}

// ACL returns an ACLHandle, which provides access to the bucket's access control list.
// This controls who can list, create or overwrite the objects in a bucket.
// This call does not perform any network operations.
export function (b: &BucketHandle).acl() -> &ACLHandle {
    return &b.acl_field
}

// DefaultObjectACL returns an ACLHandle, which provides access to the bucket's default object ACLs.
// These ACLs are applied to newly created objects in this bucket that do not have a defined ACL.
// This call does not perform any network operations.
export function (b: &BucketHandle).default_object_acl() -> &ACLHandle {
    return &b.default_object_acl_field
}

// Object returns an ObjectHandle, which provides operations on the named object.
// This call does not perform any network operations such as fetching the object or verifying its existence.
// Use methods on ObjectHandle to perform network operations.
//
// name must consist entirely of valid UTF-8-encoded runes. The full specification
// for valid object names can be found at:
//
//	https://cloud.google.com/storage/docs/naming-objects
export function (b: &BucketHandle).object(name: string) -> &ObjectHandle {
    let retry = b.retry.clone()
    return &ObjectHandle { c: b.c, bucket: b.name, object: name, acl_field: ACLHandle { c: b.c, bucket: b.name, object: name, user_project: b.user_project_field, retry: retry }, gen: -1, user_project: b.user_project_field, retry: retry }
}

// Attrs returns the metadata for the bucket.
export function (b: &BucketHandle).attrs(mutable ctx: context::Context) -> (&BucketAttrs, Error) {
    let mutable attrs: &BucketAttrs = nil
    let mutable err: Error = nil
    function() {
        ctx = trace::start_span(ctx, "cloud.google.com/go/storage.Bucket.Attrs")
        defer function() {
            trace::end_span(ctx, err)
        }()
        let o = make_storage_opts(true, b.retry, b.user_project_field)
        (attrs, err) = b.c.tc.get_bucket(ctx, b.name, b.conds, o...)
        return
    }()
    return (attrs, err)
}

// Update updates a bucket's attributes.
export function (b: &BucketHandle).update(mutable ctx: context::Context, uattrs: BucketAttrsToUpdate) -> (&BucketAttrs, Error) {
    let mutable attrs: &BucketAttrs = nil
    let mutable err: Error = nil
    function() {
        ctx = trace::start_span(ctx, "cloud.google.com/go/storage.Bucket.Create")
        defer function() {
            trace::end_span(ctx, err)
        }()
        let is_idempotent = (b.conds != nil) and (b.conds.metageneration_match != 0)
        let o = make_storage_opts(is_idempotent, b.retry, b.user_project_field)
        (attrs, err) = b.c.tc.update_bucket(ctx, b.name, &uattrs, b.conds, o...)
        return
    }()
    return (attrs, err)
}

// SignedURL returns a URL for the specified object. Signed URLs allow anyone
// access to a restricted resource for a limited time without needing a Google
// account or signing in.
// For more information about signed URLs, see "[Overview of access control]."
//
// This method requires the Method and Expires fields in the specified
// SignedURLOptions to be non-nil. You may need to set the GoogleAccessID and
// PrivateKey fields in some cases. Read more on the [automatic detection of credentials]
// for this method.
//
// [Overview of access control]: https://cloud.google.com/storage/docs/accesscontrol#signed_urls_query_string_authentication
// [automatic detection of credentials]: https://pkg.go.dev/cloud.google.com/go/storage#hdr-Credential_requirements_for_signing
export function (b: &BucketHandle).signed_url(object: string, opts: &SignedURLOptions) -> (string, Error) {
    if (opts.google_access_id != "") and ((opts.sign_bytes != nil) or (opts.private_key.length() > 0)) {
        return signed_url(b.name, object, opts)
    }
    let mutable newopts = opts.clone()
    if newopts.google_access_id == "" {
        let (id, err) = b.detect_default_google_access_id()
        if err != nil {
            return ("", err)
        }
        newopts.google_access_id = id
    }
    if (newopts.sign_bytes == nil) and (newopts.private_key.length() == 0) {
        if (b.c.creds != nil) and (b.c.creds.json.length() > 0) {
            let sa: struct { export private_key: string `json:"private_key" xml:"PrivateKey,xdefault"` } = struct { export private_key: string `json:"private_key" xml:"PrivateKey,xdefault"` } {}
            let err_1 = json::unmarshal(b.c.creds.json, &sa)
            if (err_1 == nil) and (sa.private_key != "") {
                newopts.private_key = (sa.private_key as [byte])
            }
        }
        if newopts.private_key.length() == 0 {
            newopts.sign_bytes = b.default_sign_bytes_func(newopts.google_access_id)
        }
    }
    return signed_url(b.name, object, newopts)
}

// GenerateSignedPostPolicyV4 generates a PostPolicyV4 value from bucket, object and opts.
// The generated URL and fields will then allow an unauthenticated client to perform multipart uploads.
//
// This method requires the Expires field in the specified PostPolicyV4Options
// to be non-nil. You may need to set the GoogleAccessID and PrivateKey fields
// in some cases. Read more on the [automatic detection of credentials] for this method.
//
// [automatic detection of credentials]: https://pkg.go.dev/cloud.google.com/go/storage#hdr-Credential_requirements_for_signing
export function (b: &BucketHandle).generate_signed_post_policy_v4(object: string, opts: &PostPolicyV4Options) -> (&PostPolicyV4, Error) {
    if (opts.google_access_id != "") and ((opts.sign_raw_bytes != nil) or (opts.sign_bytes != nil) or (opts.private_key.length() > 0)) {
        return generate_signed_post_policy_v4(b.name, object, opts)
    }
    let mutable newopts = opts.clone()
    if newopts.google_access_id == "" {
        let (id, err) = b.detect_default_google_access_id()
        if err != nil {
            return (nil, err)
        }
        newopts.google_access_id = id
    }
    if (newopts.sign_bytes == nil) and (newopts.sign_raw_bytes == nil) and (newopts.private_key.length() == 0) {
        if (b.c.creds != nil) and (b.c.creds.json.length() > 0) {
            let sa: struct { export private_key: string `json:"private_key" xml:"PrivateKey,xdefault"` } = struct { export private_key: string `json:"private_key" xml:"PrivateKey,xdefault"` } {}
            let err_1 = json::unmarshal(b.c.creds.json, &sa)
            if (err_1 == nil) and (sa.private_key != "") {
                newopts.private_key = (sa.private_key as [byte])
            }
        }
        if newopts.private_key.length() == 0 {
            newopts.sign_raw_bytes = b.default_sign_bytes_func(newopts.google_access_id)
        }
    }
    return generate_signed_post_policy_v4(b.name, object, newopts)
}

function (b: &BucketHandle).detect_default_google_access_id() -> (string, Error) {
    let mutable return_err = errors::new("no credentials found on client and not on GCE (Google Compute Engine)")
    if (b.c.creds != nil) and (b.c.creds.json.length() > 0) {
        let sa: struct { export client_email: string `json:"client_email" xml:"ClientEmail,xdefault"`, export sa_impersonation_url: string `json:"service_account_impersonation_url" xml:"SAImpersonationURL,xdefault"`, export cred_type: string `json:"type" xml:"CredType,xdefault"` } = struct { export client_email: string `json:"client_email" xml:"ClientEmail,xdefault"`, export sa_impersonation_url: string `json:"service_account_impersonation_url" xml:"SAImpersonationURL,xdefault"`, export cred_type: string `json:"type" xml:"CredType,xdefault"` } {}
        let err = json::unmarshal(b.c.creds.json, &sa)
        if err != nil {
            return_err = err
        } else if sa.cred_type == "impersonated_service_account" {
            let (start, end) = (strings::last_index(sa.sa_impersonation_url, "/"), strings::last_index(sa.sa_impersonation_url, ":"))
            if end <= start {
                return_err = errors::new("error parsing impersonated service account credentials")
            } else {
                return (sa.sa_impersonation_url[start + 1..<end], nil)
            }
        } else if (sa.cred_type == "service_account") and (sa.client_email != "") {
            return (sa.client_email, nil)
        } else {
            return_err = errors::new("unable to parse credentials; only service_account and impersonated_service_account credentials are supported")
        }
    }
    if metadata::on_gce() {
        let (email, err_1) = metadata::email("default")
        if (err_1 == nil) and (email != "") {
            return (email, nil)
        } else if err_1 != nil {
            return_err = err_1
        } else {
            return_err = errors::new("empty email from GCE metadata service")
        }
    }
    return ("", fmt::errorf("storage: unable to detect default GoogleAccessID: %w. Please provide the GoogleAccessID or use a supported means for autodetecting it (see https://pkg.go.dev/cloud.google.com/go/storage#hdr-Credential_requirements_for_[BucketHandle.SignedURL]_and_[BucketHandle.GenerateSignedPostPolicyV4])", return_err))
}

function (b: &BucketHandle).default_sign_bytes_func(email: string) -> ([byte]) -> ([byte], Error) {
    return function(in: [byte]) -> ([byte], Error) {
        let ctx = context::background()
        let (svc, mutable err) = iamcredentials::new_service(ctx, option::with_http_client(b.c.hc))
        if err != nil {
            return (nil, fmt::errorf("unable to create iamcredentials client: %w", err))
        }
        let (resp, _tmp) = svc.projects.service_accounts.sign_blob(fmt::sprintf("projects/-/serviceAccounts/%s", email), &iamcredentials::SignBlobRequest { payload: base64::std_encoding.encode_to_string(in) }).do()
        err = _tmp
        if err != nil {
            return (nil, fmt::errorf("unable to sign bytes: %w", err))
        }
        let (out, _tmp_1) = base64::std_encoding.decode_string(resp.signed_blob)
        err = _tmp_1
        if err != nil {
            return (nil, fmt::errorf("unable to base64 decode response: %w", err))
        }
        return (out, nil)
    }
}

// BucketAttrs represents the metadata for a Google Cloud Storage bucket.
// Read-only fields are ignored by BucketHandle.Create.
export struct BucketAttrs {
    export name: string `json:"Name" xml:"Name,xdefault"`,
    export acl: [ACLRule] `json:"ACL" xml:"ACL,xdefault"`,
    export bucket_policy_only: BucketPolicyOnly `json:"BucketPolicyOnly" xml:"BucketPolicyOnly,xdefault"`,
    export uniform_bucket_level_access: UniformBucketLevelAccess `json:"UniformBucketLevelAccess" xml:"UniformBucketLevelAccess,xdefault"`,
    export public_access_prevention: PublicAccessPrevention `json:"PublicAccessPrevention" xml:"PublicAccessPrevention,xdefault"`,
    export default_object_acl: [ACLRule] `json:"DefaultObjectACL" xml:"DefaultObjectACL,xdefault"`,
    export default_event_based_hold: boolean `json:"DefaultEventBasedHold" xml:"DefaultEventBasedHold,xdefault"`,
    export predefined_acl: string `json:"PredefinedACL" xml:"PredefinedACL,xdefault"`,
    export predefined_default_object_acl: string `json:"PredefinedDefaultObjectACL" xml:"PredefinedDefaultObjectACL,xdefault"`,
    export location: string `json:"Location" xml:"Location,xdefault"`,
    export custom_placement_config: &CustomPlacementConfig `json:"CustomPlacementConfig" xml:"CustomPlacementConfig,xdefault"`,
    export meta_generation: int64 `json:"MetaGeneration" xml:"MetaGeneration,xdefault"`,
    export storage_class: string `json:"StorageClass" xml:"StorageClass,xdefault"`,
    export created: time::Time `json:"Created" xml:"Created,xdefault"`,
    export versioning_enabled: boolean `json:"VersioningEnabled" xml:"VersioningEnabled,xdefault"`,
    export labels: {string: string} `json:"Labels" xml:"Labels,xdefault"`,
    export requester_pays: boolean `json:"RequesterPays" xml:"RequesterPays,xdefault"`,
    export lifecycle: Lifecycle `json:"Lifecycle" xml:"Lifecycle,xdefault"`,
    export retention_policy: &RetentionPolicy `json:"RetentionPolicy" xml:"RetentionPolicy,xdefault"`,
    export cors: [CORS] `json:"CORS" xml:"CORS,xdefault"`,
    export encryption: &BucketEncryption `json:"Encryption" xml:"Encryption,xdefault"`,
    export logging: &BucketLogging `json:"Logging" xml:"Logging,xdefault"`,
    export website: &BucketWebsite `json:"Website" xml:"Website,xdefault"`,
    export etag: string `json:"Etag" xml:"Etag,xdefault"`,
    export location_type: string `json:"LocationType" xml:"LocationType,xdefault"`,
    export project_number: uint64 `json:"ProjectNumber" xml:"ProjectNumber,xdefault"`,
    export rpo: RPO `json:"RPO" xml:"RPO,xdefault"`,
    export autoclass: &Autoclass `json:"Autoclass" xml:"Autoclass,xdefault"`,
}

// BucketPolicyOnly is an alias for UniformBucketLevelAccess.
// Use of UniformBucketLevelAccess is preferred above BucketPolicyOnly.
export struct BucketPolicyOnly {
    export enabled: boolean `json:"Enabled" xml:"Enabled,xdefault"`,
    export locked_time: time::Time `json:"LockedTime" xml:"LockedTime,xdefault"`,
}

// UniformBucketLevelAccess configures access checks to use only bucket-level IAM
// policies.
export struct UniformBucketLevelAccess {
    export enabled: boolean `json:"Enabled" xml:"Enabled,xdefault"`,
    export locked_time: time::Time `json:"LockedTime" xml:"LockedTime,xdefault"`,
}

// PublicAccessPrevention configures the Public Access Prevention feature, which
// can be used to disallow public access to any data in a bucket. See
// https://cloud.google.com/storage/docs/public-access-prevention for more
// information.
export type PublicAccessPrevention = integer

// PublicAccessPreventionUnknown is a zero value, used only if this field is
// not set in a call to GCS.
export const PUBLIC_ACCESS_PREVENTION_UNKNOWN: PublicAccessPrevention = 0
// PublicAccessPreventionUnspecified corresponds to a value of "unspecified".
// Deprecated: use PublicAccessPreventionInherited
export const PUBLIC_ACCESS_PREVENTION_UNSPECIFIED: PublicAccessPrevention = 1
// PublicAccessPreventionEnforced corresponds to a value of "enforced". This
// enforces Public Access Prevention on the bucket.
export const PUBLIC_ACCESS_PREVENTION_ENFORCED: PublicAccessPrevention = 2
// PublicAccessPreventionInherited corresponds to a value of "inherited"
// and is the default for buckets.
export const PUBLIC_ACCESS_PREVENTION_INHERITED: PublicAccessPrevention = 3
const PUBLIC_ACCESS_PREVENTION_UNKNOWN_1: string = ""
// TODO: remove unspecified when change is fully completed
const PUBLIC_ACCESS_PREVENTION_UNSPECIFIED_1 = "unspecified"
const PUBLIC_ACCESS_PREVENTION_ENFORCED_1 = "enforced"
const PUBLIC_ACCESS_PREVENTION_INHERITED_1 = "inherited"

export function (p: PublicAccessPrevention).string() -> string {
    when p is {
        PUBLIC_ACCESS_PREVENTION_INHERITED | PUBLIC_ACCESS_PREVENTION_UNSPECIFIED => {
            return PUBLIC_ACCESS_PREVENTION_INHERITED_1
        }
        PUBLIC_ACCESS_PREVENTION_ENFORCED => {
            return PUBLIC_ACCESS_PREVENTION_ENFORCED_1
        }
        _ => {
            return PUBLIC_ACCESS_PREVENTION_UNKNOWN_1
        }
    }
}

// Lifecycle is the lifecycle configuration for objects in the bucket.
export struct Lifecycle {
    export rules: [LifecycleRule] `json:"Rules" xml:"Rules,xdefault"`,
}

// RetentionPolicy enforces a minimum retention time for all objects
// contained in the bucket.
//
// Any attempt to overwrite or delete objects younger than the retention
// period will result in an error. An unlocked retention policy can be
// modified or removed from the bucket via the Update method. A
// locked retention policy cannot be removed or shortened in duration
// for the lifetime of the bucket.
//
// This feature is in private alpha release. It is not currently available to
// most customers. It might be changed in backwards-incompatible ways and is not
// subject to any SLA or deprecation policy.
export struct RetentionPolicy {
    export retention_period: time::Duration `json:"RetentionPeriod" xml:"RetentionPeriod,xdefault"`,
    export effective_time: time::Time `json:"EffectiveTime" xml:"EffectiveTime,xdefault"`,
    export is_locked: boolean `json:"IsLocked" xml:"IsLocked,xdefault"`,
}

// RFC3339 timestamp with only the date segment, used for CreatedBefore,
// CustomTimeBefore, and NoncurrentTimeBefore in LifecycleRule.
const RFC3339_DATE = "2006-01-02"
// DeleteAction is a lifecycle action that deletes a live and/or archived
// objects. Takes precedence over SetStorageClass actions.
export const DELETE_ACTION = "Delete"
// SetStorageClassAction changes the storage class of live and/or archived
// objects.
export const SET_STORAGE_CLASS_ACTION = "SetStorageClass"
// AbortIncompleteMPUAction is a lifecycle action that aborts an incomplete
// multipart upload when the multipart upload meets the conditions specified
// in the lifecycle rule. The AgeInDays condition is the only allowed
// condition for this action. AgeInDays is measured from the time the
// multipart upload was created.
export const ABORT_INCOMPLETE_MPU_ACTION = "AbortIncompleteMultipartUpload"

// LifecycleRule is a lifecycle configuration rule.
//
// When all the configured conditions are met by an object in the bucket, the
// configured action will automatically be taken on that object.
export struct LifecycleRule {
    export action: LifecycleAction `json:"Action" xml:"Action,xdefault"`,
    export condition: LifecycleCondition `json:"Condition" xml:"Condition,xdefault"`,
}

// LifecycleAction is a lifecycle configuration action.
export struct LifecycleAction {
    export type: string `json:"Type" xml:"Type,xdefault"`,
    export storage_class: string `json:"StorageClass" xml:"StorageClass,xdefault"`,
}

// Liveness specifies whether the object is live or not.
export type Liveness = integer

// LiveAndArchived includes both live and archived objects.
export const LIVE_AND_ARCHIVED: Liveness = 0
// Live specifies that the object is still live.
export const LIVE: Liveness = 1
// Archived specifies that the object is archived.
export const ARCHIVED: Liveness = 2

// LifecycleCondition is a set of conditions used to match objects and take an
// action automatically.
//
// All configured conditions must be met for the associated action to be taken.
export struct LifecycleCondition {
    export all_objects: boolean `json:"AllObjects" xml:"AllObjects,xdefault"`,
    export age_in_days: int64 `json:"AgeInDays" xml:"AgeInDays,xdefault"`,
    export created_before: time::Time `json:"CreatedBefore" xml:"CreatedBefore,xdefault"`,
    export custom_time_before: time::Time `json:"CustomTimeBefore" xml:"CustomTimeBefore,xdefault"`,
    export days_since_custom_time: int64 `json:"DaysSinceCustomTime" xml:"DaysSinceCustomTime,xdefault"`,
    export days_since_noncurrent_time: int64 `json:"DaysSinceNoncurrentTime" xml:"DaysSinceNoncurrentTime,xdefault"`,
    export liveness: Liveness `json:"Liveness" xml:"Liveness,xdefault"`,
    export matches_prefix: [string] `json:"MatchesPrefix" xml:"MatchesPrefix,xdefault"`,
    export matches_storage_classes: [string] `json:"MatchesStorageClasses" xml:"MatchesStorageClasses,xdefault"`,
    export matches_suffix: [string] `json:"MatchesSuffix" xml:"MatchesSuffix,xdefault"`,
    export noncurrent_time_before: time::Time `json:"NoncurrentTimeBefore" xml:"NoncurrentTimeBefore,xdefault"`,
    export num_newer_versions: int64 `json:"NumNewerVersions" xml:"NumNewerVersions,xdefault"`,
}

// BucketLogging holds the bucket's logging configuration, which defines the
// destination bucket and optional name prefix for the current bucket's
// logs.
export struct BucketLogging {
    export log_bucket: string `json:"LogBucket" xml:"LogBucket,xdefault"`,
    export log_object_prefix: string `json:"LogObjectPrefix" xml:"LogObjectPrefix,xdefault"`,
}

// BucketWebsite holds the bucket's website configuration, controlling how the
// service behaves when accessing bucket contents as a web site. See
// https://cloud.google.com/storage/docs/static-website for more information.
export struct BucketWebsite {
    export main_page_suffix: string `json:"MainPageSuffix" xml:"MainPageSuffix,xdefault"`,
    export not_found_page: string `json:"NotFoundPage" xml:"NotFoundPage,xdefault"`,
}

// CustomPlacementConfig holds the bucket's custom placement
// configuration for Custom Dual Regions. See
// https://cloud.google.com/storage/docs/locations#location-dr for more information.
export struct CustomPlacementConfig {
    export data_locations: [string] `json:"DataLocations" xml:"DataLocations,xdefault"`,
}

// Autoclass holds the bucket's autoclass configuration. If enabled,
// allows for the automatic selection of the best storage class
// based on object access patterns. See
// https://cloud.google.com/storage/docs/using-autoclass for more information.
export struct Autoclass {
    export enabled: boolean `json:"Enabled" xml:"Enabled,xdefault"`,
    export toggle_time: time::Time `json:"ToggleTime" xml:"ToggleTime,xdefault"`,
}

function new_bucket(b: &raw::Bucket) -> (&BucketAttrs, Error) {
    if b == nil {
        return (nil, nil)
    }
    let (rp, err) = to_retention_policy(b.retention_policy)
    if err != nil {
        return (nil, err)
    }
    return (&BucketAttrs { name: b.name, location: b.location, meta_generation: b.metageneration, default_event_based_hold: b.default_event_based_hold, storage_class: b.storage_class, created: convert_time(b.time_created), versioning_enabled: (b.versioning != nil) and b.versioning.enabled, acl: to_bucket_acl_rules(b.acl), default_object_acl: to_object_acl_rules(b.default_object_acl), labels: b.labels, requester_pays: (b.billing != nil) and b.billing.requester_pays, lifecycle: to_lifecycle(b.lifecycle), retention_policy: rp, cors: to_cors(b.cors), encryption: to_bucket_encryption(b.encryption), logging: to_bucket_logging(b.logging), website: to_bucket_website(b.website), bucket_policy_only: to_bucket_policy_only(b.iam_configuration), uniform_bucket_level_access: to_uniform_bucket_level_access(b.iam_configuration), public_access_prevention: to_public_access_prevention(b.iam_configuration), etag: b.etag, location_type: b.location_type, project_number: b.project_number, rpo: to_rpo(b), custom_placement_config: custom_placement_from_raw(b.custom_placement_config), autoclass: to_autoclass_from_raw(b.autoclass) }, nil)
}

function new_bucket_from_proto(b: &storagepb::Bucket) -> &BucketAttrs {
    if b == nil {
        return nil
    }
    return &BucketAttrs { name: parse_bucket_name(b.get_name()), location: b.get_location(), meta_generation: b.get_metageneration(), default_event_based_hold: b.get_default_event_based_hold(), storage_class: b.get_storage_class(), created: b.get_create_time().as_time(), versioning_enabled: b.get_versioning().get_enabled(), acl: to_bucket_acl_rules_from_proto(b.get_acl()), default_object_acl: to_object_acl_rules_from_proto(b.get_default_object_acl()), labels: b.get_labels(), requester_pays: b.get_billing().get_requester_pays(), lifecycle: to_lifecycle_from_proto(b.get_lifecycle()), retention_policy: to_retention_policy_from_proto(b.get_retention_policy()), cors: to_cors_from_proto(b.get_cors()), encryption: to_bucket_encryption_from_proto(b.get_encryption()), logging: to_bucket_logging_from_proto(b.get_logging()), website: to_bucket_website_from_proto(b.get_website()), bucket_policy_only: to_bucket_policy_only_from_proto(b.get_iam_config()), uniform_bucket_level_access: to_uniform_bucket_level_access_from_proto(b.get_iam_config()), public_access_prevention: to_public_access_prevention_from_proto(b.get_iam_config()), location_type: b.get_location_type(), rpo: to_rpo_from_proto(b), custom_placement_config: custom_placement_from_proto(b.get_custom_placement_config()), project_number: parse_project_number(b.get_project()), autoclass: to_autoclass_from_proto(b.get_autoclass()) }
}

// toRawBucket copies the editable attribute from b to the raw library's Bucket type.
function (b: &BucketAttrs).to_raw_bucket() -> &raw::Bucket {
    let mutable labels: {string: string} = nil
    if b.labels.length() > 0 {
        labels = ({string: string})::with_capacity(b.labels.length())
        for (k, v) in b.labels {
            labels[k] = v
        }
    }
    let mutable v_1: &raw::BucketVersioning = nil
    if b.versioning_enabled {
        v_1 = &raw::BucketVersioning { enabled: true }
    }
    let mutable bb: &raw::BucketBilling = nil
    if b.requester_pays {
        bb = &raw::BucketBilling { requester_pays: true }
    }
    let mutable bkt_iam: &raw::BucketIamConfiguration = nil
    if b.uniform_bucket_level_access.enabled or b.bucket_policy_only.enabled or (b.public_access_prevention != PUBLIC_ACCESS_PREVENTION_UNKNOWN) {
        bkt_iam = &raw::BucketIamConfiguration {}
        if b.uniform_bucket_level_access.enabled or b.bucket_policy_only.enabled {
            bkt_iam.uniform_bucket_level_access = &raw::BucketIamConfigurationUniformBucketLevelAccess { enabled: true }
        }
        if b.public_access_prevention != PUBLIC_ACCESS_PREVENTION_UNKNOWN {
            bkt_iam.public_access_prevention = b.public_access_prevention.string()
        }
    }
    return &raw::Bucket { name: b.name, location: b.location, storage_class: b.storage_class, acl: to_raw_bucket_acl(b.acl), default_object_acl: to_raw_object_acl(b.default_object_acl), versioning: v_1, labels: labels, billing: bb, lifecycle: to_raw_lifecycle(b.lifecycle), retention_policy: b.retention_policy.to_raw_retention_policy(), cors: to_raw_cors(b.cors), encryption: b.encryption.to_raw_bucket_encryption(), logging: b.logging.to_raw_bucket_logging(), website: b.website.to_raw_bucket_website(), iam_configuration: bkt_iam, rpo: b.rpo.string(), custom_placement_config: b.custom_placement_config.to_raw_custom_placement(), autoclass: b.autoclass.to_raw_autoclass() }
}

function (b: &BucketAttrs).to_proto_bucket() -> &storagepb::Bucket {
    if b == nil {
        return &storagepb::Bucket {}
    }
    let mutable labels: {string: string} = nil
    if b.labels.length() > 0 {
        labels = ({string: string})::with_capacity(b.labels.length())
        for (k, v) in b.labels {
            labels[k] = v
        }
    }
    let mutable v_1: &storagepb::Bucket_Versioning = nil
    if b.versioning_enabled {
        v_1 = &storagepb::Bucket_Versioning { enabled: true }
    }
    let mutable bb: &storagepb::Bucket_Billing = nil
    if b.requester_pays {
        bb = &storagepb::Bucket_Billing { requester_pays: true }
    }
    let mutable bkt_iam: &storagepb::Bucket_IamConfig = nil
    if b.uniform_bucket_level_access.enabled or b.bucket_policy_only.enabled or (b.public_access_prevention != PUBLIC_ACCESS_PREVENTION_UNKNOWN) {
        bkt_iam = &storagepb::Bucket_IamConfig {}
        if b.uniform_bucket_level_access.enabled or b.bucket_policy_only.enabled {
            bkt_iam.uniform_bucket_level_access = &storagepb::Bucket_IamConfig_UniformBucketLevelAccess { enabled: true }
        }
        if b.public_access_prevention != PUBLIC_ACCESS_PREVENTION_UNKNOWN {
            bkt_iam.public_access_prevention = b.public_access_prevention.string()
        }
    }
    return &storagepb::Bucket { name: b.name, location: b.location, storage_class: b.storage_class, acl: to_proto_bucket_acl(b.acl), default_object_acl: to_proto_object_acl(b.default_object_acl), versioning: v_1, labels: labels, billing: bb, lifecycle: to_proto_lifecycle(b.lifecycle), retention_policy: b.retention_policy.to_proto_retention_policy(), cors: to_proto_cors(b.cors), encryption: b.encryption.to_proto_bucket_encryption(), logging: b.logging.to_proto_bucket_logging(), website: b.website.to_proto_bucket_website(), iam_config: bkt_iam, rpo: b.rpo.string(), custom_placement_config: b.custom_placement_config.to_proto_custom_placement(), autoclass: b.autoclass.to_proto_autoclass() }
}

function (ua: &BucketAttrsToUpdate).to_proto_bucket() -> &storagepb::Bucket {
    if ua == nil {
        return &storagepb::Bucket {}
    }
    let mutable v: &storagepb::Bucket_Versioning = nil
    if ua.versioning_enabled != nil {
        v = &storagepb::Bucket_Versioning { enabled: optional::to_bool(ua.versioning_enabled) }
    }
    let mutable bb: &storagepb::Bucket_Billing = nil
    if ua.requester_pays != nil {
        bb = &storagepb::Bucket_Billing { requester_pays: optional::to_bool(ua.requester_pays) }
    }
    let mutable bkt_iam: &storagepb::Bucket_IamConfig = nil
    if (ua.uniform_bucket_level_access != nil) or (ua.bucket_policy_only != nil) or (ua.public_access_prevention != PUBLIC_ACCESS_PREVENTION_UNKNOWN) {
        bkt_iam = &storagepb::Bucket_IamConfig {}
        if ua.bucket_policy_only != nil {
            bkt_iam.uniform_bucket_level_access = &storagepb::Bucket_IamConfig_UniformBucketLevelAccess { enabled: optional::to_bool(ua.bucket_policy_only.enabled) }
        }
        if ua.uniform_bucket_level_access != nil {
            bkt_iam.uniform_bucket_level_access = &storagepb::Bucket_IamConfig_UniformBucketLevelAccess { enabled: optional::to_bool(ua.uniform_bucket_level_access.enabled) }
        }
        if ua.public_access_prevention != PUBLIC_ACCESS_PREVENTION_UNKNOWN {
            bkt_iam.public_access_prevention = ua.public_access_prevention.string()
        }
    }
    let mutable default_hold: boolean = false
    if ua.default_event_based_hold != nil {
        default_hold = optional::to_bool(ua.default_event_based_hold)
    }
    let mutable lifecycle: Lifecycle = Lifecycle {}
    if ua.lifecycle != nil {
        lifecycle = *ua.lifecycle
    }
    let mutable bkt_acl: [&storagepb::BucketAccessControl] = nil
    if ua.acl != nil {
        bkt_acl = to_proto_bucket_acl(ua.acl)
    }
    if ua.predefined_acl != "" {
        bkt_acl = nil
    }
    let mutable bkt_default_object_acl: [&storagepb::ObjectAccessControl] = nil
    if ua.default_object_acl != nil {
        bkt_default_object_acl = to_proto_object_acl(ua.default_object_acl)
    }
    if ua.predefined_default_object_acl != "" {
        bkt_default_object_acl = nil
    }
    return &storagepb::Bucket { storage_class: ua.storage_class, acl: bkt_acl, default_object_acl: bkt_default_object_acl, default_event_based_hold: default_hold, versioning: v, billing: bb, lifecycle: to_proto_lifecycle(lifecycle), retention_policy: ua.retention_policy.to_proto_retention_policy(), cors: to_proto_cors(ua.cors), encryption: ua.encryption.to_proto_bucket_encryption(), logging: ua.logging.to_proto_bucket_logging(), website: ua.website.to_proto_bucket_website(), iam_config: bkt_iam, rpo: ua.rpo.string(), autoclass: ua.autoclass.to_proto_autoclass() }
}

// CORS is the bucket's Cross-Origin Resource Sharing (CORS) configuration.
export struct CORS {
    export max_age: time::Duration `json:"MaxAge" xml:"MaxAge,xdefault"`,
    export methods: [string] `json:"Methods" xml:"Methods,xdefault"`,
    export origins: [string] `json:"Origins" xml:"Origins,xdefault"`,
    export response_headers: [string] `json:"ResponseHeaders" xml:"ResponseHeaders,xdefault"`,
}

// BucketEncryption is a bucket's encryption configuration.
export struct BucketEncryption {
    export default_kms_key_name: string `json:"DefaultKMSKeyName" xml:"DefaultKMSKeyName,xdefault"`,
}

// BucketAttrsToUpdate define the attributes to update during an Update call.
export struct BucketAttrsToUpdate {
    export versioning_enabled: optional::Bool `json:"VersioningEnabled" xml:"VersioningEnabled,xdefault"`,
    export requester_pays: optional::Bool `json:"RequesterPays" xml:"RequesterPays,xdefault"`,
    export default_event_based_hold: optional::Bool `json:"DefaultEventBasedHold" xml:"DefaultEventBasedHold,xdefault"`,
    export bucket_policy_only: &BucketPolicyOnly `json:"BucketPolicyOnly" xml:"BucketPolicyOnly,xdefault"`,
    export uniform_bucket_level_access: &UniformBucketLevelAccess `json:"UniformBucketLevelAccess" xml:"UniformBucketLevelAccess,xdefault"`,
    export public_access_prevention: PublicAccessPrevention `json:"PublicAccessPrevention" xml:"PublicAccessPrevention,xdefault"`,
    export storage_class: string `json:"StorageClass" xml:"StorageClass,xdefault"`,
    export retention_policy: &RetentionPolicy `json:"RetentionPolicy" xml:"RetentionPolicy,xdefault"`,
    export cors: [CORS] `json:"CORS" xml:"CORS,xdefault"`,
    export encryption: &BucketEncryption `json:"Encryption" xml:"Encryption,xdefault"`,
    export lifecycle: &Lifecycle `json:"Lifecycle" xml:"Lifecycle,xdefault"`,
    export logging: &BucketLogging `json:"Logging" xml:"Logging,xdefault"`,
    export website: &BucketWebsite `json:"Website" xml:"Website,xdefault"`,
    export predefined_acl: string `json:"PredefinedACL" xml:"PredefinedACL,xdefault"`,
    export predefined_default_object_acl: string `json:"PredefinedDefaultObjectACL" xml:"PredefinedDefaultObjectACL,xdefault"`,
    export rpo: RPO `json:"RPO" xml:"RPO,xdefault"`,
    export autoclass: &Autoclass `json:"Autoclass" xml:"Autoclass,xdefault"`,
    acl: [ACLRule],
    default_object_acl: [ACLRule],
    set_labels: {string: string},
    delete_labels: {string: boolean},
}

// SetLabel causes a label to be added or modified when ua is used
// in a call to Bucket.Update.
export function (mutable ua: &BucketAttrsToUpdate).set_label(name: string, value: string) {
    if ua.set_labels == nil {
        ua.set_labels = ({string: string})::new()
    }
    ua.set_labels[name] = value
}

// DeleteLabel causes a label to be deleted when ua is used in a
// call to Bucket.Update.
export function (mutable ua: &BucketAttrsToUpdate).delete_label(name: string) {
    if ua.delete_labels == nil {
        ua.delete_labels = ({string: boolean})::new()
    }
    ua.delete_labels[name] = true
}

function (ua: &BucketAttrsToUpdate).to_raw_bucket() -> &raw::Bucket {
    let mutable rb = &raw::Bucket {}
    if ua.cors != nil {
        rb.cors = to_raw_cors(ua.cors)
        rb.force_send_fields = rb.force_send_fields.appending("Cors")
    }
    if ua.default_event_based_hold != nil {
        rb.default_event_based_hold = optional::to_bool(ua.default_event_based_hold)
        rb.force_send_fields = rb.force_send_fields.appending("DefaultEventBasedHold")
    }
    if ua.retention_policy != nil {
        if ua.retention_policy.retention_period == 0 {
            rb.null_fields = rb.null_fields.appending("RetentionPolicy")
            rb.retention_policy = nil
        } else {
            rb.retention_policy = ua.retention_policy.to_raw_retention_policy()
        }
    }
    if ua.versioning_enabled != nil {
        rb.versioning = &raw::BucketVersioning { enabled: optional::to_bool(ua.versioning_enabled), force_send_fields: ([string]) { "Enabled" } }
    }
    if ua.requester_pays != nil {
        rb.billing = &raw::BucketBilling { requester_pays: optional::to_bool(ua.requester_pays), force_send_fields: ([string]) { "RequesterPays" } }
    }
    if ua.bucket_policy_only != nil {
        rb.iam_configuration = &raw::BucketIamConfiguration { uniform_bucket_level_access: &raw::BucketIamConfigurationUniformBucketLevelAccess { enabled: ua.bucket_policy_only.enabled, force_send_fields: ([string]) { "Enabled" } } }
    }
    if ua.uniform_bucket_level_access != nil {
        rb.iam_configuration = &raw::BucketIamConfiguration { uniform_bucket_level_access: &raw::BucketIamConfigurationUniformBucketLevelAccess { enabled: ua.uniform_bucket_level_access.enabled, force_send_fields: ([string]) { "Enabled" } } }
    }
    if ua.public_access_prevention != PUBLIC_ACCESS_PREVENTION_UNKNOWN {
        if rb.iam_configuration == nil {
            rb.iam_configuration = &raw::BucketIamConfiguration {}
        }
        rb.iam_configuration.public_access_prevention = ua.public_access_prevention.string()
    }
    if ua.encryption != nil {
        if ua.encryption.default_kms_key_name == "" {
            rb.null_fields = rb.null_fields.appending("Encryption")
            rb.encryption = nil
        } else {
            rb.encryption = ua.encryption.to_raw_bucket_encryption()
        }
    }
    if ua.lifecycle != nil {
        rb.lifecycle = to_raw_lifecycle(*ua.lifecycle)
        rb.force_send_fields = rb.force_send_fields.appending("Lifecycle")
    }
    if ua.logging != nil {
        if *ua.logging == (BucketLogging {}) {
            rb.null_fields = rb.null_fields.appending("Logging")
            rb.logging = nil
        } else {
            rb.logging = ua.logging.to_raw_bucket_logging()
        }
    }
    if ua.website != nil {
        if *ua.website == (BucketWebsite {}) {
            rb.null_fields = rb.null_fields.appending("Website")
            rb.website = nil
        } else {
            rb.website = ua.website.to_raw_bucket_website()
        }
    }
    if ua.autoclass != nil {
        rb.autoclass = &raw::BucketAutoclass { enabled: ua.autoclass.enabled, force_send_fields: ([string]) { "Enabled" } }
    }
    if ua.predefined_acl != "" {
        rb.acl = nil
        rb.force_send_fields = rb.force_send_fields.appending("Acl")
    }
    if ua.predefined_default_object_acl != "" {
        rb.default_object_acl = nil
        rb.force_send_fields = rb.force_send_fields.appending("DefaultObjectAcl")
    }
    rb.storage_class = ua.storage_class
    rb.rpo = ua.rpo.string()
    if (ua.set_labels != nil) or (ua.delete_labels != nil) {
        rb.labels = ({string: string})::new()
        for (k, v) in ua.set_labels {
            rb.labels[k] = v
        }
        if (rb.labels.length() == 0) and (ua.delete_labels.length() > 0) {
            rb.force_send_fields = rb.force_send_fields.appending("Labels")
        }
        for (l, _) in ua.delete_labels {
            rb.null_fields = rb.null_fields.appending("Labels." + l)
        }
    }
    return rb
}

// If returns a new BucketHandle that applies a set of preconditions.
// Preconditions already set on the BucketHandle are ignored.
// Operations on the new handle will return an error if the preconditions are not
// satisfied. The only valid preconditions for buckets are MetagenerationMatch
// and MetagenerationNotMatch.
export function (b: &BucketHandle).if(conds: BucketConditions) -> &BucketHandle {
    let mutable b2 = *b
    b2.conds = &conds
    return &b2
}

// BucketConditions constrain bucket methods to act on specific metagenerations.
//
// The zero value is an empty set of constraints.
export struct BucketConditions {
    export metageneration_match: int64 `json:"MetagenerationMatch" xml:"MetagenerationMatch,xdefault"`,
    export metageneration_not_match: int64 `json:"MetagenerationNotMatch" xml:"MetagenerationNotMatch,xdefault"`,
}

function (c: &BucketConditions).validate(method: string) -> Error {
    if *c == (BucketConditions {}) {
        return fmt::errorf("storage: %s: empty conditions", method)
    }
    if (c.metageneration_match != 0) and (c.metageneration_not_match != 0) {
        return fmt::errorf("storage: %s: multiple conditions specified for metageneration", method)
    }
    return nil
}

// UserProject returns a new BucketHandle that passes the project ID as the user
// project for all subsequent calls. Calls with a user project will be billed to that
// project rather than to the bucket's owning project.
//
// A user project is required for all operations on Requester Pays buckets.
export function (b: &BucketHandle).user_project(project_id: string) -> &BucketHandle {
    let mutable b2 = *b
    b2.user_project_field = project_id
    b2.acl_field.user_project = project_id
    b2.default_object_acl_field.user_project = project_id
    return &b2
}

// LockRetentionPolicy locks a bucket's retention policy until a previously-configured
// RetentionPeriod past the EffectiveTime. Note that if RetentionPeriod is set to less
// than a day, the retention policy is treated as a development configuration and locking
// will have no effect. The BucketHandle must have a metageneration condition that
// matches the bucket's metageneration. See BucketHandle.If.
//
// This feature is in private alpha release. It is not currently available to
// most customers. It might be changed in backwards-incompatible ways and is not
// subject to any SLA or deprecation policy.
export function (b: &BucketHandle).lock_retention_policy(ctx: context::Context) -> Error {
    let o = make_storage_opts(true, b.retry, b.user_project_field)
    return b.c.tc.lock_bucket_retention_policy(ctx, b.name, b.conds, o...)
}

// applyBucketConds modifies the provided call using the conditions in conds.
// call is something that quacks like a *raw.WhateverCall.
function apply_bucket_conds(method: string, conds: &BucketConditions, call: any) -> Error {
    if conds == nil {
        return nil
    }
    {
        let err = conds.validate(method)
        if err != nil {
            return err
        }
    }
    let cval = reflect::value_of(call)
    when {
        (conds.metageneration_match != 0) => {
            if not set_condition_field(cval, "IfMetagenerationMatch", conds.metageneration_match) {
                return fmt::errorf("storage: %s: ifMetagenerationMatch not supported", method)
            }
        }
        (conds.metageneration_not_match != 0) => {
            if not set_condition_field(cval, "IfMetagenerationNotMatch", conds.metageneration_not_match) {
                return fmt::errorf("storage: %s: ifMetagenerationNotMatch not supported", method)
            }
        }
    }
    return nil
}

// applyBucketConds modifies the provided request message using the conditions
// in conds. msg is a protobuf Message that has fields if_metageneration_match
// and if_metageneration_not_match.
function apply_bucket_conds_proto(method: string, conds: &BucketConditions, msg: proto::Message) -> Error {
    let rmsg = msg.proto_reflect()
    if conds == nil {
        return nil
    }
    {
        let err = conds.validate(method)
        if err != nil {
            return err
        }
    }
    when {
        (conds.metageneration_match != 0) => {
            if not set_condition_proto_field(rmsg, "if_metageneration_match", conds.metageneration_match) {
                return fmt::errorf("storage: %s: ifMetagenerationMatch not supported", method)
            }
        }
        (conds.metageneration_not_match != 0) => {
            if not set_condition_proto_field(rmsg, "if_metageneration_not_match", conds.metageneration_not_match) {
                return fmt::errorf("storage: %s: ifMetagenerationNotMatch not supported", method)
            }
        }
    }
    return nil
}

function (rp: &RetentionPolicy).to_raw_retention_policy() -> &raw::BucketRetentionPolicy {
    if rp == nil {
        return nil
    }
    return &raw::BucketRetentionPolicy { retention_period: ((rp.retention_period / time::SECOND) as int64) }
}

function (rp: &RetentionPolicy).to_proto_retention_policy() -> &storagepb::Bucket_RetentionPolicy {
    if rp == nil {
        return nil
    }
    let mutable dur: &durationpb::Duration = nil
    if rp.retention_period != 0 {
        dur = durationpb::new(rp.retention_period)
    }
    return &storagepb::Bucket_RetentionPolicy { retention_duration: dur }
}

function to_retention_policy(rp: &raw::BucketRetentionPolicy) -> (&RetentionPolicy, Error) {
    if (rp == nil) or (rp.effective_time == "") {
        return (nil, nil)
    }
    let (t, err) = time::parse(time::RFC3339, rp.effective_time)
    if err != nil {
        return (nil, err)
    }
    return (&RetentionPolicy { retention_period: (rp.retention_period as time::Duration) * time::SECOND, effective_time: t, is_locked: rp.is_locked }, nil)
}

function to_retention_policy_from_proto(rp: &storagepb::Bucket_RetentionPolicy) -> &RetentionPolicy {
    if (rp == nil) or (rp.get_effective_time().as_time().unix() == 0) {
        return nil
    }
    return &RetentionPolicy { retention_period: rp.get_retention_duration().as_duration(), effective_time: rp.get_effective_time().as_time(), is_locked: rp.get_is_locked() }
}

function to_raw_cors(c: [CORS]) -> [&raw::BucketCors] {
    let mutable out: [&raw::BucketCors] = nil
    for v in c {
        out = out.appending(&raw::BucketCors { max_age_seconds: ((v.max_age / time::SECOND) as int64), method: v.methods, origin: v.origins, response_header: v.response_headers })
    }
    return out
}

function to_proto_cors(c: [CORS]) -> [&storagepb::Bucket_Cors] {
    let mutable out: [&storagepb::Bucket_Cors] = nil
    for v in c {
        out = out.appending(&storagepb::Bucket_Cors { max_age_seconds: ((v.max_age / time::SECOND) as int32), method: v.methods, origin: v.origins, response_header: v.response_headers })
    }
    return out
}

function to_cors(rc: [&raw::BucketCors]) -> [CORS] {
    let mutable out: [CORS] = nil
    for v in rc {
        out = out.appending(CORS { max_age: (v.max_age_seconds as time::Duration) * time::SECOND, methods: v.method, origins: v.origin, response_headers: v.response_header })
    }
    return out
}

function to_cors_from_proto(rc: [&storagepb::Bucket_Cors]) -> [CORS] {
    let mutable out: [CORS] = nil
    for v in rc {
        out = out.appending(CORS { max_age: (v.get_max_age_seconds() as time::Duration) * time::SECOND, methods: v.get_method(), origins: v.get_origin(), response_headers: v.get_response_header() })
    }
    return out
}

function to_raw_lifecycle(l: Lifecycle) -> &raw::BucketLifecycle {
    let mutable rl: raw::BucketLifecycle = raw::BucketLifecycle {}
    if l.rules.length() == 0 {
        rl.force_send_fields = ([string]) { "Rule" }
    }
    for r in l.rules {
        let mutable rr = &raw::BucketLifecycleRule { action: &raw::BucketLifecycleRuleAction { type: r.action.type, storage_class: r.action.storage_class }, condition: &raw::BucketLifecycleRuleCondition { days_since_custom_time: r.condition.days_since_custom_time, days_since_noncurrent_time: r.condition.days_since_noncurrent_time, matches_prefix: r.condition.matches_prefix, matches_storage_class: r.condition.matches_storage_classes, matches_suffix: r.condition.matches_suffix, num_newer_versions: r.condition.num_newer_versions } }
        if r.condition.all_objects {
            rr.condition.age = googleapi::int64_val(0)
            rr.condition.force_send_fields = ([string]) { "Age" }
        } else if r.condition.age_in_days > 0 {
            rr.condition.age = googleapi::int64_val(r.condition.age_in_days)
        }
        when r.condition.liveness is {
            LIVE_AND_ARCHIVED => {
                rr.condition.is_live = nil
            }
            LIVE => {
                rr.condition.is_live = googleapi::bool_val(true)
            }
            ARCHIVED => {
                rr.condition.is_live = googleapi::bool_val(false)
            }
        }
        if not r.condition.created_before.is_zero() {
            rr.condition.created_before = r.condition.created_before.format(RFC3339_DATE)
        }
        if not r.condition.custom_time_before.is_zero() {
            rr.condition.custom_time_before = r.condition.custom_time_before.format(RFC3339_DATE)
        }
        if not r.condition.noncurrent_time_before.is_zero() {
            rr.condition.noncurrent_time_before = r.condition.noncurrent_time_before.format(RFC3339_DATE)
        }
        rl.rule = rl.rule.appending(rr)
    }
    return &rl
}

function to_proto_lifecycle(l: Lifecycle) -> &storagepb::Bucket_Lifecycle {
    let mutable rl: storagepb::Bucket_Lifecycle = storagepb::Bucket_Lifecycle {}
    for r in l.rules {
        let mutable rr = &storagepb::Bucket_Lifecycle_Rule { action: &storagepb::Bucket_Lifecycle_Rule_Action { type: r.action.type, storage_class: r.action.storage_class }, condition: &storagepb::Bucket_Lifecycle_Rule_Condition { age_days: proto::int32_val((r.condition.age_in_days as int32)), days_since_custom_time: proto::int32_val((r.condition.days_since_custom_time as int32)), days_since_noncurrent_time: proto::int32_val((r.condition.days_since_noncurrent_time as int32)), matches_prefix: r.condition.matches_prefix, matches_storage_class: r.condition.matches_storage_classes, matches_suffix: r.condition.matches_suffix, num_newer_versions: proto::int32_val((r.condition.num_newer_versions as int32)) } }
        if r.condition.all_objects {
            rr.condition.age_days = proto::int32_val(0)
        }
        when r.condition.liveness is {
            LIVE_AND_ARCHIVED => {
                rr.condition.is_live = nil
            }
            LIVE => {
                rr.condition.is_live = proto::bool_val(true)
            }
            ARCHIVED => {
                rr.condition.is_live = proto::bool_val(false)
            }
        }
        if not r.condition.created_before.is_zero() {
            rr.condition.created_before = time_to_proto_date(r.condition.created_before)
        }
        if not r.condition.custom_time_before.is_zero() {
            rr.condition.custom_time_before = time_to_proto_date(r.condition.custom_time_before)
        }
        if not r.condition.noncurrent_time_before.is_zero() {
            rr.condition.noncurrent_time_before = time_to_proto_date(r.condition.noncurrent_time_before)
        }
        rl.rule = rl.rule.appending(rr)
    }
    return &rl
}

function to_lifecycle(rl: &raw::BucketLifecycle) -> Lifecycle {
    let mutable l: Lifecycle = Lifecycle {}
    if rl == nil {
        return l
    }
    for rr in rl.rule {
        let mutable r = LifecycleRule { action: LifecycleAction { type: rr.action.type, storage_class: rr.action.storage_class }, condition: LifecycleCondition { days_since_custom_time: rr.condition.days_since_custom_time, days_since_noncurrent_time: rr.condition.days_since_noncurrent_time, matches_prefix: rr.condition.matches_prefix, matches_storage_classes: rr.condition.matches_storage_class, matches_suffix: rr.condition.matches_suffix, num_newer_versions: rr.condition.num_newer_versions } }
        if rr.condition.age != nil {
            r.condition.age_in_days = *rr.condition.age
            if *rr.condition.age == 0 {
                r.condition.all_objects = true
            }
        }
        if rr.condition.is_live == nil {
            r.condition.liveness = LIVE_AND_ARCHIVED
        } else if *rr.condition.is_live {
            r.condition.liveness = LIVE
        } else {
            r.condition.liveness = ARCHIVED
        }
        if rr.condition.created_before != "" {
            (r.condition.created_before, _) = time::parse(RFC3339_DATE, rr.condition.created_before)
        }
        if rr.condition.custom_time_before != "" {
            (r.condition.custom_time_before, _) = time::parse(RFC3339_DATE, rr.condition.custom_time_before)
        }
        if rr.condition.noncurrent_time_before != "" {
            (r.condition.noncurrent_time_before, _) = time::parse(RFC3339_DATE, rr.condition.noncurrent_time_before)
        }
        l.rules = l.rules.appending(r)
    }
    return l
}

function to_lifecycle_from_proto(rl: &storagepb::Bucket_Lifecycle) -> Lifecycle {
    let mutable l: Lifecycle = Lifecycle {}
    if rl == nil {
        return l
    }
    for rr in rl.get_rule() {
        let mutable r = LifecycleRule { action: LifecycleAction { type: rr.get_action().get_type(), storage_class: rr.get_action().get_storage_class() }, condition: LifecycleCondition { age_in_days: (rr.get_condition().get_age_days() as int64), days_since_custom_time: (rr.get_condition().get_days_since_custom_time() as int64), days_since_noncurrent_time: (rr.get_condition().get_days_since_noncurrent_time() as int64), matches_prefix: rr.get_condition().get_matches_prefix(), matches_storage_classes: rr.get_condition().get_matches_storage_class(), matches_suffix: rr.get_condition().get_matches_suffix(), num_newer_versions: (rr.get_condition().get_num_newer_versions() as int64) } }
        if rr.get_condition().get_age_days() == 0 {
            r.condition.all_objects = true
        }
        if rr.get_condition().is_live == nil {
            r.condition.liveness = LIVE_AND_ARCHIVED
        } else if rr.get_condition().get_is_live() {
            r.condition.liveness = LIVE
        } else {
            r.condition.liveness = ARCHIVED
        }
        if rr.get_condition().get_created_before() != nil {
            r.condition.created_before = proto_date_to_utc_time(rr.get_condition().get_created_before())
        }
        if rr.get_condition().get_custom_time_before() != nil {
            r.condition.custom_time_before = proto_date_to_utc_time(rr.get_condition().get_custom_time_before())
        }
        if rr.get_condition().get_noncurrent_time_before() != nil {
            r.condition.noncurrent_time_before = proto_date_to_utc_time(rr.get_condition().get_noncurrent_time_before())
        }
        l.rules = l.rules.appending(r)
    }
    return l
}

function (e: &BucketEncryption).to_raw_bucket_encryption() -> &raw::BucketEncryption {
    if e == nil {
        return nil
    }
    return &raw::BucketEncryption { default_kms_key_name: e.default_kms_key_name }
}

function (e: &BucketEncryption).to_proto_bucket_encryption() -> &storagepb::Bucket_Encryption {
    if e == nil {
        return nil
    }
    return &storagepb::Bucket_Encryption { default_kms_key: e.default_kms_key_name }
}

function to_bucket_encryption(e: &raw::BucketEncryption) -> &BucketEncryption {
    if e == nil {
        return nil
    }
    return &BucketEncryption { default_kms_key_name: e.default_kms_key_name }
}

function to_bucket_encryption_from_proto(e: &storagepb::Bucket_Encryption) -> &BucketEncryption {
    if e == nil {
        return nil
    }
    return &BucketEncryption { default_kms_key_name: e.get_default_kms_key() }
}

function (b: &BucketLogging).to_raw_bucket_logging() -> &raw::BucketLogging {
    if b == nil {
        return nil
    }
    return &raw::BucketLogging { log_bucket: b.log_bucket, log_object_prefix: b.log_object_prefix }
}

function (b: &BucketLogging).to_proto_bucket_logging() -> &storagepb::Bucket_Logging {
    if b == nil {
        return nil
    }
    return &storagepb::Bucket_Logging { log_bucket: bucket_resource_name(GLOBAL_PROJECT_ALIAS, b.log_bucket), log_object_prefix: b.log_object_prefix }
}

function to_bucket_logging(b: &raw::BucketLogging) -> &BucketLogging {
    if b == nil {
        return nil
    }
    return &BucketLogging { log_bucket: b.log_bucket, log_object_prefix: b.log_object_prefix }
}

function to_bucket_logging_from_proto(b: &storagepb::Bucket_Logging) -> &BucketLogging {
    if b == nil {
        return nil
    }
    let lb = parse_bucket_name(b.get_log_bucket())
    return &BucketLogging { log_bucket: lb, log_object_prefix: b.get_log_object_prefix() }
}

function (w: &BucketWebsite).to_raw_bucket_website() -> &raw::BucketWebsite {
    if w == nil {
        return nil
    }
    return &raw::BucketWebsite { main_page_suffix: w.main_page_suffix, not_found_page: w.not_found_page }
}

function (w: &BucketWebsite).to_proto_bucket_website() -> &storagepb::Bucket_Website {
    if w == nil {
        return nil
    }
    return &storagepb::Bucket_Website { main_page_suffix: w.main_page_suffix, not_found_page: w.not_found_page }
}

function to_bucket_website(w: &raw::BucketWebsite) -> &BucketWebsite {
    if w == nil {
        return nil
    }
    return &BucketWebsite { main_page_suffix: w.main_page_suffix, not_found_page: w.not_found_page }
}

function to_bucket_website_from_proto(w: &storagepb::Bucket_Website) -> &BucketWebsite {
    if w == nil {
        return nil
    }
    return &BucketWebsite { main_page_suffix: w.get_main_page_suffix(), not_found_page: w.get_not_found_page() }
}

function to_bucket_policy_only(b: &raw::BucketIamConfiguration) -> BucketPolicyOnly {
    if (b == nil) or (b.bucket_policy_only == nil) or not b.bucket_policy_only.enabled {
        return BucketPolicyOnly {}
    }
    let (lt, err) = time::parse(time::RFC3339, b.bucket_policy_only.locked_time)
    if err != nil {
        return BucketPolicyOnly { enabled: true }
    }
    return BucketPolicyOnly { enabled: true, locked_time: lt }
}

function to_bucket_policy_only_from_proto(b: &storagepb::Bucket_IamConfig) -> BucketPolicyOnly {
    if (b == nil) or not b.get_uniform_bucket_level_access().get_enabled() {
        return BucketPolicyOnly {}
    }
    return BucketPolicyOnly { enabled: true, locked_time: b.get_uniform_bucket_level_access().get_lock_time().as_time() }
}

function to_uniform_bucket_level_access(b: &raw::BucketIamConfiguration) -> UniformBucketLevelAccess {
    if (b == nil) or (b.uniform_bucket_level_access == nil) or not b.uniform_bucket_level_access.enabled {
        return UniformBucketLevelAccess {}
    }
    let (lt, err) = time::parse(time::RFC3339, b.uniform_bucket_level_access.locked_time)
    if err != nil {
        return UniformBucketLevelAccess { enabled: true }
    }
    return UniformBucketLevelAccess { enabled: true, locked_time: lt }
}

function to_uniform_bucket_level_access_from_proto(b: &storagepb::Bucket_IamConfig) -> UniformBucketLevelAccess {
    if (b == nil) or not b.get_uniform_bucket_level_access().get_enabled() {
        return UniformBucketLevelAccess {}
    }
    return UniformBucketLevelAccess { enabled: true, locked_time: b.get_uniform_bucket_level_access().get_lock_time().as_time() }
}

function to_public_access_prevention(b: &raw::BucketIamConfiguration) -> PublicAccessPrevention {
    if b == nil {
        return PUBLIC_ACCESS_PREVENTION_UNKNOWN
    }
    when b.public_access_prevention is {
        PUBLIC_ACCESS_PREVENTION_INHERITED_1 | PUBLIC_ACCESS_PREVENTION_UNSPECIFIED_1 => {
            return PUBLIC_ACCESS_PREVENTION_INHERITED
        }
        PUBLIC_ACCESS_PREVENTION_ENFORCED_1 => {
            return PUBLIC_ACCESS_PREVENTION_ENFORCED
        }
        _ => {
            return PUBLIC_ACCESS_PREVENTION_UNKNOWN
        }
    }
}

function to_public_access_prevention_from_proto(b: &storagepb::Bucket_IamConfig) -> PublicAccessPrevention {
    if b == nil {
        return PUBLIC_ACCESS_PREVENTION_UNKNOWN
    }
    when b.get_public_access_prevention() is {
        PUBLIC_ACCESS_PREVENTION_INHERITED_1 | PUBLIC_ACCESS_PREVENTION_UNSPECIFIED_1 => {
            return PUBLIC_ACCESS_PREVENTION_INHERITED
        }
        PUBLIC_ACCESS_PREVENTION_ENFORCED_1 => {
            return PUBLIC_ACCESS_PREVENTION_ENFORCED
        }
        _ => {
            return PUBLIC_ACCESS_PREVENTION_UNKNOWN
        }
    }
}

function to_rpo(b: &raw::Bucket) -> RPO {
    if b == nil {
        return RPO_UNKNOWN
    }
    when b.rpo is {
        RPO_DEFAULT_1 => {
            return RPO_DEFAULT
        }
        RPO_ASYNC_TURBO_1 => {
            return RPO_ASYNC_TURBO
        }
        _ => {
            return RPO_UNKNOWN
        }
    }
}

function to_rpo_from_proto(b: &storagepb::Bucket) -> RPO {
    if b == nil {
        return RPO_UNKNOWN
    }
    when b.get_rpo() is {
        RPO_DEFAULT_1 => {
            return RPO_DEFAULT
        }
        RPO_ASYNC_TURBO_1 => {
            return RPO_ASYNC_TURBO
        }
        _ => {
            return RPO_UNKNOWN
        }
    }
}

function custom_placement_from_raw(c: &raw::BucketCustomPlacementConfig) -> &CustomPlacementConfig {
    if c == nil {
        return nil
    }
    return &CustomPlacementConfig { data_locations: c.data_locations }
}

function (c: &CustomPlacementConfig).to_raw_custom_placement() -> &raw::BucketCustomPlacementConfig {
    if c == nil {
        return nil
    }
    return &raw::BucketCustomPlacementConfig { data_locations: c.data_locations }
}

function (c: &CustomPlacementConfig).to_proto_custom_placement() -> &storagepb::Bucket_CustomPlacementConfig {
    if c == nil {
        return nil
    }
    return &storagepb::Bucket_CustomPlacementConfig { data_locations: c.data_locations }
}

function custom_placement_from_proto(c: &storagepb::Bucket_CustomPlacementConfig) -> &CustomPlacementConfig {
    if c == nil {
        return nil
    }
    return &CustomPlacementConfig { data_locations: c.get_data_locations() }
}

function (a: &Autoclass).to_raw_autoclass() -> &raw::BucketAutoclass {
    if a == nil {
        return nil
    }
    return &raw::BucketAutoclass { enabled: a.enabled }
}

function (a: &Autoclass).to_proto_autoclass() -> &storagepb::Bucket_Autoclass {
    if a == nil {
        return nil
    }
    return &storagepb::Bucket_Autoclass { enabled: a.enabled }
}

function to_autoclass_from_raw(a: &raw::BucketAutoclass) -> &Autoclass {
    if (a == nil) or (a.toggle_time == "") {
        return nil
    }
    let (t, err) = time::parse(time::RFC3339, a.toggle_time)
    if err != nil {
        return &Autoclass { enabled: a.enabled }
    }
    return &Autoclass { enabled: a.enabled, toggle_time: t }
}

function to_autoclass_from_proto(a: &storagepb::Bucket_Autoclass) -> &Autoclass {
    if (a == nil) or (a.get_toggle_time().as_time().unix() == 0) {
        return nil
    }
    return &Autoclass { enabled: a.get_enabled(), toggle_time: a.get_toggle_time().as_time() }
}

// Objects returns an iterator over the objects in the bucket that match the
// Query q. If q is nil, no filtering is done. Objects will be iterated over
// lexicographically by name.
//
// Note: The returned iterator is not safe for concurrent operations without explicit synchronization.
export function (b: &BucketHandle).objects(ctx: context::Context, q: &Query) -> &ObjectIterator {
    let o = make_storage_opts(true, b.retry, b.user_project_field)
    return b.c.tc.list_objects(ctx, b.name, q, o...)
}

// Retryer returns a bucket handle that is configured with custom retry
// behavior as specified by the options that are passed to it. All operations
// on the new handle will use the customized retry configuration.
// Retry options set on a object handle will take precedence over options set on
// the bucket handle.
// These retry options will merge with the client's retry configuration (if set)
// for the returned handle. Options passed into this method will take precedence
// over retry options on the client. Note that you must explicitly pass in each
// option you want to override.
export function (b: &BucketHandle).retryer(opts: [RetryOption]...) -> &BucketHandle {
    let mutable b2 = *b
    let mutable retry: &RetryConfig = nil
    if b.retry != nil {
        retry = b.retry
    } else {
        retry = &RetryConfig {}
    }
    for opt in opts {
        opt.apply_1(retry)
    }
    b2.retry = retry
    b2.acl_field.retry = retry
    b2.default_object_acl_field.retry = retry
    return &b2
}

// An ObjectIterator is an iterator over ObjectAttrs.
//
// Note: This iterator is not safe for concurrent operations without explicit synchronization.
export struct ObjectIterator {
    ctx: context::Context,
    query: Query,
    page_info_field: &iterator::PageInfo,
    next_func: () -> Error,
    items: [&ObjectAttrs],
}

// PageInfo supports pagination. See the google.golang.org/api/iterator package for details.
//
// Note: This method is not safe for concurrent operations without explicit synchronization.
export function (it: &ObjectIterator).page_info() -> &iterator::PageInfo {
    return it.page_info_field
}

// Next returns the next result. Its second return value is iterator.Done if
// there are no more results. Once Next returns iterator.Done, all subsequent
// calls will return iterator.Done.
//
// In addition, if Next returns an error other than iterator.Done, all
// subsequent calls will return the same error. To continue iteration, a new
// `ObjectIterator` must be created. Since objects are ordered lexicographically
// by name, `Query.StartOffset` can be used to create a new iterator which will
// start at the desired place. See
// https://pkg.go.dev/cloud.google.com/go/storage?tab=doc#hdr-Listing_objects.
//
// If Query.Delimiter is non-empty, some of the ObjectAttrs returned by Next will
// have a non-empty Prefix field, and a zero value for all other fields. These
// represent prefixes.
//
// Note: This method is not safe for concurrent operations without explicit synchronization.
export function (mutable it: &ObjectIterator).next() -> (&ObjectAttrs, Error) {
    {
        let err = it.next_func()
        if err != nil {
            return (nil, err)
        }
    }
    let item = it.items[0]
    it.items = it.items[1..]
    return (item, nil)
}

// Buckets returns an iterator over the buckets in the project. You may
// optionally set the iterator's Prefix field to restrict the list to buckets
// whose names begin with the prefix. By default, all buckets in the project
// are returned.
//
// Note: The returned iterator is not safe for concurrent operations without explicit synchronization.
export function (c: &Client).buckets(ctx: context::Context, project_id: string) -> &BucketIterator {
    let o = make_storage_opts(true, c.retry, "")
    return c.tc.list_buckets(ctx, project_id, o...)
}

// A BucketIterator is an iterator over BucketAttrs.
//
// Note: This iterator is not safe for concurrent operations without explicit synchronization.
export struct BucketIterator {
    export prefix: string `json:"Prefix" xml:"Prefix,xdefault"`,
    ctx: context::Context,
    project_id: string,
    buckets: [&BucketAttrs],
    page_info_field: &iterator::PageInfo,
    next_func: () -> Error,
}

// Next returns the next result. Its second return value is iterator.Done if
// there are no more results. Once Next returns iterator.Done, all subsequent
// calls will return iterator.Done.
//
// Note: This method is not safe for concurrent operations without explicit synchronization.
export function (mutable it: &BucketIterator).next() -> (&BucketAttrs, Error) {
    {
        let err = it.next_func()
        if err != nil {
            return (nil, err)
        }
    }
    let b = it.buckets[0]
    it.buckets = it.buckets[1..]
    return (b, nil)
}

// PageInfo supports pagination. See the google.golang.org/api/iterator package for details.
//
// Note: This method is not safe for concurrent operations without explicit synchronization.
export function (it: &BucketIterator).page_info() -> &iterator::PageInfo {
    return it.page_info_field
}

// RPO (Recovery Point Objective) configures the turbo replication feature. See
// https://cloud.google.com/storage/docs/managing-turbo-replication for more information.
export type RPO = integer

// RPOUnknown is a zero value. It may be returned from bucket.Attrs() if RPO
// is not present in the bucket metadata, that is, the bucket is not dual-region.
// This value is also used if the RPO field is not set in a call to GCS.
export const RPO_UNKNOWN: RPO = 0
// RPODefault represents default replication. It is used to reset RPO on an
// existing bucket  that has this field set to RPOAsyncTurbo. Otherwise it
// is equivalent to RPOUnknown, and is always ignored. This value is valid
// for dual- or multi-region buckets.
export const RPO_DEFAULT: RPO = 1
// RPOAsyncTurbo represents turbo replication and is used to enable Turbo
// Replication on a bucket. This value is only valid for dual-region buckets.
export const RPO_ASYNC_TURBO: RPO = 2
const RPO_UNKNOWN_1: string = ""
const RPO_DEFAULT_1 = "DEFAULT"
const RPO_ASYNC_TURBO_1 = "ASYNC_TURBO"

export function (rpo: RPO).string() -> string {
    when rpo is {
        RPO_DEFAULT => {
            return RPO_DEFAULT_1
        }
        RPO_ASYNC_TURBO => {
            return RPO_ASYNC_TURBO_1
        }
        _ => {
            return RPO_UNKNOWN_1
        }
    }
}

// protoDateToUTCTime returns a new Time based on the google.type.Date, in UTC.
//
// Hours, minutes, seconds, and nanoseconds are set to 0.
function proto_date_to_utc_time(d: &dpb::Date) -> time::Time {
    return proto_date_to_time(d, time::utc)
}

// protoDateToTime returns a new Time based on the google.type.Date and provided
// *time.Location.
//
// Hours, minutes, seconds, and nanoseconds are set to 0.
function proto_date_to_time(d: &dpb::Date, l: &time::Location) -> time::Time {
    return time::date((d.get_year() as integer), (d.get_month() as time::Month), (d.get_day() as integer), 0, 0, 0, 0, l)
}

// timeToProtoDate returns a new google.type.Date based on the provided time.Time.
// The location is ignored, as is anything more precise than the day.
function time_to_proto_date(t: time::Time) -> &dpb::Date {
    return &dpb::Date { year: (t.year() as int32), month: (t.month() as int32), day: (t.day() as int32) }
}
