// Copyright 2022, Google Inc.
// All rights reserved.
//
// Redistribution and use in source and binary forms, with or without
// modification, are permitted provided that the following conditions are
// met:
//
//     * Redistributions of source code must retain the above copyright
// notice, this list of conditions and the following disclaimer.
//     * Redistributions in binary form must reproduce the above
// copyright notice, this list of conditions and the following disclaimer
// in the documentation and/or other materials provided with the
// distribution.
//     * Neither the name of Google Inc. nor the names of its
// contributors may be used to endorse or promote products derived from
// this software without specific prior written permission.
//
// THIS SOFTWARE IS PROVIDED BY THE COPYRIGHT HOLDERS AND CONTRIBUTORS
// "AS IS" AND ANY EXPRESS OR IMPLIED WARRANTIES, INCLUDING, BUT NOT
// LIMITED TO, THE IMPLIED WARRANTIES OF MERCHANTABILITY AND FITNESS FOR
// A PARTICULAR PURPOSE ARE DISCLAIMED. IN NO EVENT SHALL THE COPYRIGHT
// OWNER OR CONTRIBUTORS BE LIABLE FOR ANY DIRECT, INDIRECT, INCIDENTAL,
// SPECIAL, EXEMPLARY, OR CONSEQUENTIAL DAMAGES (INCLUDING, BUT NOT
// LIMITED TO, PROCUREMENT OF SUBSTITUTE GOODS OR SERVICES; LOSS OF USE,
// DATA, OR PROFITS; OR BUSINESS INTERRUPTION) HOWEVER CAUSED AND ON ANY
// THEORY OF LIABILITY, WHETHER IN CONTRACT, STRICT LIABILITY, OR TORT
// (INCLUDING NEGLIGENCE OR OTHERWISE) ARISING IN ANY WAY OUT OF THE USE
// OF THIS SOFTWARE, EVEN IF ADVISED OF THE POSSIBILITY OF SUCH DAMAGE.

module gax

import io
import io.ioutil
import net.http

const SNIFF_BUFF_SIZE = 512

function new_content_sniffer(r: io::Reader) -> &ContentSniffer {
    return &ContentSniffer { r: r }
}

// contentSniffer wraps a Reader, and reports the content type determined by sniffing up to 512 bytes from the Reader.
struct ContentSniffer {
    r: io::Reader,
    start: [byte],
    err: Error,
    ctype: string,
    sniffed: boolean,
}

export function (mutable cs: &ContentSniffer).read(p: [byte]) -> (integer, Error) {
    (_, _) = cs.content_type()
    if cs.start.length() > 0 {
        let n_1 = p.copy_from(cs.start)
        cs.start = cs.start[n_1..]
        return (n_1, nil)
    }
    if cs.err != nil {
        return (0, cs.err)
    }
    return cs.r.read(p)
}

// ContentType returns the sniffed content type, and whether the content type was successfully sniffed.
export function (mutable cs: &ContentSniffer).content_type() -> (string, boolean) {
    if cs.sniffed {
        return (cs.ctype, cs.ctype != "")
    }
    cs.sniffed = true
    (cs.start, cs.err) = ioutil::read_all(io::limit_reader(cs.r, SNIFF_BUFF_SIZE))
    if cs.err != nil {
        return ("", false)
    }
    cs.ctype = http::detect_content_type(cs.start)
    return (cs.ctype, true)
}

// DetermineContentType determines the content type of the supplied reader.
// The content of media will be sniffed to determine the content type.
// After calling DetectContentType the caller must not perform further reads on
// media, but rather read from the Reader that is returned.
export function determine_content_type(media: io::Reader) -> (io::Reader, string) {
    {
        let (typer, ok) = try_as<interface { function content_type() -> string }>(media)
        if ok {
            return (media, typer.content_type())
        }
    }
    let sniffer = new_content_sniffer(media)
    {
        let (ctype, ok_1) = sniffer.content_type()
        if ok_1 {
            return (sniffer, ctype)
        }
    }
    return (sniffer, "")
}
