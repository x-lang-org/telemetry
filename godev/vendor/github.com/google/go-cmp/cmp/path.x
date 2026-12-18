// Copyright 2017, The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module cmp

import fmt
import reflect
import strings
import unicode
import unicode.utf8
import "github.com/google/go-cmp/cmp/internal/value"

// Path is a list of [PathStep] describing the sequence of operations to get
// from some root type to the current position in the value tree.
// The first Path element is always an operation-less [PathStep] that exists
// simply to identify the initial type.
//
// When traversing structs with embedded structs, the embedded struct will
// always be accessed as a field before traversing the fields of the
// embedded struct themselves. That is, an exported field from the
// embedded struct will never be accessed directly from the parent struct.
export type Path = [PathStep]

// PathStep is a union-type for specific operations to traverse
// a value's tree structure. Users of this package never need to implement
// these types as values of this type will be returned by this package.
//
// Implementations of this interface:
//   - [StructField]
//   - [SliceIndex]
//   - [MapIndex]
//   - [Indirect]
//   - [TypeAssertion]
//   - [Transform]
export interface PathStep {
    function string() -> string
    function type() -> reflect::Type
    function values() -> (reflect::Value, reflect::Value)
}

let _: PathStep = StructField {}
let _: PathStep = SliceIndex {}
let _: PathStep = MapIndex {}
let _: PathStep = Indirect {}
let _: PathStep = TypeAssertion {}
let _: PathStep = Transform {}

function (pa: &Path).push_1(s: PathStep) {
    *pa = (*pa).appending(s)
}

function (pa: &Path).pop_1() {
    *pa = (*pa)[..<(*pa).length() - 1]
}

// Last returns the last [PathStep] in the Path.
// If the path is empty, this returns a non-nil [PathStep]
// that reports a nil [PathStep.Type].
export function (pa: Path).last() -> PathStep {
    return pa.index(-1)
}

// Index returns the ith step in the Path and supports negative indexing.
// A negative index starts counting from the tail of the Path such that -1
// refers to the last step, -2 refers to the second-to-last step, and so on.
// If index is invalid, this returns a non-nil [PathStep]
// that reports a nil [PathStep.Type].
export function (pa: Path).index(mutable i: integer) -> PathStep {
    if i < 0 {
        i = pa.length() + i
    }
    if (i < 0) or (i >= pa.length()) {
        return PathStep_1 {}
    }
    return pa[i]
}

// String returns the simplified path to a node.
// The simplified path only contains struct field accesses.
//
// For example:
//
//	MyMap.MySlices.MyField
export function (pa: Path).string() -> string {
    let mutable ss: [string] = nil
    for s in pa {
        {
            let (_, ok) = try_as<StructField>(s)
            if ok {
                ss = ss.appending(s.string())
            }
        }
    }
    return strings::trim_prefix(strings::join(ss, ""), ".")
}

// GoString returns the path to a specific node using Go syntax.
//
// For example:
//
//	(*root.MyMap["key"].(*mypkg.MyStruct).MySlices)[2][3].MyField
export function (pa: Path).go_string() -> string {
    let mutable ss_pre: [string] = nil
    let mutable ss_post: [string] = nil
    let mutable num_indirect: integer = 0
    for (i, s) in pa {
        let mutable next_step: PathStep = nil
        if (i + 1) < pa.length() {
            next_step = pa[i + 1]
        }
        when s is {
            Indirect => {
                num_indirect += 1
                let (mutable p_pre, mutable p_post) = ("(", ")")
                when next_step is {
                    Indirect => {
                        continue
                    }
                    StructField => {
                        num_indirect -= 1
                    }
                    nil => {
                        (p_pre, p_post) = ("", "")
                    }
                }
                if num_indirect > 0 {
                    ss_pre = ss_pre.appending(p_pre + strings::repeat("*", num_indirect))
                    ss_post = ss_post.appending(p_post)
                }
                num_indirect = 0
                continue
            }
            Transform as s_1 => {
                ss_pre = ss_pre.appending(s_1.trans.name + "(")
                ss_post = ss_post.appending(")")
                continue
            }
        }
        ss_post = ss_post.appending(s.string())
    }
    {
        let (mutable i_1, mutable j) = (0, ss_pre.length() - 1)
        while i_1 < j {
            (ss_pre[i_1], ss_pre[j]) = (ss_pre[j], ss_pre[i_1])
            (i_1, j) = (i_1 + 1, j - 1)
        }
    }
    return strings::join(ss_pre, "") + strings::join(ss_post, "")
}

struct PathStep_1 {
    typ: reflect::Type,
    vx: reflect::Value,
    vy: reflect::Value,
}

export function (ps: PathStep_1).type() -> reflect::Type {
    return ps.typ
}

export function (ps: PathStep_1).values() -> (reflect::Value, reflect::Value) {
    return (ps.vx, ps.vy)
}

export function (ps: PathStep_1).string() -> string {
    if ps.typ == nil {
        return "<nil>"
    }
    let s = value::type_string(ps.typ, false)
    if (s == "") or strings::contains_any(s, "{}\n") {
        return "root"
    }
    return fmt::sprintf("{%s}", s)
}

// StructField is a [PathStep] that represents a struct field access
// on a field called [StructField.Name].
export struct StructField {
    private &StructField_1,
}

struct StructField_1 {
    private PathStep_1,
    name: string,
    idx: integer,
    unexported: boolean,
    may_force: boolean,
    paddr: boolean,
    pvx: reflect::Value,
    pvy: reflect::Value,
    field: reflect::StructField,
}

export function (sf: StructField).type() -> reflect::Type {
    return sf.typ
}

export function (sf: StructField).values() -> (reflect::Value, reflect::Value) {
    let mutable vx: reflect::Value = reflect::Value {}
    _ = vx
    let mutable vy: reflect::Value = reflect::Value {}
    _ = vy
    if not sf.unexported {
        return (sf.vx, sf.vy)
    }
    if sf.may_force {
        vx = retrieve_unexported_field(sf.pvx, sf.field, sf.paddr)
        vy = retrieve_unexported_field(sf.pvy, sf.field, sf.paddr)
        return (vx, vy)
    }
    return (sf.vx, sf.vy)
}

export function (sf: StructField).string() -> string {
    return fmt::sprintf(".%s", sf.StructField_1.name)
}

// Name is the field name.
export function (sf: StructField).name() -> string {
    return sf.StructField_1.name
}

// Index is the index of the field in the parent struct type.
// See [reflect.Type.Field].
export function (sf: StructField).index() -> integer {
    return sf.idx
}

// SliceIndex is a [PathStep] that represents an index operation on
// a slice or array at some index [SliceIndex.Key].
export struct SliceIndex {
    private &SliceIndex_1,
}

struct SliceIndex_1 {
    private PathStep_1,
    xkey: integer,
    ykey: integer,
    is_slice: boolean,
}

export function (si: SliceIndex).type() -> reflect::Type {
    return si.typ
}

export function (si: SliceIndex).values() -> (reflect::Value, reflect::Value) {
    return (si.vx, si.vy)
}

export function (si: SliceIndex).string() -> string {
    when {
        (si.xkey == si.ykey) => {
            return fmt::sprintf("[%d]", si.xkey)
        }
        (si.ykey == -1) => {
            return fmt::sprintf("[%d->?]", si.xkey)
        }
        (si.xkey == -1) => {
            return fmt::sprintf("[?->%d]", si.ykey)
        }
        _ => {
            return fmt::sprintf("[%d->%d]", si.xkey, si.ykey)
        }
    }
}

// Key is the index key; it may return -1 if in a split state
export function (si: SliceIndex).key() -> integer {
    if si.xkey != si.ykey {
        return -1
    }
    return si.xkey
}

// SplitKeys are the indexes for indexing into slices in the
// x and y values, respectively. These indexes may differ due to the
// insertion or removal of an element in one of the slices, causing
// all of the indexes to be shifted. If an index is -1, then that
// indicates that the element does not exist in the associated slice.
//
// [SliceIndex.Key] is guaranteed to return -1 if and only if the indexes
// returned by SplitKeys are not the same. SplitKeys will never return -1 for
// both indexes.
export function (si: SliceIndex).split_keys() -> (integer, integer) {
    return (si.xkey, si.ykey)
}

// MapIndex is a [PathStep] that represents an index operation on a map at some index Key.
export struct MapIndex {
    private &MapIndex_1,
}

struct MapIndex_1 {
    private PathStep_1,
    key: reflect::Value,
}

export function (mi: MapIndex).type() -> reflect::Type {
    return mi.typ
}

export function (mi: MapIndex).values() -> (reflect::Value, reflect::Value) {
    return (mi.vx, mi.vy)
}

export function (mi: MapIndex).string() -> string {
    return fmt::sprintf("[%#v]", mi.MapIndex_1.key)
}

// Key is the value of the map key.
export function (mi: MapIndex).key() -> reflect::Value {
    return mi.MapIndex_1.key
}

// Indirect is a [PathStep] that represents pointer indirection on the parent type.
export struct Indirect {
    private &Indirect_1,
}

struct Indirect_1 {
    private PathStep_1,
}

export function (in: Indirect).type() -> reflect::Type {
    return in.typ
}

export function (in: Indirect).values() -> (reflect::Value, reflect::Value) {
    return (in.vx, in.vy)
}

export function (in: Indirect).string() -> string {
    return "*"
}

// TypeAssertion is a [PathStep] that represents a type assertion on an interface.
export struct TypeAssertion {
    private &TypeAssertion_1,
}

struct TypeAssertion_1 {
    private PathStep_1,
}

export function (ta: TypeAssertion).type() -> reflect::Type {
    return ta.typ
}

export function (ta: TypeAssertion).values() -> (reflect::Value, reflect::Value) {
    return (ta.vx, ta.vy)
}

export function (ta: TypeAssertion).string() -> string {
    return fmt::sprintf(".(%v)", value::type_string(ta.typ, false))
}

// Transform is a [PathStep] that represents a transformation
// from the parent type to the current type.
export struct Transform {
    private &Transform_1,
}

struct Transform_1 {
    private PathStep_1,
    trans: &Transformer,
}

export function (tf: Transform).type() -> reflect::Type {
    return tf.typ
}

export function (tf: Transform).values() -> (reflect::Value, reflect::Value) {
    return (tf.vx, tf.vy)
}

export function (tf: Transform).string() -> string {
    return fmt::sprintf("%s()", tf.trans.name)
}

// Name is the name of the [Transformer].
export function (tf: Transform).name() -> string {
    return tf.trans.name
}

// Func is the function pointer to the transformer function.
export function (tf: Transform).func() -> reflect::Value {
    return tf.trans.fnc
}

// Option returns the originally constructed [Transformer] option.
// The == operator can be used to detect the exact option used.
export function (tf: Transform).option() -> Option {
    return tf.trans
}

// pointerPath represents a dual-stack of pointers encountered when
// recursively traversing the x and y values. This data structure supports
// detection of cycles and determining whether the cycles are equal.
// In Go, cycles can occur via pointers, slices, and maps.
//
// The pointerPath uses a map to represent a stack; where descension into a
// pointer pushes the address onto the stack, and ascension from a pointer
// pops the address from the stack. Thus, when traversing into a pointer from
// reflect.Ptr, reflect.Slice element, or reflect.Map, we can detect cycles
// by checking whether the pointer has already been visited. The cycle detection
// uses a separate stack for the x and y values.
//
// If a cycle is detected we need to determine whether the two pointers
// should be considered equal. The definition of equality chosen by Equal
// requires two graphs to have the same structure. To determine this, both the
// x and y values must have a cycle where the previous pointers were also
// encountered together as a pair.
//
// Semantically, this is equivalent to augmenting Indirect, SliceIndex, and
// MapIndex with pointer information for the x and y values.
// Suppose px and py are two pointers to compare, we then search the
// Path for whether px was ever encountered in the Path history of x, and
// similarly so with py. If either side has a cycle, the comparison is only
// equal if both px and py have a cycle resulting from the same PathStep.
//
// Using a map as a stack is more performant as we can perform cycle detection
// in O(1) instead of O(N) where N is len(Path).
struct PointerPath {
    mx: {value::Pointer: value::Pointer},
    my: {value::Pointer: value::Pointer},
}

export function (mutable p: &PointerPath).init() {
    p.mx = ({value::Pointer: value::Pointer})::new()
    p.my = ({value::Pointer: value::Pointer})::new()
}

// Push indicates intent to descend into pointers vx and vy where
// visited reports whether either has been seen before. If visited before,
// equal reports whether both pointers were encountered together.
// Pop must be called if and only if the pointers were never visited.
//
// The pointers vx and vy must be a reflect.Ptr, reflect.Slice, or reflect.Map
// and be non-nil.
export function (mutable p: PointerPath).push(vx: reflect::Value, vy: reflect::Value) -> (boolean, boolean) {
    let mutable equal_1: boolean = false
    _ = equal_1
    let px = value::pointer_of(vx)
    let py = value::pointer_of(vy)
    let (_, ok1) = p.mx[px]
    let (_, ok2) = p.my[py]
    if ok1 or ok2 {
        equal_1 = (p.mx[px] == py) and (p.my[py] == px)
        return (equal_1, true)
    }
    p.mx[px] = py
    p.my[py] = px
    return (false, false)
}

// Pop ascends from pointers vx and vy.
export function (p: PointerPath).pop(vx: reflect::Value, vy: reflect::Value) {
    p.mx.remove(value::pointer_of(vx))
    p.my.remove(value::pointer_of(vy))
}

// isExported reports whether the identifier is exported.
function is_exported(id: string) -> boolean {
    let (r, _) = utf8::decode_rune_in_string(id)
    return unicode::is_upper(r)
}
