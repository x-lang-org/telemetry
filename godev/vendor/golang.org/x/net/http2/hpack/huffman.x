// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module hpack

import bytes
import errors
import io
import sync

let buf_pool = sync::Pool { new: function() -> any {
    return &bytes::Buffer {}
} }

// HuffmanDecode decodes the string in v and writes the expanded
// result to w, returning the number of bytes written to w and the
// Write call's return value. At most one Write call is made.
export function huffman_decode(w: io::Writer, v: [byte]) -> (integer, Error) {
    let buf = assert_as<&bytes::Buffer>(buf_pool.get())
    buf.reset()
    defer buf_pool.put(buf)
    {
        let err = huffman_decode_1(buf, 0, v)
        if err != nil {
            return (0, err)
        }
    }
    return w.write(buf.bytes())
}

// HuffmanDecodeToString decodes the string in v.
export function huffman_decode_to_string(v: [byte]) -> (string, Error) {
    let buf = assert_as<&bytes::Buffer>(buf_pool.get())
    buf.reset()
    defer buf_pool.put(buf)
    {
        let err = huffman_decode_1(buf, 0, v)
        if err != nil {
            return ("", err)
        }
    }
    return (buf.string(), nil)
}

// ErrInvalidHuffman is returned for errors found decoding
// Huffman-encoded strings.
export let err_invalid_huffman = errors::new("hpack: invalid Huffman-encoded data")

// huffmanDecode decodes v to buf.
// If maxLen is greater than 0, attempts to write more to buf than
// maxLen bytes will return ErrStringLength.
function huffman_decode_1(buf: &bytes::Buffer, max_len: integer, v: [byte]) -> Error {
    let root_huffman_node = get_root_huffman_node()
    let mutable n = root_huffman_node
    let (mutable cur, mutable cbits, mutable sbits) = ((0 as uint), (0 as uint8), (0 as uint8))
    for b in v {
        cur = (cur << 8) | (b as uint)
        cbits += 8
        sbits += 8
        while cbits >= 8 {
            let idx = ((cur >> (cbits - 8)) as byte)
            n = n.children[idx]
            if n == nil {
                return err_invalid_huffman
            }
            if n.children == nil {
                if (max_len != 0) and (buf.len() == max_len) {
                    return err_string_length
                }
                buf.write_byte(n.sym)
                cbits -= n.code_len
                n = root_huffman_node
                sbits = cbits
            } else {
                cbits -= 8
            }
        }
    }
    while cbits > 0 {
        n = n.children[((cur << (8 - cbits)) as byte)]
        if n == nil {
            return err_invalid_huffman
        }
        if (n.children != nil) or (n.code_len > cbits) {
            break
        }
        if (max_len != 0) and (buf.len() == max_len) {
            return err_string_length
        }
        buf.write_byte(n.sym)
        cbits -= n.code_len
        n = root_huffman_node
        sbits = cbits
    }
    if sbits > 7 {
        return err_invalid_huffman
    }
    {
        let mask = (((1 << cbits) - 1) as uint)
        if (cur & mask) != mask {
            return err_invalid_huffman
        }
    }
    return nil
}

// incomparable is a zero-width, non-comparable type. Adding it to a struct
// makes that struct also non-comparable, and generally doesn't add
// any size (as long as it's first).
type Incomparable = [() -> unit; 0]

struct Node {
    _: Incomparable,
    children: &[&Node; 256],
    code_len: uint8,
    sym: byte,
}

function new_internal_node() -> &Node {
    return &Node { children: new(([&Node; 256])::zero()) }
}

let mutable build_root_once: sync::Once
let mutable lazy_root_huffman_node: &Node

function get_root_huffman_node() -> &Node {
    build_root_once.do(build_root_huffman_node)
    return lazy_root_huffman_node
}

function build_root_huffman_node() {
    if huffman_codes.length() != 256 {
        panic("unexpected size")
    }
    lazy_root_huffman_node = new_internal_node()
    let mutable leaves = new(([Node; 256])::zero())
    for (sym, code) in huffman_codes {
        let mutable code_len = huffman_code_len[sym]
        let mutable cur = lazy_root_huffman_node
        while code_len > 8 {
            code_len -= 8
            let mutable i = ((code >> code_len) as uint8)
            if cur.children[i] == nil {
                cur.children[i] = new_internal_node()
            }
            cur = cur.children[i]
        }
        let shift = 8 - code_len
        let (start, end) = ((((code << shift) as uint8) as integer), ((1 << shift) as integer))
        leaves[sym].sym = (sym as byte)
        leaves[sym].code_len = code_len
        {
            let mutable i_1 = start
            while i_1 < (start + end) {
                cur.children[i_1] = &leaves[sym]
                i_1 += 1
            }
        }
    }
}

// AppendHuffmanString appends s, as encoded in Huffman codes, to dst
// and returns the extended buffer.
export function append_huffman_string(mutable dst: [byte], s: string) -> [byte] {
    let mutable x: uint64 = 0
    let mutable n: uint = 0
    {
        let mutable i = 0
        while i < s.length() {
            let c = s[i]
            n += (huffman_code_len[c] as uint)
            x <<= huffman_code_len[c] % 64
            x |= (huffman_codes[c] as uint64)
            if n >= 32 {
                n %= 32
                let y = ((x >> n) as uint32)
                dst = dst.appending_all([((y >> 24) as byte), ((y >> 16) as byte), ((y >> 8) as byte), (y as byte)])
            }
            i += 1
        }
    }
    {
        let over = n % 8
        if over > 0 {
            const EOS_CODE = 0x3fffffff
            const EOS_N_BITS = 30
            const EOS_PAD_BYTE = EOS_CODE >> (EOS_N_BITS - 8)
            let pad = 8 - over
            x = (x << pad) | (EOS_PAD_BYTE >> over)
            n += pad
        }
    }
    when n / 8 is {
        0 => {
            return dst
        }
        1 => {
            return dst.appending((x as byte))
        }
        2 => {
            let y_1 = (x as uint16)
            return dst.appending_all([((y_1 >> 8) as byte), (y_1 as byte)])
        }
        3 => {
            let y_2 = ((x >> 8) as uint16)
            return dst.appending_all([((y_2 >> 8) as byte), (y_2 as byte), (x as byte)])
        }
    }
    let y_3 = (x as uint32)
    return dst.appending_all([((y_3 >> 24) as byte), ((y_3 >> 16) as byte), ((y_3 >> 8) as byte), (y_3 as byte)])
}

// HuffmanEncodeLength returns the number of bytes required to encode
// s in Huffman codes. The result is round up to byte boundary.
export function huffman_encode_length(s: string) -> uint64 {
    let mutable n = (0 as uint64)
    {
        let mutable i = 0
        while i < s.length() {
            n += (huffman_code_len[s[i]] as uint64)
            i += 1
        }
    }
    return (n + 7) / 8
}
