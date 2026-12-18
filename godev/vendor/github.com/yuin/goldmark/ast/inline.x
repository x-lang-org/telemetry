module ast

import fmt
import strings
import "github.com/yuin/goldmark/text" as textm
import "github.com/yuin/goldmark/util"

// A BaseInline struct implements the Node interface partialliy.
export struct BaseInline {
    export BaseNode,
}

// Type implements Node.Type
export function (b: &BaseInline).type() -> NodeType {
    return TYPE_INLINE
}

// IsRaw implements Node.IsRaw
export function (b: &BaseInline).is_raw() -> boolean {
    return false
}

// HasBlankPreviousLines implements Node.HasBlankPreviousLines.
export function (b: &BaseInline).has_blank_previous_lines() -> boolean {
    panic("can not call with inline nodes.")
}

// SetBlankPreviousLines implements Node.SetBlankPreviousLines.
export function (b: &BaseInline).set_blank_previous_lines(v: boolean) {
    panic("can not call with inline nodes.")
}

// Lines implements Node.Lines
export function (b: &BaseInline).lines() -> &textm::Segments {
    panic("can not call with inline nodes.")
}

// SetLines implements Node.SetLines
export function (b: &BaseInline).set_lines(v: &textm::Segments) {
    panic("can not call with inline nodes.")
}

// A Text struct represents a textual content of the Markdown text.
export struct Text {
    export BaseInline,
    export segment: textm::Segment `json:"Segment" xml:"Segment,xdefault"`,
    flags: uint8,
}

const TEXT_SOFT_LINE_BREAK = 1 << 0
const TEXT_HARD_LINE_BREAK = 1 << 1
const TEXT_RAW = 1 << 2
const TEXT_CODE = 1 << 3

function text_flags_string(flags: uint8) -> string {
    let mutable buf = ([string])::with_length(0)
    if (flags & TEXT_SOFT_LINE_BREAK) != 0 {
        buf = buf.appending("SoftLineBreak")
    }
    if (flags & TEXT_HARD_LINE_BREAK) != 0 {
        buf = buf.appending("HardLineBreak")
    }
    if (flags & TEXT_RAW) != 0 {
        buf = buf.appending("Raw")
    }
    if (flags & TEXT_CODE) != 0 {
        buf = buf.appending("Code")
    }
    return strings::join(buf, ", ")
}

// Inline implements Inline.Inline.
export function (n: &Text).inline() {
}

// SoftLineBreak returns true if this node ends with a new line,
// otherwise false.
export function (n: &Text).soft_line_break() -> boolean {
    return (n.flags & TEXT_SOFT_LINE_BREAK) != 0
}

// SetSoftLineBreak sets whether this node ends with a new line.
export function (mutable n: &Text).set_soft_line_break(v: boolean) {
    if v {
        n.flags |= TEXT_SOFT_LINE_BREAK
    } else {
        n.flags = n.flags & ~(TEXT_SOFT_LINE_BREAK as uint8)
    }
}

// IsRaw returns true if this text should be rendered without unescaping
// back slash escapes and resolving references.
export function (n: &Text).is_raw() -> boolean {
    return (n.flags & TEXT_RAW) != 0
}

// SetRaw sets whether this text should be rendered as raw contents.
export function (mutable n: &Text).set_raw(v: boolean) {
    if v {
        n.flags |= TEXT_RAW
    } else {
        n.flags = n.flags & ~(TEXT_RAW as uint8)
    }
}

// HardLineBreak returns true if this node ends with a hard line break.
// See https://spec.commonmark.org/0.30/#hard-line-breaks for details.
export function (n: &Text).hard_line_break() -> boolean {
    return (n.flags & TEXT_HARD_LINE_BREAK) != 0
}

// SetHardLineBreak sets whether this node ends with a hard line break.
export function (mutable n: &Text).set_hard_line_break(v: boolean) {
    if v {
        n.flags |= TEXT_HARD_LINE_BREAK
    } else {
        n.flags = n.flags & ~(TEXT_HARD_LINE_BREAK as uint8)
    }
}

// Merge merges a Node n into this node.
// Merge returns true if the given node has been merged, otherwise false.
export function (mutable n: &Text).merge(node: Node, source: [byte]) -> boolean {
    let (t, ok) = try_as<&Text>(node)
    if not ok {
        return false
    }
    if (n.segment.stop != t.segment.start) or (t.segment.padding != 0) or (source[n.segment.stop - 1] == '\n') or (t.is_raw() != n.is_raw()) {
        return false
    }
    n.segment.stop = t.segment.stop
    n.set_soft_line_break(t.soft_line_break())
    n.set_hard_line_break(t.hard_line_break())
    return true
}

// Text implements Node.Text.
export function (n: &Text).text(source: [byte]) -> [byte] {
    return n.segment.value(source)
}

// Dump implements Node.Dump.
export function (n: &Text).dump(source: [byte], level: integer) {
    let mutable fs = text_flags_string(n.flags)
    if fs.length() != 0 {
        fs = "(" + fs + ")"
    }
    fmt::printf("%sText%s: \"%s\"\n", strings::repeat("    ", level), fs, strings::trim_right((n.text(source) as string), "\n"))
}

// KindText is a NodeKind of the Text node.
export let kind_text = new_node_kind("Text")

// Kind implements Node.Kind.
export function (n: &Text).kind() -> NodeKind {
    return kind_text
}

// NewText returns a new Text node.
export function new_text() -> &Text {
    return &Text { BaseInline: BaseInline {} }
}

// NewTextSegment returns a new Text node with the given source position.
export function new_text_segment(v: textm::Segment) -> &Text {
    return &Text { BaseInline: BaseInline {}, segment: v }
}

// NewRawTextSegment returns a new Text node with the given source position.
// The new node should be rendered as raw contents.
export function new_raw_text_segment(v: textm::Segment) -> &Text {
    let t = &Text { BaseInline: BaseInline {}, segment: v }
    t.set_raw(true)
    return t
}

// MergeOrAppendTextSegment merges a given s into the last child of the parent if
// it can be merged, otherwise creates a new Text node and appends it to after current
// last child.
export function merge_or_append_text_segment(parent: Node, s: textm::Segment) {
    let last = parent.last_child()
    let (mutable t, ok) = try_as<&Text>(last)
    if ok and (t.segment.stop == s.start) and not t.soft_line_break() {
        t.segment = t.segment.with_stop(s.stop)
    } else {
        parent.append_child(parent, new_text_segment(s))
    }
}

// MergeOrReplaceTextSegment merges a given s into a previous sibling of the node n
// if a previous sibling of the node n is *Text, otherwise replaces Node n with s.
export function merge_or_replace_text_segment(parent: Node, n: Node, s: textm::Segment) {
    let prev = n.previous_sibling()
    {
        let (mutable t, ok) = try_as<&Text>(prev)
        if ok and (t.segment.stop == s.start) and not t.soft_line_break() {
            t.segment = t.segment.with_stop(s.stop)
            parent.remove_child(parent, n)
        } else {
            parent.replace_child(parent, n, new_text_segment(s))
        }
    }
}

// A String struct is a textual content that has a concrete value
export struct StringValue {
    export BaseInline,
    export value: [byte] `json:"Value" xml:"Value,xdefault"`,
    flags: uint8,
}

// Inline implements Inline.Inline.
export function (n: &StringValue).inline() {
}

// IsRaw returns true if this text should be rendered without unescaping
// back slash escapes and resolving references.
export function (n: &StringValue).is_raw() -> boolean {
    return (n.flags & TEXT_RAW) != 0
}

// SetRaw sets whether this text should be rendered as raw contents.
export function (mutable n: &StringValue).set_raw(v: boolean) {
    if v {
        n.flags |= TEXT_RAW
    } else {
        n.flags = n.flags & ~(TEXT_RAW as uint8)
    }
}

// IsCode returns true if this text should be rendered without any
// modifications.
export function (n: &StringValue).is_code() -> boolean {
    return (n.flags & TEXT_CODE) != 0
}

// SetCode sets whether this text should be rendered without any modifications.
export function (mutable n: &StringValue).set_code(v: boolean) {
    if v {
        n.flags |= TEXT_CODE
    } else {
        n.flags = n.flags & ~(TEXT_CODE as uint8)
    }
}

// Text implements Node.Text.
export function (n: &StringValue).text(source: [byte]) -> [byte] {
    return n.value
}

// Dump implements Node.Dump.
export function (n: &StringValue).dump(source: [byte], level: integer) {
    let mutable fs = text_flags_string(n.flags)
    if fs.length() != 0 {
        fs = "(" + fs + ")"
    }
    fmt::printf("%sString%s: \"%s\"\n", strings::repeat("    ", level), fs, strings::trim_right((n.value as string), "\n"))
}

// KindString is a NodeKind of the String node.
export let kind_string = new_node_kind("String")

// Kind implements Node.Kind.
export function (n: &StringValue).kind() -> NodeKind {
    return kind_string
}

// NewString returns a new String node.
export function new_string(v: [byte]) -> &StringValue {
    return &StringValue { value: v }
}

// A CodeSpan struct represents a code span of Markdown text.
export struct CodeSpan {
    export BaseInline,
}

// Inline implements Inline.Inline .
export function (n: &CodeSpan).inline() {
}

// IsBlank returns true if this node consists of spaces, otherwise false.
export function (n: &CodeSpan).is_blank(source: [byte]) -> boolean {
    {
        let mutable c = n.first_child()
        while c != nil {
            let text = assert_as<&Text>(c).segment
            if not util::is_blank(text.value(source)) {
                return false
            }
            c = c.next_sibling()
        }
    }
    return true
}

// Dump implements Node.Dump
export function (n: &CodeSpan).dump(source: [byte], level: integer) {
    dump_helper(n, source, level, nil, nil)
}

// KindCodeSpan is a NodeKind of the CodeSpan node.
export let kind_code_span = new_node_kind("CodeSpan")

// Kind implements Node.Kind.
export function (n: &CodeSpan).kind() -> NodeKind {
    return kind_code_span
}

// NewCodeSpan returns a new CodeSpan node.
export function new_code_span() -> &CodeSpan {
    return &CodeSpan { BaseInline: BaseInline {} }
}

// An Emphasis struct represents an emphasis of Markdown text.
export struct Emphasis {
    export BaseInline,
    export level: integer `json:"Level" xml:"Level,xdefault"`,
}

// Dump implements Node.Dump.
export function (n: &Emphasis).dump(source: [byte], level: integer) {
    let m = ({string: string}) { "Level": fmt::sprintf("%v", n.level) }
    dump_helper(n, source, level, m, nil)
}

// KindEmphasis is a NodeKind of the Emphasis node.
export let kind_emphasis = new_node_kind("Emphasis")

// Kind implements Node.Kind.
export function (n: &Emphasis).kind() -> NodeKind {
    return kind_emphasis
}

// NewEmphasis returns a new Emphasis node with the given level.
export function new_emphasis(level: integer) -> &Emphasis {
    return &Emphasis { BaseInline: BaseInline {}, level: level }
}

struct BaseLink {
    export BaseInline,
    export destination: [byte] `json:"Destination" xml:"Destination,xdefault"`,
    export title: [byte] `json:"Title" xml:"Title,xdefault"`,
}

// Inline implements Inline.Inline.
export function (n: &BaseLink).inline() {
}

// A Link struct represents a link of the Markdown text.
export struct Link {
    private BaseLink,
}

// Dump implements Node.Dump.
export function (n: &Link).dump(source: [byte], level: integer) {
    let mutable m = ({string: string})::new()
    m["Destination"] = (n.destination as string)
    m["Title"] = (n.title as string)
    dump_helper(n, source, level, m, nil)
}

// KindLink is a NodeKind of the Link node.
export let kind_link = new_node_kind("Link")

// Kind implements Node.Kind.
export function (n: &Link).kind() -> NodeKind {
    return kind_link
}

// NewLink returns a new Link node.
export function new_link() -> &Link {
    let c = &Link { BaseLink: BaseLink { BaseInline: BaseInline {} } }
    return c
}

// An Image struct represents an image of the Markdown text.
export struct Image {
    private BaseLink,
}

// Dump implements Node.Dump.
export function (n: &Image).dump(source: [byte], level: integer) {
    let mutable m = ({string: string})::new()
    m["Destination"] = (n.destination as string)
    m["Title"] = (n.title as string)
    dump_helper(n, source, level, m, nil)
}

// KindImage is a NodeKind of the Image node.
export let kind_image = new_node_kind("Image")

// Kind implements Node.Kind.
export function (n: &Image).kind() -> NodeKind {
    return kind_image
}

// NewImage returns a new Image node.
export function new_image(link: &Link) -> &Image {
    let mutable c = &Image { BaseLink: BaseLink { BaseInline: BaseInline {} } }
    c.destination = link.destination
    c.title = link.title
    {
        let mutable n = link.first_child()
        while n != nil {
            let next = n.next_sibling()
            link.remove_child(link, n)
            c.append_child(c, n)
            n = next
        }
    }
    return c
}

// AutoLinkType defines kind of auto links.
export type AutoLinkType = integer

// AutoLinkEmail indicates that an autolink is an email address.
export const AUTO_LINK_EMAIL: AutoLinkType = 0 + 1
// AutoLinkURL indicates that an autolink is a generic URL.
export const AUTO_LINK_URL: AutoLinkType = 1 + 1

// An AutoLink struct represents an autolink of the Markdown text.
export struct AutoLink {
    export BaseInline,
    export auto_link_type: AutoLinkType `json:"AutoLinkType" xml:"AutoLinkType,xdefault"`,
    export protocol: [byte] `json:"Protocol" xml:"Protocol,xdefault"`,
    value: &Text,
}

// Inline implements Inline.Inline.
export function (n: &AutoLink).inline() {
}

// Dump implements Node.Dump
export function (n: &AutoLink).dump(source: [byte], level: integer) {
    let segment = n.value.segment
    let m = ({string: string}) { "Value": (segment.value(source) as string) }
    dump_helper(n, source, level, m, nil)
}

// KindAutoLink is a NodeKind of the AutoLink node.
export let kind_auto_link = new_node_kind("AutoLink")

// Kind implements Node.Kind.
export function (n: &AutoLink).kind() -> NodeKind {
    return kind_auto_link
}

// URL returns an url of this node.
export function (n: &AutoLink).url(source: [byte]) -> [byte] {
    if n.protocol != nil {
        let s = n.value.segment
        let mutable ret = ([byte])::with_capacity(n.protocol.length() + s.len() + 3)
        ret = ret.extend(n.protocol)
        ret = ret.appending_all([':', '/', '/'])
        ret = ret.extend(n.value.text(source))
        return ret
    }
    return n.value.text(source)
}

// Label returns a label of this node.
export function (n: &AutoLink).label(source: [byte]) -> [byte] {
    return n.value.text(source)
}

// NewAutoLink returns a new AutoLink node.
export function new_auto_link(typ: AutoLinkType, value: &Text) -> &AutoLink {
    return &AutoLink { BaseInline: BaseInline {}, value: value, auto_link_type: typ }
}

// A RawHTML struct represents an inline raw HTML of the Markdown text.
export struct RawHTML {
    export BaseInline,
    export segments: &textm::Segments `json:"Segments" xml:"Segments,xdefault"`,
}

// Inline implements Inline.Inline.
export function (n: &RawHTML).inline() {
}

// Dump implements Node.Dump.
export function (n: &RawHTML).dump(source: [byte], level: integer) {
    let mutable m = ({string: string})::new()
    let mutable t = ([string])::with_length(0)
    {
        let mutable i = 0
        while i < n.segments.len() {
            let segment = n.segments.at(i)
            t = t.appending((segment.value(source) as string))
            i += 1
        }
    }
    m["RawText"] = strings::join(t, "")
    dump_helper(n, source, level, m, nil)
}

// KindRawHTML is a NodeKind of the RawHTML node.
export let kind_raw_html = new_node_kind("RawHTML")

// Kind implements Node.Kind.
export function (n: &RawHTML).kind() -> NodeKind {
    return kind_raw_html
}

// NewRawHTML returns a new RawHTML node.
export function new_raw_html() -> &RawHTML {
    return &RawHTML { segments: textm::new_segments() }
}
