// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module hpack

import io

const UINT32_MAX = ~(0 as uint32)
const INITIAL_HEADER_TABLE_SIZE = 4096

export struct Encoder {
    dyn_tab: DynamicTable,
    min_size: uint32,
    max_size_limit: uint32,
    table_size_update: boolean,
    w: io::Writer,
    buf: [byte],
}

// NewEncoder returns a new Encoder which performs HPACK encoding. An
// encoded data is written to w.
export function new_encoder(w: io::Writer) -> &Encoder {
    let e = &Encoder { min_size: UINT32_MAX, max_size_limit: INITIAL_HEADER_TABLE_SIZE, table_size_update: false, w: w }
    e.dyn_tab.set_max_size(INITIAL_HEADER_TABLE_SIZE)
    return e
}

// WriteField encodes f into a single Write to e's underlying Writer.
// This function may also produce bytes for "Header Table Size Update"
// if necessary. If produced, it is done before encoding f.
export function (mutable e: &Encoder).write_field(f: HeaderField) -> Error {
    e.buf = e.buf[..<0]
    if e.table_size_update {
        e.table_size_update = false
        if e.min_size < e.dyn_tab.max_size {
            e.buf = append_table_size(e.buf, e.min_size)
        }
        e.min_size = UINT32_MAX
        e.buf = append_table_size(e.buf, e.dyn_tab.max_size)
    }
    let (idx, name_value_match) = e.search_table(f)
    if name_value_match {
        e.buf = append_indexed(e.buf, idx)
    } else {
        let indexing = e.should_index(f)
        if indexing {
            e.dyn_tab.add(f)
        }
        if idx == 0 {
            e.buf = append_new_name(e.buf, f, indexing)
        } else {
            e.buf = append_indexed_name(e.buf, f, idx, indexing)
        }
    }
    let (n, mutable err) = e.w.write(e.buf)
    if (err == nil) and (n != e.buf.length()) {
        err = io::err_short_write
    }
    return err
}

// searchTable searches f in both stable and dynamic header tables.
// The static header table is searched first. Only when there is no
// exact match for both name and value, the dynamic header table is
// then searched. If there is no match, i is 0. If both name and value
// match, i is the matched index and nameValueMatch becomes true. If
// only name matches, i points to that index and nameValueMatch
// becomes false.
function (e: &Encoder).search_table(f: HeaderField) -> (uint64, boolean) {
    let mutable i: uint64 = 0
    _ = i
    let mutable name_value_match: boolean = false
    _ = name_value_match
    (i, name_value_match) = static_table.search(f)
    if name_value_match {
        return (i, true)
    }
    let (j, _tmp) = e.dyn_tab.table.search(f)
    name_value_match = _tmp
    if name_value_match or ((i == 0) and (j != 0)) {
        return (j + (static_table.len() as uint64), name_value_match)
    }
    return (i, false)
}

// SetMaxDynamicTableSize changes the dynamic header table size to v.
// The actual size is bounded by the value passed to
// SetMaxDynamicTableSizeLimit.
export function (mutable e: &Encoder).set_max_dynamic_table_size(mutable v: uint32) {
    if v > e.max_size_limit {
        v = e.max_size_limit
    }
    if v < e.min_size {
        e.min_size = v
    }
    e.table_size_update = true
    e.dyn_tab.set_max_size(v)
}

// MaxDynamicTableSize returns the current dynamic header table size.
export function (e: &Encoder).max_dynamic_table_size() -> uint32 {
    return e.dyn_tab.max_size
}

// SetMaxDynamicTableSizeLimit changes the maximum value that can be
// specified in SetMaxDynamicTableSize to v. By default, it is set to
// 4096, which is the same size of the default dynamic header table
// size described in HPACK specification. If the current maximum
// dynamic header table size is strictly greater than v, "Header Table
// Size Update" will be done in the next WriteField call and the
// maximum dynamic header table size is truncated to v.
export function (mutable e: &Encoder).set_max_dynamic_table_size_limit(v: uint32) {
    e.max_size_limit = v
    if e.dyn_tab.max_size > v {
        e.table_size_update = true
        e.dyn_tab.set_max_size(v)
    }
}

// shouldIndex reports whether f should be indexed.
function (e: &Encoder).should_index(f: HeaderField) -> boolean {
    return not f.sensitive and (f.size() <= e.dyn_tab.max_size)
}

// appendIndexed appends index i, as encoded in "Indexed Header Field"
// representation, to dst and returns the extended buffer.
function append_indexed(mutable dst: [byte], i: uint64) -> [byte] {
    let first = dst.length()
    dst = append_var_int(dst, 7, i)
    dst[first] |= 0x80
    return dst
}

// appendNewName appends f, as encoded in one of "Literal Header field
// - New Name" representation variants, to dst and returns the
// extended buffer.
//
// If f.Sensitive is true, "Never Indexed" representation is used. If
// f.Sensitive is false and indexing is true, "Incremental Indexing"
// representation is used.
function append_new_name(mutable dst: [byte], f: HeaderField, indexing: boolean) -> [byte] {
    dst = dst.appending(encode_type_byte(indexing, f.sensitive))
    dst = append_hpack_string(dst, f.name)
    return append_hpack_string(dst, f.value)
}

// appendIndexedName appends f and index i referring indexed name
// entry, as encoded in one of "Literal Header field - Indexed Name"
// representation variants, to dst and returns the extended buffer.
//
// If f.Sensitive is true, "Never Indexed" representation is used. If
// f.Sensitive is false and indexing is true, "Incremental Indexing"
// representation is used.
function append_indexed_name(mutable dst: [byte], f: HeaderField, i: uint64, indexing: boolean) -> [byte] {
    let first = dst.length()
    let mutable n: byte = 0
    if indexing {
        n = 6
    } else {
        n = 4
    }
    dst = append_var_int(dst, n, i)
    dst[first] |= encode_type_byte(indexing, f.sensitive)
    return append_hpack_string(dst, f.value)
}

// appendTableSize appends v, as encoded in "Header Table Size Update"
// representation, to dst and returns the extended buffer.
function append_table_size(mutable dst: [byte], v: uint32) -> [byte] {
    let first = dst.length()
    dst = append_var_int(dst, 5, (v as uint64))
    dst[first] |= 0x20
    return dst
}

// appendVarInt appends i, as encoded in variable integer form using n
// bit prefix, to dst and returns the extended buffer.
//
// See
// https://httpwg.org/specs/rfc7541.html#integer.representation
function append_var_int(mutable dst: [byte], n: byte, mutable i: uint64) -> [byte] {
    let k = (((1 << n) - 1) as uint64)
    if i < k {
        return dst.appending((i as byte))
    }
    dst = dst.appending((k as byte))
    i -= k
    while i >= 128 {
        dst = dst.appending(((0x80 | (i & 0x7f)) as byte))
        i >>= 7
    }
    return dst.appending((i as byte))
}

// appendHpackString appends s, as encoded in "String Literal"
// representation, to dst and returns the extended buffer.
//
// s will be encoded in Huffman codes only when it produces strictly
// shorter byte string.
function append_hpack_string(mutable dst: [byte], s: string) -> [byte] {
    let huffman_length = huffman_encode_length(s)
    if huffman_length < (s.length() as uint64) {
        let first = dst.length()
        dst = append_var_int(dst, 7, huffman_length)
        dst = append_huffman_string(dst, s)
        dst[first] |= 0x80
    } else {
        dst = append_var_int(dst, 7, (s.length() as uint64))
        dst = dst.extend(s)
    }
    return dst
}

// encodeTypeByte returns type byte. If sensitive is true, type byte
// for "Never Indexed" representation is returned. If sensitive is
// false and indexing is true, type byte for "Incremental Indexing"
// representation is returned. Otherwise, type byte for "Without
// Indexing" is returned.
function encode_type_byte(indexing: boolean, sensitive: boolean) -> byte {
    if sensitive {
        return 0x10
    }
    if indexing {
        return 0x40
    }
    return 0
}
