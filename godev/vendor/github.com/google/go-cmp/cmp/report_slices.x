// Copyright 2019, The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module cmp

import bytes
import fmt
import math
import reflect
import strconv
import strings
import unicode
import unicode.utf8
import "github.com/google/go-cmp/cmp/internal/diff" as diff_pkg

// CanFormatDiffSlice reports whether we support custom formatting for nodes
// that are slices of primitive kinds or strings.
export function (opts: FormatOptions).can_format_diff_slice(v: &ValueNode) -> boolean {
    when {
        (opts.diff_mode != DIFF_UNKNOWN) => {
            return false
        }
        (v.num_diff == 0) => {
            return false
        }
        (not v.value_x.is_valid() or not v.value_y.is_valid()) => {
            return false
        }
        (v.num_ignored > 0) => {
            return false
        }
        (v.num_transformed > 0) => {
            return false
        }
        (v.num_compared > 1) => {
            return false
        }
        ((v.num_compared == 1) and (v.type.name() != "")) => {
            return false
        }
    }
    let mutable t = v.type
    let (mutable vx, mutable vy) = (v.value_x, v.value_y)
    if (t.kind() == reflect::INTERFACE) and not vx.is_nil() and not vy.is_nil() and (vx.elem().type() == vy.elem().type()) {
        (vx, vy) = (vx.elem(), vy.elem())
        t = vx.type()
    }
    when t.kind() is {
        reflect::STRING => {
        }
        reflect::ARRAY | reflect::SLICE => {
            when t.elem().kind() is {
                reflect::INT | reflect::INT8 | reflect::INT16 | reflect::INT32 | reflect::INT64 | reflect::UINT | reflect::UINT8 | reflect::UINT16 | reflect::UINT32 | reflect::UINT64 | reflect::UINTPTR | reflect::BOOL | reflect::FLOAT32 | reflect::FLOAT64 | reflect::COMPLEX64 | reflect::COMPLEX128 => {
                }
                _ => {
                    return false
                }
            }
            if (t.kind() == reflect::SLICE) and ((vx.len() == 0) or (vy.len() == 0)) {
                return false
            }
            if v.num_diff > v.num_same {
                return true
            }
        }
        _ => {
            return false
        }
    }
    const MIN_LENGTH = 32
    return (vx.len() >= MIN_LENGTH) and (vy.len() >= MIN_LENGTH)
}

// FormatDiffSlice prints a diff for the slices (or strings) represented by v.
// This provides custom-tailored logic to make printing of differences in
// textual strings and slices of primitive kinds more readable.
export function (mutable opts: FormatOptions).format_diff_slice(v: &ValueNode) -> TextNode {
    assert(opts.diff_mode == DIFF_UNKNOWN)
    let (mutable t, mutable vx, mutable vy) = (v.type, v.value_x, v.value_y)
    if t.kind() == reflect::INTERFACE {
        (vx, vy) = (vx.elem(), vy.elem())
        t = vx.type()
        opts = opts.with_type_mode(EMIT_TYPE)
    }
    let mutable sx: string = ""
    let mutable sy: string = ""
    let mutable ssx: [string] = nil
    let mutable ssy: [string] = nil
    let mutable is_string: boolean = false
    let mutable is_mostly_text: boolean = false
    let mutable is_pure_lined_text: boolean = false
    let mutable is_binary: boolean = false
    when {
        (t.kind() == reflect::STRING) => {
            (sx, sy) = (vx.string(), vy.string())
            is_string = true
        }
        ((t.kind() == reflect::SLICE) and (t.elem() == byte_type)) => {
            (sx, sy) = ((vx.bytes() as string), (vy.bytes() as string))
            is_string = true
        }
        (t.kind() == reflect::ARRAY) => {
            let (vx2, vy2) = (reflect::new(t).elem(), reflect::new(t).elem())
            vx2.set(vx)
            vy2.set(vy)
            (vx, vy) = (vx2, vy2)
        }
    }
    if is_string {
        let mutable num_total_runes: integer = 0
        let mutable num_valid_runes: integer = 0
        let mutable num_lines: integer = 0
        let mutable last_line_idx: integer = 0
        let mutable max_line_len: integer = 0
        for (i, r) in sx + sy {
            num_total_runes += 1
            if (unicode::is_print(r) or unicode::is_space(r)) and (r != utf8::RUNE_ERROR) {
                num_valid_runes += 1
            }
            if r == '\n' {
                if max_line_len < (i - last_line_idx) {
                    max_line_len = i - last_line_idx
                }
                last_line_idx = i + 1
                num_lines += 1
            }
        }
        let is_pure_text = num_valid_runes == num_total_runes
        is_mostly_text = (num_valid_runes as float) > math::floor(0.90 * (num_total_runes as float))
        is_pure_lined_text = is_pure_text and (num_lines >= 4) and (max_line_len <= 1024)
        is_binary = not is_mostly_text
        if is_pure_lined_text {
            ssx = strings::split(sx, "\n")
            ssy = strings::split(sy, "\n")
            let es_lines = diff_pkg::difference(ssx.length(), ssy.length(), function(ix: integer, iy: integer) -> diff_pkg::Result {
                return diff_pkg::bool_result(ssx[ix] == ssy[iy])
            })
            let es_bytes = diff_pkg::difference(sx.length(), sy.length(), function(ix_1: integer, iy_1: integer) -> diff_pkg::Result {
                return diff_pkg::bool_result(sx[ix_1] == sy[iy_1])
            })
            let efficiency_lines = (es_lines.dist() as float) / (es_lines.length() as float)
            let efficiency_bytes = (es_bytes.dist() as float) / (es_bytes.length() as float)
            let quoted_length = strconv::quote(sx + sy).length()
            let unquoted_length = sx.length() + sy.length()
            let escape_expansion_ratio = (quoted_length as float) / (unquoted_length as float)
            is_pure_lined_text = (efficiency_lines < (4 * efficiency_bytes)) or (escape_expansion_ratio > 1.1)
        }
    }
    let mutable list: TextList = nil
    let mutable delim: string = ""
    when {
        is_pure_lined_text => {
            list = opts.format_diff_slice_1(reflect::value_of(ssx), reflect::value_of(ssy), 1, "line", function(v_1: reflect::Value, d: DiffMode) -> TextRecord {
                let s = format_string(v_1.index(0).string())
                return TextRecord { diff: d, value: (s as TextLine) }
            })
            delim = "\n"
            let mutable is_triple_quoted = true
            let mutable prev_remove_lines = ({string: boolean})::new()
            let mutable prev_insert_lines = ({string: boolean})::new()
            let mutable list2: TextList = nil
            list2 = list2.appending(TextRecord { value: ("\"\"\"" as TextLine), elide_comma: true })
            for r_1 in list {
                if not r_1.value.equal(text_ellipsis) {
                    let (mutable line, _) = strconv::unquote((assert_as<TextLine>(r_1.value) as string))
                    line = strings::trim_prefix(strings::trim_suffix(line, "\r"), "\r")
                    let norm_line = strings::map(function(r_2: character) -> character {
                        if unicode::is_space(r_2) {
                            return -1
                        }
                        return r_2
                    }, line)
                    let is_printable = function(r_3: character) -> boolean {
                        return unicode::is_print(r_3) or (r_3 == '\t')
                    }
                    is_triple_quoted = not strings::has_prefix(line, "\"\"\"") and not strings::has_prefix(line, "...") and (strings::trim_func(line, is_printable) == "")
                    when r_1.diff is {
                        DIFF_REMOVED => {
                            is_triple_quoted = is_triple_quoted and not prev_insert_lines[norm_line]
                            prev_remove_lines[norm_line] = true
                        }
                        DIFF_INSERTED => {
                            is_triple_quoted = is_triple_quoted and not prev_remove_lines[norm_line]
                            prev_insert_lines[norm_line] = true
                        }
                    }
                    if not is_triple_quoted {
                        break
                    }
                    r_1.value = (line as TextLine)
                    r_1.elide_comma = true
                }
                if not ((r_1.diff == DIFF_REMOVED) or (r_1.diff == DIFF_INSERTED)) {
                    prev_remove_lines = ({string: boolean})::new()
                    prev_insert_lines = ({string: boolean})::new()
                }
                list2 = list2.appending(r_1)
            }
            {
                let mutable r_4 = list2[list2.length() - 1]
                if (r_4.diff == DIFF_IDENTICAL) and (assert_as<TextLine>(r_4.value).length() == 0) {
                    list2 = list2[..<list2.length() - 1]
                }
            }
            list2 = list2.appending(TextRecord { value: ("\"\"\"" as TextLine), elide_comma: true })
            if is_triple_quoted {
                let mutable out: TextNode = &TextWrap { prefix: "(", value: list2, suffix: ")" }
                when t.kind() is {
                    reflect::STRING => {
                        if t != string_type {
                            out = opts.format_type(t, out)
                        }
                    }
                    reflect::SLICE => {
                        opts = opts.with_type_mode(EMIT_TYPE)
                        out = opts.format_type(t, out)
                    }
                }
                return out
            }
        }
        is_mostly_text => {
            list = opts.format_diff_slice_1(reflect::value_of(sx), reflect::value_of(sy), 64, "byte", function(v_2: reflect::Value, d_1: DiffMode) -> TextRecord {
                let s_1 = format_string(v_2.string())
                return TextRecord { diff: d_1, value: (s_1 as TextLine) }
            })
        }
        is_binary => {
            list = opts.format_diff_slice_1(reflect::value_of(sx), reflect::value_of(sy), 16, "byte", function(v_3: reflect::Value, d_2: DiffMode) -> TextRecord {
                let mutable ss: [string] = nil
                {
                    let mutable i_1 = 0
                    while i_1 < v_3.len() {
                        ss = ss.appending(format_hex(v_3.index(i_1).uint()))
                        i_1 += 1
                    }
                }
                let s_2 = strings::join(ss, ", ")
                let comment = (fmt::sprintf("%c|%v|", d_2, format_ascii(v_3.string())) as CommentString)
                return TextRecord { diff: d_2, value: (s_2 as TextLine), comment: comment }
            })
        }
        _ => {
            let mutable chunk_size: integer = 0
            if t.elem().kind() == reflect::BOOL {
                chunk_size = 16
            } else {
                when t.elem().bits() is {
                    8 => {
                        chunk_size = 16
                    }
                    16 => {
                        chunk_size = 12
                    }
                    32 => {
                        chunk_size = 8
                    }
                    _ => {
                        chunk_size = 8
                    }
                }
            }
            list = opts.format_diff_slice_1(vx, vy, chunk_size, t.elem().kind().string(), function(v_4: reflect::Value, d_3: DiffMode) -> TextRecord {
                let mutable ss_1: [string] = nil
                {
                    let mutable i_2 = 0
                    while i_2 < v_4.len() {
                        when t.elem().kind() is {
                            reflect::INT | reflect::INT8 | reflect::INT16 | reflect::INT32 | reflect::INT64 => {
                                ss_1 = ss_1.appending(fmt::sprint(v_4.index(i_2).int()))
                            }
                            reflect::UINT | reflect::UINT16 | reflect::UINT32 | reflect::UINT64 => {
                                ss_1 = ss_1.appending(fmt::sprint(v_4.index(i_2).uint()))
                            }
                            reflect::UINT8 | reflect::UINTPTR => {
                                ss_1 = ss_1.appending(format_hex(v_4.index(i_2).uint()))
                            }
                            reflect::BOOL | reflect::FLOAT32 | reflect::FLOAT64 | reflect::COMPLEX64 | reflect::COMPLEX128 => {
                                ss_1 = ss_1.appending(fmt::sprint(v_4.index(i_2).interface()))
                            }
                        }
                        i_2 += 1
                    }
                }
                let s_3 = strings::join(ss_1, ", ")
                return TextRecord { diff: d_3, value: (s_3 as TextLine) }
            })
        }
    }
    let mutable out_1: TextNode = &TextWrap { prefix: "{", value: list, suffix: "}" }
    if not is_mostly_text {
        if t.kind() == reflect::STRING {
            opts = opts.with_type_mode(EMIT_TYPE)
        }
        return opts.format_type(t, out_1)
    }
    when t.kind() is {
        reflect::STRING => {
            out_1 = &TextWrap { prefix: "strings.Join(", value: out_1, suffix: fmt::sprintf(", %q)", delim) }
            if t != string_type {
                out_1 = opts.format_type(t, out_1)
            }
        }
        reflect::SLICE => {
            out_1 = &TextWrap { prefix: "bytes.Join(", value: out_1, suffix: fmt::sprintf(", %q)", delim) }
            if t != bytes_type {
                out_1 = opts.format_type(t, out_1)
            }
        }
    }
    return out_1
}

// formatASCII formats s as an ASCII string.
// This is useful for printing binary strings in a semi-legible way.
function format_ascii(s: string) -> string {
    let mutable b = bytes::repeat(([byte]) { '.' }, s.length())
    {
        let mutable i = 0
        while i < s.length() {
            if (' ' <= s[i]) and (s[i] <= '~') {
                b[i] = s[i]
            }
            i += 1
        }
    }
    return (b as string)
}

function (mutable opts: FormatOptions).format_diff_slice_1(mutable vx: reflect::Value, mutable vy: reflect::Value, chunk_size: integer, name: string, make_rec: (reflect::Value, DiffMode) -> TextRecord) -> TextList {
    let mutable list: TextList = nil
    _ = list
    let eq = function(ix: integer, iy: integer) -> boolean {
        return vx.index(ix).interface() == vy.index(iy).interface()
    }
    let es = diff_pkg::difference(vx.len(), vy.len(), function(ix_1: integer, iy_1: integer) -> diff_pkg::Result {
        return diff_pkg::bool_result(eq(ix_1, iy_1))
    })
    let append_chunks = function(mutable v: reflect::Value, d: DiffMode) -> integer {
        let n0 = v.len()
        while v.len() > 0 {
            let mutable n = chunk_size
            if n > v.len() {
                n = v.len()
            }
            list = list.appending(make_rec(v.slice(0, n), d))
            v = v.slice(n, v.len())
        }
        return n0 - v.len()
    }
    let mutable num_diffs: integer = 0
    let mutable max_len = -1
    if opts.limit_verbosity {
        max_len = (1 << opts.verbosity()) << 2
        opts.verbosity_level -= 1
    }
    let mutable groups = coalesce_adjacent_edits(name, es)
    groups = coalesce_intervening_identical(groups, chunk_size / 4)
    groups = cleanup_surrounding_identical(groups, eq)
    let mutable max_group = DiffStats { name: name }
    for (i, ds) in groups {
        if (max_len >= 0) and (num_diffs >= max_len) {
            max_group = max_group.append(ds)
            continue
        }
        if ds.num_diff() == 0 {
            let mutable num_lo: integer = 0
            let mutable num_hi: integer = 0
            let num_equal = ds.num_ignored + ds.num_identical
            while (num_lo < (chunk_size * NUM_CONTEXT_RECORDS)) and ((num_lo + num_hi) < num_equal) and (i != 0) {
                num_lo += 1
            }
            while (num_hi < (chunk_size * NUM_CONTEXT_RECORDS)) and ((num_lo + num_hi) < num_equal) and (i != (groups.length() - 1)) {
                num_hi += 1
            }
            if ((num_equal - (num_lo + num_hi)) <= chunk_size) and (ds.num_ignored == 0) {
                num_hi = num_equal - num_lo
            }
            append_chunks(vx.slice(0, num_lo), DIFF_IDENTICAL)
            if num_equal > (num_lo + num_hi) {
                ds.num_identical -= num_lo + num_hi
                list.append_ellipsis(ds)
            }
            append_chunks(vx.slice(num_equal - num_hi, num_equal), DIFF_IDENTICAL)
            vx = vx.slice(num_equal, vx.len())
            vy = vy.slice(num_equal, vy.len())
            continue
        }
        let len0 = list.length()
        let nx = append_chunks(vx.slice(0, ds.num_identical + ds.num_removed + ds.num_modified), DIFF_REMOVED)
        vx = vx.slice(nx, vx.len())
        let ny = append_chunks(vy.slice(0, ds.num_identical + ds.num_inserted + ds.num_modified), DIFF_INSERTED)
        vy = vy.slice(ny, vy.len())
        num_diffs += list.length() - len0
    }
    if max_group.is_zero() {
        assert((vx.len() == 0) and (vy.len() == 0))
    } else {
        list.append_ellipsis(max_group)
    }
    return list
}

// coalesceAdjacentEdits coalesces the list of edits into groups of adjacent
// equal or unequal counts.
//
// Example:
//
//	Input:  "..XXY...Y"
//	Output: [
//		{NumIdentical: 2},
//		{NumRemoved: 2, NumInserted 1},
//		{NumIdentical: 3},
//		{NumInserted: 1},
//	]
function coalesce_adjacent_edits(name: string, es: diff_pkg::EditScript) -> [DiffStats] {
    let mutable groups: [DiffStats] = nil
    _ = groups
    let mutable prev_mode: byte = 0
    let last_stats = function(mode: byte) -> &DiffStats {
        if prev_mode != mode {
            groups = groups.appending(DiffStats { name: name })
            prev_mode = mode
        }
        return &groups[groups.length() - 1]
    }
    for e in es {
        when e is {
            diff_pkg::IDENTITY => {
                last_stats('=').num_identical += 1
            }
            diff_pkg::UNIQUE_X => {
                last_stats('!').num_removed += 1
            }
            diff_pkg::UNIQUE_Y => {
                last_stats('!').num_inserted += 1
            }
            diff_pkg::MODIFIED => {
                last_stats('!').num_modified += 1
            }
        }
    }
    return groups
}

// coalesceInterveningIdentical coalesces sufficiently short (<= windowSize)
// equal groups into adjacent unequal groups that currently result in a
// dual inserted/removed printout. This acts as a high-pass filter to smooth
// out high-frequency changes within the windowSize.
//
// Example:
//
//	WindowSize: 16,
//	Input: [
//		{NumIdentical: 61},              // group 0
//		{NumRemoved: 3, NumInserted: 1}, // group 1
//		{NumIdentical: 6},               // ├── coalesce
//		{NumInserted: 2},                // ├── coalesce
//		{NumIdentical: 1},               // ├── coalesce
//		{NumRemoved: 9},                 // └── coalesce
//		{NumIdentical: 64},              // group 2
//		{NumRemoved: 3, NumInserted: 1}, // group 3
//		{NumIdentical: 6},               // ├── coalesce
//		{NumInserted: 2},                // ├── coalesce
//		{NumIdentical: 1},               // ├── coalesce
//		{NumRemoved: 7},                 // ├── coalesce
//		{NumIdentical: 1},               // ├── coalesce
//		{NumRemoved: 2},                 // └── coalesce
//		{NumIdentical: 63},              // group 4
//	]
//	Output: [
//		{NumIdentical: 61},
//		{NumIdentical: 7, NumRemoved: 12, NumInserted: 3},
//		{NumIdentical: 64},
//		{NumIdentical: 8, NumRemoved: 12, NumInserted: 3},
//		{NumIdentical: 63},
//	]
function coalesce_intervening_identical(mutable groups: [DiffStats], window_size: integer) -> [DiffStats] {
    let (_tmp, groups_orig) = (groups[..<0], groups)
    groups = _tmp
    for (i, ds) in groups_orig {
        if (groups.length() >= 2) and (ds.num_diff() > 0) {
            let prev = &groups[groups.length() - 2]
            let curr = &groups[groups.length() - 1]
            let next = &groups_orig[i]
            let (had_x, had_y) = (prev.num_removed > 0, prev.num_inserted > 0)
            let (has_x, has_y) = (next.num_removed > 0, next.num_inserted > 0)
            if ((had_x or has_x) and (had_y or has_y)) and (curr.num_identical <= window_size) {
                *prev = prev.append(*curr).append(*next)
                groups = groups[..<groups.length() - 1]
                continue
            }
        }
        groups = groups.appending(ds)
    }
    return groups
}

// cleanupSurroundingIdentical scans through all unequal groups, and
// moves any leading sequence of equal elements to the preceding equal group and
// moves and trailing sequence of equal elements to the succeeding equal group.
//
// This is necessary since coalesceInterveningIdentical may coalesce edit groups
// together such that leading/trailing spans of equal elements becomes possible.
// Note that this can occur even with an optimal diffing algorithm.
//
// Example:
//
//	Input: [
//		{NumIdentical: 61},
//		{NumIdentical: 1 , NumRemoved: 11, NumInserted: 2}, // assume 3 leading identical elements
//		{NumIdentical: 67},
//		{NumIdentical: 7, NumRemoved: 12, NumInserted: 3},  // assume 10 trailing identical elements
//		{NumIdentical: 54},
//	]
//	Output: [
//		{NumIdentical: 64}, // incremented by 3
//		{NumRemoved: 9},
//		{NumIdentical: 67},
//		{NumRemoved: 9},
//		{NumIdentical: 64}, // incremented by 10
//	]
function cleanup_surrounding_identical(mutable groups: [DiffStats], eq: (i: integer, j: integer) -> boolean) -> [DiffStats] {
    let mutable ix: integer = 0
    let mutable iy: integer = 0
    for (i, ds) in groups {
        if ds.num_diff() == 0 {
            ix += ds.num_identical
            iy += ds.num_identical
            continue
        }
        let mutable nx = ds.num_identical + ds.num_removed + ds.num_modified
        let mutable ny = ds.num_identical + ds.num_inserted + ds.num_modified
        let mutable num_leading_identical: integer = 0
        let mutable num_trailing_identical: integer = 0
        {
            let mutable j = 0
            while (j < nx) and (j < ny) and eq(ix + j, iy + j) {
                num_leading_identical += 1
                j += 1
            }
        }
        {
            let mutable j_1 = 0
            while (j_1 < nx) and (j_1 < ny) and eq((ix + nx) - 1 - j_1, (iy + ny) - 1 - j_1) {
                num_trailing_identical += 1
                j_1 += 1
            }
        }
        {
            let num_identical = num_leading_identical + num_trailing_identical
            if num_identical > 0 {
                if num_leading_identical > 0 {
                    if (i - 1) >= 0 {
                        groups[i - 1].num_identical += num_leading_identical
                    } else {
                        defer function() {
                            groups = ([DiffStats]) { DiffStats { name: groups[0].name, num_identical: num_leading_identical } }.extend(groups)
                        }()
                    }
                    ix += num_leading_identical
                    iy += num_leading_identical
                }
                if num_trailing_identical > 0 {
                    if (i + 1) < groups.length() {
                        groups[i + 1].num_identical += num_trailing_identical
                    } else {
                        defer function() {
                            groups = groups.appending(DiffStats { name: groups[groups.length() - 1].name, num_identical: num_trailing_identical })
                        }()
                    }
                }
                nx -= num_identical
                ny -= num_identical
                groups[i] = DiffStats { name: ds.name, num_removed: nx, num_inserted: ny }
            }
        }
        ix += nx
        iy += ny
    }
    return groups
}
