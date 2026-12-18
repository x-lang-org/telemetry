module parser

import "github.com/yuin/goldmark/ast"
import "github.com/yuin/goldmark/text"
import "github.com/yuin/goldmark/util"

let temporary_paragraph_key = new_context_key()

struct SetextHeadingParser {
    export HeadingConfig,
}

function matches_setext_heading_bar(line: [byte]) -> (byte, boolean) {
    let mutable start = 0
    let mutable end = line.length()
    let space = util::trim_left_length(line, ([byte]) { ' ' })
    if space > 3 {
        return (0, false)
    }
    start += space
    let level1 = util::trim_left_length(line[start..<end], ([byte]) { '=' })
    let mutable c = ('=' as byte)
    let mutable level2: integer = 0
    if level1 == 0 {
        level2 = util::trim_left_length(line[start..<end], ([byte]) { '-' })
        c = '-'
    }
    if util::is_space(line[end - 1]) {
        end -= util::trim_right_space_length(line[start..<end])
    }
    if not (((level1 > 0) and ((start + level1) == end)) or ((level2 > 0) and ((start + level2) == end))) {
        return (0, false)
    }
    return (c, true)
}

// NewSetextHeadingParser return a new BlockParser that can parse Setext headings.
export function new_setext_heading_parser(opts: [HeadingOption]...) -> BlockParser {
    let p = &SetextHeadingParser {}
    for o in opts {
        o.set_heading_option(&p.HeadingConfig)
    }
    return p
}

export function (b: &SetextHeadingParser).trigger() -> [byte] {
    return ([byte]) { '-', '=' }
}

export function (b: &SetextHeadingParser).open(parent: ast::Node, reader: text::Reader, pc: Context) -> (ast::Node, State) {
    let last = pc.last_opened_block().node
    if last == nil {
        return (nil, NO_CHILDREN)
    }
    let (paragraph, mutable ok) = try_as<&ast::Paragraph>(last)
    if not ok or (paragraph.parent() != parent) {
        return (nil, NO_CHILDREN)
    }
    let (line, segment) = reader.peek_line()
    let (c, _tmp) = matches_setext_heading_bar(line)
    ok = _tmp
    if not ok {
        return (nil, NO_CHILDREN)
    }
    let mutable level = 1
    if c == '-' {
        level = 2
    }
    let node = ast::new_heading(level)
    node.lines().append(segment)
    pc.set(temporary_paragraph_key, last)
    return (node, NO_CHILDREN | REQUIRE_PARAGRAPH)
}

export function (b: &SetextHeadingParser).continue(node: ast::Node, reader: text::Reader, pc: Context) -> State {
    return CLOSE
}

export function (b: &SetextHeadingParser).close(node: ast::Node, reader: text::Reader, pc: Context) {
    let heading = assert_as<&ast::Heading>(node)
    let mutable segment = node.lines().at(0)
    heading.lines().clear()
    let tmp = assert_as<&ast::Paragraph>(pc.get(temporary_paragraph_key))
    pc.set(temporary_paragraph_key, nil)
    if tmp.lines().len() == 0 {
        let next = heading.next_sibling()
        segment = segment.trim_left_space(reader.source())
        if (next == nil) or not ast::is_paragraph(next) {
            let para = ast::new_paragraph()
            para.lines().append(segment)
            heading.parent().insert_after(heading.parent(), heading, para)
        } else {
            assert_as<ast::Node>(next).lines().unshift(segment)
        }
        heading.parent().remove_child(heading.parent(), heading)
    } else {
        heading.set_lines(tmp.lines())
        heading.set_blank_previous_lines(tmp.has_blank_previous_lines())
        let tp = tmp.parent()
        if tp != nil {
            tp.remove_child(tp, tmp)
        }
    }
    if b.attribute {
        parse_last_line_attributes(node, reader, pc)
    }
    if b.auto_heading_id {
        let (id, ok) = node.attribute_string("id")
        if not ok {
            generate_auto_heading_id(heading, reader, pc)
        } else {
            pc.i_ds().put(assert_as<[byte]>(id))
        }
    }
}

export function (b: &SetextHeadingParser).can_interrupt_paragraph() -> boolean {
    return true
}

export function (b: &SetextHeadingParser).can_accept_indented_line() -> boolean {
    return false
}
