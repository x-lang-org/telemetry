// Copyright 2019, The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module cmp

import fmt
import reflect

// numContextRecords is the number of surrounding equal records to print.
const NUM_CONTEXT_RECORDS = 2

type DiffMode = byte

const DIFF_UNKNOWN: DiffMode = 0
const DIFF_IDENTICAL: DiffMode = ' '
const DIFF_REMOVED: DiffMode = '-'
const DIFF_INSERTED: DiffMode = '+'

type TypeMode = integer

// emitType always prints the type.
const EMIT_TYPE: TypeMode = 0
// elideType never prints the type.
const ELIDE_TYPE: TypeMode = 1
// autoType prints the type only for composite kinds
// (i.e., structs, slices, arrays, and maps).
const AUTO_TYPE: TypeMode = 2

struct FormatOptions {
    export diff_mode: DiffMode `json:"DiffMode" xml:"DiffMode,xdefault"`,
    export type_mode: TypeMode `json:"TypeMode" xml:"TypeMode,xdefault"`,
    private FormatValueOptions,
}

export function (mutable opts: FormatOptions).with_diff_mode(d: DiffMode) -> FormatOptions {
    opts.diff_mode = d
    return opts
}

export function (mutable opts: FormatOptions).with_type_mode(t: TypeMode) -> FormatOptions {
    opts.type_mode = t
    return opts
}

export function (mutable opts: FormatOptions).with_verbosity(level: integer) -> FormatOptions {
    opts.verbosity_level = level
    opts.limit_verbosity = true
    return opts
}

function (opts: FormatOptions).verbosity() -> uint {
    when {
        (opts.verbosity_level < 0) => {
            return 0
        }
        (opts.verbosity_level > 16) => {
            return 16
        }
        _ => {
            return (opts.verbosity_level as uint)
        }
    }
}

const MAX_VERBOSITY_PRESET = 6

// verbosityPreset modifies the verbosity settings given an index
// between 0 and maxVerbosityPreset, inclusive.
function verbosity_preset(mutable opts: FormatOptions, i: integer) -> FormatOptions {
    opts.verbosity_level = (opts.verbosity() as integer) + (2 * i)
    if i > 0 {
        opts.avoid_stringer = true
    }
    if i >= MAX_VERBOSITY_PRESET {
        opts.print_addresses = true
        opts.qualified_names = true
    }
    return opts
}

// FormatDiff converts a valueNode tree into a textNode tree, where the later
// is a textual representation of the differences detected in the former.
export function (mutable opts: FormatOptions).format_diff(v: &ValueNode, ptrs: &PointerReferences) -> TextNode {
    let mutable out: TextNode = nil
    function() {
        if opts.diff_mode == DIFF_IDENTICAL {
            opts = opts.with_verbosity(1)
        } else if opts.verbosity() < 3 {
            opts = opts.with_verbosity(3)
        }
        if opts.can_format_diff_slice(v) {
            out = opts.format_diff_slice(v)
            return
        }
        let mutable parent_kind: reflect::Kind = 0
        if (v.parent != nil) and (v.parent.transformer_name == "") {
            parent_kind = v.parent.type.kind()
        }
        let is_bytes = (v.type.kind() == reflect::SLICE) and (v.type.elem() == byte_type)
        let is_equal_bytes = is_bytes and ((v.num_diff + v.num_ignored + v.num_transformed) == 0)
        if (v.max_depth == 0) or is_equal_bytes {
            when opts.diff_mode is {
                DIFF_UNKNOWN | DIFF_IDENTICAL => {
                    if v.num_diff == 0 {
                        let mutable outx = opts.format_value(v.value_x, parent_kind, ptrs)
                        let mutable outy = opts.format_value(v.value_y, parent_kind, ptrs)
                        if (v.num_ignored > 0) and (v.num_same == 0) {
                            out = text_ellipsis
                            return
                        } else if outx.len() < outy.len() {
                            out = outx
                            return
                        } else {
                            out = outy
                            return
                        }
                    }
                    assert(opts.diff_mode == DIFF_UNKNOWN)
                    let mutable list: TextList = nil
                    let mutable outx_1 = opts.with_type_mode(ELIDE_TYPE).format_value(v.value_x, parent_kind, ptrs)
                    let mutable outy_1 = opts.with_type_mode(ELIDE_TYPE).format_value(v.value_y, parent_kind, ptrs)
                    {
                        let mutable i = 0
                        while (i <= MAX_VERBOSITY_PRESET) and (outx_1 != nil) and (outy_1 != nil) and outx_1.equal(outy_1) {
                            let opts2 = verbosity_preset(opts, i).with_type_mode(ELIDE_TYPE)
                            outx_1 = opts2.format_value(v.value_x, parent_kind, ptrs)
                            outy_1 = opts2.format_value(v.value_y, parent_kind, ptrs)
                            i += 1
                        }
                    }
                    if outx_1 != nil {
                        list = list.appending(TextRecord { diff: '-', value: outx_1 })
                    }
                    if outy_1 != nil {
                        list = list.appending(TextRecord { diff: '+', value: outy_1 })
                    }
                    out = opts.with_type_mode(EMIT_TYPE).format_type(v.type, list)
                    return
                }
                DIFF_REMOVED => {
                    out = opts.format_value(v.value_x, parent_kind, ptrs)
                    return
                }
                DIFF_INSERTED => {
                    out = opts.format_value(v.value_y, parent_kind, ptrs)
                    return
                }
                _ => {
                    panic("invalid diff mode")
                }
            }
        }
        if parent_kind == reflect::SLICE {
            let ptr_refs = ptrs.push_pair(v.value_x, v.value_y, opts.diff_mode, true)
            defer ptrs.pop()
            defer function() {
                out = wrap_trunk_references(ptr_refs, out)
            }()
        }
        if v.transformer_name != "" {
            let mutable out_1 = opts.with_type_mode(EMIT_TYPE).format_diff(v.value, ptrs)
            out_1 = &TextWrap { prefix: "Inverse(" + v.transformer_name + ", ", value: out_1, suffix: ")" }
            out = opts.format_type(v.type, out_1)
            return
        } else {
            {
                let k = v.type.kind()
                when k is {
                    reflect::STRUCT | reflect::ARRAY | reflect::SLICE => {
                        out = opts.format_diff_list(v.records, k, ptrs)
                        out = opts.format_type(v.type, out)
                    }
                    reflect::MAP => {
                        let ptr_refs_1 = ptrs.push_pair(v.value_x, v.value_y, opts.diff_mode, false)
                        defer ptrs.pop()
                        out = opts.format_diff_list(v.records, k, ptrs)
                        out = wrap_trunk_references(ptr_refs_1, out)
                        out = opts.format_type(v.type, out)
                    }
                    reflect::PTR => {
                        let ptr_refs_2 = ptrs.push_pair(v.value_x, v.value_y, opts.diff_mode, false)
                        defer ptrs.pop()
                        out = opts.format_diff(v.value, ptrs)
                        out = wrap_trunk_references(ptr_refs_2, out)
                        out = &TextWrap { prefix: "&", value: out }
                    }
                    reflect::INTERFACE => {
                        out = opts.with_type_mode(EMIT_TYPE).format_diff(v.value, ptrs)
                    }
                    _ => {
                        panic(fmt::sprintf("%v cannot have children", k))
                    }
                }
            }
            out = out
            return
        }
    }()
    return out
}

function (mutable opts: FormatOptions).format_diff_list(mutable recs: [ReportRecord], k: reflect::Kind, ptrs: &PointerReferences) -> TextNode {
    let mutable name: string = ""
    let mutable format_key: (reflect::Value) -> string = nil
    when k is {
        reflect::STRUCT => {
            name = "field"
            opts = opts.with_type_mode(AUTO_TYPE)
            format_key = function(v: reflect::Value) -> string {
                return v.string()
            }
        }
        reflect::SLICE | reflect::ARRAY => {
            name = "element"
            opts = opts.with_type_mode(ELIDE_TYPE)
            format_key = function(_: reflect::Value) -> string {
                return ""
            }
        }
        reflect::MAP => {
            name = "entry"
            opts = opts.with_type_mode(ELIDE_TYPE)
            format_key = function(v_1: reflect::Value) -> string {
                return format_map_key(v_1, false, ptrs)
            }
        }
    }
    let mutable max_len = -1
    if opts.limit_verbosity {
        if opts.diff_mode == DIFF_IDENTICAL {
            max_len = ((1 << opts.verbosity()) >> 1) << 2
        } else {
            max_len = (1 << opts.verbosity()) << 1
        }
        opts.verbosity_level -= 1
    }
    when opts.diff_mode is {
        DIFF_IDENTICAL | DIFF_REMOVED | DIFF_INSERTED => {
            let mutable list: TextList = nil
            let mutable deferred_ellipsis: boolean = false
            for r in recs {
                if list.length() == max_len {
                    deferred_ellipsis = true
                    break
                }
                if k == reflect::STRUCT {
                    let mutable is_zero: boolean = false
                    when opts.diff_mode is {
                        DIFF_IDENTICAL => {
                            is_zero = r.value.value_x.is_zero() or r.value.value_y.is_zero()
                        }
                        DIFF_REMOVED => {
                            is_zero = r.value.value_x.is_zero()
                        }
                        DIFF_INSERTED => {
                            is_zero = r.value.value_y.is_zero()
                        }
                    }
                    if is_zero {
                        continue
                    }
                }
                if (r.value.num_ignored > 0) and ((r.value.num_same + r.value.num_diff) == 0) {
                    deferred_ellipsis = not ((k == reflect::SLICE) or (k == reflect::ARRAY))
                    if not deferred_ellipsis {
                        list.append_ellipsis(DiffStats {})
                    }
                    continue
                }
                {
                    let out = opts.format_diff(r.value, ptrs)
                    if out != nil {
                        list = list.appending(TextRecord { key: format_key(r.key), value: out })
                    }
                }
            }
            if deferred_ellipsis {
                list.append_ellipsis(DiffStats {})
            }
            return &TextWrap { prefix: "{", value: list, suffix: "}" }
        }
        DIFF_UNKNOWN => {
        }
        _ => {
            panic("invalid diff mode")
        }
    }
    let mutable num_diffs: integer = 0
    let mutable list_1: TextList = nil
    let mutable keys: [reflect::Value] = nil
    let groups = coalesce_adjacent_records(name, recs)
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
            while (num_lo < NUM_CONTEXT_RECORDS) and ((num_lo + num_hi) < num_equal) and (i != 0) {
                {
                    let r_1 = recs[num_lo].value
                    if (r_1.num_ignored > 0) and ((r_1.num_same + r_1.num_diff) == 0) {
                        break
                    }
                }
                num_lo += 1
            }
            while (num_hi < NUM_CONTEXT_RECORDS) and ((num_lo + num_hi) < num_equal) and (i != (groups.length() - 1)) {
                {
                    let r_2 = recs[num_equal - num_hi - 1].value
                    if (r_2.num_ignored > 0) and ((r_2.num_same + r_2.num_diff) == 0) {
                        break
                    }
                }
                num_hi += 1
            }
            if ((num_equal - (num_lo + num_hi)) == 1) and (ds.num_ignored == 0) {
                num_hi += 1
            }
            for r_3 in recs[..<num_lo] {
                let out_1 = opts.with_diff_mode(DIFF_IDENTICAL).format_diff(r_3.value, ptrs)
                list_1 = list_1.appending(TextRecord { key: format_key(r_3.key), value: out_1 })
                keys = keys.appending(r_3.key)
            }
            if num_equal > (num_lo + num_hi) {
                ds.num_identical -= num_lo + num_hi
                list_1.append_ellipsis(ds)
                while keys.length() < list_1.length() {
                    keys = keys.appending(reflect::Value {})
                }
            }
            for r_4 in recs[num_equal - num_hi..<num_equal] {
                let out_2 = opts.with_diff_mode(DIFF_IDENTICAL).format_diff(r_4.value, ptrs)
                list_1 = list_1.appending(TextRecord { key: format_key(r_4.key), value: out_2 })
                keys = keys.appending(r_4.key)
            }
            recs = recs[num_equal..]
            continue
        }
        for r_5 in recs[..<ds.num_diff()] {
            when {
                opts.can_format_diff_slice(r_5.value) => {
                    let out_3 = opts.format_diff_slice(r_5.value)
                    list_1 = list_1.appending(TextRecord { key: format_key(r_5.key), value: out_3 })
                    keys = keys.appending(r_5.key)
                }
                (r_5.value.num_children == r_5.value.max_depth) => {
                    let mutable outx = opts.with_diff_mode(DIFF_REMOVED).format_diff(r_5.value, ptrs)
                    let mutable outy = opts.with_diff_mode(DIFF_INSERTED).format_diff(r_5.value, ptrs)
                    {
                        let mutable i_1 = 0
                        while (i_1 <= MAX_VERBOSITY_PRESET) and (outx != nil) and (outy != nil) and outx.equal(outy) {
                            let opts2 = verbosity_preset(opts, i_1)
                            outx = opts2.with_diff_mode(DIFF_REMOVED).format_diff(r_5.value, ptrs)
                            outy = opts2.with_diff_mode(DIFF_INSERTED).format_diff(r_5.value, ptrs)
                            i_1 += 1
                        }
                    }
                    if outx != nil {
                        list_1 = list_1.appending(TextRecord { diff: DIFF_REMOVED, key: format_key(r_5.key), value: outx })
                        keys = keys.appending(r_5.key)
                    }
                    if outy != nil {
                        list_1 = list_1.appending(TextRecord { diff: DIFF_INSERTED, key: format_key(r_5.key), value: outy })
                        keys = keys.appending(r_5.key)
                    }
                }
                _ => {
                    let out_4 = opts.format_diff(r_5.value, ptrs)
                    list_1 = list_1.appending(TextRecord { key: format_key(r_5.key), value: out_4 })
                    keys = keys.appending(r_5.key)
                }
            }
        }
        recs = recs[ds.num_diff()..]
        num_diffs += ds.num_diff()
    }
    if max_group.is_zero() {
        assert(recs.length() == 0)
    } else {
        list_1.append_ellipsis(max_group)
        while keys.length() < list_1.length() {
            keys = keys.appending(reflect::Value {})
        }
    }
    assert(list_1.length() == keys.length())
    if k == reflect::MAP {
        let mutable ambiguous: boolean = false
        let mutable seen_keys = ({string: reflect::Value})::new()
        for (i_2, curr_key) in keys {
            if curr_key.is_valid() {
                let str_key = list_1[i_2].key
                let (prev_key, seen) = seen_keys[str_key]
                if seen and prev_key.can_interface() and curr_key.can_interface() {
                    ambiguous = prev_key.interface() != curr_key.interface()
                    if ambiguous {
                        break
                    }
                }
                seen_keys[str_key] = curr_key
            }
        }
        if ambiguous {
            for (i_3, k_1) in keys {
                if k_1.is_valid() {
                    list_1[i_3].key = format_map_key(k_1, true, ptrs)
                }
            }
        }
    }
    return &TextWrap { prefix: "{", value: list_1, suffix: "}" }
}

// coalesceAdjacentRecords coalesces the list of records into groups of
// adjacent equal, or unequal counts.
function coalesce_adjacent_records(name: string, recs: [ReportRecord]) -> [DiffStats] {
    let mutable groups: [DiffStats] = nil
    _ = groups
    let mutable prev_case: integer = 0
    let last_stats = function(i: integer) -> &DiffStats {
        if prev_case != i {
            groups = groups.appending(DiffStats { name: name })
            prev_case = i
        }
        return &groups[groups.length() - 1]
    }
    for r in recs {
        {
            let rv = r.value
            when {
                ((rv.num_ignored > 0) and ((rv.num_same + rv.num_diff) == 0)) => {
                    last_stats(1).num_ignored += 1
                }
                (rv.num_diff == 0) => {
                    last_stats(1).num_identical += 1
                }
                ((rv.num_diff > 0) and not rv.value_y.is_valid()) => {
                    last_stats(2).num_removed += 1
                }
                ((rv.num_diff > 0) and not rv.value_x.is_valid()) => {
                    last_stats(2).num_inserted += 1
                }
                _ => {
                    last_stats(2).num_modified += 1
                }
            }
        }
    }
    return groups
}
