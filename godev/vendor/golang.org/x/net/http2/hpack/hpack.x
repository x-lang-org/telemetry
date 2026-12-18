// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Package hpack implements HPACK, a compression format for
// efficiently representing HTTP header fields in the context of HTTP/2.
//
// See http://tools.ietf.org/html/draft-ietf-httpbis-header-compression-09

module hpack

import bytes
import errors
import fmt

// A DecodingError is something the spec defines as a decoding error.
export struct DecodingError {
    export err: Error `json:"Err" xml:"Err,xdefault"`,
}

export function (de: DecodingError).error() -> string {
    return fmt::sprintf("decoding error: %v", de.err)
}

// An InvalidIndexError is returned when an encoder references a table
// entry before the static table or after the end of the dynamic table.
export type InvalidIndexError = integer

export function (e: InvalidIndexError).error() -> string {
    return fmt::sprintf("invalid indexed representation index %d", (e as integer))
}

// A HeaderField is a name-value pair. Both the name and value are
// treated as opaque sequences of octets.
export struct HeaderField {
    export name: string `json:"Name" xml:"Name,xdefault"`,
    export value: string `json:"Value" xml:"Value,xdefault"`,
    export sensitive: boolean `json:"Sensitive" xml:"Sensitive,xdefault"`,
}

// IsPseudo reports whether the header field is an http2 pseudo header.
// That is, it reports whether it starts with a colon.
// It is not otherwise guaranteed to be a valid pseudo header field,
// though.
export function (hf: HeaderField).is_pseudo() -> boolean {
    return (hf.name.length() != 0) and (hf.name[0] == ':')
}

export function (hf: HeaderField).string() -> string {
    let mutable suffix: string = ""
    if hf.sensitive {
        suffix = " (sensitive)"
    }
    return fmt::sprintf("header field %q = %q%s", hf.name, hf.value, suffix)
}

// Size returns the size of an entry per RFC 7541 section 4.1.
export function (hf: HeaderField).size() -> uint32 {
    return ((hf.name.length() + hf.value.length() + 32) as uint32)
}

// A Decoder is the decoding context for incremental processing of
// header blocks.
export struct Decoder {
    dyn_tab: DynamicTable,
    emit: (f: HeaderField) -> unit,
    emit_enabled_field: boolean,
    max_str_len: integer,
    buf: [byte],
    save_buf: bytes::Buffer,
    first_field: boolean,
}

// NewDecoder returns a new decoder with the provided maximum dynamic
// table size. The emitFunc will be called for each valid field
// parsed, in the same goroutine as calls to Write, before Write returns.
export function new_decoder(max_dynamic_table_size: uint32, emit_func: (f: HeaderField) -> unit) -> &Decoder {
    let mutable d = &Decoder { emit: emit_func, emit_enabled_field: true, first_field: true }
    d.dyn_tab.allowed_max_size = max_dynamic_table_size
    d.dyn_tab.set_max_size(max_dynamic_table_size)
    return d
}

// ErrStringLength is returned by Decoder.Write when the max string length
// (as configured by Decoder.SetMaxStringLength) would be violated.
export let err_string_length = errors::new("hpack: string too long")

// SetMaxStringLength sets the maximum size of a HeaderField name or
// value string. If a string exceeds this length (even after any
// decompression), Write will return ErrStringLength.
// A value of 0 means unlimited and is the default from NewDecoder.
export function (mutable d: &Decoder).set_max_string_length(n: integer) {
    d.max_str_len = n
}

// SetEmitFunc changes the callback used when new header fields
// are decoded.
// It must be non-nil. It does not affect EmitEnabled.
export function (mutable d: &Decoder).set_emit_func(emit_func: (f: HeaderField) -> unit) {
    d.emit = emit_func
}

// SetEmitEnabled controls whether the emitFunc provided to NewDecoder
// should be called. The default is true.
//
// This facility exists to let servers enforce MAX_HEADER_LIST_SIZE
// while still decoding and keeping in-sync with decoder state, but
// without doing unnecessary decompression or generating unnecessary
// garbage for header fields past the limit.
export function (mutable d: &Decoder).set_emit_enabled(v: boolean) {
    d.emit_enabled_field = v
}

// EmitEnabled reports whether calls to the emitFunc provided to NewDecoder
// are currently enabled. The default is true.
export function (d: &Decoder).emit_enabled() -> boolean {
    return d.emit_enabled_field
}

export function (d: &Decoder).set_max_dynamic_table_size(v: uint32) {
    d.dyn_tab.set_max_size(v)
}

// SetAllowedMaxDynamicTableSize sets the upper bound that the encoded
// stream (via dynamic table size updates) may set the maximum size
// to.
export function (mutable d: &Decoder).set_allowed_max_dynamic_table_size(v: uint32) {
    d.dyn_tab.allowed_max_size = v
}

struct DynamicTable {
    table: HeaderFieldTable,
    size: uint32,
    max_size: uint32,
    allowed_max_size: uint32,
}

function (mutable dt: &DynamicTable).set_max_size(v: uint32) {
    dt.max_size = v
    dt.evict()
}

function (mutable dt: &DynamicTable).add(f: HeaderField) {
    dt.table.add_entry(f)
    dt.size += f.size()
    dt.evict()
}

// If we're too big, evict old stuff.
function (mutable dt: &DynamicTable).evict() {
    let mutable n: integer = 0
    while (dt.size > dt.max_size) and (n < dt.table.len()) {
        dt.size -= dt.table.ents[n].size()
        n += 1
    }
    dt.table.evict_oldest(n)
}

function (d: &Decoder).max_table_index() -> integer {
    return d.dyn_tab.table.len() + static_table.len()
}

function (d: &Decoder).at(i: uint64) -> (HeaderField, boolean) {
    if i == 0 {
        return (HeaderField {}, false)
    }
    if i <= (static_table.len() as uint64) {
        return (static_table.ents[i - 1], true)
    }
    if i > (d.max_table_index() as uint64) {
        return (HeaderField {}, false)
    }
    let dt = d.dyn_tab.table
    return (dt.ents[dt.len() - ((i as integer) - static_table.len())], true)
}

// DecodeFull decodes an entire block.
//
// TODO: remove this method and make it incremental later? This is
// easier for debugging now.
export function (mutable d: &Decoder).decode_full(p: [byte]) -> ([HeaderField], Error) {
    let mutable hf: [HeaderField] = nil
    let save_func = d.emit
    defer function() {
        d.emit = save_func
    }()
    d.emit = function(f: HeaderField) {
        hf = hf.appending(f)
    }
    {
        let (_, err) = d.write(p)
        if err != nil {
            return (nil, err)
        }
    }
    {
        let err_1 = d.close()
        if err_1 != nil {
            return (nil, err_1)
        }
    }
    return (hf, nil)
}

// Close declares that the decoding is complete and resets the Decoder
// to be reused again for a new header block. If there is any remaining
// data in the decoder's buffer, Close returns an error.
export function (mutable d: &Decoder).close() -> Error {
    if d.save_buf.len() > 0 {
        d.save_buf.reset()
        return DecodingError { err: errors::new("truncated headers") }
    }
    d.first_field = true
    return nil
}

export function (mutable d: &Decoder).write(p: [byte]) -> (integer, Error) {
    let mutable err: Error = nil
    _ = err
    if p.length() == 0 {
        return (0, err)
    }
    if d.save_buf.len() == 0 {
        d.buf = p
    } else {
        d.save_buf.write(p)
        d.buf = d.save_buf.bytes()
        d.save_buf.reset()
    }
    while d.buf.length() > 0 {
        err = d.parse_header_field_repr()
        if err == err_need_more {
            const VAR_INT_OVERHEAD = 8
            if (d.max_str_len != 0) and ((d.buf.length() as int64) > (2 * ((d.max_str_len as int64) + VAR_INT_OVERHEAD))) {
                return (0, err_string_length)
            }
            d.save_buf.write(d.buf)
            return (p.length(), nil)
        }
        d.first_field = false
        if err != nil {
            break
        }
    }
    return (p.length(), err)
}

// errNeedMore is an internal sentinel error value that means the
// buffer is truncated and we need to read more data before we can
// continue parsing.
let err_need_more = errors::new("need more data")

type IndexType = integer

const INDEXED_TRUE: IndexType = 0
const INDEXED_FALSE: IndexType = 1
const INDEXED_NEVER: IndexType = 2

function (v: IndexType).indexed() -> boolean {
    return v == INDEXED_TRUE
}

function (v: IndexType).sensitive() -> boolean {
    return v == INDEXED_NEVER
}

// returns errNeedMore if there isn't enough data available.
// any other error is fatal.
// consumes d.buf iff it returns nil.
// precondition: must be called with len(d.buf) > 0
function (d: &Decoder).parse_header_field_repr() -> Error {
    let b = d.buf[0]
    when {
        ((b & 128) != 0) => {
            return d.parse_field_indexed()
        }
        ((b & 192) == 64) => {
            return d.parse_field_literal(6, INDEXED_TRUE)
        }
        ((b & 240) == 0) => {
            return d.parse_field_literal(4, INDEXED_FALSE)
        }
        ((b & 240) == 16) => {
            return d.parse_field_literal(4, INDEXED_NEVER)
        }
        ((b & 224) == 32) => {
            return d.parse_dynamic_table_size_update()
        }
    }
    return DecodingError { err: errors::new("invalid encoding") }
}

// (same invariants and behavior as parseHeaderFieldRepr)
function (mutable d: &Decoder).parse_field_indexed() -> Error {
    let mutable buf = d.buf
    let (idx, _tmp, err) = read_var_int(7, buf)
    buf = _tmp
    if err != nil {
        return err
    }
    let (hf, ok) = d.at(idx)
    if not ok {
        return DecodingError { err: (idx as InvalidIndexError) }
    }
    d.buf = buf
    return d.call_emit(HeaderField { name: hf.name, value: hf.value })
}

// (same invariants and behavior as parseHeaderFieldRepr)
function (mutable d: &Decoder).parse_field_literal(n: uint8, it: IndexType) -> Error {
    let mutable buf = d.buf
    let (name_idx, _tmp, mutable err) = read_var_int(n, buf)
    buf = _tmp
    if err != nil {
        return err
    }
    let mutable hf: HeaderField = HeaderField {}
    let want_str = d.emit_enabled_field or it.indexed()
    let mutable undecoded_name: UndecodedString = UndecodedString {}
    if name_idx > 0 {
        let (ihf, ok) = d.at(name_idx)
        if not ok {
            return DecodingError { err: (name_idx as InvalidIndexError) }
        }
        hf.name = ihf.name
    } else {
        (undecoded_name, buf, err) = d.read_string(buf)
        if err != nil {
            return err
        }
    }
    let (undecoded_value, _tmp_1, _tmp_2) = d.read_string(buf)
    buf = _tmp_1
    err = _tmp_2
    if err != nil {
        return err
    }
    if want_str {
        if name_idx <= 0 {
            (hf.name, err) = d.decode_string(undecoded_name)
            if err != nil {
                return err
            }
        }
        (hf.value, err) = d.decode_string(undecoded_value)
        if err != nil {
            return err
        }
    }
    d.buf = buf
    if it.indexed() {
        d.dyn_tab.add(hf)
    }
    hf.sensitive = it.sensitive()
    return d.call_emit(hf)
}

function (d: &Decoder).call_emit(hf: HeaderField) -> Error {
    if d.max_str_len != 0 {
        if (hf.name.length() > d.max_str_len) or (hf.value.length() > d.max_str_len) {
            return err_string_length
        }
    }
    if d.emit_enabled_field {
        d.emit(hf)
    }
    return nil
}

// (same invariants and behavior as parseHeaderFieldRepr)
function (mutable d: &Decoder).parse_dynamic_table_size_update() -> Error {
    if not d.first_field and (d.dyn_tab.size > 0) {
        return DecodingError { err: errors::new("dynamic table size update MUST occur at the beginning of a header block") }
    }
    let mutable buf = d.buf
    let (size, _tmp, err) = read_var_int(5, buf)
    buf = _tmp
    if err != nil {
        return err
    }
    if size > (d.dyn_tab.allowed_max_size as uint64) {
        return DecodingError { err: errors::new("dynamic table size update too large") }
    }
    d.dyn_tab.set_max_size((size as uint32))
    d.buf = buf
    return nil
}

let err_varint_overflow = DecodingError { err: errors::new("varint integer overflow") }

// readVarInt reads an unsigned variable length integer off the
// beginning of p. n is the parameter as described in
// https://httpwg.org/specs/rfc7541.html#rfc.section.5.1.
//
// n must always be between 1 and 8.
//
// The returned remain buffer is either a smaller suffix of p, or err != nil.
// The error is errNeedMore if p doesn't contain a complete integer.
function read_var_int(n: byte, mutable p: [byte]) -> (uint64, [byte], Error) {
    let mutable i: uint64 = 0
    _ = i
    if (n < 1) or (n > 8) {
        panic("bad n")
    }
    if p.length() == 0 {
        return (0, p, err_need_more)
    }
    i = (p[0] as uint64)
    if n < 8 {
        i &= (1 << (n as uint64)) - 1
    }
    if i < ((1 << (n as uint64)) - 1) {
        return (i, p[1..], nil)
    }
    let orig_p = p
    p = p[1..]
    let mutable m: uint64 = 0
    while p.length() > 0 {
        let b = p[0]
        p = p[1..]
        i += ((b & 127) as uint64) << m
        if (b & 128) == 0 {
            return (i, p, nil)
        }
        m += 7
        if m >= 63 {
            return (0, orig_p, err_varint_overflow)
        }
    }
    return (0, orig_p, err_need_more)
}

// readString reads an hpack string from p.
//
// It returns a reference to the encoded string data to permit deferring decode costs
// until after the caller verifies all data is present.
function (d: &Decoder).read_string(mutable p: [byte]) -> (UndecodedString, [byte], Error) {
    let mutable u: UndecodedString = UndecodedString {}
    _ = u
    let mutable err: Error = nil
    _ = err
    if p.length() == 0 {
        return (u, p, err_need_more)
    }
    let is_huff = (p[0] & 128) != 0
    let (str_len, _tmp, _tmp_1) = read_var_int(7, p)
    p = _tmp
    err = _tmp_1
    if err != nil {
        return (u, p, err)
    }
    if (d.max_str_len != 0) and (str_len > (d.max_str_len as uint64)) {
        return (u, nil, err_string_length)
    }
    if (p.length() as uint64) < str_len {
        return (u, p, err_need_more)
    }
    u.is_huff = is_huff
    u.b = p[..<str_len]
    return (u, p[str_len..], nil)
}

struct UndecodedString {
    is_huff: boolean,
    b: [byte],
}

function (d: &Decoder).decode_string(u: UndecodedString) -> (string, Error) {
    if not u.is_huff {
        return ((u.b as string), nil)
    }
    let buf = assert_as<&bytes::Buffer>(buf_pool.get())
    buf.reset()
    let mutable s: string = ""
    let err = huffman_decode_1(buf, d.max_str_len, u.b)
    if err == nil {
        s = buf.string()
    }
    buf.reset()
    buf_pool.put(buf)
    return (s, err)
}
