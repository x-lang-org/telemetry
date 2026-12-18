// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module gensupport

import bytes
import fmt
import io
import mime
import mime.multipart
import net.http
import net.textproto
import strings
import sync
import time
import "github.com/googleapis/gax-go/v2" as gax
import "google.golang.org/api/googleapi"

struct TypeReader {
    export io::Reader,
    typ: string,
}

// multipartReader combines the contents of multiple readers to create a multipart/related HTTP body.
// Close must be called if reads from the multipartReader are abandoned before reaching EOF.
struct MultipartReader {
    pr: &io::PipeReader,
    ctype: string,
    mu: sync::Mutex,
    pipe_open: boolean,
}

// boundary optionally specifies the MIME boundary
function new_multipart_reader(parts: [TypeReader], boundary: string) -> &MultipartReader {
    let mutable mp = &MultipartReader { pipe_open: true }
    let mutable pw: &io::PipeWriter = nil
    (mp.pr, pw) = io::pipe()
    let mpw = multipart::new_writer(pw)
    if boundary != "" {
        mpw.set_boundary(boundary)
    }
    mp.ctype = "multipart/related; boundary=" + mpw.boundary()
    concurrently { function() {
        for part in parts {
            let (w, mutable err) = mpw.create_part(type_header(part.typ))
            if err != nil {
                mpw.close()
                pw.close_with_error(fmt::errorf("googleapi: CreatePart failed: %v", err))
                return
            }
            (_, err) = io::copy(w, part.Reader)
            if err != nil {
                mpw.close()
                pw.close_with_error(fmt::errorf("googleapi: Copy failed: %v", err))
                return
            }
        }
        mpw.close()
        pw.close()
    }() }
    return mp
}

export function (mp: &MultipartReader).read(data: [byte]) -> (integer, Error) {
    return mp.pr.read(data)
}

export function (mutable mp: &MultipartReader).close() -> Error {
    mp.mu.lock()
    if not mp.pipe_open {
        mp.mu.unlock()
        return nil
    }
    mp.pipe_open = false
    mp.mu.unlock()
    return mp.pr.close()
}

// CombineBodyMedia combines a json body with media content to create a multipart/related HTTP body.
// It returns a ReadCloser containing the combined body, and the overall "multipart/related" content type, with random boundary.
//
// The caller must call Close on the returned ReadCloser if reads are abandoned before reaching EOF.
export function combine_body_media(body: io::Reader, body_content_type: string, media: io::Reader, media_content_type: string) -> (io::ReadCloser, string) {
    return combine_body_media_1(body, body_content_type, media, media_content_type, "")
}

// combineBodyMedia is CombineBodyMedia but with an optional mimeBoundary field.
function combine_body_media_1(body: io::Reader, body_content_type: string, media: io::Reader, media_content_type: string, mime_boundary: string) -> (io::ReadCloser, string) {
    let mp = new_multipart_reader(([TypeReader]) { TypeReader { Reader: body, typ: body_content_type }, TypeReader { Reader: media, typ: media_content_type } }, mime_boundary)
    return (mp, mp.ctype)
}

function type_header(content_type: string) -> textproto::MIMEHeader {
    let h = textproto::MIMEHeader::new()
    if content_type != "" {
        h.set("Content-Type", content_type)
    }
    return h
}

// PrepareUpload determines whether the data in the supplied reader should be
// uploaded in a single request, or in sequential chunks.
// chunkSize is the size of the chunk that media should be split into.
//
// If chunkSize is zero, media is returned as the first value, and the other
// two return values are nil, true.
//
// Otherwise, a MediaBuffer is returned, along with a bool indicating whether the
// contents of media fit in a single chunk.
//
// After PrepareUpload has been called, media should no longer be used: the
// media content should be accessed via one of the return values.
export function prepare_upload(media: io::Reader, chunk_size: integer) -> (io::Reader, &MediaBuffer, boolean) {
    let mutable mb: &MediaBuffer = nil
    _ = mb
    if chunk_size == 0 {
        return (media, nil, true)
    }
    mb = new_media_buffer(media, chunk_size)
    let (_, _, _, err) = mb.chunk()
    return (nil, mb, err == io::eof)
}

// MediaInfo holds information for media uploads. It is intended for use by generated
// code only.
export struct MediaInfo {
    media: io::Reader,
    buffer: &MediaBuffer,
    single_chunk: boolean,
    m_type: string,
    size: int64,
    progress_updater: googleapi::ProgressUpdater,
    chunk_retry_deadline: time::Duration,
}

// NewInfoFromMedia should be invoked from the Media method of a call. It returns a
// MediaInfo populated with chunk size and content type, and a reader or MediaBuffer
// if needed.
export function new_info_from_media(mutable r: io::Reader, options: [googleapi::MediaOption]) -> &MediaInfo {
    let mutable mi = &MediaInfo {}
    let opts = googleapi::process_media_options(options)
    if not opts.force_empty_content_type {
        mi.m_type = opts.content_type
        if mi.m_type == "" {
            (r, mi.m_type) = gax::determine_content_type(r)
        }
    }
    mi.chunk_retry_deadline = opts.chunk_retry_deadline
    (mi.media, mi.buffer, mi.single_chunk) = prepare_upload(r, opts.chunk_size)
    return mi
}

// NewInfoFromResumableMedia should be invoked from the ResumableMedia method of a
// call. It returns a MediaInfo using the given reader, size and media type.
export function new_info_from_resumable_media(r: io::ReaderAt, size: int64, media_type: string) -> &MediaInfo {
    let mutable rdr = reader_at_to_reader(r, size)
    let mutable m_type = media_type
    if m_type == "" {
        (rdr, m_type) = gax::determine_content_type(rdr)
    }
    return &MediaInfo { size: size, m_type: m_type, buffer: new_media_buffer(rdr, googleapi::DEFAULT_UPLOAD_CHUNK_SIZE), media: nil, single_chunk: false }
}

// SetProgressUpdater sets the progress updater for the media info.
export function (mutable mi: &MediaInfo).set_progress_updater(pu: googleapi::ProgressUpdater) {
    if mi != nil {
        mi.progress_updater = pu
    }
}

// UploadType determines the type of upload: a single request, or a resumable
// series of requests.
export function (mi: &MediaInfo).upload_type() -> string {
    if mi.single_chunk {
        return "multipart"
    }
    return "resumable"
}

// UploadRequest sets up an HTTP request for media upload. It adds headers
// as necessary, and returns a replacement for the body and a function for http.Request.GetBody.
export function (mi: &MediaInfo).upload_request(req_headers: http::Header, mutable body: io::Reader) -> (io::Reader, () -> (io::ReadCloser, Error), () -> unit) {
    let mutable get_body: () -> (io::ReadCloser, Error) = nil
    _ = get_body
    let mutable cleanup: () -> unit = nil
    _ = cleanup
    cleanup = function() {
    }
    if mi == nil {
        return (body, nil, cleanup)
    }
    let mutable media: io::Reader = nil
    if mi.media != nil {
        media = mi.media
    } else if mi.single_chunk {
        (media, _, _, _) = mi.buffer.chunk()
    }
    let mutable to_cleanup = ([io::Closer])::with_length(0)
    if media != nil {
        let fb = reader_func(body)
        let fm = reader_func(media)
        let (combined, ctype) = combine_body_media(body, "application/json", media, mi.m_type)
        to_cleanup = to_cleanup.appending(combined)
        if (fb != nil) and (fm != nil) {
            get_body = function() -> (io::ReadCloser, Error) {
                let rb = io::nop_closer(fb())
                let rm = io::nop_closer(fm())
                let mutable mime_boundary: string = ""
                {
                    let (_, params, err) = mime::parse_media_type(ctype)
                    if err == nil {
                        mime_boundary = params["boundary"]
                    }
                }
                let (r, _) = combine_body_media_1(rb, "application/json", rm, mi.m_type, mime_boundary)
                to_cleanup = to_cleanup.appending(r)
                return (r, nil)
            }
        }
        req_headers.set("Content-Type", ctype)
        body = combined
    }
    if (mi.buffer != nil) and (mi.m_type != "") and not mi.single_chunk {
        let fb_1 = reader_func(body)
        if fb_1 != nil {
            get_body = function() -> (io::ReadCloser, Error) {
                let rb_1 = io::nop_closer(fb_1())
                to_cleanup = to_cleanup.appending(rb_1)
                return (rb_1, nil)
            }
        }
        req_headers.set("X-Upload-Content-Type", mi.m_type)
    }
    cleanup = function() {
        for closer in to_cleanup {
            _ = closer.close()
        }
    }
    return (body, get_body, cleanup)
}

// readerFunc returns a function that always returns an io.Reader that has the same
// contents as r, provided that can be done without consuming r. Otherwise, it
// returns nil.
// See http.NewRequest (in net/http/request.go).
function reader_func(r: io::Reader) -> () -> io::Reader {
    when r is {
        &bytes::Buffer as r_1 => {
            let buf = r_1.bytes()
            return function() -> io::Reader {
                return bytes::new_reader(buf)
            }
        }
        &bytes::Reader as r_1 => {
            let snapshot = *r_1
            return function() -> io::Reader {
                let r_2 = snapshot
                return &r_2
            }
        }
        &strings::Reader as r_1 => {
            let snapshot_1 = *r_1
            return function() -> io::Reader {
                let r_3 = snapshot_1
                return &r_3
            }
        }
        _ => {
            return nil
        }
    }
}

// ResumableUpload returns an appropriately configured ResumableUpload value if the
// upload is resumable, or nil otherwise.
export function (mi: &MediaInfo).resumable_upload(loc_uri: string) -> &ResumableUpload {
    if (mi == nil) or mi.single_chunk {
        return nil
    }
    return &ResumableUpload { uri: loc_uri, media: mi.buffer, media_type: mi.m_type, callback: function(curr: int64) {
        if mi.progress_updater != nil {
            mi.progress_updater(curr, mi.size)
        }
    }, chunk_retry_deadline: mi.chunk_retry_deadline }
}

// SetGetBody sets the GetBody field of req to f. This was once needed
// to gracefully support Go 1.7 and earlier which didn't have that
// field.
//
// Deprecated: the code generator no longer uses this as of
// 2019-02-19. Nothing else should be calling this anyway, but we
// won't delete this immediately; it will be deleted in as early as 6
// months.
export function set_get_body(mutable req: &http::Request, f: () -> (io::ReadCloser, Error)) {
    req.get_body = f
}
