// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module gensupport

import bytes
import io
import "google.golang.org/api/googleapi"

// MediaBuffer buffers data from an io.Reader to support uploading media in
// retryable chunks. It should be created with NewMediaBuffer.
export struct MediaBuffer {
    media: io::Reader,
    chunk_field: [byte],
    err: Error,
    off: int64,
}

// NewMediaBuffer initializes a MediaBuffer.
export function new_media_buffer(media: io::Reader, chunk_size: integer) -> &MediaBuffer {
    return &MediaBuffer { media: media, chunk_field: ([byte])::with_capacity(chunk_size) }
}

// Chunk returns the current buffered chunk, the offset in the underlying media
// from which the chunk is drawn, and the size of the chunk.
// Successive calls to Chunk return the same chunk between calls to Next.
export function (mutable mb: &MediaBuffer).chunk() -> (io::Reader, int64, integer, Error) {
    if (mb.err == nil) and (mb.chunk_field.length() == 0) {
        mb.err = mb.load_chunk()
    }
    return (bytes::new_reader(mb.chunk_field), mb.off, mb.chunk_field.length(), mb.err)
}

// loadChunk will read from media into chunk, up to the capacity of chunk.
function (mutable mb: &MediaBuffer).load_chunk() -> Error {
    let buf_size = mb.chunk_field.capacity()
    mb.chunk_field = mb.chunk_field[..<buf_size]
    let mutable read = 0
    let mutable err: Error = nil
    while (err == nil) and (read < buf_size) {
        let mutable n: integer = 0
        (n, err) = mb.media.read(mb.chunk_field[read..])
        read += n
    }
    mb.chunk_field = mb.chunk_field[..<read]
    return err
}

// Next advances to the next chunk, which will be returned by the next call to Chunk.
// Calls to Next without a corresponding prior call to Chunk will have no effect.
export function (mutable mb: &MediaBuffer).next() {
    mb.off += (mb.chunk_field.length() as int64)
    mb.chunk_field = mb.chunk_field[0..<0]
}

struct ReaderTyper {
    export io::Reader,
    export googleapi::ContentTyper,
}

// ReaderAtToReader adapts a ReaderAt to be used as a Reader.
// If ra implements googleapi.ContentTyper, then the returned reader
// will also implement googleapi.ContentTyper, delegating to ra.
export function reader_at_to_reader(ra: io::ReaderAt, size: int64) -> io::Reader {
    let r = io::new_section_reader(ra, 0, size)
    {
        let (typer, ok) = try_as<googleapi::ContentTyper>(ra)
        if ok {
            return ReaderTyper { Reader: r, ContentTyper: typer }
        }
    }
    return r
}
