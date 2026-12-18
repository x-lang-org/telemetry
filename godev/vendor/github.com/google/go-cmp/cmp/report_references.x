// Copyright 2020, The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module cmp

import fmt
import reflect
import strings
import "github.com/google/go-cmp/cmp/internal/flags"
import "github.com/google/go-cmp/cmp/internal/value"

const POINTER_DELIM_PREFIX = "⟪"
const POINTER_DELIM_SUFFIX = "⟫"

// formatPointer prints the address of the pointer.
function format_pointer(p: value::Pointer, with_delims: boolean) -> string {
    let mutable v = p.uintptr()
    if flags::deterministic {
        v = 0xdeadf00f
    }
    if with_delims {
        return POINTER_DELIM_PREFIX + format_hex((v as uint64)) + POINTER_DELIM_SUFFIX
    }
    return format_hex((v as uint64))
}

// pointerReferences is a stack of pointers visited so far.
type PointerReferences = [[value::Pointer; 2]]

export function (ps: &PointerReferences).push_pair(mutable vx: reflect::Value, mutable vy: reflect::Value, d: DiffMode, deref: boolean) -> [value::Pointer; 2] {
    let mutable pp: [value::Pointer; 2] = ([value::Pointer; 2])::zero()
    _ = pp
    if deref and vx.is_valid() {
        vx = vx.addr()
    }
    if deref and vy.is_valid() {
        vy = vy.addr()
    }
    when d is {
        DIFF_UNKNOWN | DIFF_IDENTICAL => {
            pp = ([value::Pointer; 2]) { value::pointer_of(vx), value::pointer_of(vy) }
        }
        DIFF_REMOVED => {
            pp = ([value::Pointer; 2]) { value::pointer_of(vx), value::Pointer {} }
        }
        DIFF_INSERTED => {
            pp = ([value::Pointer; 2]) { value::Pointer {}, value::pointer_of(vy) }
        }
    }
    *ps = (*ps).appending(pp)
    return pp
}

export function (ps: &PointerReferences).push(v: reflect::Value) -> (value::Pointer, boolean) {
    let mutable p: value::Pointer = value::Pointer {}
    _ = p
    p = value::pointer_of(v)
    for pp in *ps {
        if (p == pp[0]) or (p == pp[1]) {
            return (p, true)
        }
    }
    *ps = (*ps).appending(([value::Pointer; 2]) { p, p })
    return (p, false)
}

export function (ps: &PointerReferences).pop() {
    *ps = (*ps)[..<(*ps).length() - 1]
}

// trunkReferences is metadata for a textNode indicating that the sub-tree
// represents the value for either pointer in a pair of references.
struct TrunkReferences {
    pp: [value::Pointer; 2],
}

// trunkReference is metadata for a textNode indicating that the sub-tree
// represents the value for the given pointer reference.
struct TrunkReference {
    p: value::Pointer,
}

// leafReference is metadata for a textNode indicating that the value is
// truncated as it refers to another part of the tree (i.e., a trunk).
struct LeafReference {
    p: value::Pointer,
}

function wrap_trunk_references(pp: [value::Pointer; 2], s: TextNode) -> TextNode {
    when {
        pp[0].is_nil() => {
            return &TextWrap { value: s, metadata: TrunkReference { p: pp[1] } }
        }
        pp[1].is_nil() => {
            return &TextWrap { value: s, metadata: TrunkReference { p: pp[0] } }
        }
        (pp[0] == pp[1]) => {
            return &TextWrap { value: s, metadata: TrunkReference { p: pp[0] } }
        }
        _ => {
            return &TextWrap { value: s, metadata: TrunkReferences { pp: pp } }
        }
    }
}

function wrap_trunk_reference(p: value::Pointer, print_address: boolean, s: TextNode) -> TextNode {
    let mutable prefix: string = ""
    if print_address {
        prefix = format_pointer(p, true)
    }
    return &TextWrap { prefix: prefix, value: s, metadata: TrunkReference { p: p } }
}

function make_leaf_reference(p: value::Pointer, print_address: boolean) -> TextNode {
    let out = &TextWrap { prefix: "(", value: text_ellipsis, suffix: ")" }
    let mutable prefix: string = ""
    if print_address {
        prefix = format_pointer(p, true)
    }
    return &TextWrap { prefix: prefix, value: out, metadata: LeafReference { p: p } }
}

// resolveReferences walks the textNode tree searching for any leaf reference
// metadata and resolves each against the corresponding trunk references.
// Since pointer addresses in memory are not particularly readable to the user,
// it replaces each pointer value with an arbitrary and unique reference ID.
function resolve_references(s: TextNode) {
    let mutable walk_nodes: (TextNode, (TextNode) -> unit) -> unit = nil
    walk_nodes = function(s_1: TextNode, f: (TextNode) -> unit) {
        f(s_1)
        when s_1 is {
            &TextWrap as s_2 => {
                walk_nodes(s_2.value, f)
            }
            TextList as s_2 => {
                for r in s_2 {
                    walk_nodes(r.value, f)
                }
            }
        }
    }
    let mutable trunks: [&TextWrap] = nil
    let mutable leaves: [&TextWrap] = nil
    walk_nodes(s, function(s_3: TextNode) {
        {
            let (s_4, ok) = try_as<&TextWrap>(s_3)
            if ok {
                when s_4.metadata is {
                    LeafReference => {
                        leaves = leaves.appending(s_4)
                    }
                    TrunkReference | TrunkReferences => {
                        trunks = trunks.appending(s_4)
                    }
                }
            }
        }
    })
    if leaves.length() == 0 {
        return
    }
    let mutable leaf_ptrs = ({value::Pointer: boolean})::new()
    for leaf in leaves {
        leaf_ptrs[assert_as<LeafReference>(leaf.metadata).p] = true
    }
    let mutable paired_trunk_ptrs = ({value::Pointer: value::Pointer})::new()
    let unpair = function(p: value::Pointer) {
        if not paired_trunk_ptrs[p].is_nil() {
            paired_trunk_ptrs[paired_trunk_ptrs[p]] = value::Pointer {}
        }
        paired_trunk_ptrs[p] = value::Pointer {}
    }
    for trunk in trunks {
        when trunk.metadata is {
            TrunkReference as p_1 => {
                unpair(p_1.p)
            }
            TrunkReferences as p_1 => {
                let (p0, ok0) = paired_trunk_ptrs[p_1.pp[0]]
                let (p1, ok1) = paired_trunk_ptrs[p_1.pp[1]]
                when {
                    (not ok0 and not ok1) => {
                        paired_trunk_ptrs[p_1.pp[0]] = p_1.pp[1]
                        paired_trunk_ptrs[p_1.pp[1]] = p_1.pp[0]
                    }
                    (ok0 and ok1 and (p0 == p_1.pp[1]) and (p1 == p_1.pp[0])) => {
                    }
                    _ => {
                        unpair(p_1.pp[0])
                        unpair(p_1.pp[1])
                    }
                }
            }
        }
    }
    let mutable next_id: uint = 0
    let mutable ptr_i_ds = ({value::Pointer: uint})::new()
    let new_id = function() -> uint {
        let id = next_id
        next_id += 1
        return id
    }
    for trunk_1 in trunks {
        when trunk_1.metadata is {
            TrunkReference as p_2 => {
                {
                    let print_1 = leaf_ptrs[p_2.p]
                    if print_1 {
                        let (mutable id_1, ok_1) = ptr_i_ds[p_2.p]
                        if not ok_1 {
                            id_1 = new_id()
                            ptr_i_ds[p_2.p] = id_1
                        }
                        trunk_1.prefix = update_reference_prefix(trunk_1.prefix, format_reference(id_1))
                    }
                }
            }
            TrunkReferences as p_2 => {
                let print0 = leaf_ptrs[p_2.pp[0]]
                let print1 = leaf_ptrs[p_2.pp[1]]
                if print0 or print1 {
                    let (mutable id0, ok0_1) = ptr_i_ds[p_2.pp[0]]
                    let (mutable id1, ok1_1) = ptr_i_ds[p_2.pp[1]]
                    let is_pair = (paired_trunk_ptrs[p_2.pp[0]] == p_2.pp[1]) and (paired_trunk_ptrs[p_2.pp[1]] == p_2.pp[0])
                    if is_pair {
                        let mutable id_2: uint = 0
                        assert(ok0_1 == ok1_1)
                        if ok0_1 {
                            assert(id0 == id1)
                            id_2 = id0
                        } else {
                            id_2 = new_id()
                            ptr_i_ds[p_2.pp[0]] = id_2
                            ptr_i_ds[p_2.pp[1]] = id_2
                        }
                        trunk_1.prefix = update_reference_prefix(trunk_1.prefix, format_reference(id_2))
                    } else {
                        if print0 and not ok0_1 {
                            id0 = new_id()
                            ptr_i_ds[p_2.pp[0]] = id0
                        }
                        if print1 and not ok1_1 {
                            id1 = new_id()
                            ptr_i_ds[p_2.pp[1]] = id1
                        }
                        when {
                            (print0 and print1) => {
                                trunk_1.prefix = update_reference_prefix(trunk_1.prefix, format_reference(id0) + "," + format_reference(id1))
                            }
                            print0 => {
                                trunk_1.prefix = update_reference_prefix(trunk_1.prefix, format_reference(id0))
                            }
                            print1 => {
                                trunk_1.prefix = update_reference_prefix(trunk_1.prefix, format_reference(id1))
                            }
                        }
                    }
                }
            }
        }
    }
    for leaf_1 in leaves {
        {
            let (mutable id_3, ok_2) = ptr_i_ds[assert_as<LeafReference>(leaf_1.metadata).p]
            if ok_2 {
                leaf_1.prefix = update_reference_prefix(leaf_1.prefix, format_reference(id_3))
            }
        }
    }
}

function format_reference(id: uint) -> string {
    return fmt::sprintf("ref#%d", id)
}

function update_reference_prefix(prefix: string, ref: string) -> string {
    if prefix == "" {
        return POINTER_DELIM_PREFIX + ref + POINTER_DELIM_SUFFIX
    }
    let suffix = strings::trim_prefix(prefix, POINTER_DELIM_PREFIX)
    return POINTER_DELIM_PREFIX + ref + ": " + suffix
}
