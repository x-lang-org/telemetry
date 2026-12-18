// Copyright 2020 Google LLC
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

import crypto
import crypto.rand
import crypto.rsa
import crypto.sha256
import encoding.base64
import encoding.json
import errors
import fmt
import net.url
import strings
import time

// PostPolicyV4Options are used to construct a signed post policy.
// Please see https://cloud.google.com/storage/docs/xml-api/post-object
// for reference about the fields.
export struct PostPolicyV4Options {
    export google_access_id: string `json:"GoogleAccessID" xml:"GoogleAccessID,xdefault"`,
    export private_key: [byte] `json:"PrivateKey" xml:"PrivateKey,xdefault"`,
    export sign_bytes: (hash_bytes: [byte]) -> ([byte], Error) `json:"SignBytes" xml:"SignBytes,xdefault"`,
    export sign_raw_bytes: (bytes: [byte]) -> ([byte], Error) `json:"SignRawBytes" xml:"SignRawBytes,xdefault"`,
    export expires: time::Time `json:"Expires" xml:"Expires,xdefault"`,
    export style: URLStyle `json:"Style" xml:"Style,xdefault"`,
    export insecure: boolean `json:"Insecure" xml:"Insecure,xdefault"`,
    export fields: &PolicyV4Fields `json:"Fields" xml:"Fields,xdefault"`,
    export conditions: [PostPolicyV4Condition] `json:"Conditions" xml:"Conditions,xdefault"`,
    should_hash_sign_bytes: boolean,
}

function (opts: &PostPolicyV4Options).clone() -> &PostPolicyV4Options {
    return &PostPolicyV4Options { google_access_id: opts.google_access_id, private_key: opts.private_key, sign_bytes: opts.sign_bytes, sign_raw_bytes: opts.sign_raw_bytes, expires: opts.expires, style: opts.style, insecure: opts.insecure, fields: opts.fields, conditions: opts.conditions, should_hash_sign_bytes: opts.should_hash_sign_bytes }
}

// PolicyV4Fields describes the attributes for a PostPolicyV4 request.
export struct PolicyV4Fields {
    export acl: string `json:"ACL" xml:"ACL,xdefault"`,
    export cache_control: string `json:"CacheControl" xml:"CacheControl,xdefault"`,
    export content_type: string `json:"ContentType" xml:"ContentType,xdefault"`,
    export content_disposition: string `json:"ContentDisposition" xml:"ContentDisposition,xdefault"`,
    export content_encoding: string `json:"ContentEncoding" xml:"ContentEncoding,xdefault"`,
    export metadata: {string: string} `json:"Metadata" xml:"Metadata,xdefault"`,
    export status_code_on_success: integer `json:"StatusCodeOnSuccess" xml:"StatusCodeOnSuccess,xdefault"`,
    export redirect_to_url_on_success: string `json:"RedirectToURLOnSuccess" xml:"RedirectToURLOnSuccess,xdefault"`,
}

// PostPolicyV4 describes the URL and respective form fields for a generated PostPolicyV4 request.
export struct PostPolicyV4 {
    export url: string `json:"URL" xml:"URL,xdefault"`,
    export fields: {string: string} `json:"Fields" xml:"Fields,xdefault"`,
}

// PostPolicyV4Condition describes the constraints that the subsequent
// object upload's multipart form fields will be expected to conform to.
export interface PostPolicyV4Condition extends json::Marshaler {
    private function is_empty() -> boolean
}

struct StartsWith {
    key: string,
    value: string,
}

export function (sw: &StartsWith).marshal_json() -> ([byte], Error) {
    return json::marshal(([string]) { "starts-with", sw.key, sw.value })
}

function (sw: &StartsWith).is_empty() -> boolean {
    return sw.value == ""
}

// ConditionStartsWith checks that an attributes starts with value.
// An empty value will cause this condition to be ignored.
export function condition_starts_with(key: string, value: string) -> PostPolicyV4Condition {
    return &StartsWith { key: key, value: value }
}

struct ContentLengthRangeCondition {
    start: uint64,
    end: uint64,
}

export function (clr: &ContentLengthRangeCondition).marshal_json() -> ([byte], Error) {
    return json::marshal(([any]) { "content-length-range", clr.start, clr.end })
}

function (clr: &ContentLengthRangeCondition).is_empty() -> boolean {
    return (clr.start == 0) and (clr.end == 0)
}

struct SingleValueCondition {
    name: string,
    value: string,
}

export function (svc: &SingleValueCondition).marshal_json() -> ([byte], Error) {
    return json::marshal(({string: string}) { svc.name: svc.value })
}

function (svc: &SingleValueCondition).is_empty() -> boolean {
    return svc.value == ""
}

// ConditionContentLengthRange constraints the limits that the
// multipart upload's range header will be expected to be within.
export function condition_content_length_range(start: uint64, end: uint64) -> PostPolicyV4Condition {
    return &ContentLengthRangeCondition { start: start, end: end }
}

function condition_redirect_to_url_on_success(redirect_url: string) -> PostPolicyV4Condition {
    return &SingleValueCondition { name: "success_action_redirect", value: redirect_url }
}

function condition_status_code_on_success(status_code: integer) -> PostPolicyV4Condition {
    let mutable svc = &SingleValueCondition { name: "success_action_status" }
    if status_code > 0 {
        svc.value = fmt::sprintf("%d", status_code)
    }
    return svc
}

// GenerateSignedPostPolicyV4 generates a PostPolicyV4 value from bucket, object and opts.
// The generated URL and fields will then allow an unauthenticated client to perform multipart uploads.
// If initializing a Storage Client, instead use the Bucket.GenerateSignedPostPolicyV4
// method which uses the Client's credentials to handle authentication.
export function generate_signed_post_policy_v4(bucket: string, object: string, opts: &PostPolicyV4Options) -> (&PostPolicyV4, Error) {
    if bucket == "" {
        return (nil, errors::new("storage: bucket must be non-empty"))
    }
    if object == "" {
        return (nil, errors::new("storage: object must be non-empty"))
    }
    let now = utc_now()
    {
        let err = validate_post_policy_v4_options(opts, now)
        if err != nil {
            return (nil, err)
        }
    }
    let mutable signing_fn: (hashed_bytes: [byte]) -> ([byte], Error) = nil
    when {
        (opts.sign_raw_bytes != nil) => {
            signing_fn = opts.sign_raw_bytes
        }
        opts.should_hash_sign_bytes => {
            signing_fn = opts.sign_bytes
        }
        (opts.private_key.length() != 0) => {
            let (parsed_rsa_priv_key, err_1) = parse_key(opts.private_key)
            if err_1 != nil {
                return (nil, err_1)
            }
            signing_fn = function(b: [byte]) -> ([byte], Error) {
                let sum = sha256::sum256(b)
                return rsa::sign_pkcs1v15(rand::reader, parsed_rsa_priv_key, crypto::SHA256, sum[..])
            }
        }
        _ => {
            return (nil, errors::new("storage: exactly one of PrivateKey or SignRawBytes must be set"))
        }
    }
    let mutable desc_fields: PolicyV4Fields = PolicyV4Fields {}
    if opts.fields != nil {
        desc_fields = *opts.fields
    }
    {
        let err_2 = validate_metadata(desc_fields.metadata)
        if err_2 != nil {
            return (nil, err_2)
        }
    }
    let mutable conds = ([PostPolicyV4Condition])::with_length(opts.conditions.length())
    conds.copy_from(opts.conditions)
    conds = conds.appending_all([&SingleValueCondition { name: "acl", value: desc_fields.acl }, &SingleValueCondition { name: "cache-control", value: desc_fields.cache_control }, &SingleValueCondition { name: "content-disposition", value: desc_fields.content_disposition }, &SingleValueCondition { name: "content-encoding", value: desc_fields.content_encoding }, &SingleValueCondition { name: "content-type", value: desc_fields.content_type }, condition_redirect_to_url_on_success(desc_fields.redirect_to_url_on_success), condition_status_code_on_success(desc_fields.status_code_on_success)])
    let yyyymmdd = now.format(YEAR_MONTH_DAY)
    let mutable policy_fields = ({string: string}) { "key": object, "x-goog-date": now.format(ISO8601), "x-goog-credential": opts.google_access_id + "/" + yyyymmdd + "/auto/storage/goog4_request", "x-goog-algorithm": "GOOG4-RSA-SHA256", "acl": desc_fields.acl, "cache-control": desc_fields.cache_control, "content-disposition": desc_fields.content_disposition, "content-encoding": desc_fields.content_encoding, "content-type": desc_fields.content_type, "success_action_redirect": desc_fields.redirect_to_url_on_success }
    for (key, value) in desc_fields.metadata {
        conds = conds.appending(&SingleValueCondition { name: key, value: value })
        policy_fields[key] = value
    }
    conds = conds.appending_all([&SingleValueCondition { name: "bucket", value: bucket }, &SingleValueCondition { name: "key", value: object }, &SingleValueCondition { name: "x-goog-date", value: now.format(ISO8601) }, &SingleValueCondition { name: "x-goog-credential", value: opts.google_access_id + "/" + yyyymmdd + "/auto/storage/goog4_request" }, &SingleValueCondition { name: "x-goog-algorithm", value: "GOOG4-RSA-SHA256" }])
    let mutable non_empty_conds = ([PostPolicyV4Condition])::with_capacity(opts.conditions.length())
    for cond in conds {
        if (cond == nil) or not cond.is_empty() {
            non_empty_conds = non_empty_conds.appending(cond)
        }
    }
    let (conds_as_json, err_3) = json::marshal(({string: any}) { "conditions": non_empty_conds, "expiration": opts.expires.format(time::RFC3339) })
    if err_3 != nil {
        return (nil, fmt::errorf("storage: PostPolicyV4 JSON serialization failed: %w", err_3))
    }
    let b64_policy = base64::std_encoding.encode_to_string(conds_as_json)
    let mutable signature: [byte] = nil
    let mutable sign_err: Error = nil
    if opts.should_hash_sign_bytes {
        let sha_sum = sha256::sum256((b64_policy as [byte]))
        (signature, sign_err) = signing_fn(sha_sum[..])
    } else {
        (signature, sign_err) = signing_fn((b64_policy as [byte]))
    }
    if sign_err != nil {
        return (nil, sign_err)
    }
    policy_fields["policy"] = b64_policy
    policy_fields["x-goog-signature"] = fmt::sprintf("%x", signature)
    let mutable scheme = "https"
    if opts.insecure {
        scheme = "http"
    }
    let path = opts.style.path(bucket, "") + "/"
    let u = &url::URL { path: path, raw_path: path_encode_v4(path), host: opts.style.host(bucket), scheme: scheme }
    if desc_fields.status_code_on_success > 0 {
        policy_fields["success_action_status"] = fmt::sprintf("%d", desc_fields.status_code_on_success)
    }
    for (key_1, value_1) in policy_fields {
        if value_1 == "" {
            policy_fields.remove(key_1)
        }
    }
    let pp4 = &PostPolicyV4 { fields: policy_fields, url: u.string() }
    return (pp4, nil)
}

// validatePostPolicyV4Options checks that:
// * GoogleAccessID is set
// * either PrivateKey or SignRawBytes/SignBytes is set, but not both
// * the deadline set in Expires is not in the past
// * if Style is not set, it'll use PathStyle
// * sets shouldHashSignBytes to true if opts.SignBytes should be used
function validate_post_policy_v4_options(mutable opts: &PostPolicyV4Options, now: time::Time) -> Error {
    if (opts == nil) or (opts.google_access_id == "") {
        return errors::new("storage: missing required GoogleAccessID")
    }
    {
        let (priv_blank, sign_blank) = (opts.private_key.length() == 0, (opts.sign_bytes == nil) and (opts.sign_raw_bytes == nil))
        if priv_blank == sign_blank {
            return errors::new("storage: exactly one of PrivateKey or SignRawBytes must be set")
        }
    }
    if opts.expires.before(now) {
        return errors::new("storage: expecting Expires to be in the future")
    }
    if opts.style == nil {
        opts.style = path_style()
    }
    if (opts.sign_raw_bytes == nil) and (opts.sign_bytes != nil) {
        opts.should_hash_sign_bytes = true
    }
    return nil
}

// validateMetadata ensures that all keys passed in have a prefix of "x-goog-meta-",
// otherwise it will return an error.
function validate_metadata(hdrs: {string: string}) -> Error {
    let mutable err: Error = nil
    _ = err
    if hdrs.length() == 0 {
        return nil
    }
    let mutable bad_keys = ([string])::with_capacity(hdrs.length())
    for (key, _) in hdrs {
        if not strings::has_prefix(key, "x-goog-meta-") {
            bad_keys = bad_keys.appending(key)
        }
    }
    if bad_keys.length() != 0 {
        err = errors::new("storage: expected metadata to begin with x-goog-meta-, got " + strings::join(bad_keys, ", "))
    }
    return err
}
