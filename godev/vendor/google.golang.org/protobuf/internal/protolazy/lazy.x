// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Package protolazy contains internal data structures for lazy message decoding.

module protolazy

import fmt
import sort
import "google.golang.org/protobuf/encoding/protowire"
import "google.golang.org/protobuf/runtime/protoiface" as piface

// IndexEntry is the structure for an index of the fields in a message of a
// proto (not descending to sub-messages)
export struct IndexEntry {
    export field_num: uint32 `json:"FieldNum" xml:"FieldNum,xdefault"`,
    export start: uint32 `json:"Start" xml:"Start,xdefault"`,
    export end: uint32 `json:"End" xml:"End,xdefault"`,
    export multiple_contiguous: boolean `json:"MultipleContiguous" xml:"MultipleContiguous,xdefault"`,
}

// XXX_lazyUnmarshalInfo has information about a particular lazily decoded message
//
// Deprecated: Do not use. This will be deleted in the near future.
export struct XXX_lazyUnmarshalInfo {
    index: &[IndexEntry],
    export protobuf: [byte] `json:"Protobuf" xml:"Protobuf,xdefault"`,
    unmarshal_flags_field: piface::UnmarshalInputFlags,
}

// Buffer returns the lazy unmarshal buffer.
//
// Deprecated: Do not use. This will be deleted in the near future.
export function (lazy: &XXX_lazyUnmarshalInfo).buffer() -> [byte] {
    return lazy.protobuf
}

// SetBuffer sets the lazy unmarshal buffer.
//
// Deprecated: Do not use. This will be deleted in the near future.
export function (mutable lazy: &XXX_lazyUnmarshalInfo).set_buffer(b: [byte]) {
    lazy.protobuf = b
}

// SetUnmarshalFlags is called to set a copy of the original unmarshalInputFlags.
// The flags should reflect how Unmarshal was called.
export function (mutable lazy: &XXX_lazyUnmarshalInfo).set_unmarshal_flags(f: piface::UnmarshalInputFlags) {
    lazy.unmarshal_flags_field = f
}

// UnmarshalFlags returns the original unmarshalInputFlags.
export function (lazy: &XXX_lazyUnmarshalInfo).unmarshal_flags() -> piface::UnmarshalInputFlags {
    return lazy.unmarshal_flags_field
}

// AllowedPartial returns true if the user originally unmarshalled this message with
// AllowPartial set to true
export function (lazy: &XXX_lazyUnmarshalInfo).allowed_partial() -> boolean {
    return (lazy.unmarshal_flags_field & piface::UNMARSHAL_CHECK_REQUIRED) == 0
}

function proto_field_number(tag: uint32) -> uint32 {
    return tag >> 3
}

// buildIndex builds an index of the specified protobuf, return the index
// array and an error.
function build_index(buf: [byte]) -> ([IndexEntry], Error) {
    let mutable index = ([IndexEntry])::with_capacity(16)
    let mutable last_proto_field_num: uint32 = 0
    let mutable out_of_order: boolean = false
    let mutable r: BufferReader = new_buffer_reader(buf)
    while not r.done() {
        let mutable tag: uint32 = 0
        let mutable err: Error = nil
        let cur_pos = r.pos
        {
            let mutable i = r.pos
            let buf_1 = r.buf
            if i >= buf_1.length() {
                return (nil, err_out_of_bounds)
            } else if buf_1[i] < 0x80 {
                r.pos += 1
                tag = (buf_1[i] as uint32)
            } else if r.remaining() < 5 {
                let mutable v: uint64 = 0
                (v, err) = r.decode_varint_slow()
                tag = (v as uint32)
            } else {
                let mutable v_1: uint32 = 0
                tag = (buf_1[i] as uint32) & 127
                i += 1
                v_1 = (buf_1[i] as uint32)
                i += 1
                tag |= (v_1 & 127) << 7
                if v_1 < 128 {
                    jump 'done
                }
                v_1 = (buf_1[i] as uint32)
                i += 1
                tag |= (v_1 & 127) << 14
                if v_1 < 128 {
                    jump 'done
                }
                v_1 = (buf_1[i] as uint32)
                i += 1
                tag |= (v_1 & 127) << 21
                if v_1 < 128 {
                    jump 'done
                }
                v_1 = (buf_1[i] as uint32)
                i += 1
                tag |= (v_1 & 127) << 28
                if v_1 < 128 {
                    jump 'done
                }
                return (nil, err_out_of_bounds)
                label 'done:
                r.pos = i
            }
        }
        let field_num = proto_field_number(tag)
        if field_num < last_proto_field_num {
            out_of_order = true
        }
        let wire_type = tag & 0x7
        when (wire_type as protowire::Type) is {
            protowire::VARINT_TYPE => {
                let mutable i_1 = r.pos
                if (r.buf.length() - i_1) < 10 {
                    (_, err) = r.decode_varint_slow()
                    jump 'out2
                }
                if r.buf[i_1] < 0x80 {
                    jump 'out
                }
                i_1 += 1
                if r.buf[i_1] < 0x80 {
                    jump 'out
                }
                i_1 += 1
                if r.buf[i_1] < 0x80 {
                    jump 'out
                }
                i_1 += 1
                if r.buf[i_1] < 0x80 {
                    jump 'out
                }
                i_1 += 1
                if r.buf[i_1] < 0x80 {
                    jump 'out
                }
                i_1 += 1
                if r.buf[i_1] < 0x80 {
                    jump 'out
                }
                i_1 += 1
                if r.buf[i_1] < 0x80 {
                    jump 'out
                }
                i_1 += 1
                if r.buf[i_1] < 0x80 {
                    jump 'out
                }
                i_1 += 1
                if r.buf[i_1] < 0x80 {
                    jump 'out
                }
                i_1 += 1
                if r.buf[i_1] < 0x80 {
                    jump 'out
                }
                return (nil, err_overflow)
                label 'out:
                r.pos = i_1 + 1
            }
            protowire::FIXED64_TYPE => {
                err = r.skip_fixed64()
            }
            protowire::BYTES_TYPE => {
                let mutable n: uint32 = 0
                (n, err) = r.decode_varint32()
                if err == nil {
                    err = r.skip((n as integer))
                }
            }
            protowire::START_GROUP_TYPE => {
                err = r.skip_group(tag)
            }
            protowire::FIXED32_TYPE => {
                err = r.skip_fixed32()
            }
            _ => {
                err = fmt::errorf("Unexpected wire type (%d)", wire_type)
            }
        }
        label 'out2:
        if err != nil {
            return (nil, err)
        }
        if field_num != last_proto_field_num {
            index = index.appending(IndexEntry { field_num: field_num, start: (cur_pos as uint32), end: (r.pos as uint32) })
        } else {
            index[index.length() - 1].end = (r.pos as uint32)
            index[index.length() - 1].multiple_contiguous = true
        }
        last_proto_field_num = field_num
    }
    if out_of_order {
        sort::slice(index, function(i_2: integer, j: integer) -> boolean {
            return (index[i_2].field_num < index[j].field_num) or ((index[i_2].field_num == index[j].field_num) and (index[i_2].start < index[j].start))
        })
    }
    return (index, nil)
}

export function (lazy: &XXX_lazyUnmarshalInfo).size_field(num: uint32) -> integer {
    let mutable size: integer = 0
    _ = size
    let (start, end, found, _, multiple_entries) = lazy.find_field_in_proto(num)
    if multiple_entries != nil {
        for entry in multiple_entries {
            size += ((entry.end - entry.start) as integer)
        }
        return size
    }
    if not found {
        return 0
    }
    return ((end - start) as integer)
}

export function (lazy: &XXX_lazyUnmarshalInfo).append_field(mutable b: [byte], num: uint32) -> ([byte], boolean) {
    let (start, end, found, _, multiple_entries) = lazy.find_field_in_proto(num)
    if multiple_entries != nil {
        for entry in multiple_entries {
            b = b.extend(lazy.protobuf[entry.start..<entry.end])
        }
        return (b, true)
    }
    if not found {
        return (nil, false)
    }
    b = b.extend(lazy.protobuf[start..<end])
    return (b, true)
}

export function (lazy: &XXX_lazyUnmarshalInfo).set_index(index: [IndexEntry]) {
    atomic_store_index(&lazy.index, &index)
}

// FindFieldInProto looks for field fieldNum in lazyUnmarshalInfo information
// (including protobuf), returns startOffset/endOffset/found.
export function (lazy: &XXX_lazyUnmarshalInfo).find_field_in_proto(field_num: uint32) -> (uint32, uint32, boolean, boolean, [IndexEntry]) {
    if lazy.protobuf == nil {
        return (0, 0, false, false, nil)
    }
    let mutable index = atomic_load_index(&lazy.index)
    if index == nil {
        let (r, err) = build_index(lazy.protobuf)
        if err != nil {
            panic(fmt::sprintf("findFieldInfo: error building index when looking for field %d: %v", field_num, err))
        }
        index = &r
        atomic_store_index(&lazy.index, index)
    }
    return lookup_field(index, field_num)
}

// lookupField returns the offset at which the indicated field starts using
// the index, offset immediately after field ends (including all instances of
// a repeated field), and bools indicating if field was found and if there
// are multiple encodings of the field in the byte range.
//
// To hande the uncommon case where there are repeated encodings for the same
// field which are not consecutive in the protobuf (so we need to returns
// multiple start/end offsets), we also return a slice multipleEntries.  If
// multipleEntries is non-nil, then multiple entries were found, and the
// values in the slice should be used, rather than start/end/found.
function lookup_field(indexp: &[IndexEntry], field_num: uint32) -> (uint32, uint32, boolean, boolean, [IndexEntry]) {
    let index = *indexp
    for (i, entry) in index {
        if field_num == entry.field_num {
            if (i < (index.length() - 1)) and (entry.field_num == index[i + 1].field_num) {
                let mutable multiple = ([IndexEntry])::with_length_and_capacity(1, 2)
                multiple[0] = IndexEntry { field_num: field_num, start: entry.start, end: entry.end, multiple_contiguous: entry.multiple_contiguous }
                i += 1
                while (i < index.length()) and (index[i].field_num == field_num) {
                    multiple = multiple.appending(IndexEntry { field_num: field_num, start: index[i].start, end: index[i].end, multiple_contiguous: index[i].multiple_contiguous })
                    i += 1
                }
                return (0, 0, false, false, multiple)
            }
            return (entry.start, entry.end, true, entry.multiple_contiguous, nil)
        }
        if field_num < entry.field_num {
            return (0, 0, false, false, nil)
        }
    }
    return (0, 0, false, false, nil)
}
