module ast

import fmt
import strings
import "github.com/yuin/goldmark/text" as textm

// A BaseBlock struct implements the Node interface partialliy.
export struct BaseBlock {
    export BaseNode,
    blank_previous_lines: boolean,
    lines_field: &textm::Segments,
}

// Type implements Node.Type
export function (b: &BaseBlock).type() -> NodeType {
    return TYPE_BLOCK
}

// IsRaw implements Node.IsRaw
export function (b: &BaseBlock).is_raw() -> boolean {
    return false
}

// HasBlankPreviousLines implements Node.HasBlankPreviousLines.
export function (b: &BaseBlock).has_blank_previous_lines() -> boolean {
    return b.blank_previous_lines
}

// SetBlankPreviousLines implements Node.SetBlankPreviousLines.
export function (mutable b: &BaseBlock).set_blank_previous_lines(v: boolean) {
    b.blank_previous_lines = v
}

// Lines implements Node.Lines
export function (mutable b: &BaseBlock).lines() -> &textm::Segments {
    if b.lines_field == nil {
        b.lines_field = textm::new_segments()
    }
    return b.lines_field
}

// SetLines implements Node.SetLines
export function (mutable b: &BaseBlock).set_lines(v: &textm::Segments) {
    b.lines_field = v
}

// A Document struct is a root node of Markdown text.
export struct Document {
    export BaseBlock,
    meta_field: {string: any},
}

// KindDocument is a NodeKind of the Document node.
export let kind_document = new_node_kind("Document")

// Dump implements Node.Dump .
export function (n: &Document).dump(source: [byte], level: integer) {
    dump_helper(n, source, level, nil, nil)
}

// Type implements Node.Type .
export function (n: &Document).type() -> NodeType {
    return TYPE_DOCUMENT
}

// Kind implements Node.Kind.
export function (n: &Document).kind() -> NodeKind {
    return kind_document
}

// OwnerDocument implements Node.OwnerDocument
export function (n: &Document).owner_document() -> &Document {
    return n
}

// Meta returns metadata of this document.
export function (mutable n: &Document).meta() -> {string: any} {
    if n.meta_field == nil {
        n.meta_field = ({string: any})::new()
    }
    return n.meta_field
}

// SetMeta sets given metadata to this document.
export function (mutable n: &Document).set_meta(meta: {string: any}) {
    if n.meta_field == nil {
        n.meta_field = ({string: any})::new()
    }
    for (k, v) in meta {
        n.meta_field[k] = v
    }
}

// AddMeta adds given metadata to this document.
export function (mutable n: &Document).add_meta(key: string, value: any) {
    if n.meta_field == nil {
        n.meta_field = ({string: any})::new()
    }
    n.meta_field[key] = value
}

// NewDocument returns a new Document node.
export function new_document() -> &Document {
    return &Document { BaseBlock: BaseBlock {}, meta_field: nil }
}

// A TextBlock struct is a node whose lines
// should be rendered without any containers.
export struct TextBlock {
    export BaseBlock,
}

// Dump implements Node.Dump .
export function (n: &TextBlock).dump(source: [byte], level: integer) {
    dump_helper(n, source, level, nil, nil)
}

// KindTextBlock is a NodeKind of the TextBlock node.
export let kind_text_block = new_node_kind("TextBlock")

// Kind implements Node.Kind.
export function (n: &TextBlock).kind() -> NodeKind {
    return kind_text_block
}

// NewTextBlock returns a new TextBlock node.
export function new_text_block() -> &TextBlock {
    return &TextBlock { BaseBlock: BaseBlock {} }
}

// A Paragraph struct represents a paragraph of Markdown text.
export struct Paragraph {
    export BaseBlock,
}

// Dump implements Node.Dump .
export function (n: &Paragraph).dump(source: [byte], level: integer) {
    dump_helper(n, source, level, nil, nil)
}

// KindParagraph is a NodeKind of the Paragraph node.
export let kind_paragraph = new_node_kind("Paragraph")

// Kind implements Node.Kind.
export function (n: &Paragraph).kind() -> NodeKind {
    return kind_paragraph
}

// NewParagraph returns a new Paragraph node.
export function new_paragraph() -> &Paragraph {
    return &Paragraph { BaseBlock: BaseBlock {} }
}

// IsParagraph returns true if the given node implements the Paragraph interface,
// otherwise false.
export function is_paragraph(node: Node) -> boolean {
    let (_, ok) = try_as<&Paragraph>(node)
    return ok
}

// A Heading struct represents headings like SetextHeading and ATXHeading.
export struct Heading {
    export BaseBlock,
    export level: integer `json:"Level" xml:"Level,xdefault"`,
}

// Dump implements Node.Dump .
export function (n: &Heading).dump(source: [byte], level: integer) {
    let m = ({string: string}) { "Level": fmt::sprintf("%d", n.level) }
    dump_helper(n, source, level, m, nil)
}

// KindHeading is a NodeKind of the Heading node.
export let kind_heading = new_node_kind("Heading")

// Kind implements Node.Kind.
export function (n: &Heading).kind() -> NodeKind {
    return kind_heading
}

// NewHeading returns a new Heading node.
export function new_heading(level: integer) -> &Heading {
    return &Heading { BaseBlock: BaseBlock {}, level: level }
}

// A ThematicBreak struct represents a thematic break of Markdown text.
export struct ThematicBreak {
    export BaseBlock,
}

// Dump implements Node.Dump .
export function (n: &ThematicBreak).dump(source: [byte], level: integer) {
    dump_helper(n, source, level, nil, nil)
}

// KindThematicBreak is a NodeKind of the ThematicBreak node.
export let kind_thematic_break = new_node_kind("ThematicBreak")

// Kind implements Node.Kind.
export function (n: &ThematicBreak).kind() -> NodeKind {
    return kind_thematic_break
}

// NewThematicBreak returns a new ThematicBreak node.
export function new_thematic_break() -> &ThematicBreak {
    return &ThematicBreak { BaseBlock: BaseBlock {} }
}

// A CodeBlock interface represents an indented code block of Markdown text.
export struct CodeBlock {
    export BaseBlock,
}

// IsRaw implements Node.IsRaw.
export function (n: &CodeBlock).is_raw() -> boolean {
    return true
}

// Dump implements Node.Dump .
export function (n: &CodeBlock).dump(source: [byte], level: integer) {
    dump_helper(n, source, level, nil, nil)
}

// KindCodeBlock is a NodeKind of the CodeBlock node.
export let kind_code_block = new_node_kind("CodeBlock")

// Kind implements Node.Kind.
export function (n: &CodeBlock).kind() -> NodeKind {
    return kind_code_block
}

// NewCodeBlock returns a new CodeBlock node.
export function new_code_block() -> &CodeBlock {
    return &CodeBlock { BaseBlock: BaseBlock {} }
}

// A FencedCodeBlock struct represents a fenced code block of Markdown text.
export struct FencedCodeBlock {
    export BaseBlock,
    export info: &Text `json:"Info" xml:"Info,xdefault"`,
    language_field: [byte],
}

// Language returns an language in an info string.
// Language returns nil if this node does not have an info string.
export function (mutable n: &FencedCodeBlock).language(source: [byte]) -> [byte] {
    if (n.language_field == nil) and (n.info != nil) {
        let segment = n.info.segment
        let info = segment.value(source)
        let mutable i = 0
        while i < info.length() {
            if info[i] == ' ' {
                break
            }
            i += 1
        }
        n.language_field = info[..<i]
    }
    return n.language_field
}

// IsRaw implements Node.IsRaw.
export function (n: &FencedCodeBlock).is_raw() -> boolean {
    return true
}

// Dump implements Node.Dump .
export function (n: &FencedCodeBlock).dump(source: [byte], level: integer) {
    let mutable m = ({string: string})::new()
    if n.info != nil {
        m["Info"] = fmt::sprintf("\"%s\"", n.info.text(source))
    }
    dump_helper(n, source, level, m, nil)
}

// KindFencedCodeBlock is a NodeKind of the FencedCodeBlock node.
export let kind_fenced_code_block = new_node_kind("FencedCodeBlock")

// Kind implements Node.Kind.
export function (n: &FencedCodeBlock).kind() -> NodeKind {
    return kind_fenced_code_block
}

// NewFencedCodeBlock return a new FencedCodeBlock node.
export function new_fenced_code_block(info: &Text) -> &FencedCodeBlock {
    return &FencedCodeBlock { BaseBlock: BaseBlock {}, info: info }
}

// A Blockquote struct represents an blockquote block of Markdown text.
export struct Blockquote {
    export BaseBlock,
}

// Dump implements Node.Dump .
export function (n: &Blockquote).dump(source: [byte], level: integer) {
    dump_helper(n, source, level, nil, nil)
}

// KindBlockquote is a NodeKind of the Blockquote node.
export let kind_blockquote = new_node_kind("Blockquote")

// Kind implements Node.Kind.
export function (n: &Blockquote).kind() -> NodeKind {
    return kind_blockquote
}

// NewBlockquote returns a new Blockquote node.
export function new_blockquote() -> &Blockquote {
    return &Blockquote { BaseBlock: BaseBlock {} }
}

// A List struct represents a list of Markdown text.
export struct List {
    export BaseBlock,
    export marker: byte `json:"Marker" xml:"Marker,xdefault"`,
    export is_tight: boolean `json:"IsTight" xml:"IsTight,xdefault"`,
    export start: integer `json:"Start" xml:"Start,xdefault"`,
}

// IsOrdered returns true if this list is an ordered list, otherwise false.
export function (l: &List).is_ordered() -> boolean {
    return (l.marker == '.') or (l.marker == ')')
}

// CanContinue returns true if this list can continue with
// the given mark and a list type, otherwise false.
export function (l: &List).can_continue(marker: byte, is_ordered: boolean) -> boolean {
    return (marker == l.marker) and (is_ordered == l.is_ordered())
}

// Dump implements Node.Dump.
export function (l: &List).dump(source: [byte], level: integer) {
    let mutable m = ({string: string}) { "Ordered": fmt::sprintf("%v", l.is_ordered()), "Marker": fmt::sprintf("%c", l.marker), "Tight": fmt::sprintf("%v", l.is_tight) }
    if l.is_ordered() {
        m["Start"] = fmt::sprintf("%d", l.start)
    }
    dump_helper(l, source, level, m, nil)
}

// KindList is a NodeKind of the List node.
export let kind_list = new_node_kind("List")

// Kind implements Node.Kind.
export function (l: &List).kind() -> NodeKind {
    return kind_list
}

// NewList returns a new List node.
export function new_list(marker: byte) -> &List {
    return &List { BaseBlock: BaseBlock {}, marker: marker, is_tight: true }
}

// A ListItem struct represents a list item of Markdown text.
export struct ListItem {
    export BaseBlock,
    export offset: integer `json:"Offset" xml:"Offset,xdefault"`,
}

// Dump implements Node.Dump.
export function (n: &ListItem).dump(source: [byte], level: integer) {
    let m = ({string: string}) { "Offset": fmt::sprintf("%d", n.offset) }
    dump_helper(n, source, level, m, nil)
}

// KindListItem is a NodeKind of the ListItem node.
export let kind_list_item = new_node_kind("ListItem")

// Kind implements Node.Kind.
export function (n: &ListItem).kind() -> NodeKind {
    return kind_list_item
}

// NewListItem returns a new ListItem node.
export function new_list_item(offset: integer) -> &ListItem {
    return &ListItem { BaseBlock: BaseBlock {}, offset: offset }
}

// HTMLBlockType represents kinds of an html blocks.
// See https://spec.commonmark.org/0.30/#html-blocks
export type HTMLBlockType = integer

// HTMLBlockType1 represents type 1 html blocks
export const HTML_BLOCK_TYPE1: HTMLBlockType = 0 + 1
// HTMLBlockType2 represents type 2 html blocks
export const HTML_BLOCK_TYPE2: HTMLBlockType = 1 + 1
// HTMLBlockType3 represents type 3 html blocks
export const HTML_BLOCK_TYPE3: HTMLBlockType = 2 + 1
// HTMLBlockType4 represents type 4 html blocks
export const HTML_BLOCK_TYPE4: HTMLBlockType = 3 + 1
// HTMLBlockType5 represents type 5 html blocks
export const HTML_BLOCK_TYPE5: HTMLBlockType = 4 + 1
// HTMLBlockType6 represents type 6 html blocks
export const HTML_BLOCK_TYPE6: HTMLBlockType = 5 + 1
// HTMLBlockType7 represents type 7 html blocks
export const HTML_BLOCK_TYPE7: HTMLBlockType = 6 + 1

// An HTMLBlock struct represents an html block of Markdown text.
export struct HTMLBlock {
    export BaseBlock,
    export html_block_type: HTMLBlockType `json:"HTMLBlockType" xml:"HTMLBlockType,xdefault"`,
    export closure_line: textm::Segment `json:"ClosureLine" xml:"ClosureLine,xdefault"`,
}

// IsRaw implements Node.IsRaw.
export function (n: &HTMLBlock).is_raw() -> boolean {
    return true
}

// HasClosure returns true if this html block has a closure line,
// otherwise false.
export function (n: &HTMLBlock).has_closure() -> boolean {
    return n.closure_line.start >= 0
}

// Dump implements Node.Dump.
export function (n: &HTMLBlock).dump(source: [byte], level: integer) {
    let indent = strings::repeat("    ", level)
    fmt::printf("%s%s {\n", indent, "HTMLBlock")
    let indent2 = strings::repeat("    ", level + 1)
    fmt::printf("%sRawText: \"", indent2)
    {
        let mutable i = 0
        while i < n.lines().len() {
            let s = n.lines().at(i)
            fmt::print((source[s.start..<s.stop] as string))
            i += 1
        }
    }
    fmt::printf("\"\n")
    {
        let mutable c = n.first_child()
        while c != nil {
            c.dump(source, level + 1)
            c = c.next_sibling()
        }
    }
    if n.has_closure() {
        let cl = n.closure_line
        fmt::printf("%sClosure: \"%s\"\n", indent2, (cl.value(source) as string))
    }
    fmt::printf("%s}\n", indent)
}

// KindHTMLBlock is a NodeKind of the HTMLBlock node.
export let kind_html_block = new_node_kind("HTMLBlock")

// Kind implements Node.Kind.
export function (n: &HTMLBlock).kind() -> NodeKind {
    return kind_html_block
}

// NewHTMLBlock returns a new HTMLBlock node.
export function new_html_block(typ: HTMLBlockType) -> &HTMLBlock {
    return &HTMLBlock { BaseBlock: BaseBlock {}, html_block_type: typ, closure_line: textm::new_segment(-1, -1) }
}
