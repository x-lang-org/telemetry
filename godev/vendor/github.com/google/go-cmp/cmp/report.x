// Copyright 2017, The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

module cmp

// defaultReporter implements the reporter interface.
//
// As Equal serially calls the PushStep, Report, and PopStep methods, the
// defaultReporter constructs a tree-based representation of the compared value
// and the result of each comparison (see valueNode).
//
// When the String method is called, the FormatDiff method transforms the
// valueNode tree into a textNode tree, which is a tree-based representation
// of the textual output (see textNode).
//
// Lastly, the textNode.String method produces the final report as a string.
struct DefaultReporter {
    root: &ValueNode,
    curr: &ValueNode,
}

export function (mutable r: &DefaultReporter).push_step(ps: PathStep) {
    r.curr = r.curr.push_step(ps)
    if r.root == nil {
        r.root = r.curr
    }
}

export function (r: &DefaultReporter).report(rs: Result) {
    r.curr.report(rs)
}

export function (mutable r: &DefaultReporter).pop_step() {
    r.curr = r.curr.pop_step()
}

// String provides a full report of the differences detected as a structured
// literal in pseudo-Go syntax. String may only be called after the entire tree
// has been traversed.
export function (r: &DefaultReporter).string() -> string {
    assert((r.root != nil) and (r.curr == nil))
    if r.root.num_diff == 0 {
        return ""
    }
    let ptrs = new(PointerReferences)
    let text = FormatOptions {}.format_diff(r.root, ptrs)
    resolve_references(text)
    return text.string()
}

function assert(ok: boolean) {
    if not ok {
        panic("assertion failure")
    }
}
