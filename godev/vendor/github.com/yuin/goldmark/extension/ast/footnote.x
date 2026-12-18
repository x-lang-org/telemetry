module ast

import fmt
import "github.com/yuin/goldmark/ast" as gast

// A FootnoteLink struct represents a link to a footnote of Markdown
// (PHP Markdown Extra) text.
export struct FootnoteLink {
    export gast::BaseInline,
    export index: integer `json:"Index" xml:"Index,xdefault"`,
    export ref_count: integer `json:"RefCount" xml:"RefCount,xdefault"`,
    export ref_index: integer `json:"RefIndex" xml:"RefIndex,xdefault"`,
}

// Dump implements Node.Dump.
export function (n: &FootnoteLink).dump(source: [byte], level: integer) {
    let mutable m = ({string: string})::new()
    m["Index"] = fmt::sprintf("%v", n.index)
    m["RefCount"] = fmt::sprintf("%v", n.ref_count)
    m["RefIndex"] = fmt::sprintf("%v", n.ref_index)
    gast::dump_helper(n, source, level, m, nil)
}

// KindFootnoteLink is a NodeKind of the FootnoteLink node.
export let kind_footnote_link = gast::new_node_kind("FootnoteLink")

// Kind implements Node.Kind.
export function (n: &FootnoteLink).kind() -> gast::NodeKind {
    return kind_footnote_link
}

// NewFootnoteLink returns a new FootnoteLink node.
export function new_footnote_link(index: integer) -> &FootnoteLink {
    return &FootnoteLink { index: index, ref_count: 0, ref_index: 0 }
}

// A FootnoteBacklink struct represents a link to a footnote of Markdown
// (PHP Markdown Extra) text.
export struct FootnoteBacklink {
    export gast::BaseInline,
    export index: integer `json:"Index" xml:"Index,xdefault"`,
    export ref_count: integer `json:"RefCount" xml:"RefCount,xdefault"`,
    export ref_index: integer `json:"RefIndex" xml:"RefIndex,xdefault"`,
}

// Dump implements Node.Dump.
export function (n: &FootnoteBacklink).dump(source: [byte], level: integer) {
    let mutable m = ({string: string})::new()
    m["Index"] = fmt::sprintf("%v", n.index)
    m["RefCount"] = fmt::sprintf("%v", n.ref_count)
    m["RefIndex"] = fmt::sprintf("%v", n.ref_index)
    gast::dump_helper(n, source, level, m, nil)
}

// KindFootnoteBacklink is a NodeKind of the FootnoteBacklink node.
export let kind_footnote_backlink = gast::new_node_kind("FootnoteBacklink")

// Kind implements Node.Kind.
export function (n: &FootnoteBacklink).kind() -> gast::NodeKind {
    return kind_footnote_backlink
}

// NewFootnoteBacklink returns a new FootnoteBacklink node.
export function new_footnote_backlink(index: integer) -> &FootnoteBacklink {
    return &FootnoteBacklink { index: index, ref_count: 0, ref_index: 0 }
}

// A Footnote struct represents a footnote of Markdown
// (PHP Markdown Extra) text.
export struct Footnote {
    export gast::BaseBlock,
    export ref: [byte] `json:"Ref" xml:"Ref,xdefault"`,
    export index: integer `json:"Index" xml:"Index,xdefault"`,
}

// Dump implements Node.Dump.
export function (n: &Footnote).dump(source: [byte], level: integer) {
    let mutable m = ({string: string})::new()
    m["Index"] = fmt::sprintf("%v", n.index)
    m["Ref"] = fmt::sprintf("%s", n.ref)
    gast::dump_helper(n, source, level, m, nil)
}

// KindFootnote is a NodeKind of the Footnote node.
export let kind_footnote = gast::new_node_kind("Footnote")

// Kind implements Node.Kind.
export function (n: &Footnote).kind() -> gast::NodeKind {
    return kind_footnote
}

// NewFootnote returns a new Footnote node.
export function new_footnote(ref: [byte]) -> &Footnote {
    return &Footnote { ref: ref, index: -1 }
}

// A FootnoteList struct represents footnotes of Markdown
// (PHP Markdown Extra) text.
export struct FootnoteList {
    export gast::BaseBlock,
    export count: integer `json:"Count" xml:"Count,xdefault"`,
}

// Dump implements Node.Dump.
export function (n: &FootnoteList).dump(source: [byte], level: integer) {
    let mutable m = ({string: string})::new()
    m["Count"] = fmt::sprintf("%v", n.count)
    gast::dump_helper(n, source, level, m, nil)
}

// KindFootnoteList is a NodeKind of the FootnoteList node.
export let kind_footnote_list = gast::new_node_kind("FootnoteList")

// Kind implements Node.Kind.
export function (n: &FootnoteList).kind() -> gast::NodeKind {
    return kind_footnote_list
}

// NewFootnoteList returns a new FootnoteList node.
export function new_footnote_list() -> &FootnoteList {
    return &FootnoteList { count: 0 }
}
