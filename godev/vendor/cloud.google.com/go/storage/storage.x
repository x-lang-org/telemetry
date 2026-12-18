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

import bytes
import context
import crypto
import crypto.rand
import crypto.rsa
import crypto.sha256
import crypto.x509
import encoding.base64
import encoding.hex
import encoding.pem
import errors
import fmt
import net.http
import net.url
import os
import reflect
import regexp
import sort
import strconv
import strings
import time
import unicode.utf8
import "cloud.google.com/go/internal/optional"
import "cloud.google.com/go/internal/trace"
import "cloud.google.com/go/storage/internal"
import "cloud.google.com/go/storage/internal/apiv2/stubs" as storagepb
import "github.com/googleapis/gax-go/v2"
import "golang.org/x/oauth2/google"
import "google.golang.org/api/googleapi"
import "google.golang.org/api/option"
import "google.golang.org/api/option/internaloption"
import "google.golang.org/api/storage/v1" as raw
import "google.golang.org/api/transport"
import "google.golang.org/api/transport/http" as htransport
import "google.golang.org/protobuf/proto"
import "google.golang.org/protobuf/reflect/protoreflect"
import "google.golang.org/protobuf/types/known/fieldmaskpb"
import "google.golang.org/protobuf/types/known/timestamppb"

// Methods which can be used in signed URLs.
let signed_url_methods = ({string: boolean}) { "DELETE": true, "GET": true, "HEAD": true, "POST": true, "PUT": true }

// ErrBucketNotExist indicates that the bucket does not exist.
export let err_bucket_not_exist = errors::new("storage: bucket doesn't exist")
// ErrObjectNotExist indicates that the object does not exist.
export let err_object_not_exist = errors::new("storage: object doesn't exist")
// errMethodNotSupported indicates that the method called is not currently supported by the client.
// TODO: Export this error when launching the transport-agnostic client.
let err_method_not_supported = errors::new("storage: method is not currently supported")
// errMethodNotValid indicates that given HTTP method is not valid.
let err_method_not_valid = fmt::errorf("storage: HTTP method should be one of %v", reflect::value_of(signed_url_methods).map_keys())

let user_agent = fmt::sprintf("gcloud-golang-storage/%s", internal::VERSION)

// ScopeFullControl grants permissions to manage your
// data and permissions in Google Cloud Storage.
export const SCOPE_FULL_CONTROL = raw::DEVSTORAGE_FULL_CONTROL_SCOPE
// ScopeReadOnly grants permissions to
// view your data in Google Cloud Storage.
export const SCOPE_READ_ONLY = raw::DEVSTORAGE_READ_ONLY_SCOPE
// ScopeReadWrite grants permissions to manage your
// data in Google Cloud Storage.
export const SCOPE_READ_WRITE = raw::DEVSTORAGE_READ_WRITE_SCOPE
// aes256Algorithm is the AES256 encryption algorithm used with the
// Customer-Supplied Encryption Keys feature.
const AES256_ALGORITHM = "AES256"
// defaultGen indicates the latest object generation by default,
// using a negative value.
const DEFAULT_GEN = ((-1) as int64)

// TODO: remove this once header with invocation ID is applied to all methods.
function set_client_header(headers: http::Header) {
    headers.set("x-goog-api-client", x_goog_default_header)
}

// Client is a client for interacting with Google Cloud Storage.
//
// Clients should be reused instead of created as needed.
// The methods of Client are safe for concurrent use by multiple goroutines.
export struct Client {
    hc: &http::Client,
    raw: &raw::Service,
    scheme: string,
    read_host: string,
    creds: &google::Credentials,
    retry: &RetryConfig,
    tc: StorageClient,
    use_grpc: boolean,
}

// NewClient creates a new Google Cloud Storage client.
// The default scope is ScopeFullControl. To use a different scope, like
// ScopeReadOnly, use option.WithScopes.
//
// Clients should be reused instead of created as needed. The methods of Client
// are safe for concurrent use by multiple goroutines.
//
// You may configure the client by passing in options from the [google.golang.org/api/option]
// package. You may also use options defined in this package, such as [WithJSONReads].
export function new_client(ctx: context::Context, mutable opts: [option::ClientOption]...) -> (&Client, Error) {
    {
        let with_grpc = os::getenv("STORAGE_USE_GRPC")
        if with_grpc != "" {
            return new_grpc_client(ctx, opts...)
        }
    }
    let mutable creds: &google::Credentials = nil
    {
        let host = os::getenv("STORAGE_EMULATOR_HOST")
        if host == "" {
            opts = ([option::ClientOption]) { option::with_scopes(SCOPE_FULL_CONTROL, "https://www.googleapis.com/auth/cloud-platform"), option::with_user_agent(user_agent) }.extend(opts)
            opts = opts.appending(internaloption::with_default_endpoint("https://storage.googleapis.com/storage/v1/"))
            opts = opts.appending(internaloption::with_default_mtls_endpoint("https://storage.mtls.googleapis.com/storage/v1/"))
            let (c, mutable err) = transport::creds(ctx, opts...)
            if err == nil {
                creds = c
                opts = opts.appending(internaloption::with_credentials(creds))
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
            opts = ([option::ClientOption]) { option::without_authentication(), internaloption::skip_dial_settings_validation(), internaloption::with_default_endpoint(endpoint), internaloption::with_default_mtls_endpoint(endpoint) }.extend(opts)
        }
    }
    let (hc, ep, mutable err_2) = htransport::new_client(ctx, opts...)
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
    let (tc, _tmp_2) = new_http_storage_client(ctx, with_client_options(opts...))
    err_2 = _tmp_2
    if err_2 != nil {
        return (nil, fmt::errorf("storage: %w", err_2))
    }
    return (&Client { hc: hc, raw: raw_service, scheme: u.scheme, read_host: u.host, creds: creds, tc: tc }, nil)
}

// newGRPCClient creates a new Storage client that initializes a gRPC-based
// client. Calls that have not been implemented in gRPC will panic.
//
// This is an experimental API and not intended for public use.
function new_grpc_client(ctx: context::Context, mutable opts: [option::ClientOption]...) -> (&Client, Error) {
    opts = default_grpc_options().extend(opts)
    let (tc, err) = new_grpc_storage_client(ctx, with_client_options(opts...))
    if err != nil {
        return (nil, err)
    }
    return (&Client { tc: tc, use_grpc: true }, nil)
}

// Close closes the Client.
//
// Close need not be called at program exit.
export function (mutable c: &Client).close() -> Error {
    c.hc = nil
    c.raw = nil
    c.creds = nil
    if c.tc != nil {
        return c.tc.close()
    }
    return nil
}

// SigningScheme determines the API version to use when signing URLs.
export type SigningScheme = integer

// SigningSchemeDefault is presently V2 and will change to V4 in the future.
export const SIGNING_SCHEME_DEFAULT: SigningScheme = 0
// SigningSchemeV2 uses the V2 scheme to sign URLs.
export const SIGNING_SCHEME_V2: SigningScheme = 1
// SigningSchemeV4 uses the V4 scheme to sign URLs.
export const SIGNING_SCHEME_V4: SigningScheme = 2

// URLStyle determines the style to use for the signed URL. pathStyle is the
// default. All non-default options work with V4 scheme only. See
// https://cloud.google.com/storage/docs/request-endpoints for details.
export interface URLStyle {
    private function host(bucket: string) -> string
    private function path(bucket: string, object: string) -> string
}

struct PathStyle {
}

struct VirtualHostedStyle {
}

struct BucketBoundHostname {
    hostname: string,
}

function (s: PathStyle).host(bucket: string) -> string {
    {
        let host = os::getenv("STORAGE_EMULATOR_HOST")
        if host != "" {
            return strip_scheme(host)
        }
    }
    return "storage.googleapis.com"
}

function (s: VirtualHostedStyle).host(bucket: string) -> string {
    {
        let host = os::getenv("STORAGE_EMULATOR_HOST")
        if host != "" {
            return bucket + "." + strip_scheme(host)
        }
    }
    return bucket + ".storage.googleapis.com"
}

function (s: BucketBoundHostname).host(bucket: string) -> string {
    return s.hostname
}

function (s: PathStyle).path(bucket: string, object: string) -> string {
    let mutable p = bucket
    if object != "" {
        p += "/" + object
    }
    return p
}

function (s: VirtualHostedStyle).path(bucket: string, object: string) -> string {
    return object
}

function (s: BucketBoundHostname).path(bucket: string, object: string) -> string {
    return object
}

// PathStyle is the default style, and will generate a URL of the form
// "storage.googleapis.com/<bucket-name>/<object-name>".
export function path_style() -> URLStyle {
    return PathStyle {}
}

// VirtualHostedStyle generates a URL relative to the bucket's virtual
// hostname, e.g. "<bucket-name>.storage.googleapis.com/<object-name>".
export function virtual_hosted_style() -> URLStyle {
    return VirtualHostedStyle {}
}

// BucketBoundHostname generates a URL with a custom hostname tied to a
// specific GCS bucket. The desired hostname should be passed in using the
// hostname argument. Generated urls will be of the form
// "<bucket-bound-hostname>/<object-name>". See
// https://cloud.google.com/storage/docs/request-endpoints#cname and
// https://cloud.google.com/load-balancing/docs/https/adding-backend-buckets-to-load-balancers
// for details. Note that for CNAMEs, only HTTP is supported, so Insecure must
// be set to true.
export function bucket_bound_hostname(hostname: string) -> URLStyle {
    return BucketBoundHostname { hostname: hostname }
}

// Strips the scheme from a host if it contains it
function strip_scheme(mutable host: string) -> string {
    if strings::contains(host, "://") {
        host = strings::split_n(host, "://", 2)[1]
    }
    return host
}

// SignedURLOptions allows you to restrict the access to the signed URL.
export struct SignedURLOptions {
    export google_access_id: string `json:"GoogleAccessID" xml:"GoogleAccessID,xdefault"`,
    export private_key: [byte] `json:"PrivateKey" xml:"PrivateKey,xdefault"`,
    export sign_bytes: ([byte]) -> ([byte], Error) `json:"SignBytes" xml:"SignBytes,xdefault"`,
    export method: string `json:"Method" xml:"Method,xdefault"`,
    export expires: time::Time `json:"Expires" xml:"Expires,xdefault"`,
    export content_type: string `json:"ContentType" xml:"ContentType,xdefault"`,
    export headers: [string] `json:"Headers" xml:"Headers,xdefault"`,
    export query_parameters: url::Values `json:"QueryParameters" xml:"QueryParameters,xdefault"`,
    export md5: string `json:"MD5" xml:"MD5,xdefault"`,
    export style: URLStyle `json:"Style" xml:"Style,xdefault"`,
    export insecure: boolean `json:"Insecure" xml:"Insecure,xdefault"`,
    export scheme: SigningScheme `json:"Scheme" xml:"Scheme,xdefault"`,
}

function (opts: &SignedURLOptions).clone() -> &SignedURLOptions {
    return &SignedURLOptions { google_access_id: opts.google_access_id, sign_bytes: opts.sign_bytes, private_key: opts.private_key, method: opts.method, expires: opts.expires, content_type: opts.content_type, headers: opts.headers, query_parameters: opts.query_parameters, md5: opts.md5, style: opts.style, insecure: opts.insecure, scheme: opts.scheme }
}

let tab_regex = regexp::must_compile("[\\t]+")
// I was tempted to call this spacex. :)
let space_regex = regexp::must_compile(" +")
let canonical_header_regexp = regexp::must_compile("(?i)^(x-goog-[^:]+):(.*)?$")
let excluded_canonical_headers = ({string: boolean}) { "x-goog-encryption-key": true, "x-goog-encryption-key-sha256": true }

// v2SanitizeHeaders applies the specifications for canonical extension headers at
// https://cloud.google.com/storage/docs/access-control/signed-urls-v2#about-canonical-extension-headers
function v2_sanitize_headers(hdrs: [string]) -> [string] {
    let mutable header_map = ({string: [string]})::new()
    for hdr in hdrs {
        let sanitized_header = strings::trim_space(hdr)
        let mutable header: string = ""
        let mutable value: string = ""
        let header_matches = canonical_header_regexp.find_string_submatch(sanitized_header)
        if header_matches.length() == 0 {
            continue
        }
        header = header_matches[1]
        value = header_matches[2]
        header = strings::to_lower(strings::trim_space(header))
        value = strings::trim_space(value)
        if excluded_canonical_headers[header] {
            continue
        }
        if value.length() > 0 {
            header_map[header] = header_map[header].appending(value)
        }
    }
    let mutable sanitized_headers: [string] = nil
    for (header_1, values) in header_map {
        sanitized_headers = sanitized_headers.appending(fmt::sprintf("%s:%s", header_1, strings::join(values, ",")))
    }
    sort::strings(sanitized_headers)
    return sanitized_headers
}

// v4SanitizeHeaders applies the specifications for canonical extension headers
// at https://cloud.google.com/storage/docs/authentication/canonical-requests#about-headers.
//
// V4 does a couple things differently from V2:
//   - Headers get sorted by key, instead of by key:value. We do this in
//     signedURLV4.
//   - There's no canonical regexp: we simply split headers on :.
//   - We don't exclude canonical headers.
//   - We replace leading and trailing spaces in header values, like v2, but also
//     all intermediate space duplicates get stripped. That is, there's only ever
//     a single consecutive space.
function v4_sanitize_headers(hdrs: [string]) -> [string] {
    let mutable header_map = ({string: [string]})::new()
    for hdr in hdrs {
        let sanitized_header = strings::trim_space(hdr)
        let mutable key: string = ""
        let mutable value: string = ""
        let header_matches = strings::split_n(sanitized_header, ":", 2)
        if header_matches.length() < 2 {
            continue
        }
        key = header_matches[0]
        value = header_matches[1]
        key = strings::to_lower(strings::trim_space(key))
        value = strings::trim_space(value)
        value = (space_regex.replace_all((value as [byte]), (" " as [byte])) as string)
        value = (tab_regex.replace_all((value as [byte]), ("\t" as [byte])) as string)
        if value.length() > 0 {
            header_map[key] = header_map[key].appending(value)
        }
    }
    let mutable sanitized_headers: [string] = nil
    for (header, values) in header_map {
        sanitized_headers = sanitized_headers.appending(fmt::sprintf("%s:%s", header, strings::join(values, ",")))
    }
    return sanitized_headers
}

// SignedURL returns a URL for the specified object. Signed URLs allow anyone
// access to a restricted resource for a limited time without needing a
// Google account or signing in. For more information about signed URLs, see
// https://cloud.google.com/storage/docs/accesscontrol#signed_urls_query_string_authentication
// If initializing a Storage Client, instead use the Bucket.SignedURL method
// which uses the Client's credentials to handle authentication.
export function signed_url(bucket: string, object: string, mutable opts: &SignedURLOptions) -> (string, Error) {
    let now = utc_now()
    {
        let err = validate_options(opts, now)
        if err != nil {
            return ("", err)
        }
    }
    when opts.scheme is {
        SIGNING_SCHEME_V2 => {
            opts.headers = v2_sanitize_headers(opts.headers)
            return signed_urlv2(bucket, object, opts)
        }
        SIGNING_SCHEME_V4 => {
            opts.headers = v4_sanitize_headers(opts.headers)
            return signed_urlv4(bucket, object, opts, now)
        }
        _ => {
            opts.headers = v2_sanitize_headers(opts.headers)
            return signed_urlv2(bucket, object, opts)
        }
    }
}

function validate_options(mutable opts: &SignedURLOptions, now: time::Time) -> Error {
    if opts == nil {
        return errors::new("storage: missing required SignedURLOptions")
    }
    if opts.google_access_id == "" {
        return errors::new("storage: missing required GoogleAccessID")
    }
    if (opts.private_key == nil) == (opts.sign_bytes == nil) {
        return errors::new("storage: exactly one of PrivateKey or SignedBytes must be set")
    }
    opts.method = strings::to_upper(opts.method)
    {
        let (_, ok) = signed_url_methods[opts.method]
        if not ok {
            return err_method_not_valid
        }
    }
    if opts.expires.is_zero() {
        return errors::new("storage: missing required expires option")
    }
    if opts.md5 != "" {
        let (md5, err) = base64::std_encoding.decode_string(opts.md5)
        if (err != nil) or (md5.length() != 16) {
            return errors::new("storage: invalid MD5 checksum")
        }
    }
    if opts.style == nil {
        opts.style = path_style()
    }
    {
        let (_, ok_1) = try_as<PathStyle>(opts.style)
        if not ok_1 and (opts.scheme == SIGNING_SCHEME_V2) {
            return errors::new("storage: only path-style URLs are permitted with SigningSchemeV2")
        }
    }
    if opts.scheme == SIGNING_SCHEME_V4 {
        let cutoff = now.add(604801 * time::SECOND)
        if not opts.expires.before(cutoff) {
            return errors::new("storage: expires must be within seven days from now")
        }
    }
    return nil
}

const ISO8601 = "20060102T150405Z"
const YEAR_MONTH_DAY = "20060102"

// utcNow returns the current time in UTC and is a variable to allow for
// reassignment in tests to provide deterministic signed URL values.
let utc_now = function() -> time::Time {
    return time::now().utc()
}

// extractHeaderNames takes in a series of key:value headers and returns the
// header names only.
function extract_header_names(kvs: [string]) -> [string] {
    let mutable res: [string] = nil
    for header in kvs {
        let name_value = strings::split_n(header, ":", 2)
        res = res.appending(name_value[0])
    }
    return res
}

// pathEncodeV4 creates an encoded string that matches the v4 signature spec.
// Following the spec precisely is necessary in order to ensure that the URL
// and signing string are correctly formed, and Go's url.PathEncode and
// url.QueryEncode don't generate an exact match without some additional logic.
function path_encode_v4(path: string) -> string {
    let segments = strings::split(path, "/")
    let mutable encoded_segments: [string] = nil
    for s in segments {
        encoded_segments = encoded_segments.appending(url::query_escape(s))
    }
    let mutable encoded_str = strings::join(encoded_segments, "/")
    encoded_str = strings::replace(encoded_str, "+", "%20", -1)
    return encoded_str
}

// signedURLV4 creates a signed URL using the sigV4 algorithm.
function signed_urlv4(bucket: string, name: string, opts: &SignedURLOptions, now: time::Time) -> (string, Error) {
    let buf = &bytes::Buffer {}
    fmt::fprintf(buf, "%s\n", opts.method)
    let mutable u = &url::URL { path: opts.style.path(bucket, name) }
    u.raw_path = path_encode_v4(u.path)
    fmt::fprintf(buf, "/%s\n", u.raw_path)
    let mutable header_names = extract_header_names(opts.headers).appending("host")
    if opts.content_type != "" {
        header_names = header_names.appending("content-type")
    }
    if opts.md5 != "" {
        header_names = header_names.appending("content-md5")
    }
    sort::strings(header_names)
    let signed_headers = strings::join(header_names, ";")
    let timestamp = now.format(ISO8601)
    let credential_scope = fmt::sprintf("%s/auto/storage/goog4_request", now.format(YEAR_MONTH_DAY))
    let mutable canonical_query_string = url::Values { "X-Goog-Algorithm": ([string]) { "GOOG4-RSA-SHA256" }, "X-Goog-Credential": ([string]) { fmt::sprintf("%s/%s", opts.google_access_id, credential_scope) }, "X-Goog-Date": ([string]) { timestamp }, "X-Goog-Expires": ([string]) { fmt::sprintf("%d", (opts.expires.sub(now).seconds() as integer)) }, "X-Goog-SignedHeaders": ([string]) { signed_headers } }
    for (k, v) in opts.query_parameters {
        canonical_query_string[k] = canonical_query_string[k].extend(v)
    }
    let escaped_query = strings::replace(canonical_query_string.encode(), "+", "%20", -1)
    fmt::fprintf(buf, "%s\n", escaped_query)
    u.host = opts.style.host(bucket)
    if opts.insecure {
        u.scheme = "http"
    } else {
        u.scheme = "https"
    }
    let mutable headers_with_value: [string] = nil
    headers_with_value = headers_with_value.appending("host:" + u.host)
    headers_with_value = headers_with_value.extend(opts.headers)
    if opts.content_type != "" {
        headers_with_value = headers_with_value.appending("content-type:" + opts.content_type)
    }
    if opts.md5 != "" {
        headers_with_value = headers_with_value.appending("content-md5:" + opts.md5)
    }
    let mutable trimmed_headers: [string] = nil
    for h in headers_with_value {
        trimmed_headers = trimmed_headers.appending(strings::join(strings::fields(h), " "))
    }
    let canonical_headers = strings::join(sort_headers_by_key(trimmed_headers), "\n")
    fmt::fprintf(buf, "%s\n\n", canonical_headers)
    fmt::fprintf(buf, "%s\n", signed_headers)
    let mutable sha256_header = false
    for h_1 in trimmed_headers {
        if strings::has_prefix(strings::to_lower(h_1), "x-goog-content-sha256") and strings::contains(h_1, ":") {
            sha256_header = true
            fmt::fprintf(buf, "%s", strings::split_n(h_1, ":", 2)[1])
            break
        }
    }
    if not sha256_header {
        fmt::fprint(buf, "UNSIGNED-PAYLOAD")
    }
    let sum = sha256::sum256(buf.bytes())
    let hex_digest = hex::encode_to_string(sum[..])
    let sign_buf = &bytes::Buffer {}
    fmt::fprint(sign_buf, "GOOG4-RSA-SHA256\n")
    fmt::fprintf(sign_buf, "%s\n", timestamp)
    fmt::fprintf(sign_buf, "%s\n", credential_scope)
    fmt::fprintf(sign_buf, "%s", hex_digest)
    let mutable sign_bytes = opts.sign_bytes
    if opts.private_key != nil {
        let (key, err) = parse_key(opts.private_key)
        if err != nil {
            return ("", err)
        }
        sign_bytes = function(b: [byte]) -> ([byte], Error) {
            let sum_1 = sha256::sum256(b)
            return rsa::sign_pkcs1v15(rand::reader, key, crypto::SHA256, sum_1[..])
        }
    }
    let (b_1, err_1) = sign_bytes(sign_buf.bytes())
    if err_1 != nil {
        return ("", err_1)
    }
    let signature = hex::encode_to_string(b_1)
    canonical_query_string.set("X-Goog-Signature", (signature as string))
    u.raw_query = canonical_query_string.encode()
    return (u.string(), nil)
}

// takes a list of headerKey:headervalue1,headervalue2,etc and sorts by header
// key.
function sort_headers_by_key(hdrs: [string]) -> [string] {
    let mutable headers_map = ({string: string})::new()
    let mutable headers_keys: [string] = nil
    for h in hdrs {
        let parts = strings::split_n(h, ":", 2)
        let k = parts[0]
        let v = parts[1]
        headers_map[k] = v
        headers_keys = headers_keys.appending(k)
    }
    sort::strings(headers_keys)
    let mutable sorted: [string] = nil
    for k_1 in headers_keys {
        let v_1 = headers_map[k_1]
        sorted = sorted.appending(fmt::sprintf("%s:%s", k_1, v_1))
    }
    return sorted
}

function signed_urlv2(bucket: string, name: string, opts: &SignedURLOptions) -> (string, Error) {
    let mutable sign_bytes = opts.sign_bytes
    if opts.private_key != nil {
        let (key, err) = parse_key(opts.private_key)
        if err != nil {
            return ("", err)
        }
        sign_bytes = function(b: [byte]) -> ([byte], Error) {
            let sum = sha256::sum256(b)
            return rsa::sign_pkcs1v15(rand::reader, key, crypto::SHA256, sum[..])
        }
    }
    let mutable u = &url::URL { path: fmt::sprintf("/%s/%s", bucket, name) }
    let buf = &bytes::Buffer {}
    fmt::fprintf(buf, "%s\n", opts.method)
    fmt::fprintf(buf, "%s\n", opts.md5)
    fmt::fprintf(buf, "%s\n", opts.content_type)
    fmt::fprintf(buf, "%d\n", opts.expires.unix())
    if opts.headers.length() > 0 {
        fmt::fprintf(buf, "%s\n", strings::join(opts.headers, "\n"))
    }
    fmt::fprintf(buf, "%s", u.string())
    let (b_1, err_1) = sign_bytes(buf.bytes())
    if err_1 != nil {
        return ("", err_1)
    }
    let encoded = base64::std_encoding.encode_to_string(b_1)
    u.scheme = "https"
    u.host = path_style().host(bucket)
    let q = u.query()
    q.set("GoogleAccessId", opts.google_access_id)
    q.set("Expires", fmt::sprintf("%d", opts.expires.unix()))
    q.set("Signature", (encoded as string))
    u.raw_query = q.encode()
    return (u.string(), nil)
}

// ObjectHandle provides operations on an object in a Google Cloud Storage bucket.
// Use BucketHandle.Object to get a handle.
export struct ObjectHandle {
    c: &Client,
    bucket: string,
    object: string,
    acl_field: ACLHandle,
    gen: int64,
    conds: &Conditions,
    encryption_key: [byte],
    user_project: string,
    read_compressed_field: boolean,
    retry: &RetryConfig,
}

// ACL provides access to the object's access control list.
// This controls who can read and write this object.
// This call does not perform any network operations.
export function (o: &ObjectHandle).acl() -> &ACLHandle {
    return &o.acl_field
}

// Generation returns a new ObjectHandle that operates on a specific generation
// of the object.
// By default, the handle operates on the latest generation. Not
// all operations work when given a specific generation; check the API
// endpoints at https://cloud.google.com/storage/docs/json_api/ for details.
export function (o: &ObjectHandle).generation(gen: int64) -> &ObjectHandle {
    let mutable o2 = *o
    o2.gen = gen
    return &o2
}

// If returns a new ObjectHandle that applies a set of preconditions.
// Preconditions already set on the ObjectHandle are ignored.
// Operations on the new handle will return an error if the preconditions are not
// satisfied. See https://cloud.google.com/storage/docs/generations-preconditions
// for more details.
export function (o: &ObjectHandle).if(conds: Conditions) -> &ObjectHandle {
    let mutable o2 = *o
    o2.conds = &conds
    return &o2
}

// Key returns a new ObjectHandle that uses the supplied encryption
// key to encrypt and decrypt the object's contents.
//
// Encryption key must be a 32-byte AES-256 key.
// See https://cloud.google.com/storage/docs/encryption for details.
export function (o: &ObjectHandle).key(encryption_key: [byte]) -> &ObjectHandle {
    let mutable o2 = *o
    o2.encryption_key = encryption_key
    return &o2
}

// Attrs returns meta information about the object.
// ErrObjectNotExist will be returned if the object is not found.
export function (o: &ObjectHandle).attrs(mutable ctx: context::Context) -> (&ObjectAttrs, Error) {
    let mutable attrs: &ObjectAttrs = nil
    let mutable err: Error = nil
    function() {
        ctx = trace::start_span(ctx, "cloud.google.com/go/storage.Object.Attrs")
        defer function() {
            trace::end_span(ctx, err)
        }()
        {
            let err_1 = o.validate()
            if err_1 != nil {
                (attrs, err) = (nil, err_1)
                return
            }
        }
        let opts = make_storage_opts(true, o.retry, o.user_project)
        (attrs, err) = o.c.tc.get_object(ctx, o.bucket, o.object, o.gen, o.encryption_key, o.conds, opts...)
        return
    }()
    return (attrs, err)
}

// Update updates an object with the provided attributes. See
// ObjectAttrsToUpdate docs for details on treatment of zero values.
// ErrObjectNotExist will be returned if the object is not found.
export function (o: &ObjectHandle).update(mutable ctx: context::Context, uattrs: ObjectAttrsToUpdate) -> (&ObjectAttrs, Error) {
    let mutable oa: &ObjectAttrs = nil
    let mutable err: Error = nil
    function() {
        ctx = trace::start_span(ctx, "cloud.google.com/go/storage.Object.Update")
        defer function() {
            trace::end_span(ctx, err)
        }()
        {
            let err_1 = o.validate()
            if err_1 != nil {
                (oa, err) = (nil, err_1)
                return
            }
        }
        let is_idempotent = (o.conds != nil) and (o.conds.metageneration_match != 0)
        let opts = make_storage_opts(is_idempotent, o.retry, o.user_project)
        (oa, err) = o.c.tc.update_object(ctx, o.bucket, o.object, &uattrs, o.gen, o.encryption_key, o.conds, opts...)
        return
    }()
    return (oa, err)
}

// BucketName returns the name of the bucket.
export function (o: &ObjectHandle).bucket_name() -> string {
    return o.bucket
}

// ObjectName returns the name of the object.
export function (o: &ObjectHandle).object_name() -> string {
    return o.object
}

// ObjectAttrsToUpdate is used to update the attributes of an object.
// Only fields set to non-nil values will be updated.
// For all fields except CustomTime, set the field to its zero value to delete
// it. CustomTime cannot be deleted or changed to an earlier time once set.
//
// For example, to change ContentType and delete ContentEncoding and
// Metadata, use
//
//	ObjectAttrsToUpdate{
//	    ContentType: "text/html",
//	    ContentEncoding: "",
//	    Metadata: map[string]string{},
//	}
export struct ObjectAttrsToUpdate {
    export event_based_hold: optional::Bool `json:"EventBasedHold" xml:"EventBasedHold,xdefault"`,
    export temporary_hold: optional::Bool `json:"TemporaryHold" xml:"TemporaryHold,xdefault"`,
    export content_type: optional::StringValue `json:"ContentType" xml:"ContentType,xdefault"`,
    export content_language: optional::StringValue `json:"ContentLanguage" xml:"ContentLanguage,xdefault"`,
    export content_encoding: optional::StringValue `json:"ContentEncoding" xml:"ContentEncoding,xdefault"`,
    export content_disposition: optional::StringValue `json:"ContentDisposition" xml:"ContentDisposition,xdefault"`,
    export cache_control: optional::StringValue `json:"CacheControl" xml:"CacheControl,xdefault"`,
    export custom_time: time::Time `json:"CustomTime" xml:"CustomTime,xdefault"`,
    export metadata: {string: string} `json:"Metadata" xml:"Metadata,xdefault"`,
    export acl: [ACLRule] `json:"ACL" xml:"ACL,xdefault"`,
    export predefined_acl: string `json:"PredefinedACL" xml:"PredefinedACL,xdefault"`,
}

// Delete deletes the single specified object.
export function (o: &ObjectHandle).delete(ctx: context::Context) -> Error {
    {
        let err = o.validate()
        if err != nil {
            return err
        }
    }
    let is_idempotent = ((o.conds != nil) and (o.conds.generation_match != 0)) or (o.gen >= 0)
    let opts = make_storage_opts(is_idempotent, o.retry, o.user_project)
    return o.c.tc.delete_object(ctx, o.bucket, o.object, o.gen, o.conds, opts...)
}

// ReadCompressed when true causes the read to happen without decompressing.
export function (o: &ObjectHandle).read_compressed(compressed: boolean) -> &ObjectHandle {
    let mutable o2 = *o
    o2.read_compressed_field = compressed
    return &o2
}

// NewWriter returns a storage Writer that writes to the GCS object
// associated with this ObjectHandle.
//
// A new object will be created unless an object with this name already exists.
// Otherwise any previous object with the same name will be replaced.
// The object will not be available (and any previous object will remain)
// until Close has been called.
//
// Attributes can be set on the object by modifying the returned Writer's
// ObjectAttrs field before the first call to Write. If no ContentType
// attribute is specified, the content type will be automatically sniffed
// using net/http.DetectContentType.
//
// Note that each Writer allocates an internal buffer of size Writer.ChunkSize.
// See the ChunkSize docs for more information.
//
// It is the caller's responsibility to call Close when writing is done. To
// stop writing without saving the data, cancel the context.
export function (o: &ObjectHandle).new_writer(ctx: context::Context) -> &Writer {
    return &Writer { ctx: ctx, o: o, donec: Channel<struct {}>::new(), ObjectAttrs: ObjectAttrs { name: o.object }, chunk_size: googleapi::DEFAULT_UPLOAD_CHUNK_SIZE }
}

function (o: &ObjectHandle).validate() -> Error {
    if o.bucket == "" {
        return errors::new("storage: bucket name is empty")
    }
    if o.object == "" {
        return errors::new("storage: object name is empty")
    }
    if not utf8::valid_string(o.object) {
        return fmt::errorf("storage: object name %q is not valid UTF-8", o.object)
    }
    return nil
}

// parseKey converts the binary contents of a private key file to an
// *rsa.PrivateKey. It detects whether the private key is in a PEM container or
// not. If so, it extracts the private key from PEM container before
// conversion. It only supports PEM containers with no passphrase.
function parse_key(mutable key: [byte]) -> (&rsa::PrivateKey, Error) {
    {
        let (block, _) = pem::decode(key)
        if block != nil {
            key = block.bytes
        }
    }
    let (mutable parsed_key, mutable err) = x509::parse_pkcs8_private_key(key)
    if err != nil {
        (parsed_key, err) = x509::parse_pkcs1_private_key(key)
        if err != nil {
            return (nil, err)
        }
    }
    let (parsed, ok) = try_as<&rsa::PrivateKey>(parsed_key)
    if not ok {
        return (nil, errors::new("oauth2: private key is invalid"))
    }
    return (parsed, nil)
}

// toRawObject copies the editable attributes from o to the raw library's Object type.
function (o: &ObjectAttrs).to_raw_object(bucket: string) -> &raw::Object {
    let mutable ret: string = ""
    if not o.retention_expiration_time.is_zero() {
        ret = o.retention_expiration_time.format(time::RFC3339)
    }
    let mutable ct: string = ""
    if not o.custom_time.is_zero() {
        ct = o.custom_time.format(time::RFC3339)
    }
    return &raw::Object { bucket: bucket, name: o.name, event_based_hold: o.event_based_hold, temporary_hold: o.temporary_hold, retention_expiration_time: ret, content_type: o.content_type, content_encoding: o.content_encoding, content_language: o.content_language, cache_control: o.cache_control, content_disposition: o.content_disposition, storage_class: o.storage_class, acl: to_raw_object_acl(o.acl), metadata: o.metadata, custom_time: ct }
}

// toProtoObject copies the editable attributes from o to the proto library's Object type.
function (o: &ObjectAttrs).to_proto_object(mutable b: string) -> &storagepb::Object {
    if b != "" {
        b = bucket_resource_name(GLOBAL_PROJECT_ALIAS, b)
    }
    return &storagepb::Object { bucket: b, name: o.name, event_based_hold: proto::bool_val(o.event_based_hold), temporary_hold: o.temporary_hold, content_type: o.content_type, content_encoding: o.content_encoding, content_language: o.content_language, cache_control: o.cache_control, content_disposition: o.content_disposition, storage_class: o.storage_class, acl: to_proto_object_acl(o.acl), metadata: o.metadata, create_time: to_proto_timestamp(o.created), custom_time: to_proto_timestamp(o.custom_time), delete_time: to_proto_timestamp(o.deleted), retention_expire_time: to_proto_timestamp(o.retention_expiration_time), update_time: to_proto_timestamp(o.updated), kms_key: o.kms_key_name, generation: o.generation, size: o.size }
}

// toProtoObject copies the attributes to update from uattrs to the proto library's Object type.
function (uattrs: &ObjectAttrsToUpdate).to_proto_object(bucket: string, object: string) -> &storagepb::Object {
    let mutable o = &storagepb::Object { name: object, bucket: bucket }
    if uattrs == nil {
        return o
    }
    if uattrs.event_based_hold != nil {
        o.event_based_hold = proto::bool_val(optional::to_bool(uattrs.event_based_hold))
    }
    if uattrs.temporary_hold != nil {
        o.temporary_hold = optional::to_bool(uattrs.temporary_hold)
    }
    if uattrs.content_type != nil {
        o.content_type = optional::to_string(uattrs.content_type)
    }
    if uattrs.content_language != nil {
        o.content_language = optional::to_string(uattrs.content_language)
    }
    if uattrs.content_encoding != nil {
        o.content_encoding = optional::to_string(uattrs.content_encoding)
    }
    if uattrs.content_disposition != nil {
        o.content_disposition = optional::to_string(uattrs.content_disposition)
    }
    if uattrs.cache_control != nil {
        o.cache_control = optional::to_string(uattrs.cache_control)
    }
    if not uattrs.custom_time.is_zero() {
        o.custom_time = to_proto_timestamp(uattrs.custom_time)
    }
    if uattrs.acl != nil {
        o.acl = to_proto_object_acl(uattrs.acl)
    }
    return o
}

// ObjectAttrs represents the metadata for a Google Cloud Storage (GCS) object.
export struct ObjectAttrs {
    export bucket: string `json:"Bucket" xml:"Bucket,xdefault"`,
    export name: string `json:"Name" xml:"Name,xdefault"`,
    export content_type: string `json:"ContentType" xml:"ContentType,xdefault"`,
    export content_language: string `json:"ContentLanguage" xml:"ContentLanguage,xdefault"`,
    export cache_control: string `json:"CacheControl" xml:"CacheControl,xdefault"`,
    export event_based_hold: boolean `json:"EventBasedHold" xml:"EventBasedHold,xdefault"`,
    export temporary_hold: boolean `json:"TemporaryHold" xml:"TemporaryHold,xdefault"`,
    export retention_expiration_time: time::Time `json:"RetentionExpirationTime" xml:"RetentionExpirationTime,xdefault"`,
    export acl: [ACLRule] `json:"ACL" xml:"ACL,xdefault"`,
    export predefined_acl: string `json:"PredefinedACL" xml:"PredefinedACL,xdefault"`,
    export owner: string `json:"Owner" xml:"Owner,xdefault"`,
    export size: int64 `json:"Size" xml:"Size,xdefault"`,
    export content_encoding: string `json:"ContentEncoding" xml:"ContentEncoding,xdefault"`,
    export content_disposition: string `json:"ContentDisposition" xml:"ContentDisposition,xdefault"`,
    export md5: [byte] `json:"MD5" xml:"MD5,xdefault"`,
    export crc32_c: uint32 `json:"CRC32C" xml:"CRC32C,xdefault"`,
    export media_link: string `json:"MediaLink" xml:"MediaLink,xdefault"`,
    export metadata: {string: string} `json:"Metadata" xml:"Metadata,xdefault"`,
    export generation: int64 `json:"Generation" xml:"Generation,xdefault"`,
    export metageneration: int64 `json:"Metageneration" xml:"Metageneration,xdefault"`,
    export storage_class: string `json:"StorageClass" xml:"StorageClass,xdefault"`,
    export created: time::Time `json:"Created" xml:"Created,xdefault"`,
    export deleted: time::Time `json:"Deleted" xml:"Deleted,xdefault"`,
    export updated: time::Time `json:"Updated" xml:"Updated,xdefault"`,
    export customer_key_sha256: string `json:"CustomerKeySHA256" xml:"CustomerKeySHA256,xdefault"`,
    export kms_key_name: string `json:"KMSKeyName" xml:"KMSKeyName,xdefault"`,
    export prefix: string `json:"Prefix" xml:"Prefix,xdefault"`,
    export etag: string `json:"Etag" xml:"Etag,xdefault"`,
    export custom_time: time::Time `json:"CustomTime" xml:"CustomTime,xdefault"`,
    export component_count: int64 `json:"ComponentCount" xml:"ComponentCount,xdefault"`,
}

// convertTime converts a time in RFC3339 format to time.Time.
// If any error occurs in parsing, the zero-value time.Time is silently returned.
function convert_time(t: string) -> time::Time {
    let mutable r: time::Time = time::Time {}
    if t != "" {
        (r, _) = time::parse(time::RFC3339, t)
    }
    return r
}

function convert_proto_time(t: &timestamppb::Timestamp) -> time::Time {
    let mutable r: time::Time = time::Time {}
    if t != nil {
        r = t.as_time()
    }
    return r
}

function to_proto_timestamp(t: time::Time) -> &timestamppb::Timestamp {
    if t.is_zero() {
        return nil
    }
    return timestamppb::new(t)
}

function new_object(o: &raw::Object) -> &ObjectAttrs {
    if o == nil {
        return nil
    }
    let mutable owner = ""
    if o.owner != nil {
        owner = o.owner.entity
    }
    let (md5, _) = base64::std_encoding.decode_string(o.md5_hash)
    let (crc32c, _) = decode_uint32(o.crc32c)
    let mutable sha256_1: string = ""
    if o.customer_encryption != nil {
        sha256_1 = o.customer_encryption.key_sha256
    }
    return &ObjectAttrs { bucket: o.bucket, name: o.name, content_type: o.content_type, content_language: o.content_language, cache_control: o.cache_control, event_based_hold: o.event_based_hold, temporary_hold: o.temporary_hold, retention_expiration_time: convert_time(o.retention_expiration_time), acl: to_object_acl_rules(o.acl), owner: owner, content_encoding: o.content_encoding, content_disposition: o.content_disposition, size: (o.size as int64), md5: md5, crc32_c: crc32c, media_link: o.media_link, metadata: o.metadata, generation: o.generation, metageneration: o.metageneration, storage_class: o.storage_class, customer_key_sha256: sha256_1, kms_key_name: o.kms_key_name, created: convert_time(o.time_created), deleted: convert_time(o.time_deleted), updated: convert_time(o.updated), etag: o.etag, custom_time: convert_time(o.custom_time), component_count: o.component_count }
}

function new_object_from_proto(o: &storagepb::Object) -> &ObjectAttrs {
    if o == nil {
        return nil
    }
    return &ObjectAttrs { bucket: parse_bucket_name(o.bucket), name: o.name, content_type: o.content_type, content_language: o.content_language, cache_control: o.cache_control, event_based_hold: o.get_event_based_hold(), temporary_hold: o.temporary_hold, retention_expiration_time: convert_proto_time(o.get_retention_expire_time()), acl: to_object_acl_rules_from_proto(o.get_acl()), owner: o.get_owner().get_entity(), content_encoding: o.content_encoding, content_disposition: o.content_disposition, size: (o.size as int64), md5: o.get_checksums().get_md5_hash(), crc32_c: o.get_checksums().get_crc32_c(), metadata: o.metadata, generation: o.generation, metageneration: o.metageneration, storage_class: o.storage_class, customer_key_sha256: base64::std_encoding.encode_to_string(o.get_customer_encryption().get_key_sha256_bytes()), kms_key_name: o.get_kms_key(), created: convert_proto_time(o.get_create_time()), deleted: convert_proto_time(o.get_delete_time()), updated: convert_proto_time(o.get_update_time()), custom_time: convert_proto_time(o.get_custom_time()), component_count: (o.component_count as int64) }
}

// Decode a uint32 encoded in Base64 in big-endian byte order.
function decode_uint32(b64: string) -> (uint32, Error) {
    let (d, err) = base64::std_encoding.decode_string(b64)
    if err != nil {
        return (0, err)
    }
    if d.length() != 4 {
        return (0, fmt::errorf("storage: %q does not encode a 32-bit value", d))
    }
    return (((d[0] as uint32) << 24) + ((d[1] as uint32) << 16) + ((d[2] as uint32) << 8) + (d[3] as uint32), nil)
}

// Encode a uint32 as Base64 in big-endian byte order.
function encode_uint32(u: uint32) -> string {
    let b = ([byte]) { ((u >> 24) as byte), ((u >> 16) as byte), ((u >> 8) as byte), (u as byte) }
    return base64::std_encoding.encode_to_string(b)
}

// Projection is enumerated type for Query.Projection.
export type Projection = integer

// ProjectionDefault returns all fields of objects.
export const PROJECTION_DEFAULT: Projection = 0
// ProjectionFull returns all fields of objects.
export const PROJECTION_FULL: Projection = 1
// ProjectionNoACL returns all fields of objects except for Owner and ACL.
export const PROJECTION_NO_ACL: Projection = 2

export function (p: Projection).string() -> string {
    when p is {
        PROJECTION_FULL => {
            return "full"
        }
        PROJECTION_NO_ACL => {
            return "noAcl"
        }
        _ => {
            return ""
        }
    }
}

// Query represents a query to filter objects from a bucket.
export struct Query {
    export delimiter: string `json:"Delimiter" xml:"Delimiter,xdefault"`,
    export prefix: string `json:"Prefix" xml:"Prefix,xdefault"`,
    export versions: boolean `json:"Versions" xml:"Versions,xdefault"`,
    attr_selection: [string],
    export start_offset: string `json:"StartOffset" xml:"StartOffset,xdefault"`,
    export end_offset: string `json:"EndOffset" xml:"EndOffset,xdefault"`,
    export projection: Projection `json:"Projection" xml:"Projection,xdefault"`,
    export include_trailing_delimiter: boolean `json:"IncludeTrailingDelimiter" xml:"IncludeTrailingDelimiter,xdefault"`,
}

// attrToFieldMap maps the field names of ObjectAttrs to the underlying field
// names in the API call. Only the ObjectAttrs field names are visible to users
// because they are already part of the public API of the package.
let attr_to_field_map = ({string: string}) { "Bucket": "bucket", "Name": "name", "ContentType": "contentType", "ContentLanguage": "contentLanguage", "CacheControl": "cacheControl", "EventBasedHold": "eventBasedHold", "TemporaryHold": "temporaryHold", "RetentionExpirationTime": "retentionExpirationTime", "ACL": "acl", "Owner": "owner", "ContentEncoding": "contentEncoding", "ContentDisposition": "contentDisposition", "Size": "size", "MD5": "md5Hash", "CRC32C": "crc32c", "MediaLink": "mediaLink", "Metadata": "metadata", "Generation": "generation", "Metageneration": "metageneration", "StorageClass": "storageClass", "CustomerKeySHA256": "customerEncryption", "KMSKeyName": "kmsKeyName", "Created": "timeCreated", "Deleted": "timeDeleted", "Updated": "updated", "Etag": "etag", "CustomTime": "customTime", "ComponentCount": "componentCount" }

// attrToProtoFieldMap maps the field names of ObjectAttrs to the underlying field
// names in the protobuf Object message.
let attr_to_proto_field_map = ({string: string}) { "Name": "name", "Bucket": "bucket", "Etag": "etag", "Generation": "generation", "Metageneration": "metageneration", "StorageClass": "storage_class", "Size": "size", "ContentEncoding": "content_encoding", "ContentDisposition": "content_disposition", "CacheControl": "cache_control", "ACL": "acl", "ContentLanguage": "content_language", "Deleted": "delete_time", "ContentType": "content_type", "Created": "create_time", "CRC32C": "checksums.crc32c", "MD5": "checksums.md5_hash", "Updated": "update_time", "KMSKeyName": "kms_key", "TemporaryHold": "temporary_hold", "RetentionExpirationTime": "retention_expire_time", "Metadata": "metadata", "EventBasedHold": "event_based_hold", "Owner": "owner", "CustomerKeySHA256": "customer_encryption", "CustomTime": "custom_time", "ComponentCount": "component_count" }

// SetAttrSelection makes the query populate only specific attributes of
// objects. When iterating over objects, if you only need each object's name
// and size, pass []string{"Name", "Size"} to this method. Only these fields
// will be fetched for each object across the network; the other fields of
// ObjectAttr will remain at their default values. This is a performance
// optimization; for more information, see
// https://cloud.google.com/storage/docs/json_api/v1/how-tos/performance
export function (mutable q: &Query).set_attr_selection(attrs: [string]) -> Error {
    for attr in attrs {
        let (_, ok_json) = attr_to_field_map[attr]
        let (_, ok_grpc) = attr_to_proto_field_map[attr]
        if not ok_json and not ok_grpc {
            return fmt::errorf("storage: attr %v is not valid", attr)
        }
    }
    q.attr_selection = attrs
    return nil
}

function (q: &Query).to_field_selection() -> string {
    if (q == nil) or (q.attr_selection.length() == 0) {
        return ""
    }
    let mutable field_set = ({string: boolean})::new()
    for attr in q.attr_selection {
        let (field, ok) = attr_to_field_map[attr]
        if not ok {
            continue
        }
        field_set[field] = true
    }
    let mutable s: string = ""
    if field_set.length() > 0 {
        let b: bytes::Buffer = bytes::Buffer {}
        b.write_string("prefixes,items(")
        let mutable first = true
        for (field_1, _) in field_set {
            if not first {
                b.write_string(",")
            }
            first = false
            b.write_string(field_1)
        }
        b.write_string(")")
        s = b.string()
    }
    return s
}

function (q: &Query).to_field_mask() -> &fieldmaskpb::FieldMask {
    if q == nil {
        return &fieldmaskpb::FieldMask { paths: ([string]) { "*" } }
    }
    {
        let num_selected = q.attr_selection.length()
        if num_selected > 0 {
            let mutable proto_field_paths = ([string])::with_capacity(num_selected)
            for attr in q.attr_selection {
                let (pf, ok) = attr_to_proto_field_map[attr]
                if not ok {
                    continue
                }
                proto_field_paths = proto_field_paths.appending(pf)
            }
            return &fieldmaskpb::FieldMask { paths: proto_field_paths }
        }
    }
    let mutable fm = &fieldmaskpb::FieldMask { paths: ([string]) { "*" } }
    if q.projection == PROJECTION_NO_ACL {
        let mutable paths = ([string])::with_capacity(attr_to_proto_field_map.length() - 2)
        for (_, f) in attr_to_proto_field_map {
            if (f == "acl") or (f == "owner") {
                continue
            }
            paths = paths.appending(f)
        }
        fm.paths = paths
    }
    return fm
}

// Conditions constrain methods to act on specific generations of
// objects.
//
// The zero value is an empty set of constraints. Not all conditions or
// combinations of conditions are applicable to all methods.
// See https://cloud.google.com/storage/docs/generations-preconditions
// for details on how these operate.
export struct Conditions {
    export generation_match: int64 `json:"GenerationMatch" xml:"GenerationMatch,xdefault"`,
    export generation_not_match: int64 `json:"GenerationNotMatch" xml:"GenerationNotMatch,xdefault"`,
    export does_not_exist: boolean `json:"DoesNotExist" xml:"DoesNotExist,xdefault"`,
    export metageneration_match: int64 `json:"MetagenerationMatch" xml:"MetagenerationMatch,xdefault"`,
    export metageneration_not_match: int64 `json:"MetagenerationNotMatch" xml:"MetagenerationNotMatch,xdefault"`,
}

function (c: &Conditions).validate(method: string) -> Error {
    if *c == (Conditions {}) {
        return fmt::errorf("storage: %s: empty conditions", method)
    }
    if not c.is_generation_valid() {
        return fmt::errorf("storage: %s: multiple conditions specified for generation", method)
    }
    if not c.is_metageneration_valid() {
        return fmt::errorf("storage: %s: multiple conditions specified for metageneration", method)
    }
    return nil
}

function (c: &Conditions).is_generation_valid() -> boolean {
    let mutable n = 0
    if c.generation_match != 0 {
        n += 1
    }
    if c.generation_not_match != 0 {
        n += 1
    }
    if c.does_not_exist {
        n += 1
    }
    return n <= 1
}

function (c: &Conditions).is_metageneration_valid() -> boolean {
    return (c.metageneration_match == 0) or (c.metageneration_not_match == 0)
}

// applyConds modifies the provided call using the conditions in conds.
// call is something that quacks like a *raw.WhateverCall.
function apply_conds(method: string, gen: int64, conds: &Conditions, call: any) -> Error {
    let cval = reflect::value_of(call)
    if gen >= 0 {
        if not set_condition_field(cval, "Generation", gen) {
            return fmt::errorf("storage: %s: generation not supported", method)
        }
    }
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
        (conds.generation_match != 0) => {
            if not set_condition_field(cval, "IfGenerationMatch", conds.generation_match) {
                return fmt::errorf("storage: %s: ifGenerationMatch not supported", method)
            }
        }
        (conds.generation_not_match != 0) => {
            if not set_condition_field(cval, "IfGenerationNotMatch", conds.generation_not_match) {
                return fmt::errorf("storage: %s: ifGenerationNotMatch not supported", method)
            }
        }
        conds.does_not_exist => {
            if not set_condition_field(cval, "IfGenerationMatch", (0 as int64)) {
                return fmt::errorf("storage: %s: DoesNotExist not supported", method)
            }
        }
    }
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

function apply_source_conds(gen: int64, conds: &Conditions, call: &raw::ObjectsRewriteCall) -> Error {
    if gen >= 0 {
        call.source_generation(gen)
    }
    if conds == nil {
        return nil
    }
    {
        let err = conds.validate("CopyTo source")
        if err != nil {
            return err
        }
    }
    when {
        (conds.generation_match != 0) => {
            call.if_source_generation_match(conds.generation_match)
        }
        (conds.generation_not_match != 0) => {
            call.if_source_generation_not_match(conds.generation_not_match)
        }
        conds.does_not_exist => {
            call.if_source_generation_match(0)
        }
    }
    when {
        (conds.metageneration_match != 0) => {
            call.if_source_metageneration_match(conds.metageneration_match)
        }
        (conds.metageneration_not_match != 0) => {
            call.if_source_metageneration_not_match(conds.metageneration_not_match)
        }
    }
    return nil
}

function apply_source_conds_proto(gen: int64, conds: &Conditions, mutable call: &storagepb::RewriteObjectRequest) -> Error {
    if gen >= 0 {
        call.source_generation = gen
    }
    if conds == nil {
        return nil
    }
    {
        let err = conds.validate("CopyTo source")
        if err != nil {
            return err
        }
    }
    when {
        (conds.generation_match != 0) => {
            call.if_source_generation_match = proto::int64_val(conds.generation_match)
        }
        (conds.generation_not_match != 0) => {
            call.if_source_generation_not_match = proto::int64_val(conds.generation_not_match)
        }
        conds.does_not_exist => {
            call.if_source_generation_match = proto::int64_val(0)
        }
    }
    when {
        (conds.metageneration_match != 0) => {
            call.if_source_metageneration_match = proto::int64_val(conds.metageneration_match)
        }
        (conds.metageneration_not_match != 0) => {
            call.if_source_metageneration_not_match = proto::int64_val(conds.metageneration_not_match)
        }
    }
    return nil
}

// setConditionField sets a field on a *raw.WhateverCall.
// We can't use anonymous interfaces because the return type is
// different, since the field setters are builders.
function set_condition_field(call: reflect::Value, name: string, value: any) -> boolean {
    let m = call.method_by_name(name)
    if not m.is_valid() {
        return false
    }
    m.call(([reflect::Value]) { reflect::value_of(value) })
    return true
}

// Retryer returns an object handle that is configured with custom retry
// behavior as specified by the options that are passed to it. All operations
// on the new handle will use the customized retry configuration.
// These retry options will merge with the bucket's retryer (if set) for the
// returned handle. Options passed into this method will take precedence over
// retry options on the bucket and client. Note that you must explicitly pass in
// each option you want to override.
export function (o: &ObjectHandle).retryer(opts: [RetryOption]...) -> &ObjectHandle {
    let mutable o2 = *o
    let mutable retry: &RetryConfig = nil
    if o.retry != nil {
        retry = o.retry
    } else {
        retry = &RetryConfig {}
    }
    for opt in opts {
        opt.apply_1(retry)
    }
    o2.retry = retry
    o2.acl_field.retry = retry
    return &o2
}

// SetRetry configures the client with custom retry behavior as specified by the
// options that are passed to it. All operations using this client will use the
// customized retry configuration.
// This should be called once before using the client for network operations, as
// there could be indeterminate behaviour with operations in progress.
// Retry options set on a bucket or object handle will take precedence over
// these options.
export function (mutable c: &Client).set_retry(opts: [RetryOption]...) {
    let mutable retry: &RetryConfig = nil
    if c.retry != nil {
        retry = c.retry
    } else {
        retry = &RetryConfig {}
    }
    for opt in opts {
        opt.apply_1(retry)
    }
    c.retry = retry
}

// RetryOption allows users to configure non-default retry behavior for API
// calls made to GCS.
export interface RetryOption {
    private function apply_1(config: &RetryConfig)
}

// WithBackoff allows configuration of the backoff timing used for retries.
// Available configuration options (Initial, Max and Multiplier) are described
// at https://pkg.go.dev/github.com/googleapis/gax-go/v2#Backoff. If any fields
// are not supplied by the user, gax default values will be used.
export function with_backoff(backoff: gax::Backoff) -> RetryOption {
    return &WithBackoff { backoff: backoff }
}

struct WithBackoff {
    backoff: gax::Backoff,
}

function (wb: &WithBackoff).apply_1(mutable config: &RetryConfig) {
    config.backoff = &wb.backoff
}

// RetryPolicy describes the available policies for which operations should be
// retried. The default is `RetryIdempotent`.
export type RetryPolicy = integer

// RetryIdempotent causes only idempotent operations to be retried when the
// service returns a transient error. Using this policy, fully idempotent
// operations (such as `ObjectHandle.Attrs()`) will always be retried.
// Conditionally idempotent operations (for example `ObjectHandle.Update()`)
// will be retried only if the necessary conditions have been supplied (in
// the case of `ObjectHandle.Update()` this would mean supplying a
// `Conditions.MetagenerationMatch` condition is required).
export const RETRY_IDEMPOTENT: RetryPolicy = 0
// RetryAlways causes all operations to be retried when the service returns a
// transient error, regardless of idempotency considerations.
export const RETRY_ALWAYS: RetryPolicy = 1
// RetryNever causes the client to not perform retries on failed operations.
export const RETRY_NEVER: RetryPolicy = 2

// WithPolicy allows the configuration of which operations should be performed
// with retries for transient errors.
export function with_policy(policy: RetryPolicy) -> RetryOption {
    return &WithPolicy { policy: policy }
}

struct WithPolicy {
    policy: RetryPolicy,
}

function (ws: &WithPolicy).apply_1(mutable config: &RetryConfig) {
    config.policy = ws.policy
}

// WithErrorFunc allows users to pass a custom function to the retryer. Errors
// will be retried if and only if `shouldRetry(err)` returns true.
// By default, the following errors are retried (see ShouldRetry for the default
// function):
//
// - HTTP responses with codes 408, 429, 502, 503, and 504.
//
// - Transient network errors such as connection reset and io.ErrUnexpectedEOF.
//
// - Errors which are considered transient using the Temporary() interface.
//
// - Wrapped versions of these errors.
//
// This option can be used to retry on a different set of errors than the
// default. Users can use the default ShouldRetry function inside their custom
// function if they only want to make minor modifications to default behavior.
export function with_error_func(should_retry_1: (err: Error) -> boolean) -> RetryOption {
    return &WithErrorFunc { should_retry: should_retry_1 }
}

struct WithErrorFunc {
    should_retry: (err: Error) -> boolean,
}

function (wef: &WithErrorFunc).apply_1(mutable config: &RetryConfig) {
    config.should_retry = wef.should_retry
}

struct RetryConfig {
    backoff: &gax::Backoff,
    policy: RetryPolicy,
    should_retry: (err: Error) -> boolean,
}

function (r: &RetryConfig).clone() -> &RetryConfig {
    if r == nil {
        return nil
    }
    let mutable bo: &gax::Backoff = nil
    if r.backoff != nil {
        bo = &gax::Backoff { initial: r.backoff.initial, max: r.backoff.max, multiplier: r.backoff.multiplier }
    }
    return &RetryConfig { backoff: bo, policy: r.policy, should_retry: r.should_retry }
}

// composeSourceObj wraps a *raw.ComposeRequestSourceObjects, but adds the methods
// that modifyCall searches for by name.
struct ComposeSourceObj {
    src: &raw::ComposeRequestSourceObjects,
}

export function (mutable c: ComposeSourceObj).generation(gen: int64) {
    c.src.generation = gen
}

export function (mutable c: ComposeSourceObj).if_generation_match(gen: int64) {
    c.src.object_preconditions = &raw::ComposeRequestSourceObjectsObjectPreconditions { if_generation_match: gen }
}

function set_encryption_headers(headers: http::Header, key: [byte], copy_source: boolean) -> Error {
    if key == nil {
        return nil
    }
    if key.length() != 32 {
        return errors::new("storage: not a 32-byte AES-256 key")
    }
    let mutable cs: string = ""
    if copy_source {
        cs = "copy-source-"
    }
    headers.set("x-goog-" + cs + "encryption-algorithm", AES256_ALGORITHM)
    headers.set("x-goog-" + cs + "encryption-key", base64::std_encoding.encode_to_string(key))
    let key_hash = sha256::sum256(key)
    headers.set("x-goog-" + cs + "encryption-key-sha256", base64::std_encoding.encode_to_string(key_hash[..]))
    return nil
}

// toProtoCommonObjectRequestParams sets customer-supplied encryption to the proto library's CommonObjectRequestParams.
function to_proto_common_object_request_params(key: [byte]) -> &storagepb::CommonObjectRequestParams {
    if key == nil {
        return nil
    }
    let key_hash = sha256::sum256(key)
    return &storagepb::CommonObjectRequestParams { encryption_algorithm: AES256_ALGORITHM, encryption_key_bytes: key, encryption_key_sha256_bytes: key_hash[..] }
}

function to_proto_checksums(send_crc32_c: boolean, attrs: &ObjectAttrs) -> &storagepb::ObjectChecksums {
    let mutable checksums: &storagepb::ObjectChecksums = nil
    if send_crc32_c {
        checksums = &storagepb::ObjectChecksums { crc32_c: proto::uint32_val(attrs.crc32_c) }
    }
    if attrs.md5.length() != 0 {
        if checksums == nil {
            checksums = &storagepb::ObjectChecksums { md5_hash: attrs.md5 }
        } else {
            checksums.md5_hash = attrs.md5
        }
    }
    return checksums
}

// ServiceAccount fetches the email address of the given project's Google Cloud Storage service account.
export function (c: &Client).service_account(ctx: context::Context, project_id: string) -> (string, Error) {
    let o = make_storage_opts(true, c.retry, "")
    return c.tc.get_service_account(ctx, project_id, o...)
}

// bucketResourceName formats the given project ID and bucketResourceName ID
// into a Bucket resource name. This is the format necessary for the gRPC API as
// it conforms to the Resource-oriented design practices in https://google.aip.dev/121.
function bucket_resource_name(p: string, b: string) -> string {
    return fmt::sprintf("projects/%s/buckets/%s", p, b)
}

// parseBucketName strips the leading resource path segment and returns the
// bucket ID, which is the simple Bucket name typical of the v1 API.
function parse_bucket_name(b: string) -> string {
    let sep = strings::last_index(b, "/")
    return b[sep + 1..]
}

// parseProjectNumber consume the given resource name and parses out the project
// number if one is present i.e. it is not a project ID.
function parse_project_number(r: string) -> uint64 {
    let project_id = regexp::must_compile("projects\\/([0-9]+)\\/?")
    {
        let matches = project_id.find_string_submatch(r)
        if matches.length() > 0 {
            let (number, err) = strconv::parse_uint(matches[1], 10, 64)
            if err != nil {
                return 0
            }
            return number
        }
    }
    return 0
}

// toProjectResource accepts a project ID and formats it as a Project resource
// name.
function to_project_resource(project: string) -> string {
    return fmt::sprintf("projects/%s", project)
}

// setConditionProtoField uses protobuf reflection to set named condition field
// to the given condition value if supported on the protobuf message.
//
// This is an experimental API and not intended for public use.
function set_condition_proto_field(m: protoreflect::Message, f: string, v: int64) -> boolean {
    let fields = m.descriptor().fields()
    {
        let rf = fields.by_name((f as protoreflect::Name))
        if rf != nil {
            m.set(rf, protoreflect::value_of_int64(v))
            return true
        }
    }
    return false
}

// applyCondsProto validates and attempts to set the conditions on a protobuf
// message using protobuf reflection.
//
// This is an experimental API and not intended for public use.
function apply_conds_proto(method: string, gen: int64, conds: &Conditions, msg: proto::Message) -> Error {
    let rmsg = msg.proto_reflect()
    if gen >= 0 {
        if not set_condition_proto_field(rmsg, "generation", gen) {
            return fmt::errorf("storage: %s: generation not supported", method)
        }
    }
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
        (conds.generation_match != 0) => {
            if not set_condition_proto_field(rmsg, "if_generation_match", conds.generation_match) {
                return fmt::errorf("storage: %s: ifGenerationMatch not supported", method)
            }
        }
        (conds.generation_not_match != 0) => {
            if not set_condition_proto_field(rmsg, "if_generation_not_match", conds.generation_not_match) {
                return fmt::errorf("storage: %s: ifGenerationNotMatch not supported", method)
            }
        }
        conds.does_not_exist => {
            if not set_condition_proto_field(rmsg, "if_generation_match", (0 as int64)) {
                return fmt::errorf("storage: %s: DoesNotExist not supported", method)
            }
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
