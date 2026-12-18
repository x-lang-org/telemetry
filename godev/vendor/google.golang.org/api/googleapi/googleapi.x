// Copyright 2011 Google LLC. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Package googleapi contains the common code shared by all Google API
// libraries.

module googleapi

import bytes
import encoding.json
import fmt
import io
import net.http
import net.url
import strings
import time
import "google.golang.org/api/internal/third_party/uritemplates"

// ContentTyper is an interface for Readers which know (or would like
// to override) their Content-Type. If a media body doesn't implement
// ContentTyper, the type is sniffed from the content using
// http.DetectContentType.
export interface ContentTyper {
    function content_type() -> string
}

// A SizeReaderAt is a ReaderAt with a Size method.
// An io.SectionReader implements SizeReaderAt.
export interface SizeReaderAt extends io::ReaderAt {
    function size() -> int64
}

// ServerResponse is embedded in each Do response and
// provides the HTTP status code and header sent by the server.
export struct ServerResponse {
    export http_status_code: integer `json:"HTTPStatusCode" xml:"HTTPStatusCode,xdefault"`,
    export header: http::Header `json:"Header" xml:"Header,xdefault"`,
}

// Version defines the gax version being used. This is typically sent
// in an HTTP header to services.
export const VERSION = "0.5"
// UserAgent is the header string used to identify this package.
export const USER_AGENT = "google-api-go-client/" + VERSION
// DefaultUploadChunkSize is the default chunk size to use for resumable
// uploads if not specified by the user.
export const DEFAULT_UPLOAD_CHUNK_SIZE = 16 * 1024 * 1024
// MinUploadChunkSize is the minimum chunk size that can be used for
// resumable uploads.  All user-specified chunk sizes must be multiple of
// this value.
export const MIN_UPLOAD_CHUNK_SIZE = 256 * 1024

// Error contains an error response from the server.
export struct ErrorValue {
    export code: integer `json:"code" xml:"Code,xdefault"`,
    export message: string `json:"message" xml:"Message,xdefault"`,
    export details: [any] `json:"details" xml:"Details,xdefault"`,
    export body: string `json:"Body" xml:"Body,xdefault"`,
    export header: http::Header `json:"Header" xml:"Header,xdefault"`,
    export errors: [ErrorItem] `json:"Errors" xml:"Errors,xdefault"`,
    err: Error,
}

// ErrorItem is a detailed error code & message from the Google API frontend.
export struct ErrorItem {
    export reason: string `json:"reason" xml:"Reason,xdefault"`,
    export message: string `json:"message" xml:"Message,xdefault"`,
}

export function (e: &ErrorValue).error() -> string {
    if (e.errors.length() == 0) and (e.message == "") {
        return fmt::sprintf("googleapi: got HTTP response code %d with body: %v", e.code, e.body)
    }
    let buf: bytes::Buffer = bytes::Buffer {}
    fmt::fprintf(&buf, "googleapi: Error %d: ", e.code)
    if e.message != "" {
        fmt::fprintf(&buf, "%s", e.message)
    }
    if e.details.length() > 0 {
        let detail_buf: bytes::Buffer = bytes::Buffer {}
        let enc = json::new_encoder(&detail_buf)
        enc.set_indent("", "  ")
        {
            let err = enc.encode(e.details)
            if err == nil {
                fmt::fprint(&buf, "\nDetails:")
                fmt::fprintf(&buf, "\n%s", detail_buf.string())
            }
        }
    }
    if e.errors.length() == 0 {
        return strings::trim_space(buf.string())
    }
    if (e.errors.length() == 1) and (e.errors[0].message == e.message) {
        fmt::fprintf(&buf, ", %s", e.errors[0].reason)
        return buf.string()
    }
    fmt::fprintln(&buf, "\nMore details:")
    for v in e.errors {
        fmt::fprintf(&buf, "Reason: %s, Message: %s\n", v.reason, v.message)
    }
    return buf.string()
}

// Wrap allows an existing Error to wrap another error. See also [Error.Unwrap].
export function (mutable e: &ErrorValue).wrap(err: Error) {
    e.err = err
}

export function (e: &ErrorValue).unwrap() -> Error {
    return e.err
}

struct ErrorReply {
    export error: &ErrorValue `json:"error" xml:"Error,xdefault"`,
}

// CheckResponse returns an error (of type *Error) if the response
// status code is not 2xx.
export function check_response(res: &http::Response) -> Error {
    if (res.status_code >= 200) and (res.status_code <= 299) {
        return nil
    }
    let (slurp, mutable err) = io::read_all(res.body)
    if err == nil {
        let mutable jerr = &ErrorReply {}
        err = json::unmarshal(slurp, jerr)
        if (err == nil) and (jerr.error != nil) {
            if jerr.error.code == 0 {
                jerr.error.code = res.status_code
            }
            jerr.error.body = (slurp as string)
            jerr.error.header = res.header
            return jerr.error
        }
    }
    return &ErrorValue { code: res.status_code, body: (slurp as string), header: res.header }
}

// IsNotModified reports whether err is the result of the
// server replying with http.StatusNotModified.
// Such error values are sometimes returned by "Do" methods
// on calls when If-None-Match is used.
export function is_not_modified(err: Error) -> boolean {
    if err == nil {
        return false
    }
    let (ae, ok) = try_as<&ErrorValue>(err)
    return ok and (ae.code == http::STATUS_NOT_MODIFIED)
}

// CheckMediaResponse returns an error (of type *Error) if the response
// status code is not 2xx. Unlike CheckResponse it does not assume the
// body is a JSON error document.
// It is the caller's responsibility to close res.Body.
export function check_media_response(res: &http::Response) -> Error {
    if (res.status_code >= 200) and (res.status_code <= 299) {
        return nil
    }
    let (slurp, _) = io::read_all(io::limit_reader(res.body, 1 << 20))
    return &ErrorValue { code: res.status_code, body: (slurp as string), header: res.header }
}

// MarshalStyle defines whether to marshal JSON with a {"data": ...} wrapper.
export type MarshalStyle = boolean

// WithDataWrapper marshals JSON with a {"data": ...} wrapper.
export let with_data_wrapper = (true as MarshalStyle)

// WithoutDataWrapper marshals JSON without a {"data": ...} wrapper.
export let without_data_wrapper = (false as MarshalStyle)

export function (wrap: MarshalStyle).json_reader(v: any) -> (io::Reader, Error) {
    let buf = &bytes::Buffer {}
    if wrap {
        buf.write(("{\"data\": " as [byte]))
    }
    let err = json::new_encoder(buf).encode(v)
    if err != nil {
        return (nil, err)
    }
    if wrap {
        buf.write(("}" as [byte]))
    }
    return (buf, nil)
}

// ProgressUpdater is a function that is called upon every progress update of a resumable upload.
// This is the only part of a resumable upload (from googleapi) that is usable by the developer.
// The remaining usable pieces of resumable uploads is exposed in each auto-generated API.
export type ProgressUpdater = (current: int64, total: int64) -> unit

// MediaOption defines the interface for setting media options.
export interface MediaOption {
    private function set_options(o: &MediaOptions)
}

type ContentTypeOption = string

function (ct: ContentTypeOption).set_options(mutable o: &MediaOptions) {
    o.content_type = (ct as string)
    if o.content_type == "" {
        o.force_empty_content_type = true
    }
}

// ContentType returns a MediaOption which sets the Content-Type header for media uploads.
// If ctype is empty, the Content-Type header will be omitted.
export function content_type(ctype: string) -> MediaOption {
    return (ctype as ContentTypeOption)
}

type ChunkSizeOption = integer

function (cs: ChunkSizeOption).set_options(mutable o: &MediaOptions) {
    let mutable size = (cs as integer)
    if (size % MIN_UPLOAD_CHUNK_SIZE) != 0 {
        size += MIN_UPLOAD_CHUNK_SIZE - (size % MIN_UPLOAD_CHUNK_SIZE)
    }
    o.chunk_size = size
}

// ChunkSize returns a MediaOption which sets the chunk size for media uploads.
// size will be rounded up to the nearest multiple of 256K.
// Media which contains fewer than size bytes will be uploaded in a single request.
// Media which contains size bytes or more will be uploaded in separate chunks.
// If size is zero, media will be uploaded in a single request.
export function chunk_size(size: integer) -> MediaOption {
    return (size as ChunkSizeOption)
}

type ChunkRetryDeadlineOption = time::Duration

function (cd: ChunkRetryDeadlineOption).set_options(mutable o: &MediaOptions) {
    o.chunk_retry_deadline = (cd as time::Duration)
}

// ChunkRetryDeadline returns a MediaOption which sets a per-chunk retry
// deadline. If a single chunk has been attempting to upload for longer than
// this time and the request fails, it will no longer be retried, and the error
// will be returned to the caller.
// This is only applicable for files which are large enough to require
// a multi-chunk resumable upload.
// The default value is 32s.
// To set a deadline on the entire upload, use context timeout or cancellation.
export function chunk_retry_deadline(deadline: time::Duration) -> MediaOption {
    return (deadline as ChunkRetryDeadlineOption)
}

// MediaOptions stores options for customizing media upload.  It is not used by developers directly.
export struct MediaOptions {
    export content_type: string `json:"ContentType" xml:"ContentType,xdefault"`,
    export force_empty_content_type: boolean `json:"ForceEmptyContentType" xml:"ForceEmptyContentType,xdefault"`,
    export chunk_size: integer `json:"ChunkSize" xml:"ChunkSize,xdefault"`,
    export chunk_retry_deadline: time::Duration `json:"ChunkRetryDeadline" xml:"ChunkRetryDeadline,xdefault"`,
}

// ProcessMediaOptions stores options from opts in a MediaOptions.
// It is not used by developers directly.
export function process_media_options(opts: [MediaOption]) -> &MediaOptions {
    let mo = &MediaOptions { chunk_size: DEFAULT_UPLOAD_CHUNK_SIZE }
    for o in opts {
        o.set_options(mo)
    }
    return mo
}

// ResolveRelative resolves relatives such as "http://www.golang.org/" and
// "topics/myproject/mytopic" into a single string, such as
// "http://www.golang.org/topics/myproject/mytopic". It strips all parent
// references (e.g. ../..) as well as anything after the host
// (e.g. /bar/gaz gets stripped out of foo.com/bar/gaz).
//
// ResolveRelative panics if either basestr or relstr is not able to be parsed.
export function resolve_relative(basestr: string, mutable relstr: string) -> string {
    let (mutable u, mutable err) = url::parse(basestr)
    if err != nil {
        panic(fmt::sprintf("failed to parse %q", basestr))
    }
    let mutable after_colon_path = ""
    {
        let i = strings::index_rune(relstr, ':')
        if i > 0 {
            after_colon_path = relstr[i + 1..]
            relstr = relstr[..<i]
        }
    }
    let (rel, _tmp) = url::parse(relstr)
    err = _tmp
    if err != nil {
        panic(fmt::sprintf("failed to parse %q", relstr))
    }
    u = u.resolve_reference(rel)
    let mutable us = u.string()
    if after_colon_path != "" {
        us = fmt::sprintf("%s:%s", us, after_colon_path)
    }
    us = strings::replace(us, "%7B", "{", -1)
    us = strings::replace(us, "%7D", "}", -1)
    us = strings::replace(us, "%2A", "*", -1)
    return us
}

// Expand subsitutes any {encoded} strings in the URL passed in using
// the map supplied.
//
// This calls SetOpaque to avoid encoding of the parameters in the URL path.
export function expand(mutable u: &url::URL, expansions: {string: string}) {
    let (escaped, unescaped, err) = uritemplates::expand(u.path, expansions)
    if err == nil {
        u.path = unescaped
        u.raw_path = escaped
    }
}

// CloseBody is used to close res.Body.
// Prior to calling Close, it also tries to Read a small amount to see an EOF.
// Not seeing an EOF can prevent HTTP Transports from reusing connections.
export function close_body(res: &http::Response) {
    if (res == nil) or (res.body == nil) {
        return
    }
    let buf = ([byte])::with_length(1)
    {
        let mutable i = 0
        while i < 3 {
            let (_, err) = res.body.read(buf)
            if err != nil {
                break
            }
            i += 1
        }
    }
    res.body.close()
}

// VariantType returns the type name of the given variant.
// If the map doesn't contain the named key or the value is not a []interface{}, "" is returned.
// This is used to support "variant" APIs that can return one of a number of different types.
export function variant_type(t: {string: any}) -> string {
    let (s, _) = try_as<string>(t["type"])
    return s
}

// ConvertVariant uses the JSON encoder/decoder to fill in the struct 'dst' with the fields found in variant 'v'.
// This is used to support "variant" APIs that can return one of a number of different types.
// It reports whether the conversion was successful.
export function convert_variant(v: {string: any}, dst: any) -> boolean {
    let buf: bytes::Buffer = bytes::Buffer {}
    let err = json::new_encoder(&buf).encode(v)
    if err != nil {
        return false
    }
    return json::unmarshal(buf.bytes(), dst) == nil
}

// A Field names a field to be retrieved with a partial response.
// https://cloud.google.com/storage/docs/json_api/v1/how-tos/performance
//
// Partial responses can dramatically reduce the amount of data that must be sent to your application.
// In order to request partial responses, you can specify the full list of fields
// that your application needs by adding the Fields option to your request.
//
// Field strings use camelCase with leading lower-case characters to identify fields within the response.
//
// For example, if your response has a "NextPageToken" and a slice of "Items" with "Id" fields,
// you could request just those fields like this:
//
//	svc.Events.List().Fields("nextPageToken", "items/id").Do()
//
// or if you were also interested in each Item's "Updated" field, you can combine them like this:
//
//	svc.Events.List().Fields("nextPageToken", "items(id,updated)").Do()
//
// Another way to find field names is through the Google API explorer:
// https://developers.google.com/apis-explorer/#p/
export type Field = string

// CombineFields combines fields into a single string.
export function combine_fields(s: [Field]) -> string {
    let mutable r = ([string])::with_length(s.length())
    for (i, v) in s {
        r[i] = (v as string)
    }
    return strings::join(r, ",")
}

// A CallOption is an optional argument to an API call.
// It should be treated as an opaque value by users of Google APIs.
//
// A CallOption is something that configures an API call in a way that is
// not specific to that API; for instance, controlling the quota user for
// an API call is common across many APIs, and is thus a CallOption.
export interface CallOption {
    function get() -> (string, string)
}

// A MultiCallOption is an option argument to an API call and can be passed
// anywhere a CallOption is accepted. It additionally supports returning a slice
// of values for a given key.
export interface MultiCallOption extends CallOption {
    function get_multi() -> (string, [string])
}

// QuotaUser returns a CallOption that will set the quota user for a call.
// The quota user can be used by server-side applications to control accounting.
// It can be an arbitrary string up to 40 characters, and will override UserIP
// if both are provided.
export function quota_user(u: string) -> CallOption {
    return (u as QuotaUser)
}

type QuotaUser = string

export function (q: QuotaUser).get() -> (string, string) {
    return ("quotaUser", (q as string))
}

// UserIP returns a CallOption that will set the "userIp" parameter of a call.
// This should be the IP address of the originating request.
export function user_ip(ip: string) -> CallOption {
    return (ip as UserIP)
}

type UserIP = string

export function (i: UserIP).get() -> (string, string) {
    return ("userIp", (i as string))
}

// Trace returns a CallOption that enables diagnostic tracing for a call.
// traceToken is an ID supplied by Google support.
export function trace(trace_token: string) -> CallOption {
    return (trace_token as TraceTok)
}

type TraceTok = string

export function (t: TraceTok).get() -> (string, string) {
    return ("trace", "token:" + (t as string))
}

struct QueryParameter {
    key: string,
    values: [string],
}

// QueryParameter allows setting the value(s) of an arbitrary key.
export function query_parameter(key: string, values: [string]...) -> CallOption {
    return QueryParameter { key: key, values: ([string])::with_length(0).extend(values) }
}

// Get will never actually be called -- GetMulti will.
export function (q: QueryParameter).get() -> (string, string) {
    return ("", "")
}

// GetMulti returns the key and values values associated to that key.
export function (q: QueryParameter).get_multi() -> (string, [string]) {
    return (q.key, q.values)
}
