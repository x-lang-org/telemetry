// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module counter

import bytes
import fmt
import strings
import unsafe
import "golang.org/x/telemetry/internal/mmap"

export struct File {
    export meta: {string: string} `json:"Meta" xml:"Meta,xdefault"`,
    export count: {string: uint64} `json:"Count" xml:"Count,xdefault"`,
}

export function parse(filename: string, data: [byte]) -> (&File, Error) {
    if not bytes::has_prefix(data, (HDR_PREFIX as [byte])) or (data.length() < PAGE_SIZE) {
        if data.length() < PAGE_SIZE {
            return (nil, fmt::errorf("%s: file too short (%d<%d)", filename, data.length(), PAGE_SIZE))
        }
        return (nil, fmt::errorf("%s: wrong hdr (not %q)", filename, HDR_PREFIX))
    }
    let corrupt = function() -> (&File, Error) {
        return (nil, fmt::errorf("%s: corrupt counter file", filename))
    }
    let mutable f = &File { meta: ({string: string})::new(), count: ({string: uint64})::new() }
    let np = round(HDR_PREFIX.length(), 4)
    let hdr_len = *(((&data[np]) as unsafe::Pointer) as (&uint32))
    if hdr_len > PAGE_SIZE {
        return corrupt()
    }
    let mutable meta = data[np + 4..<hdr_len]
    {
        let mutable i = bytes::index_byte(meta, 0)
        if i >= 0 {
            meta = meta[..<i]
        }
    }
    let m = &MappedFile { meta: (meta as string), hdr_len: hdr_len, mapping: &mmap::Data { data: data } }
    let lines = strings::split(m.meta, "\n")
    for line in lines {
        if line == "" {
            continue
        }
        let (k, v, ok) = strings::cut(line, ": ")
        if not ok {
            return corrupt()
        }
        f.meta[k] = v
    }
    {
        let mutable i_1 = (0 as uint32)
        while i_1 < NUM_HASH {
            let head_off = hdr_len + HASH_OFF + (i_1 * 4)
            let head = m.load32(head_off)
            let mutable off = head
            while off != 0 {
                let (ename, next, v_1, ok_1) = m.entry_at(off)
                if not ok_1 {
                    return corrupt()
                }
                {
                    let (_, ok_2) = f.count[(ename as string)]
                    if ok_2 {
                        return corrupt()
                    }
                }
                let ctr_name = decode_stack((ename as string))
                f.count[ctr_name] = v_1.load()
                off = next
            }
            i_1 += 1
        }
    }
    return (f, nil)
}
