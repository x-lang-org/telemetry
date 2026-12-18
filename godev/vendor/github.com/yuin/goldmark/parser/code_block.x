module parser

import "github.com/yuin/goldmark/ast"
import "github.com/yuin/goldmark/text"
import "github.com/yuin/goldmark/util"

struct CodeBlockParser {
}

// CodeBlockParser is a BlockParser implementation that parses indented code blocks.
let default_code_block_parser = &CodeBlockParser {}

// NewCodeBlockParser returns a new BlockParser that
// parses code blocks.
export function new_code_block_parser() -> BlockParser {
    return default_code_block_parser
}

export function (b: &CodeBlockParser).trigger() -> [byte] {
    return nil
}

export function (b: &CodeBlockParser).open(parent: ast::Node, reader: text::Reader, pc: Context) -> (ast::Node, State) {
    let (line, mutable segment) = reader.peek_line()
    let (pos, padding) = util::indent_position(line, reader.line_offset(), 4)
    if (pos < 0) or util::is_blank(line) {
        return (nil, NO_CHILDREN)
    }
    let node = ast::new_code_block()
    reader.advance_and_set_padding(pos, padding)
    (_, segment) = reader.peek_line()
    if segment.padding != 0 {
        preserve_leading_tab_in_code_block(&segment, reader, 0)
    }
    node.lines().append(segment)
    reader.advance(segment.len() - 1)
    return (node, NO_CHILDREN)
}

export function (b: &CodeBlockParser).continue(node: ast::Node, reader: text::Reader, pc: Context) -> State {
    let (line, mutable segment) = reader.peek_line()
    if util::is_blank(line) {
        node.lines().append(segment.trim_left_space_width(4, reader.source()))
        return CONTINUE | NO_CHILDREN
    }
    let (pos, padding) = util::indent_position(line, reader.line_offset(), 4)
    if pos < 0 {
        return CLOSE
    }
    reader.advance_and_set_padding(pos, padding)
    (_, segment) = reader.peek_line()
    if segment.padding != 0 {
        preserve_leading_tab_in_code_block(&segment, reader, 0)
    }
    node.lines().append(segment)
    reader.advance(segment.len() - 1)
    return CONTINUE | NO_CHILDREN
}

export function (b: &CodeBlockParser).close(node: ast::Node, reader: text::Reader, pc: Context) {
    let lines = node.lines()
    let mutable length = lines.len() - 1
    let source = reader.source()
    while length >= 0 {
        let line = lines.at(length)
        if util::is_blank(line.value(source)) {
            length -= 1
        } else {
            break
        }
    }
    lines.set_sliced(0, length + 1)
}

export function (b: &CodeBlockParser).can_interrupt_paragraph() -> boolean {
    return false
}

export function (b: &CodeBlockParser).can_accept_indented_line() -> boolean {
    return true
}

function preserve_leading_tab_in_code_block(mutable segment: &text::Segment, reader: text::Reader, indent: integer) {
    let offset_with_padding = reader.line_offset() + indent
    let (sl, ss) = reader.position()
    reader.set_position(sl, text::new_segment(ss.start - 1, ss.stop))
    if offset_with_padding == reader.line_offset() {
        segment.padding = 0
        segment.start -= 1
    }
    reader.set_position(sl, ss)
}
