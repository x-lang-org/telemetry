// Copyright 2019, The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module cmp

import reflect

// valueNode represents a single node within a report, which is a
// structured representation of the value tree, containing information
// regarding which nodes are equal or not.
struct ValueNode {
    parent: &ValueNode,
    export type: reflect::Type `json:"Type" xml:"Type,xdefault"`,
    export value_x: reflect::Value `json:"ValueX" xml:"ValueX,xdefault"`,
    export value_y: reflect::Value `json:"ValueY" xml:"ValueY,xdefault"`,
    export num_same: integer `json:"NumSame" xml:"NumSame,xdefault"`,
    export num_diff: integer `json:"NumDiff" xml:"NumDiff,xdefault"`,
    export num_ignored: integer `json:"NumIgnored" xml:"NumIgnored,xdefault"`,
    export num_compared: integer `json:"NumCompared" xml:"NumCompared,xdefault"`,
    export num_transformed: integer `json:"NumTransformed" xml:"NumTransformed,xdefault"`,
    export num_children: integer `json:"NumChildren" xml:"NumChildren,xdefault"`,
    export max_depth: integer `json:"MaxDepth" xml:"MaxDepth,xdefault"`,
    export records: [ReportRecord] `json:"Records" xml:"Records,xdefault"`,
    export value: &ValueNode `json:"Value" xml:"Value,xdefault"`,
    export transformer_name: string `json:"TransformerName" xml:"TransformerName,xdefault"`,
}

struct ReportRecord {
    export key: reflect::Value `json:"Key" xml:"Key,xdefault"`,
    export value: &ValueNode `json:"Value" xml:"Value,xdefault"`,
}

export function (mutable parent: &ValueNode).push_step(ps: PathStep) -> &ValueNode {
    let mutable child: &ValueNode = nil
    _ = child
    let (vx, vy) = ps.values()
    child = &ValueNode { parent: parent, type: ps.type(), value_x: vx, value_y: vy }
    when ps is {
        StructField as s => {
            assert(parent.value == nil)
            parent.records = parent.records.appending(ReportRecord { key: reflect::value_of(s.name()), value: child })
        }
        SliceIndex => {
            assert(parent.value == nil)
            parent.records = parent.records.appending(ReportRecord { value: child })
        }
        MapIndex as s => {
            assert(parent.value == nil)
            parent.records = parent.records.appending(ReportRecord { key: s.key(), value: child })
        }
        Indirect => {
            assert((parent.value == nil) and (parent.records == nil))
            parent.value = child
        }
        TypeAssertion => {
            assert((parent.value == nil) and (parent.records == nil))
            parent.value = child
        }
        Transform as s => {
            assert((parent.value == nil) and (parent.records == nil))
            parent.value = child
            parent.transformer_name = s.name()
            parent.num_transformed += 1
        }
        _ => {
            assert(parent == nil)
        }
    }
    return child
}

export function (mutable r: &ValueNode).report(rs: Result) {
    assert(r.max_depth == 0)
    if rs.by_ignore() {
        r.num_ignored += 1
    } else {
        if rs.equal() {
            r.num_same += 1
        } else {
            r.num_diff += 1
        }
    }
    assert((r.num_same + r.num_diff + r.num_ignored) == 1)
    if rs.by_method() {
        r.num_compared += 1
    }
    if rs.by_func() {
        r.num_compared += 1
    }
    assert(r.num_compared <= 1)
}

export function (child: &ValueNode).pop_step() -> &ValueNode {
    let mutable parent: &ValueNode = nil
    _ = parent
    if child.parent == nil {
        return nil
    }
    parent = child.parent
    parent.num_same += child.num_same
    parent.num_diff += child.num_diff
    parent.num_ignored += child.num_ignored
    parent.num_compared += child.num_compared
    parent.num_transformed += child.num_transformed
    parent.num_children += child.num_children + 1
    if parent.max_depth < (child.max_depth + 1) {
        parent.max_depth = child.max_depth + 1
    }
    return parent
}
