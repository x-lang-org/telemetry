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
import fmt
import hash.crc32
import io
import io.ioutil
import net.http
import strings
import time
import "cloud.google.com/go/internal/trace"

let crc32c_table = crc32::make_table(crc32::CASTAGNOLI)

// ReaderObjectAttrs are attributes about the object being read. These are populated
// during the New call. This struct only holds a subset of object attributes: to
// get the full set of attributes, use ObjectHandle.Attrs.
//
// Each field is read-only.
export struct ReaderObjectAttrs {
    export size: int64 `json:"Size" xml:"Size,xdefault"`,
    export start_offset: int64 `json:"StartOffset" xml:"StartOffset,xdefault"`,
    export content_type: string `json:"ContentType" xml:"ContentType,xdefault"`,
    export content_encoding: string `json:"ContentEncoding" xml:"ContentEncoding,xdefault"`,
    export cache_control: string `json:"CacheControl" xml:"CacheControl,xdefault"`,
    export last_modified: time::Time `json:"LastModified" xml:"LastModified,xdefault"`,
    export generation: int64 `json:"Generation" xml:"Generation,xdefault"`,
    export metageneration: int64 `json:"Metageneration" xml:"Metageneration,xdefault"`,
}

// NewReader creates a new Reader to read the contents of the
// object.
// ErrObjectNotExist will be returned if the object is not found.
//
// The caller must call Close on the returned Reader when done reading.
export function (o: &ObjectHandle).new_reader(ctx: context::Context) -> (&Reader, Error) {
    return o.new_range_reader(ctx, 0, -1)
}

// NewRangeReader reads part of an object, reading at most length bytes
// starting at the given offset. If length is negative, the object is read
// until the end. If offset is negative, the object is read abs(offset) bytes
// from the end, and length must also be negative to indicate all remaining
// bytes will be read.
//
// If the object's metadata property "Content-Encoding" is set to "gzip" or satisfies
// decompressive transcoding per https://cloud.google.com/storage/docs/transcoding
// that file will be served back whole, regardless of the requested range as
// Google Cloud Storage dictates.
export function (o: &ObjectHandle).new_range_reader(mutable ctx: context::Context, offset: int64, length: int64) -> (&Reader, Error) {
    let mutable r: &Reader = nil
    let mutable err: Error = nil
    function() {
        ctx = trace::start_span(ctx, "cloud.google.com/go/storage.Object.NewRangeReader")
        defer function() {
            trace::end_span(ctx, err)
        }()
        {
            let mutable err_1 = o.validate()
            if err_1 != nil {
                (r, err) = (nil, err_1)
                return
            }
        }
        if (offset < 0) and (length >= 0) {
            (r, err) = (nil, fmt::errorf("storage: invalid offset %d < 0 requires negative length", offset))
            return
        }
        if o.conds != nil {
            {
                let mutable err_2 = o.conds.validate("NewRangeReader")
                if err_2 != nil {
                    (r, err) = (nil, err_2)
                    return
                }
            }
        }
        let opts = make_storage_opts(true, o.retry, o.user_project)
        let params = &NewRangeReaderParams { bucket: o.bucket, object: o.object, gen: o.gen, offset: offset, length: length, encryption_key: o.encryption_key, conds: o.conds, read_compressed: o.read_compressed_field }
        (r, err) = o.c.tc.new_range_reader(ctx, params, opts...)
        (r, err) = (r, err)
        return
    }()
    return (r, err)
}

// decompressiveTranscoding returns true if the request was served decompressed
// and different than its original storage form. This happens when the "Content-Encoding"
// header is "gzip".
// See:
//   - https://cloud.google.com/storage/docs/transcoding#transcoding_and_gzip
//   - https://github.com/googleapis/google-cloud-go/issues/1800
function decompressive_transcoding(res: &http::Response) -> boolean {
    return (res.header.get("Content-Encoding") == "gzip") or (res.header.get("X-Goog-Stored-Content-Encoding") == "gzip")
}

function uncompressed_by_server(res: &http::Response) -> boolean {
    return (res.header.get("X-Goog-Stored-Content-Encoding") == "gzip") and (res.header.get("Content-Encoding") != "gzip")
}

// parseCRC32c parses the crc32c hash from the X-Goog-Hash header.
// It can parse headers in the form [crc32c=xxx md5=xxx] (XML responses) or the
// form [crc32c=xxx,md5=xxx] (JSON responses). The md5 hash is ignored.
function parse_crc32c(res: &http::Response) -> (uint32, boolean) {
    const PREFIX = "crc32c="
    for spec in res.header["X-Goog-Hash"] {
        let values = strings::split(spec, ",")
        for v in values {
            if strings::has_prefix(v, PREFIX) {
                let (c, err) = decode_uint32(v[PREFIX.length()..])
                if err == nil {
                    return (c, true)
                }
            }
        }
    }
    return (0, false)
}

// setConditionsHeaders sets precondition request headers for downloads
// using the XML API. It assumes that the conditions have been validated.
function set_conditions_headers(headers: http::Header, conds: &Conditions) -> Error {
    if conds == nil {
        return nil
    }
    if conds.metageneration_match != 0 {
        headers.set("x-goog-if-metageneration-match", fmt::sprint(conds.metageneration_match))
    }
    when {
        (conds.generation_match != 0) => {
            headers.set("x-goog-if-generation-match", fmt::sprint(conds.generation_match))
        }
        conds.does_not_exist => {
            headers.set("x-goog-if-generation-match", "0")
        }
    }
    return nil
}

// Wrap a request to look similar to an apiary library request, in order to
// be used by run().
struct ReaderRequestWrapper {
    req: &http::Request,
}

export function (w: &ReaderRequestWrapper).header() -> http::Header {
    return w.req.header
}

let empty_body = ioutil::nop_closer(strings::new_reader(""))

// Reader reads a Cloud Storage object.
// It implements io.Reader.
//
// Typically, a Reader computes the CRC of the downloaded content and compares it to
// the stored CRC, returning an error from Read if there is a mismatch. This integrity check
// is skipped if transcoding occurs. See https://cloud.google.com/storage/docs/transcoding.
export struct Reader {
    export attrs: ReaderObjectAttrs `json:"Attrs" xml:"Attrs,xdefault"`,
    seen: int64,
    remain_field: int64,
    size_field: int64,
    check_crc: boolean,
    want_crc: uint32,
    got_crc: uint32,
    reader: io::ReadCloser,
}

// Close closes the Reader. It must be called when done reading.
export function (r: &Reader).close() -> Error {
    return r.reader.close()
}

export function (mutable r: &Reader).read(p: [byte]) -> (integer, Error) {
    let (n, err) = r.reader.read(p)
    if r.remain_field != -1 {
        r.remain_field -= (n as int64)
    }
    if r.check_crc {
        r.got_crc = crc32::update(r.got_crc, crc32c_table, p[..<n])
        if err == io::eof {
            if r.got_crc != r.want_crc {
                return (n, fmt::errorf("storage: bad CRC on read: got %d, want %d", r.got_crc, r.want_crc))
            }
        }
    }
    return (n, err)
}

// Size returns the size of the object in bytes.
// The returned value is always the same and is not affected by
// calls to Read or Close.
//
// Deprecated: use Reader.Attrs.Size.
export function (r: &Reader).size() -> int64 {
    return r.attrs.size
}

// Remain returns the number of bytes left to read, or -1 if unknown.
export function (r: &Reader).remain() -> int64 {
    return r.remain_field
}

// ContentType returns the content type of the object.
//
// Deprecated: use Reader.Attrs.ContentType.
export function (r: &Reader).content_type() -> string {
    return r.attrs.content_type
}

// ContentEncoding returns the content encoding of the object.
//
// Deprecated: use Reader.Attrs.ContentEncoding.
export function (r: &Reader).content_encoding() -> string {
    return r.attrs.content_encoding
}

// CacheControl returns the cache control of the object.
//
// Deprecated: use Reader.Attrs.CacheControl.
export function (r: &Reader).cache_control() -> string {
    return r.attrs.cache_control
}

// LastModified returns the value of the Last-Modified header.
//
// Deprecated: use Reader.Attrs.LastModified.
export function (r: &Reader).last_modified() -> (time::Time, Error) {
    return (r.attrs.last_modified, nil)
}
